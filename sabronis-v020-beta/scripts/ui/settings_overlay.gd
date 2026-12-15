extends Control
class_name SabronisSettingsOverlay

## Arena Breakout-styled Settings Overlay (Audio, Controls, Graphics/HUD, Data).
## Touch-friendly sliders + +/- step buttons, live application via SabronisSettings.

signal closed
signal toast_requested(message: String, ok: bool)
signal hud_editor_requested

var _player: PlayerController
var _active_tab: String = "audio" # "audio" | "controls" | "graphics" | "data"
var _built: bool = false
var _reset_confirm_pending: bool = false
var _suppress_refresh: bool = false

var _tab_btns: Dictionary = {}
var _content_vbox: VBoxContainer
var _status_lbl: Label
var _scroll: ScrollContainer


func _settings() -> Node:
	return get_node_or_null("/root/SabronisSettings")


func _ready() -> void:
	_build_ui()
	var s_mgr := _settings()
	if s_mgr and not s_mgr.settings_changed.is_connected(_on_settings_changed):
		s_mgr.settings_changed.connect(_on_settings_changed)


func setup(player: PlayerController) -> void:
	_player = player


func open_overlay(initial_tab: String = "") -> void:
	if not initial_tab.is_empty():
		_active_tab = initial_tab
	_reset_confirm_pending = false
	_build_ui()
	if _player:
		_player.external_ui_open = true
		_player.set_firing(false)
		_player.set_ads(false)
		_player.reset_touch_ids()
	SabronisUITheme.animate_overlay_open(self, 0.18)
	_refresh_ui()


func close_overlay() -> void:
	if SabronisAudio:
		SabronisAudio.play_sfx("sfx_ui_click", -5.0, 0.96, 1.04, 40)
	_reset_confirm_pending = false
	if _player:
		_player.external_ui_open = false
	SabronisUITheme.animate_overlay_close(self, Callable(), 0.14)
	closed.emit()


func _build_ui() -> void:
	if _built:
		return
	_built = true

	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	mouse_filter = Control.MOUSE_FILTER_STOP
	SabronisUITheme.apply_theme(self)

	var dimmer := ColorRect.new()
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.03, 0.04, 0.05, 0.88)
	dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dimmer)

	var root_panel := PanelContainer.new()
	root_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_panel.add_theme_stylebox_override("panel", SabronisUITheme.make_panel(SabronisUITheme.COL_BG, Color.TRANSPARENT, 0, 0))
	add_child(root_panel)

	var main_vbox := VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 0)
	root_panel.add_child(main_vbox)

	# Header Bar
	var hbar := PanelContainer.new()
	hbar.custom_minimum_size = Vector2(0, 56)
	hbar.add_theme_stylebox_override("panel", SabronisUITheme.make_header_bar_style())
	main_vbox.add_child(hbar)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 12)
	hbar.add_child(hbox)

	var title := Label.new()
	title.text = "PENGATURAN"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", SabronisUITheme.COL_TEXT)
	var fb := SabronisUITheme.font_bold()
	if fb:
		title.add_theme_font_override("font", fb)
	hbox.add_child(title)

	var tabs_box := HBoxContainer.new()
	tabs_box.add_theme_constant_override("separation", 6)
	tabs_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(tabs_box)

	var tabs := [
		["audio", "AUDIO"],
		["controls", "KONTROL"],
		["graphics", "GRAFIS & HUD"],
		["data", "DATA"]
	]
	for tdef in tabs:
		var tid: String = str(tdef[0])
		var tbtn := Button.new()
		tbtn.text = str(tdef[1])
		tbtn.custom_minimum_size = Vector2(126, 42)
		tbtn.focus_mode = Control.FOCUS_NONE
		tbtn.pressed.connect(_select_tab.bind(tid))
		tabs_box.add_child(tbtn)
		_tab_btns[tid] = tbtn

	_status_lbl = Label.new()
	_status_lbl.text = ""
	_status_lbl.add_theme_font_size_override("font_size", 16)
	_status_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_SAFE)
	hbox.add_child(_status_lbl)

	var close_btn := Button.new()
	close_btn.custom_minimum_size = Vector2(56, 44)
	close_btn.focus_mode = Control.FOCUS_NONE
	SabronisUITheme.apply_close_icon(close_btn)
	close_btn.pressed.connect(close_overlay)
	hbox.add_child(close_btn)

	# Body Scroll Area
	var body_margin := MarginContainer.new()
	body_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_margin.add_theme_constant_override("margin_left", 24)
	body_margin.add_theme_constant_override("margin_right", 24)
	body_margin.add_theme_constant_override("margin_top", 16)
	body_margin.add_theme_constant_override("margin_bottom", 16)
	main_vbox.add_child(body_margin)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body_margin.add_child(_scroll)
	SabronisUITheme.enable_touch_drag_scroll(_scroll)

	_content_vbox = VBoxContainer.new()
	_content_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	_content_vbox.add_theme_constant_override("separation", 10)
	_scroll.add_child(_content_vbox)


