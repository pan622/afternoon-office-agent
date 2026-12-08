extends StaticBody2D

var item_id := ""
var display_name := "物品"
var kind := "scene"
var size := Vector2(100, 80)
var color := Color("74563b")
var debug_visible := false
var interaction_radius := 68.0
var highlight_offset := Vector2(0, -28)

func setup(id_value: String, label_value: String, kind_value: String, size_value: Vector2, color_value: Color, radius_value := 68.0, highlight_value := Vector2(0, -28)) -> void:
	item_id = id_value
	display_name = label_value
	kind = kind_value
	size = size_value
	color = color_value
	interaction_radius = radius_value
	highlight_offset = highlight_value
	add_to_group("interactable")
	# Interaction markers are deliberately independent from furniture collision.
	# The office background owns large obstacle rectangles in main.gd.
	if size.x > 0.0 and size.y > 0.0:
		var collision := CollisionShape2D.new()
		var shape := RectangleShape2D.new()
		shape.size = size
		collision.shape = shape
		add_child(collision)
	if debug_visible:
		queue_redraw()

func _draw() -> void:
	if not debug_visible or size == Vector2.ZERO:
		return
	draw_rect(Rect2(-size / 2.0, size), color)
	draw_rect(Rect2(-size / 2.0, size), color.lightened(0.3), false, 3)
	if kind == "owner":
		draw_circle(Vector2(0, -size.y * 0.15), 18, Color("e7ba91"))
		draw_rect(Rect2(-18, 5, 36, 32), Color("516b91"))
