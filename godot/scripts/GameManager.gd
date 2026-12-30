extends Node3D

## MINEBLAST: SWEEPER PROTOCOL
## Unified 3D Bomberman x Minesweeper x Roguelike Dungeon Game (Godot 4.3 + Blender GLB)
## Combines: Action-Deduction, Roguelike Draft, Minefield Herder (F1), Mimic Sweeper (F2),
## Dungeon Extraction (F3), and Rule-Breaking Boss Rush (F4).

const COLS: int = 13
const ROWS: int = 11
const TILE_SIZE: float = 1.0

const FLOOR_NAMES := [
	"FLOOR 1: 雷區牧羊場 (Herder)",
	"FLOOR 2: 擬態獵殺窟 (Mimics)",
	"FLOOR 3: 雷區大淘金 (Extraction)",
	"FLOOR 4: 雷區巨獸討伐 (Boss Rush)"
]

const NUM_COLORS := [
	Color.WHITE,
	Color(0.35, 0.68, 1.0),
	Color(0.30, 0.90, 0.48),
	Color(1.0, 0.36, 0.36),
	Color(0.78, 0.46, 1.0),
	Color(1.0, 0.72, 0.22),
	Color(0.20, 0.88, 0.95),
	Color(0.92, 0.92, 0.95),
	Color(0.68, 0.72, 0.80)
]

const UPGRADE_POOL := [
	{"id": "range", "title": "🔥 火焰強化", "desc": "炸彈十字爆炸範圍 +1 格"},
	{"id": "bombs", "title": "💣 雙倍裝填", "desc": "同時可放置的炸彈上限 +1"},
	{"id": "sonar", "title": "📡 聲納掃描", "desc": "獲得/充能 Q 聲納脈衝 (+2 次)，安全揭露 3×3 數字"},
	{"id": "dash", "title": "⚡ 噴射靴", "desc": "移動速度 +15%，Shift 衝刺冷卻縮短"},
	{"id": "armor", "title": "🛡️ 防爆護甲", "desc": "最大生命 +1 並回滿全部血量"},
	{"id": "mine_amp", "title": "💥 殉爆增幅", "desc": "地雷對 Boss 破甲傷害 +15，連擊倍率更高"}
]

@onready var arena_root: Node3D = $ArenaRoot
@onready var camera: Camera3D = $Camera3D
@onready var sfx: SFXManager = $SFX
@onready var hud: GameHUD = $HUD

var _models: Dictionary = {}
var _mat_floor_hidden: StandardMaterial3D
var _mat_floor_revealed: StandardMaterial3D
var _mat_floor_flash: StandardMaterial3D
var _mat_floor_slime: StandardMaterial3D
var _mat_blast_bomb: StandardMaterial3D
var _mat_blast_mine: StandardMaterial3D
var _mat_sonar: StandardMaterial3D

# Persistent Roguelike Player Upgrades
var upg_max_hp: int = 3
var upg_max_bombs: int = 2
var upg_bomb_range: int = 2
var upg_speed_mult: float = 1.0
var upg_dash_cd: float = 1.8
var upg_sonar_charges: int = 2
var upg_boss_mine_dmg: int = 35

# Runtime State
var floor_idx: int = 0
var current_boss_type: String = "worm"
var paused_for_ui: bool = false
var game_over: bool = false
var elapsed_time: float = 0.0
var hitstop_timer: float = 0.0
var cam_shake: float = 0.0
var cam_base_pos: Vector3 = Vector3(6.5, 12.8, 13.4)

var combo_count: int = 0
var combo_timer: float = 0.0

var grid: Array = [] # [y][x] -> Dictionary
var player: Dictionary = {}
var bombs: Array = []
var enemies: Array = []
var mimics: Array = []
var crystals: Array = []
var boss: Dictionary = {}
var vfx_list: Array = []

# Floor-specific counters
var herder_spawned: int = 0
var herder_killed: int = 0
var herder_total: int = 12
var herder_spawn_timer: float = 1.4
var mimic_move_timer: float = 4.2
var extract_goal: int = 500
var extract_time_left: float = 90.0
var exit_tile: Vector2i = Vector2i(COLS - 1, ROWS - 1)
var illusion_side: String = ""

func _ready() -> void:
	randomize()
	_load_models()
	_create_materials()
	hud.floor_selected.connect(func(idx: int): start_floor(idx, false))
	hud.boss_selected.connect(func(btype: String):
		current_boss_type = btype
		start_floor(3, false)
	)
	hud.upgrade_picked.connect(_apply_upgrade_and_advance)
	hud.restart_pressed.connect(func(): start_floor(floor_idx, false))
	hud.next_floor_pressed.connect(func(): start_floor((floor_idx + 1) % 4, false))
	start_floor(0, true)

func _load_models() -> void:
	var names := [
		"player", "bomb", "mine", "crate", "pillar", "flag", "gem", "portal",
		"enemy_charger", "enemy_sapper", "enemy_shielder", "enemy_slime",
		"enemy_miner", "enemy_thief", "enemy_guard", "boss_mech", "crystal_illusion"
	]
	for n in names:
		var path := "res://assets/models/%s.glb" % n
		var res := load(path)
		if res != null:
			_models[n] = res
		else:
			push_warning("Missing GLB model: " + path)

func _spawn_model(key: String, parent: Node3D, pos: Vector3, scale_val: float = 1.0) -> Node3D:
	var holder := Node3D.new()
	holder.position = pos
	holder.scale = Vector3.ONE * scale_val
	if _models.has(key) and _models[key] is PackedScene:
		var inst: Node3D = (_models[key] as PackedScene).instantiate()
		holder.add_child(inst)
	else:
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.7, 0.7, 0.7)
		mi.mesh = box
		holder.add_child(mi)
	parent.add_child(holder)
	return holder

func _create_materials() -> void:
	_mat_floor_hidden = StandardMaterial3D.new()
	_mat_floor_hidden.albedo_color = Color(0.18, 0.22, 0.30)
	_mat_floor_hidden.roughness = 0.75

	_mat_floor_revealed = StandardMaterial3D.new()
	_mat_floor_revealed.albedo_color = Color(0.11, 0.14, 0.20)
	_mat_floor_revealed.roughness = 0.85

	_mat_floor_flash = StandardMaterial3D.new()
	_mat_floor_flash.albedo_color = Color(0.55, 0.36, 0.10)
	_mat_floor_flash.emission_enabled = true
	_mat_floor_flash.emission = Color(0.95, 0.62, 0.12)
	_mat_floor_flash.emission_energy_multiplier = 0.8

	_mat_floor_slime = StandardMaterial3D.new()
	_mat_floor_slime.albedo_color = Color(0.12, 0.45, 0.18)
	_mat_floor_slime.emission_enabled = true
	_mat_floor_slime.emission = Color(0.15, 0.85, 0.25)
	_mat_floor_slime.emission_energy_multiplier = 0.45

	_mat_blast_bomb = StandardMaterial3D.new()
	_mat_blast_bomb.albedo_color = Color(1.0, 0.58, 0.12, 0.85)
	_mat_blast_bomb.emission_enabled = true
	_mat_blast_bomb.emission = Color(1.0, 0.45, 0.05)
	_mat_blast_bomb.emission_energy_multiplier = 2.6
	_mat_blast_bomb.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	_mat_blast_mine = StandardMaterial3D.new()
	_mat_blast_mine.albedo_color = Color(1.0, 0.15, 0.18, 0.9)
	_mat_blast_mine.emission_enabled = true
	_mat_blast_mine.emission = Color(1.0, 0.10, 0.12)
	_mat_blast_mine.emission_energy_multiplier = 3.8
	_mat_blast_mine.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	_mat_sonar = StandardMaterial3D.new()
	_mat_sonar.albedo_color = Color(0.15, 0.88, 1.0, 0.55)
	_mat_sonar.emission_enabled = true
	_mat_sonar.emission = Color(0.15, 0.90, 1.0)
	_mat_sonar.emission_energy_multiplier = 2.2
	_mat_sonar.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

