extends CanvasLayer
class_name TacticalHUD

## Arena Breakout-inspired Tactical HUD for Android Multi-Touch + Keyboard/Mouse fallback.
## Preserves all public APIs, node paths (TopCenterNPCControls/BtnAIToggle), and non-blocking filters.

@onready var joystick: SabronisVirtualJoystick = $JoystickTouchArea
@onready var scope_overlay: SabronisScopeOverlay = $ScopeOverlay
@onready var crosshair: Control = $Crosshair
@onready var hit_marker: Label = $HitMarker
@onready var hit_info_label: Label = $HitInfoLabel
@onready var fumble_label: Label = $FumbleLabel
@onready var interact_toast_label: Label = $InteractToastLabel
@onready var btn_interact: Button = $BtnInteract
@onready var weapon_label: Label = $WeaponInfoPanel/Margin/VBox/WeaponLabel
@onready var ammo_label: Label = $WeaponInfoPanel/Margin/VBox/AmmoLabel
@onready var stress_label: Label = $StressPanel/Margin/VBox/StressLabel
@onready var stress_bar: ProgressBar = $StressPanel/Margin/VBox/StressBar
@onready var hp_label: Label = $ConditionPanel/Margin/VBox/HpLabel
@onready var hp_bar: ProgressBar = $ConditionPanel/Margin/VBox/HpBar
@onready var stam_bar: ProgressBar = $ConditionPanel/Margin/VBox/StamBar

@onready var btn_fire: SabronisTouchActionButton = $RightControls/BtnFire
@onready var btn_ads: SabronisTouchActionButton = $RightControls/BtnADS
@onready var btn_jump: SabronisTouchActionButton = $RightControls/BtnJump
@onready var btn_sprint: SabronisTouchActionButton = $BtnSprint
@onready var btn_reload: SabronisTouchActionButton = $RightControls/BtnReload
@onready var btn_crouch: SabronisTouchActionButton = $RightControls/BtnCrouch
@onready var btn_inventory: Button = $TopRightControls/BtnInventory
@onready var btn_switch: Button = $TopRightControls/BtnSwitch
@onready var btn_gunsmith: Button = $TopRightControls/BtnGunsmith
@onready var btn_map: Button = get_node_or_null("TopRightControls/BtnMap") as Button
@onready var btn_ai_toggle: Button = $TopCenterNPCControls/BtnAIToggle
@onready var btn_respawn_npc: Button = $TopCenterNPCControls/BtnRespawnNPC

@export var player_path: NodePath
@export var gunsmith_path: NodePath
@export var inventory_path: NodePath
@export var npc_zone_path: NodePath
@export var trader_path: NodePath
@export var deploy_path: NodePath
@export var raid_summary_path: NodePath
@export var map_path: NodePath

@onready var raid_timer_label: Label = get_node_or_null("RaidTimerLabel") as Label
@onready var extract_banner: Label = get_node_or_null("ExtractBanner") as Label
@onready var top_center_npc: Control = get_node_or_null("TopCenterNPCControls") as Control

var _player: PlayerController
var _gunsmith: GunsmithOverlay
var _inventory: SabronisInventoryOverlay
var _npc_zone: Node
var _trader: SabronisTraderOverlay
var _deploy: SabronisDeployOverlay
var _raid_summary: SabronisRaidSummaryOverlay
var _map_overlay: SabronisTacticalMapOverlay

var _hit_timer: float = 0.0
var _hit_info_timer: float = 0.0
var _fumble_timer: float = 0.0
var _toast_timer: float = 0.0
var _hit_cross: Control
var _hit_cross_col: Color = Color.WHITE
var _damage_vignette: TextureRect
var _damage_flash: float = 0.0
var _last_timer_sec: int = -1
var _last_hud_money: int = -1
var _last_hud_mode: String = ""
var _last_hud_tier: String = ""
var _last_loot_val: int = -1
var _last_base_kg: float = -1.0
var _applied_session_mode: String = ""
var _hud_input_buttons: Array = []
var _last_gameplay_active: int = -1
var _base_status_poll_t: float = 0.0
var _last_compass_yaw_deg: float = -9999.0
var _last_compass_pos: Vector3 = Vector3(1e6, 1e6, 1e6)
var _last_compass_size: Vector2 = Vector2.ZERO

# New Arena Breakout HUD Nodes
var _base_bar: PanelContainer
var _base_money_lbl: Label
var _base_tier_lbl: Label
var _base_weight_lbl: Label

var _raid_top_left: PanelContainer
var _body_hp_icon: TextureRect
var _raid_hp_bar: ProgressBar
var _raid_stam_bar: ProgressBar
var _raid_stress_lbl: Label
var _raid_clock_lbl: Label
var _raid_loot_lbl: Label

var _compass_panel: PanelContainer
var _compass_canvas: Control
var _extract_zones: Array[SabronisExtractionZone] = []

var _interact_host: Control
var _ambil_card_btn: Button
var _ambil_thumb: TextureRect
var _ambil_rarity_bar: ColorRect
var _ambil_name_lbl: Label
var _ambil_val_lbl: Label
var _interact_pill_btn: Button
var _interact_pill_lbl: Label

var _weapon_bar: PanelContainer
var _wpn_thumb: TextureRect
var _wpn_name_lbl: Label
var _wpn_ammo_lbl: Label
var _wpn_mode_lbl: Label
var _wpn_slot_btns: Dictionary = {} # slot_name -> Button
var _wpn_slot_thumbs: Dictionary = {} # slot_name -> TextureRect
var _wpn_slot_bars: Dictionary = {} # slot_name -> ColorRect

var _btn_hud_backpack: SabronisTouchActionButton
var _btn_hud_medkit: SabronisTouchActionButton
var _btn_hud_map: SabronisTouchActionButton
var _btn_lean_left: SabronisTouchActionButton
var _btn_lean_right: SabronisTouchActionButton
var _local_lean_fallback: int = 0

# Phase 11: 7-Limb Paper Doll, Status Icons, PRONE button, Timed Med Bar
var _paper_doll: Control
var _limb_state_cache: Dictionary = {}
var _status_icons_row: HBoxContainer
var _ic_bleed: TextureRect
var _ic_fracture: TextureRect
var _ic_painkiller_wrap: HBoxContainer
var _ic_painkiller: TextureRect
var _lbl_painkiller: Label
var _ic_armor_broken: TextureRect
var _btn_prone: SabronisTouchActionButton
var _med_action_panel: PanelContainer
var _med_action_lbl: Label
var _med_action_bar: ProgressBar
var _med_cancel_btn: Button

var _current_hp: float = 100.0
var _current_max_hp: float = 100.0
var _current_stam: float = 100.0
var _current_max_stam: float = 100.0

const SettingsOverlayScript := preload("res://scripts/ui/settings_overlay.gd")
const HudLayoutEditorScript := preload("res://scripts/ui/hud_layout_editor.gd")

var _settings_layer: CanvasLayer
var _settings_overlay: Control
var _hud_editor: Control
var _btn_settings: Button
var _fps_label: Label
var _beta_version_label: Label
var _fps_accum_t: float = 0.0
var _hud_default_state: Dictionary = {}

# Phase 14.5: Directional Footstep & Gunshot Sound Radar HUD
const SOUND_RADAR_MAX_BLIPS := 8
const SOUND_RADAR_RADIUS_PX := 124.0
var _sound_radar_canvas: Control = null
var _sound_blips: Array[Dictionary] = []
var _sound_radar_had_blips: bool = false
var _perf_core: Object = null
var _radar_pos_buf := PackedVector3Array()
var _radar_typ_buf := PackedInt32Array()
var _radar_rad_buf := PackedFloat32Array()
var _radar_redraw_accum: float = 0.0
static var GUN_WAVE_PROFILE := PackedFloat32Array([0.22, 0.45, 0.36, 0.78, 0.56, 1.0, 0.56, 0.78, 0.36, 0.45, 0.22])
static var STEP_WAVE_PROFILE := PackedFloat32Array([0.18, 0.36, 0.58, 0.80, 1.0, 0.80, 0.58, 0.36, 0.18])
var _bot_subtitle_panel: PanelContainer = null
var _bot_subtitle_label: Label = null
var _bot_subtitle_timer: float = 0.0
var _bot_subtitle_duration: float = 2.5


func _ready() -> void:
	_player = get_node_or_null(player_path) as PlayerController
	_gunsmith = get_node_or_null(gunsmith_path) as GunsmithOverlay
	_inventory = get_node_or_null(inventory_path) as SabronisInventoryOverlay
	_npc_zone = get_node_or_null(npc_zone_path)
	_trader = get_node_or_null(trader_path) as SabronisTraderOverlay
	_deploy = get_node_or_null(deploy_path) as SabronisDeployOverlay
	_raid_summary = get_node_or_null(raid_summary_path) as SabronisRaidSummaryOverlay
	_map_overlay = get_node_or_null(map_path) as SabronisTacticalMapOverlay

	_build_arena_hud()
	if ClassDB.class_exists(&"SabronisPerfCore"):
		_perf_core = ClassDB.instantiate(&"SabronisPerfCore")
	_build_sound_radar_hud()
	_build_bot_subtitle_hud()
	if SabronisAudio and SabronisAudio.has_signal("sound_radar_event") and not SabronisAudio.sound_radar_event.is_connected(register_sound_blip):
		SabronisAudio.sound_radar_event.connect(register_sound_blip)
	if SabronisAudio and SabronisAudio.has_signal("bot_subtitle_emitted") and not SabronisAudio.bot_subtitle_emitted.is_connected(show_bot_subtitle):
		SabronisAudio.bot_subtitle_emitted.connect(show_bot_subtitle)
	_hud_input_buttons = [btn_fire, btn_ads, btn_jump, btn_reload, btn_crouch, _btn_prone, btn_sprint, _btn_hud_backpack, _btn_hud_medkit, _btn_hud_map, _btn_lean_left, _btn_lean_right]
	_cache_extraction_zones()

	if top_center_npc:
		# Phase 15 Open Beta: hide internal AI debug toggle banner from player HUD
		top_center_npc.visible = false

	_apply_session_mode_visibility()

	if _player:
		_player.joystick = joystick
		_player.tactical_hud = self
		_player.ammo_changed.connect(_on_ammo_changed)
		_player.weapon_switched.connect(_on_weapon_switched)
		_player.target_hit.connect(_on_target_hit)
		if _player.has_signal("target_killed"):
			_player.connect("target_killed", _on_target_killed)
		if _player.has_signal("player_damaged"):
			_player.connect("player_damaged", _on_player_damaged)
		_player.ads_changed.connect(_on_ads_changed)
		_player.scope_overlay_changed.connect(_on_scope_overlay_changed)
		_player.crouch_changed.connect(_on_crouch_changed)
		if _player.has_signal("prone_changed"):
			_player.connect("prone_changed", _on_prone_changed)
		if _player.has_signal("med_action_progress"):
			_player.connect("med_action_progress", _on_med_action_progress)
		_player.sprint_changed.connect(_on_sprint_changed)
		if _player.has_signal("lean_changed"):
			_player.connect("lean_changed", _on_lean_changed)
		if _player.has_method("get_lean_dir"):
			_on_lean_changed(int(_player.call("get_lean_dir")))
		_player.condition_changed.connect(_on_condition_changed)
		if _player.has_signal("interact_target_changed"):
			_player.interact_target_changed.connect(_on_interact_target_changed)
		_player.interactable_focused.connect(_on_interactable_focused)
		_player.interact_feedback.connect(_on_interact_feedback)
		_player.container_opened.connect(_on_container_opened)
		_player.station_ui_requested.connect(_on_station_ui_requested)
		_player.kia_triggered.connect(show_raid_summary)
		if _player.has_signal("death_cinematic_started") and not _player.is_connected("death_cinematic_started", _on_death_cinematic_started):
			_player.connect("death_cinematic_started", _on_death_cinematic_started)
		if _player.has_signal("inspect_banner_changed") and not _player.is_connected("inspect_banner_changed", _on_inspect_banner_changed):
			_player.connect("inspect_banner_changed", _on_inspect_banner_changed)
		if _player.has_signal("stim_flash_triggered") and not _player.is_connected("stim_flash_triggered", _on_stim_flash_triggered):
			_player.connect("stim_flash_triggered", _on_stim_flash_triggered)

		_on_condition_changed(_player.hp, _player.max_hp, _player.stamina, _player.max_stamina)

		if _player.get("limb_health") != null:
			var lh: Node = _player.get("limb_health")
			if lh.has_signal("limbs_changed"):
				lh.connect("limbs_changed", _on_limbs_changed)
			if lh.has_signal("status_changed"):
				lh.connect("status_changed", _on_status_changed)
			if lh.has_method("get_limbs_snapshot"):
				_on_limbs_changed(lh.call("get_limbs_snapshot"), _player.hp, _player.max_hp)
			if lh.has_method("get_status_flags"):
				_on_status_changed(lh.call("get_status_flags"))

		if _player.operator_stress:
			_player.operator_stress.stress_changed.connect(_on_stress_changed)
			_on_stress_changed(_player.operator_stress.stress, _player.operator_stress.tremor_tier)

		if _player.weapon_assembler:
			_player.weapon_assembler.reload_fumble_triggered.connect(_on_reload_fumble_triggered)
			if _player.weapon_assembler.current_weapon_data:
				var stats: Dictionary = _player.weapon_assembler.final_stats
				_on_weapon_switched(_player.weapon_assembler.current_weapon_data.id, stats)
				_on_ammo_changed(_player.get_current_ammo(), int(stats.get("mag_capacity", 30)))

	if InventoryManager:
		if not InventoryManager.inventory_changed.is_connected(_refresh_loot_and_meds):
			InventoryManager.inventory_changed.connect(_refresh_loot_and_meds)
		if not InventoryManager.economy_changed.is_connected(_on_economy_changed):
			InventoryManager.economy_changed.connect(_on_economy_changed)
	if GameState and not GameState.loadout_changed.is_connected(_refresh_loot_and_meds):
		GameState.loadout_changed.connect(_refresh_loot_and_meds)
	if GameState and not GameState.raid_state_changed.is_connected(_apply_session_mode_visibility):
		GameState.raid_state_changed.connect(_apply_session_mode_visibility)

	if _gunsmith and _player:
		_gunsmith.setup(_player)
		_gunsmith.visible = false

	if _inventory and _player:
		_inventory.setup(_player)
		_inventory.toast_requested.connect(_on_interact_feedback)
		if _inventory.has_signal("gunsmith_requested") and not _inventory.gunsmith_requested.is_connected(_on_inventory_gunsmith_requested):
			_inventory.gunsmith_requested.connect(_on_inventory_gunsmith_requested)
		if _inventory.has_signal("inspect_requested") and not _inventory.inspect_requested.is_connected(_on_inventory_inspect_requested):
			_inventory.inspect_requested.connect(_on_inventory_inspect_requested)
		_inventory.visible = false

	if _trader and _player:
		_trader.setup(_player)
		_trader.toast_requested.connect(_on_interact_feedback)
		_trader.visible = false

	if _deploy and _player:
		_deploy.setup(_player)
		_deploy.toast_requested.connect(_on_interact_feedback)
		_deploy.visible = false

	if _raid_summary:
		_raid_summary.visible = false
	_build_phase13_14_overlays()

	if _map_overlay and _player:
		_map_overlay.setup(_player)
		_map_overlay.visible = false

	var s_mgr := get_node_or_null("/root/SabronisSettings")
	if s_mgr:
		if not s_mgr.settings_changed.is_connected(_apply_hud_settings):
			s_mgr.settings_changed.connect(_apply_hud_settings)
		_apply_hud_settings()

	if extract_banner:
		extract_banner.visible = false

	_enforce_hud_filters(self)
	_connect_buttons()
	_refresh_loot_and_meds()
	hit_marker.visible = false
	hit_info_label.visible = false
	fumble_label.visible = false
	interact_toast_label.visible = false
	btn_interact.visible = false

	_settings_layer = CanvasLayer.new()
	_settings_layer.name = "SettingsLayer"
	_settings_layer.layer = 16
	add_child(_settings_layer)
	_settings_overlay = SettingsOverlayScript.new()
	_settings_overlay.name = "SettingsOverlay"
	_settings_overlay.visible = false
	_settings_overlay.call("setup", _player)
	_settings_overlay.toast_requested.connect(_on_interact_feedback)
	_settings_overlay.hud_editor_requested.connect(_on_hud_editor_requested)
	_settings_layer.add_child(_settings_overlay)

	_hud_editor = HudLayoutEditorScript.new()
	_hud_editor.name = "HudLayoutEditor"
	_hud_editor.visible = false
	_hud_editor.call("setup", _player)
	_hud_editor.editor_saved.connect(_on_hud_editor_saved)
	_hud_editor.editor_cancelled.connect(_on_hud_editor_cancelled)
	_settings_layer.add_child(_hud_editor)

	if s_mgr:
		if s_mgr.has_signal("hud_layout_changed") and not s_mgr.hud_layout_changed.is_connected(_apply_hud_layout):
			s_mgr.hud_layout_changed.connect(_apply_hud_layout)
		_apply_hud_settings()
	if get_viewport() and not get_viewport().size_changed.is_connected(_apply_hud_layout):
		get_viewport().size_changed.connect(_apply_hud_layout)
	call_deferred("_init_hud_layout_support")


