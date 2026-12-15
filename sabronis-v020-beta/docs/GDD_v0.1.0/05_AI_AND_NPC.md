# 05 — AI & NPC

## Tujuan
AI PvE memberi tantangan yang terbaca dan konsisten. MVP tidak memerlukan simulasi kelompok yang kompleks.

## NPC categories
| NPC | Fungsi |
|---|---|
| Security | NPC penjaga area |
| Patrol | NPC dengan aktivitas area terbatas |
| Hostile | Ancaman gameplay |
| Civilian | Konteks dunia |
| Trader | Interaksi di base |

Mulai dengan satu archetype hostile dan satu non-hostile.

## State machine
`IDLE`, `PATROL`, `AWARE`, `INVESTIGATE`, `ENGAGED`, `RETREAT`, `DISABLED`.

Transisi harus berdasarkan kondisi game yang jelas dan dapat diuji. Combat tetap abstraksi gameplay, bukan reproduksi prosedur tempur nyata.

## Godot components
- `CharacterBody3D`
- `NavigationAgent3D`
- `Area3D`
- `AnimationTree`
- `RayCast3D` jika diperlukan untuk pemeriksaan visibilitas game
- State machine controller

## Scene sketch
```text
AICharacter (CharacterBody3D)
├── CollisionShape3D
├── CharacterModel
│   └── AnimationTree
├── NavigationAgent3D
├── DetectionArea (Area3D)
└── StateController
```

## Data NPC
ID archetype, display name, health gameplay, movement parameters, awareness parameters, animation/audio references, dan loot table reference bila diperlukan.

## Acceptance criteria
- NPC muncul di lokasi valid.
- NPC tidak terus menabrak obstacle.
- NavigationAgent tidak meminta path invalid terus-menerus.
- State berubah secara konsisten.
- NPC tidak aktif di luar kebutuhan.
- AI tidak menyebabkan frame-time spike besar.