# ==================== FLOOR INITIALIZATION ====================
func start_floor(idx: int, reset_upgrades: bool = false) -> void:
	floor_idx = idx
	if reset_upgrades:
		upg_max_hp = 3
		upg_max_bombs = 2
		upg_bomb_range = 2
		upg_speed_mult = 1.0
		upg_dash_cd = 1.8
		upg_sonar_charges = 2
		upg_boss_mine_dmg = 35

	paused_for_ui = false
	game_over = false
	elapsed_time = 0.0
	combo_count = 0
	combo_timer = 0.0
	illusion_side = ""
	hud.hide_overlays()
	hud.clear_logs()

	for c in arena_root.get_children():
		c.queue_free()

	grid.clear()
	bombs.clear()
	enemies.clear()
	mimics.clear()
	crystals.clear()
	vfx_list.clear()
	boss.clear()

	# Arena Base Platform Border
	var base_mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(COLS + 0.8, 0.4, ROWS + 0.8)
	base_mesh.mesh = box
	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = Color(0.07, 0.09, 0.13)
	base_mesh.material_override = base_mat
	base_mesh.position = Vector3(COLS * 0.5, -0.25, ROWS * 0.5)
	arena_root.add_child(base_mesh)

	var tile_box := BoxMesh.new()
	tile_box.size = Vector3(0.94, 0.1, 0.94)

	var start_cell := Vector2i(1, 5) if floor_idx == 3 else Vector2i(0, 0)

	for y in range(ROWS):
		var row: Array = []
		for x in range(COLS):
			var ttype := "empty"
			if floor_idx == 3:
				if (x == 3 or x == 9) and (y == 3 or y == 7):
					ttype = "pillar"
			else:
				if x % 2 == 1 and y % 2 == 1:
					ttype = "pillar"

			var floor_mi := MeshInstance3D.new()
			floor_mi.mesh = tile_box
			floor_mi.material_override = _mat_floor_hidden
			floor_mi.position = Vector3(x + 0.5, -0.05, y + 0.5)
			arena_root.add_child(floor_mi)

			var lbl := Label3D.new()
			lbl.position = Vector3(x + 0.5, 0.03, y + 0.5)
			lbl.rotation_degrees = Vector3(-90, 0, 0)
			lbl.pixel_size = 0.012
			lbl.font_size = 44
			lbl.outline_size = 10
			lbl.text = ""
			arena_root.add_child(lbl)

			var gem_lbl := Label3D.new()
			gem_lbl.position = Vector3(x + 0.72, 0.035, y + 0.72)
			gem_lbl.rotation_degrees = Vector3(-90, 0, 0)
			gem_lbl.pixel_size = 0.009
			gem_lbl.font_size = 34
			gem_lbl.modulate = Color(0.2, 0.9, 1.0)
			gem_lbl.text = ""
			arena_root.add_child(gem_lbl)

			var cell := {
				"type": ttype,
				"revealed": false,
				"mine": false,
				"mine_fuse": 0.0,
				"flagged": false,
				"gem": 0,
				"slime_timer": 0.0,
				"flash_timer": 0.0,
				"last_num": -1,
				"floor_mi": floor_mi,
				"lbl": lbl,
				"gem_lbl": gem_lbl,
				"prop_node": null,
				"flag_node": null,
				"mine_node": null,
				"gem_node": null
			}
			if ttype == "pillar":
				cell["prop_node"] = _spawn_model("pillar", arena_root, Vector3(x + 0.5, 0.0, y + 0.5))
			row.append(cell)
		grid.append(row)

	# Player Setup
	var p_node := _spawn_model("player", arena_root, Vector3(start_cell.x + 0.5, 0.0, start_cell.y + 0.5))
	player = {
		"x": start_cell.x + 0.5,
		"y": start_cell.y + 0.5,
		"facing": Vector2(1, 0),
		"hp": upg_max_hp,
		"max_hp": upg_max_hp,
		"invuln": 0.0,
		"dash_timer": 0.0,
		"dash_cd": 0.0,
		"dash_dir": Vector2.ZERO,
		"gold": 0,
		"node": p_node
	}

	# Populate Crates
	var brick_density := 0.16 if floor_idx == 3 else (0.28 if floor_idx == 1 else 0.36)
	var candidates: Array[Vector2i] = []
	for y in range(ROWS):
		for x in range(COLS):
			if grid[y][x]["type"] != "empty":
				continue
			var d := Vector2(x - start_cell.x, y - start_cell.y).length()
			if d < 2.4:
				continue
			if floor_idx == 2 and x >= COLS - 2 and y >= ROWS - 2:
				continue
			if floor_idx == 3 and x >= 7 and x <= 11 and y >= 3 and y <= 7:
				continue
			candidates.append(Vector2i(x, y))
			if randf() < brick_density:
				grid[y][x]["type"] = "brick"
				grid[y][x]["prop_node"] = _spawn_model("crate", arena_root, Vector3(x + 0.5, 0.0, y + 0.5))

	candidates.shuffle()

	# Floor-specific spawns
	if floor_idx == 0:
		herder_spawned = 0
		herder_killed = 0
		herder_total = 12
		herder_spawn_timer = 1.2
		for i in range(mini(18, candidates.size())):
			var c: Vector2i = candidates[i]
			grid[c.y][c.x]["mine"] = true
		hud.add_log("FLOOR 1 雷區牧羊：炸彈僅能震退敵人，把敵人趕進地雷區秒殺！", Color(1.0, 0.8, 0.25))
	elif floor_idx == 1:
		mimic_move_timer = 4.2
		for i in range(mini(6, candidates.size())):
			var c: Vector2i = candidates[i]
			mimics.append({
				"x": c.x, "y": c.y,
				"type": "queen" if i == 0 else "rat",
				"alive": true, "spawn_timer": 10.0
			})
		for i in range(6, mini(8, candidates.size())):
			var c: Vector2i = candidates[i]
			_clear_brick(c.x, c.y)
			_spawn_enemy("slime", c.x, c.y)
		hud.add_log("FLOOR 2 擬態獵殺：6 隻擬態怪會隨爆炸移動！插旗鎖定後轟殺！", Color(0.35, 0.85, 1.0))
	elif floor_idx == 2:
		extract_time_left = 90.0
		var ci := 0
		for _i in range(15):
			if ci >= candidates.size(): break
			var c: Vector2i = candidates[ci]; ci += 1
			grid[c.y][c.x]["mine"] = true
		for i in range(14):
			if ci >= candidates.size(): break
			var c: Vector2i = candidates[ci]; ci += 1
			grid[c.y][c.x]["gem"] = 150 if i < 4 else 100
		_spawn_model("portal", arena_root, Vector3(exit_tile.x + 0.5, 0.0, exit_tile.y + 0.5))
		var rivals := [["miner", COLS - 1, 0], ["miner", 0, ROWS - 1], ["thief", COLS / 2, 0], ["guard", COLS - 2, ROWS - 2]]
		for r in rivals:
			_clear_brick(r[1], r[2])
			grid[r[2]][r[1]]["mine"] = false
			_spawn_enemy(r[0], r[1], r[2])
		hud.add_log("FLOOR 3 雷區大淘金：紅字=地雷 / 藍字=寶石！收滿 500G 前往右下角撤離！", Color(0.3, 0.95, 0.5))
	elif floor_idx == 3:
		for i in range(mini(14, candidates.size())):
			var c: Vector2i = candidates[i]
			grid[c.y][c.x]["mine"] = true
		_spawn_boss(current_boss_type)

	# Reveal safe spawn area
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var nx := start_cell.x + dx
			var ny := start_cell.y + dy
			if _in_bounds(nx, ny) and grid[ny][nx]["type"] == "empty":
				_reveal_tile(nx, ny)
	if floor_idx == 1:
		for y in range(ROWS):
			for x in range(COLS):
				if grid[y][x]["type"] == "empty" and not grid[y][x]["mine"] and _get_mimic_at(x, y).is_empty() and randf() < 0.25:
					grid[y][x]["revealed"] = true
					grid[y][x]["last_num"] = _count_adj_mines(x, y)

	_refresh_all_tile_visuals()
	_update_hud()

func _clear_brick(x: int, y: int) -> void:
	var cell: Dictionary = grid[y][x]
	if cell["type"] == "brick":
		cell["type"] = "empty"
		if cell["prop_node"] != null:
			cell["prop_node"].queue_free()
			cell["prop_node"] = null

