# NBA2K20 Save Inject (170.18 cm + City Roster)

Folder ini membuat ulang APK NBA2K20 (`com.t2ksports.nba2k20and`) dengan satu
save MyCareer yang sudah tertanam di dalamnya. Setelah APK dipasang dan game
dibuka, save otomatis muncul di daftar save — tanpa import lewat Game Save
Manager dan tanpa root.

Isi save: **MC TIMBERWOLVES 170 V4**

- Tinggi 170,18 cm (tepat 67 inci / 5'7")
- Roster `OVERALL2K NBA2K27 CITY COURT NEW CF` aktif di MyCareer
- Tim mengikuti save yang ada; tidak ada pemaksaan tim lewat patch memori
- Kualitas model pemain/kaos bisa dipaksa paling rendah (opsional, lihat
  *Patch kualitas pemain/kaos*)

Penanda versi **V4** ada di nama save, nama APK, penanda instalasi, dan
dokumentasi ini.

README utama di root repo tidak diubah. Folder ini berdiri sendiri dan hanya
menambah file baru.

## Cara kerja

Tidak ada perubahan di `classes.dex` (dex besar). Yang dipakai adalah
`classes2.dex` yang sudah ada di APK dan berisi
`bin.mt.file.content.MTDataFilesProvider`. Provider itu terdaftar di
`AndroidManifest.xml` sebagai `DocumentsProvider`, jadi `onCreate()`-nya
selalu dijalankan Android setiap proses aplikasi start, sebelum
`Application.onCreate()`.

Perubahan yang dilakukan:

1. Tambah class `pers.shengsheng.windowmod.SaveInstaller` ke `classes2.dex`.
2. Panggil `SaveInstaller.install(context)` dari `MTDataFilesProvider.onCreate()`.
3. `SaveInstaller` menyalin dua asset ke folder files aplikasi:
   - `assets/mc_tw170.cmg` → `MC TIMBERWOLVES 170 V4.CMG`
   - `assets/city.ros` → `OVERALL2K NBA2K27 CITY COURT NEW CF.ROS`
4. Tambah kedua asset itu ke APK.
5. Patch native `lib/arm64-v8a/libnba2k20_clean_opt.so` untuk tinggi 170,18 cm,
   autoload roster, dan (opsional) LOD pemain/kaos.

Semua penulisan file memakai file `.tmp` lalu `rename`, dan error ditelan
supaya game tidak ikut crash kalau storage bermasalah.

### Penimpaan save (sekali per versi)

Save hanya ditimpa **sekali per versi APK**, ditandai file
`mc_tw170_v4.installed` di folder files aplikasi. Roster memakai penanda
terpisah, `roster_city_v4.installed`.

- Kalau penanda belum ada: file tujuan ditimpa dengan save/roster baru, lalu
  penanda dibuat.
- Kalau penanda sudah ada: file tidak disentuh lagi, jadi progress MyCareer
  aman.
- Save versi lama (`MC TIMBERWOLVES 170.CMG` dari v2/v3) tidak dihapus dan
  tidak ditimpa, karena nama file V4 berbeda. Save lama tetap bisa dibuka.

Kalau ingin memulai ulang dari save V4 yang bersih, hapus
`MC TIMBERWOLVES 170 V4.CMG` dan `mc_tw170_v4.installed` lewat file manager
di mod menu, lalu buka ulang game.

### Tinggi 170,18 cm (native hook v4)

Tinggi tidak ditulis ke alamat memori tebakan. Dua jalur deserialisasi
`USERDATA_MYPLAYER` di `libnba2k20_clean_opt.so` diubah supaya, setelah data
pemain selesai dibaca, nilai tinggi di `PLAYERDATA + 0x18` selalu ditulis
`170.18`:

1. `USERDATA_MYPLAYER::Deserialize` (`0x10eb358`) — jalur save biasa.
2. `USERDATA_MYPLAYER::DeserializeWithMeta` (`0x10ecd1c`) — jalur save
   dengan metadata.

Kedua call site asli diarahkan ke stub kecil di celah kode kosong
(`0x1ce6074` dan `0x1ce6090`). Stub memanggil fungsi deserializer asli,
menulis float `170.18`, lalu kembali. Karena hook berjalan setiap kali save
dimuat, tinggi tidak bergantung pada satu offset file `.CMG` saja.

Save yang ditanam juga sudah membawa tinggi 170,18 cm di record MyPlayer
(record 24) pada roster yang tertanam, sebagai lapis kedua.

### Roster `OVERALL2K NBA2K27 CITY COURT NEW CF`

Roster ada di dua tempat:

1. **Di dalam save** — region roster pada `.CMG` diganti dengan roster
   `OVERALL2K NBA2K27 CITY COURT NEW CF` (record MyPlayer dipertahankan).
   Ini yang dipakai MyCareer.
2. **File roster terpisah** — asset `city.ros` disalin ke folder files dengan
   nama `OVERALL2K NBA2K27 CITY COURT NEW CF.ROS`. Untuk mode normal,
   `MemoryCard_AutoLoadRoster` (`0xe61e28`) diubah supaya tidak lagi membaca
   nama file dari info autosave, tetapi langsung memakai nama roster tersebut
   dari string di celah `.rodata` (`0x1f9b498`).

Dengan begitu roster yang sama dipakai di MyCareer, dan di mode normal
autoload diarahkan ke roster tersebut. Tim pemain tidak dipaksa; byte tim di
save dibiarkan seperti kondisi saat save dibangun.

### Patch kualitas pemain/kaos (opsional)

Kualitas model pemain dan kaos bisa dipaksa ke level paling rendah dan tidak
bisa dinaikkan lagi lewat menu Video Settings maupun mod menu, termasuk saat
bermain MyCareer. Nilainya bisa diubah lewat *Pengaturan custom* di bawah.
Tiga patch kecil ditulis langsung ke `.text`
`libnba2k20_clean_opt.so` (offset file = alamat virtual, jadi tidak ada layout
yang bergeser dan offset mod menu tetap valid):

1. `VideoSettings_GetPlayerLod` (`0xf1bdf8`) selalu mengembalikan nilai yang
   dipilih (default `1`, Player LOD terendah).
2. `GlobalData_SetPlayerLod` (`0xde6c18`) selalu menyimpan `1`, jadi jalur
   aset `_static_hi.iff` (tanpa cloth simulation) yang dipakai, bukan jalur
   cloth-sim. Ini yang membuat kaos tidak lagi memakai simulasi kain.
3. Dialog `PlayerLod == 1` di handler edit tinggi (`0xe9944c`) dilewati,
   supaya patch ini tidak memunculkan popup baru.

Patch hanya mengubah byte instruksi di dalam fungsi yang sudah ada; ukuran
file dan semua offset lain tidak berubah.

### Pengaturan custom

Nilai patch bisa diatur tanpa mengubah kode, lewat workflow:

1. Buka tab **Actions** → **Build NBA2K20 Save Inject** → **Run workflow**.
2. Pilih:
   - **Player LOD** — `0` = jangan paksa (pakai setting game), `1` = paling
     rendah, `2`–`4` = makin tinggi.
   - **Cloth mode** — `static` = paksa jalur tanpa cloth simulation (paling
     rendah), `default` = ikuti setting video game.
   - **Skip popup** — `yes`/`no`; popup edit tinggi hanya muncul saat
     PlayerLod = 1.
3. Jalankan. Asset `NBA2K20-TIMBERWOLVES-170-v4.apk` di release diperbarui
   dengan pengaturan itu.

Default kalau tidak memilih: Player LOD `1`, cloth `static`, popup `yes`.

## Build

Build hanya lewat GitHub Action, sesuai aturan repo.

1. Base APK diunduh dari release `nba2k20-base-v98` (asset `base-v98.apk`,
   SHA-256 dicek di workflow). APK itu adalah
   `NBA2K27 FIX BLACK SKIN 12 SCOREBOARD MOD MENU_sign.apk` v98.
2. Workflow **Build NBA2K20 Save Inject** menjalankan `build.sh`:
   baksmali `classes2.dex` → patch smali → smali assemble → patch native
   `libnba2k20_clean_opt.so` → ganti entry di APK → hapus signature lama →
   tambah asset save + roster → `zipalign` → `apksigner`.
3. Workflow memverifikasi:
   - signature memakai sertifikat AOSP testkey yang sama dengan APK lama;
   - package/versionCode tetap `com.t2ksports.nba2k20and` v98;
   - SHA-256 asset save dan roster sesuai;
   - class `SaveInstaller` ada dan `AutoFix` tidak ada;
   - byte patch native (LOD, tinggi, nama roster) ada di `.so`.
4. APK hasil build diunggah ke release `nba2k20-timberwolves-v1`.

Signing memakai AOSP public testkey (`keys/testkey.pk8` + `keys/testkey.x509.pem`),
karena APK yang terpasang di HP memang ditandatangani dengan sertifikat itu
(SHA-256 `a40da80a...bf5dc`). Dengan kunci yang sama, APK bisa dipasang sebagai
**update** di atas aplikasi lama sehingga data game tidak hilang.

## Cara pasang

1. Unduh `NBA2K20-TIMBERWOLVES-170-v4.apk` dari release
   `nba2k20-timberwolves-v1`.
2. Pasang seperti biasa (boleh menimpa aplikasi yang sudah ada).
3. Buka game sekali. Save `MC TIMBERWOLVES 170 V4` langsung ada di daftar save.
4. Cek tinggi di MyCareer (harus 170,18 cm / 5'7") dan roster
   `OVERALL2K NBA2K27 CITY COURT NEW CF` di MyCareer maupun mode normal.

Catatan:

- Kalau mau mulai dari kondisi bersih, uninstall dulu aplikasi lama (data lama
  ikut terhapus), lalu pasang APK ini. OBB 4 GB di folder `Android/obb` tidak
  terhapus oleh uninstall APK, tapi tetap cek sebelum mulai.
- Save lama tetap tersimpan dengan nama lamanya di folder files aplikasi
  (bisa dilihat lewat file manager di mod menu).

## File

| File | Keterangan |
|---|---|
| `assets/mc_tw170.cmg` | save MyCareer V4 yang ditanam (SHA-256 `8a07097...46e0e`) |
| `assets/city.ros` | roster `OVERALL2K NBA2K27 CITY COURT NEW CF` (SHA-256 `d34e0a7...63a9`) |
| `smali/SaveInstaller.smali` | penyalin asset save + roster ke folder game, plus penanda versi |
| `patch_smali.py` | menambah `SaveInstaller` + hook `MTDataFilesProvider.onCreate()` |
| `patch_native.py` | patch LOD, hook tinggi, dan autoload roster di `libnba2k20_clean_opt.so` |
| `build.sh` | seluruh proses build dan signing |
| `keys/` | AOSP testkey (publik) untuk signing |
| `../.github/workflows/build-nba2k20-save-inject.yml` | workflow GitHub Action |

## Batasan

- Hanya untuk APK v98 (`versionCode 98`) dengan package
  `com.t2ksports.nba2k20and`. Base APK lain butuh penyesuaian.
- Hook tinggi hanya mengubah objek `USERDATA_MYPLAYER` saat save dimuat. Kalau
  game punya jalur load lain yang tidak melewati dua fungsi itu, jalur
  tersebut belum tercakup.
- `MemoryCard_AutoLoadRoster` dipanggil dari `GameMode_ResetRoster`; apakah
  fungsi itu selalu jalan sebelum pemilihan roster mode normal perlu
  diverifikasi di HP.
- Patch grafis hanya mengubah LOD pemain/kaos. Kalau tinggi MC di layar masih
  terbaca lain, itu masalah jalur data tinggi, bukan patch grafis.
- Tim tidak dipaksa oleh patch apa pun. Tim yang muncul adalah tim yang
  tersimpan di save.
- Verifikasi akhir harus di HP: cek save muncul, tinggi 170,18 cm, roster
  city aktif di MyCareer dan mode normal, dan kualitas kaos tetap rendah.
