extends Node2D

@onready var text_edit: TextEdit = $TextEdit
@onready var label: Label = $Label
@onready var button: Button = $Button


func _ready() -> void:
	button.pressed.connect(_on_textEdit_text_entered)


func _on_textEdit_text_entered() -> void:
	var line := text_edit.text.strip_edges()
	if line == "":
		return

	label.text = "you said:" + text_edit.text
	text_edit.text = ""
	DialogueManager.ask(line, Vector2(530, 160))