func _spawn_enemy(etype: String, gx: int, gy: int) -> void:
	var model_key := "enemy_" + etype
	var node := _spawn_model(model_key, arena_root, Vector3(gx + 0.5, 0.0, gy + 0.5))
	var spd := 1.7
	var hp := 1
	match etype:
		"charger": spd = 1.65; hp = 2
		"sapper": spd = 1.9; hp = 1
		"shielder": spd = 1.3; hp = 3
		"slime": spd = 1.45; hp = 1
		"miner": spd = 1.65; hp = 1
		"thief": spd = 2.15; hp = 1
		"guard": spd = 1.9; hp = 2
	enemies.append({
		"type": etype, "x": gx + 0.5, "y": gy + 0.5,
		"dir": Vector2(0, 1), "speed": spd, "hp": hp, "alive": true,
		"stun": 0.0, "charge_dir": Vector2.ZERO, "charge_timer": 0.0,
		"ai_timer": 0.4, "bomb_cd": 3.5, "gold": 0, "node": node
	})

func _spawn_boss(btype: String) -> void:
	var names := {"worm": "🐛 機械鑽地蟲", "magnet": "🧲 磁力機甲", "illusion": "🔮 幻術師魔王"}
	var node := _spawn_model("boss_mech", arena_root, Vector3(9.5, 0.0, 5.5), 1.15)
	boss = {
		"type": btype, "name": names.get(btype, "BOSS"),
		"x": 9.5, "y": 5.5, "hp": 120, "max_hp": 120,
		"speed": 1.85 if btype == "worm" else 1.5,
		"skill_timer": 4.5, "sub_state": "normal", "sub_timer": 0.0,
		"target_tile": Vector2i(6, 5), "hit_flash": 0.0, "node": node
	}
	hud.add_log("⚠️ %s 登場！引爆地雷造成 %d 破甲重擊！" % [boss["name"], upg_boss_mine_dmg], Color(1.0, 0.35, 0.35))

# ==================== INPUT ====================
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_R:
			start_floor(floor_idx, false)
			return
		if paused_for_ui or game_over:
			return
		match event.keycode:
			KEY_SPACE:
				_place_bomb(int(floor(player["x"])), int(floor(player["y"])), "player", upg_bomb_range)
			KEY_F:
				_flag_facing()
			KEY_SHIFT:
				_try_dash()
			KEY_E:
				_try_kick_bomb()
			KEY_Q:
				_try_sonar()
	elif event is InputEventMouseButton and event.pressed and not paused_for_ui and not game_over:
		if event.button_index == MOUSE_BUTTON_RIGHT or event.button_index == MOUSE_BUTTON_LEFT:
			var hit_cell := _raycast_floor(event.position)
			if _in_bounds(hit_cell.x, hit_cell.y):
				_toggle_flag(hit_cell.x, hit_cell.y)

func _raycast_floor(screen_pos: Vector2) -> Vector2i:
	var origin := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
	if absf(dir.y) < 0.001:
		return Vector2i(-1, -1)
	var t := -origin.y / dir.y
	if t < 0.0:
		return Vector2i(-1, -1)
	var pt := origin + dir * t
	return Vector2i(int(floor(pt.x)), int(floor(pt.z)))

# ==================== PLAYER SKILLS ====================
func _try_dash() -> void:
	if player["dash_cd"] > 0.0 or player["dash_timer"] > 0.0:
		return
	var dir: Vector2 = player["facing"]
	if dir.length() < 0.1:
		dir = Vector2(1, 0)
	player["dash_dir"] = dir.normalized()
	player["dash_timer"] = 0.18
	player["dash_cd"] = upg_dash_cd
	player["invuln"] = maxf(player["invuln"], 0.28)
	sfx.play_dash()
	_spawn_float_text(Vector3(player["x"], 1.4, player["y"]), "⚡ DASH!", Color(0.3, 0.9, 1.0))

func _try_kick_bomb() -> void:
	var px := int(floor(player["x"]))
	var py := int(floor(player["y"]))
	var fx := px + int(round(player["facing"].x))
	var fy := py + int(round(player["facing"].y))
	for b in bombs:
		if (b["x"] == fx and b["y"] == fy) or (b["x"] == px and b["y"] == py):
			b["vx"] = player["facing"].x * 6.5
			b["vy"] = player["facing"].y * 6.5
			sfx.play_kick()
			_spawn_float_text(Vector3(b["fx"], 1.2, b["fy"]), "🦶 踢飛!", Color(1.0, 0.8, 0.2))
			return

func _try_sonar() -> void:
	if upg_sonar_charges <= 0:
		return
	upg_sonar_charges -= 1
	sfx.play_flag()
	var px := int(floor(player["x"]))
	var py := int(floor(player["y"]))
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			var nx := px + dx
			var ny := py + dy
			if _in_bounds(nx, ny) and grid[ny][nx]["type"] == "empty":
				grid[ny][nx]["revealed"] = true
				grid[ny][nx]["slime_timer"] = 0.0
				grid[ny][nx]["last_num"] = _count_adj_mines(nx, ny)
				_update_tile_visual(nx, ny)
	_spawn_ring_vfx(Vector3(player["x"], 0.12, player["y"]), 2.8, _mat_sonar, 0.45)
	hud.add_log("📡 聲納掃描完成！已安全揭露周圍數字。", Color(0.2, 0.9, 1.0))

func _place_bomb(gx: int, gy: int, owner: String, rng: int) -> bool:
	if not _in_bounds(gx, gy):
		return false
	for b in bombs:
		if b["x"] == gx and b["y"] == gy:
			return false
	if owner == "player":
		var cnt := 0
		for b in bombs:
			if b["owner"] == "player": cnt += 1
		if cnt >= upg_max_bombs:
			return false
	var node := _spawn_model("bomb", arena_root, Vector3(gx + 0.5, 0.0, gy + 0.5))
	bombs.append({
		"x": gx, "y": gy, "fx": gx + 0.5, "fy": gy + 0.5,
		"vx": 0.0, "vy": 0.0, "fuse": 2.0, "range": rng,
		"owner": owner, "node": node
	})
	if owner == "player":
		sfx.play_bomb()
	return true

func _flag_facing() -> void:
	var px := int(floor(player["x"]))
	var py := int(floor(player["y"]))
	var tx := px + int(round(player["facing"].x))
	var ty := py + int(round(player["facing"].y))
	if _in_bounds(tx, ty) and grid[ty][tx]["type"] != "pillar":
		_toggle_flag(tx, ty)
	else:
		_toggle_flag(px, py)

func _toggle_flag(gx: int, gy: int) -> void:
	var cell: Dictionary = grid[gy][gx]
	if cell["type"] == "pillar":
		return
	cell["flagged"] = not cell["flagged"]
	sfx.play_flag()
	if cell["flagged"]:
		if cell["flag_node"] == null:
			cell["flag_node"] = _spawn_model("flag", arena_root, Vector3(gx + 0.5, 0.0, gy + 0.5))
		if floor_idx == 1 and not _get_mimic_at(gx, gy).is_empty():
			_spawn_float_text(Vector3(gx + 0.5, 1.4, gy + 0.5), "🔒 鎖定擬態怪!", Color(0.3, 1.0, 0.4))
	else:
		if cell["flag_node"] != null:
			cell["flag_node"].queue_free()
			cell["flag_node"] = null

# ==================== MAIN PROCESS ====================
func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)

	# Hitstop juice
	if hitstop_timer > 0.0:
		hitstop_timer -= dt
		_update_camera(dt)
		return

	if paused_for_ui or game_over:
		_update_camera(dt)
		return

	elapsed_time += dt
	if combo_timer > 0.0:
		combo_timer -= dt
		if combo_timer <= 0.0:
			combo_count = 0

	_update_player(dt)
	_update_grid_timers(dt)
	_update_bombs(dt)
	_update_enemies(dt)
	if floor_idx == 0:
		_update_herder_spawns(dt)
	elif floor_idx == 1:
		_update_mimics(dt)
	elif floor_idx == 2:
		extract_time_left -= dt
		if extract_time_left <= 0.0:
			_end_floor(false, "地下城崩塌！未能在倒數歸零前撤離。")
	elif floor_idx == 3:
		_update_boss(dt)

	_update_vfx(dt)
	_update_camera(dt)
	_update_hud()

func _update_camera(dt: float) -> void:
	var target := cam_base_pos
	if not player.is_empty():
		target.x = lerpf(COLS * 0.5, player["x"], 0.22)
		target.z = lerpf(ROWS * 0.5 + 7.9, player["y"] + 7.9, 0.22)
	if cam_shake > 0.0:
		cam_shake = maxf(0.0, cam_shake - dt * 1.8)
		target.x += randf_range(-cam_shake, cam_shake)
		target.y += randf_range(-cam_shake * 0.6, cam_shake * 0.6)
	camera.position = camera.position.lerp(target, minf(1.0, dt * 8.0))