func _build_arena_hud() -> void:
	var hud_theme := SabronisUITheme.build_theme()
	var f_bold := SabronisUITheme.font_bold()
	var f_reg := SabronisUITheme.font_regular()

	# Hide legacy clutter panels; keep node paths alive for compatibility
	for legacy_name in ["WeaponInfoPanel", "StressPanel", "ConditionPanel", "RaidTimerLabel"]:
		var legacy_node := get_node_or_null(legacy_name) as Control
		if legacy_node:
			legacy_node.visible = false

	for lbl_node in [hit_marker, hit_info_label, fumble_label, interact_toast_label, extract_banner]:
		if lbl_node:
			lbl_node.theme = hud_theme
			if f_bold:
				lbl_node.add_theme_font_override("font", f_bold)

	# Fullscreen Damage & Low-HP Vignette (non-blocking, beneath HUD controls)
	_damage_vignette = TextureRect.new()
	_damage_vignette.name = "DamageVignette"
	_damage_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_damage_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_damage_vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_damage_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	var vgrad := Gradient.new()
	vgrad.colors = PackedColorArray([
		Color(0.851, 0.220, 0.227, 0.0),
		Color(0.851, 0.220, 0.227, 0.0),
		Color(0.851, 0.220, 0.227, 0.88)
	])
	vgrad.offsets = PackedFloat32Array([0.0, 0.48, 1.0])
	var vtex := GradientTexture2D.new()
	vtex.gradient = vgrad
	vtex.fill = GradientTexture2D.FILL_RADIAL
	vtex.fill_from = Vector2(0.5, 0.5)
	vtex.fill_to = Vector2(1.0, 1.0)
	vtex.width = 128
	vtex.height = 128
	_damage_vignette.texture = vtex
	_damage_vignette.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_damage_vignette.visible = false
	add_child(_damage_vignette)
	move_child(_damage_vignette, 0)

	# Crisp Tactical X-Cross Hitmarker (0.12s flash)
	_hit_cross = Control.new()
	_hit_cross.name = "TacticalHitCross"
	_hit_cross.set_anchors_preset(Control.PRESET_CENTER)
	_hit_cross.offset_left = -20.0
	_hit_cross.offset_top = -20.0
	_hit_cross.offset_right = 20.0
	_hit_cross.offset_bottom = 20.0
	_hit_cross.pivot_offset = Vector2(20.0, 20.0)
	_hit_cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hit_cross.visible = false
	_hit_cross.draw.connect(_on_hit_cross_draw)
	add_child(_hit_cross)

	# Restyle TopRightControls (Base & Firing Range quick buttons) & add Settings button
	var top_right := get_node_or_null("TopRightControls") as Control
	if top_right:
		top_right.theme = hud_theme
		top_right.offset_left = -456.0
		top_right.offset_right = -92.0
		SabronisUITheme.style_button(btn_inventory, SabronisUITheme.COL_CARD, SabronisUITheme.COL_SLOT_BORDER, Color(0.15, 0.18, 0.22), 0)
		btn_inventory.icon = SabronisUITheme.icon("ic_backpack")
		btn_inventory.expand_icon = true
		btn_inventory.text = "STASH"
		btn_inventory.custom_minimum_size = Vector2(114, 52)
		btn_inventory.add_theme_font_size_override("font_size", 17)

		SabronisUITheme.style_button(btn_gunsmith, SabronisUITheme.COL_CARD, SabronisUITheme.COL_SLOT_BORDER, Color(0.15, 0.18, 0.22), 0)
		btn_gunsmith.icon = SabronisUITheme.icon("ic_cat_weapon")
		btn_gunsmith.expand_icon = true
		btn_gunsmith.text = "MODS"
		btn_gunsmith.custom_minimum_size = Vector2(114, 52)
		btn_gunsmith.add_theme_font_size_override("font_size", 17)

		SabronisUITheme.style_button(btn_switch, SabronisUITheme.COL_CARD, SabronisUITheme.COL_SLOT_BORDER, Color(0.15, 0.18, 0.22), 0)
		btn_switch.text = "WEAPON"
		btn_switch.custom_minimum_size = Vector2(112, 52)
		btn_switch.add_theme_font_size_override("font_size", 17)

		if btn_map:
			SabronisUITheme.style_button(btn_map, SabronisUITheme.COL_CARD, SabronisUITheme.COL_SLOT_BORDER, Color(0.15, 0.18, 0.22), 0)
			btn_map.icon = SabronisUITheme.icon("ic_map")
			btn_map.expand_icon = true
			btn_map.text = "MAP"
			btn_map.custom_minimum_size = Vector2(102, 52)
			btn_map.add_theme_font_size_override("font_size", 17)

	if btn_ai_toggle:
		SabronisUITheme.style_button(btn_ai_toggle, SabronisUITheme.COL_CARD, SabronisUITheme.COL_SLOT_BORDER, Color(0.15, 0.18, 0.22), 0)
		btn_ai_toggle.custom_minimum_size = Vector2(138, 48)
		btn_ai_toggle.add_theme_font_size_override("font_size", 16)
	if btn_respawn_npc:
		SabronisUITheme.style_button(btn_respawn_npc, SabronisUITheme.COL_CARD, SabronisUITheme.COL_SLOT_BORDER, Color(0.15, 0.18, 0.22), 0)
		btn_respawn_npc.custom_minimum_size = Vector2(138, 48)
		btn_respawn_npc.add_theme_font_size_override("font_size", 16)
	if top_center_npc:
		top_center_npc.theme = hud_theme
		top_center_npc.offset_top = 108.0
		top_center_npc.offset_bottom = 152.0

	if extract_banner:
		extract_banner.add_theme_color_override("font_color", SabronisUITheme.COL_SAFE)
		extract_banner.offset_top = 156.0
		extract_banner.offset_bottom = 194.0

	if interact_toast_label:
		interact_toast_label.offset_top = 78.0
		interact_toast_label.offset_bottom = 110.0

	# 1. Slim Base Hideout Top Status Bar (sharp 0px military strip)
	_base_bar = PanelContainer.new()
	_base_bar.name = "BaseStatusBar"
	_base_bar.theme = hud_theme
	_base_bar.anchor_left = 0.0
	_base_bar.anchor_top = 0.0
	_base_bar.offset_left = 18.0
	_base_bar.offset_top = 14.0
	_base_bar.offset_right = 600.0
	_base_bar.offset_bottom = 64.0
	_base_bar.add_theme_stylebox_override("panel", SabronisUITheme.make_panel(SabronisUITheme.COL_HEADER, SabronisUITheme.COL_HEADER_BORDER, 0, 1, 14, 8))
	add_child(_base_bar)

	var base_hbox := HBoxContainer.new()
	base_hbox.add_theme_constant_override("separation", 16)
	_base_bar.add_child(base_hbox)

	var r_row := HBoxContainer.new()
	r_row.add_theme_constant_override("separation", 8)
	r_row.add_child(SabronisUITheme.make_icon_rect("ic_ruble", Vector2(22, 22), SabronisUITheme.COL_ACCENT))
	_base_money_lbl = Label.new()
	_base_money_lbl.text = "35.000"
	_base_money_lbl.add_theme_font_size_override("font_size", 20)
	_base_money_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_TEXT)
	if f_bold:
		_base_money_lbl.add_theme_font_override("font", f_bold)
	r_row.add_child(_base_money_lbl)
	base_hbox.add_child(r_row)

	var sep1 := ColorRect.new()
	sep1.custom_minimum_size = Vector2(1, 24)
	sep1.color = SabronisUITheme.COL_SLOT_BORDER
	base_hbox.add_child(sep1)

	_base_tier_lbl = Label.new()
	_base_tier_lbl.text = "Tier 1 — Recruit"
	_base_tier_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_base_tier_lbl.add_theme_font_size_override("font_size", 17)
	_base_tier_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_SAFE)
	base_hbox.add_child(_base_tier_lbl)

	var sep2 := ColorRect.new()
	sep2.custom_minimum_size = Vector2(1, 24)
	sep2.color = SabronisUITheme.COL_SLOT_BORDER
	base_hbox.add_child(sep2)

	var w_row := HBoxContainer.new()
	w_row.add_theme_constant_override("separation", 6)
	w_row.add_child(SabronisUITheme.make_icon_rect("ic_weight", Vector2(18, 18), SabronisUITheme.COL_MUTED))
	_base_weight_lbl = Label.new()
	_base_weight_lbl.text = "0.00 kg"
	_base_weight_lbl.add_theme_font_size_override("font_size", 16)
	_base_weight_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_MUTED)
	w_row.add_child(_base_weight_lbl)
	base_hbox.add_child(w_row)

	# 2. In-Raid Top-Left Condition + Timer + Loot Value Panel (~1.35x scale, light semi-transparent)
	_raid_top_left = PanelContainer.new()
	_raid_top_left.name = "RaidTopLeftPanel"
	_raid_top_left.theme = hud_theme
	_raid_top_left.anchor_left = 0.0
	_raid_top_left.anchor_top = 0.0
	_raid_top_left.offset_left = 18.0
	_raid_top_left.offset_top = 14.0
	_raid_top_left.offset_right = 372.0
	_raid_top_left.offset_bottom = 162.0
	_raid_top_left.add_theme_stylebox_override("panel", SabronisUITheme.make_panel(Color(0.063, 0.075, 0.090, 0.56), Color(1.0, 1.0, 1.0, 0.16), 0, 1, 14, 10))
	add_child(_raid_top_left)

	var tl_vbox := VBoxContainer.new()
	tl_vbox.add_theme_constant_override("separation", 8)
	_raid_top_left.add_child(tl_vbox)

	var hp_row := HBoxContainer.new()
	hp_row.add_theme_constant_override("separation", 10)
	_body_hp_icon = SabronisUITheme.make_icon_rect("ic_body_hp", Vector2(48, 48), SabronisUITheme.COL_SAFE)
	_body_hp_icon.visible = false
	hp_row.add_child(_body_hp_icon)

	_paper_doll = Control.new()
	_paper_doll.name = "PaperDoll7Limb"
	_paper_doll.custom_minimum_size = Vector2(54, 72)
	_paper_doll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paper_doll.draw.connect(_on_paper_doll_draw)
	hp_row.add_child(_paper_doll)

	var bars_vbox := VBoxContainer.new()
	bars_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bars_vbox.add_theme_constant_override("separation", 5)
	hp_row.add_child(bars_vbox)

	_raid_hp_bar = ProgressBar.new()
	_raid_hp_bar.custom_minimum_size = Vector2(0, 12)
	_raid_hp_bar.max_value = 100.0
	_raid_hp_bar.value = 100.0
	_raid_hp_bar.show_percentage = false
	_raid_hp_bar.add_theme_stylebox_override("background", SabronisUITheme.make_hp_bar_frame_style())
	_raid_hp_bar.add_theme_stylebox_override("fill", SabronisUITheme.make_panel(SabronisUITheme.COL_SAFE, Color.TRANSPARENT, 0, 0))
	bars_vbox.add_child(_raid_hp_bar)

	_raid_stam_bar = ProgressBar.new()
	_raid_stam_bar.custom_minimum_size = Vector2(0, 7)
	_raid_stam_bar.max_value = 100.0
	_raid_stam_bar.value = 100.0
	_raid_stam_bar.show_percentage = false
	_raid_stam_bar.add_theme_stylebox_override("background", SabronisUITheme.make_hp_bar_frame_style())
	_raid_stam_bar.add_theme_stylebox_override("fill", SabronisUITheme.make_panel(Color(0.36, 0.72, 0.92), Color.TRANSPARENT, 0, 0))
	bars_vbox.add_child(_raid_stam_bar)

	_raid_stress_lbl = Label.new()
	_raid_stress_lbl.text = "CALM (0%)"
	_raid_stress_lbl.add_theme_font_size_override("font_size", 15)
	_raid_stress_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_TEXT)
	if f_bold:
		_raid_stress_lbl.add_theme_font_override("font", f_bold)
	bars_vbox.add_child(_raid_stress_lbl)

	_status_icons_row = HBoxContainer.new()
	_status_icons_row.name = "StatusIconsRow"
	_status_icons_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_icons_row.add_theme_constant_override("separation", 6)
	bars_vbox.add_child(_status_icons_row)

	_ic_bleed = TextureRect.new()
	_ic_bleed.custom_minimum_size = Vector2(22, 22)
	_ic_bleed.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ic_bleed.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_ic_bleed.texture = load("res://assets/ui/icons/ic_bleed.png")
	_ic_bleed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ic_bleed.visible = false
	_status_icons_row.add_child(_ic_bleed)

	_ic_fracture = TextureRect.new()
	_ic_fracture.custom_minimum_size = Vector2(22, 22)
	_ic_fracture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ic_fracture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_ic_fracture.texture = load("res://assets/ui/icons/ic_fracture.png")
	_ic_fracture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ic_fracture.visible = false
	_status_icons_row.add_child(_ic_fracture)

	_ic_painkiller_wrap = HBoxContainer.new()
	_ic_painkiller_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ic_painkiller_wrap.add_theme_constant_override("separation", 3)
	_ic_painkiller_wrap.visible = false
	_status_icons_row.add_child(_ic_painkiller_wrap)

	_ic_painkiller = TextureRect.new()
	_ic_painkiller.custom_minimum_size = Vector2(22, 22)
	_ic_painkiller.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ic_painkiller.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_ic_painkiller.texture = load("res://assets/ui/icons/ic_painkiller.png")
	_ic_painkiller.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ic_painkiller_wrap.add_child(_ic_painkiller)

	_lbl_painkiller = Label.new()
	_lbl_painkiller.text = "0s"
	_lbl_painkiller.add_theme_font_size_override("font_size", 15)
	_lbl_painkiller.add_theme_color_override("font_color", Color("#7FE0FF"))
	_lbl_painkiller.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if f_bold:
		_lbl_painkiller.add_theme_font_override("font", f_bold)
	_ic_painkiller_wrap.add_child(_lbl_painkiller)

	_ic_armor_broken = TextureRect.new()
	_ic_armor_broken.custom_minimum_size = Vector2(22, 22)
	_ic_armor_broken.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ic_armor_broken.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_ic_armor_broken.texture = load("res://assets/ui/icons/ic_armor_broken.png")
	_ic_armor_broken.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ic_armor_broken.visible = false
	_status_icons_row.add_child(_ic_armor_broken)

	tl_vbox.add_child(hp_row)

	var meta_row := HBoxContainer.new()
	meta_row.add_theme_constant_override("separation", 12)
	_raid_clock_lbl = Label.new()
	_raid_clock_lbl.text = "20:00"
	_raid_clock_lbl.add_theme_font_size_override("font_size", 22)
	_raid_clock_lbl.add_theme_color_override("font_color", Color.WHITE)
	if f_bold:
		_raid_clock_lbl.add_theme_font_override("font", f_bold)
	meta_row.add_child(_raid_clock_lbl)

	var loot_wrap := HBoxContainer.new()
	loot_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	loot_wrap.alignment = BoxContainer.ALIGNMENT_END
	loot_wrap.add_theme_constant_override("separation", 6)
	loot_wrap.add_child(SabronisUITheme.make_icon_rect("ic_ruble", Vector2(20, 20), SabronisUITheme.COL_ACCENT))
	_raid_loot_lbl = Label.new()
	_raid_loot_lbl.text = "0"
	_raid_loot_lbl.add_theme_font_size_override("font_size", 22)
	_raid_loot_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_ACCENT)
	if f_bold:
		_raid_loot_lbl.add_theme_font_override("font", f_bold)
	loot_wrap.add_child(_raid_loot_lbl)
	meta_row.add_child(loot_wrap)
	tl_vbox.add_child(meta_row)

	# 3. Top-Center Horizontal Degree Compass + Extraction Marker (~1.35x scale, light semi-transparent)
	_compass_panel = PanelContainer.new()
	_compass_panel.name = "CompassPanel"
	_compass_panel.theme = hud_theme
	_compass_panel.anchor_left = 0.5
	_compass_panel.anchor_right = 0.5
	_compass_panel.anchor_top = 0.0
	_compass_panel.offset_left = -245.0
	_compass_panel.offset_top = 14.0
	_compass_panel.offset_right = 245.0
	_compass_panel.offset_bottom = 68.0
	_compass_panel.add_theme_stylebox_override("panel", SabronisUITheme.make_panel(Color(0.063, 0.075, 0.090, 0.54), Color(1.0, 1.0, 1.0, 0.16), 0, 1, 8, 4))
	add_child(_compass_panel)

	_compass_canvas = Control.new()
	_compass_canvas.name = "CompassCanvas"
	_compass_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_compass_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_compass_canvas.draw.connect(_on_compass_draw)
	_compass_panel.add_child(_compass_canvas)

	# 4. Mid-Right Context-Sensitive Interact Card ("Ambil" loot card or Interact pill)
	_interact_host = Control.new()
	_interact_host.name = "ContextInteractHost"
	_interact_host.theme = hud_theme
	_interact_host.anchor_left = 1.0
	_interact_host.anchor_right = 1.0
	_interact_host.anchor_top = 0.36
	_interact_host.anchor_bottom = 0.36
	_interact_host.offset_left = -332.0
	_interact_host.offset_top = -36.0
	_interact_host.offset_right = -24.0
	_interact_host.offset_bottom = 36.0
	add_child(_interact_host)

	# 4a. Loose Loot "Ambil" Card (#13)
	_ambil_card_btn = Button.new()
	_ambil_card_btn.name = "BtnAmbilCard"
	_ambil_card_btn.visible = false
	_ambil_card_btn.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ambil_card_btn.custom_minimum_size = Vector2(290, 68)
	SabronisUITheme.style_button(_ambil_card_btn, SabronisUITheme.COL_HEADER, SabronisUITheme.COL_SLOT_BORDER, Color(0.14, 0.16, 0.20, 0.96), 0)
	_ambil_card_btn.pressed.connect(_on_interact_pressed)
	_interact_host.add_child(_ambil_card_btn)

	_ambil_rarity_bar = ColorRect.new()
	_ambil_rarity_bar.anchor_left = 0.0
	_ambil_rarity_bar.anchor_top = 0.0
	_ambil_rarity_bar.anchor_bottom = 1.0
	_ambil_rarity_bar.offset_left = 1.0
	_ambil_rarity_bar.offset_top = 2.0
	_ambil_rarity_bar.offset_right = 4.0
	_ambil_rarity_bar.offset_bottom = -2.0
	_ambil_rarity_bar.color = SabronisUITheme.COL_ACCENT
	_ambil_card_btn.add_child(_ambil_rarity_bar)

	var ambil_hbox := HBoxContainer.new()
	ambil_hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	ambil_hbox.offset_left = 10.0
	ambil_hbox.offset_top = 6.0
	ambil_hbox.offset_right = -8.0
	ambil_hbox.offset_bottom = -6.0
	ambil_hbox.add_theme_constant_override("separation", 10)
	_ambil_card_btn.add_child(ambil_hbox)

	_ambil_thumb = TextureRect.new()
	_ambil_thumb.custom_minimum_size = Vector2(52, 52)
	_ambil_thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ambil_thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ambil_hbox.add_child(_ambil_thumb)

	var ambil_info := VBoxContainer.new()
	ambil_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ambil_info.alignment = BoxContainer.ALIGNMENT_CENTER
	ambil_info.add_theme_constant_override("separation", 2)
	ambil_hbox.add_child(ambil_info)

	_ambil_name_lbl = Label.new()
	_ambil_name_lbl.text = "Item Name"
	_ambil_name_lbl.clip_text = true
	_ambil_name_lbl.add_theme_font_size_override("font_size", 17)
	_ambil_name_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_TEXT)
	ambil_info.add_child(_ambil_name_lbl)

	_ambil_val_lbl = Label.new()
	_ambil_val_lbl.text = "₽ 1,200"
	_ambil_val_lbl.add_theme_font_size_override("font_size", 16)
	_ambil_val_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_ACCENT)
	ambil_info.add_child(_ambil_val_lbl)

	var ambil_tag := PanelContainer.new()
	ambil_tag.add_theme_stylebox_override("panel", SabronisUITheme.make_panel(SabronisUITheme.COL_ACCENT, SabronisUITheme.COL_ACCENT_HOVER, 0, 1, 12, 6))
	ambil_tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var tag_lbl := Label.new()
	tag_lbl.text = "Ambil"
	tag_lbl.add_theme_font_size_override("font_size", 15)
	tag_lbl.add_theme_color_override("font_color", Color.WHITE)
	ambil_tag.add_child(tag_lbl)
	ambil_hbox.add_child(ambil_tag)

	# 4b. Container / Door / Station / NPC Pill Button (sharp 1px)
	_interact_pill_btn = Button.new()
	_interact_pill_btn.name = "BtnInteractPill"
	_interact_pill_btn.visible = false
	_interact_pill_btn.anchor_left = 0.06
	_interact_pill_btn.anchor_right = 1.0
	_interact_pill_btn.anchor_top = 0.08
	_interact_pill_btn.anchor_bottom = 0.92
	_interact_pill_btn.custom_minimum_size = Vector2(236, 56)
	SabronisUITheme.style_button(_interact_pill_btn, SabronisUITheme.COL_HEADER, SabronisUITheme.COL_ACCENT, Color(0.16, 0.17, 0.20, 0.96), 1)
	_interact_pill_btn.pressed.connect(_on_interact_pressed)
	_interact_host.add_child(_interact_pill_btn)

	var pill_hbox := HBoxContainer.new()
	pill_hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	pill_hbox.offset_left = 12.0
	pill_hbox.offset_right = -12.0
	pill_hbox.add_theme_constant_override("separation", 10)
	_interact_pill_btn.add_child(pill_hbox)
	pill_hbox.add_child(SabronisUITheme.make_icon_rect("ic_interact_hand", Vector2(26, 26), SabronisUITheme.COL_ACCENT))
	_interact_pill_lbl = Label.new()
	_interact_pill_lbl.text = "Buka Peti"
	_interact_pill_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_interact_pill_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_interact_pill_lbl.clip_text = true
	_interact_pill_lbl.add_theme_font_size_override("font_size", 17)
	_interact_pill_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_TEXT)
	pill_hbox.add_child(_interact_pill_lbl)

	# 5. Bottom-Center Clickable Quick Weapon Slots (PRIMARY / SECONDARY / PISTOL) + Ammo Readout
	_weapon_bar = PanelContainer.new()
	_weapon_bar.name = "BottomWeaponBar"
	_weapon_bar.theme = hud_theme
	_weapon_bar.anchor_left = 0.5
	_weapon_bar.anchor_right = 0.5
	_weapon_bar.anchor_top = 1.0
	_weapon_bar.anchor_bottom = 1.0
	_weapon_bar.offset_left = -208.0
	_weapon_bar.offset_top = -78.0
	_weapon_bar.offset_right = 208.0
	_weapon_bar.offset_bottom = -12.0
	_weapon_bar.add_theme_stylebox_override("panel", SabronisUITheme.make_panel(Color(0.063, 0.075, 0.090, 0.62), Color(1.0, 1.0, 1.0, 0.18), 0, 1, 6, 4))
	add_child(_weapon_bar)

	var wpn_outer := HBoxContainer.new()
	wpn_outer.add_theme_constant_override("separation", 6)
	_weapon_bar.add_child(wpn_outer)

	var slot_defs := [
		["slot_primary", "1"],
		["slot_secondary", "2"],
		["slot_pistol", "3"]
	]
	for sd in slot_defs:
		var sname: String = sd[0]
		var stag: String = sd[1]
		var sbtn := Button.new()
		sbtn.name = "QuickSlot_" + sname
		sbtn.custom_minimum_size = Vector2(82, 54)
		sbtn.focus_mode = Control.FOCUS_NONE
		sbtn.clip_contents = true
		sbtn.text = ""
		SabronisUITheme.style_button(sbtn, SabronisUITheme.COL_SLOT, SabronisUITheme.COL_SLOT_BORDER, Color(0.14, 0.16, 0.20, 0.96), 0)
		sbtn.pressed.connect(_on_quick_weapon_slot_pressed.bind(sname))
		wpn_outer.add_child(sbtn)
		_wpn_slot_btns[sname] = sbtn

		var str_rect := TextureRect.new()
		str_rect.anchor_left = 0.0
		str_rect.anchor_top = 0.0
		str_rect.anchor_right = 1.0
		str_rect.anchor_bottom = 1.0
		str_rect.offset_left = 5.0
		str_rect.offset_top = 4.0
		str_rect.offset_right = -5.0
		str_rect.offset_bottom = -6.0
		str_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		str_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		str_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sbtn.add_child(str_rect)
		_wpn_slot_thumbs[sname] = str_rect

		var idx_lbl := Label.new()
		idx_lbl.text = stag
		idx_lbl.anchor_left = 0.0
		idx_lbl.anchor_top = 0.0
		idx_lbl.offset_left = 4.0
		idx_lbl.offset_top = 1.0
		idx_lbl.add_theme_font_size_override("font_size", 15)
		idx_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_MUTED)
		idx_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sbtn.add_child(idx_lbl)

		var ubar := ColorRect.new()
		ubar.color = SabronisUITheme.COL_SLOT_BORDER
		ubar.anchor_left = 0.0
		ubar.anchor_right = 1.0
		ubar.anchor_top = 1.0
		ubar.anchor_bottom = 1.0
		ubar.offset_top = -3.0
		ubar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sbtn.add_child(ubar)
		_wpn_slot_bars[sname] = ubar

	var ammo_box := VBoxContainer.new()
	ammo_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ammo_box.alignment = BoxContainer.ALIGNMENT_CENTER
	ammo_box.add_theme_constant_override("separation", 0)
	wpn_outer.add_child(ammo_box)

	_wpn_ammo_lbl = Label.new()
	_wpn_ammo_lbl.text = "30 / 30"
	_wpn_ammo_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_wpn_ammo_lbl.add_theme_font_size_override("font_size", 24)
	_wpn_ammo_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_TEXT)
	if f_bold:
		_wpn_ammo_lbl.add_theme_font_override("font", f_bold)
	ammo_box.add_child(_wpn_ammo_lbl)

	var sub_meta := HBoxContainer.new()
	sub_meta.alignment = BoxContainer.ALIGNMENT_END
	sub_meta.add_theme_constant_override("separation", 6)
	ammo_box.add_child(sub_meta)

	_wpn_name_lbl = Label.new()
	_wpn_name_lbl.text = "SBR-74M"
	_wpn_name_lbl.custom_minimum_size = Vector2(72, 0)
	_wpn_name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_wpn_name_lbl.clip_text = true
	_wpn_name_lbl.add_theme_font_size_override("font_size", 15)
	_wpn_name_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_MUTED)
	sub_meta.add_child(_wpn_name_lbl)

	_wpn_mode_lbl = Label.new()
	_wpn_mode_lbl.text = "AUTO"
	_wpn_mode_lbl.add_theme_font_size_override("font_size", 15)
	_wpn_mode_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_ACCENT)
	sub_meta.add_child(_wpn_mode_lbl)

	# 5b. Timed Medical Action Progress Bar + BATAL Button (above _weapon_bar)
	_med_action_panel = PanelContainer.new()
	_med_action_panel.name = "MedActionPanel"
	_med_action_panel.theme = hud_theme
	_med_action_panel.visible = false
	_med_action_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_med_action_panel.anchor_left = 0.5
	_med_action_panel.anchor_right = 0.5
	_med_action_panel.anchor_top = 1.0
	_med_action_panel.anchor_bottom = 1.0
	_med_action_panel.offset_left = -182.0
	_med_action_panel.offset_top = -134.0
	_med_action_panel.offset_right = 182.0
	_med_action_panel.offset_bottom = -84.0
	_med_action_panel.add_theme_stylebox_override("panel", SabronisUITheme.make_panel(Color(0.063, 0.075, 0.090, 0.86), SabronisUITheme.COL_SAFE, 0, 1, 10, 6))
	add_child(_med_action_panel)

	var med_hbox := HBoxContainer.new()
	med_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	med_hbox.add_theme_constant_override("separation", 10)
	_med_action_panel.add_child(med_hbox)

	var med_col := VBoxContainer.new()
	med_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	med_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	med_col.add_theme_constant_override("separation", 4)
	med_hbox.add_child(med_col)

	_med_action_lbl = Label.new()
	_med_action_lbl.text = "Menggunakan Medis..."
	_med_action_lbl.add_theme_font_size_override("font_size", 16)
	_med_action_lbl.add_theme_color_override("font_color", Color.WHITE)
	_med_action_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if f_bold:
		_med_action_lbl.add_theme_font_override("font", f_bold)
	med_col.add_child(_med_action_lbl)

	_med_action_bar = ProgressBar.new()
	_med_action_bar.custom_minimum_size = Vector2(0, 10)
	_med_action_bar.max_value = 1.0
	_med_action_bar.value = 0.0
	_med_action_bar.show_percentage = false
	_med_action_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_med_action_bar.add_theme_stylebox_override("background", SabronisUITheme.make_hp_bar_frame_style())
	_med_action_bar.add_theme_stylebox_override("fill", SabronisUITheme.make_panel(SabronisUITheme.COL_SAFE, Color.TRANSPARENT, 0, 0))
	med_col.add_child(_med_action_bar)

	_med_cancel_btn = Button.new()
	_med_cancel_btn.name = "BtnMedCancel"
	_med_cancel_btn.text = "BATAL"
	_med_cancel_btn.focus_mode = Control.FOCUS_NONE
	_med_cancel_btn.custom_minimum_size = Vector2(74, 34)
	SabronisUITheme.style_button(_med_cancel_btn, Color(0.28, 0.10, 0.11, 0.95), SabronisUITheme.COL_DANGER, Color(0.40, 0.14, 0.15, 0.98), 0)
	_med_cancel_btn.add_theme_font_size_override("font_size", 16)
	_med_cancel_btn.pressed.connect(_on_med_cancel_pressed)
	med_hbox.add_child(_med_cancel_btn)

	# 6. Bottom-Left Quick Icon Buttons (Backpack & Medkit 74x74)
	_btn_hud_backpack = SabronisTouchActionButton.new()
	_btn_hud_backpack.name = "BtnHudBackpack"
	_btn_hud_backpack.icon_type = "backpack"
	_btn_hud_backpack.label_text = ""
	_btn_hud_backpack.is_circle = true
	_btn_hud_backpack.anchor_left = 0.0
	_btn_hud_backpack.anchor_top = 1.0
	_btn_hud_backpack.anchor_right = 0.0
	_btn_hud_backpack.anchor_bottom = 1.0
	_btn_hud_backpack.offset_left = 250.0
	_btn_hud_backpack.offset_top = -94.0
	_btn_hud_backpack.offset_right = 324.0
	_btn_hud_backpack.offset_bottom = -20.0
	add_child(_btn_hud_backpack)

	_btn_hud_medkit = SabronisTouchActionButton.new()
	_btn_hud_medkit.name = "BtnHudMedkit"
	_btn_hud_medkit.icon_type = "medkit"
	_btn_hud_medkit.label_text = ""
	_btn_hud_medkit.is_circle = true
	_btn_hud_medkit.icon_tint_override = SabronisUITheme.COL_SAFE
	_btn_hud_medkit.anchor_left = 0.0
	_btn_hud_medkit.anchor_top = 1.0
	_btn_hud_medkit.anchor_right = 0.0
	_btn_hud_medkit.anchor_bottom = 1.0
	_btn_hud_medkit.offset_left = 338.0
	_btn_hud_medkit.offset_top = -94.0
	_btn_hud_medkit.offset_right = 412.0
	_btn_hud_medkit.offset_bottom = -20.0
	add_child(_btn_hud_medkit)

	# 6b. Mid-Left Peek / Lean Buttons (68x68, AB #11/#13/#14 ergonomic position)
	_btn_lean_left = SabronisTouchActionButton.new()
	_btn_lean_left.name = "BtnLeanLeft"
	_btn_lean_left.icon_type = "lean_left"
	_btn_lean_left.label_text = ""
	_btn_lean_left.is_circle = true
	_btn_lean_left.is_toggle_visual = true
	_btn_lean_left.anchor_left = 0.0
	_btn_lean_left.anchor_top = 0.0
	_btn_lean_left.anchor_right = 0.0
	_btn_lean_left.anchor_bottom = 0.0
	_btn_lean_left.offset_left = 24.0
	_btn_lean_left.offset_top = 176.0
	_btn_lean_left.offset_right = 96.0
	_btn_lean_left.offset_bottom = 248.0
	add_child(_btn_lean_left)

	_btn_lean_right = SabronisTouchActionButton.new()
	_btn_lean_right.name = "BtnLeanRight"
	_btn_lean_right.icon_type = "lean_right"
	_btn_lean_right.label_text = ""
	_btn_lean_right.is_circle = true
	_btn_lean_right.is_toggle_visual = true
	_btn_lean_right.anchor_left = 0.0
	_btn_lean_right.anchor_top = 0.0
	_btn_lean_right.anchor_right = 0.0
	_btn_lean_right.anchor_bottom = 0.0
	_btn_lean_right.offset_left = 110.0
	_btn_lean_right.offset_top = 176.0
	_btn_lean_right.offset_right = 182.0
	_btn_lean_right.offset_bottom = 248.0
	add_child(_btn_lean_right)

	# 7. Bottom-Right Touch Action Cluster (Fire 96px, ADS/Reload/Crouch/Jump/Map 74-76px)
	var right_ctrl := get_node_or_null("RightControls") as Control
	if right_ctrl:
		right_ctrl.clip_contents = false
		right_ctrl.offset_left = -430.0
		right_ctrl.offset_top = -356.0
		right_ctrl.offset_right = -20.0
		right_ctrl.offset_bottom = -16.0

		# Fire (96x96)
		btn_fire.position = Vector2(290, 152)
		btn_fire.size = Vector2(96, 96)
		btn_fire.icon_type = "fire"
		btn_fire.label_text = ""

		# ADS (76x76)
		btn_ads.position = Vector2(310, 48)
		btn_ads.size = Vector2(76, 76)
		btn_ads.icon_type = "ads"
		btn_ads.label_text = ""

		# Jump (74x74)
		btn_jump.position = Vector2(206, 20)
		btn_jump.size = Vector2(74, 74)
		btn_jump.icon_type = "jump"
		btn_jump.label_text = ""

		# Reload (74x74)
		btn_reload.position = Vector2(196, 228)
		btn_reload.size = Vector2(74, 74)
		btn_reload.icon_type = "reload"
		btn_reload.label_text = ""

		# Crouch (74x74)
		btn_crouch.position = Vector2(96, 228)
		btn_crouch.size = Vector2(74, 74)
		btn_crouch.icon_type = "crouch"
		btn_crouch.label_text = ""

		# Map button (74x74) inside RightControls arc
		_btn_hud_map = SabronisTouchActionButton.new()
		_btn_hud_map.name = "BtnHudMap"
		_btn_hud_map.icon_type = "map"
		_btn_hud_map.label_text = ""
		_btn_hud_map.is_circle = true
		_btn_hud_map.position = Vector2(114, 118)
		_btn_hud_map.size = Vector2(74, 74)
		right_ctrl.add_child(_btn_hud_map)

		# Prone button (74x74) left of Crouch inside RightControls
		_btn_prone = SabronisTouchActionButton.new()
		_btn_prone.name = "BtnProne"
		_btn_prone.icon_type = ""
		_btn_prone.label_text = "PRONE"
		_btn_prone.font_size = 14
		_btn_prone.is_circle = true
		_btn_prone.is_toggle_visual = true
		_btn_prone.position = Vector2(8, 228)
		_btn_prone.size = Vector2(74, 74)
		right_ctrl.add_child(_btn_prone)

	if btn_sprint:
		btn_sprint.anchor_top = 0.0
		btn_sprint.anchor_bottom = 0.0
		btn_sprint.offset_left = 24.0
		btn_sprint.offset_top = 260.0
		btn_sprint.offset_right = 156.0
		btn_sprint.offset_bottom = 308.0
		btn_sprint.icon_type = "sprint"
		btn_sprint.font_size = 14

	_btn_settings = Button.new()
	_btn_settings.name = "BtnSettings"
	_btn_settings.text = "SET"
	_btn_settings.focus_mode = Control.FOCUS_NONE
	_btn_settings.anchor_left = 1.0
	_btn_settings.anchor_right = 1.0
	_btn_settings.offset_left = -88.0
	_btn_settings.offset_top = 16.0
	_btn_settings.offset_right = -18.0
	_btn_settings.offset_bottom = 68.0
	_btn_settings.theme = hud_theme
	SabronisUITheme.style_button(_btn_settings, SabronisUITheme.COL_CARD, SabronisUITheme.COL_SLOT_BORDER, Color(0.15, 0.18, 0.22), 0)
	_btn_settings.add_theme_font_size_override("font_size", 17)
	_btn_settings.pressed.connect(_on_settings_pressed)
	add_child(_btn_settings)

	_fps_label = Label.new()
	_fps_label.name = "FpsCounterLabel"
	_fps_label.text = "FPS 60 • MEDIUM (85%)"
	_fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fps_label.anchor_left = 1.0
	_fps_label.anchor_right = 1.0
	_fps_label.anchor_top = 0.0
	_fps_label.anchor_bottom = 0.0
	_fps_label.offset_left = -212.0
	_fps_label.offset_top = 74.0
	_fps_label.offset_right = -18.0
	_fps_label.offset_bottom = 102.0
	_fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fps_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_fps_label.add_theme_font_size_override("font_size", 14)
	_fps_label.add_theme_color_override("font_color", SabronisUITheme.COL_SAFE)
	_fps_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_fps_label.add_theme_constant_override("outline_size", 3)
	var fps_sb := StyleBoxFlat.new()
	fps_sb.bg_color = Color(0.055, 0.067, 0.082, 0.72)
	fps_sb.border_color = Color(1.0, 1.0, 1.0, 0.16)
	fps_sb.set_border_width_all(1)
	fps_sb.set_corner_radius_all(2)
	fps_sb.content_margin_left = 8
	fps_sb.content_margin_right = 8
	fps_sb.content_margin_top = 2
	fps_sb.content_margin_bottom = 2
	_fps_label.add_theme_stylebox_override("normal", fps_sb)
	if f_bold:
		_fps_label.add_theme_font_override("font", f_bold)
	_fps_label.visible = true
	add_child(_fps_label)

	# Subtle Open Beta version tag in Base Hideout corner
	_beta_version_label = Label.new()
	_beta_version_label.name = "BetaVersionLabel"
	_beta_version_label.text = "PROJECT SABRONIS  v0.2.0-beta"
	_beta_version_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_beta_version_label.anchor_left = 0.0
	_beta_version_label.anchor_right = 0.0
	_beta_version_label.anchor_top = 1.0
	_beta_version_label.anchor_bottom = 1.0
	_beta_version_label.offset_left = 18.0
	_beta_version_label.offset_top = -34.0
	_beta_version_label.offset_right = 290.0
	_beta_version_label.offset_bottom = -10.0
	_beta_version_label.add_theme_font_size_override("font_size", 14)
	_beta_version_label.add_theme_color_override("font_color", Color(0.75, 0.80, 0.86, 0.68))
	_beta_version_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	_beta_version_label.add_theme_constant_override("outline_size", 2)
	_beta_version_label.visible = false
	add_child(_beta_version_label)


