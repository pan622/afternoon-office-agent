extends CharacterBody2D

signal activity_changed(activity: String)

const DESK := Vector2(104, 344)
const DESK_APPROACH := Vector2(104, 484)
const WINDOW := Vector2(430, 218)
const CABINET := Vector2(760, 260)
const HUB_LEFT := Vector2(520, 270)
const HUB_RIGHT := Vector2(900, 270)
const LOWER_LANE_LEFT := Vector2(340, 484)
const LOWER_LANE_MIDDLE := Vector2(520, 484)
const SPEED := 38.0
const VISUAL_SCALE := Vector2(0.29, 0.29)
const DESK_SCALE := Vector2(0.27, 0.27)
const WALK_SIDE_SCALE := Vector2(0.22, 0.22)
const SEATED_SCALE := Vector2(0.20, 0.20)
const WALK_PIXELS_PER_FRAME := 5.5
const DESK_VISUAL_OFFSET := Vector2(-7, -39)

var item_id := "owner"
var display_name := "主人"
var kind := "owner"
var interaction_radius := 78.0
var player: CharacterBody2D
var current_activity := "desk"
var world_paused := false
var route: Array[Vector2] = []
var dwell_time := 32.0
var blocked_time := 0.0
var stationary_time := 0.0
var animation_clock := 0.0
var animation_frame := 0
var walk_distance_accumulator := 0.0
var desk_animation_step := 0
var activity_animation_step := 0
var blink_time := 0.0
var next_blink := 3.2
var first_departure := true
var last_position := Vector2.ZERO
var rng := RandomNumberGenerator.new()
var sprite: Sprite2D
var walk_side_texture: Texture2D
var seated_texture: Texture2D
var cabinet_texture: Texture2D
var window_texture: Texture2D
var highlight_offset := Vector2(0, -66)
var facing_left := false

func setup(player_value: CharacterBody2D) -> void:
	player = player_value

func _ready() -> void:
	add_to_group("interactable")
	rng.seed = 49271
	walk_side_texture = _load_texture(ContentDB.ui_asset("owner_walk_right_8"))
	seated_texture = _load_texture(ContentDB.ui_asset("owner_seated_right"))
	cabinet_texture = _load_texture(ContentDB.ui_asset("owner_cabinet_12"))
	window_texture = _load_texture(ContentDB.ui_asset("owner_window_12"))
	sprite = Sprite2D.new()
	sprite.centered = true
	sprite.region_enabled = true
	sprite.scale = VISUAL_SCALE
	sprite.position = Vector2(0, -42)
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.z_index = 1
	add_child(sprite)
	var collision := CollisionShape2D.new()
	var capsule := CapsuleShape2D.new()
	capsule.radius = 11.0
	capsule.height = 30.0
	collision.position = Vector2(0, -10)
	collision.shape = capsule
	add_child(collision)
	last_position = position
	_set_activity("desk", 24.0)

func _load_texture(path: String) -> Texture2D:
	if not path.is_empty() and ResourceLoader.exists(path):
		return load(path)
	return null

func _physics_process(delta: float) -> void:
	if world_paused:
		velocity = Vector2.ZERO
		_update_visual(delta)
		return
	if not route.is_empty():
		_follow_route(delta)
	else:
		velocity = Vector2.ZERO
		dwell_time -= delta
		stationary_time = 0.0 if current_activity == "desk" else stationary_time + delta
		if stationary_time > 95.0 and current_activity != "desk":
			travel_to("desk")
		elif dwell_time <= 0.0:
			_choose_next_activity()
	_update_visual(delta)
	last_position = position

func _follow_route(delta: float) -> void:
	var target := route[0]
	if position.distance_to(target) <= 7.0:
		position = target
		route.pop_front()
		blocked_time = 0.0
		if route.is_empty():
			_arrive()
		return
	var desired := position.direction_to(target)
	if _player_blocks(desired):
		velocity = Vector2.ZERO
		blocked_time += delta
		if current_activity != "waiting":
			_set_activity("waiting", 2.0, false)
		if blocked_time > 6.0:
			travel_to("desk")
		return
	velocity = desired * SPEED
	move_and_slide()
	var moved := position.distance_to(last_position)
	if moved < 0.35:
		blocked_time += delta
	else:
		blocked_time = 0.0
		stationary_time = 0.0
		if current_activity != "walking":
			_set_activity("walking", 0.0, false)
	if blocked_time > 6.0:
		travel_to("desk")

func _player_blocks(direction: Vector2) -> bool:
	if not is_instance_valid(player):
		return false
	var offset := player.global_position - global_position
	return offset.length() < 44.0 and offset.normalized().dot(direction) > 0.3

func _try_polite_sidestep(direction: Vector2) -> void:
	var side := Vector2(-direction.y, direction.x)
	if is_instance_valid(player) and (player.global_position - global_position).dot(side) > 0.0:
		side = -side
	var detour := position + side * 34.0
	if detour.x < 28.0 or detour.x > 1124.0 or detour.y < 202.0 or detour.y > 604.0:
		return
	if not test_move(transform, side * 18.0):
		route.push_front(detour)
		blocked_time = 0.0

