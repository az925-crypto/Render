# PROJECT SABRONIS — Analisis Regresi FPS 20 → 15 (Delta v17)

> **REV 2 — sudah dikoreksi** dengan membandingkan terhadap snapshot *pre-delta* yang benar
> (`/root/.gemini/antigravity-cli/brain/3b04c8a7-6302-497a-bcd4-dc5735c99d99/scratch/render_repo/sabronis-v020-beta/`, 15 Des 03:11–03:29, ±2 jam sebelum delta overwrite script live 05:00–05:08).
> Rev 1 salah mengira hot path whisker/O(n²)/radar itu "baru" — ternyata sudah ada di baseline 20 FPS.
>
> Dokumen handoff untuk AI lain. **Belum ada file kode yang diubah.**
> Constraint saat analisis: jangan export APK, jangan commit, jangan push, jangan edit kode.

---

## 0. Konteks & Environment

| Item | Nilai |
|---|---|
| Project | `PROJECT SABRONIS` |
| Path Godot (`res://`) | `/sdcard/GodotMCP` (= `/storage/emulated/0/GodotMCP/`) |
| Versi Godot | `4.8-stable (official)` |
| Main scene | `res://scenes/base_hideout.tscn` (raid: `res://scenes/novigrad_map.tscn`) |
| Editor | Godot **Android / ARM64**, terhubung MCP bridge (`ws://localhost:9080`) |
| Delta | `SABRONIS_V026_FINAL_ALL_IN_ONE_V17_DELTA.zip` → 60 file, overwrite penuh, terverifikasi size+CRC 60/60 |
| Setting grafis aktif | `graphics_quality=custom`, `render_scale=1.0`, `aa_mode=msaa2x`, `max_fps=0`, `shadows_enabled=false`, `decal_limit=15` |
| FPS terukur | hideout **16**, Novigrad **19** (badge `FPS 19 • CUSTOM (100%)`); user melaporkan **15** |
| Snapshot pre-delta | `sabronis-v020-beta/` (lihat header) — dipakai sebagai baseline perbandingan |

Diff `npc_agent.gd` vs pre-delta: **+359 / −30**; `tactical_hud.gd`: **+113 / −1**; `novigrad_map.gd`: **+175 / −0**; `player_controller.gd`: **+10 / −4**.

---

## 1. Kenapa Rust core tidak aktif (tetap berlaku, sudah dikonfirmasi)

`addons/sabronis_core/sabronis_core.gdextension` mendeklarasikan entri Linux + Android:

```ini
entry_symbol = "gdext_rust_init"
compatibility_minimum = 4.7
reloadable = true

[libraries]
linux.debug.x86_64    = "res://addons/sabronis_core/bin/linux/libsabronis_core.linux.x86_64.so"
android.debug.arm64   = "res://addons/sabronis_core/bin/android/libsabronis_core.arm64.so"
android.release.arm64 = "res://addons/sabronis_core/bin/android/libsabronis_core.arm64.so"
```

Isi `addons/sabronis_core/bin/` hasil ekstrak:

```
bin/
└── linux/
    └── libsabronis_core.linux.x86_64.so   (3.176.184 byte)
```

**Tidak ada `bin/android/`, tidak ada `libsabronis_core.arm64.so`.** Editor Android/ARM64 memilih entri Android, file tidak ada → library gagal diload → class `SabronisPerfCore` (`rust/sabronis_core/src/lib.rs:701-703`) tidak terdaftar di `ClassDB`.

Bukti:
- `.godot/extension_list.cfg` berisi `.gdextension` itu → file dikenal.
- `.godot/editor/sabronis_core.gdextension.uid` ada → ikut ter-import.
- MCP `describe_class("SabronisPerfCore")` → **`Unknown class`**.

> "Terdaftar di `extension_list.cfg`" ≠ "library berhasil diload".

Akibatnya semua jalur cepat mati:
- `novigrad_map.gd:1686-1688` `_process` langsung `return` → tidak ada culling, LOD, hint AI, chatter scheduler. Tidak ada fallback GDScript untuk ini.
- `npc_agent.gd:2707-2724` `apply_rust_batch_hint` / `apply_rust_hunt_nav_hint` tidak pernah dipanggil → `_rust_batch_valid_until` (2692) tetap 0, `_rust_batch_lod_tier` (2690) tetap 3, `_rust_hunt_steer` (2702) tetap ZERO. Cek di `2259-2261`, `2572`, `2580` jadi no-op.
- `tactical_hud.gd:2805-2846` radar Rust path diskip; fallback `2848-2889` **sama persis** dengan pre-delta.
- `player_controller.gd:229-230` instantiate core, tapi tidak pernah dipakai (dead code). `940-951` justru berubah jadi cached ray query (optimasi).

