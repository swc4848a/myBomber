extends CanvasLayer
class_name GameHUD

signal floor_selected(floor_idx: int)
signal boss_selected(boss_type: String)
signal upgrade_picked(upgrade_id: String)
signal restart_pressed()
signal next_floor_pressed()

var _top_panel: PanelContainer
var _hp_label: Label
var _stage_label: Label
var _obj_label: Label
var _combo_label: Label
var _timer_label: Label
var _skills_label: Label

var _boss_box: VBoxContainer
var _boss_name_label: Label
var _boss_bar: ProgressBar
var _boss_btn_row: HBoxContainer

var _log_box: VBoxContainer
var _modal_bg: ColorRect
var _modal_title: Label
var _modal_desc: Label
var _modal_btn_row: HBoxContainer

var _draft_bg: ColorRect
var _draft_cards_row: HBoxContainer

func _ready() -> void:
	_build_ui()

func _make_style(bg: Color, border: Color = Color(0.28, 0.34, 0.45, 0.9), radius: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(10)
	return sb

func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# --- TOP BAR ---
	_top_panel = PanelContainer.new()
	_top_panel.add_theme_stylebox_override("panel", _make_style(Color(0.08, 0.11, 0.16, 0.88)))
	_top_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_top_panel.offset_left = 12
	_top_panel.offset_right = -12
	_top_panel.offset_top = 10
	root.add_child(_top_panel)

	var top_vbox := VBoxContainer.new()
	top_vbox.add_theme_constant_override("separation", 6)
	_top_panel.add_child(top_vbox)

	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 14)
	top_vbox.add_child(row1)

	_stage_label = Label.new()
	_stage_label.text = "FLOOR 1: 雷區牧羊場"
	_stage_label.add_theme_font_size_override("font_size", 18)
	_stage_label.add_theme_color_override("font_color", Color(0.35, 0.78, 1.0))
	row1.add_child(_stage_label)

	_hp_label = Label.new()
	_hp_label.text = "HP: 3/3"
	_hp_label.add_theme_font_size_override("font_size", 16)
	_hp_label.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35))
	row1.add_child(_hp_label)

	_obj_label = Label.new()
	_obj_label.text = "目標載入中..."
	_obj_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_obj_label.add_theme_font_size_override("font_size", 15)
	row1.add_child(_obj_label)

	_combo_label = Label.new()
	_combo_label.text = ""
	_combo_label.add_theme_font_size_override("font_size", 16)
	_combo_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.2))
	row1.add_child(_combo_label)

	_timer_label = Label.new()
	_timer_label.text = "00:00"
	_timer_label.add_theme_font_size_override("font_size", 15)
	row1.add_child(_timer_label)

	# Row 2: Quick Floor Jump & Skills Status
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 8)
	top_vbox.add_child(row2)

	var floor_names := ["F1 雷區牧羊", "F2 擬態獵殺", "F3 雷區大淘金", "F4 巨獸討伐"]
	for i in range(floor_names.size()):
		var btn := Button.new()
		btn.text = floor_names[i]
		btn.focus_mode = Control.FOCUS_NONE
		var idx := i
		btn.pressed.connect(func(): floor_selected.emit(idx))
		row2.add_child(btn)

	var restart_btn := Button.new()
	restart_btn.text = "↻ 重開 (R)"
	restart_btn.focus_mode = Control.FOCUS_NONE
	restart_btn.pressed.connect(func(): restart_pressed.emit())
	row2.add_child(restart_btn)

	_skills_label = Label.new()
	_skills_label.text = "WASD移動 | Space炸彈 | Shift衝刺 | E踢彈 | F/右鍵插旗 | Q聲納"
	_skills_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_skills_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_skills_label.add_theme_font_size_override("font_size", 13)
	_skills_label.add_theme_color_override("font_color", Color(0.75, 0.80, 0.88))
	row2.add_child(_skills_label)

	# --- BOSS BAR (Floor 4) ---
	_boss_box = VBoxContainer.new()
	_boss_box.visible = false
	_boss_box.add_theme_constant_override("separation", 4)
	top_vbox.add_child(_boss_box)

	_boss_btn_row = HBoxContainer.new()
	_boss_btn_row.add_theme_constant_override("separation", 8)
	_boss_box.add_child(_boss_btn_row)

	var boss_defs := [["worm", "🐛 機械鑽地蟲"], ["magnet", "🧲 磁力機甲"], ["illusion", "🔮 幻術師魔王"]]
	for bd in boss_defs:
		var bbtn := Button.new()
		bbtn.text = bd[1]
		bbtn.focus_mode = Control.FOCUS_NONE
		var btype: String = bd[0]
		bbtn.pressed.connect(func(): boss_selected.emit(btype))
		_boss_btn_row.add_child(bbtn)

	_boss_name_label = Label.new()
	_boss_name_label.text = "BOSS"
	_boss_name_label.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4))
	_boss_btn_row.add_child(_boss_name_label)

	_boss_bar = ProgressBar.new()
	_boss_bar.min_value = 0
	_boss_bar.max_value = 120
	_boss_bar.value = 120
	_boss_bar.custom_minimum_size = Vector2(0, 18)
	_boss_box.add_child(_boss_bar)

	# --- BOTTOM-LEFT EVENT LOG ---
	var log_panel := PanelContainer.new()
	log_panel.add_theme_stylebox_override("panel", _make_style(Color(0.06, 0.08, 0.13, 0.78)))
	log_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	log_panel.offset_left = 12
	log_panel.offset_bottom = -12
	log_panel.offset_top = -140
	log_panel.offset_right = 460
	log_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(log_panel)

	_log_box = VBoxContainer.new()
	_log_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	log_panel.add_child(_log_box)

	# --- ROGUELIKE UPGRADE DRAFT OVERLAY ---
	_draft_bg = ColorRect.new()
	_draft_bg.color = Color(0, 0, 0, 0.72)
	_draft_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_draft_bg.visible = false
	root.add_child(_draft_bg)

	var draft_center := CenterContainer.new()
	draft_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_draft_bg.add_child(draft_center)

	var draft_panel := PanelContainer.new()
	draft_panel.add_theme_stylebox_override("panel", _make_style(Color(0.10, 0.13, 0.20, 0.96), Color(0.35, 0.75, 1.0), 14))
	draft_center.add_child(draft_panel)

	var draft_vbox := VBoxContainer.new()
	draft_vbox.add_theme_constant_override("separation", 16)
	draft_panel.add_child(draft_vbox)

	var draft_title := Label.new()
	draft_title.text = "⚡ 樓層清空！選擇一項 Roguelike 強化模組 ⚡"
	draft_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	draft_title.add_theme_font_size_override("font_size", 22)
	draft_title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.25))
	draft_vbox.add_child(draft_title)

	_draft_cards_row = HBoxContainer.new()
	_draft_cards_row.add_theme_constant_override("separation", 14)
	draft_vbox.add_child(_draft_cards_row)

	# --- ENDGAME MODAL ---
	_modal_bg = ColorRect.new()
	_modal_bg.color = Color(0, 0, 0, 0.72)
	_modal_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_bg.visible = false
	root.add_child(_modal_bg)

	var modal_center := CenterContainer.new()
	modal_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal_bg.add_child(modal_center)

	var modal_panel := PanelContainer.new()
	modal_panel.add_theme_stylebox_override("panel", _make_style(Color(0.10, 0.13, 0.20, 0.96), Color(0.95, 0.55, 0.2), 14))
	modal_panel.custom_minimum_size = Vector2(420, 180)
	modal_center.add_child(modal_panel)

	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 12)
	modal_panel.add_child(mv)

	_modal_title = Label.new()
	_modal_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_modal_title.add_theme_font_size_override("font_size", 24)
	mv.add_child(_modal_title)

	_modal_desc = Label.new()
	_modal_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_modal_desc.autowrap_mode = TextServer.AUTOWRAP_WORD
	mv.add_child(_modal_desc)

	_modal_btn_row = HBoxContainer.new()
	_modal_btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_modal_btn_row.add_theme_constant_override("separation", 12)
	mv.add_child(_modal_btn_row)

	var btn_retry := Button.new()
	btn_retry.text = "再挑戰本層 (R)"
	btn_retry.pressed.connect(func(): restart_pressed.emit())
	_modal_btn_row.add_child(btn_retry)

	var btn_next := Button.new()
	btn_next.text = "前往下一層 →"
	btn_next.pressed.connect(func(): next_floor_pressed.emit())
	_modal_btn_row.add_child(btn_next)