func _select_tab(tab_id: String) -> void:
	if SabronisAudio:
		SabronisAudio.play_sfx("sfx_ui_click", -5.0, 0.96, 1.04, 40)
	_active_tab = tab_id
	_reset_confirm_pending = false
	_refresh_ui()
	SabronisUITheme.animate_tab_content(_content_vbox, 18.0, 0.18)


func _on_settings_changed() -> void:
	if visible and not _suppress_refresh:
		_refresh_ui()


func _refresh_ui() -> void:
	if not _built or not _content_vbox:
		return

	for tid in _tab_btns.keys():
		var btn := _tab_btns[tid] as Button
		if btn:
			SabronisUITheme.style_tab_button(btn, tid == _active_tab)

	for ch in _content_vbox.get_children():
		ch.queue_free()

	var s_mgr := _settings()
	if not s_mgr:
		return

	match _active_tab:
		"audio":
			_add_section_header("PENGATURAN AUDIO & SUARA")
			_add_slider_row(
				"Volume Master",
				"Mengatur seluruh keluaran suara game",
				float(s_mgr.get("master_volume")), 0.0, 1.0, 0.05,
				func(v: float) -> String: return "%d%%" % int(round(v * 100.0)),
				func(v: float, save_now: bool = true) -> void: s_mgr.call("set_setting", "master_volume", v, save_now)
			)
			_add_slider_row(
				"Volume Efek (SFX)",
				"Tembakan senjata, reload, langkah kaki, UI & hitmarker",
				float(s_mgr.get("sfx_volume")), 0.0, 1.0, 0.05,
				func(v: float) -> String: return "%d%%" % int(round(v * 100.0)),
				func(v: float, save_now: bool = true) -> void: s_mgr.call("set_setting", "sfx_volume", v, save_now)
			)
			_add_slider_row(
				"Volume Ambient",
				"Suara angin, hutan Novigrad, dan suasana sekitar",
				float(s_mgr.get("ambient_volume")), 0.0, 1.0, 0.05,
				func(v: float) -> String: return "%d%%" % int(round(v * 100.0)),
				func(v: float, save_now: bool = true) -> void: s_mgr.call("set_setting", "ambient_volume", v, save_now)
			)
			_add_slider_row(
				"Volume Musik Lobi",
				"Musik latar Main Menu dan Base Hideout (otomatis berhenti saat Raid)",
				float(s_mgr.get("lobby_music_volume")), 0.0, 1.0, 0.05,
				func(v: float) -> String: return "%d%%" % int(round(v * 100.0)),
				func(v: float, save_now: bool = true) -> void: s_mgr.call("set_setting", "lobby_music_volume", v, save_now)
			)
			_add_toggle_row(
				"Bisukan Semua Suara (Mute)",
				"Matikan seluruh audio secara instan",
				bool(s_mgr.get("muted")), "BISU", "AKTIF",
				func(b: bool) -> void: s_mgr.call("set_setting", "muted", b)
			)
			_add_action_row(
				"Uji Suara (Test Audio)",
				"Putar efek tembakan untuk mengecek level volume Master & SFX",
				"TES SUARA", false, func() -> void:
					if SabronisAudio:
						SabronisAudio.play_sfx("sfx_shot_sbr74m", -3.0, 0.98, 1.02)
					_set_status("Memutar suara uji...", true)
			)

		"controls":
			_add_section_header("KONTROL SENTUH, TATA LETAK HUD & KAMERA")
			_add_action_row(
				"Tata Letak & Ukuran Tombol HUD",
				"Geser posisi dan ubah ukuran tiap tombol & Joystick sesuka hati",
				"ATUR HUD", false, func() -> void:
					hud_editor_requested.emit()
			)
			_add_slider_row(
				"Sensitivitas Kamera Sentuh",
				"Kecepatan putaran kamera saat menggeser layar",
				float(s_mgr.get("touch_sensitivity")), 0.4, 2.5, 0.05,
				func(v: float) -> String: return "%.2fx" % v,
				func(v: float, save_now: bool = true) -> void: s_mgr.call("set_setting", "touch_sensitivity", v, save_now)
			)
			_add_slider_row(
				"Sensitivitas Bidik (ADS)",
				"Pengali sensitivitas saat membidik melalui optic / ADS",
				float(s_mgr.get("ads_sensitivity_mult")), 0.3, 1.5, 0.05,
				func(v: float) -> String: return "%.2fx" % v,
				func(v: float, save_now: bool = true) -> void: s_mgr.call("set_setting", "ads_sensitivity_mult", v, save_now)
			)
			_add_slider_row(
				"Field of View (FOV)",
				"Sudut pandang kamera (Default 75°)",
				float(s_mgr.get("fov")), 65.0, 95.0, 1.0,
				func(v: float) -> String: return "%d°" % int(round(v)),
				func(v: float, save_now: bool = true) -> void: s_mgr.call("set_setting", "fov", v, save_now)
			)
			_add_toggle_row(
				"Mode Bidik (ADS)",
				"TOGGLE: tap untuk buka/tutup ADS  |  TAHAN: tahan tombol ADS",
				bool(s_mgr.get("ads_hold_mode")), "TAHAN", "TOGGLE",
				func(b: bool) -> void: s_mgr.call("set_setting", "ads_hold_mode", b)
			)
			_add_toggle_row(
				"Balik Sumbu Vertikal (Invert Y)",
				"Membalik arah atas/bawah saat menggeser kamera",
				bool(s_mgr.get("invert_y")), "YA", "TIDAK",
				func(b: bool) -> void: s_mgr.call("set_setting", "invert_y", b)
			)
			_add_toggle_row(
				"Auto-Sprint Joystick",
				"Otomatis berlari saat joystick didorong penuh ke depan",
				bool(s_mgr.get("auto_sprint")), "AKTIF", "MATI",
				func(b: bool) -> void: s_mgr.call("set_setting", "auto_sprint", b)
			)

		"graphics":
			_add_section_header("GRAFIS, PERFORMA ANDROID & HUD")
			_add_quality_row()
			_add_slider_row(
				"Resolusi 3D",
				"Skala render 3D (50% untuk HP kentang, 75% seimbang, 100% penuh)",
				float(s_mgr.get("render_scale")), 0.50, 1.00, 0.05,
				func(v: float) -> String: return "%d%%" % int(round(v * 100.0)),
				func(v: float, save_now: bool = true) -> void: s_mgr.call("set_setting", "render_scale", v, save_now)
			)
			_add_segmented_row(
				"Bayangan (Shadows)",
				"OFF: tanpa bayangan  |  LOW: Orthogonal 1024 (65m)  |  HIGH: 2-Split 2048 (105m)",
				str(s_mgr.get("shadow_quality")),
				[["off", "OFF"], ["low", "LOW"], ["high", "HIGH"]],
				func(val: Variant) -> void: s_mgr.call("set_setting", "shadow_quality", str(val))
			)
			_add_segmented_row(
				"Anti-Aliasing",
				"OFF: FPS maksimal  |  FXAA: ringan  |  MSAA 2X: tepi objek tajam (HIGH)",
				str(s_mgr.get("aa_mode")),
				[["off", "OFF"], ["fxaa", "FXAA"], ["msaa2x", "MSAA 2X"]],
				func(val: Variant) -> void: s_mgr.call("set_setting", "aa_mode", str(val))
			)
			_add_toggle_row(
				"Bloom / Glow Halus",
				"Kilatan lembut pada muzzle flash & lampu ekstraksi (HIGH)",
				bool(s_mgr.get("bloom_enabled")), "ON", "OFF",
				func(b: bool) -> void: s_mgr.call("set_setting", "bloom_enabled", b)
			)
			_add_segmented_row(
				"Jarak Pandang & Culling",
				"DEKAT: 120m (LOW)  |  SEDANG: 180m (MEDIUM)  |  JAUH: 260m (HIGH)",
				str(s_mgr.get("render_distance")),
				[["near", "DEKAT"], ["medium", "SEDANG"], ["far", "JAUH"]],
				func(val: Variant) -> void: s_mgr.call("set_setting", "render_distance", str(val))
			)
			_add_toggle_row(
				"Efek Kabut Taktis (Fog)",
				"Kabut horizon Novigrad untuk menyamarkan batas culling jarak jauh",
				bool(s_mgr.get("fog_enabled")), "ON", "OFF",
				func(b: bool) -> void: s_mgr.call("set_setting", "fog_enabled", b)
			)
			_add_segmented_row(
				"Target FPS",
				"Batasi FPS untuk hemat baterai atau pilih UNLIMITED",
				int(s_mgr.get("max_fps")),
				[[30, "30"], [60, "60"], [0, "UNLIMITED"]],
				func(val: Variant) -> void: s_mgr.call("set_setting", "max_fps", int(val))
			)
			_add_toggle_row(
				"Tampilkan FPS",
				"Tampilkan label kecil FPS & preset aktif secara real-time di pojok layar",
				bool(s_mgr.get("show_fps")), "ON", "OFF",
				func(b: bool) -> void: s_mgr.call("set_setting", "show_fps", b)
			)
			_add_toggle_row(
				"Goyangan Kamera Berjalan (Headbob)",
				"Efek ayunan ringan kamera saat berjalan & berlari",
				bool(s_mgr.get("headbob_enabled")), "AKTIF", "MATI",
				func(b: bool) -> void: s_mgr.call("set_setting", "headbob_enabled", b)
			)
			_add_toggle_row(
				"Efek Vignette Damage Merah",
				"Kilatan tepi merah saat tertembak & detak HP rendah",
				bool(s_mgr.get("damage_vignette_enabled")), "AKTIF", "MATI",
				func(b: bool) -> void: s_mgr.call("set_setting", "damage_vignette_enabled", b)
			)
			_add_section_header("GRAFIS LANJUTAN (VISUAL & HP KENTANG)")
			_add_segmented_row(
				"Mode Warna (Tonemap)",
				"AgX: kontras sinematik ala film (~0 ms)  |  KLASIK: Reinhardt lembut",
				str(s_mgr.get("tonemap_style")),
				[["agx", "AgX"], ["reinhardt", "KLASIK"]],
				func(val: Variant) -> void: s_mgr.call("set_setting", "tonemap_style", str(val))
			)
			_add_toggle_row(
				"Pantulan Cahaya Tanah (Fake GI)",
				"Cahaya pantulan halus dari tanah agar bagian bawah objek tidak gelap mati",
				bool(s_mgr.get("bounce_light_enabled")), "ON", "OFF",
				func(b: bool) -> void: s_mgr.call("set_setting", "bounce_light_enabled", b)
			)
			_add_toggle_row(
				"Bayangan Kontak Bot (Blob Shadow)",
				"Bayangan bundar ultra-ringan (1 draw call) di bawah kaki bot saat shadow OFF",
				bool(s_mgr.get("contact_shadows_enabled")), "ON", "OFF",
				func(b: bool) -> void: s_mgr.call("set_setting", "contact_shadows_enabled", b)
			)
			_add_segmented_row(
				"Agresivitas Mesh LOD",
				"Menurunkan poligon objek jauh lebih cepat (6–8 untuk HP kentang)",
				float(s_mgr.get("mesh_lod_bias")),
				[[2.0, "DETAIL"], [4.0, "SEDANG"], [6.0, "HEMAT"], [8.0, "ULTRA"]],
				func(val: Variant) -> void: s_mgr.call("set_setting", "mesh_lod_bias", float(val))
			)
			_add_toggle_row(
				"Mode Layar 720p (Boost HP Kentang)",
				"Kunci resolusi viewport 720p penuh (hemat GPU drastis di layar 1080p/2K)",
				bool(s_mgr.get("low_res_viewport")), "720P BOOST", "NATIVE UI",
				func(b: bool) -> void: s_mgr.call("set_setting", "low_res_viewport", b)
			)

		"data":
			_add_section_header("MANAJEMEN SIMPANAN & PENGATURAN")
			_add_action_row(
				"Simpan Progres Sekarang",
				"Simpan uang, reputasi, stash, loadout & kontrak ke perangkat",
				"SIMPAN", false, _on_manual_save_pressed
			)
			_add_action_row(
				"Kembalikan Pengaturan Default",
				"Reset seluruh slider Audio, Kontrol, Grafis & HUD ke awal",
				"RESET SETELAN", false, _on_reset_defaults_pressed
			)
			var reset_btn_lbl: String = "YAKIN? TAP LAGI" if _reset_confirm_pending else "RESET PROFIL"
			_add_action_row(
				"Mulai Profil Baru (Reset Progres)",
				"Hapus progres saat ini dan mulai ulang dengan perlengkapan awal",
				reset_btn_lbl, true, _on_reset_profile_pressed
			)

	var bot_sp := Control.new()
	bot_sp.custom_minimum_size = Vector2(0, 28)
	bot_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content_vbox.add_child(bot_sp)


