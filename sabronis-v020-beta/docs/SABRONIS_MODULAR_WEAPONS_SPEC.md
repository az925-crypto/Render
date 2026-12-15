# PROJECT SABRONIS — Modular Weapons & Gunsmith Master Spec (v1.0)

Dokumen acuan resmi untuk **Sesi AI 1 (Three.js Asset Generator)** dan **Sesi AI 2 (OpenCode + Godot 4 MCP)**. Seluruh senjata di **PROJECT SABRONIS** menggunakan arsitektur **Modular Gunsmith** (lepas-pasang attachment dengan modifier stat `+ / -` secara data-driven).

## 1. Arsitektur & Kontrak Teknis (Three.js -> Godot 4)

### 1.1 Hierarki Node Base Weapon (`.glb`)
Setiap **Base Weapon** diekspor dalam kondisi polos (*stripped receiver* + laras + handguard standar + bolt/slide + trigger) tanpa attachment permanen, dan wajib memiliki hierarki `THREE.Group` berikut agar terbaca otomatis di Godot 4:

```text
WeaponRoot (origin 0,0,0 = titik grip tangan kanan, hadap -Z)
├── Receiver              # Mesh statis receiver, laras, handguard dasar, trigger guard
├── Bolt (atau Slide)     # Grup bergerak untuk animasi Fire & Reload
├── MagMount              # Grup bergerak turun-naik saat Reload
│   └── Socket_Mag        # Empty Node3D: titik jepit semua Magazine kompatibel
├── Socket_Optic          # Empty Node3D: titik jepit atas rail untuk Optic/Scope
├── Socket_Muzzle         # Empty Node3D: ujung ulir laras untuk Muzzle/Suppressor
├── Socket_Stock          # Empty Node3D: pangkal belakang receiver untuk Stock
├── Socket_Underbarrel    # Empty Node3D: rail bawah handguard untuk Foregrip
├── Socket_Tactical       # Empty Node3D: rail samping untuk Laser/Flashlight
└── Socket_MuzzleFlash    # Empty Node3D: posisi spawn VFX tembakan (override jika pakai suppressor)
```

### 1.2 Kontrak Origin Attachment (`.glb`)
- **Skala:** `1 unit = 1 meter`, arah depan `-Z`, atas `+Y`, kanan `+X`.
- **Origin `(0, 0, 0)` Attachment:** Wajib diletakkan **tepat pada titik jepit/mount clamp** yang menempel ke `Socket_*` milik Base Weapon:
  - **Optic:** `(0, 0, 0)` di dasar tengah clamp Picatinny rail.
  - **Muzzle:** `(0, 0, 0)` di pangkal ulir belakang muzzle (bodi memanjang ke `-Z`).
  - **Magazine:** `(0, 0, 0)` di bagian atas bibir mag yang masuk ke magwell (bodi menjuntai ke `-Y`).
  - **Stock:** `(0, 0, 0)` di engsel/clamp depan stock (bodi memanjang ke `+Z`).
  - **Underbarrel Grip:** `(0, 0, 0)` di clamp atas yang menempel ke rail bawah (bodi menjuntai ke `-Y`).
  - **Tactical (Laser/Light):** `(0, 0, 0)` di clamp dalam yang menempel ke rail samping.
- **Animasi Tanpa `SkinnedMesh`:** Hanya gunakan `THREE.Group` + `AnimationClip` (`Idle`, `Walk`, `Fire`, `Reload`, `Equip`). Semua joint channel wajib ter-key di setiap clip.
- **Struktur Folder Godot 4:**
  - Base Weapons: `res://assets/props/weapons/bases/`
  - Modular Attachments: `res://assets/props/weapons/attachments/`
  - FPS Arms: `res://assets/characters/fp_arms_operator.glb`

## 2. Katalog 6 Base Weapons & Matriks Kompatibilitas Socket

