# 10 — QA & Risk Register

## QA matrix
| Sistem | Pengujian |
|---|---|
| Player | Movement, camera, collision |
| Interaction | Target dan prompt |
| Loot | Pickup dan item ID |
| Inventory | Stack, kapasitas, transfer |
| Stash | Persistensi |
| Raid | Transisi state |
| Extraction | Sukses/gagal |
| Contract | Progress dan reward |
| Economy | Buy/sell dan currency |
| AI | Navigation dan state |
| Save | Save/load dan versi |
| UI | Layout, input, readability |

## Critical end-to-end test
1. Mulai save baru.
2. Masuk base.
3. Siapkan loadout.
4. Pilih kontrak.
5. Deploy.
6. Ambil item.
7. Selesaikan objective.
8. Extraction.
9. Pastikan loot masuk stash.
10. Simpan.
11. Tutup dan jalankan kembali.
12. Pastikan progres benar.

Uji juga jalur raid gagal dan aturan kehilangan item.

## Risk register
| Risiko | Mitigasi |
|---|---|
| Scope melebar | Kunci MVP |
| Map terlalu besar | Greybox dan uji tempo |
| AI terlalu kompleks | State sederhana |
| Inventory bug | Operasi data tervalidasi dan test |
| Save corruption | Versioning dan backup |
| Aset tidak konsisten | Asset style guide |
| Performa buruk | Profiling sejak awal |
| Dependency antar sistem | Batas modul dan signals |

## Severity
- Critical: save rusak, progres hilang, raid tidak dapat diselesaikan.
- High: duplikasi item, extraction rusak, crash.
- Medium: AI macet sesekali, UI mengganggu.
- Low: detail visual/audio minor.

## Definition of done
Fitur selesai jika acceptance criteria terpenuhi, tidak ada error penting yang diketahui, kasus normal dan edge case utama diuji, data tersimpan bila relevan, UI memberi feedback, tidak merusak sistem lain, dan dokumentasi diperbarui.
