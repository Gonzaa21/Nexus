extends CanvasLayer

signal login_successful
signal login_cancelled

@onready var panel = $Panel
@onready var password_input = $Panel/CenterContainer/Control/PasswordInput
@onready var hint_label = $Panel/CenterContainer/Control/HintLabel
@onready var error_label = $Panel/CenterContainer/Control/ErrorLabel
@onready var login_button = $Panel/CenterContainer/Control/LoginButton
@onready var close_button = find_child("CloseButton", true, false)

func _ready():
	panel.visible = false
	visible = true
	password_input.text_submitted.connect(_on_password_submitted)
	login_button.pressed.connect(_on_login_button_pressed)
	hint_label.visible = false
	error_label.visible = false
	close_button.pressed.connect(close_login)

func show_login():
	if GameManager.computer_logged_in:
		panel.visible = false
		Global.input_locked = false
		emit_signal("login_successful")
		return
	
	panel.visible = true
	Global.input_locked = true

func validate_password(input_text: String):
	if input_text.strip_edges() == "":
		return
		
	if input_text == GameManager.computer_password:
		GameManager.computer_logged_in = true
		emit_signal("login_successful")
		panel.visible = false
		Global.input_locked = false
	else:
		error_label.visible = true
		if not GameManager.password_hint_shown:
			hint_label.visible = true
			GameManager.password_hint_shown = true
	
	password_input.text = ""
	password_input.grab_focus()

func _on_password_submitted(text: String):
	validate_password(text)

func _on_login_button_pressed():
	var input = password_input.text
	validate_password(input)

func close_login():
	panel.visible = false
	emit_signal("login_cancelled")
	Global.input_locked = false