**Tidak ada komputasi ganda Rust + GDScript dalam satu frame.** Delta cuma tidak memberi manfaat apa pun di Android sambil menambah kerja baru.

---

## 2. Koreksi penting: yang BUKAN regresi

Hot path berikut **sudah ada di v020-beta (baseline 20 FPS)**, jadi jangan disalahkan sebagai penyebab turun ke 15:

| Hot path | Baris sekarang | Baris pre-delta |
|---|---|---|
| `_compute_whisker_steering` 5 raycast/bot/frame | `npc_agent.gd:2422-2462` (call 2579) | ~2336 |
| `_acquire_best_target` O(n²) + LOS per kandidat | `npc_agent.gd:2249-2282` | ~2167 |
| `_check_vision_los` raycast per kandidat | `npc_agent.gd:2606-2632` | equivalent |
| `_open_nearby_door` group scan per bot | `npc_agent.gd:2201-2207` | ~2119 |
| Radar `queue_redraw` tiap frame + `PackedFloat32Array` baru | `tactical_hud.gd:2744-2759`, `2895` | 2730-2745, 2838 |
| Bone mask dobel | `player_controller.gd:391` + `1872` | 386, 1866 |
| `_update_viewmodel_visibility` dobel | `player_controller.gd:1086` + `1110` | 1080, 1104 |

`grep -c '_compute_whisker_steering'` pada snapshot pre-delta = **3** → confirmed already present.

---

## 3. Penyebab regresi yang benar (baru di delta)

### 3.1 #1 — `_snap_to_navmesh`: query navmesh baru tiap frame per bot
`scripts/ai/npc_agent.gd:2494-2501` (fungsi **baru**):
```gdscript
func _snap_to_navmesh(pt: Vector3) -> Vector3:
	if nav_agent:
		var nmap: RID = nav_agent.get_navigation_map()
		if nmap.is_valid():
			var snapped: Vector3 = NavigationServer3D.map_get_closest_point(nmap, pt)
			if snapped != Vector3.ZERO and snapped.distance_squared_to(pt) < 400.0:
				return snapped
	return pt
```
Call site (semua baru): **2511**, **2515**, **2541**, **2544** — termasuk di `_move_toward_point` yang jalan tiap physics frame. Untuk ~25 bot pada navmesh besar Novigrad: `NavigationServer3D.map_get_closest_point` ≈ 25 × 40 Hz. Ini **biaya CPU kontinu paling jelas** yang ditambahkan delta dan tidak ada shortcut Rust.

### 3.2 #2 — 42 voiceline + subtitle + radar blip (event-driven tapi sangat sering)
- `npc_agent.gd:2729-2882`: tiap bot lazy-create `AudioStreamPlayer3D` sendiri (**2743-2751**, attenuation inverse-distance), `speak_voice` (**2782-2813**), `start_chatter_pair` (**2815-2844**), `_tick_chatter_reply` (**2846-2862**, dipanggil tiap frame di **858**), `play_chatter_reply` (**2864-2882**).
- `sabronis_audio.gd:490-565`: parse `bot_voicelines.json` + `load()` 42 ogg saat boot. **688-698** `notify_bot_voice_played` memicu **sound-radar blip** pada tiap line spot/combat/flank/taunt (mengisi radar yang sudah `queue_redraw` tiap frame di `tactical_hud.gd:2759`) + sinyal subtitle.
- `tactical_hud.gd:2927-2979` panel subtitle; `show_bot_subtitle` (**2960-2969**) menulis ulang `Label.text` tiap voiceline → font shaping/layout berulang; `_update_bot_subtitle` (**1595**, **2972-2979**) menyentuh alpha tiap frame.
- Cooldown ada (`sabronis_audio.gd:472-477`, limiter `672-687`) tapi **per-bot**. Dengan 25 bot, banyak `AudioStreamPlayer3D` + radar blip + label update bisa overlap. Di Android, ~25 source 3D dengan distance attenuation/panning adalah beban terukur.

### 3.3 #3 — `physics_interpolation=true` (baru, project-wide)
`project.godot:287-289`:
```
common/physics_ticks_per_second=40
common/max_physics_steps_per_frame=3
common/physics_interpolation=true
```
`40 Hz` justru mengurangi kerja physics, tapi `physics_interpolation` menyimpan/interpolasi transform **tiap render frame** untuk setiap physics body: player + ~25 bot + hitbox/ragdoll tiap bot. Satu-satunya perubahan "Max-FPS optimization" yang **menambah** kerja per render frame. Kandidat kuat di CPU/GPU Android yang lemah.