func travel_to(activity: String) -> void:
	blocked_time = 0.0
	var destination := DESK
	if activity == "window":
		destination = WINDOW
	elif activity == "cabinet":
		destination = CABINET
	elif activity == "stroll":
		route = []
		if position.distance_to(DESK) < 18.0:
			route.append(DESK_APPROACH)
		route.append_array([LOWER_LANE_LEFT, LOWER_LANE_MIDDLE, HUB_LEFT, WINDOW])
		_set_activity("walking", 0.0)
		return
	route = _route_to_station(activity, destination)
	_set_activity("walking", 0.0)

func _route_to_station(activity: String, destination: Vector2) -> Array[Vector2]:
	var result: Array[Vector2] = []
	if position.distance_to(DESK) < 18.0:
		result.append(DESK_APPROACH)
		result.append(LOWER_LANE_LEFT)
	if activity == "desk":
		if position.x > 560.0:
			result.append(HUB_LEFT)
		if position.x > 250.0:
			result.append(LOWER_LANE_LEFT)
		result.append(DESK_APPROACH)
	elif activity == "cabinet":
		if position.y > 300.0:
			result.append(HUB_LEFT)
		result.append(Vector2(620, 260))
	elif activity == "window" and position.y > 300.0:
		result.append(HUB_LEFT)
	result.append(destination)
	return result

func _arrive() -> void:
	var activity := "desk"
	var duration := rng.randf_range(64.0, 96.0)
	if position.distance_to(WINDOW) < 12.0:
		activity = "window"
		duration = rng.randf_range(34.0, 52.0)
	elif position.distance_to(CABINET) < 12.0:
		activity = "cabinet"
		duration = rng.randf_range(30.0, 46.0)
	_set_activity(activity, duration)

func _choose_next_activity() -> void:
	if current_activity != "desk":
		travel_to("desk")
		return
	if first_departure:
		first_departure = false
		travel_to("cabinet")
		return
	var roll := rng.randi_range(0, 99)
	if roll < 58:
		_set_activity("desk", rng.randf_range(58.0, 92.0))
	elif roll < 76:
		travel_to("cabinet")
	elif roll < 94:
		travel_to("window")
	else:
		travel_to("stroll")

func _set_activity(value: String, duration: float, emit := true) -> void:
	current_activity = value
	dwell_time = duration
	animation_frame = 0
	walk_distance_accumulator = 0.0
	animation_clock = 0.0
	desk_animation_step = 0
	activity_animation_step = 0
	if emit:
		activity_changed.emit(value)

func _update_visual(delta: float) -> void:
	if not sprite:
		return
	animation_clock += delta
	next_blink -= delta
	if next_blink <= 0.0 and blink_time <= 0.0:
		blink_time = 0.16
		next_blink = rng.randf_range(3.0, 6.5)
	if blink_time > 0.0:
		blink_time -= delta
	queue_redraw()
	var moved_distance := position.distance_to(last_position)
	var moving := moved_distance > 0.01 and velocity.length() > 1.0 and current_activity == "walking"
	if moving:
		# Advance the complete gait from actual world displacement. This keeps the
		# planted foot in sync with travel and prevents diagonal routes from
		# repeating only the first half of the walk cycle.
		walk_distance_accumulator += moved_distance
		while walk_distance_accumulator >= WALK_PIXELS_PER_FRAME:
			walk_distance_accumulator -= WALK_PIXELS_PER_FRAME
			animation_frame = (animation_frame + 1) % 8
	else:
		walk_distance_accumulator = 0.0
	var interval := 1.15
	if current_activity == "cabinet":
		interval = 0.42
	elif current_activity == "window":
		interval = 0.72
	elif current_activity != "desk":
		interval = 0.72
	if not moving and animation_clock >= interval:
		animation_clock = 0.0
		animation_frame = (animation_frame + 1) % 4
		activity_animation_step += 1
		if current_activity == "desk":
			desk_animation_step = (desk_animation_step + 1) % 12
	if moving and walk_side_texture:
		var foot_bob: float = float([0.0, -0.7, -1.0, -0.5, 0.0, -0.7, -1.0, -0.5][animation_frame % 8])
		if absf(velocity.x) > 0.1:
			facing_left = velocity.x < 0.0
		var stride_x: float = float([0.0, -0.5, -0.8, -0.4, 0.0, -0.5, -0.8, -0.4][animation_frame % 8])
		if facing_left:
			stride_x = -stride_x
		sprite.position = Vector2(stride_x, -42.0 + foot_bob)
		sprite.rotation = 0.0
		sprite.texture = walk_side_texture
		sprite.scale = WALK_SIDE_SCALE
		sprite.flip_h = facing_left
		_set_strip_region(8, animation_frame)
	elif walk_side_texture or seated_texture or cabinet_texture or window_texture:
		sprite.flip_h = false
		sprite.rotation = 0.0
		if current_activity == "desk" and seated_texture:
			sprite.texture = seated_texture
			sprite.scale = SEATED_SCALE
			var desk_sequence := [0, 0, 0, 0, 1, 0, 0, 2, 2, 3, 0, 0]
			_set_strip_region(4, desk_sequence[desk_animation_step])
			sprite.position = DESK_VISUAL_OFFSET + Vector2(0, sin(Time.get_ticks_msec() * 0.0022) * 0.35)
		elif current_activity == "cabinet" and cabinet_texture:
			var cabinet_sequence := [0, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 11, 10, 0]
			sprite.texture = cabinet_texture
			sprite.scale = WALK_SIDE_SCALE
			sprite.flip_h = false
			sprite.position = Vector2(0, -42)
			_set_grid_region(4, 3, cabinet_sequence[activity_animation_step % cabinet_sequence.size()])
		elif current_activity == "window" and window_texture:
			var window_sequence := [0, 0, 1, 2, 3, 3, 4, 5, 6, 6, 7, 8, 9, 10, 11, 11, 10, 9, 0]
			sprite.texture = window_texture
			sprite.scale = WALK_SIDE_SCALE
			sprite.flip_h = true
			sprite.position = Vector2(0, -42)
			_set_grid_region(4, 3, window_sequence[activity_animation_step % window_sequence.size()])
		else:
			sprite.texture = walk_side_texture
			sprite.scale = WALK_SIDE_SCALE
			facing_left = current_activity == "window" or (current_activity == "waiting" and facing_left)
			sprite.flip_h = facing_left
			sprite.position = Vector2(0, -42.0 + sin(Time.get_ticks_msec() * 0.0018) * 0.45)
			var idle_sequence := [0, 0, 1, 0]
			_set_strip_region(8, idle_sequence[animation_frame % idle_sequence.size()])
	else:
		queue_redraw()

