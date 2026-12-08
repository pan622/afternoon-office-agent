extends Node

const DEFAULT_PATH := "res://data/content.json"
const PERSONAL_PATH := "res://personal_assets/personal_content.json"
var data: Dictionary = {}

func _ready() -> void:
	data = _read_json(DEFAULT_PATH)
	var personal := _read_json(PERSONAL_PATH)
	if not personal.is_empty():
		_apply_personal(personal)
	_validate_asset_paths()

func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	var parsed = JSON.parse_string(file.get_as_text())
	return parsed if parsed is Dictionary else {}

func _apply_personal(personal: Dictionary) -> void:
	if personal.has("owner"):
		data["owner"] = personal["owner"]
	if personal.has("ui_assets"):
		data.get_or_add("ui_assets", {}).merge(personal["ui_assets"], true)
	var overrides: Dictionary = personal.get("items", {})
	for section in ["gifts", "collections", "cgs", "chests", "achievements"]:
		for item in data.get(section, []):
			if overrides.has(item.id):
				item.merge(overrides[item.id], true)

func _validate_asset_paths() -> void:
	for section in ["gifts", "collections", "cgs", "chests", "achievements"]:
		for item in data.get(section, []):
			var path := str(item.get("image", ""))
			if not path.is_empty() and not ResourceLoader.exists(path):
				push_warning("资源缺失，将使用占位块：%s (%s)" % [item.get("id", "?"), path])
				item["image"] = ""
	var ui_assets: Dictionary = data.get("ui_assets", {})
	for key in ui_assets.keys():
		var path := str(ui_assets[key])
		if not path.is_empty() and not ResourceLoader.exists(path):
			push_warning("UI 资源缺失，将使用默认样式：%s (%s)" % [key, path])
			ui_assets[key] = ""

func list(section: String) -> Array:
	return data.get(section, [])

func find(section: String, item_id: String) -> Dictionary:
	for item in list(section):
		if item.get("id", "") == item_id:
			return item
	return {}

func setting(key: String, fallback = null):
	return data.get("settings", {}).get(key, fallback)

func ui_asset(key: String) -> String:
	return str(data.get("ui_assets", {}).get(key, ""))
