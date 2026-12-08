extends Node2D

const DogPlayer = preload("res://scripts/dog_player.gd")
const Interactable = preload("res://scripts/interactable.gd")
const OwnerNPC = preload("res://scripts/owner_npc.gd")
const CageBird = preload("res://scripts/cage_bird.gd")

const VIEW_SIZE := Vector2(1152, 648)
const INK := Color("3d342f")
const MUTED_INK := Color("75685f")
const CREAM := Color("f7edda")
const PAPER := Color("fff8e9")
const OAK := Color("b9854f")
const DARK_OAK := Color("5b3d2c")
const NAVY := Color("34465d")
const NAVY_HOVER := Color("465f7d")
const BURGUNDY := Color("8f3545")
const BURGUNDY_HOVER := Color("ad4858")
const BRASS := Color("c99643")
const SAGE := Color("708b70")
const LOCKED := Color("4c4a49")
const EXPECTED_BACKEND_VERSION := "wechat-import-v1"

var dog: CharacterBody2D
var owner_npc: CharacterBody2D
var cage_bird: Node2D
var desk_chair: Sprite2D
var canvas: CanvasLayer
var nav_bar: HBoxContainer
var interaction_panel: PanelContainer
var interaction_text: Label
var interaction_glow: Node2D
var modal_overlay: ColorRect
var modal: PanelContainer
var modal_margin: MarginContainer
var modal_header: HBoxContainer
var modal_title: Label
var modal_body: VBoxContainer
var modal_close: Button
var modal_scroll: ScrollContainer
var toast_panel: PanelContainer
var toast_label: Label
var current_target: Node2D
var pending_text := ""
var pending_request_id := ""
var http: HTTPRequest
var backend_starting := false
var owned_backend_pid := -1
var walk_obstacles: Array[Rect2] = []
var toast_tween: Tween
var current_modal_kind := "detail"
var unlock_queue: Array[Dictionary] = []
var unlock_drain_scheduled := false

func _ready() -> void:
	_build_world()
	_build_ui()
	http = HTTPRequest.new()
	http.timeout = 55.0
	add_child(http)
	http.request_completed.connect(_on_chat_completed)
	GameState.changed.connect(_refresh_hud)
	GameState.unlocked.connect(_on_unlocked)
	get_window().size_changed.connect(_on_window_resized)
	_refresh_hud()
	for entry in GameState.pending_unlocks():
		_on_unlocked(str(entry.get("kind", "")), str(entry.get("id", "")))
	queue_redraw()

func _exit_tree() -> void:
	if owned_backend_pid > 0:
		OS.kill(owned_backend_pid)
		owned_backend_pid = -1

func _build_world() -> void:
	var background_path := ContentDB.ui_asset("office_background")
	if not background_path.is_empty() and ResourceLoader.exists(background_path):
		var background := Sprite2D.new()
		var background_texture: Texture2D = load(background_path)
		background.texture = background_texture
		background.position = Vector2.ZERO
		background.centered = false
		background.scale = Vector2(VIEW_SIZE.x / background_texture.get_width(), VIEW_SIZE.y / background_texture.get_height())
		background.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		background.z_index = -20
		add_child(background)

	# Furniture collision follows the approved office composition. Interaction
	# markers are separate, so small collectibles do not create oversized walls.
	_add_obstacle(Rect2(0, 0, 1152, 188))
	# Only solid furniture blocks movement; rugs remain walkable.
	_add_obstacle(Rect2(78, 282, 55, 75), 2) # dog sees chair; owner can reach the seat
	_add_obstacle(Rect2(140, 250, 98, 166)) # owner desk only; surrounding rug stays walkable
	_add_obstacle(Rect2(212, 356, 44, 84)) # desk plant; keep the empty floor on its right walkable
	_add_obstacle(Rect2(546, 70, 138, 154)) # bookcase
	_add_obstacle(Rect2(690, 74, 132, 152)) # display cabinet
	_add_obstacle(Rect2(832, 95, 112, 132)) # drawers
	_add_obstacle(Rect2(952, 108, 136, 122)) # trophy shelf
	_add_obstacle(Rect2(1082, 196, 70, 82))
	_add_obstacle(Rect2(608, 302, 242, 194)) # meeting table only; all four chair lanes are open
	_add_obstacle(Rect2(70, 536, 250, 112)) # lower-left cabinets and frames
	_add_obstacle(Rect2(363, 530, 88, 118)) # side table
	_add_obstacle(Rect2(472, 552, 56, 96)) # compact wooden bird perch
	_add_obstacle(Rect2(582, 540, 122, 108)) # dog bed
	_add_obstacle(Rect2(780, 536, 337, 112)) # lower-right cabinets and frames
	_add_obstacle(Rect2(1072, 452, 80, 128)) # right planter

	_spawn_object("book_dog", "小狗玩耍指南", "scene", Vector2(540, 244), 62.0)
	_spawn_object("book_dwarf", "矮人笑话 1", "scene", Vector2(582, 244), 58.0)
	_spawn_object("book_dwarf_2", "矮人笑话 2", "scene", Vector2(624, 244), 58.0)
	_spawn_object("book_dwarf_3", "矮人笑话 3", "scene", Vector2(666, 244), 58.0)
	_spawn_object("book_cannibal", "食人族笑话 1", "scene", Vector2(710, 244), 58.0)
	_spawn_object("book_cannibal_2", "食人族笑话 2", "scene", Vector2(752, 244), 58.0)
	_spawn_object("book_cannibal_3", "食人族笑话 3", "scene", Vector2(794, 244), 58.0)
	_spawn_object("shelf_1", "黄铜小望远镜", "scene", Vector2(840, 244), 60.0)
	_spawn_object("shelf_2", "围巾小狗摆件", "scene", Vector2(900, 244), 60.0)
	_spawn_object("shelf_3", "书房雪景球", "scene", Vector2(968, 244), 60.0)
	_spawn_object("photo_1", "回忆相框 1", "scene", Vector2(148, 540), 66.0)
	_spawn_object("photo_2", "回忆相框 2", "scene", Vector2(252, 540), 66.0)
	_spawn_object("photo_3", "灯下的空椅", "scene", Vector2(796, 540), 66.0)
	_spawn_object("photo_4", "萤火庭院", "scene", Vector2(900, 540), 66.0)
	_spawn_object("photo_5", "书桌上的下午", "scene", Vector2(1005, 540), 66.0)

	dog = DogPlayer.new()
	var saved: Dictionary = GameState.state.player_position
	var saved_position := Vector2(float(saved.get("x", 430.0)), float(saved.get("y", 405.0)))
	if saved_position.x < 20.0 or saved_position.x > 1132.0 or saved_position.y < 195.0 or saved_position.y > 610.0:
		saved_position = Vector2(430, 405)
	for obstacle in walk_obstacles:
		if obstacle.grow(18.0).has_point(saved_position):
			saved_position = Vector2(430, 405)
			break
	dog.position = saved_position
	dog.movement_bounds = Rect2(20, 195, 1112, 415)
	dog.collision_mask = 3
	dog.z_index = 5
	add_child(dog)

	_build_desk_chair()
	owner_npc = OwnerNPC.new()
	owner_npc.position = OwnerNPC.DESK
	owner_npc.setup(dog)
	owner_npc.activity_changed.connect(_on_owner_activity_changed)
	add_child(owner_npc)
	cage_bird = CageBird.new()
	cage_bird.position = Vector2(500, 575)
	cage_bird.setup(dog)
	cage_bird.z_index = int(cage_bird.position.y)
	add_child(cage_bird)

func _build_desk_chair() -> void:
	var chair_path := ContentDB.ui_asset("desk_chair_empty")
	if chair_path.is_empty() or not ResourceLoader.exists(chair_path):
		return
	desk_chair = Sprite2D.new()
	desk_chair.name = "DeskChair"
	desk_chair.texture = load(chair_path)
	desk_chair.position = OwnerNPC.DESK + OwnerNPC.DESK_VISUAL_OFFSET
	desk_chair.scale = Vector2(0.12, 0.12)
	desk_chair.z_index = int(OwnerNPC.DESK.y)
	desk_chair.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(desk_chair)

func _on_owner_activity_changed(activity: String) -> void:
	if is_instance_valid(desk_chair):
		desk_chair.visible = activity != "desk"

func _add_obstacle(rect: Rect2, collision_layer := 1) -> void:
	walk_obstacles.append(rect)
	var body := StaticBody2D.new()
	body.collision_layer = collision_layer
	body.position = rect.get_center()
	var collision := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = rect.size
	collision.shape = shape
	body.add_child(collision)
	add_child(body)