### 3.4 #4 — Efek pengganda: Rust absen → baseline hot path tetap berat
Baseline hot path di §2 seharusnya di-offload ke Rust lewat hint (`novigrad_map.gd:1772, 1785` → `npc_agent.gd:2259-2261, 2572, 2580`). Karena Rust mati, beban lama tetap ada **dan** berjalan bareng nav-snap + voice baru. Bukan kode baru, tapi pengganda beban.

### 3.5 #5 — `get_wall_normal()` per physics frame
`npc_agent.gd:1404-1409` blok `is_on_wall()` / `get_wall_normal()` baru per bot per physics frame. Murah per instance, tapi ×25 ×40 Hz.

### 3.6 #6 — Kecil / sekali jalan
- `npc_agent.gd:858` `_tick_chatter_reply` (cuma decrement timer).
- `novigrad_map.gd:170-172` `stop_lobby_bgm` saat raid; `base_hideout.gd:22` `play_lobby_bgm` — satu stream loop di base saja.
- `sabronis_settings.gd` (+6 baris), `settings_overlay.gd` (+7 baris) — plumbing `lobby_music_volume`, tanpa loop.

---

## 4. Faktor GPU: setting grafis

| Setting | Nilai aktif | Efek |
|---|---|---|
| `render_scale` | **1.0 (100%)** | render full-res |
| `aa_mode` | **msaa2x** | AA mahal di mobile |
| `graphics_quality` | `custom` | — |
| `max_fps` | `0` | uncapped (bukan pembatas di 15 FPS) |
| `shadows_enabled` | `false` | sudah mati |

Default kode (`sabronis_settings.gd:27-36`): `render_scale=0.80`, `aa_mode="off"`, `graphics_quality="medium"`, tapi `load_settings()` (85-115) mulai dari `DEFAULTS` lalu **ditimpa `user://settings.cfg`** → badge `CUSTOM (100%)`.

Dari 0,80 → 1,00 menaikkan piksel `(1/0.8)² ≈ 1,56×`, belum termasuk MSAA2x. CPU (nav-snap + voice) + GPU (piksel) → 15 FPS.

> `user://settings.cfg` ada di storage privat aplikasi Android, tidak terlihat dari shell environment ini. Mengubah `DEFAULTS` tidak berefek untuk install yang sudah punya cfg.

---

## 5. Bottom line (REV 2)

Delta **tidak** memperkenalkan whisker/O(n²)/radar — itu baseline 20 FPS. Regresi berasal dari kombinasi:

1. **`_snap_to_navmesh`** — query `NavigationServer3D` baru tiap physics frame per bot (`npc_agent.gd:2494-2501`, call 2511/2515/2541/2544).
2. **Voice subsystem baru** — ~25 `AudioStreamPlayer3D` per-bot + 42 stream + radar blip + subtitle churn (`npc_agent.gd:2743-2751, 2782-2882`; `sabronis_audio.gd:490-565, 688-698`; `tactical_hud.gd:2927-2979`).
3. **`physics_interpolation=true`** (`project.godot:289`) — kerja interpolasi transform tiap render frame untuk semua body.
4. **Rust Linux-only** → seluruh layer akselerasi delta (`novigrad_map.gd:1686-1799`, `tactical_hud.gd:2805-2846`) inert di Android, jadi tidak ada yang mengompensasi kerja tambahan.

---

## 6. Opsi perbaikan (prioritas sudah diperbarui)

### Jalur A — Benahi Rust (paling tepat)

1. Build library **Android ARM64** (`aarch64-linux-android`, NDK linker) dari `rust/sabronis_core/`. Script `rust/sabronis_core/build_android.sh` + `.github/workflows/build-android-release.yml` sudah ada.
2. Letakkan **persis** di `addons/sabronis_core/bin/android/libsabronis_core.arm64.so`.
3. Pastikan `gdext_rust_init` terekspor (otomatis dari godо-rust); `compatibility_minimum=4.7` OK untuk 4.8.
4. **Restart editor** — GDExtension diload saat startup, bukan saat rescan.
5. Verifikasi `describe_class("SabronisPerfCore")` tidak lagi `Unknown class`. Jika aktif, `novigrad_map._process` jalan dan hint menonaktifkan fallback mahal baseline.

### Jalur B — Tetap tanpa Rust (patch minimal, urutan baru)

#### B1. Cache `_snap_to_navmesh` — prioritas #1 (`npc_agent.gd:2494-2501`)