func _apply_session_mode_visibility() -> void:
	var mode: String = GameState.session_mode if GameState else "raid"
	var cs := get_tree().current_scene
	if GameState and not GameState.deployed_explicitly and cs:
		if cs.name == "NovigradMap":
			mode = "raid"
		elif cs.name == "TestFiringRange":
			mode = "firing_range"
	_applied_session_mode = mode
	var is_base: bool = (mode == "base")
	var is_raid: bool = (mode == "raid")

	if _base_bar:
		_base_bar.visible = is_base
	if _raid_top_left:
		_raid_top_left.visible = not is_base
	if _compass_panel:
		_compass_panel.visible = not is_base
	if _sound_radar_canvas:
		_sound_radar_canvas.visible = not is_base
	if _weapon_bar:
		_weapon_bar.visible = not is_base
	if _btn_hud_backpack:
		_btn_hud_backpack.visible = not is_base
	if _btn_hud_medkit:
		_btn_hud_medkit.visible = not is_base
	if _btn_hud_map:
		_btn_hud_map.visible = (_map_overlay != null and not is_base)
	if _btn_lean_left:
		_btn_lean_left.visible = not is_base
	if _btn_lean_right:
		_btn_lean_right.visible = not is_base

	var top_right := get_node_or_null("TopRightControls") as Control
	if top_right:
		top_right.visible = is_base or (mode == "firing_range")
	if btn_switch:
		btn_switch.visible = (mode == "firing_range")
	if btn_gunsmith:
		btn_gunsmith.visible = is_base or (mode == "firing_range")
	if btn_map:
		btn_map.visible = (_map_overlay != null and mode == "firing_range")
	if btn_inventory:
		btn_inventory.visible = is_base or (mode == "firing_range")

	if top_center_npc:
		top_center_npc.visible = false
	if _beta_version_label:
		_beta_version_label.visible = is_base