func _spawn_object(id_value: String, label_value: String, kind_value: String, pos: Vector2, radius := 68.0) -> void:
	var object := Interactable.new()
	object.position = pos
	add_child(object)
	var highlight := Vector2(0, -28)
	if id_value.begins_with("book_") or id_value.begins_with("shelf_"):
		highlight = Vector2(0, -92)
	elif id_value.begins_with("photo_"):
		highlight = Vector2(0, 44)
	object.setup(id_value, label_value, kind_value, Vector2.ZERO, Color.TRANSPARENT, radius, highlight)

func _build_ui() -> void:
	canvas = CanvasLayer.new()
	add_child(canvas)

	nav_bar = HBoxContainer.new()
	nav_bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	nav_bar.position = Vector2(-302, 18)
	nav_bar.size = Vector2(282, 58)
	nav_bar.add_theme_constant_override("separation", 10)
	canvas.add_child(nav_bar)
	for entry in [
		["图鉴", "icon_catalog", show_catalog],
		["好感度", "icon_affinity", show_affinity],
		["商城", "icon_shop", show_shop],
		["成就", "icon_achievements", show_achievements]
	]:
		var button := Button.new()
		button.tooltip_text = entry[0]
		button.custom_minimum_size = Vector2(60, 58)
		button.expand_icon = true
		var icon_path := ContentDB.ui_asset(entry[1])
		if not icon_path.is_empty() and ResourceLoader.exists(icon_path):
			button.icon = load(icon_path)
		else:
			button.text = entry[0]
		_style_nav_button(button)
		button.pressed.connect(entry[2])
		nav_bar.add_child(button)

	interaction_panel = PanelContainer.new()
	interaction_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	interaction_panel.size = Vector2(28, 32)
	interaction_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	interaction_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	interaction_panel.rotation = -0.06
	interaction_panel.visible = false
	canvas.add_child(interaction_panel)
	interaction_text = Label.new()
	interaction_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	interaction_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	interaction_text.add_theme_font_size_override("font_size", 23)
	interaction_text.add_theme_color_override("font_color", Color("fff8e8"))
	interaction_text.add_theme_color_override("font_shadow_color", Color("5a3d2d"))
	interaction_text.add_theme_constant_override("shadow_offset_x", 2)
	interaction_text.add_theme_constant_override("shadow_offset_y", 2)
	interaction_panel.add_child(interaction_text)
	interaction_glow = Node2D.new()
	interaction_glow.visible = false
	interaction_glow.z_index = 900
	add_child(interaction_glow)
	for points in [
		PackedVector2Array([Vector2(0, -7), Vector2(4, 0), Vector2(0, 7), Vector2(-4, 0)]),
		PackedVector2Array([Vector2(8, -3), Vector2(10, 0), Vector2(8, 3), Vector2(6, 0)])
	]:
		var sparkle := Polygon2D.new()
		sparkle.polygon = points
		sparkle.color = Color("fff2bf")
		interaction_glow.add_child(sparkle)

	modal_overlay = ColorRect.new()
	modal_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal_overlay.color = Color(0.04, 0.055, 0.075, 0.54)
	modal_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	modal_overlay.visible = false
	canvas.add_child(modal_overlay)

	modal = PanelContainer.new()
	modal.add_theme_stylebox_override("panel", _style_box(PAPER, DARK_OAK, 4, 10, BRASS))
	modal_overlay.add_child(modal)
	modal_margin = MarginContainer.new()
	modal_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal.add_child(modal_margin)
	var root_box := VBoxContainer.new()
	root_box.add_theme_constant_override("separation", 12)
	modal_margin.add_child(root_box)
	modal_header = HBoxContainer.new()
	modal_header.custom_minimum_size = Vector2(0, 48)
	modal_header.add_theme_constant_override("separation", 12)
	root_box.add_child(modal_header)
	modal_title = Label.new()
	modal_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modal_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	modal_title.add_theme_font_size_override("font_size", 27)
	modal_title.add_theme_color_override("font_color", BURGUNDY)
	modal_header.add_child(modal_title)
	modal_close = Button.new()
	modal_close.icon = _pixel_close_icon()
	modal_close.tooltip_text = "关闭"
	modal_close.custom_minimum_size = Vector2(44, 44)
	modal_close.focus_mode = Control.FOCUS_NONE
	_style_pixel_close(modal_close)
	modal_close.pressed.connect(close_modal)
	modal_header.add_child(modal_close)
	modal_scroll = ScrollContainer.new()
	modal_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	modal_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# Keep the layout clipped to the designed panel size without ever drawing an
	# outer scrollbar. Panels that truly need history/grid scrolling own their
	# dedicated inner ScrollContainer.
	modal_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	root_box.add_child(modal_scroll)
	modal_body = VBoxContainer.new()
	modal_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modal_body.add_theme_constant_override("separation", 10)
	modal_scroll.add_child(modal_body)

	toast_panel = PanelContainer.new()
	toast_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	toast_panel.position = Vector2(356, 18)
	toast_panel.size = Vector2(520, 48)
	toast_panel.add_theme_stylebox_override("panel", _style_box(Color(0.18, 0.25, 0.31, 0.94), BRASS, 2, 8))
	toast_panel.visible = false
	canvas.add_child(toast_panel)
	toast_label = Label.new()
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	toast_label.add_theme_font_size_override("font_size", 18)
	toast_label.add_theme_color_override("font_color", CREAM)
	toast_panel.add_child(toast_label)

func _process(_delta: float) -> void:
	if modal_overlay == null or interaction_panel == null or dog == null:
		return
	if modal_overlay.visible:
		current_target = null
		interaction_panel.visible = false
		interaction_glow.visible = false
	else:
		current_target = _nearest_target()
		interaction_panel.visible = current_target != null
		interaction_glow.visible = current_target != null
		if current_target:
			interaction_text.text = "F"
			interaction_glow.position = current_target.position + current_target.highlight_offset
			interaction_glow.scale = Vector2.ONE * (1.0 + sin(Time.get_ticks_msec() * 0.006) * 0.12)
			interaction_panel.position = Vector2(
				clampf(dog.position.x - 13.0, 8.0, VIEW_SIZE.x - 36.0),
				clampf(dog.position.y - 55.0, 82.0, VIEW_SIZE.y - 42.0)
			)
	dog.z_index = int(dog.position.y)
	if is_instance_valid(owner_npc):
		owner_npc.z_index = int(owner_npc.position.y)
	if Input.is_action_just_pressed("interact") and not modal_overlay.visible and current_target:
		_interact(current_target)
	if Input.is_action_just_pressed("ui_cancel") and modal_overlay.visible:
		close_modal()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_instance_valid(dog):
		GameState.state.player_position = {"x": dog.position.x, "y": dog.position.y}
		GameState.save_game()

func _nearest_target() -> Node2D:
	var nearest: Node2D
	var best := INF
	for node in get_tree().get_nodes_in_group("interactable"):
		var distance := dog.global_position.distance_to(node.global_position)
		if distance <= float(node.interaction_radius) and distance < best:
			best = distance
			nearest = node
	return nearest

func _interact(target: Node2D) -> void:
	if target.kind == "owner":
		show_owner_menu()
		return
	var item := ContentDB.find("collections", target.item_id)
	if item.is_empty():
		return
	var first := GameState.discover(target.item_id)
	if str(item.id).begins_with("book_"):
		show_book(item, first)
		return
	_open_modal(item.get("name", target.display_name), "detail")
	_add_item_visual(item, Vector2(580, 300))
	_add_text(item.get("description", "它似乎藏着一段故事。"), 18, HORIZONTAL_ALIGNMENT_CENTER)

func show_book(item: Dictionary, first := false) -> void:
	_open_modal("", "book")
	var book_canvas := Control.new()
	book_canvas.custom_minimum_size = Vector2(920, 520)
	modal_body.add_child(book_canvas)
	var background := TextureRect.new()
	background.position = Vector2(55, 8)
	background.size = Vector2(810, 500)
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	background.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var book_path := ContentDB.ui_asset("open_book")
	if ResourceLoader.exists(book_path):
		background.texture = load(book_path)
	book_canvas.add_child(background)
	var book_close := Button.new()
	book_close.icon = _pixel_close_icon()
	book_close.position = Vector2(876, 4)
	book_close.size = Vector2(44, 44)
	book_close.focus_mode = Control.FOCUS_NONE
	book_close.tooltip_text = "关闭"
	_style_pixel_close(book_close)
	book_close.pressed.connect(close_modal)
	book_canvas.add_child(book_close)
	var left_page := VBoxContainer.new()
	left_page.position = Vector2(150, 68)
	left_page.size = Vector2(275, 320)
	left_page.alignment = BoxContainer.ALIGNMENT_CENTER
	left_page.add_theme_constant_override("separation", 8)
	book_canvas.add_child(left_page)
	var volume_mark := _book_volume_mark(str(item.get("id", "")))
	_add_book_cover(left_page, item, Vector2(220, 194))
	var book_title := _book_display_title(str(item.get("name", "")), volume_mark)
	_add_label_to(left_page, book_title, 19, HORIZONTAL_ALIGNMENT_CENTER)
	var right_page := VBoxContainer.new()
	right_page.position = Vector2(505, 80)
	right_page.size = Vector2(270, 310)
	book_canvas.add_child(right_page)
	var quote := _add_label_to(right_page, str(item.get("description", "")), 17, HORIZONTAL_ALIGNMENT_LEFT)
	quote.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	quote.size_flags_vertical = Control.SIZE_EXPAND_FILL
	quote.add_theme_color_override("font_color", Color("4a382e"))