| Base ID / File `.glb` | Nama & Kelas | Kaliber | Mode | DMG | RPM | Base Recoil (V/H) | Base Ergo | Berat (kg) | Socket Tersedia |
|---|---|---|---|---:|---:|---:|---:|---:|---|
| `wpn_sbr74m_base.glb` | SBR-74M (Assault Rifle) | 5.45mm | Semi/Auto | 34 | 650 | 58 / 46 | 48 | 2.65 | Optic, Muzzle, Mag (`ak74`), Stock (`ak_fold`), Underbarrel, Tactical |
| `wpn_w416_base.glb` | W-416 (Tactical Carbine) | 5.56mm | Semi/Auto | 31 | 780 | 52 / 40 | 56 | 2.45 | Optic, Muzzle, Mag (`stanag`), Stock (`buffer_tube`), Underbarrel, Tactical |
| `wpn_m92_base.glb` | M-92 (Service Pistol) | 9×19mm | Semi | 24 | 420 | 32 / 22 | 78 | 0.82 | Optic (`micro`), Muzzle (`pistol`), Mag (`pistol_9mm`), Underbarrel (`pistol_rail`) |
| `wpn_k9_smg_base.glb` | K-9 (Compact SMG) | 9×19mm | Semi/Auto | 22 | 860 | 38 / 34 | 68 | 1.95 | Optic, Muzzle (`pistol`), Mag (`smg_9mm`), Stock (`smg_wire`), Underbarrel, Tactical |
| `wpn_v870_shotgun_base.glb` | V-870 (Pump Shotgun) | 12 Gauge | Pump | 16×8 | 75 | 82 / 44 | 44 | 2.80 | Optic, Muzzle (`shotgun`), Stock (`ak_fold`/`shotgun`), Underbarrel, Tactical |
| `wpn_dmr12_base.glb` | DMR-12 (Marksman Rifle) | 7.62mm | Semi | 58 | 300 | 74 / 48 | 38 | 3.40 | Optic, Muzzle (`rifle_762`), Mag (`dmr_762`), Stock (`buffer_tube`), Underbarrel, Tactical |

Catatan: `wpn_v870_shotgun_base.glb` memakai internal tube magazine (6 peluru) sehingga tidak membutuhkan `Socket_Mag` eksternal; animasi `Reload` memuat shell satu per satu.

## 3. Katalog Lengkap 26 Modular Attachments & Stat Modifier (`+ / -`)

Konvensi tanda stat:
- **Recoil (`-` = lebih stabil / lebih bagus, `+` = lebih liar)**
- **Ergonomics (`+` = ADS & ganti senjata lebih cepat, `-` = lebih berat/lambat)**
- **Reload Speed (`+` = lebih cepat, `-` = lebih lambat)**

### 3.1 Optics (`Socket_Optic`)

| File `.glb` | `item_id` | Nama | Kompatibel | Zoom | Ergo | Berat | Harga | Karakteristik Visual |
|---|---|---|---|---:|---:|---:|---:|---|
| `att_optic_irons_backup.glb` | `optic_irons_backup` | Flip-Up Iron Sights | Semua Rifle/SMG/DMR | 1.0× | +3 | 0.08 | 120 | Front & rear aperture lipat low-profile |
| `att_optic_reddot_compact.glb` | `optic_reddot_compact` | Micro Red Dot (1×) | **Semua 6 Senjata** (termasuk M-92) | 1.1× | -1 | 0.11 | 420 | Rangka micro-reflex kompak, lensa kaca tipis |
| `att_optic_holo_eotech.glb` | `optic_holo_eotech` | Holo-X Tactical Sight | SBR-74M, W-416, K-9, V-870, DMR-12 | 1.25× | -3 | 0.28 | 780 | Hood pelindung kotak tebal + tombol samping |
| `att_optic_acog_4x.glb` | `optic_acog_4x` | Prism 4× Combat Optic | SBR-74M, W-416, DMR-12 | 4.0× | -7 | 0.42 | 1.450 | Bodi prismatik meruncing + fiber optic atas |
| `att_optic_sniper_8x.glb` | `optic_sniper_8x` | LPVO / Marksman 8× Scope | W-416, DMR-12 | 8.0× | -12 | 0.68 | 2.400 | Tabung panjang dual-ring mount + turret elevasi |

### 3.2 Muzzle Devices (`Socket_Muzzle`)

