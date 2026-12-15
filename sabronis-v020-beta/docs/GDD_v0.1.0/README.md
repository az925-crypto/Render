# PROJECT SABRONIS — GDD v0.1.0

Dokumentasi desain dan technical blueprint untuk FPS extraction shooter single-player PvE berlatar negara fiktif Sabronis.

## Fondasi
- Genre: FPS Extraction Shooter
- Mode: Single-player
- Ancaman: PvE
- Setting: Modern conflict fiktif
- Map awal: Novigrad Industrial District
- Engine usulan: Godot 4.x + GDScript
- Platform, renderer, durasi raid, dan difficulty: belum dikunci.

## Daftar dokumen
1. `01_GAME_OVERVIEW.md` — visi, pilar desain, scope.
2. `02_WORLD_AND_LORE.md` — dunia, sejarah, kelompok.
3. `03_GAMEPLAY_SYSTEMS.md` — raid, loot, inventory, extraction, ekonomi.
4. `04_MAP_DESIGN.md` — map pertama.
5. `05_AI_AND_NPC.md` — kerangka AI PvE.
6. `06_UI_UX_AUDIO_VISUAL.md` — UI, audio, visual.
7. `07_TECHNICAL_ARCHITECTURE.md` — arsitektur Godot.
8. `08_DATA_AND_SAVE_SCHEMA.md` — data dan save.
9. `09_PRODUCTION_ROADMAP.md` — fase produksi.
10. `10_QA_AND_RISK_REGISTER.md` — QA dan risiko.
11. `DECISIONS.md` — keputusan dan hal yang belum diputuskan.

## Cara mulai
Baca overview dan decisions terlebih dahulu. Kunci target platform sebelum menentukan renderer dan target performa. Bangun vertical slice core loop sebelum memproduksi seluruh map.

**Definition of MVP:** base → deployment → eksplorasi/loot → extraction → hasil raid → stash → save/load.
