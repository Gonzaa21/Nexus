extends CanvasLayer

@export var next_scene: String = ""
@export var silhouette_pos := Vector2(240, 170)
@export var silhouette_scale := Vector2.ONE
@export var silhouette_tint := Color(0.04, 0.04, 0.04, 0.95)
@export var silhouette_at := 5.5

const GHOST_IDLE: Anomaly = preload("res://game/global_anomalies/ghost/anomaly_ghost/global/anomaly_ghost_idle.tres")

@onready var cinematic = $StartingCinematic
@onready var static_rect: ColorRect = $Static
@onready var black: ColorRect = $Black
@onready var cut_sfx: AudioStreamPlayer = $CutSfx

func _ready() -> void:
	Global.input_locked = true
	Global.pause_allowed = false
	static_rect.hide()
	black.hide()
	cinematic.suspense_offset_db = -20.0
	if GameManager.generator_player:
		GameManager.generator_player.stop()
	_play_sequence()

func _play_sequence() -> void:
	cinematic.run_sequence()
	
	await get_tree().create_timer(silhouette_at).timeout
	await _glitch(0.3)
	_spawn_silhouette()
	
	await cinematic.anim.animation_finished
	if cut_sfx.stream:
		cut_sfx.play()
	black.show()
	await get_tree().create_timer(3.0).timeout
	_finish()

func _spawn_silhouette() -> void:
	var ghost: Ghost = GHOST_IDLE.entity_scene.instantiate()
	ghost.behavior = GHOST_IDLE.ghost_behavior
	ghost.modulate = silhouette_tint
	ghost.scale = silhouette_scale
	cinematic.figures.add_child(ghost)
	ghost.global_position = silhouette_pos

func _glitch(duration: float) -> void:
	if cut_sfx.stream:
		cut_sfx.pitch_scale = randf_range(0.9, 1.1)
		cut_sfx.play()
	static_rect.show()
	var elapsed := 0.0
	while elapsed < duration:
		static_rect.color = Color(1, 1, 1, randf_range(0.1, 0.6))
		var step := randf_range(0.03, 0.07)
		await get_tree().create_timer(step).timeout
		elapsed += step
	static_rect.hide()

func _finish() -> void:
	Global.input_locked = false
	if next_scene != "":
		TransitionEffect.fade_to_scene(next_scene)
	else:
		push_warning("EndingBad: next_scene vacío")