func show_owner_menu() -> void:
	_open_modal("主人", "owner")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	modal_body.add_child(row)
	var portrait_frame := PanelContainer.new()
	portrait_frame.custom_minimum_size = Vector2(300, 245)
	portrait_frame.clip_contents = true
	portrait_frame.add_theme_stylebox_override("panel", _style_box(CREAM, Color("cbb28b"), 2, 7))
	row.add_child(portrait_frame)
	var portrait := TextureRect.new()
	var portrait_path := ContentDB.ui_asset("owner_portrait")
	if not portrait_path.is_empty() and ResourceLoader.exists(portrait_path):
		portrait.texture = load(portrait_path)
	elif is_instance_valid(owner_npc):
		portrait.texture = owner_npc.portrait_texture()
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	portrait_frame.add_child(portrait)
	var menu := VBoxContainer.new()
	menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu.add_theme_constant_override("separation", 12)
	row.add_child(menu)
	var owner_description: String = owner_npc.menu_description() if is_instance_valid(owner_npc) else "主人正在办公桌前。"
	_add_label_to(menu, owner_description + "你想做什么？", 19)
	_add_button_to(menu, "微信记录导入", show_wechat_import)
	_add_button_to(menu, "和主人对话", show_chat)
	_add_button_to(menu, "送出礼物", show_gifts)
	_add_button_to(menu, "打飞机", start_shooter)

func show_chat() -> void:
	var full_history: Array = GameState.state.get("chat_history", [])
	var opening: String = owner_npc.dialogue_opening() if is_instance_valid(owner_npc) else "下午阳光正好，要和他聊点什么吗"
	var speaker_text := "主人（%s）" % opening if full_history.is_empty() else "主人"
	_open_modal(speaker_text, "dialogue")
	modal_title.add_theme_color_override("font_color", Color("8f5964"))
	modal_title.add_theme_font_size_override("font_size", 18)
	var history_scroll := ScrollContainer.new()
	history_scroll.custom_minimum_size = Vector2(0, 235)
	history_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	history_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	modal_body.add_child(history_scroll)
	var history_box := VBoxContainer.new()
	history_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	history_box.add_theme_constant_override("separation", 7)
	history_scroll.add_child(history_box)
	var history: Array = full_history.slice(maxi(0, full_history.size() - 10))
	if not history.is_empty():
		for exchange in history:
			var player_line := _add_label_to(history_box, "小狗：%s" % str(exchange.get("player", "")), 16)
			player_line.add_theme_color_override("font_color", Color("566f8a"))
			var owner_line := _add_label_to(history_box, "主人：%s" % str(exchange.get("owner", "")), 17)
			owner_line.add_theme_color_override("font_color", Color("4a4039"))
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 12)
	modal_body.add_child(bottom)
	_add_texture_to(bottom, _dog_avatar_texture(), Vector2(68, 68))
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.add_child(content)
	var input_row := HBoxContainer.new()
	input_row.add_theme_constant_override("separation", 8)
	input_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	content.add_child(input_row)
	var input := LineEdit.new()
	input.placeholder_text = "说点什么……"
	input.text = pending_text
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input.custom_minimum_size = Vector2(0, 46)
	input.add_theme_font_size_override("font_size", 18)
	input.add_theme_color_override("font_color", Color("544b45"))
	input.add_theme_color_override("font_placeholder_color", Color("8b8179"))
	input.add_theme_color_override("caret_color", DARK_OAK)
	input.add_theme_stylebox_override("normal", _style_box(CREAM, OAK, 2, 7))
	input_row.add_child(input)
	var send := Button.new()
	send.text = "发送"
	send.custom_minimum_size = Vector2(118, 46)
	_style_action_button(send, NAVY, NAVY_HOVER)
	send.pressed.connect(func(): _send_chat(input, send))
	input_row.add_child(send)
	input.grab_focus()
	_scroll_to_bottom.call_deferred(history_scroll)

func _scroll_to_bottom(scroll: ScrollContainer) -> void:
	scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)

func _send_chat(input: LineEdit, send: Button) -> void:
	var text_value := input.text.strip_edges()
	if text_value.is_empty():
		return
	if text_value != pending_text or pending_request_id.is_empty():
		pending_request_id = "%d-%d" % [Time.get_unix_time_from_system(), randi()]
	pending_text = text_value
	send.disabled = true
	send.text = "主人正在回复…"
	_request_pending_chat()

func _request_pending_chat() -> void:
	if pending_text.is_empty() or pending_request_id.is_empty():
		return
	var payload := {
		"request_id": pending_request_id,
		"session_id": "local-player",
		"player_text": pending_text,
		"affinity": GameState.total_affinity(),
		"current_date": Time.get_date_string_from_system()
	}
	var headers := PackedStringArray(["Content-Type: application/json"])
	var url := str(ContentDB.setting("api_base_url", "http://127.0.0.1:8000")) + "/v1/chat"
	var error := http.request(url, headers, HTTPClient.METHOD_POST, JSON.stringify(payload))
	if error != OK:
		_start_backend_and_retry()

func _on_chat_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if response_code != 200:
		if response_code == 0:
			_start_backend_and_retry()
		else:
			var detail := body.get_string_from_utf8()
			_show_chat_error("对话服务返回错误（HTTP %d，连接状态 %d）：%s" % [response_code, result, detail])
		return
	var parsed = JSON.parse_string(body.get_string_from_utf8())
	if not parsed is Dictionary or not parsed.has("reply"):
		_show_chat_error("服务返回了无法识别的数据。")
		return
	_finish_chat_reply(str(parsed.reply))

func _finish_chat_reply(owner_text: String) -> void:
	var gained := GameState.apply_dialogue_success(pending_request_id)
	GameState.record_chat(pending_text, owner_text)
	pending_text = ""
	pending_request_id = ""
	show_chat()
	if gained:
		_show_owner_heart(5)
func _start_backend_and_retry() -> void:
	if backend_starting:
		return
	backend_starting = true
	var backend_dir := ProjectSettings.globalize_path("res://../backend")
	var python_path := backend_dir.path_join(".venv").path_join("Scripts").path_join("python.exe")
	if not FileAccess.file_exists(python_path):
		backend_starting = false
		_show_chat_error("本地对话环境不存在，请先运行 start_game.cmd 完成初始化。")
		return
	owned_backend_pid = OS.create_process(
		python_path,
		PackedStringArray(["-m", "uvicorn", "app.main:app", "--app-dir", backend_dir, "--host", "127.0.0.1", "--port", "8000"]),
		false
	)
	if owned_backend_pid <= 0:
		backend_starting = false
		_show_chat_error("本地对话服务启动失败。")
		return
	var health_url := str(ContentDB.setting("api_base_url", "http://127.0.0.1:8000")) + "/health"
	for _attempt in range(30):
		await get_tree().create_timer(0.5).timeout
		var probe := HTTPRequest.new()
		probe.timeout = 2.0
		add_child(probe)
		var start_error := probe.request(health_url)
		if start_error == OK:
			var completed: Array = await probe.request_completed
			var response_code := int(completed[1])
			var response_body: PackedByteArray = completed[3]
			probe.queue_free()
			if response_code == 200:
				var health = JSON.parse_string(response_body.get_string_from_utf8())
				if health is Dictionary and str(health.get("backend_version", "")) == EXPECTED_BACKEND_VERSION:
					backend_starting = false
					_request_pending_chat()
					return
		else:
			probe.queue_free()
	backend_starting = false
	_show_chat_error("本地对话服务未能启动，或端口 8000 被旧版本服务占用。")