func _update_player(dt: float) -> void:
	if player["invuln"] > 0.0:
		player["invuln"] -= dt
	if player["dash_cd"] > 0.0:
		player["dash_cd"] -= dt

	var mv := Vector2.ZERO
	if player["dash_timer"] > 0.0:
		player["dash_timer"] -= dt
		mv = player["dash_dir"] * 12.5 * dt
	else:
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): mv.y -= 1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): mv.y += 1.0
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): mv.x -= 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): mv.x += 1.0
		if mv.length() > 0.01:
			mv = mv.normalized()
			if absf(mv.x) >= absf(mv.y):
				player["facing"] = Vector2(signf(mv.x), 0)
			else:
				player["facing"] = Vector2(0, signf(mv.y))
		var spd := 4.4 * upg_speed_mult
		if floor_idx == 2:
			spd = maxf(3.0, spd - (float(player["gold"]) / 500.0) * 1.0)
		mv *= spd * dt

	_move_entity(player, mv.x, mv.y, 0.30, false)

	var p_node: Node3D = player["node"]
	var bob := absf(sin(elapsed_time * 14.0)) * 0.08 if mv.length() > 0.002 else 0.0
	p_node.position = Vector3(player["x"], bob, player["y"])
	var desired_yaw := atan2(player["facing"].x, player["facing"].y)
	p_node.rotation.y = lerp_angle(p_node.rotation.y, desired_yaw, minf(1.0, dt * 14.0))
	p_node.visible = true if player["invuln"] <= 0.0 else (int(elapsed_time * 18.0) % 2 == 0)

	var pgx := int(floor(player["x"]))
	var pgy := int(floor(player["y"]))
	if _in_bounds(pgx, pgy):
		var cell: Dictionary = grid[pgy][pgx]
		if not cell["revealed"]:
			_reveal_tile(pgx, pgy)
		if cell["mine"] and cell["mine_fuse"] <= 0.0:
			cell["mine_fuse"] = 0.65
			sfx.play_warn()
			if cell["mine_node"] == null:
				cell["mine_node"] = _spawn_model("mine", arena_root, Vector3(pgx + 0.5, 0.0, pgy + 0.5))
			_spawn_float_text(Vector3(pgx + 0.5, 1.3, pgy + 0.5), "⚠️ 踩雷! Shift衝刺!", Color(1.0, 0.25, 0.25))
		if floor_idx == 2 and cell["gem"] > 0 and cell["type"] == "empty":
			player["gold"] += cell["gem"]
			sfx.play_gem()
			_spawn_float_text(Vector3(pgx + 0.5, 1.3, pgy + 0.5), "+%dG" % cell["gem"], Color(0.2, 0.95, 1.0))
			cell["gem"] = 0
			if cell["gem_node"] != null:
				cell["gem_node"].queue_free()
				cell["gem_node"] = null
			_refresh_all_tile_visuals()
			if player["gold"] >= extract_goal:
				hud.add_log("✅ 已收集 500G！快進入右下角綠色傳送門撤離！", Color(0.3, 1.0, 0.5))
		if floor_idx == 2 and player["gold"] >= extract_goal and pgx == exit_tile.x and pgy == exit_tile.y:
			_on_floor_cleared("成功帶著 %dG 寶石從雷區地下城撤離！" % player["gold"])

func _update_grid_timers(dt: float) -> void:
	for y in range(ROWS):
		for x in range(COLS):
			var cell: Dictionary = grid[y][x]
			var dirty := false
			if cell["slime_timer"] > 0.0:
				cell["slime_timer"] -= dt
				if cell["slime_timer"] <= 0.0:
					dirty = true
			if cell["flash_timer"] > 0.0:
				cell["flash_timer"] -= dt
				if cell["flash_timer"] <= 0.0:
					dirty = true
			if cell["mine"] and cell["mine_fuse"] > 0.0:
				cell["mine_fuse"] -= dt
				if cell["mine_node"] != null:
					var s := 1.0 + 0.22 * sin(elapsed_time * 36.0)
					cell["mine_node"].scale = Vector3.ONE * s
				if cell["mine_fuse"] <= 0.0:
					_detonate_mine(x, y)
			if cell["gem_node"] != null:
				cell["gem_node"].rotation.y += dt * 2.4
			if dirty:
				_update_tile_visual(x, y)

func _update_bombs(dt: float) -> void:
	for i in range(bombs.size() - 1, -1, -1):
		var b: Dictionary = bombs[i]
		if absf(b["vx"]) > 0.01 or absf(b["vy"]) > 0.01:
			var nx: float = b["fx"] + b["vx"] * dt
			var ny: float = b["fy"] + b["vy"] * dt
			var ngx := int(floor(nx))
			var ngy := int(floor(ny))
			if _is_walkable(ngx, ngy):
				b["fx"] = nx; b["fy"] = ny; b["x"] = ngx; b["y"] = ngy
			else:
				b["vx"] = 0.0; b["vy"] = 0.0
		b["fuse"] -= dt
		var b_node: Node3D = b["node"]
		b_node.position = Vector3(b["fx"], 0.0, b["fy"])
		var pulse := 1.0 + 0.14 * sin(elapsed_time * 18.0)
		b_node.scale = Vector3.ONE * pulse
		if b["fuse"] <= 0.0:
			b_node.queue_free()
			bombs.remove_at(i)
			_detonate_bomb(b)

# ==================== EXPLOSIONS & COMBOS ====================
func _detonate_bomb(bomb: Dictionary) -> void:
	sfx.play_explode()
	cam_shake = maxf(cam_shake, 0.22)
	var cells: Array[Vector2i] = [Vector2i(bomb["x"], bomb["y"])]
	for d in [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]:
		for r in range(1, bomb["range"] + 1):
			var nx: int = bomb["x"] + d.x * r
			var ny: int = bomb["y"] + d.y * r
			if not _in_bounds(nx, ny): break
			if grid[ny][nx]["type"] == "pillar": break
			cells.append(Vector2i(nx, ny))
			if grid[ny][nx]["type"] == "brick": break
	_apply_blast(cells, false)
	if floor_idx == 1:
		_move_mimics(Vector2i(bomb["x"], bomb["y"]), true)

func _detonate_mine(gx: int, gy: int) -> void:
	var cell: Dictionary = grid[gy][gx]
	if not cell["mine"]:
		return
	cell["mine"] = false
	cell["mine_fuse"] = 0.0
	cell["flagged"] = false
	if cell["mine_node"] != null:
		cell["mine_node"].queue_free(); cell["mine_node"] = null
	if cell["flag_node"] != null:
		cell["flag_node"].queue_free(); cell["flag_node"] = null

	sfx.play_mine_blast()
	cam_shake = maxf(cam_shake, 0.45)
	hitstop_timer = 0.045
	_spawn_float_text(Vector3(gx + 0.5, 1.5, gy + 0.5), "💥 地雷殉爆!", Color(1.0, 0.25, 0.2))

	var cells: Array[Vector2i] = []
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var nx := gx + dx
			var ny := gy + dy
			if _in_bounds(nx, ny) and grid[ny][nx]["type"] != "pillar":
				cells.append(Vector2i(nx, ny))
	_apply_blast(cells, true)
	if floor_idx == 3:
		_ensure_boss_mines()

