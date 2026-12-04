extends Node

@onready var text_box_scene = preload("res://dialogue/text_box.tscn")

signal talking_changed(is_talking: bool)

var use_gemini: bool = true 

var history: Array = []
var waiting: bool = false

var dialog_lines: Array[String] = []
var current_line_index = 0

var text_box
var text_box_position: Vector2
var text_box_parent: Node

var is_dialog_active = false
var can_advance_line = false

func start_dialog(position: Vector2, lines: Array[String], parent: Node = null) -> void:
	if is_dialog_active:
		return
	
	dialog_lines = lines
	text_box_position = position
	text_box_parent = parent
	_show_text_box()

	is_dialog_active = true

func _show_text_box() -> void:
	text_box = text_box_scene.instantiate()
	text_box.finished_displaying.connect(_on_text_box_finished_displaying)

	if is_instance_valid(text_box_parent):
		text_box_parent.add_child(text_box)
		text_box.position = text_box_position
	else:
		get_tree().root.add_child(text_box)
		text_box.global_position = text_box_position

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
		
		_show_text_box()


func ask(line: String, position: Vector2, parent: Node = null) -> void:
	if not use_gemini:
		start_dialog(position, [line], parent)
		return
	if waiting:
		return
	waiting = true
	_show_line("...", position, parent)

	var http := HTTPRequest.new()
	add_child(http)
	http.request_completed.connect(_on_chat_completed.bind(line, position, parent, http))
	var body := JSON.stringify({ "message": line, "history": history })
	var err := http.request(
		_chat_url(),
		["Content-Type: application/json"],
		HTTPClient.METHOD_POST,
		body
	)

	if err != OK:
		waiting = false
		http.queue_free()
		_show_line("Could not send that.", position, parent)


func _chat_url() -> String:
	if OS.has_feature("web"):
		return str(JavaScriptBridge.eval("window.location.origin", true)) + "/api/chat"
	return "http://127.0.0.1:3000/api/chat"


func _on_chat_completed(result, response_code, _headers, body, line: String, position: Vector2, parent: Node, http: HTTPRequest) -> void:
	http.queue_free()
	waiting = false
	var reply := "The request failed (%s)." % response_code
	var parsed = JSON.parse_string(body.get_string_from_utf8())
	
	if result == HTTPRequest.RESULT_SUCCESS and response_code == 200 and typeof(parsed) == TYPE_DICTIONARY:
		reply = str(parsed.get("text", reply))
		history.append({ "role": "user", "text": line })
		history.append({ "role": "model", "text": reply })
		
		if history.size() > 8:
			history = history.slice(history.size() - 8)

	elif typeof(parsed) == TYPE_DICTIONARY and parsed.has("error"):
		reply = str(parsed["error"])

	talking_changed.emit(true)
	_show_line(reply, position, parent)



func _show_line(line: String, position: Vector2, parent: Node = null) -> void:
	if is_instance_valid(text_box):
		text_box.queue_free()
	
	is_dialog_active = false
	current_line_index = 0
	start_dialog(position, [line], parent)


















		