| File `.glb` | `item_id` | Nama | Kompatibel | Vert Recoil | Horiz Recoil | Noise | Ergo | Berat | Harga |
|---|---|---|---|---:|---:|---:|---:|---:|---:|
| `att_muzzle_flashhider.glb` | `muzzle_flashhider` | 3-Prong Flash Hider | SBR-74M, W-416, DMR-12 | -5% | -4% | 0% | -1 | 0.10 | 220 |
| `att_muzzle_compensator.glb` | `muzzle_compensator` | Industrial Muzzle Brake | SBR-74M, W-416, DMR-12, V-870 | -16% | -10% | +15% | -2 | 0.18 | 560 |
| `att_muzzle_suppressor_rifle.glb` | `muzzle_suppressor_rifle` | Heavy Rifle Suppressor | SBR-74M, W-416, DMR-12 | -10% | -8% | -55% | -9 | 0.48 | 1.850 |
| `att_muzzle_suppressor_pistol.glb` | `muzzle_suppressor_pistol` | Compact 9mm Suppressor | M-92, K-9 | -8% | -6% | -50% | -5 | 0.24 | 1.100 |

### 3.3 Magazines (`Socket_Mag`)

| File `.glb` | `item_id` | Nama | Kompatibel | Kapasitas | Reload | Ergo | Berat | Harga |
|---|---|---|---|---:|---:|---:|---:|---:|
| `att_mag_74_30rd.glb` | `mag_74_30rd` | SBR-74 Polymer 30-rd | SBR-74M | 30 | 0% | 0 | 0.24 | 180 |
| `att_mag_74_45rd_ext.glb` | `mag_74_45rd_ext` | SBR-74 Extended 45-rd | SBR-74M | 45 | -10% | -6 | 0.38 | 490 |
| `att_mag_stanag_30rd.glb` | `mag_stanag_30rd` | W-416 STANAG 30-rd | W-416 | 30 | +5% | +1 | 0.22 | 210 |
| `att_mag_stanag_60rd_drum.glb` | `mag_stanag_60rd_drum` | W-416 Twin-Drum 60-rd | W-416 | 60 | -22% | -14 | 0.72 | 1.350 |
| `att_mag_pistol_15rd.glb` | `mag_pistol_15rd` | M-92 Standard 15-rd | M-92 | 15 | 0% | 0 | 0.12 | 110 |
| `att_mag_pistol_24rd_ext.glb` | `mag_pistol_24rd_ext` | M-92 Extended 24-rd | M-92 | 24 | -8% | -4 | 0.20 | 340 |
| `att_mag_smg_30rd.glb` | `mag_smg_30rd` | K-9 Curved 30-rd | K-9 | 30 | +5% | 0 | 0.20 | 190 |
| `att_mag_dmr_20rd.glb` | `mag_dmr_20rd` | DMR-12 Steel 20-rd | DMR-12 | 20 | -5% | -3 | 0.34 | 420 |

### 3.4 Stocks (`Socket_Stock`)

| File `.glb` | `item_id` | Nama | Kompatibel | Vert Recoil | Horiz Recoil | Ergo | Berat | Harga |
|---|---|---|---|---:|---:|---:|---:|---:|
| `att_stock_skeleton_fold.glb` | `stock_skeleton_fold` | Skeleton Folding Stock | SBR-74M, V-870 | -18% | -14% | +4 | 0.38 | 460 |
| `att_stock_tactical_carbine.glb` | `stock_tactical_carbine` | Collapsible Tactical Stock | W-416, DMR-12 | -22% | -18% | +2 | 0.45 | 620 |
| `att_stock_heavy_marksman.glb` | `stock_heavy_marksman` | Heavy Cheek-Rest Stock | W-416, DMR-12, SBR-74M | -30% | -24% | -8 | 0.78 | 1.250 |
| `att_stock_wire_smg.glb` | `stock_wire_smg` | Collapsible Wire Stock | K-9 | -14% | -12% | +6 | 0.26 | 380 |

Catatan: Senjata **tetap bisa ditembakkan tanpa Stock**, tetapi menerima penalti recoil besar (`+35%` vertikal / `+25%` horizontal) dengan bonus `+12 Ergo` (gaya CQB ringkas).

### 3.5 Underbarrel Grips (`Socket_Underbarrel`)

