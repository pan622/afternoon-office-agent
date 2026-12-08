extends CharacterBody2D

var speed := 220.0
var movement_bounds := Rect2(20, 80, 1845, 920)
var controls_enabled := true:
	set(value):
		controls_enabled = value
		if not value:
			_pressed_directions.clear()
			velocity = Vector2.ZERO
var facing := Vector2.DOWN
var _pressed_directions: Dictionary = {}
var visual_sprite: Sprite2D
var walk_clock := 0.0
var walk_frame := 0
var idle_clock := 0.0
const VISUAL_SCALE := Vector2(0.34, 0.34)

const DIRECTION_KEYS := {
	KEY_A: Vector2.LEFT,
	KEY_D: Vector2.RIGHT,
	KEY_W: Vector2.UP,
	KEY_S: Vector2.DOWN,
	KEY_LEFT: Vector2.LEFT,
	KEY_RIGHT: Vector2.RIGHT,
	KEY_UP: Vector2.UP,
	KEY_DOWN: Vector2.DOWN
}

func _ready() -> void:
	set_process_input(true)
	var player_texture_path := ContentDB.ui_asset("dog_player")
	if not player_texture_path.is_empty() and ResourceLoader.exists(player_texture_path):
		visual_sprite = Sprite2D.new()
		visual_sprite.texture = load(player_texture_path)
		visual_sprite.region_enabled = true
		visual_sprite.region_rect = Rect2(0, 0, 256, 256)
		visual_sprite.scale = VISUAL_SCALE
		visual_sprite.position = Vector2(0, -8)
		visual_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(visual_sprite)
	var shape := CollisionShape2D.new()
	var capsule := CapsuleShape2D.new()
	capsule.radius = 12
	capsule.height = 28
	shape.shape = capsule
	add_child(shape)
	queue_redraw()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and not event.echo:
		var key: int = int(event.physical_keycode)
		if not DIRECTION_KEYS.has(key):
			key = int(event.keycode)
		if DIRECTION_KEYS.has(key):
			if event.pressed and controls_enabled:
				_pressed_directions[key] = DIRECTION_KEYS[key]
			else:
				_pressed_directions.erase(key)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_pressed_directions.clear()
		velocity = Vector2.ZERO

func _physics_process(_delta: float) -> void:
	if controls_enabled:
		var direction := Vector2.ZERO
		for pressed_direction in _pressed_directions.values():
			direction += pressed_direction
		velocity = direction.normalized() * speed if direction != Vector2.ZERO else Vector2.ZERO
		if velocity.length() > 0:
			facing = velocity.normalized()
			idle_clock = 0.0
			walk_clock += _delta
			if walk_clock >= 0.16:
				walk_clock = 0.0
				walk_frame = 1 - walk_frame
		else:
			walk_clock = 0.0
			walk_frame = 0
			idle_clock += _delta
		move_and_slide()
		global_position.x = clamp(global_position.x, movement_bounds.position.x, movement_bounds.end.x)
		global_position.y = clamp(global_position.y, movement_bounds.position.y, movement_bounds.end.y)
	else:
		velocity = Vector2.ZERO
		walk_clock = 0.0
		walk_frame = 0
		idle_clock += _delta
	_update_visual_frame()
	_update_idle_motion()
	queue_redraw()

func _update_idle_motion() -> void:
	if not visual_sprite:
		return
	if velocity.length() > 0.0:
		visual_sprite.position.y = -8.0 + float(walk_frame)
		visual_sprite.scale = VISUAL_SCALE
		return
	var breath := sin(idle_clock * 2.2)
	visual_sprite.position.y = -7.0 + breath * 0.55
	visual_sprite.scale = Vector2(VISUAL_SCALE.x * (1.0 + breath * 0.006), VISUAL_SCALE.y * (1.0 - breath * 0.006))

func _update_visual_frame() -> void:
	if not visual_sprite:
		return
	var column := walk_frame
	var row := 0
	if abs(facing.x) > abs(facing.y):
		column = (2 if facing.x >= 0.0 else 6) + walk_frame
	else:
		column = walk_frame
		row = 0 if facing.y >= 0.0 else 1
	if column >= 4:
		column -= 4
		row = 1
	visual_sprite.region_rect = Rect2(column * 256, row * 256, 256, 256)

func _draw() -> void:
	# Chunky pixel dog: compact enough for collisions, large enough to read
	# against the detailed office background.
	draw_rect(Rect2(-15, 15, 30, 5), Color(0.15, 0.10, 0.08, 0.22))
	if visual_sprite:
		return
	draw_rect(Rect2(-16, -8, 32, 27), Color("d99b61"))
	draw_rect(Rect2(-13, -22, 26, 19), Color("f0c28a"))
	draw_rect(Rect2(-19, -21, 7, 15), Color("81513a"))
	draw_rect(Rect2(12, -21, 7, 15), Color("81513a"))
	draw_rect(Rect2(-16, -3, 32, 5), Color("8f3545"))
	draw_rect(Rect2(-12, 16, 8, 7), Color("f0c28a"))
	draw_rect(Rect2(4, 16, 8, 7), Color("f0c28a"))
	if facing.y >= -0.35:
		draw_rect(Rect2(-7, -16, 4, 4), Color("332720"))
		draw_rect(Rect2(3, -16, 4, 4), Color("332720"))
		draw_rect(Rect2(-3, -9, 6, 4), Color("3d2923"))
	var tail_x := -23.0 if facing.x <= 0 else 16.0
	draw_rect(Rect2(tail_x, -3, 8, 6), Color("d99b61"))