func _apply_blast(cells: Array[Vector2i], is_mine: bool) -> void:
	var mat := _mat_blast_mine if is_mine else _mat_blast_bomb
	for c in cells:
		_spawn_blast_vfx(Vector3(c.x + 0.5, 0.45, c.y + 0.5), mat, 0.45 if is_mine else 0.30)
		var cell: Dictionary = grid[c.y][c.x]
		if cell["type"] == "brick":
			_clear_brick(c.x, c.y)
			if cell["flagged"]:
				cell["flagged"] = false
				if cell["flag_node"] != null:
					cell["flag_node"].queue_free(); cell["flag_node"] = null
			_reveal_tile(c.x, c.y)
			if floor_idx == 2 and cell["gem"] > 0 and cell["gem_node"] == null:
				cell["gem_node"] = _spawn_model("gem", arena_root, Vector3(c.x + 0.5, 0.0, c.y + 0.5))
		elif cell["type"] == "empty":
			_reveal_tile(c.x, c.y)
		if cell["mine"] and cell["mine_fuse"] <= 0.0:
			cell["mine_fuse"] = 0.12
		for b in bombs:
			if b["x"] == c.x and b["y"] == c.y and b["fuse"] > 0.08:
				b["fuse"] = 0.08

	# Check Player Hit
	var p_cell := Vector2i(int(floor(player["x"])), int(floor(player["y"])))
	if cells.has(p_cell):
		_damage_player("被地雷殉爆波及！" if is_mine else "被炸彈火焰燒傷！")

	# Check Enemies Hit
	for e in enemies:
		if not e["alive"]: continue
		var e_cell := Vector2i(int(floor(e["x"])), int(floor(e["y"])))
		if not cells.has(e_cell): continue
		if floor_idx == 0:
			if is_mine:
				_kill_enemy(e, true)
				herder_killed += 1
				if herder_killed >= herder_total:
					_on_floor_cleared("你成功將 12 隻敵人誘導進雷區並全數殲滅！")
			else:
				var push := Vector2(e["x"] - (cells[0].x + 0.5), e["y"] - (cells[0].y + 0.5))
				if push.length() < 0.05: push = Vector2(1, 0)
				push = push.normalized() * 1.15
				_move_entity(e, push.x, push.y, 0.28, false)
				e["stun"] = 0.65
				_spawn_float_text(Vector3(e["x"], 1.3, e["y"]), "🛡️ 震退!" if e["type"] == "shielder" else "💨 暈眩!", Color(1.0, 0.8, 0.2))
		else:
			e["hp"] -= 3 if is_mine else 1
			if e["hp"] <= 0:
				_kill_enemy(e, is_mine)

	# Floor 2: Hit Mimics
	if floor_idx == 1:
		for m in mimics:
			if not m["alive"]: continue
			if cells.has(Vector2i(m["x"], m["y"])):
				m["alive"] = false
				var mc: Dictionary = grid[m["y"]][m["x"]]
				mc["flagged"] = false
				if mc["flag_node"] != null:
					mc["flag_node"].queue_free(); mc["flag_node"] = null
				_register_combo()
				sfx.play_kill()
				var lbl := "👑 母體雷后" if m["type"] == "queen" else "🐭 擬態地雷鼠"
				_spawn_float_text(Vector3(m["x"] + 0.5, 1.5, m["y"] + 0.5), "💥 擊破%s!" % lbl, Color(0.3, 1.0, 0.4))
				hud.add_log("🎯 成功擊破 %s！" % lbl, Color(0.3, 1.0, 0.4))
		var any_alive := false
		for m in mimics:
			if m["alive"]: any_alive = true
		if not any_alive:
			_on_floor_cleared("所有潛伏的擬態怪與母體雷后皆已清除！")

	# Floor 4: Hit Crystals & Boss
	if floor_idx == 3:
		for cr in crystals:
			if cr["alive"] and cells.has(Vector2i(cr["x"], cr["y"])):
				cr["alive"] = false
				if cr["node"] != null: cr["node"].queue_free()
				illusion_side = ""
				sfx.play_kill()
				_spawn_float_text(Vector3(cr["x"] + 0.5, 1.5, cr["y"] + 0.5), "✨ 幻術解除!", Color(0.8, 0.45, 1.0))
				hud.add_log("✨ 幻象水晶已摧毀，棋盤數字恢復真實！", Color(0.3, 1.0, 0.5))
		if not boss.is_empty() and boss["hp"] > 0 and boss["sub_state"] != "burrow":
			var hit_boss := false
			for c in cells:
				if Vector2(c.x + 0.5 - boss["x"], c.y + 0.5 - boss["y"]).length() < 1.45:
					hit_boss = true; break
			if hit_boss:
				var dmg := upg_boss_mine_dmg if is_mine else 5
				boss["hp"] = maxi(0, boss["hp"] - dmg)
				boss["hit_flash"] = 0.25
				if is_mine:
					_register_combo()
					sfx.play_kill()
					hud.add_log("🔥 地雷命中 %s，造成 %d 破甲重擊！" % [boss["name"], dmg], Color(1.0, 0.4, 0.25))
				_spawn_float_text(Vector3(boss["x"], 2.0, boss["y"]), ("💥 -%d 破甲!" % dmg) if is_mine else "-5 刮痧", Color(1.0, 0.25, 0.2) if is_mine else Color(0.7, 0.7, 0.7))
				if boss["hp"] <= 0:
					if boss["node"] != null: boss["node"].queue_free()
					_end_floor(true, "🏆 恭喜通關！你成功利用雷區戰術討伐了 %s！" % boss["name"])

	_refresh_all_tile_visuals()

func _kill_enemy(e: Dictionary, by_mine: bool) -> void:
	e["alive"] = false
	if e["node"] != null:
		e["node"].queue_free()
		e["node"] = null
	_register_combo()
	sfx.play_kill()
	var ex := int(floor(e["x"]))
	var ey := int(floor(e["y"]))
	if e["gold"] > 0 and _in_bounds(ex, ey):
		grid[ey][ex]["gem"] += e["gold"]
		if grid[ey][ex]["gem_node"] == null:
			grid[ey][ex]["gem_node"] = _spawn_model("gem", arena_root, Vector3(ex + 0.5, 0.0, ey + 0.5))
		_spawn_float_text(Vector3(e["x"], 1.5, e["y"]), "💰 掉落 %dG!" % e["gold"], Color(1.0, 0.85, 0.2))
	else:
		_spawn_float_text(Vector3(e["x"], 1.5, e["y"]), "💀 地雷秒殺!" if by_mine else "💥 擊殺!", Color(0.3, 1.0, 0.45))

func _register_combo() -> void:
	combo_count += 1
	combo_timer = 3.5

func _damage_player(reason: String) -> void:
	if player["invuln"] > 0.0 or game_over:
		return
	player["hp"] -= 1
	player["invuln"] = 1.6
	cam_shake = maxf(cam_shake, 0.35)
	sfx.play_hurt()
	hud.add_log("💔 %s (HP: %d/%d)" % [reason, player["hp"], player["max_hp"]], Color(1.0, 0.35, 0.35))
	if player["hp"] <= 0:
		_end_floor(false, reason + " 生命值歸零。")

# ==================== FLOOR-SPECIFIC AI ====================
func _update_herder_spawns(dt: float) -> void:
	var alive := 0
	for e in enemies:
		if e["alive"]: alive += 1
	if herder_spawned < herder_total and alive < 5:
		herder_spawn_timer -= dt
		if herder_spawn_timer <= 0.0:
			herder_spawn_timer = 2.4
			var spawns := [Vector2i(COLS - 1, 0), Vector2i(COLS - 1, ROWS - 1), Vector2i(0, ROWS - 1)]
			var sp: Vector2i = spawns[herder_spawned % spawns.size()]
			_clear_brick(sp.x, sp.y)
			var types := ["charger", "sapper", "shielder"]
			_spawn_enemy(types[herder_spawned % types.size()], sp.x, sp.y)
			herder_spawned += 1

func _update_mimics(dt: float) -> void:
	mimic_move_timer -= dt
	if mimic_move_timer <= 0.0:
		mimic_move_timer = 4.2
		_move_mimics(Vector2i(-1, -1), false)
	for m in mimics:
		if m["alive"] and m["type"] == "queen":
			m["spawn_timer"] -= dt
			if m["spawn_timer"] <= 0.0:
				m["spawn_timer"] = 10.0
				for d in [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]:
					var nx: int = m["x"] + d.x
					var ny: int = m["y"] + d.y
					if _in_bounds(nx, ny) and grid[ny][nx]["type"] != "pillar" and not grid[ny][nx]["mine"]:
						grid[ny][nx]["mine"] = true
						hud.add_log("👑 母體雷后產下了一顆新的真地雷！", Color(1.0, 0.35, 0.35))
						_refresh_all_tile_visuals()
						break

