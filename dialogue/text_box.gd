extends MarginContainer

@onready var label = $MarginContainer/Label
@onready var timer = $LetterDisplayTimer
@onready var padding: MarginContainer = $MarginContainer

const MAX_WIDTH = 400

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
	modulate.a = 0
	label.text = text_to_display

	await get_tree().process_frame
	var effective_max: float = MAX_WIDTH
	var parent_control := get_parent() as Control
	if parent_control:
		effective_max = minf(MAX_WIDTH, parent_control.size.x - 48.0)

	var final_width := minf(size.x, effective_max)
	if size.x > effective_max:
		var pad_x: float = (
			padding.get_theme_constant("margin_left")
			+ padding.get_theme_constant("margin_right")
		)
		var font: Font = label.get_theme_font("font")
		var font_size: int = label.get_theme_font_size("font_size")
		var wrapped: Vector2 = font.get_multiline_string_size(
			text_to_display,
			HORIZONTAL_ALIGNMENT_LEFT,
			effective_max - pad_x,
			font_size
		)

		final_width = minf(ceilf(wrapped.x) + pad_x + 2.0, effective_max)
		custom_minimum_size.x = final_width
		label.autowrap_mode = TextServer.AUTOWRAP_WORD
		set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
		await get_tree().process_frame
	else:
		custom_minimum_size.x = final_width

	custom_minimum_size = Vector2(final_width, size.y)
	set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	label.text = ""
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

