# 03 — Gameplay Systems

## Raid states
`PREPARATION`, `DEPLOYING`, `IN_RAID`, `EXTRACTION_PENDING`, `RAID_SUCCESS`, `RAID_FAILED`, `POST_RAID`.

Kelola state melalui controller terpusat, bukan variabel duplikat di banyak node.

## Preparation & deployment
Pemain memilih loadout dan kontrak. Deployment menginisialisasi Raid ID, waktu mulai, objective, spawn, loot, NPC, dan extraction points.

## Loot categories
| Kategori | Fungsi |
|---|---|
| Electronics | Dijual/kontrak |
| Medical Supplies | Pemulihan dalam game |
| Food & Supplies | Resource konsumsi |
| Industrial Materials | Material kontrak |
| Documents | Objective |
| Valuables | Nilai ekonomi |

## Inventory
MVP menggunakan slot terbatas, stack limit, transfer item, dan kapasitas backpack sederhana. Validasi harus mencegah duplikasi, kehilangan item, stack berlebih, dan item masuk saat kapasitas penuh.

## Stash
Penyimpanan permanen di base untuk loot hasil extraction, pembelian, dan persiapan loadout berikutnya.

## Extraction
Setiap titik memiliki ID, status, kondisi akses, interaksi, durasi proses yang dapat dituning, dan hasil. MVP dapat memakai interaksi dan countdown sederhana.

### Berhasil
Loot diamankan, kontrak diperbarui, reward diberikan, stash diperbarui, progres disimpan.

### Gagal
Loot raid dapat hilang sesuai aturan yang dijelaskan sebelum deployment. Stash permanen tetap aman. Kontrak yang belum selesai dapat dicoba lagi sesuai aturan.

## Economy
Mulai dari currency, harga jual, harga beli, reward kontrak, dan reputasi sederhana. Hindari dynamic pricing di MVP.

## Contracts
Jenis: Recovery (temukan item), Retrieval (ambil dokumen), Supply (kumpulkan persediaan), Exploration (kunjungi area), Delivery (bawa barang keluar).

Status: `NOT_STARTED`, `IN_PROGRESS`, `COMPLETED`, `FAILED`.

## Player condition
Prioritas: health dan stamina. Hydration dan energy adalah fitur lanjutan, hanya ditambahkan jika menghasilkan keputusan gameplay yang berarti.

## Progression
- Money: membeli perlengkapan.
- Reputation: membuka kontrak.
- Stash progression: meningkatkan kapasitas.

## Combat abstraction
Gunakan health/damage, resource ammunition, reload state, weapon switching, recoil sebagai parameter gameplay, hit feedback, dan audio. Semua merupakan sistem fiktif yang ditujukan untuk keseimbangan dan respons game.