func _show_chat_error(message: String) -> void:
	_open_modal("对话暂时没有送达", "dialogue")
	_add_text(message, 18, HORIZONTAL_ALIGNMENT_CENTER)
	_add_text("刚才的话还留在输入框里，可以稍后再试。", 16, HORIZONTAL_ALIGNMENT_CENTER)
	_add_button_to(modal_body, "重试", show_chat)

func _show_owner_heart(amount: int) -> void:
	var heart := Label.new()
	heart.text = "♥ +%d" % amount
	heart.position = Vector2(244, 218)
	heart.add_theme_font_size_override("font_size", 28)
	heart.add_theme_color_override("font_color", Color("ef6e78"))
	heart.add_theme_color_override("font_shadow_color", Color(0.18, 0.12, 0.10, 0.8))
	heart.add_theme_constant_override("shadow_offset_x", 2)
	heart.add_theme_constant_override("shadow_offset_y", 2)
	canvas.add_child(heart)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(heart, "position:y", heart.position.y - 42.0, 1.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(heart, "modulate:a", 0.0, 1.15).set_delay(0.2)
	tween.chain().tween_callback(heart.queue_free)

func show_gifts() -> void:
	_open_modal("送礼", "gift")
	_add_text("选择一件礼物送给主人。礼物会从库存中扣除。", 17, HORIZONTAL_ALIGNMENT_CENTER)
	var gifts_with_stock: Array = []
	for gift in ContentDB.list("gifts"):
		if int(GameState.state.inventory.get(gift.id, 0)) > 0:
			gifts_with_stock.append(gift)
	if gifts_with_stock.is_empty():
		var empty := _make_card(modal_body, Vector2(0, 220))
		_add_label_to(empty, "背包里还没有礼物。", 21, HORIZONTAL_ALIGNMENT_CENTER)
		_add_label_to(empty, "可以先去商城开启宝箱。", 17, HORIZONTAL_ALIGNMENT_CENTER)
		_add_button_to(empty, "前往商城", show_shop)
		return
	var gift_scroll := ScrollContainer.new()
	gift_scroll.name = "GiftScroll"
	gift_scroll.custom_minimum_size = Vector2(0, 350)
	gift_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gift_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gift_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	gift_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	modal_body.add_child(gift_scroll)
	var row := GridContainer.new()
	row.name = "GiftGrid"
	row.columns = 3
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("h_separation", 12)
	row.add_theme_constant_override("v_separation", 12)
	gift_scroll.add_child(row)
	for gift in gifts_with_stock:
		var rarity := str(gift.get("rarity", "white"))
		var card := _make_card(row, Vector2(190, 300))
		var card_panel: PanelContainer = card.get_parent().get_parent()
		card_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card_panel.size_flags_stretch_ratio = 1.0
		_apply_rarity_card(card, rarity)
		_add_image_to(card, str(gift.get("image", "")), Vector2(150, 145))
		_add_rarity_badge(card, rarity)
		var gift_name := _add_label_to(card, str(gift.name), 18, HORIZONTAL_ALIGNMENT_CENTER)
		gift_name.add_theme_color_override("font_color", _rarity_visual(rarity).ink)
		_add_label_to(card, "持有 ×%d" % int(GameState.state.inventory.get(gift.id, 0)), 15, HORIZONTAL_ALIGNMENT_CENTER)
		_add_button_to(card, "送出", func(id = str(gift.id)): _give_gift(id))
	var remainder := gifts_with_stock.size() % 3
	if remainder > 0:
		for index in 3 - remainder:
			var spacer := Control.new()
			spacer.custom_minimum_size = Vector2(190, 0)
			spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			spacer.size_flags_stretch_ratio = 1.0
			row.add_child(spacer)

func _give_gift(gift_id: String) -> void:
	var result := GameState.give_gift(gift_id)
	_open_modal("送礼结果", "detail")
	var gift := ContentDB.find("gifts", gift_id)
	if result.get("ok", false):
		var rarity := str(gift.get("rarity", "white"))
		var visual := _add_item_visual(gift, Vector2(420, 245))
		_add_rarity_badge(modal_body, rarity)
		_reveal_rarity(visual, rarity)
		_play_rarity_chime(rarity)
		var result_name := _add_text("你送出了「%s」" % result.name, 21, HORIZONTAL_ALIGNMENT_CENTER)
		result_name.add_theme_color_override("font_color", _rarity_visual(rarity).ink)
		_add_status_chip("主人开心地收下了礼物")
		_show_owner_heart(int(result.gain))
	else:
		_add_text(str(result.get("message", "无法送出礼物。")), 18, HORIZONTAL_ALIGNMENT_CENTER)
	_add_button_to(modal_body, "返回礼物列表", show_gifts)

func show_shop() -> void:
	_open_modal("商城", "shop")
	var balance := HBoxContainer.new()
	balance.alignment = BoxContainer.ALIGNMENT_CENTER
	modal_body.add_child(balance)
	_add_status_chip("狗狗币  %d" % int(GameState.state.coins), balance)
	_add_text("每次开启会获得一件礼物；首次获得时会同步解锁图鉴。", 16, HORIZONTAL_ALIGNMENT_CENTER)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	modal_body.add_child(row)
	for chest in ContentDB.list("chests"):
		var card := _make_card(row, Vector2(240, 315))
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_add_image_to(card, str(chest.get("image", "")), Vector2(190, 150))
		_add_label_to(card, str(chest.name), 21, HORIZONTAL_ALIGNMENT_CENTER)
		_add_label_to(card, "%d 狗狗币" % int(chest.price), 17, HORIZONTAL_ALIGNMENT_CENTER)
		var buy := _add_button_to(card, "购买并开启", func(id = str(chest.id)): _open_chest(id))
		buy.disabled = int(GameState.state.coins) < int(chest.price)
		if buy.disabled:
			buy.tooltip_text = "狗狗币不足"

func _open_chest(chest_id: String) -> void:
	var result := GameState.open_chest(chest_id)
	_open_modal("开箱结果", "detail")
	if result.get("ok", false):
		var rarity := str(result.gift.get("rarity", "white"))
		var chest := ContentDB.find("chests", chest_id)
		var reveal_nodes: Array[Control] = []
		var stage := _make_chest_reveal_stage(str(chest.get("image", "")), str(result.gift.get("image", "")), rarity)
		reveal_nodes.append(_add_rarity_badge(modal_body, rarity))
		reveal_nodes.append(_add_chest_result_title(str(result.gift.name), rarity))
		reveal_nodes.append(_add_text(str(result.gift.description), 17, HORIZONTAL_ALIGNMENT_CENTER))
		var back := _add_button_to(modal_body, "返回商城", show_shop)
		reveal_nodes.append(back)
		for node in reveal_nodes:
			node.modulate.a = 0.0
		_animate_chest_reveal(stage, reveal_nodes, rarity)
	else:
		_add_text(str(result.get("message", "宝箱没有打开。")), 19, HORIZONTAL_ALIGNMENT_CENTER)
		_add_button_to(modal_body, "返回商城", show_shop)

func _make_chest_reveal_stage(chest_path: String, gift_path: String, rarity: String) -> Control:
	var stage := Control.new()
	stage.name = "ChestRevealStage"
	stage.custom_minimum_size = Vector2(0, 270)
	stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modal_body.add_child(stage)
	var spec := _rarity_visual(rarity)
	var rays := Node2D.new()
	rays.name = "RarityRays"
	rays.modulate.a = 0.0
	for index in 12:
		var angle := TAU * float(index) / 12.0
		var line := Line2D.new()
		line.width = float(spec.width)
		line.default_color = spec.edge
		line.points = PackedVector2Array([Vector2.from_angle(angle) * 78.0, Vector2.from_angle(angle) * 103.0])
		rays.add_child(line)
	stage.add_child(rays)
	stage.resized.connect(func(): rays.position = stage.size * 0.5)
	rays.position = stage.size * 0.5
	var chest_visual := _make_reveal_texture(stage, chest_path, Vector2(300, 240))
	chest_visual.name = "OpeningChest"
	var gift_visual := _make_gift_rarity_frame(stage, gift_path, rarity)
	gift_visual.modulate.a = 0.0
	gift_visual.scale = Vector2(0.78, 0.78)
	stage.set_meta("chest", chest_visual)
	stage.set_meta("gift", gift_visual)
	stage.set_meta("rays", rays)
	return stage

func _make_reveal_texture(parent: Control, path: String, visual_size: Vector2) -> TextureRect:
	var visual := TextureRect.new()
	if ResourceLoader.exists(path):
		var base_texture: Texture2D = load(path)
		var used_rect := base_texture.get_image().get_used_rect()
		if used_rect.size.x > 0 and used_rect.size.y > 0:
			var trimmed := AtlasTexture.new()
			trimmed.atlas = base_texture
			trimmed.region = used_rect
			visual.texture = trimmed
		else:
			visual.texture = base_texture
	parent.add_child(visual)
	visual.size = visual_size
	visual.anchor_left = 0.5
	visual.anchor_top = 0.5
	visual.anchor_right = 0.5
	visual.anchor_bottom = 0.5
	visual.offset_left = -visual_size.x * 0.5
	visual.offset_top = -visual_size.y * 0.5
	visual.offset_right = visual_size.x * 0.5
	visual.offset_bottom = visual_size.y * 0.5
	visual.pivot_offset = visual_size * 0.5
	visual.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	visual.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	visual.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	visual.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return visual

func _make_gift_rarity_frame(parent: Control, path: String, rarity: String) -> Control:
	var holder := Control.new()
	holder.name = "GiftRarityFrame"
	var frame_size := Vector2(400, 260)
	parent.add_child(holder)
	holder.anchor_left = 0.5
	holder.anchor_top = 0.5
	holder.anchor_right = 0.5
	holder.anchor_bottom = 0.5
	holder.offset_left = -frame_size.x * 0.5
	holder.offset_top = -frame_size.y * 0.5
	holder.offset_right = frame_size.x * 0.5
	holder.offset_bottom = frame_size.y * 0.5
	holder.pivot_offset = frame_size * 0.5
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gift_visual := _make_reveal_texture(holder, path, Vector2(380, 245))
	gift_visual.name = "RevealedGift"
	return holder

func _add_chest_result_title(gift_name: String, rarity: String) -> Control:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for part in ["获得「", gift_name, "」！"]:
		var label := Label.new()
		label.text = part
		label.add_theme_font_size_override("font_size", 22)
		label.add_theme_color_override("font_color", _rarity_visual(rarity).ink if part == gift_name else INK)
		row.add_child(label)
	modal_body.add_child(row)
	return row

func _animate_chest_reveal(stage: Control, reveal_nodes: Array[Control], rarity: String) -> void:
	var spec := _rarity_visual(rarity)
	var chest: Control = stage.get_meta("chest")
	var gift: Control = stage.get_meta("gift")
	var rays: Node2D = stage.get_meta("rays")
	var tween := create_tween()
	tween.tween_interval(0.35)
	var shakes: int = 5 + int(spec.tones)
	for index in shakes:
		tween.tween_property(chest, "rotation", -0.042 if index % 2 == 0 else 0.042, 0.13).set_trans(Tween.TRANS_SINE)
	tween.tween_property(chest, "rotation", 0.0, 0.10)
	tween.tween_property(chest, "scale", Vector2(1.08, 1.08), 0.25).set_trans(Tween.TRANS_BACK)
	tween.parallel().tween_property(rays, "modulate:a", 0.72, 0.25)
	tween.tween_interval(0.55 + float(spec.tones) * 0.12)
	tween.tween_property(chest, "modulate:a", 0.0, 0.30)
	tween.parallel().tween_property(chest, "scale", Vector2(0.72, 0.72), 0.30)
	tween.tween_callback(func(): chest.visible = false)
	tween.tween_callback(_play_rarity_chime.bind(rarity))
	var reveal_duration: float = maxf(0.48, float(spec.duration) * 1.8)
	tween.tween_property(gift, "modulate:a", 1.0, reveal_duration * 0.72)
	tween.parallel().tween_property(gift, "scale", Vector2.ONE, reveal_duration).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(rays, "rotation", 0.22, reveal_duration)
	tween.tween_property(rays, "modulate:a", 0.0, 0.36)
	for node in reveal_nodes:
		tween.parallel().tween_property(node, "modulate:a", 1.0, 0.30)

func show_affinity() -> void:
	_open_modal("好感度", "affinity")
	_add_label_to(modal_body, "总好感度  %d / 100" % GameState.total_affinity(), 21, HORIZONTAL_ALIGNMENT_CENTER)
	_add_progress(modal_body, GameState.total_affinity(), 100, BURGUNDY, Vector2(0, 28))
	var milestones := HBoxContainer.new()
	milestones.alignment = BoxContainer.ALIGNMENT_CENTER
	milestones.add_theme_constant_override("separation", 62)
	modal_body.add_child(milestones)
	for value in [20, 40, 60, 80, 100]:
		_add_label_to(milestones, str(value), 14, HORIZONTAL_ALIGNMENT_CENTER)
	var sources := HBoxContainer.new()
	sources.add_theme_constant_override("separation", 14)
	modal_body.add_child(sources)
	var dialogue_card := _make_card(sources, Vector2(0, 88))
	dialogue_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add_label_to(dialogue_card, "对话  %d / 50" % int(GameState.state.dialogue_affinity), 16)
	_add_progress(dialogue_card, int(GameState.state.dialogue_affinity), 50, Color("557ca3"), Vector2(0, 18))
	var gift_card := _make_card(sources, Vector2(0, 88))
	gift_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add_label_to(gift_card, "送礼  %d / 50" % int(GameState.state.gift_affinity), 16)
	_add_progress(gift_card, int(GameState.state.gift_affinity), 50, SAGE, Vector2(0, 18))
	var cg_row := HBoxContainer.new()
	cg_row.add_theme_constant_override("separation", 8)
	modal_body.add_child(cg_row)
	for cg in ContentDB.list("cgs"):
		var card := _make_card(cg_row, Vector2(150, 165))
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var unlocked: bool = cg.id in GameState.state.cg_unlocked
		var image_path := str(cg.image) if unlocked else ContentDB.ui_asset("cg_locked")
		var visual := _add_image_to(card, image_path, Vector2(132, 86))
		if not unlocked:
			visual.modulate = Color(0.38, 0.38, 0.38, 0.9)
		_add_label_to(card, str(cg.name) if unlocked else "？？？", 15, HORIZONTAL_ALIGNMENT_CENTER)
		_add_label_to(card, "已解锁" if unlocked else "%d 点解锁" % int(cg.threshold), 13, HORIZONTAL_ALIGNMENT_CENTER)

func show_catalog(category: String = "scene", selected_id: String = "") -> void:
	_open_modal("图鉴", "catalog")
	var items: Array = []
	for item in ContentDB.list("collections"):
		if str(item.category) == category:
			items.append(item)
	if selected_id.is_empty():
		for item in items:
			if item.id in GameState.state.collection_unlocked:
				selected_id = str(item.id)
				break
	var layout := HBoxContainer.new()
	layout.add_theme_constant_override("separation", 14)
	modal_body.add_child(layout)
	var tabs := VBoxContainer.new()
	tabs.custom_minimum_size = Vector2(116, 0)
	tabs.add_theme_constant_override("separation", 10)
	layout.add_child(tabs)
	var scene_tab := _add_button_to(tabs, "场景图鉴", func(): show_catalog("scene"))
	var mystery_tab := _add_button_to(tabs, "神秘物品", func(): show_catalog("mystery"))
	scene_tab.disabled = category == "scene"
	mystery_tab.disabled = category == "mystery"
	if scene_tab.disabled:
		_style_active_tab(scene_tab)
	if mystery_tab.disabled:
		_style_active_tab(mystery_tab)
	var grid_scroll := ScrollContainer.new()
	grid_scroll.custom_minimum_size = Vector2(530, 390)
	grid_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	layout.add_child(grid_scroll)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid_scroll.add_child(grid)
	for item in items:
		_add_catalog_entry(item, grid, category)
	var detail := _make_card(layout, Vector2(238, 390))
	if selected_id.is_empty():
		_add_label_to(detail, "选择一个已解锁的收藏品", 17, HORIZONTAL_ALIGNMENT_CENTER)
	else:
		var selected := ContentDB.find("collections", selected_id)
		_add_image_to(detail, str(selected.get("image", "")), Vector2(220, 220))
		_add_label_to(detail, str(selected.name), 19, HORIZONTAL_ALIGNMENT_CENTER)
		_add_label_to(detail, str(selected.description), 15, HORIZONTAL_ALIGNMENT_CENTER)

func _add_catalog_entry(item: Dictionary, parent: Container, category: String) -> void:
	var card := _make_card(parent, Vector2(122, 145))
	var unlocked: bool = item.id in GameState.state.collection_unlocked
	var visual := _add_image_to(card, str(item.get("image", "")), Vector2(104, 92))
	if unlocked:
		var open_button := _add_button_to(card, str(item.name), func(id = str(item.id)): show_catalog(category, id), true)
		open_button.clip_text = true
		open_button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	else:
		visual.modulate = Color(0.16, 0.16, 0.17, 0.88)
		_add_label_to(card, "？？？", 15, HORIZONTAL_ALIGNMENT_CENTER)

func show_achievements() -> void:
	_open_modal("成就", "achievements")
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	modal_body.add_child(row)
	for achievement in ContentDB.list("achievements"):
		var unlocked: bool = achievement.id in GameState.state.achievements
		var card := _make_card(row, Vector2(238, 330))
		var visual := _add_image_to(card, str(achievement.get("image", "")), Vector2(188, 188))
		if not unlocked:
			visual.modulate = Color(0.18, 0.18, 0.19, 0.82)
		_add_label_to(card, str(achievement.name) if unlocked else "？？？", 20, HORIZONTAL_ALIGNMENT_CENTER)
		_add_label_to(card, str(achievement.description) if unlocked else "尚未解锁", 15, HORIZONTAL_ALIGNMENT_CENTER)
		_add_status_chip("已完成" if unlocked else "未解锁", card, unlocked)

func start_shooter() -> void:
	GameState.state.player_position = {"x": dog.position.x, "y": dog.position.y}
	GameState.save_game()
	get_tree().change_scene_to_file("res://scenes/shooter.tscn")

func _open_modal(title: String, kind := "detail") -> void:
	current_modal_kind = kind
	_clear_children(modal_body)
	modal_body.custom_minimum_size = Vector2.ZERO
	modal.reset_size()
	_set_modal_layout(kind)
	modal_title.text = title
	modal_overlay.visible = true
	interaction_panel.visible = false
	dog.controls_enabled = false
	if is_instance_valid(owner_npc):
		owner_npc.world_paused = true

func _set_modal_layout(kind: String) -> void:
	var target := _modal_target_size(kind)
	var compact_header := kind in ["dialogue", "return_gift", "book"]
	modal_close.visible = kind != "book"
	# Keep the empty expanding title slot so the compact close control stays in
	# the top-right corner without showing a functional heading.
	modal_title.visible = true
	modal_title.add_theme_font_size_override("font_size", 23 if kind == "detail" else 27)
	modal_header.custom_minimum_size = Vector2(0, 44 if kind in ["dialogue", "return_gift"] else (26 if compact_header else 44))
	if kind == "book":
		modal.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	else:
		var dialogue_style := kind in ["dialogue", "return_gift"]
		modal.add_theme_stylebox_override("panel", _style_box(Color("fff9eb") if dialogue_style else PAPER, Color("536477") if dialogue_style else DARK_OAK, 2 if dialogue_style else 3, 4 if dialogue_style else 7))
	modal.custom_minimum_size = Vector2.ZERO
	modal.size = target
	modal.custom_minimum_size = target
	modal.set_anchors_preset(Control.PRESET_TOP_LEFT, false)
	modal.position = Vector2((VIEW_SIZE.x - target.x) * 0.5, VIEW_SIZE.y - target.y - 2.0 if kind in ["dialogue", "return_gift"] else (VIEW_SIZE.y - target.y) * 0.5)
	var edge := 0 if kind == "book" else (22 if kind in ["dialogue", "return_gift"] else 24)
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		modal_margin.add_theme_constant_override(side, edge)
	if kind != "book":
		modal_margin.add_theme_constant_override("margin_top", 6)
		modal_margin.add_theme_constant_override("margin_right", 4)
	if kind in ["dialogue", "return_gift"]:
		modal_margin.add_theme_constant_override("margin_top", 6)
		modal_margin.add_theme_constant_override("margin_bottom", 14)
	_stabilize_modal_layout.call_deferred()

func _modal_target_size(kind: String) -> Vector2:
	var sizes := {
		"wechat": Vector2(980, 620),
		"dialogue": Vector2(1100, 410),
		"return_gift": Vector2(880, 330),
		"book": Vector2(940, 590),
		"cg": Vector2(900, 610),
		"owner": Vector2(860, 390),
		"gift": Vector2(900, 500),
		"shop": Vector2(880, 530),
		"catalog": Vector2(1050, 540),
		"affinity": Vector2(900, 510),
		"achievements": Vector2(850, 470),
		"detail": Vector2(720, 540)
	}
	var target: Vector2 = sizes.get(kind, sizes.detail)
	target.x = minf(target.x, VIEW_SIZE.x - 24.0)
	target.y = minf(target.y, VIEW_SIZE.y - 16.0)
	return target

func _on_window_resized() -> void:
	if modal_overlay and modal_overlay.visible:
		_set_modal_layout.call_deferred(current_modal_kind)

func _stabilize_modal_layout() -> void:
	if not modal_overlay or not modal_overlay.visible:
		return
	_set_modal_layout_without_defer(current_modal_kind)

func _set_modal_layout_without_defer(kind: String) -> void:
	var target := _modal_target_size(kind)
	modal.custom_minimum_size = Vector2.ZERO
	modal.size = target
	modal.custom_minimum_size = target
	modal.set_anchors_preset(Control.PRESET_TOP_LEFT, false)
	modal.position = Vector2((VIEW_SIZE.x - target.x) * 0.5, VIEW_SIZE.y - target.y - 2.0 if kind in ["dialogue", "return_gift"] else (VIEW_SIZE.y - target.y) * 0.5)

func close_modal() -> void:
	if modal_overlay:
		modal_overlay.visible = false
	if dog:
		dog.controls_enabled = true
	if is_instance_valid(owner_npc):
		owner_npc.world_paused = false
	if not unlock_queue.is_empty():
		_drain_unlock_queue.call_deferred()

func _refresh_hud() -> void:
	# Dynamic values are rebuilt whenever a panel is opened. Keeping the idle
	# HUD empty is intentional; only the nearby interaction prompt is shown.
	pass

func _on_unlocked(kind: String, item_id: String) -> void:
	if unlock_queue.any(func(entry): return str(entry.get("kind", "")) == kind and str(entry.get("id", "")) == item_id):
		return
	unlock_queue.append({"kind": kind, "id": item_id})
	if not unlock_drain_scheduled:
		unlock_drain_scheduled = true
		_drain_unlock_queue.call_deferred()

func _drain_unlock_queue() -> void:
	unlock_drain_scheduled = false
	if modal_overlay.visible:
		return
	while not unlock_queue.is_empty():
		var entry: Dictionary = unlock_queue.pop_front()
		_present_unlock(str(entry.get("kind", "")), str(entry.get("id", "")))
		if modal_overlay.visible:
			return

func _present_unlock(kind: String, item_id: String) -> void:
	if kind == "return_gift":
		show_return_gift_dialogue(item_id)
		return
	if kind == "collection":
		var legacy_item := ContentDB.find("collections", item_id)
		if str(legacy_item.get("category", "")) == "mystery":
			GameState.consume_unlock(kind, item_id)
			show_return_gift_dialogue(item_id)
			return
	GameState.consume_unlock(kind, item_id)
	if kind == "achievement":
		_show_achievement_toast(item_id)
		return
	if kind == "cg":
		show_cg_unlock(item_id)
		return
	var source_key := "collections" if kind == "collection" else "cgs"
	var item := ContentDB.find(source_key, item_id)
	var display_name := str(item.get("name", "新内容"))
	var is_return_gift := str(item.get("category", "")) == "mystery"
	toast_label.text = ("你收到了主人送的「%s」" if is_return_gift else "已收藏 · %s") % display_name
	toast_label.add_theme_font_size_override("font_size", 15)
	toast_panel.size = Vector2(440, 42)
	toast_panel.position = Vector2((VIEW_SIZE.x - 440.0) * 0.5, 18)
	toast_panel.modulate = Color.WHITE
	toast_panel.visible = true
	if toast_tween:
		toast_tween.kill()
	toast_tween = create_tween()
	toast_tween.tween_interval(3.4)
	toast_tween.set_parallel(true)
	toast_tween.tween_property(toast_panel, "position:y", 8.0, 1.0)
	toast_tween.tween_property(toast_panel, "modulate:a", 0.0, 1.0)
	toast_tween.chain().tween_callback(func(): toast_panel.visible = false)

func show_return_gift_dialogue(gift_id: String) -> void:
	var gift := ContentDB.find("collections", gift_id)
	if gift.is_empty():
		GameState.consume_unlock("return_gift", gift_id)
		return
	_open_modal("主人", "return_gift")
	modal_title.add_theme_color_override("font_color", Color("8f5964"))
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 20)
	modal_body.add_child(row)
	var portrait_frame := PanelContainer.new()
	portrait_frame.custom_minimum_size = Vector2(220, 165)
	portrait_frame.clip_contents = true
	portrait_frame.add_theme_stylebox_override("panel", _style_box(CREAM, Color("cbb28b"), 2, 7))
	row.add_child(portrait_frame)
	var portrait := TextureRect.new()
	var portrait_path := ContentDB.ui_asset("owner_portrait")
	if ResourceLoader.exists(portrait_path):
		portrait.texture = load(portrait_path)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	portrait_frame.add_child(portrait)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(words)
	var line := _add_label_to(words, "%s\n\n（主人递给了你一个礼物。）" % str(gift.get("dialogue", "这个送给你，希望你会喜欢。")), 18)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.add_theme_color_override("font_color", Color("4a4039"))
	var action_row := HBoxContainer.new()
	action_row.alignment = BoxContainer.ALIGNMENT_END
	words.add_child(action_row)
	var accept := Button.new()
	accept.name = "AcceptGiftButton"
	accept.tooltip_text = "接受"
	accept.custom_minimum_size = Vector2(128, 48)
	accept.focus_mode = Control.FOCUS_NONE
	accept.flat = true
	accept.expand_icon = true
	var accept_path := ContentDB.ui_asset("accept_button")
	if ResourceLoader.exists(accept_path):
		accept.icon = load(accept_path)
	else:
		accept.text = "接受"
		accept.add_theme_font_override("font", _handwritten_font())
	accept.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	accept.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	accept.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	accept.mouse_entered.connect(func(): accept.modulate = Color("fff1d0"))
	accept.mouse_exited.connect(func(): accept.modulate = Color.WHITE)
	accept.button_down.connect(func(): accept.scale = Vector2(0.96, 0.96))
	accept.button_up.connect(func(): accept.scale = Vector2.ONE)
	accept.pressed.connect(func(): _accept_return_gift(gift_id))
	action_row.add_child(accept)