func _cache_extraction_zones() -> void:
	_extract_zones.clear()
	var cs := get_tree().current_scene
	if not cs:
		return
	var stack: Array[Node] = [cs]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is SabronisExtractionZone:
			var ez := cur as SabronisExtractionZone
			if ez.active_for_raid:
				_extract_zones.append(ez)
		for ch in cur.get_children():
			stack.append(ch)


func _enforce_hud_filters(node: Node) -> void:
	if _settings_layer != null and node == _settings_layer:
		return
	if node is Control:
		var ctrl := node as Control
		if ctrl is SabronisTouchActionButton or ctrl is SabronisVirtualJoystick:
			ctrl.focus_mode = Control.FOCUS_NONE
			ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		elif ctrl is Button:
			ctrl.focus_mode = Control.FOCUS_NONE
			ctrl.mouse_filter = Control.MOUSE_FILTER_STOP
		else:
			# Non-interactive HUD panels, wrappers, labels, bars & fullscreen overlays must NEVER block camera swipe
			ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for ch in node.get_children():
		_enforce_hud_filters(ch)


func claims_touch_at(screen_pos: Vector2) -> bool:
	if joystick and joystick.is_visible_in_tree() and joystick.is_point_in_zone(screen_pos):
		return true
	var touch_controls := [
		btn_fire, btn_ads, btn_jump, btn_reload, btn_crouch, _btn_prone, btn_sprint,
		_btn_hud_backpack, _btn_hud_medkit, _btn_hud_map,
		_btn_lean_left, _btn_lean_right,
		_ambil_card_btn, _interact_pill_btn, btn_interact, _med_cancel_btn,
		btn_inventory, btn_switch, btn_gunsmith, btn_map, btn_ai_toggle, btn_respawn_npc, _btn_settings
	]
	for sb_val in _wpn_slot_btns.values():
		touch_controls.append(sb_val)
	for ctrl in touch_controls:
		if ctrl is Control and (ctrl as Control).is_visible_in_tree() and (ctrl as Control).get_global_rect().has_point(screen_pos):
			return true
	return false


func is_in_joystick_zone(screen_pos: Vector2) -> bool:
	return joystick != null and joystick.is_visible_in_tree() and joystick.is_point_in_zone(screen_pos)


func is_non_aim_button_touch(tid: int) -> bool:
	if tid == -1:
		return false
	for btn in [btn_crouch, _btn_prone, btn_jump, btn_reload, btn_sprint, _btn_hud_backpack, _btn_hud_medkit, _btn_hud_map, _btn_lean_left, _btn_lean_right]:
		if btn and btn.get_touch_index() == tid:
			return true
	return false


func _connect_buttons() -> void:
	if joystick and _player:
		joystick.touch_id_changed.connect(_on_joystick_touch_id_changed)

	btn_fire.action_pressed.connect(_on_fire_down)
	btn_fire.action_released.connect(_on_fire_up)
	btn_fire.drag_aim_delta.connect(_on_touch_drag_aim)
	btn_fire.touch_id_changed.connect(_on_fire_touch_id_changed)

	btn_ads.action_pressed.connect(_on_ads_pressed)
	btn_ads.action_released.connect(_on_ads_released)
	btn_ads.drag_aim_delta.connect(_on_touch_drag_aim)
	btn_ads.touch_id_changed.connect(_on_ads_touch_id_changed)

	btn_jump.action_pressed.connect(_on_jump_pressed)
	btn_sprint.action_pressed.connect(_on_sprint_toggled)
	btn_reload.action_pressed.connect(_on_reload_pressed)
	btn_crouch.action_pressed.connect(_on_crouch_pressed)
	if _btn_prone:
		_btn_prone.action_pressed.connect(_on_prone_pressed)

	if _btn_hud_backpack:
		_btn_hud_backpack.action_pressed.connect(_on_inventory_pressed)
	if _btn_hud_medkit:
		_btn_hud_medkit.action_pressed.connect(_on_quick_medkit_pressed)
	if _btn_hud_map:
		_btn_hud_map.action_pressed.connect(_on_map_pressed)
	if _btn_lean_left:
		_btn_lean_left.action_pressed.connect(_on_lean_left_pressed)
	if _btn_lean_right:
		_btn_lean_right.action_pressed.connect(_on_lean_right_pressed)

	btn_interact.pressed.connect(_on_interact_pressed)
	btn_inventory.pressed.connect(_on_inventory_pressed)
	btn_switch.pressed.connect(_on_switch_pressed)
	btn_gunsmith.pressed.connect(_on_gunsmith_pressed)
	if btn_map:
		btn_map.pressed.connect(_on_map_pressed)
	btn_ai_toggle.pressed.connect(_on_ai_toggle_pressed)
	btn_respawn_npc.pressed.connect(_on_respawn_npc_pressed)


func _on_joystick_touch_id_changed(tid: int) -> void:
	if _player:
		_player.set_joystick_touch_id(tid)


func _on_fire_touch_id_changed(tid: int) -> void:
	if _player:
		_player.set_fire_touch_id(tid)


func _on_ads_touch_id_changed(tid: int) -> void:
	if _player:
		_player.set_ads_touch_id(tid)


func _on_touch_drag_aim(delta: Vector2) -> void:
	if _player:
		_player.apply_touch_aim_delta(delta)


func _on_fire_down() -> void:
	if _player:
		_player.set_firing(true)


func _on_fire_up() -> void:
	if _player:
		_player.set_firing(false)


func _on_ads_pressed() -> void:
	if not _player:
		return
	var s_mgr := get_node_or_null("/root/SabronisSettings")
	if s_mgr and bool(s_mgr.get("ads_hold_mode")):
		_player.set_ads(true)
	else:
		_player.toggle_ads()


func _on_ads_released() -> void:
	var s_mgr := get_node_or_null("/root/SabronisSettings")
	if _player and s_mgr and bool(s_mgr.get("ads_hold_mode")):
		_player.set_ads(false)


func _on_jump_pressed() -> void:
	if _player:
		_player.trigger_jump()


func _on_sprint_toggled() -> void:
	if _player:
		_player.toggle_sprint()
		btn_sprint.set_toggled(_player.is_sprint_armed() or _player.is_sprinting_active())


func _on_reload_pressed() -> void:
	if _player:
		_player.trigger_reload()


func _on_crouch_pressed() -> void:
	if _player:
		_player.toggle_crouch()


func _on_lean_left_pressed() -> void:
	if _player and _player.has_method("toggle_lean"):
		_player.call("toggle_lean", -1)
	else:
		_local_lean_fallback = 0 if _local_lean_fallback == -1 else -1
		_on_lean_changed(_local_lean_fallback)


func _on_lean_right_pressed() -> void:
	if _player and _player.has_method("toggle_lean"):
		_player.call("toggle_lean", 1)
	else:
		_local_lean_fallback = 0 if _local_lean_fallback == 1 else 1
		_on_lean_changed(_local_lean_fallback)


func _on_lean_changed(lean_dir: int) -> void:
	_local_lean_fallback = lean_dir
	if _btn_lean_left:
		_btn_lean_left.set_toggled(lean_dir == -1)
	if _btn_lean_right:
		_btn_lean_right.set_toggled(lean_dir == 1)


func _on_interact_pressed() -> void:
	if SabronisAudio:
		SabronisAudio.play_sfx("sfx_ui_click", -6.0, 0.96, 1.04, 40)
	if _player:
		_player.trigger_interact()


func _on_switch_pressed() -> void:
	if SabronisAudio:
		SabronisAudio.play_sfx("sfx_ui_click", -5.0, 0.96, 1.04, 40)
	if _player:
		_player.switch_next_weapon()


func _on_quick_weapon_slot_pressed(slot_name: String) -> void:
	if not _player or _player.is_ui_blocking():
		return
	if SabronisAudio:
		SabronisAudio.play_sfx("sfx_ui_click", -5.0, 0.96, 1.04, 40)
	if _player.has_method("switch_weapon_slot"):
		_player.call("switch_weapon_slot", slot_name)
	_refresh_quick_weapon_slots()


func _on_quick_medkit_pressed() -> void:
	if not InventoryManager or (_player and _player.is_ui_blocking()):
		return
	if _player and _player.has_method("trigger_smart_quick_med"):
		_player.call("trigger_smart_quick_med")
		return
	if InventoryManager.has_method("use_first_medical_item"):
		var eff_var: Variant = InventoryManager.call("use_first_medical_item")
		var effects: Dictionary = eff_var as Dictionary if eff_var is Dictionary else {}
		if effects.is_empty():
			_on_interact_feedback("Tidak ada item medis di Saku/Rig/Ransel!", false)
			return
		_on_interact_feedback("Dipakai: %s (+%d HP)" % [str(effects.get("display_name", "Medkit")), int(effects.get("heal_hp", 0))], true)
		_refresh_loot_and_meds()
		return
	var med_idx: int = -1
	for i in range(InventoryManager.backpack_slots.size()):
		var slot: Dictionary = InventoryManager.backpack_slots[i]
		if slot.is_empty():
			continue
		var item: ItemData = ItemCatalog.get_item(str(slot.get("item_id", "")))
		if item and item.is_consumable and (item.category == "MEDICAL" or item.heal_hp > 0.0):
			med_idx = i
			break
	if med_idx < 0:
		_on_interact_feedback("Tidak ada item medis di Backpack!", false)
		return
	var effects2: Dictionary = InventoryManager.use_item(med_idx)
	if not effects2.is_empty():
		_on_interact_feedback("Dipakai: %s (+%d HP)" % [str(effects2.get("display_name", "Medkit")), int(effects2.get("heal_hp", 0))], true)
		_refresh_loot_and_meds()


func _on_ai_toggle_pressed() -> void:
	if SabronisAudio:
		SabronisAudio.play_sfx("sfx_ui_click", -5.0, 0.96, 1.04, 40)
	if not _npc_zone or not _npc_zone.has_method("toggle_combat_mode"):
		return
	var active: bool = bool(_npc_zone.call("toggle_combat_mode"))
	btn_ai_toggle.text = "AI: COMBAT" if active else "AI: PASSIVE"
	_on_interact_feedback("AI Mode: COMBAT (Live Fire!)" if active else "AI Mode: PASSIVE", active)