func _make_card() -> PanelContainer:
	var pc := PanelContainer.new()
	pc.mouse_filter = Control.MOUSE_FILTER_PASS
	pc.add_theme_stylebox_override("panel", SabronisUITheme.make_panel(SabronisUITheme.COL_CARD, SabronisUITheme.COL_SLOT_BORDER, 0, 1, 16, 12))
	return pc


func _add_section_header(title: String) -> void:
	var lbl := Label.new()
	lbl.text = title
	lbl.add_theme_font_size_override("font_size", 17)
	lbl.add_theme_color_override("font_color", SabronisUITheme.COL_ACCENT)
	var fb := SabronisUITheme.font_bold()
	if fb:
		lbl.add_theme_font_override("font", fb)
	_content_vbox.add_child(lbl)


func _add_label_block(title: String, desc: String) -> VBoxContainer:
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t_lbl := Label.new()
	t_lbl.text = title
	t_lbl.add_theme_font_size_override("font_size", 17)
	t_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_TEXT)
	t_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(t_lbl)
	if not desc.is_empty():
		var d_lbl := Label.new()
		d_lbl.text = desc
		d_lbl.add_theme_font_size_override("font_size", 15)
		d_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_MUTED)
		d_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(d_lbl)
	return vb


func _add_slider_row(title: String, desc: String, val: float, min_v: float, max_v: float, step_v: float, fmt: Callable, on_change: Callable) -> void:
	var card := _make_card()
	var hb := HBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_PASS
	hb.add_theme_constant_override("separation", 14)
	card.add_child(hb)
	hb.add_child(_add_label_block(title, desc))

	var ctrl_box := HBoxContainer.new()
	ctrl_box.mouse_filter = Control.MOUSE_FILTER_PASS
	ctrl_box.add_theme_constant_override("separation", 8)
	hb.add_child(ctrl_box)

	var val_lbl := Label.new()
	val_lbl.custom_minimum_size = Vector2(68, 0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.text = str(fmt.call(val))
	val_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	val_lbl.add_theme_font_size_override("font_size", 17)
	val_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_ACCENT)
	var fb := SabronisUITheme.font_bold()
	if fb:
		val_lbl.add_theme_font_override("font", fb)

	var slider := HSlider.new()
	slider.custom_minimum_size = Vector2(210, 44)
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step_v
	slider.value = val
	slider.mouse_filter = Control.MOUSE_FILTER_PASS
	slider.focus_mode = Control.FOCUS_NONE

	var btn_minus := Button.new()
	btn_minus.text = "-"
	btn_minus.custom_minimum_size = Vector2(44, 44)
	btn_minus.mouse_filter = Control.MOUSE_FILTER_PASS
	btn_minus.focus_mode = Control.FOCUS_NONE
	SabronisUITheme.style_button(btn_minus)

	var btn_plus := Button.new()
	btn_plus.text = "+"
	btn_plus.custom_minimum_size = Vector2(44, 44)
	btn_plus.mouse_filter = Control.MOUSE_FILTER_PASS
	btn_plus.focus_mode = Control.FOCUS_NONE
	SabronisUITheme.style_button(btn_plus)

	slider.value_changed.connect(func(nv: float) -> void:
		val_lbl.text = str(fmt.call(nv))
		_suppress_refresh = true
		on_change.call(nv, false)
		_suppress_refresh = false
	)
	slider.drag_ended.connect(func(_changed: bool) -> void:
		var s_mgr := _settings()
		if s_mgr:
			s_mgr.call("save_settings")
	)
	btn_minus.pressed.connect(func() -> void:
		if SabronisAudio:
			SabronisAudio.play_sfx("sfx_ui_click", -6.0, 0.96, 1.04, 30)
		var nv := clampf(slider.value - step_v, min_v, max_v)
		_suppress_refresh = true
		slider.value = nv
		val_lbl.text = str(fmt.call(nv))
		on_change.call(nv, true)
		_suppress_refresh = false
	)
	btn_plus.pressed.connect(func() -> void:
		if SabronisAudio:
			SabronisAudio.play_sfx("sfx_ui_click", -6.0, 0.96, 1.04, 30)
		var nv := clampf(slider.value + step_v, min_v, max_v)
		_suppress_refresh = true
		slider.value = nv
		val_lbl.text = str(fmt.call(nv))
		on_change.call(nv, true)
		_suppress_refresh = false
	)

	ctrl_box.add_child(btn_minus)
	ctrl_box.add_child(slider)
	ctrl_box.add_child(btn_plus)
	ctrl_box.add_child(val_lbl)
	_content_vbox.add_child(card)


