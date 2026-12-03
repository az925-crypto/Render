# NBA2K20 Save Inject (Timberwolves 170)

Folder ini membuat ulang APK NBA2K20 (`com.t2ksports.nba2k20and`) dengan satu
save MyCareer yang sudah tertanam di dalamnya. Setelah APK dipasang dan game
dibuka, save otomatis muncul di daftar save — tanpa import lewat Game Save
Manager.

Isi save: **MC TIMBERWOLVES 170**

- Tinggi 170,18 cm (tepat 67 inci / 5'7")
- Berat 133 lb (bawaan template, ±60 kg)
- Tim Minnesota Timberwolves (team ID 26)
- Roster NBA2K25 FINAL ROSTER sudah ikut di dalam file `.CMG`

Mulai **v3**, kualitas model pemain dan kaos dipaksa ke level paling rendah
secara permanen, termasuk di MyCareer (lihat *Patch kualitas pemain/kaos*).

README utama di root repo tidak diubah. Folder ini berdiri sendiri dan hanya
menambah file baru.

## Cara kerja

Tidak ada perubahan di `classes.dex` (dex besar). Yang dipakai adalah
`classes2.dex` yang sudah ada di APK dan berisi `bin.mt.file.content.MTDataFilesProvider`.
Provider itu terdaftar di `AndroidManifest.xml` sebagai `DocumentsProvider`,
jadi `onCreate()`-nya selalu dijalankan Android setiap proses aplikasi start,
sebelum `Application.onCreate()`.

Perubahan yang dilakukan:

1. Tambah class `pers.shengsheng.windowmod.SaveInstaller` dan
   `pers.shengsheng.windowmod.AutoFix` ke `classes2.dex`.
2. Panggil `SaveInstaller.install(context)` dari `MTDataFilesProvider.onCreate()`.
3. `SaveInstaller` menyalin asset `mc_tw170.cmg` ke
   `/data/data/com.t2ksports.nba2k20and/files/MC TIMBERWOLVES 170.CMG`
   (tulis ke file `.tmp` dulu, lalu rename, semua error ditelan supaya game
   tidak ikut crash).
4. Asset `assets/mc_tw170.cmg` ditambahkan ke APK.
5. Patch native `lib/arm64-v8a/libnba2k20_clean_opt.so` untuk memaksa LOD
   pemain/kaos paling rendah (lihat bagian di bawah).

### Kenapa ada dua lapis perbaikan

Save template aslinya berasal dari save 76ers. Mengubah byte tim dan field
tinggi di file `.CMG` ternyata tidak selalu langsung terpakai oleh game, jadi
APK ini memakai dua lapis:

- **Lapis file** — save yang ditanam sudah berisi team ID 26 dan tinggi
  170,18 cm.
- **Lapis memori (AutoFix)** — thread background menunggu sampai
  `libnba2k20_clean_opt.so` termuat, lalu setiap 500 ms menulis:
  - tinggi `170.18` ke `lib + 0x2E2B100` (alamat yang sama dengan menu
    *PlayerWear* di mod menu), hanya kalau nilai sekarang 140–250;
  - tim `26` ke `lib + 0x2E6DCA0` (alamat yang sama dengan *Team selection*
    di mod menu), hanya kalau nilai sekarang 0–30.

  Guard angka itu mencegah penulisan ke memori yang belum diinisialisasi.
  Kalau game menimpa nilainya saat load career, thread langsung menulis ulang,
  jadi tinggi dan tim tetap benar selama game berjalan.

### Penimpaan save (sekali per versi)

Save hanya ditimpa **sekali per versi APK**, ditandai file
`mc_tw170_v2.installed` di folder files aplikasi:

- Kalau penanda belum ada: save lama (kalau ada) di-rename jadi
  `MC TIMBERWOLVES 170.CMG.bak`, lalu save baru disalin dan penanda dibuat.
- Kalau penanda sudah ada: save tidak disentuh lagi, jadi progress MyCareer
  aman.

Ini memperbaiki masalah versi pertama: dulu save lama tidak pernah diganti
kalau file dengan nama yang sama sudah ada, sehingga game bisa membuka save
lama (76ers, ±201 cm).

### Patch kualitas pemain/kaos (v3)

Kualitas model pemain dan kaos secara default dipaksa ke level paling rendah
dan tidak bisa dinaikkan lagi lewat menu Video Settings maupun mod menu,
termasuk saat bermain MyCareer. Nilainya bisa diubah lewat *Pengaturan custom*
di bawah. Tiga patch kecil ditulis langsung ke `.text`
`libnba2k20_clean_opt.so` (offset file = alamat virtual, jadi tidak ada layout
yang bergeser dan offset mod menu tetap valid):

1. `VideoSettings_GetPlayerLod` (`0xf1bdf8`) selalu mengembalikan `1`
   (Player LOD terendah).
2. `GlobalData_SetPlayerLod` (`0xde6c18`) selalu menyimpan `1`, jadi jalur
   aset `_static_hi.iff` (tanpa cloth simulation) yang dipakai, bukan jalur
   cloth-sim. Ini yang membuat kaos tidak lagi memakai simulasi kain.
3. Dialog `PlayerLod == 1` di handler edit tinggi (`0xe9944c`) dilewati,
   supaya patch ini tidak memunculkan popup baru.

Patch hanya mengubah byte instruksi di dalam fungsi yang sudah ada; ukuran
file dan semua offset lain tidak berubah.

### Pengaturan custom (v3)

Nilai patch bisa diatur tanpa mengubah kode, lewat workflow:

1. Buka tab **Actions** → **Build NBA2K20 Save Inject** → **Run workflow**.
2. Pilih:
   - **Player LOD** — `0` = jangan paksa (pakai setting game), `1` = paling
     rendah, `2`–`4` = makin tinggi.
   - **Cloth mode** — `static` = paksa jalur tanpa cloth simulation (paling
     rendah), `default` = ikuti setting video game.
   - **Skip popup** — `yes`/`no`; popup edit tinggi hanya muncul saat
     PlayerLod = 1.
3. Jalankan. Asset `NBA2K20-TIMBERWOLVES-170-v3.apk` di release diperbarui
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
   tambah asset save → `zipalign` → `apksigner`.
3. APK hasil build diunggah ke release `nba2k20-timberwolves-v1`.

Signing memakai AOSP public testkey (`keys/testkey.pk8` + `keys/testkey.x509.pem`),
karena APK yang terpasang di HP memang ditandatangani dengan sertifikat itu
(SHA-256 `a40da80a...bf5dc`). Dengan kunci yang sama, APK bisa dipasang sebagai
**update** di atas aplikasi lama sehingga data game tidak hilang.

## Cara pasang

1. Unduh `NBA2K20-TIMBERWOLVES-170-v3.apk` dari release
   `nba2k20-timberwolves-v1`.
2. Pasang seperti biasa (boleh menimpa aplikasi yang sudah ada).
3. Buka game sekali. Save `MC TIMBERWOLVES 170` langsung ada di daftar save,
   dengan tinggi 170 cm dan tim Timberwolves.

Catatan:

- Kalau mau mulai dari kondisi bersih, uninstall dulu aplikasi lama (data lama
  ikut terhapus), lalu pasang APK ini. OBB 4 GB di folder `Android/obb` tidak
  terhapus oleh uninstall APK, tapi tetap cek sebelum mulai.
- Save lama tetap tersimpan sebagai `MC TIMBERWOLVES 170.CMG.bak` di folder
  files aplikasi (bisa dilihat lewat file manager di mod menu).

## File

| File | Keterangan |
|---|---|
| `assets/mc_tw170.cmg` | save MyCareer yang ditanam (SHA-256 `3f207dc1...4b27e`) |
| `smali/SaveInstaller.smali` | penyalin asset → folder save game + penanda versi |
| `smali/pers/shengsheng/windowmod/AutoFix.smali` | start thread patch memori |
| `smali/pers/shengsheng/windowmod/AutoFix$1.smali` | loop patch tinggi + tim |
| `patch_smali.py` | menambah class di atas + hook `MTDataFilesProvider.onCreate()` |
| `patch_native.py` | patch LOD pemain/kaos di `libnba2k20_clean_opt.so` |
| `build.sh` | seluruh proses build dan signing |
| `keys/` | AOSP testkey (publik) untuk signing |
| `../.github/workflows/build-nba2k20-save-inject.yml` | workflow GitHub Action |

## Batasan

- Hanya untuk APK v98 (`versionCode 98`) dengan package
  `com.t2ksports.nba2k20and`. Base APK lain butuh penyesuaian.
- Patch memori memakai alamat tetap dari mod menu bawaan APK ini. Kalau base
  APK diganti versi lain, alamatnya harus dicek ulang.
- Patch grafis v3 hanya mengubah LOD pemain/kaos. Kalau tinggi MC di layar
  masih terbaca lain, itu masalah terpisah dari patch grafis; file save tetap
  berisi 170,18 cm.
- Verifikasi akhir harus di HP: cek save muncul, kualitas kaos turun dan tetap
  rendah di MyCareer, tim Timberwolves, dan roster 2K25.