func update_stats(stage_txt: String, hp: int, max_hp: int, obj_txt: String, combo: int, time_str: String, skills_txt: String) -> void:
	_stage_label.text = stage_txt
	_hp_label.text = "HP: %d/%d" % [hp, max_hp]
	_obj_label.text = obj_txt
	_combo_label.text = ("🔥 %dx COMBO!" % combo) if combo >= 2 else ""
	_timer_label.text = time_str
	_skills_label.text = skills_txt

func update_boss(show_boss: bool, boss_name: String = "", hp: int = 0, max_hp: int = 120) -> void:
	_boss_box.visible = show_boss
	if show_boss:
		_boss_name_label.text = "%s (%d / %d)" % [boss_name, hp, max_hp]
		_boss_bar.max_value = max_hp
		_boss_bar.value = hp

func add_log(msg: String, col: Color = Color(0.85, 0.9, 0.96)) -> void:
	var lbl := Label.new()
	lbl.text = "• " + msg
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", col)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	_log_box.add_child(lbl)
	while _log_box.get_child_count() > 5:
		_log_box.get_child(0).queue_free()

func clear_logs() -> void:
	for c in _log_box.get_children():
		c.queue_free()

func show_upgrade_draft(cards: Array) -> void:
	for c in _draft_cards_row.get_children():
		c.queue_free()
	for card in cards:
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(210, 120)
		btn.text = "%s\n\n%s" % [card["title"], card["desc"]]
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD
		var uid: String = card["id"]
		btn.pressed.connect(func():
			_draft_bg.visible = false
			upgrade_picked.emit(uid)
		)
		_draft_cards_row.add_child(btn)
	_draft_bg.visible = true

func show_modal(title: String, desc: String) -> void:
	_modal_title.text = title
	_modal_desc.text = desc
	_modal_bg.visible = true

func hide_overlays() -> void:
	_modal_bg.visible = false
	_draft_bg.visible = false
