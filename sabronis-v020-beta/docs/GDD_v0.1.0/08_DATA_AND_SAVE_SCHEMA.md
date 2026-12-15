# 08 — Data & Save Schema

## Data-driven content
Item, equipment, contract, dan loot table disimpan sebagai Resource terpisah. Gameplay code membaca data, bukan meng-hardcode daftar item di banyak script.

## ItemData example
```gdscript
extends Resource
class_name ItemData

@export var id: String
@export var display_name: String
@export_multiline var description: String
@export var category: String
@export var base_value: int = 0
@export var stack_limit: int = 1
@export var icon: Texture2D
```

ID harus unik dan stabil. Jangan gunakan display name sebagai ID.

## Item instance
```gdscript
{
    "item_id": "electronic_component_01",
    "quantity": 3
}
```

Jika item kelak punya durability atau metadata unik, tambahkan instance ID dan field terkait.

## Sample item catalog
| ID | Nama | Kategori | Nilai contoh |
|---|---|---|---:|
| `electronic_component_01` | Electronic Component | Electronics | 150 |
| `battery_01` | Battery Pack | Electronics | 90 |
| `medical_supply_01` | Medical Supplies | Medical | 120 |
| `food_supply_01` | Food Package | Supplies | 35 |
| `industrial_part_01` | Industrial Part | Materials | 110 |
| `document_01` | Archived Document | Documents | 0 |
| `collectible_01` | Vintage Collectible | Valuables | 250 |

Nilai adalah placeholder balancing.

## Contract data
Field minimal: `id`, `title`, `description`, `issuer_id`, `objective_type`, `target_id`, `required_quantity`, `reward_currency`, `reward_reputation`, `is_repeatable`.

Status: `NOT_STARTED`, `IN_PROGRESS`, `COMPLETED`, `FAILED`.

## Loot table
Field: ID, item entries, weight/chance parameter, quantity range, area tag, container tag. Gunakan seed yang dapat diulang untuk reproduksi bug.

## Save data
```text
SaveData
├── save_version
├── player_progress
├── money
├── reputation
├── stash_items
├── unlocked_contracts
├── completed_contracts
├── settings
└── last_session
```

Simpan ID dan nilai serializable, bukan referensi node scene.

## Save versioning
Sertakan `save_version`. Jika struktur berubah, buat migration function, backup save lama, tangani field yang belum tersedia, dan jangan menghapus save karena satu field tidak dikenal.

## Save safety
- Simpan setelah hasil raid dikonfirmasi.
- Simpan setelah transaksi penting.
- Pertimbangkan file sementara lalu replace.
- Validasi data saat load.
- Tangani file kosong/rusak dengan pesan jelas.

## Economy validation
Currency tidak boleh negatif tanpa desain eksplisit. Transaksi harus atomik. Harga/reward berasal dari data. Item quest dapat punya aturan penjualan khusus.
