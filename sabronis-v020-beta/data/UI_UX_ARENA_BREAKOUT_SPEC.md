# PROJECT SABRONIS — Tactical Extraction UI/UX Spec (Arena Breakout Inspired)

## 1. Color System & StyleBoxFlat Tokens
- **Panel BG (Primary):** `#121519` (alpha `0.88`)
- **Panel BG (Card/Header):** `#181C22` (alpha `0.92`)
- **Grid Slot BG:** `#0D1014` with 1px border `#2A313B`, `corner_radius = 4px`
- **Primary Tactical Accent (CTA / Active Tab / Raid Value):** `#D95A2B` (hover/pressed `#E86B3A`)
- **Status Colors:** Safe/HP/Extract `#3CC67A`, Danger/KIA `#E04F5F`, Text Primary `#E8ECEF`, Text Muted `#8D98A5`
- **Rarity Accent Bar (3px bottom/left edge + subtle 12% tinted slot glow):**
  - `red` (Jackpot): `#D9383A`
  - `gold` (High-Value): `#E5A93C`
  - `purple` (Rare): `#9B59B6`
  - `white` (Common): `#8D98A5`
- **Mobile Touch Ergonomics:** Minimum touch target `48x48 px` (HUD action buttons `64-78 px`), non-interactive HUD containers MUST keep `mouse_filter = Control.MOUSE_FILTER_IGNORE`.

## 2. Pre-Built UI Assets Included
- **24 Tactical Icons (`res://assets/ui/icons/`):** Pure `#FFFFFF` 128x128 RGBA PNGs — tint dynamically with Godot `modulate`:
  `ic_fire`, `ic_ads`, `ic_reload`, `ic_crouch`, `ic_jump`, `ic_sprint`, `ic_lean_left`, `ic_lean_right`, `ic_backpack`, `ic_map`, `ic_medkit`, `ic_interact_hand`, `ic_search`, `ic_body_hp`, `ic_extract`, `ic_ruble`, `ic_weight`, `ic_cat_weapon`, `ic_cat_attachment`, `ic_cat_ammo`, `ic_cat_loot`, `ic_contract`, `ic_lock`, `ic_close`.
- **58 Real 3D Item Thumbnails (`res://assets/ui/thumbnails/<item_id>.png`):**
  - Weapons (6): `512x256` transparent PNGs (horizontal right-facing)
  - Attachments (26) & Loot (26): `256x256` transparent PNGs (3/4 studio isometric)
  - Referenced directly via `item.icon_path` in `res://data/economy_items.json` and `res://data/thumbnail_manifest.json`.

## 3. Six Core Screens (Preserve Existing 3D Base Hideout!)
1. **3D Base Hideout (Keep 3D scene!):** Add only a slim top status bar (`ic_ruble` balance, Trader Rep Tier, `ic_weight` loadout kg) + floating Interact badge (`ic_interact_hand`) when near the 4 stations.
2. **Deploy Map Screen:** Dark tactical Novigrad map backdrop, left panel = Active Contracts (`ic_contract`), right panel = Loadout value & weight summary + large `#D95A2B` **`DEPLOY`** button at bottom-right.
3. **In-Raid HUD:**
   - Top-left: `ic_body_hp` body silhouette (tinted green/amber/red by HP) + Raid Timer + `Nilai Rampasan` (`₽` in `#D95A2B`).
   - Top-center: Horizontal degree compass (`285 | 300 | NW | 330`) + active Extraction direction marker.
   - Mid-right (context-sensitive):
     - Near loose loot: Compact **`Ambil`** card showing item thumbnail (`icon_path`), rarity bar, item name, and `₽` value (tap row to pick up immediately).
     - Near container/door: Clean tactical pill button `[ic_interact_hand] Nama Container / Pintu`.
   - Bottom-center: Compact quick weapon slots (Primary / Secondary) with `#D95A2B` active underline + large ammo readout.
   - Bottom-left: Joystick + `ic_backpack` & `ic_medkit` quick buttons.
   - Bottom-right: Translucent circular/chamfered icon buttons (`ic_fire`, `ic_ads`, `ic_reload`, `ic_crouch`, `ic_jump`, `ic_map`) — **no plain text boxes**.
4. **Inventory / Stash & Container Looting Split-Screen:**
   - Left column: Equipped Gear slots + Backpack grid + top header showing `Perkiraan Nilai Rampasan (₽)` & `Berat (kg / 70 kg)`.
   - Right column: Stash grid (at Base) OR Container Loot grid (in Raid) with **progressive "Mencari..." search countdown + `ic_search` icon** before revealing hidden items.
   - Every item cell renders its real PNG `icon_path` + rarity accent bar + stack/ammo count.
5. **Gunsmith Modding:** 3D weapon preview center on dark studio backdrop, left panel = Weapon Stats (Recoil Control, Ergonomics, Accuracy, Effective Range), bottom horizontal strip = Attachment Slots with real PNG thumbnails + `#D95A2B` **`SELESAIKAN`** button.
6. **Trader & Raid Summary:**
   - Trader: `Beli / Jual / Kontrak` tabs, left category sidebar (`ic_cat_weapon`, `ic_cat_attachment`, `ic_cat_ammo`, `ic_cat_loot`, `ic_medkit`), item card grid with thumbnails & `₽` price (`ic_lock` if tier locked), click item -> detail modal (`jumlah - 1 +`, `#D95A2B` **`BELI`**).
   - Raid Summary: Dramatic full-screen **`EKSTRAKSI BERHASIL`** (green) or **`GUGUR (KIA)`** (red), raid duration, eliminations, large `#D95A2B` **`Total Nilai Rampasan (₽)`**, and **`LANJUTKAN KE BASE`** button.
