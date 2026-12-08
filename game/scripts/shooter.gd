extends Node2D

var player_pos := Vector2(576, 570)
var bullets: Array = []
var enemies: Array = []
var powerups: Array = []
var enemy_shots: Array = []
var fire_clock := 0.0
var spawn_clock := 0.0
var boss_shot_clock := 0.0
var elapsed := 0.0
var double_until := 0.0
var ice_until := 0.0
var homing_until := 0.0
var charmed_until := 0.0
var score := 0
var ended := false
var boss_spawned := false
var boss_defeated := false
var run_id := ""
var score_label: Label
var help_label: Label
var effect_label: Label
var rng := RandomNumberGenerator.new()
var atlas: Texture2D
var extra_atlas: Texture2D
var ui_canvas: CanvasLayer
var _pressed_horizontal: Dictionary = {}

const HORIZONTAL_KEYS := {
	KEY_A: -1.0,
	KEY_LEFT: -1.0,
	KEY_D: 1.0,
	KEY_RIGHT: 1.0
}

func _ready() -> void:
	set_process_input(true)
	rng.randomize()
	run_id = "%d-%d" % [Time.get_unix_time_from_system(), rng.randi()]
	atlas = _load_ui_texture("shooter_atlas")
	extra_atlas = _load_ui_texture("shooter_extra_atlas")
	GameState.unlocked.connect(_on_game_unlocked)
	_build_ui()
	queue_redraw()

func _load_ui_texture(key: String) -> Texture2D:
	var path := ContentDB.ui_asset(key)
	if not path.is_empty() and ResourceLoader.exists(path):
		return load(path)
	return null

func _build_ui() -> void:
	ui_canvas = CanvasLayer.new()
	add_child(ui_canvas)
	score_label = Label.new()
	score_label.position = Vector2(24, 18)
	score_label.add_theme_font_size_override("font_size", 24)
	ui_canvas.add_child(score_label)
	help_label = Label.new()
	help_label.position = Vector2(250, 16)
	help_label.size = Vector2(650, 34)
	help_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	help_label.add_theme_font_size_override("font_size", 17)
	help_label.text = "打飞机 · A/D 或方向键移动 · 自动射击 · Esc 提前结算"
	ui_canvas.add_child(help_label)
	effect_label = Label.new()
	effect_label.position = Vector2(250, 47)
	effect_label.size = Vector2(650, 30)
	effect_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	effect_label.add_theme_font_size_override("font_size", 16)
	ui_canvas.add_child(effect_label)
	_update_ui()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and not event.echo:
		var key := int(event.physical_keycode)
		if not HORIZONTAL_KEYS.has(key):
			key = int(event.keycode)
		if HORIZONTAL_KEYS.has(key):
			if event.pressed and not ended:
				_pressed_horizontal[key] = HORIZONTAL_KEYS[key]
			else:
				_pressed_horizontal.erase(key)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_pressed_horizontal.clear()

func _horizontal_direction() -> float:
	var direction := 0.0
	for value in _pressed_horizontal.values():
		direction += float(value)
	return clamp(direction, -1.0, 1.0)

func _process(delta: float) -> void:
	if ended:
		return
	elapsed += delta
	var movement_scale := 0.52 if elapsed < charmed_until else 1.0
	var direction := _horizontal_direction()
	var left := float(_config("playfield_left", 256.0))
	var right := float(_config("playfield_right", 896.0))
	player_pos.x = clamp(player_pos.x + direction * float(_config("player_speed", 300.0)) * movement_scale * delta, left, right)
	if Input.is_action_just_pressed("ui_cancel"):
		_finish("提前结束")
		return

	fire_clock += delta
	if fire_clock >= 0.25:
		fire_clock = 0.0
		_fire_player_bullets()
	spawn_clock += delta
	var interval_start := float(_config("spawn_interval_start", 1.05))
	var interval_min := float(_config("spawn_interval_min", 0.52))
	if spawn_clock >= max(interval_min, interval_start - elapsed * 0.005):
		spawn_clock = 0.0
		_spawn_enemy()
	if score >= int(_config("boss_score", 250)) and not boss_spawned:
		_spawn_boss()

	_move_entities(delta)
	_fire_boss_hearts(delta)
	_resolve_collisions()
	_update_ui()
	queue_redraw()