func _accept_return_gift(gift_id: String) -> void:
	var gift := ContentDB.find("collections", gift_id)
	if gift.is_empty():
		close_modal()
		return
	GameState.record_owner_gift(gift_id, str(gift.get("name", "礼物")))
	GameState.consume_unlock("return_gift", gift_id)
	_store_owner_gift_memory(gift)
	_show_return_gift_frame(gift)

func _store_owner_gift_memory(gift: Dictionary) -> void:
	var request := HTTPRequest.new()
	request.timeout = 8.0
	request.request_completed.connect(func(_result, _code, _headers, _body): request.queue_free())
	add_child(request)
	var date := Time.get_date_string_from_system()
	var record := {
		"records": [{
			"timestamp": date,
			"sender": "主人",
			"content": "%s，主人送出了礼物「%s」。" % [date, str(gift.get("name", "礼物"))],
			"source": "gift",
			"session_id": "local-player"
		}]
	}
	var url := str(ContentDB.setting("api_base_url", "http://127.0.0.1:8000")) + "/v1/memories/import"
	var error := request.request(url, PackedStringArray(["Content-Type: application/json"]), HTTPClient.METHOD_POST, JSON.stringify(record))
	if error != OK:
		request.queue_free()

func _show_return_gift_frame(gift: Dictionary) -> void:
	_open_modal("主人送给你的礼物", "detail")
	_add_image_to(modal_body, str(gift.get("image", "")), Vector2(520, 300))
	_add_label_to(modal_body, str(gift.get("name", "神秘礼物")), 23, HORIZONTAL_ALIGNMENT_CENTER)
	_add_label_to(modal_body, str(gift.get("description", "")), 17, HORIZONTAL_ALIGNMENT_CENTER)
	_add_status_chip("已于 %s 收下" % Time.get_date_string_from_system())

