extends Node

const MainScene = preload("res://scenes/main.tscn")

func _ready() -> void:
	GameState.persistence_enabled = false
	GameState.state = GameState.default_state()
	var main = MainScene.instantiate()
	add_child(main)
	await get_tree().process_frame
	var owner = main.owner_npc
	var bird = main.cage_bird
	assert(is_instance_valid(owner), "主人 NPC 未生成")
	assert(is_instance_valid(bird), "木架玄凤鹦鹉未生成")
	assert(is_instance_valid(main.desk_chair), "书桌旁必须存在独立空椅子")
	assert(owner.is_in_group("interactable"), "主人必须可通过 F 交互")
	assert(not bird.is_in_group("interactable"), "玄凤鹦鹉靠近自动响应，不应占用 F")
	assert(not owner.find_children("*", "CollisionShape2D", true, false).is_empty(), "主人必须有碰撞体")
	assert(owner.walk_side_texture != null and owner.seated_texture != null, "主人八帧侧向和椅子坐姿资源必须加载")
	assert(owner.cabinet_texture != null and owner.window_texture != null, "主人整理柜子和望窗十二帧资源必须加载")
	assert(bird.texture != null and bird.audio.stream != null, "玄凤鹦鹉动画和鸟鸣必须可用")
	assert(bird.perch_texture != null and bird.perch_sprite != null, "必须加载独立静态木鸟架")
	assert(bird.get_node_or_null("CageForeground") == null, "开放式鸟架不应包含笼子遮挡层")
	assert(owner.SPEED < 50.0, "主人移动速度应保持舒缓")
	assert(owner.WALK_PIXELS_PER_FRAME >= 5.0, "主人行走动画必须按真实位移推进完整步态")
	owner.force_activity_for_test("desk")
	assert(not main.desk_chair.visible, "主人坐下时独立空椅子必须隐藏")
	owner._update_visual(1.2)
	assert(owner.sprite.texture == owner.seated_texture and owner.sprite.region_rect.position.y == 0.0, "主人在办公桌前必须使用人物与右向椅子合成坐姿")
	assert(owner.sprite.position.x == owner.DESK_VISUAL_OFFSET.x, "坐姿必须左移以避开桌沿和显示器")
	assert(owner.get_node_or_null("SeatFront") == null, "新坐姿贴图不应再保留旧椅子前栏")
	owner.force_activity_for_test("window")
	assert(main.desk_chair.visible, "主人离座时必须显示空椅子")
	assert("眺望远处的风景" in owner.dialogue_opening(), "窗边对话开场不正确")
	owner._update_visual(0.8)
	assert(owner.sprite.texture == owner.window_texture, "窗边必须使用独立望窗动画，不得复用行走待机帧")
	assert(owner.sprite.region_rect.size == Vector2(266, 736), "望窗动画单帧必须和当前主人行走帧同尺寸")
	owner.force_activity_for_test("cabinet")
	assert("柜前整理东西" in owner.dialogue_opening(), "柜前对话开场不正确")
	owner._update_visual(0.5)
	assert(owner.sprite.texture == owner.cabinet_texture, "柜前必须使用独立整理动画，不得复用行走待机帧")
	assert(owner.sprite.region_rect.size == Vector2(266, 736), "整理柜子动画单帧必须和当前主人行走帧同尺寸")
	var cabinet_first_region: Vector2 = owner.sprite.region_rect.position
	owner._update_visual(0.5)
	assert(owner.sprite.region_rect.position != cabinet_first_region, "整理柜子动作必须真实换帧")
	owner.force_activity_for_test("window")
	owner.stationary_time = 95.1
	owner._physics_process(0.1)
	assert(not owner.route.is_empty(), "主人长时间不动后必须开始回座")
	owner.position = Vector2(360, 400)
	main.dog.position = Vector2(388, 400)
	assert(owner._player_blocks(Vector2.RIGHT), "主人应检测到挡路的小狗")
	owner.route.clear()
	owner.route.append(Vector2(500, 400))
	owner._physics_process(0.2)
	assert(owner.current_activity == "waiting" and owner.velocity == Vector2.ZERO, "主人遇到小狗时应先等待")
	owner.set_physics_process(false)
	main.dog.position = Vector2(420, 600)
	owner.force_activity_for_test("desk")
	owner.travel_to("cabinet")
	for step in 1800:
		owner._physics_process(1.0 / 60.0)
		if owner.route.is_empty():
			break
	assert(owner.position.distance_to(owner.CABINET) < 12.0, "主人应能绕开家具走到柜前")
	main.dog.position = bird.position + Vector2(30, 0)
	bird.approach_cooldown = 0.0
	bird._process(0.1)
	assert(bird.state == "sing", "玩家靠近时玄凤鹦鹉应鸣叫")
	assert(bird.get_node_or_null("MusicNote") != null, "玄凤鹦鹉鸣叫时应出现音乐符号")
	assert(bird.texture != null and bird.z_index == int(bird.position.y), "鸟架整体必须按 Y 轴参与遮挡")
	var perch_transform: Transform2D = bird.perch_sprite.transform
	bird.state = "idle"
	bird.frame = 3
	bird._update_region()
	assert(bird.sprite.region_rect.position.y == 0.0, "待机与歪头动作必须位于鸟图集第一行")
	bird.state = "preen"
	bird.frame = 1
	bird._update_region()
	assert(bird.sprite.region_rect.position.y == bird.texture.get_height() / 2.0, "梳毛动作必须位于鸟图集第二行")
	bird.state = "sing"
	bird.frame = 1
	bird._update_region()
	assert(bird.sprite.region_rect.position.x == bird.texture.get_width() * 0.75, "鸣叫动作必须使用鸟图集最后两帧")
	assert(bird.perch_sprite.transform == perch_transform, "切换鸟动作时木架必须完全静止")
	assert(bird.sprite.scale.x < 0.08, "玄凤鹦鹉应使用较小的场景比例")
	assert(main.walk_obstacles.any(func(rect): return rect.has_point(Vector2(500, 590))), "木鸟架应阻挡穿模")
	assert(not main.walk_obstacles.any(func(rect): return rect.has_point(Vector2(540, 590))), "木鸟架周围应保留通道")
	main.dog.position = Vector2(1080, 600)
	owner.position = Vector2(360, 400)
	owner.last_position = owner.position
	owner.route.clear()
	owner.route.append(Vector2(520, 475))
	owner._set_activity("walking", 0.0)
	var reached_second_half := false
	for step in 70:
		owner._physics_process(1.0 / 60.0)
		reached_second_half = reached_second_half or owner.animation_frame >= 4
	assert(reached_second_half, "斜向行走必须播放完整八帧并交替双脚")
	owner.route.clear()
	owner._set_activity("waiting", 2.0)
	var stopped_frame: int = owner.animation_frame
	owner._update_visual(0.3)
	assert(owner.animation_frame == stopped_frame, "停止移动时行走帧不得继续原地踏步")
	print("OWNER_BIRD_SMOKE_OK")
	main.queue_free()
	await get_tree().process_frame
	get_tree().quit()