func _on_respawn_npc_pressed() -> void:
	if SabronisAudio:
		SabronisAudio.play_sfx("sfx_ui_click", -5.0, 0.96, 1.04, 40)
	if not _npc_zone or not _npc_zone.has_method("respawn_all_npcs"):
		return
	_npc_zone.call("respawn_all_npcs")
	_on_interact_feedback("NPC di-respawn!", true)


func _on_map_pressed() -> void:
	if SabronisAudio:
		SabronisAudio.play_sfx("sfx_ui_click", -5.0, 0.96, 1.04, 40)
	if not _map_overlay:
		return
	_reset_active_touches()
	_close_all_secondary_uis_except(_map_overlay)
	if _map_overlay.visible:
		_map_overlay.close_overlay()
	else:
		_map_overlay.open_overlay()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("sabronis_gunsmith"):
		_on_gunsmith_pressed()
	elif event.is_action_pressed("sabronis_inventory"):
		_on_inventory_pressed()
	elif _player and not _player.is_ui_blocking():
		if event.is_action_pressed("sabronis_interact"):
			_player.trigger_interact()
		elif event.is_action_pressed("sabronis_reload"):
			_player.trigger_reload()
		elif event.is_action_pressed("sabronis_crouch"):
			_player.toggle_crouch()
		elif event.is_action_pressed("sabronis_switch"):
			_player.switch_next_weapon()
		elif event.is_action_pressed("sabronis_ads"):
			_player.toggle_ads()


func _process(delta: float) -> void:
	if GameState and GameState.session_mode != _applied_session_mode:
		_apply_session_mode_visibility()
		_cache_extraction_zones()
	var gameplay_active: bool = not (_player != null and _player.is_ui_blocking())
	var ga_state: int = 1 if gameplay_active else 0
	if ga_state != _last_gameplay_active:
		_last_gameplay_active = ga_state
		if joystick:
			joystick.input_enabled = gameplay_active
		for btn in _hud_input_buttons:
			if btn:
				btn.input_enabled = gameplay_active

	if _hit_timer > 0.0:
		_hit_timer -= delta
		if _hit_timer <= 0.0:
			hit_marker.visible = false
			if _hit_cross:
				_hit_cross.visible = false
	if _hit_info_timer > 0.0:
		_hit_info_timer -= delta
		if _hit_info_timer <= 0.0:
			hit_info_label.visible = false
	if _damage_vignette:
		var vig_enabled: bool = true if not SabronisSettings else SabronisSettings.damage_vignette_enabled
		if not vig_enabled:
			if _damage_vignette.visible:
				_damage_vignette.visible = false
			_damage_flash = 0.0
		else:
			if _damage_flash > 0.0:
				_damage_flash = maxf(0.0, _damage_flash - delta * 2.4)
			var is_safe: bool = (_player != null and _player.safe_zone_mode)
			var is_low_hp: bool = (not is_safe and _current_hp > 0.0 and (_current_hp / maxf(1.0, _current_max_hp)) < 0.30)
			if _damage_flash > 0.0 or is_low_hp:
				var low_hp_pulse: float = (0.22 + 0.14 * (0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.006))) if is_low_hp else 0.0
				var v_alpha: float = clampf(maxf(_damage_flash, low_hp_pulse), 0.0, 0.92)
				_damage_vignette.visible = (v_alpha > 0.01)
				if _damage_vignette.visible:
					_damage_vignette.modulate = Color(1.0, 1.0, 1.0, v_alpha)
			elif _damage_vignette.visible:
				_damage_vignette.visible = false
	if _fps_label and _fps_label.visible:
		_fps_accum_t += delta
		if _fps_accum_t >= 0.25:
			_fps_accum_t = 0.0
			_update_fps_badge_text()
	if _fumble_timer > 0.0:
		_fumble_timer -= delta
		if _fumble_timer <= 0.0:
			fumble_label.visible = false
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			interact_toast_label.visible = false

	_update_raid_timer(delta)
	if GameState and GameState.session_mode == "base":
		_base_status_poll_t -= delta
		if _base_status_poll_t <= 0.0:
			_base_status_poll_t = 0.25
			_update_base_status()
	if _compass_canvas and _compass_panel and _compass_panel.visible and _player:
		var fwd_c: Vector3 = -_player.camera_pivot.global_transform.basis.z if _player.camera_pivot else Vector3.FORWARD
		var yaw_c: float = fmod(rad_to_deg(atan2(fwd_c.x, -fwd_c.z)) + 360.0, 360.0)
		var p_pos: Vector3 = _player.global_position
		var c_sz: Vector2 = _compass_canvas.size
		var yaw_diff: float = absf(fmod(yaw_c - _last_compass_yaw_deg + 540.0, 360.0) - 180.0)
		if yaw_diff > 0.18 or p_pos.distance_squared_to(_last_compass_pos) > 0.04 or c_sz != _last_compass_size:
			_last_compass_yaw_deg = yaw_c
			_last_compass_pos = p_pos
			_last_compass_size = c_sz
			_compass_canvas.queue_redraw()
	_update_sound_radar(delta)
	_update_bot_subtitle(delta)


func _update_raid_timer(delta: float) -> void:
	if not GameState:
		return
	if GameState.session_mode == "raid":
		if not GameState.raid_ended:
			GameState.raid_time_remaining = maxf(0.0, GameState.raid_time_remaining - delta)
			if GameState.raid_time_remaining <= 0.0:
				var summary: Dictionary = GameState.trigger_kia("WAKTU RAID HABIS — MIA")
				if _player:
					_player.set_firing(false)
					_player.set_ads(false)
					_player.reset_touch_ids()
					_player.external_ui_open = true
				show_raid_summary(summary)
		var sec: int = int(ceil(GameState.raid_time_remaining))
		if sec != _last_timer_sec or _last_hud_mode != "raid":
			_last_timer_sec = sec
			_last_hud_mode = "raid"
			if _raid_clock_lbl:
				_raid_clock_lbl.text = "%02d:%02d" % [sec / 60, sec % 60]
				_raid_clock_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_DANGER if sec <= 60 else SabronisUITheme.COL_TEXT)
	elif GameState.session_mode != "base":
		if _last_hud_mode != "range":
			_last_hud_mode = "range"
			if _raid_clock_lbl:
				_raid_clock_lbl.text = "RANGE"
				_raid_clock_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_SAFE)


func _update_base_status() -> void:
	if not GameState or GameState.session_mode != "base" or not _base_bar:
		return
	var tier_info: Dictionary = GameState.get_trader_tier_info()
	var tier_lbl: String = str(tier_info.get("label", "Tier 1 — Recruit"))
	var loadout_kg: float = 0.0
	if GameState.has_method("get_total_gear_weight"):
		loadout_kg = float(GameState.call("get_total_gear_weight"))
	else:
		loadout_kg = InventoryManager.get_total_weight(InventoryManager.backpack_slots) if InventoryManager else 0.0
		if _player and _player.weapon_assembler and not _player.weapon_assembler.final_stats.is_empty():
			loadout_kg += float(_player.weapon_assembler.final_stats.get("total_weight", 0.0))
		elif not GameState.active_weapon_id.is_empty():
			var w: WeaponBaseData = WeaponCatalog.get_weapon(GameState.active_weapon_id)
			if w:
				loadout_kg += w.base_weight

	if InventoryManager and (InventoryManager.money != _last_hud_money or _last_hud_tier != tier_lbl or absf(loadout_kg - _last_base_kg) > 0.05):
		_last_hud_money = InventoryManager.money
		_last_hud_tier = tier_lbl
		_last_base_kg = loadout_kg
		if _base_money_lbl:
			_base_money_lbl.text = SabronisUITheme.format_num(InventoryManager.money)
		if _base_tier_lbl:
			_base_tier_lbl.text = "%s (%d Rep)" % [tier_lbl, InventoryManager.reputation]
		if _base_weight_lbl:
			_base_weight_lbl.text = "%.2f kg" % loadout_kg


func _on_economy_changed(_m: int, _r: int) -> void:
	_last_hud_money = -1
	_update_base_status()
	_refresh_loot_and_meds()


func _refresh_loot_and_meds() -> void:
	if not InventoryManager:
		return
	var loot_val: int = 0
	var med_count: int = 0
	if InventoryManager.has_method("get_player_carry_value"):
		loot_val = int(InventoryManager.call("get_player_carry_value"))
	else:
		for slot in InventoryManager.backpack_slots:
			if slot.is_empty():
				continue
			var iid: String = str(slot.get("item_id", ""))
			var qty: int = int(slot.get("quantity", 1))
			var it: ItemData = ItemCatalog.get_item(iid)
			if it:
				var unit_val: int = it.sell_price if it.sell_price > 0 else it.base_value
				loot_val += unit_val * qty

	if InventoryManager.has_method("count_medical_items"):
		med_count = int(InventoryManager.call("count_medical_items"))
	else:
		for slot in InventoryManager.backpack_slots:
			if slot.is_empty():
				continue
			var it2: ItemData = ItemCatalog.get_item(str(slot.get("item_id", "")))
			if it2 and it2.is_consumable and (it2.category == "MEDICAL" or it2.heal_hp > 0.0):
				med_count += int(slot.get("quantity", 1))

	if _raid_loot_lbl and loot_val != _last_loot_val:
		_last_loot_val = loot_val
		_raid_loot_lbl.text = SabronisUITheme.format_num(loot_val)
	if _btn_hud_medkit:
		_btn_hud_medkit.set_badge(str(med_count) if med_count > 0 else "")
	_refresh_quick_weapon_slots()


func _on_compass_draw() -> void:
	if not _compass_canvas or not _player:
		return
	if _extract_zones.is_empty():
		_cache_extraction_zones()
	var rsize: Vector2 = _compass_canvas.size
	if rsize.x <= 20.0:
		return
	var fwd: Vector3 = -_player.camera_pivot.global_transform.basis.z if _player.camera_pivot else Vector3.FORWARD
	var yaw_deg: float = fmod(rad_to_deg(atan2(fwd.x, -fwd.z)) + 360.0, 360.0)
	var center_x: float = rsize.x * 0.5
	var px_per_deg: float = rsize.x / 120.0
	var font: Font = SabronisUITheme.font_bold()

	# Center tick
	_compass_canvas.draw_line(Vector2(center_x, 0.0), Vector2(center_x, 8.0), SabronisUITheme.COL_ACCENT, 2.5)

	# Cardinal & 15-degree tick marks within +/- 60 deg
	var start_deg: int = int(floor((yaw_deg - 60.0) / 15.0)) * 15
	var end_deg: int = int(ceil((yaw_deg + 60.0) / 15.0)) * 15
	for d in range(start_deg, end_deg + 1, 15):
		var diff: float = float(d) - yaw_deg
		var x: float = center_x + diff * px_per_deg
		if x < 12.0 or x > rsize.x - 12.0:
			continue
		var norm_d: int = ((d % 360) + 360) % 360
		var is_major: bool = (norm_d % 45 == 0)
		var tick_h: float = 10.0 if is_major else 6.0
		_compass_canvas.draw_line(Vector2(x, rsize.y - tick_h), Vector2(x, rsize.y), Color(1, 1, 1, 0.45) if is_major else Color(1, 1, 1, 0.22), 1.8 if is_major else 1.0)
		if font:
			var lbl: String = _deg_label(norm_d)
			var col: Color = Color.WHITE if is_major else Color("#B8C2CC")
			_compass_canvas.draw_string(font, Vector2(x - 18.0, 26.0), lbl, HORIZONTAL_ALIGNMENT_CENTER, 36.0, 16 if is_major else 13, col)

	# All active extraction zone markers on compass
	var ex_tex: Texture2D = SabronisUITheme.icon("ic_extract")
	for ez in _extract_zones:
		if not is_instance_valid(ez) or not ez.active_for_raid:
			continue
		var delta_v: Vector3 = ez.global_position - _player.global_position
		var dist_m: int = int(round(delta_v.length()))
		var ext_deg: float = fmod(rad_to_deg(atan2(delta_v.x, -delta_v.z)) + 360.0, 360.0)
		var rel: float = fmod(ext_deg - yaw_deg + 540.0, 360.0) - 180.0
		var clamped_rel: float = clampf(rel, -56.0, 56.0)
		var mx: float = center_x + clamped_rel * px_per_deg
		if ex_tex:
			_compass_canvas.draw_texture_rect(ex_tex, Rect2(mx - 10.0, 1.0, 20.0, 20.0), false, SabronisUITheme.COL_SAFE)
		if font:
			_compass_canvas.draw_string(font, Vector2(mx - 24.0, 40.0), "%dm" % dist_m, HORIZONTAL_ALIGNMENT_CENTER, 48.0, 13, SabronisUITheme.COL_SAFE)


func _deg_label(deg_val: int) -> String:
	match deg_val:
		0:
			return "N"
		45:
			return "NE"
		90:
			return "E"
		135:
			return "SE"
		180:
			return "S"
		225:
			return "SW"
		270:
			return "W"
		315:
			return "NW"
		_:
			return "%03d" % deg_val


func show_extraction_countdown(active: bool, seconds_left: float) -> void:
	if not extract_banner:
		return
	extract_banner.visible = active
	if active:
		extract_banner.text = "EXTRACTING TO BASE... %.1fs" % seconds_left


var _extract_seq_root: Control = null
var _extract_seq_fade: ColorRect = null
var _extract_seq_banner: PanelContainer = null
var _extract_seq_active: bool = false


func _ensure_extract_sequence_overlay() -> void:
	if _extract_seq_root != null and is_instance_valid(_extract_seq_root):
		return
	_extract_seq_root = Control.new()
	_extract_seq_root.name = "ExtractTransitionOverlay"
	_extract_seq_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_extract_seq_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_extract_seq_root.visible = false
	add_child(_extract_seq_root)

	_extract_seq_fade = ColorRect.new()
	_extract_seq_fade.name = "ExtractFadeRect"
	_extract_seq_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_extract_seq_fade.color = Color(0.02, 0.025, 0.032, 1.0)
	_extract_seq_fade.modulate.a = 0.0
	_extract_seq_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_extract_seq_root.add_child(_extract_seq_fade)

	_extract_seq_banner = PanelContainer.new()
	_extract_seq_banner.name = "ExtractSuccessBanner"
	_extract_seq_banner.set_anchors_preset(Control.PRESET_CENTER)
	_extract_seq_banner.offset_left = -360.0
	_extract_seq_banner.offset_right = 360.0
	_extract_seq_banner.offset_top = -64.0
	_extract_seq_banner.offset_bottom = 64.0
	_extract_seq_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_extract_seq_banner.add_theme_stylebox_override("panel", SabronisUITheme.make_panel(Color(0.06, 0.11, 0.08, 0.94), SabronisUITheme.COL_SAFE, 2, 2, 24, 16))
	_extract_seq_root.add_child(_extract_seq_banner)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 6)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_extract_seq_banner.add_child(vbox)

	var title_lbl := Label.new()
	title_lbl.text = "EKSTRAKSI BERHASIL — EVAKUASI..."
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.add_theme_font_size_override("font_size", 28)
	title_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_SAFE)
	var fb := SabronisUITheme.font_bold()
	if fb:
		title_lbl.add_theme_font_override("font", fb)
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(title_lbl)

	var sub_lbl := Label.new()
	sub_lbl.text = "Mengamankan seluruh rampasan menuju Base Hideout..."
	sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_lbl.add_theme_font_size_override("font_size", 16)
	sub_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_TEXT)
	sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(sub_lbl)


func play_extraction_sequence(summary: Dictionary) -> void:
	if _extract_seq_active:
		return
	_extract_seq_active = true
	_reset_active_touches()
	_close_all_secondary_uis_except(null)
	_ensure_extract_sequence_overlay()

	_extract_seq_root.visible = true
	_extract_seq_fade.modulate.a = 0.0
	_extract_seq_banner.modulate.a = 0.0

	# Fade out combat HUD controls gently while keeping extract transition & raid summary visible
	for c in get_children():
		if c is Control and c != _extract_seq_root and c != _raid_summary:
			var ctrl := c as Control
			if ctrl.visible:
				var ctw := create_tween()
				ctw.tween_property(ctrl, "modulate:a", 0.0, 0.45)

	# Lower ambient gently during evacuation
	if SabronisAudio and SabronisAudio.get("_ambient_player") != null:
		var amb := SabronisAudio.get("_ambient_player") as AudioStreamPlayer
		if is_instance_valid(amb):
			var atw := create_tween()
			atw.tween_property(amb, "volume_db", -42.0, 1.2)

	# Stage 1 (0.0s - 0.9s): Banner fades in and holds prominently
	var tw_banner := create_tween()
	tw_banner.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw_banner.tween_property(_extract_seq_banner, "modulate:a", 1.0, 0.35)
	tw_banner.tween_interval(0.55)
	tw_banner.tween_property(_extract_seq_banner, "modulate:a", 0.0, 0.45)

	# Stage 2 (0.6s - 1.5s): Screen fades smoothly to solid black
	var tw_fade := create_tween()
	tw_fade.tween_interval(0.60)
	tw_fade.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw_fade.tween_property(_extract_seq_fade, "modulate:a", 1.0, 0.90)
	await tw_fade.finished

	# Stage 3 (~1.5s - 1.95s): RaidSummaryOverlay fades/slides in cleanly (0.45s)
	show_raid_summary(summary)
	_extract_seq_active = false