func _fire_player_bullets() -> void:
	var effect := "normal"
	if elapsed < homing_until:
		effect = "homing"
	elif elapsed < ice_until:
		effect = "ice"
	var offsets: Array = [-11.0, 11.0] if elapsed < double_until else [0.0]
	for offset in offsets:
		bullets.append({
			"pos": player_pos + Vector2(offset, -28),
			"vel": Vector2(0, -620),
			"damage": 1,
			"effect": effect
		})

func _spawn_enemy() -> void:
	var kinds := ["arm", "leg", "belly", "chest", "butt"]
	var kind: String = kinds[rng.randi_range(0, kinds.size() - 1)]
	var speed_scale := float(_config("enemy_speed_scale", 0.68))
	var config: Dictionary = {
		"arm": {"hp": 1, "speed": 125.0, "radius": 18.0},
		"leg": {"hp": 2, "speed": 102.0, "radius": 23.0},
		"belly": {"hp": 3, "speed": 82.0, "radius": 28.0},
		"chest": {"hp": 2, "speed": 98.0, "radius": 24.0},
		"butt": {"hp": 4, "speed": 78.0, "radius": 29.0}
	}[kind]
	var left := float(_config("playfield_left", 256.0))
	var right := float(_config("playfield_right", 896.0))
	enemies.append({
		"kind": kind,
		"pos": Vector2(rng.randf_range(left + 24.0, right - 24.0), -42),
		"hp": config.hp,
		"max_hp": config.hp,
		"speed": float(config.speed) * speed_scale,
		"radius": config.radius,
		"slow_until": 0.0
	})

func _spawn_boss() -> void:
	boss_spawned = true
	var boss_hp := int(_config("boss_hp", 24))
	var field_center := (float(_config("playfield_left", 256.0)) + float(_config("playfield_right", 896.0))) * 0.5
	enemies.append({
		"kind":"lips",
		"pos":Vector2(field_center, -70),
		"hover_center_x":field_center,
		"hp":boss_hp,
		"max_hp":boss_hp,
		"speed":70.0,
		"radius":58.0,
		"slow_until":0.0
	})
	help_label.text = "嘴唇 Boss 出现了！躲开会追踪的爱心"

func _move_entities(delta: float) -> void:
	for bullet in bullets:
		if str(bullet.get("effect", "normal")) == "homing":
			var target := _nearest_enemy_position(Vector2(bullet.pos))
			if target != Vector2.INF:
				var desired := Vector2(bullet.pos).direction_to(target) * 620.0
				bullet.vel = Vector2(bullet.vel).lerp(desired, minf(1.0, delta * 5.0))
		bullet.pos = Vector2(bullet.pos) + Vector2(bullet.vel) * delta
	for enemy in enemies:
		if enemy.kind == "lips":
			var hover_y := float(_config("boss_hover_y", 132.0))
			if enemy.pos.y < hover_y:
				enemy.pos.y += float(enemy.speed) * delta
				enemy.pos.y = minf(float(enemy.pos.y), hover_y)
			else:
				var center_x := float(enemy.get("hover_center_x", 576.0))
				var travel := float(_config("boss_horizontal_range", 245.0))
				enemy.pos.x = center_x + sin(elapsed * 0.92) * travel
				enemy.pos.y = hover_y
			continue
		var slow_scale := 0.5 if elapsed < float(enemy.get("slow_until", 0.0)) else 1.0
		enemy.pos.y += float(enemy.speed) * slow_scale * delta
	for powerup in powerups:
		powerup.pos.y += 115.0 * delta
	for shot in enemy_shots:
		var current_direction := Vector2(shot.vel).normalized()
		var desired_direction := Vector2(shot.pos).direction_to(player_pos)
		var curved_direction := current_direction.lerp(desired_direction, minf(0.075, delta * 0.8)).normalized()
		shot.vel = curved_direction * 165.0
		shot.pos = Vector2(shot.pos) + Vector2(shot.vel) * delta

	bullets = bullets.filter(func(item): return item.pos.y > -40 and item.pos.x > 220 and item.pos.x < 932)
	enemy_shots = enemy_shots.filter(func(item): return item.pos.y < 690 and item.pos.x > 210 and item.pos.x < 942)
	for enemy in enemies.duplicate():
		if enemy.kind != "lips" and enemy.pos.y > 650:
			_finish("有怪物突破了底线")
			return
	for powerup in powerups.duplicate():
		if powerup.pos.y > 680:
			powerups.erase(powerup)