Tambah var:
```gdscript
var _nav_snap_cache_pt: Vector3 = Vector3.ZERO
var _nav_snap_cache_out: Vector3 = Vector3.ZERO
var _nav_snap_cache_map: RID = RID()
```
Fungsi:
```gdscript
func _snap_to_navmesh(pt: Vector3) -> Vector3:
	if not nav_agent:
		return pt
	var nmap: RID = nav_agent.get_navigation_map()
	if not nmap.is_valid():
		return pt
	if nmap == _nav_snap_cache_map and pt.distance_squared_to(_nav_snap_cache_pt) < 0.04:
		return _nav_snap_cache_out
	var snapped: Vector3 = NavigationServer3D.map_get_closest_point(nmap, pt)
	if snapped != Vector3.ZERO and snapped.distance_squared_to(pt) < 400.0:
		_nav_snap_cache_pt = pt
		_nav_snap_cache_out = snapped
		_nav_snap_cache_map = nmap
		return snapped
	return pt
```
Epsilon 0,04 (≈0,2 m) cukup kecil agar tidak meleset dari navmesh, tapi memotong mayoritas query.

#### B2. Uji matikan `physics_interpolation` (`project.godot:289`)

Ubah sementara `common/physics_interpolation=false`, jalankan ulang, bandingkan FPS badge. Kalau naik signifikan, putuskan: interpolation vs FPS. `physics_ticks_per_second=40` bisa tetap (itu mengurangi beban). Ini test A/B paling murah — **lakukan sebelum menyentuh kode AI**.

#### B3. Uji isolate voice subsystem

Matikan sementara `speak_voice` / `start_chatter_pair` (atau set `lobby_music_volume`/voice volume 0 lewat settings) lalu ukur FPS. Kalau naik:
- batasi jumlah voice 3D simultan global (bukan per-bot),
- global cooldown lintas bot untuk taunt/chatter,
- jangan emit radar blip untuk line chat biasa (`sabronis_audio.gd:688-698`),
- throttle `show_bot_subtitle` / hindari menulis ulang `Label.text` untuk line yang sama.

#### B4. (Opsional, murah) throttle `get_wall_normal()`
`npc_agent.gd:1404-1409` — cache normal + timestamp ~0,1 s per bot.

#### B5. Setting grafis — via UI, bukan kode

Pakai preset **"Low"** di `settings_overlay.gd`, atau edit manual `user://settings.cfg`. Target: `render_scale=0.75~0.80`, `aa_mode="off"`, `shadows_enabled=false`, `max_fps=30`/`60`. Jangan menimpa cfg pengguna lewat kode.

#### B6. (Tunda) fallback culling GDScript di `novigrad_map.gd`
Mengembalikan optimasi yang dimaksud tapi mengubah objek yang terlihat player → perlu pengujian terpisah.

#### B7. Hot path baseline (§2) — HANYA kalau B1-B5 belum cukup
Whisker/O(n²)/radar sudah ditoleransi di 20 FPS. Throttle/cache boleh dilakukan, tapi bukan prioritas pertama dan bukan "penyebab regresi".

---

## 7. Verifikasi

1. **Rust aktif?** `describe_class("SabronisPerfCore")` → sekarang `Unknown class`; setelah Jalur A → harus ditemukan.
2. **Ukur FPS:** play `res://scenes/novigrad_map.tscn` via MCP, baca `FpsCounterLabel` (update tiap 0,25 s — `tactical_hud.gd:1563-1567, 2045-2057`). Baseline: hideout 16, Novigrad 19; target ≥ 20.
3. **Isolasi (lakukan berurutan):**
   - matikan `physics_interpolation` → ukur,
   - matikan voice → ukur,
   - cache nav-snap → ukur.
   Ini mengidentifikasi kontributor dominan tanpa menebak.
4. **Smoke test AI:** posisi 2-3 NPC harus berubah (`runtime_read_property`). Kalau diam → cache nav-snap terlalu agresif.
5. **Smoke test audio/UI:** subtitle + radar tetap normal saat voice aktif.
6. Cek `runtime_get_game_output` / log editor tidak ada error baru.

---

## 8. Ringkasan satu kalimat

FPS turun bukan karena Rust ditambahkan, tapi karena **Rust tidak pernah diload (binary Android absen)** sehingga layer akselerasi delta mati, sementara delta menambah kerja baru: query navmesh per bot per frame, ~25 voice source 3D + subtitle/radar churn, dan `physics_interpolation=true` — semua di atas setting render 100% + MSAA2x. Perbaiki dengan build `.so` Android + restart editor (Jalur A), atau uji/matikan interpolation + voice + cache nav-snap + preset "Low" (Jalur B).

---

## 9. Status perubahan

- ✅ ZIP di-download & di-extract (60/60 terverifikasi).
- ✅ Import aset via editor rescan MCP (43 `.import` + cache; GDExtension terdaftar di `extension_list.cfg`).
- ✅ Analisis REV 2 selesai & dikoreksi terhadap snapshot pre-delta.
- ❌ **Belum ada satu pun file kode yang diubah** untuk perbaikan FPS.
- ❌ Tidak ada export APK, commit, atau push.
- 📄 Satu-satunya file baru: `FPS_REGRESSION_ANALYSIS.md` (dokumen ini).