func _move_mimics(avoid: Vector2i, from_bomb: bool) -> void:
	var px := int(floor(player["x"]))
	var py := int(floor(player["y"]))
	var moved := false
	for m in mimics:
		if not m["alive"]: continue
		if grid[m["y"]][m["x"]]["flagged"]: continue
		var opts: Array[Vector2i] = []
		for d in [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]:
			var nx: int = m["x"] + d.x
			var ny: int = m["y"] + d.y
			if not _in_bounds(nx, ny): continue
			if grid[ny][nx]["type"] == "pillar" or grid[ny][nx]["mine"]: continue
			if nx == px and ny == py: continue
			if not _get_mimic_at(nx, ny).is_empty(): continue
			opts.append(Vector2i(nx, ny))
		if opts.is_empty(): continue
		var chosen: Vector2i = opts[randi() % opts.size()]
		if from_bomb and avoid.x >= 0 and m["type"] == "rat":
			var best_d := -1.0
			for o in opts:
				var dd := Vector2(o - avoid).length()
				if dd > best_d:
					best_d = dd; chosen = o
		m["x"] = chosen.x; m["y"] = chosen.y
		moved = true

	if moved:
		var changed := 0
		for y in range(ROWS):
			for x in range(COLS):
				var cell: Dictionary = grid[y][x]
				if cell["revealed"]:
					var new_n := _count_adj_mines(x, y)
					if cell["last_num"] != -1 and new_n != cell["last_num"]:
						cell["flash_timer"] = 1.4
						changed += 1
					cell["last_num"] = new_n
		if changed > 0:
			hud.add_log("🐭 擬態怪偷偷移動了！注意地板閃爍變動的數字！" if from_bomb else "👣 地底傳來腳步聲，數字已更新！", Color(1.0, 0.78, 0.25))
		_refresh_all_tile_visuals()

func _update_enemies(dt: float) -> void:
	for e in enemies:
		if not e["alive"]: continue
		if e["stun"] > 0.0:
			e["stun"] -= dt
			continue
		var egx := int(floor(e["x"]))
		var egy := int(floor(e["y"]))
		e["ai_timer"] -= dt

		if e["type"] == "slime" and _in_bounds(egx, egy):
			grid[egy][egx]["slime_timer"] = maxf(grid[egy][egx]["slime_timer"], 4.5)
			_update_tile_visual(egx, egy)

		match e["type"]:
			"charger":
				if e["charge_timer"] > 0.0:
					e["charge_timer"] -= dt
					var ok := _move_entity(e, e["charge_dir"].x * 4.8 * dt, e["charge_dir"].y * 4.8 * dt, 0.28, false)
					if not ok: e["charge_timer"] = 0.0
				else:
					var ax := absf(e["x"] - player["x"]) < 0.45
					var ay := absf(e["y"] - player["y"]) < 0.45
					if (ax or ay) and Vector2(e["x"] - player["x"], e["y"] - player["y"]).length() < 6.5:
						e["charge_dir"] = Vector2(0, signf(player["y"] - e["y"])) if ax else Vector2(signf(player["x"] - e["x"]), 0)
						e["charge_timer"] = 1.1
						_spawn_float_text(Vector3(e["x"], 1.3, e["y"]), "🐗 衝鋒!", Color(1.0, 0.3, 0.2))
					else:
						_wander_or_chase(e, Vector2(player["x"], player["y"]), dt, false, false)
				var cgx := int(floor(e["x"]))
				var cgy := int(floor(e["y"]))
				if _in_bounds(cgx, cgy) and grid[cgy][cgx]["mine"]:
					_detonate_mine(cgx, cgy)
					continue
			"sapper":
				var target := _find_nearest_flag(Vector2(e["x"], e["y"]))
				if target.x >= 0:
					_wander_or_chase(e, Vector2(target.x + 0.5, target.y + 0.5), dt, false, false)
					if Vector2(target.x + 0.5 - e["x"], target.y + 0.5 - e["y"]).length() < 0.45:
						var fc: Dictionary = grid[target.y][target.x]
						fc["flagged"] = false
						if fc["flag_node"] != null:
							fc["flag_node"].queue_free(); fc["flag_node"] = null
						if fc["mine"]:
							fc["mine"] = false
							_spawn_float_text(Vector3(e["x"], 1.3, e["y"]), "🔧 拆除地雷!", Color(1.0, 0.78, 0.2))
							_refresh_all_tile_visuals()
						else:
							_spawn_float_text(Vector3(e["x"], 1.3, e["y"]), "❓ 假旗!", Color(0.7, 0.75, 0.8))
				else:
					_wander_or_chase(e, Vector2(player["x"], player["y"]), dt, false, false)
			"shielder":
				_wander_or_chase(e, Vector2(player["x"], player["y"]), dt, false, false)
			"slime":
				_wander_or_chase(e, Vector2(player["x"], player["y"]), dt, false, true)
			"miner":
				var gtarget := _find_nearest_gem(Vector2(e["x"], e["y"]))
				if gtarget.x >= 0:
					_wander_or_chase(e, Vector2(gtarget.x + 0.5, gtarget.y + 0.5), dt, false, false)
				else:
					_wander_or_chase(e, Vector2(player["x"], player["y"]), dt, false, true)
				e["bomb_cd"] -= dt
				if e["bomb_cd"] <= 0.0 and _has_adj_brick(egx, egy):
					_place_bomb(egx, egy, "enemy", 1)
					e["bomb_cd"] = 4.2
				if _in_bounds(egx, egy):
					var mc: Dictionary = grid[egy][egx]
					if mc["gem"] > 0 and mc["type"] == "empty":
						e["gold"] += mc["gem"]; mc["gem"] = 0
						if mc["gem_node"] != null:
							mc["gem_node"].queue_free(); mc["gem_node"] = null
						_refresh_all_tile_visuals()
					if mc["mine"]:
						_detonate_mine(egx, egy)
						continue
			"thief":
				for b in bombs:
					if b["owner"] == "player" and absf(b["vx"]) < 0.01 and absf(b["vy"]) < 0.01:
						if Vector2(b["fx"] - e["x"], b["fy"] - e["y"]).length() < 0.78:
							var dx: float = player["x"] - b["fx"]
							var dy: float = player["y"] - b["fy"]
							if absf(dx) >= absf(dy):
								b["vx"] = signf(dx) * 5.8
							else:
								b["vy"] = signf(dy) * 5.8
							sfx.play_kick()
							_spawn_float_text(Vector3(e["x"], 1.3, e["y"]), "🦊 踢回炸彈!", Color(1.0, 0.55, 0.2))
				_wander_or_chase(e, Vector2(player["x"], player["y"]), dt, false, false)
			"guard":
				_wander_or_chase(e, Vector2(player["x"], player["y"]), dt, true, false)

		var en: Node3D = e["node"]
		en.position = Vector3(e["x"], absf(sin(elapsed_time * 9.0)) * 0.06, e["y"])
		en.rotation.y = lerp_angle(en.rotation.y, atan2(e["dir"].x, e["dir"].y), minf(1.0, dt * 10.0))

		if Vector2(e["x"] - player["x"], e["y"] - player["y"]).length() < 0.58:
			_damage_player("被敵人撞擊！")

