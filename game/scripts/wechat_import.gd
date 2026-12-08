extends VBoxContainer
## Local file -> editable text -> structured preview -> explicit memory import.

var editor: TextEdit
var status: Label
var preview: TextEdit
var confirm: Button
var parse_button: Button
var file_button: Button
var records: Array = []
var request: HTTPRequest
var picker: FileDialog

func _ready() -> void:
	add_theme_constant_override("separation", 8)
	var hint := Label.new()
	hint.text = "选择聊天截图或 TXT / CSV / JSON / JSONL。截图识别后请补全日期与发送者。\n每段格式：2026-12-08 14:30 主人: 消息内容（下一行可续写）。"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(hint)
	file_button = Button.new()
	file_button.text = "选择文件 / 截图"
	file_button.pressed.connect(func(): picker.popup_centered_ratio(0.75))
	add_child(file_button)
	editor = TextEdit.new()
	editor.name = "WechatEditor"
	editor.custom_minimum_size = Vector2(0, 135)
	editor.placeholder_text = "粘贴聊天记录，或选择文件。OCR 文字可在此校正。"
	editor.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	editor.text_changed.connect(_invalidate)
	add_child(editor)
	parse_button = Button.new()
	parse_button.text = "识别并预览（不写入记忆）"
	parse_button.pressed.connect(_parse)
	add_child(parse_button)
	preview = TextEdit.new()
	preview.name = "WechatPreview"
	preview.editable = false
	preview.custom_minimum_size = Vector2(0, 100)
	preview.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	add_child(preview)
	status = Label.new()
	status.name = "WechatStatus"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.text = "文件只在本机识别；确认后存入长期记忆，相关内容会用于后续 DeepSeek 对话。"
	add_child(status)
	confirm = Button.new()
	confirm.name = "WechatConfirm"
	confirm.text = "确认导入已预览记录"
	confirm.disabled = true
	confirm.pressed.connect(_import_records)
	add_child(confirm)
	request = HTTPRequest.new()
	request.timeout = 55
	add_child(request)
	picker = FileDialog.new()
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	picker.filters = PackedStringArray(["*.txt,*.csv,*.json,*.jsonl ; 聊天文本", "*.png,*.jpg,*.jpeg ; 聊天截图"])
	picker.file_selected.connect(_read_file)
	add_child(picker)

func _invalidate() -> void:
	records.clear()
	if is_instance_valid(confirm):
		confirm.disabled = true
	if is_instance_valid(preview):
		preview.text = "文字已修改，请重新识别预览。"

func _busy(value: bool) -> void:
	file_button.disabled = value
	parse_button.disabled = value
	editor.editable = not value
	confirm.disabled = value or records.is_empty()

func _post(path: String, body: PackedByteArray, content_type: String) -> Dictionary:
	var url := str(ContentDB.setting("api_base_url", "http://127.0.0.1:8000")) + path
	var error := request.request_raw(url, PackedStringArray(["Content-Type: " + content_type]), HTTPClient.METHOD_POST, body)
	if error != OK:
		return {"error": "无法发起请求，请先运行 start_game.cmd。"}
	var response: Array = await request.request_completed
	var parsed = JSON.parse_string(response[3].get_string_from_utf8())
	if response[0] != HTTPRequest.RESULT_SUCCESS or int(response[1]) != 200:
		var detail := str(parsed.get("detail", "请运行 start_game.cmd 启动新版本地服务。")) if parsed is Dictionary else "服务未连接。"
		return {"error": detail}
	if not parsed is Dictionary:
		return {"error": "服务返回数据无效。"}
	return parsed

func _read_file(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		status.text = "无法读取文件。"
		return
	if file.get_length() > 8 * 1024 * 1024:
		status.text = "文件不能超过 8 MB。"
		return
	var bytes := file.get_buffer(file.get_length())
	var boundary := "WechatBoundary" + str(Time.get_ticks_usec())
	var body := ("--" + boundary + "\r\nContent-Disposition: form-data; name=\"file\"; filename=\"upload." + path.get_extension().to_lower() + "\"\r\nContent-Type: application/octet-stream\r\n\r\n").to_utf8_buffer()
	body.append_array(bytes)
	body.append_array(("\r\n--" + boundary + "--\r\n").to_utf8_buffer())
	_busy(true)
	status.text = "正在本机读取或识别截图……"
	var result := await _post("/v1/wechat/read", body, "multipart/form-data; boundary=" + boundary)
	_busy(false)
	if result.has("error"):
		status.text = str(result.error)
		return
	editor.text = str(result.get("text", ""))
	_invalidate()
	status.text = str(result.get("notice", "请校正后预览。"))

func _parse() -> void:
	_invalidate()
	_busy(true)
	var result := await _post("/v1/wechat/preview", JSON.stringify({"text": editor.text}).to_utf8_buffer(), "application/json")
	_busy(false)
	if result.has("error"):
		status.text = str(result.error)
		return
	records = result.get("records", [])
	var lines := PackedStringArray()
	for record in records:
		lines.append("[%s] %s：%s" % [record.timestamp, record.sender, record.content])
	preview.text = "\n".join(lines)
	var issues := PackedStringArray(result.get("issues", []))
	status.text = "识别格式 %s：%d 条。%s" % [str(result.get("format", "")), records.size(), "\n".join(issues)]
	confirm.disabled = records.is_empty()

func _import_records() -> void:
	_busy(true)
	var result := await _post("/v1/memories/import", JSON.stringify({"records": records}).to_utf8_buffer(), "application/json")
	_busy(false)
	if result.has("error"):
		status.text = str(result.error)
		return
	status.text = "导入完成：新增 %d，重复 %d，失败 %d。" % [int(result.get("imported", 0)), int(result.get("skipped", 0)), int(result.get("failed", 0))]
	records.clear()
	confirm.disabled = true
