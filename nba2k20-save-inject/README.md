# NBA2K20 Save Inject (Timberwolves 170)

Folder ini membuat ulang APK NBA2K20 (`com.t2ksports.nba2k20and`) dengan satu
save MyCareer yang sudah tertanam di dalamnya. Setelah APK dipasang dan game
dibuka, save otomatis muncul di daftar save — tanpa import lewat Game Save
Manager.

Isi save: **MC TIMBERWOLVES 170**

- Tinggi 170,18 cm (tepat 67 inci / 5'7")
- Berat 133 kg (bawaan template)
- Tim Minnesota Timberwolves (team ID 26)
- Roster NBA2K25 FINAL ROSTER sudah ikut di dalam file `.CMG`

README utama di root repo tidak diubah. Folder ini berdiri sendiri dan hanya
menambah file baru.

## Cara kerja

Tidak ada perubahan di `classes.dex` (dex besar). Yang dipakai adalah
`classes2.dex` yang sudah ada di APK dan berisi `bin.mt.file.content.MTDataFilesProvider`.
Provider itu terdaftar di `AndroidManifest.xml` sebagai `DocumentsProvider`,
jadi `onCreate()`-nya selalu dijalankan Android setiap proses aplikasi start,
sebelum `Application.onCreate()`.

Perubahan yang dilakukan:

1. Tambah class `pers.shengsheng.windowmod.SaveInstaller` ke `classes2.dex`.
2. Panggil `SaveInstaller.install(context)` dari `MTDataFilesProvider.onCreate()`.
3. `SaveInstaller` menyalin asset `mc_tw170.cmg` ke
   `/data/data/com.t2ksports.nba2k20and/files/MC TIMBERWOLVES 170.CMG`
   (tulis ke file `.tmp` dulu, lalu rename, semua error ditelan supaya game
   tidak ikut crash).
4. Asset `assets/mc_tw170.cmg` ditambahkan ke APK.

Kalau file save dengan nama itu **sudah ada**, penyalinan dilewati. Jadi
progress MyCareer yang sudah dimainkan tidak pernah ditimpa.

## Build

Build hanya lewat GitHub Action, sesuai aturan repo.

1. Base APK diunduh dari release `nba2k20-base-v98` (asset `base-v98.apk`,
   SHA-256 dicek di workflow). APK itu adalah
   `NBA2K27 FIX BLACK SKIN 12 SCOREBOARD MOD MENU_sign.apk` v98.
2. Workflow **Build NBA2K20 Save Inject** menjalankan `build.sh`:
   baksmali `classes2.dex` → patch smali → smali assemble → ganti entry di APK
   → hapus signature lama → tambah asset save → `zipalign` → `apksigner`.
3. APK hasil build diunggah ke release `nba2k20-timberwolves-v1`.

Signing memakai AOSP public testkey (`keys/testkey.pk8` + `keys/testkey.x509.pem`),
karena APK yang terpasang di HP memang ditandatangani dengan sertifikat itu
(SHA-256 `a40da80a...bf5dc`). Dengan kunci yang sama, APK bisa dipasang sebagai
**update** di atas aplikasi lama sehingga data game tidak hilang.

## Cara pasang

1. Unduh `NBA2K20-TIMBERWOLVES-170.apk` dari release `nba2k20-timberwolves-v1`.
2. Pasang seperti biasa (boleh menimpa aplikasi yang sudah ada).
3. Buka game sekali. Save `MC TIMBERWOLVES 170` langsung ada di daftar save.

Catatan:

- Kalau mau mulai dari kondisi bersih, uninstall dulu aplikasi lama (data lama
  ikut terhapus), lalu pasang APK ini. OBB 4 GB di folder `Android/obb` tidak
  terhapus oleh uninstall APK, tapi tetap cek sebelum mulai.
- Save hanya disalin sekali. Menghapus save dari dalam game tidak akan
  memunculkannya lagi otomatis (kecuali aplikasi di-uninstall total lalu
  dipasang ulang).

## File

| File | Keterangan |
|---|---|
| `assets/mc_tw170.cmg` | save MyCareer yang ditanam (SHA-256 `3f207dc1...4b27e`) |
| `smali/SaveInstaller.smali` | class penyalin asset → folder save game |
| `patch_smali.py` | menambah class di atas + hook `MTDataFilesProvider.onCreate()` |
| `build.sh` | seluruh proses build dan signing |
| `keys/` | AOSP testkey (publik) untuk signing |
| `../.github/workflows/build-nba2k20-save-inject.yml` | workflow GitHub Action |

## Batasan

- Hanya untuk APK v98 (`versionCode 98`) dengan package
  `com.t2ksports.nba2k20and`. Base APK lain butuh penyesuaian.
- Verifikasi akhir harus di HP: cek save muncul, tinggi 170 cm, tim
  Timberwolves, dan roster 2K25.
