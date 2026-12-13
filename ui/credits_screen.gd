extends Control

@export_file("*.tscn") var start_scene_path: String = "res://game/tilemaps/map1/level_1.tscn"
@export var step_duration: float = 0.7
@export var step_delay: float = 0.35

@onready var title_label: Label = $CenterContainer/CreditsVBox/TitleLabel
@onready var body_label: Label = $CenterContainer/CreditsVBox/BodyLabel
@onready var back_button: Button = $BackButton

var is_exiting: bool = false

const MENU_MUSIC := "res://assets/sound/music/Repetition Relay - background_act1.mp3"

func _ready() -> void:
	Global.input_locked = false
	Global.pause_allowed = false
	back_button.disabled = false
	back_button.mouse_filter = Control.MOUSE_FILTER_STOP

	title_label.text = "Gracias por jugar"
	body_label.text = """Creado por Gonzaa21 en Godot Engine 4."""

	title_label.modulate.a = 0.0
	body_label.modulate.a = 0.0
	back_button.modulate.a = 0.0

	back_button.pressed.connect(_on_back_button_pressed)
	_play_fade_in()

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		print("clic en: ", get_viewport().gui_get_hovered_control(),
			" | paused=", get_tree().paused,
			" | mouse_mode=", Input.mouse_mode)

func _play_fade_in() -> void:
	var tween := create_tween()
	tween.tween_property(title_label, "modulate:a", 1.0, step_duration)
	tween.tween_interval(step_delay)
	tween.tween_property(body_label, "modulate:a", 1.0, step_duration)
	tween.tween_interval(step_delay)
	tween.tween_property(back_button, "modulate:a", 1.0, step_duration)

func _on_back_button_pressed() -> void:
	if is_exiting:
		return
	is_exiting = true
	Global.reset_game()
	
	if has_node("/root/TransitionEffect"):
		TransitionEffect.fade_to_scene(start_scene_path)
	else:
		get_tree().change_scene_to_file(start_scene_path)
