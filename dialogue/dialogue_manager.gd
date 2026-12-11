extends Node

@onready var text_box_scene = preload("res://dialogue/text_box.tscn")

signal talking_changed(is_talking: bool)
signal conversation_reset(reason: String)

const USER_ID_PATH := "user://sight_user_id.txt"
const REQUEST_TIMEOUT_SECONDS := 30.0

var use_backend: bool = true

var conversation_id: String = ""
var user_id: String = ""
var waiting: bool = false

var dialog_lines: Array[String] = []
var current_line_index = 0

var text_box
var text_box_parent: Node

var is_dialog_active = false
var can_advance_line = false


func _ready() -> void:
	user_id = _load_or_create_user_id()
	conversation_id = _new_id()


func reset_conversation(reason: String = "manual") -> void:
	conversation_id = _new_id()
	conversation_reset.emit(reason)


func start_dialog(lines: Array[String], parent: Node = null) -> void:
	if is_dialog_active:
		return

	dialog_lines = lines
	text_box_parent = parent
	_show_text_box()

	is_dialog_active = true


func _show_text_box() -> void:
	text_box = text_box_scene.instantiate()
	text_box.finished_displaying.connect(_on_text_box_finished_displaying)

	if is_instance_valid(text_box_parent):
		text_box_parent.add_child(text_box)
	else:
		get_tree().root.add_child(text_box)

	text_box.display_text(dialog_lines[current_line_index])
	can_advance_line = false


func _on_text_box_finished_displaying() -> void:
	can_advance_line = true
	talking_changed.emit(false)


func _unhandled_input(event: InputEvent) -> void:
	if (
		event.is_action_pressed("secondary_click") &&
		is_dialog_active &&
		can_advance_line
	):
		text_box.queue_free()

		current_line_index += 1
		if current_line_index >= dialog_lines.size():
			is_dialog_active = false
			current_line_index = 0
			return

		talking_changed.emit(true)
		_show_text_box()


func ask(line: String, parent: Node = null) -> void:
	if not use_backend:
		start_dialog([line], parent)
		return
	if waiting:
		return
	if user_id.is_empty():
		user_id = _load_or_create_user_id()
	if conversation_id.is_empty():
		conversation_id = _new_id()

	waiting = true
	_show_lines(["..."], parent)

	var http := HTTPRequest.new()
	http.timeout = REQUEST_TIMEOUT_SECONDS
	add_child(http)
	http.request_completed.connect(_on_chat_completed.bind(parent, http))
	var body := JSON.stringify({
		"message": line,
		"conversationId": conversation_id,
		"userId": user_id,
	})
	var err := http.request(
		_chat_url(),
		["Content-Type: application/json"],
		HTTPClient.METHOD_POST,
		body
	)

	if err != OK:
		waiting = false
		http.queue_free()
		_show_lines(["Could not send that."], parent)


func _chat_url() -> String:
	if OS.has_feature("web"):
		return str(JavaScriptBridge.eval("window.location.origin", true)) + "/api/chat"
	return "http://127.0.0.1:3000/api/chat"


func _on_chat_completed(result, response_code, _headers, body, parent: Node, http: HTTPRequest) -> void:
	http.queue_free()
	waiting = false

	var parsed = JSON.parse_string(body.get_string_from_utf8())
	var is_dict := typeof(parsed) == TYPE_DICTIONARY

	if is_dict and parsed.get("reset", false):
		var rotated_id = parsed.get("conversationId", null)
		if typeof(rotated_id) == TYPE_STRING and not rotated_id.is_empty():
			conversation_id = rotated_id
		else:
			conversation_id = _new_id()
		conversation_reset.emit(str(parsed.get("resetReason", "unknown")))
	elif is_dict:
		var server_id = parsed.get("conversationId", null)
		if typeof(server_id) == TYPE_STRING and not server_id.is_empty():
			conversation_id = server_id

	var lines: Array[String] = []
	if is_dict and typeof(parsed.get("notices", null)) == TYPE_ARRAY:
		for notice in parsed["notices"]:
			var notice_text := str(notice).strip_edges()
			if not notice_text.is_empty():
				lines.append(notice_text)

	if result == HTTPRequest.RESULT_SUCCESS and response_code == 200 and is_dict:
		var reply := str(parsed.get("text", "")).strip_edges()
		if not reply.is_empty():
			lines.append(reply)
		elif not parsed.get("ended", false) and lines.is_empty():
			lines.append("Santa had nothing to say.")
	elif is_dict and parsed.has("error"):
		lines.append(str(parsed["error"]))
	elif result == HTTPRequest.RESULT_TIMEOUT:
		lines.append("Santa took too long to answer.")
	else:
		lines.append("The request failed (%s)." % response_code)

	if lines.is_empty():
		_clear_text_box()
		return

	talking_changed.emit(true)
	_show_lines(lines, parent)


func _show_lines(lines: Array[String], parent: Node = null) -> void:
	_clear_text_box()
	start_dialog(lines, parent)


func _clear_text_box() -> void:
	if is_instance_valid(text_box):
		text_box.queue_free()
	is_dialog_active = false
	current_line_index = 0


func _new_id() -> String:
	return Crypto.new().generate_random_bytes(16).hex_encode()


func _load_or_create_user_id() -> String:
	if OS.has_feature("web"):
		var stored = JavaScriptBridge.eval("""
			(function () {
				try {
					let id = window.localStorage.getItem('robot_santa_uid');
					if (!id) {
						id = 'u_' + (crypto.randomUUID ? crypto.randomUUID() : Math.random().toString(36).slice(2));
						window.localStorage.setItem('robot_santa_uid', id);
					}
					return id;
				} catch (_e) {
					return '';
				}
			})();
		""", true)
		var stored_str := str(stored).strip_edges()
		if not stored_str.is_empty():
			return stored_str
		return "u_" + _new_id()

	if FileAccess.file_exists(USER_ID_PATH):
		var read_file := FileAccess.open(USER_ID_PATH, FileAccess.READ)
		if read_file:
			var existing := read_file.get_as_text().strip_edges()
			if not existing.is_empty():
				return existing

	var generated := "u_" + _new_id()
	var write_file := FileAccess.open(USER_ID_PATH, FileAccess.WRITE)
	if write_file:
		write_file.store_string(generated)
	return generated