func _update_boss(dt: float) -> void:
	if boss.is_empty() or boss["hp"] <= 0:
		return
	if boss["hit_flash"] > 0.0:
		boss["hit_flash"] -= dt
	boss["skill_timer"] -= dt

	var b_node: Node3D = boss["node"]
	var btype: String = boss["type"]

	if btype == "worm":
		if boss["sub_state"] == "normal":
			var d := Vector2(player["x"] - boss["x"], player["y"] - boss["y"]).normalized()
			_move_entity(boss, d.x * boss["speed"] * dt, d.y * boss["speed"] * dt, 0.45, false)
			if boss["skill_timer"] <= 0.0:
				boss["sub_state"] = "burrow"
				boss["sub_timer"] = 2.6
				var best := Vector2i(int(floor(player["x"])), int(floor(player["y"])))
				var best_sc := -1
				for y in range(1, ROWS - 1):
					for x in range(1, COLS - 1):
						if grid[y][x]["type"] == "pillar": continue
						var sc := _count_adj_mines(x, y)
						if sc > best_sc:
							best_sc = sc; best = Vector2i(x, y)
				boss["target_tile"] = best
				_spawn_ring_vfx(Vector3(best.x + 0.5, 0.12, best.y + 0.5), 1.3, _mat_blast_mine, 2.5)
				hud.add_log("🐛 鑽地蟲潛地埋雷，鎖定高數字熱區破土！", Color(1.0, 0.72, 0.2))
		elif boss["sub_state"] == "burrow":
			boss["sub_timer"] -= dt
			var tgt := Vector2(boss["target_tile"].x + 0.5, boss["target_tile"].y + 0.5)
			var mv := (tgt - Vector2(boss["x"], boss["y"])).normalized() * 3.4 * dt
			boss["x"] += mv.x; boss["y"] += mv.y
			var gx := int(floor(boss["x"]))
			var gy := int(floor(boss["y"]))
			if _in_bounds(gx, gy) and grid[gy][gx]["type"] == "empty" and not grid[gy][gx]["mine"] and randf() < dt * 1.1:
				if Vector2(gx + 0.5 - player["x"], gy + 0.5 - player["y"]).length() > 1.8:
					grid[gy][gx]["mine"] = true
					_refresh_all_tile_visuals()
			if boss["sub_timer"] <= 0.0:
				boss["x"] = tgt.x; boss["y"] = tgt.y
				boss["sub_state"] = "normal"
				boss["skill_timer"] = 5.5
				cam_shake = 0.35
				sfx.play_explode()
				_spawn_blast_vfx(Vector3(boss["x"], 0.5, boss["y"]), _mat_blast_bomb, 0.5)
				if Vector2(player["x"] - boss["x"], player["y"] - boss["y"]).length() < 1.55:
					_damage_player("被機械鑽地蟲破土重擊！")
	elif btype == "magnet":
		if boss["sub_state"] == "normal":
			var d := Vector2(player["x"] - boss["x"], player["y"] - boss["y"]).normalized()
			_move_entity(boss, d.x * boss["speed"] * dt, d.y * boss["speed"] * dt, 0.45, false)
			if boss["skill_timer"] <= 0.0:
				boss["sub_state"] = "magnet_charge"
				boss["sub_timer"] = 1.4
				_spawn_ring_vfx(Vector3(boss["x"], 0.4, boss["y"]), 2.6, _mat_sonar, 1.3)
				hud.add_log("🧲 磁力機甲蓄力中！未插旗的炸彈與地雷將被吸引！", Color(0.3, 0.85, 1.0))
		elif boss["sub_state"] == "magnet_charge":
			boss["sub_timer"] -= dt
			if boss["sub_timer"] <= 0.0:
				boss["sub_state"] = "normal"
				boss["skill_timer"] = 6.0
				sfx.play_warn()
				var to_move: Array[Vector2i] = []
				for y in range(ROWS):
					for x in range(COLS):
						if grid[y][x]["mine"] and not grid[y][x]["flagged"]:
							to_move.append(Vector2i(x, y))
				for m in to_move:
					var nx := m.x + signi(int(floor(boss["x"])) - m.x)
					var ny := m.y + signi(int(floor(boss["y"])) - m.y)
					if _in_bounds(nx, ny) and grid[ny][nx]["type"] == "empty" and not grid[ny][nx]["mine"]:
						grid[m.y][m.x]["mine"] = false
						grid[ny][nx]["mine"] = true
				for b in bombs:
					var nx: int = b["x"] + signi(int(floor(boss["x"])) - b["x"])
					var ny: int = b["y"] + signi(int(floor(boss["y"])) - b["y"])
					if _is_walkable(nx, ny):
						b["x"] = nx; b["y"] = ny; b["fx"] = nx + 0.5; b["fy"] = ny + 0.5
				_refresh_all_tile_visuals()
				_spawn_float_text(Vector3(boss["x"], 2.0, boss["y"]), "🧲 磁力牽引!", Color(0.3, 0.85, 1.0))
	elif btype == "illusion":
		var d := Vector2(player["x"] - boss["x"], player["y"] - boss["y"]).normalized()
		_move_entity(boss, d.x * boss["speed"] * dt, d.y * boss["speed"] * dt, 0.45, false)
		if boss["skill_timer"] <= 0.0:
			boss["skill_timer"] = 8.5
			if illusion_side == "":
				illusion_side = "left" if randf() < 0.5 else "right"
				var cx := 2 if illusion_side == "left" else COLS - 3
				var cy := 2 if randf() < 0.5 else ROWS - 3
				_clear_brick(cx, cy)
				var cn := _spawn_model("crystal_illusion", arena_root, Vector3(cx + 0.5, 0.0, cy + 0.5))
				crystals.append({"x": cx, "y": cy, "alive": true, "node": cn})
				sfx.play_warn()
				_refresh_all_tile_visuals()
				hud.add_log("🔮 幻術師施法！半場數字全部 +1，快炸毀幻象水晶！", Color(0.8, 0.45, 1.0))

	if b_node != null:
		b_node.position = Vector3(boss["x"], -0.75 if boss["sub_state"] == "burrow" else 0.0, boss["y"])
		b_node.rotation.y += dt * (4.0 if boss["sub_state"] == "magnet_charge" else 1.2)
		b_node.scale = Vector3.ONE * (1.35 if boss["hit_flash"] > 0.0 else 1.15)

	if boss["sub_state"] != "burrow" and Vector2(player["x"] - boss["x"], player["y"] - boss["y"]).length() < 0.98:
		_damage_player("撞到 " + boss["name"] + "！")

func _ensure_boss_mines() -> void:
	var cnt := 0
	for y in range(ROWS):
		for x in range(COLS):
			if grid[y][x]["mine"]: cnt += 1
	if cnt >= 10: return
	for _i in range(30):
		if cnt >= 12: break
		var rx := randi() % COLS
		var ry := randi() % ROWS
		if grid[ry][rx]["type"] == "empty" and not grid[ry][rx]["mine"]:
			if Vector2(rx + 0.5 - player["x"], ry + 0.5 - player["y"]).length() > 2.2:
				grid[ry][rx]["mine"] = true
				cnt += 1

# ==================== ROGUELIKE DRAFT & PROGRESSION ====================
func _on_floor_cleared(msg: String) -> void:
	if floor_idx >= 3:
		_end_floor(true, msg)
		return
	paused_for_ui = true
	sfx.play_win()
	hud.add_log("🏆 " + msg, Color(0.3, 1.0, 0.5))
	var pool := UPGRADE_POOL.duplicate()
	pool.shuffle()
	hud.show_upgrade_draft(pool.slice(0, 3))

func _apply_upgrade_and_advance(uid: String) -> void:
	match uid:
		"range": upg_bomb_range += 1
		"bombs": upg_max_bombs += 1
		"sonar": upg_sonar_charges += 2
		"dash":
			upg_speed_mult += 0.15
			upg_dash_cd = maxf(0.8, upg_dash_cd * 0.65)
		"armor": upg_max_hp += 1
		"mine_amp": upg_boss_mine_dmg += 15
	start_floor(floor_idx + 1, false)

func _end_floor(win: bool, desc: String) -> void:
	if game_over: return
	game_over = true
	if win: sfx.play_win()
	hud.show_modal("🏆 勝利！" if win else "💀 挑戰失敗", desc)

# ==================== HELPERS & VFX ====================
func _in_bounds(x: int, y: int) -> bool:
	return x >= 0 and x < COLS and y >= 0 and y < ROWS

func _is_walkable(x: int, y: int) -> bool:
	if not _in_bounds(x, y): return false
	var t: String = grid[y][x]["type"]
	return t == "empty"

func _get_mimic_at(x: int, y: int) -> Dictionary:
	for m in mimics:
		if m["alive"] and m["x"] == x and m["y"] == y:
			return m
	return {}

func _count_adj_mines(x: int, y: int) -> int:
	var c := 0
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if dx == 0 and dy == 0: continue
			var nx := x + dx
			var ny := y + dy
			if not _in_bounds(nx, ny): continue
			if grid[ny][nx]["mine"]: c += 1
			if floor_idx == 1 and not _get_mimic_at(nx, ny).is_empty(): c += 1
	return c

func _count_adj_gems(x: int, y: int) -> int:
	var c := 0
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if dx == 0 and dy == 0: continue
			var nx := x + dx
			var ny := y + dy
			if _in_bounds(nx, ny) and grid[ny][nx]["gem"] > 0: c += 1
	return c

func _reveal_tile(x: int, y: int, depth: int = 0) -> void:
	if not _in_bounds(x, y): return
	var cell: Dictionary = grid[y][x]
	if cell["type"] != "empty" or cell["revealed"]: return
	cell["revealed"] = true
	var n := _count_adj_mines(x, y)
	cell["last_num"] = n
	_update_tile_visual(x, y)
	if n == 0 and not cell["mine"] and depth < 12:
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				if dx == 0 and dy == 0: continue
				_reveal_tile(x + dx, y + dy, depth + 1)

func _refresh_all_tile_visuals() -> void:
	for y in range(ROWS):
		for x in range(COLS):
			_update_tile_visual(x, y)