func _nearest_enemy_position(from: Vector2) -> Vector2:
	var best_position := Vector2.INF
	var best_distance := INF
	for enemy in enemies:
		var distance := from.distance_squared_to(Vector2(enemy.pos))
		if distance < best_distance:
			best_distance = distance
			best_position = Vector2(enemy.pos)
	return best_position

func _fire_boss_hearts(delta: float) -> void:
	var boss: Dictionary = {}
	for enemy in enemies:
		if enemy.kind == "lips" and enemy.pos.y >= 100.0:
			boss = enemy
			break
	if boss.is_empty():
		boss_shot_clock = 0.0
		return
	boss_shot_clock += delta
	if boss_shot_clock < float(_config("boss_heart_interval", 1.0)):
		return
	boss_shot_clock = 0.0
	var start := Vector2(boss.pos) + Vector2(0, 38)
	var initial := start.direction_to(player_pos).lerp(Vector2.DOWN, 0.72).normalized() * 165.0
	var heart_scale := float(_config("boss_heart_scale", 1.5))
	enemy_shots.append({"pos":start, "vel":initial, "scale":heart_scale, "radius":17.0 * heart_scale})

func _resolve_collisions() -> void:
	for bullet in bullets.duplicate():
		for enemy in enemies.duplicate():
			if Vector2(bullet.pos).distance_to(Vector2(enemy.pos)) <= float(enemy.radius) + 7.0:
				enemy.hp = int(enemy.hp) - int(bullet.damage)
				if str(bullet.get("effect", "normal")) == "ice":
					enemy.slow_until = elapsed + 3.2
				bullets.erase(bullet)
				if int(enemy.hp) <= 0:
					_defeat_enemy(enemy)
				break
	for shot in enemy_shots.duplicate():
		var shot_radius := float(shot.get("radius", 17.0))
		if Vector2(shot.pos).distance_to(player_pos) <= shot_radius + 8.0:
			enemy_shots.erase(shot)
			charmed_until = elapsed + 2.6
	for powerup in powerups.duplicate():
		if Vector2(powerup.pos).distance_to(player_pos) <= 34.0:
			var kind := str(powerup.kind)
			if kind == "double":
				double_until = elapsed + 11.0
			elif kind == "ice":
				ice_until = elapsed + 10.0
			else:
				homing_until = elapsed + 9.0
			powerups.erase(powerup)

func _defeat_enemy(enemy: Dictionary) -> void:
	enemies.erase(enemy)
	var scores: Dictionary = ContentDB.data.get("minigame", {}).get("enemy_scores", {})
	score += int(scores.get(enemy.kind, 10))
	if enemy.kind == "lips":
		boss_defeated = true
		enemy_shots.clear()
		GameState.unlock_achievement("boss_win")
		GameState.save_game()
		help_label.text = "Boss 已击败！继续挑战或按 Esc 结算"
	elif rng.randf() < float(_config("powerup_drop_rate", 0.2)):
		var kinds := ["double", "ice", "homing"]
		powerups.append({"kind":kinds[rng.randi_range(0, kinds.size() - 1)], "pos":enemy.pos})
	_update_ui()

