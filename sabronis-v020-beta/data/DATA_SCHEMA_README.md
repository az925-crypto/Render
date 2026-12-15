# PROJECT SABRONIS — Game Data Pack (`res://data/`)

Extract folder `data/` langsung ke root proyek Godot `/sdcard/GodotMCP/` (`res://data/`).
Semua `glb_path` dan `item_id` sudah tervalidasi 1:1 terhadap 119 `.glb` di `PROJECT_SABRONIS_FULL_BACKUP_ALL_7_BATCHES.zip`.

- **`res://data/economy_items.json`** — Katalog 58 item (6 senjata + 26 attachment + 26 loot), harga beli/jual (`₽`), berat, ukuran grid, stack limit, trader tier, efek pemakaian, dan aturan raid/bankruptcy.
- **`res://data/trader_catalog.json`** — Profil `npc_trader` (Viktor Kolesnikov), 3 tier reputasi (0 / 150 / 350), dan 8 kontrak progresi (Supply, Recovery, Retrieval, Elimination, Delivery).
- **`res://data/loot_tables.json`** — Tabel spawn berbobot untuk 7 kontainer beranimasi (`cont_*`) dan profil 5 zona Novigrad.
- **`res://data/npc_archetypes.json`** — Statistik HP, armor, kecepatan, jarak deteksi, akurasi, dan pool senjata untuk 5 NPC (`npc_security`, `npc_patrol`, `npc_hostile`, `npc_civilian`, `npc_trader`).