func _update_tile_visual(x: int, y: int) -> void:
	var cell: Dictionary = grid[y][x]
	var mi: MeshInstance3D = cell["floor_mi"]
	var lbl: Label3D = cell["lbl"]
	var gem_lbl: Label3D = cell["gem_lbl"]

	if cell["slime_timer"] > 0.0 and cell["revealed"]:
		mi.material_override = _mat_floor_slime
		lbl.text = "?"
		lbl.modulate = Color(0.3, 1.0, 0.4)
		gem_lbl.text = ""
		return

	if cell["flash_timer"] > 0.0:
		mi.material_override = _mat_floor_flash
	else:
		mi.material_override = _mat_floor_revealed if cell["revealed"] else _mat_floor_hidden

	if not cell["revealed"] or cell["type"] != "empty":
		lbl.text = ""
		gem_lbl.text = ""
		return

	var m_num := _count_adj_mines(x, y)
	var glitched := false
	if floor_idx == 3 and illusion_side != "":
		if (illusion_side == "left" and x < COLS / 2) or (illusion_side == "right" and x >= COLS / 2):
			m_num = mini(8, m_num + 1)
			glitched = true

	if m_num > 0:
		lbl.text = str(m_num)
		lbl.modulate = Color(0.8, 0.45, 1.0) if glitched else NUM_COLORS[clampi(m_num, 0, 8)]
	else:
		lbl.text = ""

	if floor_idx == 2:
		var g_num := _count_adj_gems(x, y)
		gem_lbl.text = str(g_num) if g_num > 0 else ""
	else:
		gem_lbl.text = ""

func _find_nearest_flag(pos: Vector2) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := 999.0
	for y in range(ROWS):
		for x in range(COLS):
			if grid[y][x]["flagged"]:
				var d := Vector2(x + 0.5 - pos.x, y + 0.5 - pos.y).length()
				if d < best_d: best_d = d; best = Vector2i(x, y)
	return best

func _find_nearest_gem(pos: Vector2) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := 999.0
	for y in range(ROWS):
		for x in range(COLS):
			if grid[y][x]["gem"] > 0:
				var d := Vector2(x + 0.5 - pos.x, y + 0.5 - pos.y).length()
				if d < best_d: best_d = d; best = Vector2i(x, y)
	return best

func _has_adj_brick(gx: int, gy: int) -> bool:
	for d in [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]:
		if _in_bounds(gx + d.x, gy + d.y) and grid[gy + d.y][gx + d.x]["type"] == "brick":
			return true
	return false

func _wander_or_chase(e: Dictionary, target: Vector2, dt: float, avoid_mines: bool, pure_wander: bool) -> void:
	var moved := _move_entity(e, e["dir"].x * e["speed"] * dt, e["dir"].y * e["speed"] * dt, 0.28, avoid_mines)
	if not moved or e["ai_timer"] <= 0.0:
		e["ai_timer"] = 0.6 + randf() * 0.6
		var gx := int(floor(e["x"]))
		var gy := int(floor(e["y"]))
		var valid: Array[Vector2] = []
		for d in [Vector2(1,0), Vector2(-1,0), Vector2(0,1), Vector2(0,-1)]:
			var nx := gx + int(d.x)
			var ny := gy + int(d.y)
			if not _is_walkable(nx, ny): continue
			if avoid_mines and grid[ny][nx]["mine"]: continue
			valid.append(d)
		if not valid.is_empty():
			if pure_wander or randf() < 0.28:
				e["dir"] = valid[randi() % valid.size()]
			else:
				var best_d := 999.0
				var best_dir := valid[0]
				for d in valid:
					var dd := Vector2(gx + d.x + 0.5 - target.x, gy + d.y + 0.5 - target.y).length()
					if dd < best_d: best_d = dd; best_dir = d
				e["dir"] = best_dir

func _move_entity(ent: Dictionary, dx: float, dy: float, radius: float, avoid_mines: bool) -> bool:
	var moved := false
	if absf(dx) > 0.0001:
		if _can_stand(ent["x"] + dx, ent["y"], radius, avoid_mines):
			ent["x"] += dx; moved = true
		else:
			var cy := floorf(ent["y"]) + 0.5
			if absf(ent["y"] - cy) < 0.35 and _can_stand(ent["x"] + dx, cy, radius, avoid_mines):
				ent["y"] += signf(cy - ent["y"]) * minf(absf(cy - ent["y"]), absf(dx))
				moved = true
	if absf(dy) > 0.0001:
		if _can_stand(ent["x"], ent["y"] + dy, radius, avoid_mines):
			ent["y"] += dy; moved = true
		else:
			var cx := floorf(ent["x"]) + 0.5
			if absf(ent["x"] - cx) < 0.35 and _can_stand(cx, ent["y"] + dy, radius, avoid_mines):
				ent["x"] += signf(cx - ent["x"]) * minf(absf(cx - ent["x"]), absf(dy))
				moved = true
	return moved

func _can_stand(x: float, y: float, r: float, avoid_mines: bool) -> bool:
	for pt in [Vector2(x - r, y - r), Vector2(x + r, y - r), Vector2(x - r, y + r), Vector2(x + r, y + r)]:
		var gx := int(floor(pt.x))
		var gy := int(floor(pt.y))
		if not _is_walkable(gx, gy): return false
		if avoid_mines and grid[gy][gx]["mine"]: return false
	return true

func _spawn_blast_vfx(pos: Vector3, mat: StandardMaterial3D, dur: float) -> void:
	var mi := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.52
	sph.height = 1.04
	mi.mesh = sph
	mi.material_override = mat
	mi.position = pos
	arena_root.add_child(mi)
	vfx_list.append({"node": mi, "life": dur, "max_life": dur, "kind": "blast"})

func _spawn_ring_vfx(pos: Vector3, max_scale: float, mat: StandardMaterial3D, dur: float) -> void:
	var mi := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.85
	tor.outer_radius = 1.0
	mi.mesh = tor
	mi.material_override = mat
	mi.position = pos
	arena_root.add_child(mi)
	vfx_list.append({"node": mi, "life": dur, "max_life": dur, "kind": "ring", "max_scale": max_scale})

func _spawn_float_text(pos: Vector3, txt: String, col: Color) -> void:
	var lbl := Label3D.new()
	lbl.position = pos
	lbl.text = txt
	lbl.modulate = col
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 38
	lbl.outline_size = 8
	lbl.pixel_size = 0.0085
	arena_root.add_child(lbl)
	vfx_list.append({"node": lbl, "life": 1.0, "max_life": 1.0, "kind": "text"})

func _update_vfx(dt: float) -> void:
	for i in range(vfx_list.size() - 1, -1, -1):
		var v: Dictionary = vfx_list[i]
		v["life"] -= dt
		if v["life"] <= 0.0:
			v["node"].queue_free()
			vfx_list.remove_at(i)
			continue
		var t: float = 1.0 - (v["life"] / v["max_life"])
		match v["kind"]:
			"blast":
				var s := 1.0 + t * 0.45
				v["node"].scale = Vector3.ONE * s * (1.0 - t * 0.5)
			"ring":
				var s := lerpf(0.2, v["max_scale"], t)
				v["node"].scale = Vector3(s, 1.0, s)
			"text":
				v["node"].position.y += dt * 1.1
				v["node"].modulate.a = clampf(1.0 - t, 0.0, 1.0)

func _update_hud() -> void:
	var obj := ""
	match floor_idx:
		0: obj = "地雷擊殺敵人：%d / %d" % [herder_killed, herder_total]
		1:
			var left := 0
			for m in mimics:
				if m["alive"]: left += 1
			obj = "剩餘潛伏擬態怪：%d / 6" % left
		2:
			obj = "寶石：%dG / %dG %s" % [player["gold"], extract_goal, "🚪快去右下角撤離!" if player["gold"] >= extract_goal else ""]
		3:
			obj = "引爆地雷造成 %d 破甲重擊!" % upg_boss_mine_dmg

	var secs := int(ceil(extract_time_left)) if floor_idx == 2 else int(elapsed_time)
	var t_str := "%02d:%02d" % [secs / 60, secs % 60]
	var sk := "炸彈:%d(範圍%d) | 聲納(Q):%d | 衝刺(Shift):%s" % [
		upg_max_bombs, upg_bomb_range, upg_sonar_charges,
		"就緒" if player["dash_cd"] <= 0.0 else ("%.1fs" % player["dash_cd"])
	]
	hud.update_stats(FLOOR_NAMES[floor_idx], player["hp"], player["max_hp"], obj, combo_count, t_str, sk)
	if floor_idx == 3 and not boss.is_empty():
		hud.update_boss(true, boss["name"], boss["hp"], boss["max_hp"])
	else:
		hud.update_boss(false)