func show_raid_summary(summary: Dictionary) -> void:
	_reset_active_touches()
	_close_all_secondary_uis_except(null)
	if _raid_summary:
		_raid_summary.show_summary(summary)


func _reset_active_touches() -> void:
	for btn in [btn_fire, btn_ads, btn_crouch, _btn_prone, btn_jump, btn_reload, btn_sprint, _btn_hud_backpack, _btn_hud_medkit, _btn_hud_map, _btn_lean_left, _btn_lean_right]:
		if btn:
			btn.reset_touch()
	if joystick:
		joystick.reset_touch()
	if _player:
		_player.set_firing(false)
		_player.reset_touch_ids()


func _close_all_secondary_uis_except(keep: Node) -> void:
	if _inventory and _inventory != keep and _inventory.visible:
		_inventory.close_overlay()
	if _gunsmith and _gunsmith != keep and _gunsmith.visible:
		_gunsmith._on_close_pressed()
	if _trader and _trader != keep and _trader.visible:
		_trader.close_overlay()
	if _deploy and _deploy != keep and _deploy.visible:
		_deploy.close_overlay()
	if _map_overlay and _map_overlay != keep and _map_overlay.visible:
		_map_overlay.close_overlay()
	if _settings_overlay and _settings_overlay != keep and _settings_overlay.visible:
		_settings_overlay.call("close_overlay")
	if _hud_editor and _hud_editor != keep and _hud_editor.visible:
		_hud_editor.call("close_editor")


func _hud_control_table() -> Dictionary:
	return {
		"fire": {"ctrl": btn_fire, "label": "TEMBAK", "icon": "fire", "is_circle": true},
		"ads": {"ctrl": btn_ads, "label": "BIDIK (ADS)", "icon": "ads", "is_circle": true},
		"jump": {"ctrl": btn_jump, "label": "LOMPAT", "icon": "jump", "is_circle": true},
		"reload": {"ctrl": btn_reload, "label": "RELOAD", "icon": "reload", "is_circle": true},
		"crouch": {"ctrl": btn_crouch, "label": "JONGGOK", "icon": "crouch", "is_circle": true},
		"prone": {"ctrl": _btn_prone, "label": "TIARAP", "icon": "", "is_circle": true},
		"hud_map": {"ctrl": _btn_hud_map, "label": "PETA", "icon": "map", "is_circle": true},
		"backpack": {"ctrl": _btn_hud_backpack, "label": "TAS", "icon": "backpack", "is_circle": true},
		"medkit": {"ctrl": _btn_hud_medkit, "label": "MEDKIT", "icon": "medkit", "is_circle": true},
		"sprint": {"ctrl": btn_sprint, "label": "SPRINT", "icon": "sprint", "is_circle": false},
		"lean_left": {"ctrl": _btn_lean_left, "label": "PEEK KIRI", "icon": "lean_left", "is_circle": true},
		"lean_right": {"ctrl": _btn_lean_right, "label": "PEEK KANAN", "icon": "lean_right", "is_circle": true},
		"joystick": {"ctrl": joystick, "label": "JOYSTICK", "icon": "", "is_circle": true}
	}


func _init_hud_layout_support() -> void:
	_snapshot_hud_defaults()
	_apply_hud_layout()


func _snapshot_hud_defaults() -> void:
	if not _hud_default_state.is_empty():
		return
	var vp: Vector2 = get_viewport().get_visible_rect().size if get_viewport() else Vector2(1280.0, 720.0)
	if vp.x < 100.0:
		vp = Vector2(1280.0, 720.0)
	var tbl := _hud_control_table()
	for k in tbl.keys():
		var meta: Dictionary = tbl[k] as Dictionary
		var ctrl := meta.get("ctrl") as Control
		if not ctrl:
			continue
		var def_sz: Vector2 = Vector2(180.0, 180.0) if k == "joystick" else ctrl.size
		var center: Vector2 = (ctrl.global_position + joystick._get_fixed_anchor()) if (k == "joystick" and joystick) else (ctrl.global_position + ctrl.size * 0.5)
		_hud_default_state[k] = {
			"anchor_left": ctrl.anchor_left,
			"anchor_top": ctrl.anchor_top,
			"anchor_right": ctrl.anchor_right,
			"anchor_bottom": ctrl.anchor_bottom,
			"offset_left": ctrl.offset_left,
			"offset_top": ctrl.offset_top,
			"offset_right": ctrl.offset_right,
			"offset_bottom": ctrl.offset_bottom,
			"size": def_sz,
			"nx": clampf(center.x / vp.x, 0.04, 0.96),
			"ny": clampf(center.y / vp.y, 0.06, 0.94),
			"label": str(meta.get("label", k)),
			"icon": str(meta.get("icon", "")),
			"is_circle": bool(meta.get("is_circle", true))
		}


func _apply_hud_layout() -> void:
	if _hud_default_state.is_empty():
		return
	var s_mgr := get_node_or_null("/root/SabronisSettings")
	var hl_var: Variant = s_mgr.get("hud_layout") if s_mgr else {}
	var hl: Dictionary = hl_var as Dictionary if hl_var is Dictionary else {}
	var vp: Vector2 = get_viewport().get_visible_rect().size if get_viewport() else Vector2(1280.0, 720.0)
	if vp.x < 100.0:
		vp = Vector2(1280.0, 720.0)

	var tbl := _hud_control_table()
	for k in tbl.keys():
		var ctrl := (tbl[k] as Dictionary).get("ctrl") as Control
		if not ctrl or not _hud_default_state.has(k):
			continue
		var def: Dictionary = _hud_default_state[k] as Dictionary
		if hl.has(k) and hl[k] is Dictionary:
			var ov: Dictionary = hl[k] as Dictionary
			var sc: float = clampf(float(ov.get("scale", 1.0)), 0.65, 1.65)
			var base_sz: Vector2 = def["size"] as Vector2
			var sz: Vector2 = base_sz * sc
			var cx: float = clampf(float(ov.get("nx", def["nx"])) * vp.x, sz.x * 0.5 + 4.0, vp.x - sz.x * 0.5 - 4.0)
			var cy: float = clampf(float(ov.get("ny", def["ny"])) * vp.y, sz.y * 0.5 + 4.0, vp.y - sz.y * 0.5 - 4.0)
			ctrl.anchor_left = 0.0
			ctrl.anchor_top = 0.0
			ctrl.anchor_right = 0.0
			ctrl.anchor_bottom = 0.0
			ctrl.size = sz
			ctrl.global_position = Vector2(cx, cy) - sz * 0.5
			if k == "joystick" and joystick:
				joystick.apply_custom_layout(true, sc)
			ctrl.queue_redraw()
		else:
			ctrl.anchor_left = float(def["anchor_left"])
			ctrl.anchor_top = float(def["anchor_top"])
			ctrl.anchor_right = float(def["anchor_right"])
			ctrl.anchor_bottom = float(def["anchor_bottom"])
			ctrl.offset_left = float(def["offset_left"])
			ctrl.offset_top = float(def["offset_top"])
			ctrl.offset_right = float(def["offset_right"])
			ctrl.offset_bottom = float(def["offset_bottom"])
			if k == "joystick" and joystick:
				joystick.apply_custom_layout(false, 1.0)
			ctrl.queue_redraw()


func _on_hud_editor_requested() -> void:
	if not _hud_editor:
		return
	_snapshot_hud_defaults()
	if _settings_overlay and _settings_overlay.visible:
		_settings_overlay.visible = false
	var s_mgr := get_node_or_null("/root/SabronisSettings")
	var hl: Dictionary = (s_mgr.get("hud_layout") as Dictionary) if (s_mgr and s_mgr.get("hud_layout") is Dictionary) else {}
	_hud_editor.call("open_editor", _hud_default_state, hl)


func _on_hud_editor_saved(layout: Dictionary) -> void:
	var s_mgr := get_node_or_null("/root/SabronisSettings")
	if s_mgr:
		s_mgr.call("set_hud_layout", layout, true)
	_on_interact_feedback("Tata letak HUD disimpan!", true)


func _on_hud_editor_cancelled() -> void:
	if _settings_overlay:
		_settings_overlay.call("open_overlay", "controls")


func _update_fps_badge_text() -> void:
	if not _fps_label:
		return
	var s_m := get_node_or_null("/root/SabronisSettings")
	var q_txt: String = str(s_m.get("graphics_quality")).to_upper() if s_m else "MEDIUM"
	var sc_pct: int = int(round(float(s_m.get("render_scale")) * 100.0)) if s_m else 85
	var cur_fps: int = Engine.get_frames_per_second()
	_fps_label.text = "FPS %d • %s (%d%%)" % [cur_fps, q_txt, sc_pct]
	var fps_col: Color = SabronisUITheme.COL_SAFE
	if cur_fps > 0 and cur_fps < 28:
		fps_col = SabronisUITheme.COL_DANGER
	elif cur_fps > 0 and cur_fps < 45:
		fps_col = SabronisUITheme.COL_WARN
	_fps_label.add_theme_color_override("font_color", fps_col)


func _apply_hud_settings() -> void:
	var s_mgr := get_node_or_null("/root/SabronisSettings")
	if not s_mgr:
		return
	if _fps_label:
		_fps_label.visible = bool(s_mgr.get("show_fps"))
		_update_fps_badge_text()
	if _damage_vignette and not bool(s_mgr.get("damage_vignette_enabled")):
		_damage_vignette.visible = false


func _on_settings_pressed() -> void:
	if SabronisAudio:
		SabronisAudio.play_sfx("sfx_ui_click", -5.0, 0.96, 1.04, 40)
	if not _settings_overlay:
		return
	_reset_active_touches()
	_close_all_secondary_uis_except(_settings_overlay)
	if _settings_overlay.visible:
		_settings_overlay.call("close_overlay")
	else:
		_settings_overlay.call("open_overlay")


func _on_station_ui_requested(ui_name: String) -> void:
	_reset_active_touches()
	_close_all_secondary_uis_except(null)
	match ui_name:
		"trader":
			if _trader:
				_trader.open_overlay("buy")
		"stash":
			if _inventory:
				_inventory.open_inventory()
		"gunsmith":
			if _gunsmith:
				_gunsmith.open_overlay(true)
		"deploy":
			if _deploy:
				_deploy.open_overlay()


func _on_gunsmith_pressed() -> void:
	if SabronisAudio:
		SabronisAudio.play_sfx("sfx_ui_click", -5.0, 0.96, 1.04, 40)
	if not _gunsmith:
		return
	_reset_active_touches()
	_close_all_secondary_uis_except(_gunsmith)
	if _gunsmith.visible:
		_gunsmith._on_close_pressed()
	else:
		var use_stash: bool = (GameState != null and GameState.session_mode == "base")
		_gunsmith.open_overlay(use_stash)


func _on_inventory_pressed() -> void:
	if SabronisAudio:
		SabronisAudio.play_sfx("sfx_ui_click", -5.0, 0.96, 1.04, 40)
	if not _inventory:
		return
	_reset_active_touches()
	_close_all_secondary_uis_except(_inventory)
	if _inventory.visible:
		_inventory.close_overlay()
	else:
		_inventory.open_inventory()


func _on_container_opened(container: SabronisLootContainer) -> void:
	if not _inventory:
		return
	_reset_active_touches()
	_close_all_secondary_uis_except(_inventory)
	_inventory.open_container(container)


func _on_inventory_gunsmith_requested(location: String, uid: String) -> void:
	if not _gunsmith:
		return
	_reset_active_touches()
	_close_all_secondary_uis_except(_gunsmith)
	if _gunsmith.has_method("open_for_weapon"):
		_gunsmith.open_for_weapon(location, uid)
	else:
		_gunsmith.open_overlay(true)


func _on_interact_target_changed(info: Dictionary) -> void:
	_render_interact_info(info)


func _on_interactable_focused(prompt: String, has_target: bool) -> void:
	# Fallback when player emits legacy interactable_focused without interact_target_changed
	if _player and _player.has_method("get_focused_interact_info"):
		_render_interact_info(_player.call("get_focused_interact_info"))
		return
	if not has_target:
		_render_interact_info({})
		return
	var target: Node = _player.get("_focused_interactable") if _player else null
	var info: Dictionary = {"kind": "other", "prompt": prompt, "display_name": prompt, "item_id": "", "quantity": 1, "node": target}
	if target is SabronisLootObject:
		var lo := target as SabronisLootObject
		var it: ItemData = ItemCatalog.get_item(lo.item_id)
		info["kind"] = "loot"
		info["item_id"] = lo.item_id
		info["quantity"] = lo.quantity
		info["display_name"] = it.display_name if it else lo.item_id
	elif target is SabronisLootContainer:
		info["kind"] = "container"
	elif target is SabronisHideoutStation:
		info["kind"] = "station"
	_render_interact_info(info)


func _render_interact_info(info: Dictionary) -> void:
	var kind: String = str(info.get("kind", ""))
	if kind.is_empty():
		if _ambil_card_btn:
			_ambil_card_btn.visible = false
		if _interact_pill_btn:
			_interact_pill_btn.visible = false
		return

	if kind == "loot" and _ambil_card_btn:
		var iid: String = str(info.get("item_id", ""))
		var qty: int = maxi(1, int(info.get("quantity", 1)))
		var item: ItemData = ItemCatalog.get_item(iid)
		var disp: String = str(info.get("display_name", item.display_name if item else iid))
		if qty > 1:
			disp = "%s x%d" % [disp, qty]
		var val: int = ((item.sell_price if item.sell_price > 0 else item.base_value) if item else 0) * qty
		_ambil_thumb.texture = ItemCatalog.get_icon(iid)
		_ambil_rarity_bar.color = ItemCatalog.get_rarity_color(iid)
		_ambil_name_lbl.text = disp
		_ambil_val_lbl.text = SabronisUITheme.format_rub(val)
		_ambil_card_btn.visible = true
		if _interact_pill_btn:
			_interact_pill_btn.visible = false
	elif _interact_pill_btn:
		var prompt_str: String = str(info.get("prompt", info.get("display_name", "Interact")))
		_interact_pill_lbl.text = prompt_str
		_interact_pill_btn.visible = true
		if _ambil_card_btn:
			_ambil_card_btn.visible = false


func _on_interact_feedback(message: String, ok: bool) -> void:
	interact_toast_label.text = message
	interact_toast_label.add_theme_color_override("font_color", SabronisUITheme.COL_SAFE if ok else SabronisUITheme.COL_DANGER)
	interact_toast_label.visible = true
	_toast_timer = 1.8


func _on_condition_changed(hp_val: float, max_hp_val: float, stam_val: float, max_stam_val: float) -> void:
	_current_hp = hp_val
	_current_max_hp = maxf(1.0, max_hp_val)
	_current_stam = stam_val
	_current_max_stam = maxf(1.0, max_stam_val)

	hp_bar.max_value = max_hp_val
	hp_bar.value = hp_val
	stam_bar.max_value = max_stam_val
	stam_bar.value = stam_val
	hp_label.text = "HP %d | STAM %d" % [int(round(hp_val)), int(round(stam_val))]

	var ratio: float = clampf(hp_val / _current_max_hp, 0.0, 1.0)
	var hp_col: Color = SabronisUITheme.COL_SAFE
	if ratio < 0.30:
		hp_col = SabronisUITheme.COL_DANGER
	elif ratio < 0.65:
		hp_col = SabronisUITheme.COL_WARN

	if _body_hp_icon:
		_body_hp_icon.modulate = hp_col
	if _raid_hp_bar:
		_raid_hp_bar.max_value = max_hp_val
		_raid_hp_bar.value = hp_val
		_raid_hp_bar.add_theme_stylebox_override("fill", SabronisUITheme.make_panel(hp_col, Color.TRANSPARENT, 2, 0))
	if _raid_stam_bar:
		_raid_stam_bar.max_value = max_stam_val
		_raid_stam_bar.value = stam_val


func _on_ammo_changed(current: int, capacity: int) -> void:
	ammo_label.text = "%d / %d" % [current, capacity]
	if _wpn_ammo_lbl:
		_wpn_ammo_lbl.text = "%d / %d" % [current, capacity]
		_wpn_ammo_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_DANGER if current == 0 else SabronisUITheme.COL_TEXT)


func _on_weapon_switched(weapon_id: String, stats: Dictionary) -> void:
	var w_name: String = str(stats.get("display_name", "UNARMED"))
	var mode: String = str(stats.get("fire_mode", "auto")).to_upper()
	weapon_label.text = "%s [%s]" % [w_name, mode]
	if _wpn_name_lbl:
		_wpn_name_lbl.text = w_name
	if _wpn_mode_lbl:
		_wpn_mode_lbl.text = mode
	if _wpn_thumb:
		_wpn_thumb.texture = ItemCatalog.get_icon(weapon_id) if not weapon_id.is_empty() else null
	_refresh_quick_weapon_slots()