func show_cg_unlock(cg_id: String) -> void:
	var cg := ContentDB.find("cgs", cg_id)
	if cg.is_empty():
		return
	_open_modal("新的回忆 · %s" % str(cg.get("name", "回忆")), "cg")
	var visual := _add_image_to(modal_body, str(cg.get("image", ContentDB.ui_asset("cg_locked"))), Vector2(800, 400))
	visual.modulate.a = 0.0
	_add_label_to(modal_body, str(cg.get("description", "")), 17, HORIZONTAL_ALIGNMENT_CENTER)
	var reveal := create_tween()
	reveal.tween_property(visual, "modulate:a", 1.0, 0.45)

func _show_achievement_toast(achievement_id: String) -> void:
	var achievement := ContentDB.find("achievements", achievement_id)
	var panel := PanelContainer.new()
	panel.position = Vector2(get_viewport_rect().size.x - 382.0, get_viewport_rect().size.y - 112.0)
	panel.size = Vector2(362, 92)
	panel.modulate.a = 0.0
	panel.add_theme_stylebox_override("panel", _style_box(Color(0.045, 0.05, 0.06, 0.96), Color("3b4249"), 1, 3))
	canvas.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		margin.add_theme_constant_override(side, 10)
	panel.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	margin.add_child(row)
	_add_image_to(row, str(achievement.get("image", "")), Vector2(64, 64))
	var labels := VBoxContainer.new()
	labels.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(labels)
	var heading := _add_label_to(labels, "成就已解锁", 14)
	heading.add_theme_color_override("font_color", Color("a7adb4"))
	var name_label := _add_label_to(labels, str(achievement.get("name", "新成就")), 19)
	name_label.add_theme_color_override("font_color", Color("f1f2f3"))
	var tween := create_tween()
	tween.tween_property(panel, "modulate:a", 1.0, 0.18)
	tween.tween_interval(5.8)
	tween.tween_property(panel, "modulate:a", 0.0, 0.55)
	tween.tween_callback(panel.queue_free)

