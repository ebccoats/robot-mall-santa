extends Node2D

const lines: Array[String] = [
	"Here's a test!",
	"This text should appear in the text bubble...",
	"hello world or whatever!"
	]

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("secondary_click"):
		DialogueManager.start_dialog(global_position, lines)
	