| File `.glb` | `item_id` | Nama | Kompatibel | Vert Recoil | Horiz Recoil | Ergo | Berat | Harga |
|---|---|---|---|---:|---:|---:|---:|---:|
| `att_grip_vertical.glb` | `grip_vertical` | Vertical Tactical Grip | SBR-74M, W-416, K-9, V-870, DMR-12 | -12% | -6% | +3 | 0.14 | 480 |
| `att_grip_angled.glb` | `grip_angled` | Angled Ergonomic Foregrip | SBR-74M, W-416, K-9, DMR-12 | -6% | -8% | +9 | 0.11 | 540 |
| `att_grip_stubby_cqb.glb` | `grip_stubby_cqb` | Stubby CQB Grip | SBR-74M, W-416, K-9, V-870 | -9% | -5% | +6 | 0.10 | 420 |

### 3.6 Tactical Side-Rail (`Socket_Tactical`)

| File `.glb` | `item_id` | Nama | Kompatibel | Hipfire Spread | Ergo | Fitur Aktif | Berat | Harga |
|---|---|---|---|---:|---:|---|---:|---:|
| `att_tac_laser_peq.glb` | `tac_laser_peq` | PEQ-15 Laser Module | SBR-74M, W-416, K-9, DMR-12, V-870 | -25% | -2 | Toggle Red Laser Beam | 0.21 | 890 |
| `att_tac_flashlight.glb` | `tac_flashlight` | Tactical Rail Flashlight | **Semua 6 Senjata** (termasuk `Socket_Underbarrel` M-92) | -10% | -1 | Toggle SpotLight3D | 0.16 | 520 |

## 4. Contoh Build & Kalkulasi Stat Akhir

### Contoh A — SBR-74M "Novigrad Raider" (CQB / Low-Recoil)
- **Base:** `wpn_sbr74m_base` (Recoil 58/46, Ergo 48)
- **Attachments:** `optic_reddot_compact` + `muzzle_compensator` + `mag_74_45rd_ext` + `stock_skeleton_fold` + `grip_vertical`
- **Hasil Akhir:** Vert Recoil `-46%` (31.3), Horiz Recoil `-30%` (32.2), Ergo `48` (seimbang), Kapasitas `45 peluru`, Suara `+15%` (lebih nyaring).

### Contoh B — W-416 "West Recon" (Stealth / Mid-Range)
- **Base:** `wpn_w416_base` (Recoil 52/40, Ergo 56)
- **Attachments:** `optic_acog_4x` + `muzzle_suppressor_rifle` + `mag_stanag_30rd` + `stock_tactical_carbine` + `grip_angled` + `tac_laser_peq`
- **Hasil Akhir:** Vert Recoil `-38%` (32.2), Horiz Recoil `-34%` (26.4), Noise `-55%` (AI deteksi jarak jauh berkurang drastis), Zoom `4.0×`, Ergo `48`.

## 5. Kontrak Data Godot 4 (Untuk Sesi AI 2 — OpenCode MCP)

Selaras dengan `08_DATA_AND_SAVE_SCHEMA.md`, gunakan dua `Resource` terpisah:

```gdscript
extends Resource
class_name WeaponAttachmentData

@export var id: String
@export var display_name: String
@export_enum("OPTIC", "MUZZLE", "MAG", "STOCK", "UNDERBARREL", "TACTICAL") var slot_type: String
@export var compatible_tags: Array[String] = [] # mis. ["ak74", "universal_rail", "pistol_9mm"]
@export var scene_path: String                  # mis. "res://assets/props/weapons/attachments/att_optic_holo_eotech.glb"

@export_group("Stat Modifiers")
@export var recoil_vertical_pct: float = 0.0    # negatif = lebih stabil (-0.16 = -16%)
@export var recoil_horizontal_pct: float = 0.0
@export var ergonomics_delta: int = 0           # positif = ADS lebih cepat
@export var reload_speed_pct: float = 0.0
@export var noise_pct: float = 0.0              # negatif = lebih senyap (-0.55 = -55%)
@export var hipfire_spread_pct: float = 0.0
@export var ads_zoom_factor: float = 1.0
@export var mag_capacity: int = 0               # diisi khusus slot MAG
@export var weight_kg: float = 0.1
@export var base_value: int = 100
```

Saat senjata di-spawn di raid atau di-preview di Gunsmith Base, `WeaponAssembler.gd` membaca dictionary `equipped_attachments: Dictionary` (mis. `{"OPTIC": "optic_holo_eotech", "MAG": "mag_74_30rd", ...}`), meng-instantiate `.glb` ke `Socket_*` yang sesuai, lalu menjumlahkan seluruh stat modifier secara otomatis.