func _unlock_kind_name(kind: String) -> String:
	return {"collection": "图鉴", "achievement": "成就", "cg": "回忆", "return_gift": "主人回礼"}.get(kind, kind)

func _add_text(value: String, font_size := 17, alignment := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	return _add_label_to(modal_body, value, font_size, alignment)

func _add_item_visual(item: Dictionary, visual_size := Vector2(72, 72)) -> Control:
	return _add_image(str(item.get("image", "")), visual_size)

func _add_image(path: String, visual_size: Vector2) -> Control:
	return _add_image_to(modal_body, path, visual_size)

func _dog_avatar_texture() -> Texture2D:
	var path := ContentDB.ui_asset("dog_player")
	if ResourceLoader.exists(path):
		var atlas := AtlasTexture.new()
		atlas.atlas = load(path)
		atlas.region = Rect2(0, 0, 256, 256)
		return atlas
	return load(ContentDB.ui_asset("dog_avatar"))

func _add_image_to(parent: Container, path: String, visual_size: Vector2) -> Control:
	if not path.is_empty() and ResourceLoader.exists(path):
		return _add_texture_to(parent, load(path), visual_size)
	var placeholder := ColorRect.new()
	placeholder.color = Color("6d6863")
	placeholder.custom_minimum_size = visual_size
	placeholder.tooltip_text = "尚未配置图片"
	parent.add_child(placeholder)
	return placeholder

func _add_texture_to(parent: Container, texture: Texture2D, visual_size: Vector2) -> Control:
	var texture_rect := TextureRect.new()
	texture_rect.texture = texture
	texture_rect.custom_minimum_size = visual_size
	texture_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	texture_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	texture_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	texture_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(texture_rect)
	return texture_rect

func _add_book_cover(parent: Container, item: Dictionary, visual_size: Vector2) -> Control:
	var path := str(item.get("image", ""))
	if not ResourceLoader.exists(path):
		return _add_image_to(parent, path, visual_size)
	var texture_rect := TextureRect.new()
	texture_rect.texture = load(path)
	texture_rect.custom_minimum_size = visual_size
	texture_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	texture_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	texture_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	texture_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(texture_rect)
	return texture_rect

func _book_volume_mark(item_id: String) -> String:
	if item_id.ends_with("_3"):
		return "Ⅲ"
	if item_id.ends_with("_2"):
		return "Ⅱ"
	if item_id.begins_with("book_dwarf") or item_id.begins_with("book_cannibal"):
		return "Ⅰ"
	return ""

func _book_display_title(configured_name: String, volume_mark: String) -> String:
	if volume_mark.is_empty():
		return configured_name
	var base := configured_name
	var separator := base.find("（")
	if separator >= 0:
		base = base.left(separator)
	return "%s  %s" % [base, volume_mark]

func _add_label_to(parent: Container, value: String, font_size := 17, alignment := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label := Label.new()
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.horizontal_alignment = alignment
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", INK)
	parent.add_child(label)
	return label

func _add_button_to(parent: Container, label_text: String, action: Callable, compact := false) -> Button:
	var button := Button.new()
	button.text = label_text
	button.custom_minimum_size = Vector2(0, 34 if compact else 42)
	button.add_theme_font_size_override("font_size", 14 if compact else 17)
	_style_action_button(button, NAVY, NAVY_HOVER)
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _make_card(parent: Container, minimum_size: Vector2) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = minimum_size
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _style_box(CREAM, Color("cbb28b"), 2, 7))
	parent.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		margin.add_theme_constant_override(side, 10)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 7)
	margin.add_child(box)
	return box

