# 07 — Technical Architecture (Godot 4)

## Technology proposal
| Komponen | Pilihan |
|---|---|
| Engine | Godot 4.x |
| Language | GDScript |
| Physics | Godot Physics |
| Navigation | NavigationServer3D / NavigationAgent3D |
| UI | Control nodes |
| Data | Custom Resource |
| Save | FileAccess + serializable data |
| Audio | AudioStreamPlayer |

Renderer final menunggu keputusan platform dan perangkat minimum.

## Architecture principles
- Scene-based composition.
- Data-driven content.
- Signals untuk event antarsistem.
- Autoload hanya untuk layanan global.
- Pisahkan gameplay state dari UI.
- Hindari dependency melingkar.
- Gunakan ID stabil.
- Save data tidak bergantung pada node aktif.

## Folder structure
```text
PROJECT_SABRONIS/
├── assets/
│   ├── characters/
│   ├── environment/
│   ├── props/
│   ├── animations/
│   ├── audio/
│   ├── textures/
│   └── ui/
├── scenes/
│   ├── main/
│   ├── menu/
│   ├── base/
│   ├── player/
│   ├── ai/
│   ├── world/
│   ├── interactables/
│   ├── loot/
│   ├── inventory/
│   ├── traders/
│   └── extraction/
├── scripts/
│   ├── player/
│   ├── ai/
│   ├── world/
│   ├── inventory/
│   ├── economy/
│   ├── contracts/
│   ├── extraction/
│   └── systems/
├── resources/
│   ├── items/
│   ├── equipment/
│   ├── contracts/
│   └── loot_tables/
├── data/
│   ├── items/
│   ├── traders/
│   └── progression/
├── tests/
└── project.godot
```

## Scene sketches
### Main
```text
Main
├── GameManager
├── WorldEnvironment
├── AudioManager
├── UIManager
└── CurrentScene
```

### Player
```text
Player (CharacterBody3D)
├── CollisionShape3D
├── CharacterModel
│   └── AnimationTree
├── CameraPivot
│   └── Camera3D
├── InteractionRay
└── Audio
```

### Loot
```text
LootObject (StaticBody3D)
├── MeshInstance3D
├── CollisionShape3D
├── InteractionArea
└── ItemReference
```

## Autoload proposal
| Autoload | Tanggung jawab |
|---|---|
| GameManager | Flow dan status game |
| InventoryManager | Operasi inventory |
| EconomyManager | Currency dan transaksi |
| ContractManager | Status kontrak |
| SaveManager | Save/load |
| AudioManager | Audio global |

Komponen yang hanya relevan pada satu scene tetap lokal.

## Module boundaries
- `RaidManager`: state satu raid.
- `PlayerController`: input dan pergerakan.
- `InteractionController`: interaksi dunia.
- `InventoryManager`: item yang dibawa.
- `StashService`: penyimpanan permanen.
- `ContractManager`: objective dan reward.
- `ExtractionController`: proses extraction.
- `SaveManager`: serialisasi progres.

## Signals
Contoh: `raid_started`, `item_picked_up`, `inventory_changed`, `contract_progressed`, `extraction_started`, `raid_completed`, `raid_failed`, `stash_changed`, `save_completed`.

## Scene loading
Pisahkan scene menu, base, raid map, dan post-raid. Pastikan transisi tidak menggandakan singleton atau mempertahankan node raid yang seharusnya dibuang.

## Performance
Mulai dari greybox, gunakan collision proxy dan LOD, batasi NPC aktif, hindari physics object berlebihan, profiling dengan Godot, dan tetapkan target FPS setelah platform dipilih.