func _add_toggle_row(title: String, desc: String, cur_val: bool, on_txt: String, off_txt: String, on_toggle: Callable) -> void:
	var card := _make_card()
	var hb := HBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_PASS
	hb.add_theme_constant_override("separation", 14)
	card.add_child(hb)
	hb.add_child(_add_label_block(title, desc))

	var btn := Button.new()
	btn.custom_minimum_size = Vector2(142, 46)
	btn.mouse_filter = Control.MOUSE_FILTER_PASS
	btn.focus_mode = Control.FOCUS_NONE
	if cur_val:
		SabronisUITheme.make_cta_button(btn, on_txt)
	else:
		SabronisUITheme.style_button(btn)
		btn.text = off_txt
	btn.pressed.connect(func() -> void:
		if SabronisAudio:
			SabronisAudio.play_sfx("sfx_ui_click", -5.0, 0.96, 1.04, 40)
		on_toggle.call(not cur_val)
	)
	hb.add_child(btn)
	_content_vbox.add_child(card)


func _add_quality_row() -> void:
	var card := _make_card()
	var hb := HBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_PASS
	hb.add_theme_constant_override("separation", 14)
	card.add_child(hb)
	var s_mgr := _settings()
	var cur_q: String = str(s_mgr.get("graphics_quality")) if s_mgr else "medium"
	var sub_txt: String = "Preset aktif: KUSTOM (diatur manual)" if cur_q == "custom" else "ULTRA LOW (HP Kentang)  •  LOW (65%)  •  MEDIUM (75%)  •  HIGH (95%)"
	hb.add_child(_add_label_block("Preset Kualitas Grafis", sub_txt))

	var seg := HBoxContainer.new()
	seg.mouse_filter = Control.MOUSE_FILTER_PASS
	seg.add_theme_constant_override("separation", 6)
	hb.add_child(seg)

	var opts := [["ultra_low", "ULTRA LOW"], ["low", "LOW"], ["medium", "MEDIUM"], ["high", "HIGH"]]
	for opt in opts:
		var qid: String = str(opt[0])
		var qlbl: String = str(opt[1])
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(96, 46)
		btn.mouse_filter = Control.MOUSE_FILTER_PASS
		btn.focus_mode = Control.FOCUS_NONE
		if cur_q == qid:
			SabronisUITheme.make_cta_button(btn, qlbl)
		else:
			SabronisUITheme.style_button(btn)
			btn.text = qlbl
		btn.pressed.connect(func() -> void:
			if SabronisAudio:
				SabronisAudio.play_sfx("sfx_ui_click", -5.0, 0.96, 1.04, 40)
			var s_m := _settings()
			if s_m:
				s_m.call("apply_graphics_preset", qid)
		)
		seg.add_child(btn)
	_content_vbox.add_child(card)


