# 04 — Map Design: Novigrad Industrial District

## Identitas
Kawasan industri di kota Novigrad yang dahulu menjadi pusat produksi dan distribusi barang. Aktivitasnya menurun setelah konflik.

## Target blockout
| Parameter | Target |
|---|---|
| Bentuk | Semi-open |
| Dimensi konseptual | 500 × 500 m |
| Area utama | 5 |
| Extraction | 2–3 |
| Interior | Selektif |
| Cuaca | Cerah, mendung, hujan (bertahap) |

Ukuran adalah target awal dan harus disesuaikan setelah pengujian tempo serta performa.

## Area
1. **Factory Complex:** pabrik dan gudang; tema loot industrial materials/electronics.
2. **Residential Block:** apartemen dan tempat tinggal; tema food/supplies/medical.
3. **Railway Yard:** distribusi barang; tema industrial materials/valuables.
4. **Commercial Street:** toko dan usaha; tema electronics/valuables/supplies.
5. **Outskirts:** transisi kota ke pinggiran dan akses extraction.

## Level design principles
- Area mudah dikenali melalui siluet dan landmark.
- Tidak semua bangunan harus dapat dimasuki.
- Interior yang bisa dimasuki harus punya tujuan.
- Berikan orientasi visual konsisten.
- Hindari area kosong tanpa fungsi.
- Sediakan variasi eksplorasi tanpa membuat map menjadi labirin.
- Extraction harus mudah dipahami.

## Greybox order
1. Terrain dan batas map.
2. Lima area utama.
3. Jalan dan jalur penghubung.
4. Landmark besar.
5. Spawn dan extraction.
6. Uji navigasi dan waktu tempuh.
7. Interior terpilih.
8. Art pass.

## Performance
Gunakan collision proxy, LOD, visibility/occlusion sesuai kebutuhan, batasi objek dinamis, dan ukur performa sejak greybox.