func _refresh_quick_weapon_slots() -> void:
	if _wpn_slot_btns.is_empty():
		return
	var eq_var: Variant = GameState.get("equipment") if GameState else null
	var equip_dict: Dictionary = eq_var as Dictionary if eq_var is Dictionary else {}
	var active_slot: String = str(GameState.get("active_weapon_slot")) if (GameState and GameState.get("active_weapon_slot") != null) else "slot_primary"

	for sname in ["slot_primary", "slot_secondary", "slot_pistol"]:
		var btn_var: Variant = _wpn_slot_btns.get(sname, null)
		var tr_var: Variant = _wpn_slot_thumbs.get(sname, null)
		var bar_var: Variant = _wpn_slot_bars.get(sname, null)
		var btn := btn_var as Button
		var tr := tr_var as TextureRect
		var bar := bar_var as ColorRect
		if not btn:
			continue
		var slot_val: Variant = equip_dict.get(sname, {})
		var slot_d: Dictionary = slot_val as Dictionary if slot_val is Dictionary else {}
		var wid: String = str(slot_d.get("item_id", ""))
		if wid.is_empty() and sname == "slot_primary" and GameState and not GameState.active_weapon_id.is_empty():
			wid = GameState.active_weapon_id
		var is_act: bool = (sname == active_slot and not wid.is_empty())
		if tr:
			tr.texture = ItemCatalog.get_icon(wid) if not wid.is_empty() else null
			tr.modulate = Color.WHITE if not wid.is_empty() else Color(1, 1, 1, 0.25)
		if bar:
			bar.color = SabronisUITheme.COL_ACCENT if is_act else SabronisUITheme.COL_SLOT_BORDER
		var sb := SabronisUITheme.make_panel(
			Color(0.14, 0.16, 0.20, 0.96) if is_act else SabronisUITheme.COL_SLOT,
			SabronisUITheme.COL_ACCENT if is_act else SabronisUITheme.COL_SLOT_BORDER,
			0,
			1
		)
		btn.add_theme_stylebox_override("normal", sb)


func _on_hit_cross_draw() -> void:
	if not _hit_cross:
		return
	var c := Vector2(20.0, 20.0)
	var r_in: float = 5.0
	var r_out: float = 14.0
	var w: float = 2.6
	var dirs := [
		Vector2(-1.0, -1.0).normalized(),
		Vector2(1.0, -1.0).normalized(),
		Vector2(-1.0, 1.0).normalized(),
		Vector2(1.0, 1.0).normalized()
	]
	for d in dirs:
		_hit_cross.draw_line(c + d * r_in, c + d * r_out, _hit_cross_col, w, true)


func _on_player_damaged(amount: float) -> void:
	_damage_flash = clampf(maxf(_damage_flash, 0.55 + amount * 0.02), 0.55, 0.90)


func _on_target_killed(_is_headshot: bool) -> void:
	_hit_cross_col = Color(0.851, 0.220, 0.227) # #D9383A
	_hit_timer = 0.12
	if _hit_cross:
		_hit_cross.visible = true
		_hit_cross.scale = Vector2(1.18, 1.18)
		_hit_cross.queue_redraw()
	if SabronisAudio:
		SabronisAudio.play_sfx("sfx_headshot", -1.5, 0.96, 1.04, 40)


func _on_target_hit(damage: float, distance: float, _hit_pos: Vector3, is_headshot: bool = false) -> void:
	hit_marker.visible = false
	_hit_cross_col = Color(0.851, 0.220, 0.227) if is_headshot else Color.WHITE
	if _hit_cross:
		_hit_cross.visible = true
		_hit_cross.scale = Vector2(1.15, 1.15) if is_headshot else Vector2.ONE
		_hit_cross.queue_redraw()
	_hit_timer = 0.12
	if SabronisAudio:
		if is_headshot:
			SabronisAudio.play_sfx("sfx_headshot", -1.5, 0.96, 1.04, 40)
		else:
			SabronisAudio.play_sfx("sfx_hitmarker", -2.5, 0.96, 1.04, 40)

	hit_info_label.visible = true
	if is_headshot:
		hit_info_label.text = "HEADSHOT -%d HP | %.1fm" % [int(round(damage)), distance]
		hit_info_label.add_theme_color_override("font_color", SabronisUITheme.COL_DANGER)
	else:
		hit_info_label.text = "HIT -%d HP | %.1fm" % [int(round(damage)), distance]
		hit_info_label.add_theme_color_override("font_color", SabronisUITheme.COL_WARN)
	_hit_info_timer = 1.0


func _on_ads_changed(is_ads: bool) -> void:
	crosshair.visible = not is_ads
	btn_ads.set_toggled(is_ads)


func _on_scope_overlay_changed(active: bool, zoom_factor: float) -> void:
	if scope_overlay:
		scope_overlay.set_scope_active(active, zoom_factor)


func _on_crouch_changed(is_crouching: bool) -> void:
	btn_crouch.set_toggled(is_crouching)


func _on_sprint_changed(is_sprinting: bool) -> void:
	var armed: bool = _player != null and _player.is_sprint_armed()
	btn_sprint.set_toggled(is_sprinting or armed)


func _on_stress_changed(stress_val: float, tier: int) -> void:
	if not _player or not _player.operator_stress:
		return
	stress_bar.value = stress_val
	var tier_txt: String = "%s (%d%%)" % [_player.operator_stress.get_tier_label(), int(round(stress_val))]
	stress_label.text = tier_txt
	var col: Color = SabronisUITheme.COL_SAFE
	if tier == 1:
		col = SabronisUITheme.COL_WARN
	elif tier == 2:
		col = SabronisUITheme.COL_ACCENT
	elif tier >= 3:
		col = SabronisUITheme.COL_DANGER
	stress_label.add_theme_color_override("font_color", col)
	if _raid_stress_lbl:
		_raid_stress_lbl.text = tier_txt
		_raid_stress_lbl.add_theme_color_override("font_color", col)


func _on_reload_fumble_triggered(message: String) -> void:
	fumble_label.text = message
	fumble_label.visible = true
	_fumble_timer = 1.6


func _on_prone_pressed() -> void:
	if _player and _player.has_method("toggle_prone"):
		_player.call("toggle_prone")


func _on_prone_changed(is_proning: bool) -> void:
	if _btn_prone:
		_btn_prone.set_toggled(is_proning)


func _on_med_cancel_pressed() -> void:
	if _player and _player.has_method("cancel_medical_action"):
		_player.call("cancel_medical_action", false)


func _on_med_action_progress(active: bool, item_name: String, progress: float) -> void:
	if not _med_action_panel:
		return
	_med_action_panel.visible = active
	if active:
		var pct: int = int(round(clampf(progress, 0.0, 1.0) * 100.0))
		if _med_action_lbl:
			_med_action_lbl.text = "%s (%d%%)" % [item_name, pct]
		if _med_action_bar:
			_med_action_bar.value = clampf(progress, 0.0, 1.0)


func _on_limbs_changed(limbs: Dictionary, _total_hp: float, _total_max_hp: float) -> void:
	_limb_state_cache = limbs.duplicate(true)
	if _paper_doll:
		_paper_doll.queue_redraw()


func _on_status_changed(flags: Dictionary) -> void:
	if _ic_bleed:
		_ic_bleed.visible = bool(flags.get("bleeding", false))
	if _ic_fracture:
		_ic_fracture.visible = bool(flags.get("fractured", false))
	var pk_left: float = float(flags.get("painkiller_left", 0.0))
	if _ic_painkiller_wrap:
		_ic_painkiller_wrap.visible = pk_left > 0.1
	if _lbl_painkiller and pk_left > 0.1:
		_lbl_painkiller.text = "%ds" % int(ceil(pk_left))
	if _ic_armor_broken:
		_ic_armor_broken.visible = bool(flags.get("armor_broken", false))


func _limb_fill_color(limb_key: String) -> Color:
	var st_v: Variant = _limb_state_cache.get(limb_key, {})
	if not (st_v is Dictionary) or (st_v as Dictionary).is_empty():
		return Color("#4CAF50")
	var st: Dictionary = st_v as Dictionary
	if bool(st.get("blacked", false)) or float(st.get("hp", 1.0)) <= 0.0:
		return Color("#1A1A1A")
	var max_v: float = maxf(1.0, float(st.get("max_hp", 1.0)))
	var ratio: float = clampf(float(st.get("hp", max_v)) / max_v, 0.0, 1.0)
	if ratio <= 0.35:
		return Color("#E53935")
	if ratio < 0.78 or bool(st.get("fractured", false)) or bool(st.get("bleeding", false)):
		return Color("#F5A623")
	return Color("#4CAF50")


func _is_limb_blacked(limb_key: String) -> bool:
	var st_v: Variant = _limb_state_cache.get(limb_key, {})
	if not (st_v is Dictionary) or (st_v as Dictionary).is_empty():
		return false
	var st: Dictionary = st_v as Dictionary
	return bool(st.get("blacked", false)) or float(st.get("hp", 1.0)) <= 0.0


func _draw_doll_part(rect: Rect2, limb_key: String) -> void:
	var col: Color = _limb_fill_color(limb_key)
	var outline: Color = Color("#E53935") if _is_limb_blacked(limb_key) else Color(0.08, 0.10, 0.12, 0.92)
	_paper_doll.draw_rect(rect, col, true)
	_paper_doll.draw_rect(rect, outline, false, 1.4)


func _on_paper_doll_draw() -> void:
	if not _paper_doll:
		return
	# 7-Zone Arena Breakout Silhouette inside 54x72 box
	_draw_doll_part(Rect2(20, 2, 14, 13), "head")
	_draw_doll_part(Rect2(16, 17, 22, 17), "chest")
	_draw_doll_part(Rect2(17, 35, 20, 11), "stomach")
	_draw_doll_part(Rect2(5, 18, 9, 25), "left_arm")
	_draw_doll_part(Rect2(40, 18, 9, 25), "right_arm")
	_draw_doll_part(Rect2(16, 48, 9, 22), "left_leg")
	_draw_doll_part(Rect2(29, 48, 9, 22), "right_leg")


# ==============================================================================
# PHASE 13 & PHASE 14 OVERLAYS (Death Eyelid Closing, Red Inspect Banner, Stim Flash)
# ==============================================================================
var _death_eyelid_overlay: ColorRect = null
var _death_eyelid_mat: ShaderMaterial = null
var _death_eyelid_tween: Tween = null
var _red_inspect_banner: PanelContainer = null
var _red_inspect_lbl: Label = null
var _stim_flash_overlay: ColorRect = null
var _stim_flash_tween: Tween = null


func _build_phase13_14_overlays() -> void:
	if _death_eyelid_overlay != null:
		return

	# 1. Death Eyelid-Close Shader Overlay (oval closing + dark red vignette, MOUSE_FILTER_IGNORE)
	_death_eyelid_overlay = ColorRect.new()
	_death_eyelid_overlay.name = "DeathEyelidOverlay"
	_death_eyelid_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_death_eyelid_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_death_eyelid_overlay.visible = false
	_death_eyelid_overlay.z_index = 80

	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
uniform float close_amount : hint_range(0.0, 1.0) = 0.0;
uniform float red_vignette : hint_range(0.0, 1.0) = 0.35;

