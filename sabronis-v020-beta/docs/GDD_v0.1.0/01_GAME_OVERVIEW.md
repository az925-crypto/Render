# 01 — Game Overview

## Identitas
| Elemen | Nilai |
|---|---|
| Nama | PROJECT SABRONIS |
| Genre | FPS Extraction Shooter |
| Perspektif | First-person |
| Mode | Single-player |
| Ancaman | PvE |
| Setting | Modern conflict fiktif |
| Map | Satu map untuk MVP |
| Engine | Godot 4.x (usulan) |
| Bahasa | GDScript (usulan) |
| Platform | TBD |

## High concept
Pemain adalah operator independen yang memasuki kawasan konflik di negara fiktif Sabronis untuk mencari barang, menyelesaikan kontrak, dan mengekstraksi hasil ekspedisi. Pemain tidak ditugaskan memenangkan perang; fokusnya mengelola risiko dan membangun progres melalui ekspedisi.

## Design pillars
1. Extraction matters: membawa hasil keluar adalah tujuan utama.
2. Meaningful loot: barang punya nilai ekonomi, kegunaan, atau relevansi kontrak.
3. Readable PvE: NPC memberi tantangan yang terbaca dan konsisten.
4. Believable world: lingkungan memperlihatkan jejak kehidupan dan dampak konflik.
5. Controlled scope: satu map dan core loop solid sebelum ekspansi.

## Core loop
`Prepare → Deploy → Explore & Scavenge → Complete Contracts → Extract → Manage Stash → Prepare Again`

### Preparation
Periksa stash, pilih perlengkapan, ambil kontrak.

### Deployment
Muat map, spawn pemain, inisialisasi loot, NPC, objective, dan extraction.

### Raid
Jelajahi map, temukan barang, selesaikan objective, kelola risiko.

### Extraction
Capai titik keluar dan selesaikan proses extraction.

### Post-raid
Hitung hasil, amankan loot sesuai hasil raid, perbarui kontrak, simpan progres.

## MVP — wajib
- Base sederhana.
- Satu map.
- FPS controller.
- Interaction dan loot pickup.
- Inventory dan stash.
- Deployment dan extraction.
- Status raid sukses/gagal.
- NPC PvE minimum.
- Data-driven item.
- Ekonomi sederhana.
- 3–5 kontrak.
- Save/load.
- Post-raid result screen.

## Di luar MVP
Multiplayer, PvP, dedicated server, banyak map, open world, kendaraan yang dapat dikendarai, simulasi perang skala besar, faction simulation kompleks, modding support, dynamic world simulation kompleks.

## Non-goals
Game ini bukan simulator militer atau panduan prosedur tempur nyata. Perilaku combat dan ancaman adalah abstraksi gameplay fiktif.