func _add_segmented_row(title: String, desc: String, cur_val: Variant, opts: Array, on_pick: Callable) -> void:
	var card := _make_card()
	var hb := HBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_PASS
	hb.add_theme_constant_override("separation", 14)
	card.add_child(hb)
	hb.add_child(_add_label_block(title, desc))

	var seg := HBoxContainer.new()
	seg.mouse_filter = Control.MOUSE_FILTER_PASS
	seg.add_theme_constant_override("separation", 6)
	hb.add_child(seg)

	var seg_w: float = 88.0 if opts.size() >= 4 else 112.0
	for opt in opts:
		var oval: Variant = opt[0]
		var olbl: String = str(opt[1])
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(seg_w, 46)
		btn.mouse_filter = Control.MOUSE_FILTER_PASS
		btn.focus_mode = Control.FOCUS_NONE
		if oval == cur_val:
			SabronisUITheme.make_cta_button(btn, olbl)
		else:
			SabronisUITheme.style_button(btn)
			btn.text = olbl
		btn.pressed.connect(func() -> void:
			if SabronisAudio:
				SabronisAudio.play_sfx("sfx_ui_click", -5.0, 0.96, 1.04, 40)
			on_pick.call(oval)
		)
		seg.add_child(btn)
	_content_vbox.add_child(card)


