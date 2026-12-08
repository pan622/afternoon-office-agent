extends Node

const Shooter = preload("res://scripts/shooter.gd")

func _ready() -> void:
	GameState.persistence_enabled = false
	GameState.state = GameState.default_state()
	var shooter = Shooter.new()
	add_child(shooter)
	shooter.set_process(false)
	var press := InputEventKey.new()
	press.physical_keycode = KEY_D
	press.pressed = true
	shooter._input(press)
	assert(shooter._horizontal_direction() > 0.0, "D 键按下后应向右")
	var release := InputEventKey.new()
	release.physical_keycode = KEY_D
	release.pressed = false
	shooter._input(release)
	assert(shooter._horizontal_direction() == 0.0, "D 键松开后必须停止")
	shooter._input(press)
	shooter._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert(shooter._horizontal_direction() == 0.0, "窗口失焦后必须清空横向移动")
	shooter.bullets.clear()
	shooter.elapsed = 1.0
	shooter.double_until = 5.0
	shooter._fire_player_bullets()
	assert(shooter.bullets.size() == 2, "双发道具必须同时生成两发子弹")
	shooter.bullets = [{"pos":Vector2(500, 200), "vel":Vector2.UP, "damage":1, "effect":"ice"}]
	shooter.enemies = [{"kind":"chest", "pos":Vector2(500, 200), "hp":2, "max_hp":2, "speed":10.0, "radius":24.0, "slow_until":0.0}]
	shooter._resolve_collisions()
	assert(float(shooter.enemies[0].slow_until) > shooter.elapsed, "寒冰弹命中后必须减速敌人")
	shooter.enemy_shots = [{"pos":shooter.player_pos, "vel":Vector2.DOWN}]
	shooter._resolve_collisions()
	assert(shooter.charmed_until > shooter.elapsed, "Boss 爱心命中后必须施加魅惑减速")
	shooter.enemies.clear()
	shooter.rng.seed = 42
	for index in range(80):
		shooter._spawn_enemy()
	var chest_enemy: Dictionary = shooter.enemies.filter(func(enemy): return enemy.kind == "chest").front()
	var butt_enemy: Dictionary = shooter.enemies.filter(func(enemy): return enemy.kind == "butt").front()
	assert(int(chest_enemy.max_hp) == 2, "胸部敌人的生命值应降低一点")
	assert(int(butt_enemy.max_hp) == 4, "臀部敌人应需要额外一次攻击")
	shooter.enemies.clear()
	shooter._spawn_boss()
	assert(int(shooter.enemies[0].max_hp) == 65, "嘴唇 Boss 血量应降低到上一版的约五分之三")
	shooter.elapsed = 2.0
	shooter.enemies[0].pos = Vector2(576, 132)
	shooter._move_entities(1.0)
	assert(float(shooter.enemies[0].pos.y) <= 216.0, "嘴唇 Boss 必须始终停留在屏幕上方三分之一")
	shooter.boss_shot_clock = 1.0
	shooter._fire_boss_hearts(0.01)
	assert(shooter.enemy_shots.size() == 1 and is_equal_approx(float(shooter.enemy_shots[0].scale), 1.5), "Boss 爱心必须持续发射并放大到 1.5 倍")
	shooter.enemies = [{"kind":"lips", "pos":Vector2(500, 200), "hp":1, "max_hp":65, "speed":0.0, "radius":58.0, "slow_until":0.0}]
	shooter.bullets = [{"pos":Vector2(500, 200), "vel":Vector2.UP, "damage":1, "effect":"normal"}]
	shooter._resolve_collisions()
	assert("boss_win" in GameState.state.achievements, "击败 Boss 时应立即解锁成就")
	print("SHOOTER_INPUT_SMOKE_OK")
	get_tree().quit()
