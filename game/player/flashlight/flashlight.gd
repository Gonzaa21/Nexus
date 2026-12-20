extends Node

signal acquired
signal toggled(is_on: bool)

enum AimMode { MOUSE, ARROWS }

const TOGGLE_ACTION := "flashlight"
const TURN_SPEED := 14.0
const MIN_MOUSE_DISTANCE := 6.0
const FONT := preload("res://assets/fonts/Silkscreen-Regular.ttf")
const BEAM_RANGE := 90.0
const BEAM_HALF_ANGLE_DEG := 22.0

var aim_mode: AimMode = AimMode.MOUSE
var has_flashlight: bool = false
var is_on: bool = true
var angle: float = 0.0
var direction: Vector2 = Vector2.RIGHT
var _flickering := false

func _ready() -> void:
	add_to_group("resettable")
	if not InputMap.has_action(TOGGLE_ACTION):
		InputMap.add_action(TOGGLE_ACTION)
		var ev := InputEventKey.new()
		ev.physical_keycode = KEY_F
		InputMap.action_add_event(TOGGLE_ACTION, ev)

func active() -> bool:
	return has_flashlight and is_on

func beam_factor(origin: Vector2, target: Vector2) -> float:
	if not active():
		return 0.0
	var to_target := target - origin
	var dist := to_target.length()
	if dist > BEAM_RANGE:
		return 0.0
	var half := deg_to_rad(BEAM_HALF_ANGLE_DEG)
	var ang := absf(angle_difference(angle, to_target.angle()))
	if ang > half:
		return 0.0
	var side := 1.0 - smoothstep(half * 0.65, half, ang)
	var depth := 1.0 - smoothstep(BEAM_RANGE * 0.65, BEAM_RANGE, dist)
	return side * depth

func acquire(sound: AudioStream = null) -> void:
	if has_flashlight:
		return
	has_flashlight = true
	is_on = true
	_play(sound)
	_show_hint()
	acquired.emit()

func set_on(value: bool) -> void:
	if is_on == value:
		return
	is_on = value
	toggled.emit(is_on)

func flicker(duration: float = 0.7) -> void:
	if _flickering or not active():
		return
	_flickering = true
	var t := 0.0
	while t < duration:
		set_on(not is_on)
		var step := randf_range(0.04, 0.12)
		await get_tree().create_timer(step).timeout
		t += step
	set_on(true)
	_flickering = false

func _process(delta: float) -> void:
	if not has_flashlight or Global.input_locked:
		return
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null:
		return
	
	if Input.is_action_just_pressed(TOGGLE_ACTION) and not _flickering:
		set_on(not is_on)
	
	var aim := _aim_vector(player)
	if aim != Vector2.ZERO:
		angle = lerp_angle(angle, aim.angle(), 1.0 - exp(-TURN_SPEED * delta))
		direction = Vector2.from_angle(angle)

func _aim_vector(player: Node2D) -> Vector2:
	if aim_mode == AimMode.MOUSE:
		var v := player.get_global_mouse_position() - player.global_position
		return v if v.length() > MIN_MOUSE_DISTANCE else Vector2.ZERO
	
	return Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")

func _play(sound: AudioStream) -> void:
	if sound == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = sound
	p.bus = "SFX"
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()

func _show_hint() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 30
	add_child(layer)
	
	var l := Label.new()
	var how := "mouse: apuntar" if aim_mode == AimMode.MOUSE else "flechas: apuntar"
	l.text = "[F] linterna   " + how
	l.add_theme_font_override("font", FONT)
	l.add_theme_font_size_override("font_size", 6)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	l.offset_top = -24.0
	l.offset_bottom = -10.0
	layer.add_child(l)
	
	var tw := create_tween()
	tw.tween_interval(4.0)
	tw.tween_property(l, "modulate:a", 0.0, 1.0)
	tw.tween_callback(layer.queue_free)

func reset_state() -> void:
	is_on = true
	has_flashlight = false
	_flickering = false