func _set_region(row: int, column: int) -> void:
	if not sprite.texture:
		return
	var cell := Vector2(sprite.texture.get_width() / 4.0, sprite.texture.get_height() / 4.0)
	sprite.region_rect = Rect2(column * cell.x, row * cell.y, cell.x, cell.y)

func _set_strip_region(columns: int, column: int) -> void:
	if not sprite.texture:
		return
	var cell := Vector2(sprite.texture.get_width() / float(columns), sprite.texture.get_height())
	sprite.region_rect = Rect2((column % columns) * cell.x, 0, cell.x, cell.y)

func _set_grid_region(columns: int, rows: int, frame_index: int) -> void:
	if not sprite.texture:
		return
	var cell := Vector2(sprite.texture.get_width() / float(columns), sprite.texture.get_height() / float(rows))
	var column := frame_index % columns
	var row := int(frame_index / columns) % rows
	sprite.region_rect = Rect2(column * cell.x, row * cell.y, cell.x, cell.y)

func dialogue_opening() -> String:
	return {
		"desk": "下午阳光正好，要和他聊点什么吗",
		"cabinet": "主人正在柜前整理东西，你想和他聊点什么吗",
		"window": "主人在眺望远处的风景，你想和他聊点什么吗",
		"waiting": "主人停下脚步看向你，你想和他聊点什么吗",
		"walking": "主人正在办公室里走动，你想和他聊点什么吗"
	}.get(current_activity, "下午阳光正好，要和他聊点什么吗")

func menu_description() -> String:
	return {
		"desk": "主人正在办公桌前。",
		"cabinet": "主人正在柜前收拾东西。",
		"window": "主人正站在窗前看风景。",
		"waiting": "主人停下脚步，耐心地等你让开。",
		"walking": "主人正在办公室里慢慢走动。"
	}.get(current_activity, "主人正在办公桌前。")

func portrait_texture() -> Texture2D:
	if not seated_texture:
		return null
	var atlas := AtlasTexture.new()
	atlas.atlas = seated_texture
	atlas.region = Rect2(0, 0, seated_texture.get_width() / 4.0, seated_texture.get_height())
	return atlas

func force_activity_for_test(value: String) -> void:
	route.clear()
	position = {"desk": DESK, "window": WINDOW, "cabinet": CABINET}.get(value, position)
	_set_activity(value, 30.0)

func _draw() -> void:
	if sprite and sprite.texture:
		if current_activity == "desk" and not seated_texture and blink_time > 0.0:
			var skin := Color("efb48f")
			var lid := Color("633a33")
			draw_rect(Rect2(-14, -61, 9, 5), skin)
			draw_rect(Rect2(5, -61, 9, 5), skin)
			draw_rect(Rect2(-13, -59, 7, 2), lid)
			draw_rect(Rect2(6, -59, 7, 2), lid)
		return
	draw_circle(Vector2(0, -24), 13, Color("e7ba91"))
	draw_rect(Rect2(-12, -14, 24, 30), Color("d9c9bd"))
	draw_polygon(PackedVector2Array([Vector2(-10,-36), Vector2(-5,-48), Vector2(-1,-35)]), PackedColorArray([Color("8f3545")]))
	draw_polygon(PackedVector2Array([Vector2(10,-36), Vector2(5,-48), Vector2(1,-35)]), PackedColorArray([Color("8f3545")]))