func _add_status_chip(text_value: String, parent: Container = null, positive := true) -> PanelContainer:
	var target_parent: Container = parent if parent != null else modal_body
	var chip := PanelContainer.new()
	chip.custom_minimum_size = Vector2(0, 36)
	chip.add_theme_stylebox_override("panel", _style_box(Color("e7efe3") if positive else Color("dfdcda"), SAGE if positive else MUTED_INK, 1, 14))
	target_parent.add_child(chip)
	var label := Label.new()
	label.text = text_value
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", INK)
	chip.add_child(label)
	return chip

func _add_collection_note(text_value: String) -> Label:
	var note := _add_label_to(modal_body, "◆  " + text_value, 14, HORIZONTAL_ALIGNMENT_CENTER)
	note.add_theme_color_override("font_color", MUTED_INK)
	return note

func _add_progress(parent: Container, value: float, maximum: float, fill_color: Color, minimum_size: Vector2) -> ProgressBar:
	var progress := ProgressBar.new()
	progress.max_value = maximum
	progress.value = value
	progress.show_percentage = false
	progress.custom_minimum_size = minimum_size
	progress.add_theme_stylebox_override("background", _style_box(Color("d3c7b6"), Color("aa9477"), 1, 8))
	progress.add_theme_stylebox_override("fill", _style_box(fill_color, fill_color.darkened(0.22), 1, 8))
	parent.add_child(progress)
	return progress

func _style_nav_button(button: Button) -> void:
	button.add_theme_stylebox_override("normal", _style_box(Color(0.17, 0.22, 0.29, 0.94), Color("cbb58e"), 2, 8))
	button.add_theme_stylebox_override("hover", _style_box(NAVY_HOVER, BRASS, 2, 8))
	button.add_theme_stylebox_override("pressed", _style_box(BURGUNDY, BRASS, 2, 8))
	button.add_theme_color_override("font_color", CREAM)

func _handwritten_font() -> SystemFont:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["FZShuTi", "STXingkai", "KaiTi", "cursive"])
	font.font_weight = 500
	font.force_autohinter = true
	return font

func _rarity_visual(rarity: String) -> Dictionary:
	return {
		"white": {"name":"素白", "mark":"◇", "paper":Color("f3efe6"), "edge":Color("a9a49a"), "ink":Color("67635d"), "width":1, "radius":6, "duration":0.16, "tones":1},
		"purple": {"name":"紫晶", "mark":"✦", "paper":Color("f2eaf4"), "edge":Color("86669d"), "ink":Color("6f4d83"), "width":2, "radius":8, "duration":0.26, "tones":2},
		"gold": {"name":"鎏金", "mark":"◆", "paper":Color("f8efd7"), "edge":Color("c28a2f"), "ink":Color("8b611f"), "width":3, "radius":10, "duration":0.36, "tones":3},
		"red": {"name":"绯红", "mark":"✹", "paper":Color("f7e7e4"), "edge":Color("973b48"), "ink":Color("82313e"), "width":4, "radius":12, "duration":0.46, "tones":4}
	}.get(rarity, {"name":"素白", "mark":"◇", "paper":Color("f3efe6"), "edge":Color("a9a49a"), "ink":Color("67635d"), "width":1, "radius":6, "duration":0.16, "tones":1})

func _apply_rarity_card(card: VBoxContainer, rarity: String) -> void:
	var spec := _rarity_visual(rarity)
	var margin := card.get_parent()
	var panel := margin.get_parent() if margin else null
	if panel is PanelContainer:
		panel.add_theme_stylebox_override("panel", _style_box(spec.paper, spec.edge, spec.width, spec.radius, spec.edge if rarity != "white" else Color.TRANSPARENT))

func _add_rarity_badge(parent: Container, rarity: String) -> Label:
	var spec := _rarity_visual(rarity)
	var badge := _add_label_to(parent, "%s  %s  %s" % [spec.mark, spec.name, spec.mark], 14, HORIZONTAL_ALIGNMENT_CENTER)
	badge.add_theme_color_override("font_color", spec.ink)
	badge.tooltip_text = "礼物等级：%s" % spec.name
	return badge

func _reveal_rarity(visual: Control, rarity: String) -> void:
	var spec := _rarity_visual(rarity)
	visual.pivot_offset = visual.custom_minimum_size * 0.5
	visual.scale = Vector2(0.92, 0.92)
	visual.modulate.a = 0.0
	var tween := create_tween().set_parallel(true)
	tween.tween_property(visual, "scale", Vector2.ONE, float(spec.duration)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(visual, "modulate:a", 1.0, float(spec.duration) * 0.72)

func _play_rarity_chime(rarity: String) -> void:
	var spec := _rarity_visual(rarity)
	var player := AudioStreamPlayer.new()
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 22050
	stream.stereo = false
	var duration: float = 0.13 + float(spec.tones) * 0.105
	var sample_count := int(stream.mix_rate * duration)
	var bytes := PackedByteArray()
	bytes.resize(sample_count * 2)
	for index in sample_count:
		var time := float(index) / stream.mix_rate
		var envelope := pow(1.0 - time / duration, 2.0) * minf(1.0, time * 42.0)
		var tone_index := mini(int(time / duration * int(spec.tones)), int(spec.tones) - 1)
		var frequency := 660.0 * pow(1.12246, tone_index)
		var sample := int((sin(TAU * frequency * time) + sin(TAU * frequency * 2.01 * time) * 0.22) * envelope * 0.10 * 32767.0)
		bytes.encode_s16(index * 2, sample)
	stream.data = bytes
	player.stream = stream
	player.volume_db = -11.0
	add_child(player)
	player.finished.connect(player.queue_free)
	player.play()

func _style_action_button(button: Button, normal_color: Color, hover_color: Color) -> void:
	button.add_theme_stylebox_override("normal", _style_box(normal_color, BRASS, 2, 7))
	button.add_theme_stylebox_override("hover", _style_box(hover_color, Color("e5c77a"), 2, 7))
	button.add_theme_stylebox_override("pressed", _style_box(normal_color.darkened(0.18), BRASS, 2, 7))
	button.add_theme_stylebox_override("disabled", _style_box(Color("7c7771"), Color("a69b8e"), 1, 7))
	button.add_theme_color_override("font_color", CREAM)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_disabled_color", Color("d4d0ca"))

func _style_pixel_close(button: Button) -> void:
	button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	button.modulate = Color.WHITE

func _pixel_close_icon() -> Texture2D:
	var image := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	var ink := Color("76503b")
	for step in range(101):
		var ratio := step / 100.0
		var x := 6.0 + ratio * 20.0
		var bend := sin(ratio * PI) * 1.6
		var y_down := 6.0 + ratio * 20.0 + bend
		var y_up := 26.0 - ratio * 20.0 - bend
		for offset_x in range(-2, 3):
			for offset_y in range(-2, 3):
				if offset_x * offset_x + offset_y * offset_y <= 5:
					image.set_pixel(clampi(roundi(x) + offset_x, 0, 31), clampi(roundi(y_down) + offset_y, 0, 31), ink)
					image.set_pixel(clampi(roundi(x) + offset_x, 0, 31), clampi(roundi(y_up) + offset_y, 0, 31), ink)
	return ImageTexture.create_from_image(image)

func _style_active_tab(button: Button) -> void:
	button.add_theme_stylebox_override("disabled", _style_box(BURGUNDY, BRASS, 2, 7))
	button.add_theme_color_override("font_disabled_color", CREAM)

func _style_box(background: Color, border: Color, width := 2, radius := 6, accent := Color.TRANSPARENT) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(radius)
	if accent.a > 0.0:
		style.shadow_color = Color(accent.r, accent.g, accent.b, 0.32)
		style.shadow_size = 5
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 7
	style.content_margin_bottom = 7
	return style

func _clear_children(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()

func _draw() -> void:
	if ContentDB.ui_asset("office_background").is_empty():
		draw_rect(Rect2(Vector2.ZERO, VIEW_SIZE), Color("c99a63"))
		draw_rect(Rect2(0, 0, VIEW_SIZE.x, 188), Color("3d4859"))
		for y in range(188, 648, 48):
			draw_line(Vector2(0, y), Vector2(1152, y), Color(0.35, 0.23, 0.15, 0.18), 1)

func show_wechat_import() -> void:
	_open_modal("微信聊天记录导入", "wechat")
	var importer = preload("res://scripts/wechat_import.gd").new()
	modal_body.add_child(importer)
