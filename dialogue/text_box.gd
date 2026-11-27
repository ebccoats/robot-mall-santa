extends MarginContainer

@onready var label = $MarginContainer/Label
@onready var timer = $LetterDisplayTimer
@onready var padding: MarginContainer = $MarginContainer

const MAX_WIDTH = 256

var text: String = ""
var letter_index = 0

var letter_time = 0.03
var space_time = 0.06
var punctuation_time = 0.2

signal finished_displaying()

func _ready() -> void:
	timer.timeout.connect(_on_letter_display_timer_timeout)

func display_text(text_to_display: String) -> void:
	text = text_to_display
	var anchor := global_position
	var authored_height := size.y
	modulate.a = 0
	label.text = text_to_display

	await get_tree().process_frame
	custom_minimum_size.x = min(size.x, MAX_WIDTH)

	if size.x > MAX_WIDTH:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD
		await get_tree().process_frame

	global_position = anchor
	label.text = ""
	custom_minimum_size.y = authored_height
	size = Vector2(custom_minimum_size.x, authored_height)
	await get_tree().process_frame

	modulate.a = 1
	_display_letter()


func _display_letter() -> void:
	label.text += text[letter_index]

	letter_index += 1
	if letter_index >= text.length():
		finished_displaying.emit()
		return

	match text[letter_index]:
		"!", ".", ",", "?":
			timer.start(punctuation_time)
		" ":
			timer.start(space_time)
		_: # underscore means in any other case
			timer.start(letter_time)

func _on_letter_display_timer_timeout():
	_display_letter()

func _one_line_height() -> float:
	var line_height = label.get_theme_font("font").get_height(label.get_theme_font_size("font_size"))
	return line_height + padding.get_theme_constant("margin_top") + padding.get_theme_constant("margin_bottom")