void fragment() {
	vec2 uv = UV - vec2(0.5);
	float oval_y = abs(uv.y) / max(0.001, 0.56 * (1.0 - close_amount * 0.985));
	float oval_x = abs(uv.x) / 0.62;
	float dist = sqrt(oval_x * oval_x * 0.45 + oval_y * oval_y);
	float lid_mask = smoothstep(0.68, 1.05, dist);
	float full_black = smoothstep(0.92, 1.0, close_amount);
	float alpha = clamp(max(lid_mask, full_black), 0.0, 1.0);
	float edge_red = smoothstep(0.45, 0.95, length(uv * vec2(1.15, 1.35))) * red_vignette * (1.0 - full_black * 0.85);
	vec3 col = mix(vec3(0.24, 0.02, 0.03), vec3(0.0, 0.0, 0.0), clamp(alpha * 1.15, 0.0, 1.0));
	COLOR = vec4(col, clamp(max(alpha, edge_red), 0.0, 1.0));
}
"""
	_death_eyelid_mat = ShaderMaterial.new()
	_death_eyelid_mat.shader = sh
	_death_eyelid_mat.set_shader_parameter("close_amount", 0.0)
	_death_eyelid_mat.set_shader_parameter("red_vignette", 0.38)
	_death_eyelid_overlay.material = _death_eyelid_mat
	add_child(_death_eyelid_overlay)
	if _raid_summary and _raid_summary.get_parent() == self:
		move_child(_death_eyelid_overlay, maxi(0, _raid_summary.get_index()))

	# 2. Subtle Stim Edge Flash Overlay (MOUSE_FILTER_IGNORE)
	_stim_flash_overlay = ColorRect.new()
	_stim_flash_overlay.name = "StimFlashOverlay"
	_stim_flash_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_stim_flash_overlay.color = Color(0.32, 0.92, 0.86, 0.0)
	_stim_flash_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stim_flash_overlay.visible = false
	_stim_flash_overlay.z_index = 60
	add_child(_stim_flash_overlay)

	# 3. Red Item Show-Off Inspect Banner (MOUSE_FILTER_IGNORE)
	_red_inspect_banner = PanelContainer.new()
	_red_inspect_banner.name = "RedInspectBanner"
	_red_inspect_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_red_inspect_banner.anchor_left = 0.5
	_red_inspect_banner.anchor_right = 0.5
	_red_inspect_banner.anchor_top = 0.78
	_red_inspect_banner.anchor_bottom = 0.78
	_red_inspect_banner.offset_left = -210.0
	_red_inspect_banner.offset_right = 210.0
	_red_inspect_banner.offset_top = -24.0
	_red_inspect_banner.offset_bottom = 24.0
	_red_inspect_banner.visible = false
	_red_inspect_banner.z_index = 65

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.14, 0.04, 0.05, 0.88)
	sb.border_color = Color(0.92, 0.24, 0.24, 0.95)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 18.0
	sb.content_margin_right = 18.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 8.0
	_red_inspect_banner.add_theme_stylebox_override("panel", sb)

	_red_inspect_lbl = Label.new()
	_red_inspect_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_red_inspect_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_red_inspect_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_red_inspect_lbl.add_theme_font_size_override("font_size", 17)
	_red_inspect_lbl.add_theme_color_override("font_color", Color(1.0, 0.84, 0.52, 1.0))
	_red_inspect_banner.add_child(_red_inspect_lbl)
	add_child(_red_inspect_banner)


func _on_death_cinematic_started(_duration: float) -> void:
	if _death_eyelid_overlay == null:
		_build_phase13_14_overlays()
	if _death_eyelid_tween and _death_eyelid_tween.is_valid():
		_death_eyelid_tween.kill()
	_death_eyelid_overlay.visible = true
	if _death_eyelid_mat:
		_death_eyelid_mat.set_shader_parameter("close_amount", 0.0)
		_death_eyelid_mat.set_shader_parameter("red_vignette", 0.42)

	# Fade out combat HUD controls cleanly while keeping eyelid overlay & raid summary visible
	for c in get_children():
		if c is Control and c != _death_eyelid_overlay and c != _raid_summary and c != _stim_flash_overlay and c != _red_inspect_banner:
			var ctrl := c as Control
			if ctrl.visible:
				var ft := create_tween()
				ft.tween_property(ctrl, "modulate:a", 0.0, 0.85)

	# Staged Death Timing:
	# 0.00s - 0.15s: Red impact vignette punch (screen CLEAR, eyelid = 0.0)
	# 0.15s - 1.80s: FULL FALL PHASE (eyelid stays 0.0 while player sees world tilt & hit floor)
	# 1.80s - 3.10s: SLOW EYELID CLOSE (1.30s smooth close to full black)
	if _death_eyelid_mat:
		_death_eyelid_mat.set_shader_parameter("close_amount", 0.0)
		_death_eyelid_mat.set_shader_parameter("red_vignette", 0.55)
	_death_eyelid_tween = create_tween()
	_death_eyelid_tween.tween_method(func(v: float) -> void:
		if _death_eyelid_mat:
			_death_eyelid_mat.set_shader_parameter("red_vignette", v),
		0.55, 0.28, 0.25)
	_death_eyelid_tween.tween_interval(1.55)
	_death_eyelid_tween.tween_method(_set_eyelid_close, 0.0, 1.0, 1.30).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _set_eyelid_close(val: float) -> void:
	if _death_eyelid_mat:
		_death_eyelid_mat.set_shader_parameter("close_amount", clampf(val, 0.0, 1.0))


func _on_inspect_banner_changed(active: bool, display_name: String) -> void:
	if _red_inspect_banner == null:
		_build_phase13_14_overlays()
	if active and not display_name.is_empty():
		_red_inspect_lbl.text = "[RED ITEM] %s" % display_name
		_red_inspect_banner.visible = true
		_red_inspect_banner.modulate.a = 0.0
		var tw := create_tween()
		tw.tween_property(_red_inspect_banner, "modulate:a", 1.0, 0.22)
	else:
		if _red_inspect_banner.visible:
			var tw := create_tween()
			tw.tween_property(_red_inspect_banner, "modulate:a", 0.0, 0.14)
			tw.tween_callback(func() -> void:
				if _red_inspect_banner:
					_red_inspect_banner.visible = false
			)


func _on_stim_flash_triggered() -> void:
	if _stim_flash_overlay == null:
		_build_phase13_14_overlays()
	if _stim_flash_tween and _stim_flash_tween.is_valid():
		_stim_flash_tween.kill()
	_stim_flash_overlay.visible = true
	_stim_flash_overlay.color = Color(0.32, 0.92, 0.86, 0.0)
	_stim_flash_tween = create_tween()
	_stim_flash_tween.tween_property(_stim_flash_overlay, "color:a", 0.24, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_stim_flash_tween.tween_property(_stim_flash_overlay, "color:a", 0.0, 0.36).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_stim_flash_tween.tween_callback(func() -> void:
		if _stim_flash_overlay:
			_stim_flash_overlay.visible = false
	)


func _on_inventory_inspect_requested(item_id: String) -> void:
	if not _player or not _player.has_method("start_inspect_action"):
		return
	_reset_active_touches()
	_player.call("start_inspect_action", item_id)


# ==============================================================================
# PHASE 14.5: DIRECTIONAL FOOTSTEP & GUNSHOT SOUND RADAR HUD
# ==============================================================================

func _build_sound_radar_hud() -> void:
	if _sound_radar_canvas != null:
		return
	_sound_radar_canvas = Control.new()
	_sound_radar_canvas.name = "SoundRadarOverlay"
	_sound_radar_canvas.anchor_left = 0.5
	_sound_radar_canvas.anchor_right = 0.5
	_sound_radar_canvas.anchor_top = 0.0
	_sound_radar_canvas.anchor_bottom = 0.0
	_sound_radar_canvas.offset_left = -270.0
	_sound_radar_canvas.offset_right = 270.0
	_sound_radar_canvas.offset_top = 70.0
	_sound_radar_canvas.offset_bottom = 104.0
	_sound_radar_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sound_radar_canvas.z_index = 2
	_sound_radar_canvas.draw.connect(_on_sound_radar_draw)
	add_child(_sound_radar_canvas)


func register_sound_blip(world_pos: Vector3, kind: String = "footstep", intensity: float = 1.0, max_range: float = 0.0) -> void:
	var k: String = "gunshot" if kind == "gunshot" else "footstep"
	var range_m: float = max_range if max_range > 0.1 else (95.0 if k == "gunshot" else 28.0)
	var dist_m: float = 12.0
	if _player and is_instance_valid(_player):
		dist_m = _player.global_position.distance_to(world_pos)
		if dist_m > range_m or dist_m < 0.8:
			return
	var prox: float = clampf(1.0 - (dist_m / maxf(1.0, range_m)), 0.12, 1.0)
	var life: float = 1.70 if k == "gunshot" else 1.35

	# Refresh existing nearby blip of same kind to avoid cluttering pool during full-auto bursts
	for b in _sound_blips:
		if str(b.get("kind", "")) == k and (b["world_pos"] as Vector3).distance_squared_to(world_pos) <= 12.25:
			b["world_pos"] = world_pos
			b["ttl"] = life
			b["max_ttl"] = life
			b["intensity"] = maxf(float(b["intensity"]), clampf(intensity * prox, 0.18, 1.0))
			b["range"] = range_m
			if _sound_radar_canvas:
				_sound_radar_canvas.queue_redraw()
			return

	if _sound_blips.size() >= SOUND_RADAR_MAX_BLIPS:
		var evict_idx: int = 0
		var lowest_ttl: float = 999.0
		for i in range(_sound_blips.size()):
			var t_val: float = float(_sound_blips[i]["ttl"])
			if t_val < lowest_ttl:
				lowest_ttl = t_val
				evict_idx = i
		_sound_blips.remove_at(evict_idx)

	_sound_blips.append({
		"world_pos": world_pos,
		"kind": k,
		"ttl": life,
		"max_ttl": life,
		"intensity": clampf(intensity * prox, 0.18, 1.0),
		"range": range_m
	})
	if _sound_radar_canvas:
		_sound_radar_canvas.queue_redraw()


func get_active_sound_blips() -> Array[Dictionary]:
	return _sound_blips


func _update_sound_radar(delta: float) -> void:
	if not _sound_radar_canvas:
		return
	if _sound_blips.is_empty():
		if _sound_radar_had_blips:
			_sound_radar_had_blips = false
			_sound_radar_canvas.queue_redraw()
		return
	_sound_radar_had_blips = true
	for i in range(_sound_blips.size() - 1, -1, -1):
		var rem: float = float(_sound_blips[i]["ttl"]) - delta
		if rem <= 0.0:
			_sound_blips.remove_at(i)
		else:
			_sound_blips[i]["ttl"] = rem
	_radar_redraw_accum += delta
	if _radar_redraw_accum >= 0.08 or _sound_blips.is_empty():
		_radar_redraw_accum = 0.0
		_sound_radar_canvas.queue_redraw()


func _on_sound_radar_draw() -> void:
	if _sound_blips.is_empty() or not _sound_radar_canvas:
		return
	var sz: Vector2 = _sound_radar_canvas.size
	if sz.x < 40.0 or sz.y < 10.0:
		return

	var wing_px: float = 25.0
	var track_left: float = wing_px
	var track_right: float = sz.x - wing_px
	var track_w: float = maxf(40.0, track_right - track_left)
	var center_x: float = sz.x * 0.5
	var center_y: float = sz.y * 0.5
	var half_fov_deg: float = 60.0 # Matches top compass +/- 60 deg exactly
	var px_per_deg: float = track_w / (half_fov_deg * 2.0)

	# Subtle dark translucent strip behind active soundprints
	_sound_radar_canvas.draw_rect(Rect2(track_left, 2.0, track_w, sz.y - 4.0), Color(0.04, 0.05, 0.07, 0.34), true)
	_sound_radar_canvas.draw_line(Vector2(track_left, 2.0), Vector2(track_right, 2.0), Color(1.0, 1.0, 1.0, 0.14), 1.0)
	_sound_radar_canvas.draw_line(Vector2(track_left, sz.y - 2.0), Vector2(track_right, sz.y - 2.0), Color(1.0, 1.0, 1.0, 0.10), 1.0)

	var cam_origin: Vector3 = Vector3.ZERO
	var cam_fwd: Vector3 = Vector3.FORWARD
	var cam_right: Vector3 = Vector3.RIGHT
	if _player and is_instance_valid(_player):
		cam_origin = _player.global_position
		var basis_ref: Basis = _player.camera_pivot.global_transform.basis if _player.camera_pivot else _player.global_transform.basis
		cam_fwd = Vector3(-basis_ref.z.x, 0.0, -basis_ref.z.z)
		if cam_fwd.length_squared() > 0.0001:
			cam_fwd = cam_fwd.normalized()
		else:
			cam_fwd = Vector3.FORWARD
		cam_right = Vector3(basis_ref.x.x, 0.0, basis_ref.x.z)
		if cam_right.length_squared() > 0.0001:
			cam_right = cam_right.normalized()
		else:
			cam_right = Vector3.RIGHT

	var off_left_alpha: float = 0.0
	var off_left_gun: bool = false
	var off_right_alpha: float = 0.0
	var off_right_gun: bool = false

	# Rust GDExtension fast-path for batch radar angle/priority aggregation (fallback to GDScript below)
	if _perf_core != null:
		var n_b: int = _sound_blips.size()
		if _radar_pos_buf.size() != n_b:
			_radar_pos_buf.resize(n_b)
			_radar_typ_buf.resize(n_b)
			_radar_rad_buf.resize(n_b)
		for i in range(n_b):
			var b_i: Dictionary = _sound_blips[i]
			_radar_pos_buf[i] = b_i["world_pos"] as Vector3
			_radar_typ_buf[i] = 1 if str(b_i["kind"]) == "gunshot" else 0
			_radar_rad_buf[i] = float(b_i.get("range", 95.0))
		var cam_yaw: float = atan2(-cam_fwd.x, -cam_fwd.z)
		var packed_r: PackedFloat32Array = _perf_core.call("compute_radar_blips", cam_origin, cam_yaw, _radar_pos_buf, _radar_typ_buf, _radar_rad_buf, SOUND_RADAR_MAX_BLIPS)
		var idx_r: int = 0
		while idx_r + 2 < packed_r.size():
			var rel_deg: float = rad_to_deg(packed_r[idx_r])
			var inten_r: float = packed_r[idx_r + 1]
			var is_gun_r: bool = (packed_r[idx_r + 2] >= 0.5)
			idx_r += 3
			var alpha_r: float = clampf(0.48 + 0.52 * inten_r, 0.0, 0.98)
			var sc_r: float = lerpf(0.76, 1.18, inten_r)
			if rel_deg < -half_fov_deg:
				if is_gun_r and not off_left_gun:
					off_left_gun = true
					off_left_alpha = alpha_r
				elif is_gun_r == off_left_gun:
					off_left_alpha = maxf(off_left_alpha, alpha_r)
			elif rel_deg > half_fov_deg:
				if is_gun_r and not off_right_gun:
					off_right_gun = true
					off_right_alpha = alpha_r
				elif is_gun_r == off_right_gun:
					off_right_alpha = maxf(off_right_alpha, alpha_r)
			else:
				var bx_r: float = clampf(center_x + rel_deg * px_per_deg, track_left + 16.0, track_right - 16.0)
				_draw_soundprint_waveform(bx_r, center_y, is_gun_r, alpha_r, sc_r, float(Time.get_ticks_msec()) * 0.001)
		if off_left_alpha > 0.04:
			_draw_side_arrow(12.0, center_y, -1.0, Color(1.0, 0.16, 0.16, off_left_alpha) if off_left_gun else Color(0.97, 0.98, 1.0, off_left_alpha))
		if off_right_alpha > 0.04:
			_draw_side_arrow(sz.x - 12.0, center_y, 1.0, Color(1.0, 0.16, 0.16, off_right_alpha) if off_right_gun else Color(0.97, 0.98, 1.0, off_right_alpha))
		return

	for b in _sound_blips:
		var wpos: Vector3 = b["world_pos"] as Vector3
		var is_gun: bool = (str(b["kind"]) == "gunshot")
		var ttl: float = float(b["ttl"])
		var max_ttl: float = maxf(0.1, float(b["max_ttl"]))
		var fade: float = clampf(ttl / max_ttl, 0.0, 1.0)
		var inten: float = float(b["intensity"])
		var alpha: float = clampf(fade * (0.48 + 0.52 * inten), 0.0, 0.98)
		var sc: float = lerpf(0.76, 1.18, inten)

		var to_s: Vector3 = wpos - cam_origin
		to_s.y = 0.0
		var rel_x: float = to_s.dot(cam_right)
		var rel_f: float = to_s.dot(cam_fwd)
		var rel_deg: float = rad_to_deg(atan2(rel_x, rel_f))

		if rel_deg < -half_fov_deg:
			if is_gun and not off_left_gun:
				off_left_gun = true
				off_left_alpha = alpha
			elif is_gun == off_left_gun:
				off_left_alpha = maxf(off_left_alpha, alpha)
			continue
		elif rel_deg > half_fov_deg:
			if is_gun and not off_right_gun:
				off_right_gun = true
				off_right_alpha = alpha
			elif is_gun == off_right_gun:
				off_right_alpha = maxf(off_right_alpha, alpha)
			continue

		# In-view soundprint on the top compass bar
		var bx: float = clampf(center_x + rel_deg * px_per_deg, track_left + 16.0, track_right - 16.0)
		_draw_soundprint_waveform(bx, center_y, is_gun, alpha, sc, ttl)

	# Small directional side arrows (< / >) when sound is behind or outside +/- 60 deg
	if off_left_alpha > 0.04:
		var col_l: Color = Color(1.0, 0.16, 0.16, off_left_alpha) if off_left_gun else Color(0.97, 0.98, 1.0, off_left_alpha)
		_draw_side_arrow(12.0, center_y, -1.0, col_l)
	if off_right_alpha > 0.04:
		var col_r: Color = Color(1.0, 0.16, 0.16, off_right_alpha) if off_right_gun else Color(0.97, 0.98, 1.0, off_right_alpha)
		_draw_side_arrow(sz.x - 12.0, center_y, 1.0, col_r)


func _draw_soundprint_waveform(cx: float, cy: float, is_gunshot: bool, alpha: float, sc: float, ttl: float) -> void:
	# Arena Breakout-style symmetrical vertical soundprint bars:
	# White diamond waveform for footsteps, Red spiky waveform for gunshots
	var profile: PackedFloat32Array = GUN_WAVE_PROFILE if is_gunshot else STEP_WAVE_PROFILE
	var bar_count: int = profile.size()
	var bar_step: float = 3.2 if is_gunshot else 3.0
	var bar_w: float = 2.0 if is_gunshot else 1.9
	var max_half_h: float = (13.0 if is_gunshot else 10.0) * sc
	var pulse: float = 0.88 + 0.12 * sin(ttl * 18.0)
	var col: Color = Color(1.0, 0.14, 0.14, alpha) if is_gunshot else Color(0.96, 0.98, 1.0, alpha)
	var glow_col: Color = Color(1.0, 0.18, 0.12, alpha * 0.28) if is_gunshot else Color(0.92, 0.96, 1.0, alpha * 0.20)
	var start_x: float = cx - float(bar_count - 1) * 0.5 * bar_step

	# Subtle backing glow behind the waveform peak
	_sound_radar_canvas.draw_rect(Rect2(start_x - 2.0, cy - max_half_h * 0.45, float(bar_count - 1) * bar_step + 4.0, max_half_h * 0.90), glow_col, true)
	for i in range(bar_count):
		var x: float = start_x + float(i) * bar_step
		var hh: float = maxf(2.0, profile[i] * max_half_h * pulse)
		_sound_radar_canvas.draw_line(Vector2(x, cy - hh), Vector2(x, cy + hh), col, bar_w, false)


func _draw_side_arrow(cx: float, cy: float, dir_sign: float, col: Color) -> void:
	# Crisp small side chevron arrow (< for left/behind-left, > for right/behind-right)
	var tip := Vector2(cx + dir_sign * 7.5, cy)
	var top_p := Vector2(cx - dir_sign * 3.5, cy - 6.5)
	var bot_p := Vector2(cx - dir_sign * 3.5, cy + 6.5)
	var inner := Vector2(cx + dir_sign * 0.5, cy)
	_sound_radar_canvas.draw_colored_polygon(PackedVector2Array([tip, top_p, inner, bot_p]), col)
	# Secondary tiny echo chevron for instant peripheral readability
	var dx: float = -dir_sign * 5.5
	var col2 := Color(col.r, col.g, col.b, col.a * 0.45)
	_sound_radar_canvas.draw_line(top_p + Vector2(dx, 1.5), tip + Vector2(dx, 0.0), col2, 1.6, true)
	_sound_radar_canvas.draw_line(bot_p + Vector2(dx, -1.5), tip + Vector2(dx, 0.0), col2, 1.6, true)


func _build_bot_subtitle_hud() -> void:
	if _bot_subtitle_panel != null:
		return
	_bot_subtitle_panel = PanelContainer.new()
	_bot_subtitle_panel.name = "BotSubtitlePanel"
	_bot_subtitle_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bot_subtitle_panel.anchor_left = 0.5
	_bot_subtitle_panel.anchor_right = 0.5
	_bot_subtitle_panel.anchor_top = 1.0
	_bot_subtitle_panel.anchor_bottom = 1.0
	_bot_subtitle_panel.offset_left = -310.0
	_bot_subtitle_panel.offset_right = 310.0
	_bot_subtitle_panel.offset_top = -132.0
	_bot_subtitle_panel.offset_bottom = -100.0
	_bot_subtitle_panel.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.06, 0.08, 0.72)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 12.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	_bot_subtitle_panel.add_theme_stylebox_override("panel", sb)
	_bot_subtitle_label = Label.new()
	_bot_subtitle_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bot_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bot_subtitle_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_bot_subtitle_label.add_theme_font_size_override("font_size", 14)
	_bot_subtitle_label.add_theme_color_override("font_color", Color(0.95, 0.94, 0.88, 1.0))
	_bot_subtitle_panel.add_child(_bot_subtitle_label)
	add_child(_bot_subtitle_panel)


func show_bot_subtitle(speaker_tag: String, text: String, duration_sec: float = 2.5) -> void:
	if _bot_subtitle_panel == null:
		_build_bot_subtitle_hud()
	if _bot_subtitle_label:
		_bot_subtitle_label.text = "%s \"%s\"" % [speaker_tag, text]
	_bot_subtitle_duration = maxf(1.5, duration_sec + 0.35)
	_bot_subtitle_timer = _bot_subtitle_duration
	if _bot_subtitle_panel:
		_bot_subtitle_panel.modulate.a = 1.0
		_bot_subtitle_panel.visible = true


func _update_bot_subtitle(delta: float) -> void:
	if _bot_subtitle_timer <= 0.0 or _bot_subtitle_panel == null:
		return
	_bot_subtitle_timer -= delta
	if _bot_subtitle_timer <= 0.0:
		_bot_subtitle_panel.visible = false
	elif _bot_subtitle_timer < 0.45:
		_bot_subtitle_panel.modulate.a = clampf(_bot_subtitle_timer / 0.45, 0.0, 1.0)
