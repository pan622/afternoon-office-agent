extends Node2D

const BIRD_SCALE := Vector2(0.065, 0.065)
const PERCH_SCALE := Vector2(0.20, 0.20)
var player: CharacterBody2D
var sprite: Sprite2D
var texture: Texture2D
var perch_sprite: Sprite2D
var perch_texture: Texture2D
var audio: AudioStreamPlayer
var rng := RandomNumberGenerator.new()
var state := "idle"
var state_time := 2.0
var frame := 0
var frame_time := 0.0
var note_time := 0.0
var approach_cooldown := 0.0

func setup(player_value: CharacterBody2D) -> void:
	player = player_value

func _ready() -> void:
	rng.seed = 81203
	var perch_path := ContentDB.ui_asset("bird_perch")
	if not perch_path.is_empty() and ResourceLoader.exists(perch_path):
		perch_texture = load(perch_path)
	perch_sprite = Sprite2D.new()
	perch_sprite.name = "StaticBirdPerch"
	perch_sprite.texture = perch_texture
	perch_sprite.scale = PERCH_SCALE
	perch_sprite.position = Vector2(0, 20)
	perch_sprite.z_index = 0
	perch_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(perch_sprite)
	var path := ContentDB.ui_asset("cockatiel")
	if not path.is_empty() and ResourceLoader.exists(path):
		texture = load(path)
	sprite = Sprite2D.new()
	sprite.name = "AnimatedCockatiel"
	sprite.texture = texture
	sprite.region_enabled = true
	sprite.scale = BIRD_SCALE
	sprite.position = Vector2(0, -24)
	sprite.z_index = 1
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(sprite)
	audio = AudioStreamPlayer.new()
	var audio_path := ContentDB.ui_asset("bird_chirp")
	if not audio_path.is_empty() and ResourceLoader.exists(audio_path):
		audio.stream = load(audio_path)
	else:
		audio.stream = _make_chirp()
	audio.volume_db = -12.0
	add_child(audio)
	_update_region()

func _process(delta: float) -> void:
	approach_cooldown = maxf(0.0, approach_cooldown - delta)
	if is_instance_valid(player) and player.global_position.distance_to(global_position) < 104.0 and approach_cooldown <= 0.0:
		_start_singing()
	state_time -= delta
	frame_time -= delta
	if frame_time <= 0.0:
		frame_time = 0.34 if state == "sing" else 0.58
		frame += 1
		_update_region()
	if state == "sing":
		note_time -= delta
		if note_time <= 0.0:
			note_time = 0.46
			_spawn_note()
	if state_time <= 0.0:
		_choose_idle_action()

func _start_singing() -> void:
	state = "sing"
	state_time = 2.6
	frame = 0
	note_time = 0.0
	approach_cooldown = 9.0
	if audio and not audio.playing:
		audio.play()

func _choose_idle_action() -> void:
	if rng.randf() < 0.34:
		state = "preen"
		state_time = rng.randf_range(2.2, 3.4)
	else:
		state = "idle"
		state_time = rng.randf_range(2.8, 5.5)
	frame = 0

func _update_region() -> void:
	if not sprite or not texture:
		return
	var column := 0
	var row := 0
	if state == "idle":
		column = frame % 4
	elif state == "preen":
		row = 1
		column = frame % 2
	else:
		row = 1
		column = 2 + frame % 2
	var cell := Vector2(texture.get_width() / 4.0, texture.get_height() / 2.0)
	sprite.region_rect = Rect2(column * cell.x, row * cell.y, cell.x, cell.y)

func _spawn_note() -> void:
	var note := Node2D.new()
	note.name = "MusicNote"
	note.position = Vector2(rng.randf_range(-8.0, 8.0), -46.0)
	note.z_index = 30
	var ink := Color("9b526d")
	var stem := Line2D.new()
	stem.width = 3.0
	stem.default_color = ink
	stem.antialiased = false
	stem.points = PackedVector2Array([Vector2(7, 12), Vector2(7, -4), Vector2(14, -1)])
	note.add_child(stem)
	var head := Polygon2D.new()
	head.color = ink
	head.polygon = PackedVector2Array([Vector2(7, 9), Vector2(2, 10), Vector2(-1, 14), Vector2(3, 17), Vector2(7, 15)])
	note.add_child(head)
	if frame % 2 == 1:
		var second := Line2D.new()
		second.width = 2.0
		second.default_color = Color("657ca0")
		second.antialiased = false
		second.points = PackedVector2Array([Vector2(14, 3), Vector2(14, -9), Vector2(19, -6)])
		note.add_child(second)
	add_child(note)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(note, "position", note.position + Vector2(rng.randf_range(-10.0, 10.0), -30.0), 1.35)
	tween.tween_property(note, "modulate:a", 0.0, 1.35).set_delay(0.25)
	tween.chain().tween_callback(note.queue_free)

func _make_chirp() -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 22050
	stream.stereo = false
	var duration := 0.62
	var count := int(stream.mix_rate * duration)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for index in count:
		var time := float(index) / stream.mix_rate
		var local := fmod(time, 0.28)
		var envelope := sin(PI * clampf(local / 0.19, 0.0, 1.0)) if local < 0.19 else 0.0
		var frequency := 1700.0 + 420.0 * sin(local * 13.0)
		var sample := int(sin(TAU * frequency * time) * envelope * 0.18 * 32767.0)
		bytes.encode_s16(index * 2, sample)
	stream.data = bytes
	return stream