func _finish(reason: String) -> void:
	if ended:
		return
	ended = true
	_pressed_horizontal.clear()
	var coins := GameState.award_minigame(run_id, score, boss_defeated)
	var canvas := CanvasLayer.new()
	add_child(canvas)
	var overlay := PanelContainer.new()
	overlay.position = Vector2(326, 174)
	overlay.size = Vector2(500, 300)
	canvas.add_child(overlay)
	var box := VBoxContainer.new()
	overlay.add_child(box)
	var title := Label.new()
	title.text = "本局结束：%s\n得分：%d\n获得狗狗币：%d" % [reason, score, coins]
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	title.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(title)
	var button := Button.new()
	button.text = "返回书房"
	button.custom_minimum_size = Vector2(0, 52)
	button.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/main.tscn"))
	box.add_child(button)

func _update_ui() -> void:
	score_label.text = "得分：%d" % score
	if effect_label:
		var effects: Array[String] = []
		if elapsed < double_until:
			effects.append("双发 %.1f" % (double_until - elapsed))
		if elapsed < ice_until:
			effects.append("寒冰弹 %.1f" % (ice_until - elapsed))
		if elapsed < homing_until:
			effects.append("追踪弹 %.1f" % (homing_until - elapsed))
		if elapsed < charmed_until:
			effects.append("魅惑减速 %.1f" % (charmed_until - elapsed))
		effect_label.text = "  ·  ".join(effects)

func _on_game_unlocked(kind: String, item_id: String) -> void:
	if kind != "achievement":
		return
	GameState.consume_unlock(kind, item_id)
	_show_achievement_toast(item_id)

func _show_achievement_toast(achievement_id: String) -> void:
	var achievement := ContentDB.find("achievements", achievement_id)
	if achievement.is_empty() or not ui_canvas:
		return
	var panel := PanelContainer.new()
	panel.position = Vector2(770, 536)
	panel.size = Vector2(362, 92)
	panel.modulate.a = 0.0
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.045, 0.05, 0.06, 0.96)
	style.border_color = Color("3b4249")
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	panel.add_theme_stylebox_override("panel", style)
	ui_canvas.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		margin.add_theme_constant_override(side, 10)
	panel.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	margin.add_child(row)
	var icon := TextureRect.new()
	var icon_path := str(achievement.get("image", ""))
	if ResourceLoader.exists(icon_path):
		icon.texture = load(icon_path)
	icon.custom_minimum_size = Vector2(64, 64)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	row.add_child(icon)
	var labels := VBoxContainer.new()
	labels.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(labels)
	var heading := Label.new()
	heading.text = "成就已解锁"
	heading.add_theme_font_size_override("font_size", 14)
	heading.add_theme_color_override("font_color", Color("a7adb4"))
	labels.add_child(heading)
	var name_label := Label.new()
	name_label.text = str(achievement.get("name", "新成就"))
	name_label.add_theme_font_size_override("font_size", 19)
	name_label.add_theme_color_override("font_color", Color("f1f2f3"))
	labels.add_child(name_label)
	var tween := create_tween()
	tween.tween_property(panel, "modulate:a", 1.0, 0.18)
	tween.tween_interval(5.8)
	tween.tween_property(panel, "modulate:a", 0.0, 0.55)
	tween.tween_callback(panel.queue_free)

func _config(key: String, fallback):
	return ContentDB.data.get("minigame", {}).get(key, fallback)

