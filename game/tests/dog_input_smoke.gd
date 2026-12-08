extends Node

const DogPlayer = preload("res://scripts/dog_player.gd")

func _ready() -> void:
	var dog = DogPlayer.new()
	add_child(dog)
	var press := InputEventKey.new()
	press.physical_keycode = KEY_D
	press.pressed = true
	dog._input(press)
	var first_frame: Rect2 = dog.visual_sprite.region_rect if dog.visual_sprite else Rect2()
	dog._physics_process(0.17)
	assert(dog.velocity.x > 0.0, "D 键按下后应向右移动")
	if dog.visual_sprite:
		assert(dog.visual_sprite.region_rect != first_frame, "移动时必须切换腿部行走帧")
	dog._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	dog._physics_process(0.016)
	assert(dog.velocity == Vector2.ZERO, "窗口失焦后必须清空移动状态")
	dog.controls_enabled = false
	dog.controls_enabled = true
	dog._physics_process(0.016)
	assert(dog.velocity == Vector2.ZERO, "面板开关后不能保留方向键状态")
	print("DOG_INPUT_SMOKE_OK")
	get_tree().quit()