func _add_action_row(title: String, desc: String, btn_text: String, is_danger: bool, on_press: Callable) -> void:
	var card := _make_card()
	var hb := HBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_PASS
	hb.add_theme_constant_override("separation", 14)
	card.add_child(hb)
	hb.add_child(_add_label_block(title, desc))

	var btn := Button.new()
	btn.custom_minimum_size = Vector2(168, 46)
	btn.mouse_filter = Control.MOUSE_FILTER_PASS
	btn.focus_mode = Control.FOCUS_NONE
	if is_danger:
		SabronisUITheme.style_button(btn, Color(0.32, 0.12, 0.12, 0.96), SabronisUITheme.COL_DANGER, Color(0.45, 0.15, 0.15, 0.98), 1)
		btn.text = btn_text
		btn.add_theme_color_override("font_color", Color.WHITE)
	else:
		SabronisUITheme.make_cta_button(btn, btn_text)
	btn.pressed.connect(func() -> void:
		if SabronisAudio:
			SabronisAudio.play_sfx("sfx_ui_click", -5.0, 0.96, 1.04, 40)
		on_press.call()
	)
	hb.add_child(btn)
	_content_vbox.add_child(card)


func _set_status(msg: String, ok: bool) -> void:
	if _status_lbl:
		_status_lbl.text = msg
		_status_lbl.add_theme_color_override("font_color", SabronisUITheme.COL_SAFE if ok else SabronisUITheme.COL_DANGER)
	toast_requested.emit(msg, ok)


func _on_manual_save_pressed() -> void:
	var ok: bool = SaveManager.save_game() if SaveManager else false
	_set_status("Progres tersimpan!" if ok else "Gagal menyimpan progres!", ok)


func _on_reset_defaults_pressed() -> void:
	var s_mgr := _settings()
	if s_mgr:
		s_mgr.call("reset_to_defaults")
		_set_status("Pengaturan dikembalikan ke default.", true)


func _on_reset_profile_pressed() -> void:
	if not _reset_confirm_pending:
		_reset_confirm_pending = true
		_set_status("Tap sekali lagi untuk konfirmasi reset profil!", false)
		_refresh_ui()
		return
	_reset_confirm_pending = false
	if GameState:
		GameState.seed_new_profile()
	if SaveManager:
		SaveManager.save_game()
	close_overlay()
	if GameState:
		GameState.enter_base_hideout()