func _draw() -> void:
	draw_rect(Rect2(0, 0, 1152, 648), Color("12182b"))
	var field_left := float(_config("playfield_left", 256.0))
	var field_right := float(_config("playfield_right", 896.0))
	draw_rect(Rect2(field_left, 0, field_right - field_left, 648), Color(0.20, 0.13, 0.27, 0.28))
	draw_line(Vector2(field_left, 64), Vector2(field_left, 648), Color("8f6b45"), 3)
	draw_line(Vector2(field_right, 64), Vector2(field_right, 648), Color("8f6b45"), 3)
	for i in range(50):
		draw_rect(Rect2(float((i * 83) % 1152), float((i * 137) % 648), 2, 2), Color(1, 1, 1, 0.35))
	_draw_main_sprite(Rect2(player_pos - Vector2(38, 38), Vector2(76, 76)), Vector2i(0, 0))
	if elapsed < charmed_until:
		draw_arc(player_pos, 34, 0, TAU, 24, Color("ef7897"), 3)
	for bullet in bullets:
		var effect := str(bullet.get("effect", "normal"))
		if effect == "ice":
			_draw_extra_sprite(Rect2(Vector2(bullet.pos) - Vector2(10, 17), Vector2(20, 34)), Vector2i(1, 1))
		elif effect == "homing":
			_draw_extra_sprite(Rect2(Vector2(bullet.pos) - Vector2(10, 17), Vector2(20, 34)), Vector2i(2, 1))
		else:
			_draw_main_sprite(Rect2(Vector2(bullet.pos) - Vector2(9, 15), Vector2(18, 30)), Vector2i(3, 1))
	for enemy in enemies:
		var cell: Vector2i = {"arm":Vector2i(1,0), "leg":Vector2i(2,0), "belly":Vector2i(3,0), "lips":Vector2i(0,1)}.get(enemy.kind, Vector2i.ZERO)
		var size := Vector2(124, 104) if enemy.kind == "lips" else Vector2(float(enemy.radius) * 2.5, float(enemy.radius) * 2.5)
		if enemy.kind == "chest":
			_draw_extra_sprite(Rect2(Vector2(enemy.pos) - size * 0.5, size), Vector2i(0, 0))
		elif enemy.kind == "butt":
			_draw_extra_sprite(Rect2(Vector2(enemy.pos) - size * 0.5, size), Vector2i(1, 0))
		else:
			_draw_main_sprite(Rect2(Vector2(enemy.pos) - size * 0.5, size), cell)
		if elapsed < float(enemy.get("slow_until", 0.0)):
			draw_arc(Vector2(enemy.pos), float(enemy.radius) + 5, 0, TAU, 20, Color("86dffc"), 2)
		if enemy.kind == "lips":
			draw_rect(Rect2(Vector2(enemy.pos) + Vector2(-60, -75), Vector2(120, 8)), Color("3b2630"))
			draw_rect(Rect2(Vector2(enemy.pos) + Vector2(-60, -75), Vector2(120.0 * float(enemy.hp) / float(enemy.max_hp), 8)), Color("f04f63"))
	for powerup in powerups:
		var cell: Vector2i = {"double":Vector2i(3,1), "ice":Vector2i(2,0), "homing":Vector2i(3,0)}.get(powerup.kind, Vector2i(3,1))
		_draw_extra_sprite(Rect2(Vector2(powerup.pos) - Vector2(23, 23), Vector2(46, 46)), cell)
	for shot in enemy_shots:
		var heart_size := 34.0 * float(shot.get("scale", 1.0))
		_draw_extra_sprite(Rect2(Vector2(shot.pos) - Vector2.ONE * heart_size * 0.5, Vector2.ONE * heart_size), Vector2i(0, 1))

func _draw_main_sprite(destination: Rect2, cell: Vector2i, modulate := Color.WHITE) -> void:
	_draw_atlas_sprite(atlas, destination, cell, modulate)

func _draw_extra_sprite(destination: Rect2, cell: Vector2i, modulate := Color.WHITE) -> void:
	_draw_atlas_sprite(extra_atlas, destination, cell, modulate)

func _draw_atlas_sprite(texture: Texture2D, destination: Rect2, cell: Vector2i, modulate := Color.WHITE) -> void:
	if not texture:
		draw_rect(destination, modulate)
		return
	var cell_size := Vector2(texture.get_width() / 4.0, texture.get_height() / 2.0)
	var source := Rect2(Vector2(cell.x, cell.y) * cell_size, cell_size)
	draw_texture_rect_region(texture, destination, source, modulate)
