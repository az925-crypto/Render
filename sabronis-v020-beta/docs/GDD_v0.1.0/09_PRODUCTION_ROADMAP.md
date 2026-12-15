# 09 — Production Roadmap

## Strategi
Bangun vertical slice lebih dahulu. Jangan memproduksi seluruh map sebelum core loop terbukti.

## Phase 01 — Project Foundation
Tasks: setup project, folder, main scene, input mapping, game flow, placeholder UI.
Acceptance: project berjalan, scene berpindah, tidak ada error startup.

## Phase 02 — FPS Controller
Tasks: movement, camera look, walking/sprint, crouch, collision, basic animation.
Acceptance: movement stabil, kamera tidak bermasalah, input dapat diatur.

## Phase 03 — Interaction & Loot
Tasks: interaction interface, ItemData, loot object, pickup, container.
Acceptance: item dapat diambil, data benar, ada feedback.

## Phase 04 — Inventory & Stash
Tasks: slot inventory, stack, transfer, stash, item valuation.
Acceptance: item dapat dipindah tanpa duplikasi/kehilangan dan kapasitas tervalidasi.

## Phase 05 — Raid System
Tasks: deployment, raid state, spawn, extraction, success/failure, summary.
Acceptance: satu raid dimulai dan diselesaikan, hasil konsisten.

## Phase 06 — AI & PvE
Tasks: NPC framework, navigation, state machine, health, game feedback, profiling.
Acceptance: NPC bernavigasi, state tidak macet, performa terukur.

## Phase 07 — Economy & Contracts
Tasks: currency, trader, buy/sell, contract data, objective tracking, reward.
Acceptance: kontrak selesai dan transaksi tervalidasi.

## Phase 08 — World Production
Tasks: terrain, lima area, landmark, modular buildings, interior terpilih, lighting, ambience.
Acceptance: map dapat dinavigasi, extraction terbaca, performa terukur.

## Phase 09 — Base & Progression
Tasks: base scene, menu, stash/trader/contract UI, progression, save/load.
Acceptance: progres bertahan setelah game ditutup dan dibuka.

## Phase 10 — Polish & Release
Tasks: UX, audio, optimization, bug fixing, playtesting, packaging.
Acceptance: siklus lengkap stabil dan dapat diulang.

## Milestones
- A: Movement prototype.
- B: Loot prototype.
- C: Extraction prototype.
- D: Vertical slice (area kecil, loot, NPC, extraction, base, save/load).
- E: MVP (satu map dan sistem minimum).

## Definition of MVP
Pemain dapat memulai game, menyiapkan loadout, deploy, menjelajah, mengambil loot, menyelesaikan kontrak, menghadapi PvE, extraction, melihat hasil, menyimpan loot, dan mempertahankan progres setelah restart.
