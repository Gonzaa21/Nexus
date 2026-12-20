class_name Ghost
extends Area2D

signal player_caught

enum GhostState { IDLE, ACTIVE, GONE }

const VIS_SMOOTH := 12.0
const MIN_VIS := 0.25
const MIN_VIS_CHASE := 0.3

@export var behavior: GhostBehavior

@onready var anim: AnimationPlayer = $AnimationPlayer
@onready var proximity: Area2D = $ProximityDetector

var detection_sfx: Array[AudioStream] = [
	preload("res://assets/sound/horror/jumpscare1.mp3"),
	preload("res://assets/sound/horror/jumpscare2.mp3"),
	preload("res://assets/sound/horror/jumpscare3.mp3"),
	preload("res://assets/sound/horror/jumpscare4.mp3")
]
var last_sfx_index: int = -1

var state: GhostState = GhostState.IDLE
var run_start_position: Vector2
var chase_elapsed: float = 0.0
var _warning_left: float = 0.0
var _run_dir: Vector2 = Vector2.RIGHT

var fade: float = 1.0:
	set(value):
		fade = value
		_update_alpha()
var _beam_vis: float = 1.0

func _ready() -> void:
	body_entered.connect(_on_body_entered)
	ForestManager.player_crossed_portal.connect(_on_portal_crossed)
	_run_dir = behavior.run_direction
	
	if behavior.mode == GhostBehavior.Mode.FLASH:
		fade = 0.0
	else:
		anim.play("ghost_idle")
	
	_beam_vis = _target_visibility()
	_update_alpha()
	
	if behavior.trigger != GhostBehavior.Trigger.PROXIMITY:
		_arm_delayed_trigger()
		return
	if behavior.mode == GhostBehavior.Mode.IDLE_ONLY:
		return
	_setup_proximity()

# ---------------------------------------------------------------- visibilidad por haz

func _process(delta: float) -> void:
	var target := _target_visibility()
	_beam_vis = lerpf(_beam_vis, target, 1.0 - exp(-VIS_SMOOTH * delta))
	_update_alpha()

func _target_visibility() -> float:
	if behavior.mode == GhostBehavior.Mode.FLASH:
		return 1.0
	
	var min_vis := MIN_VIS_CHASE if behavior.mode == GhostBehavior.Mode.CHASE else MIN_VIS
	
	if not Flashlight.has_flashlight:
		return min_vis
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null:
		return min_vis
	
	var beam := Flashlight.beam_factor(player.global_position, global_position)
	return lerpf(min_vis, 1.0, beam)

func _update_alpha() -> void:
	modulate.a = fade * _beam_vis

# ---------------------------------------------------------------- disparadores retardados

func _arm_delayed_trigger() -> void:
	fade = 0.0
	set_deferred("monitoring", false)
	
	match behavior.trigger:
		GhostBehavior.Trigger.TIMER:
			await get_tree().create_timer(randf_range(behavior.timer_min, behavior.timer_max)).timeout
		GhostBehavior.Trigger.BEHIND:
			await _wait_player_walk(behavior.behind_walk_distance)
	if state == GhostState.GONE:
		return
	
	await _warn_flicker()
	if state == GhostState.GONE:
		return
	
	_relocate_near_player(behavior.trigger == GhostBehavior.Trigger.BEHIND)
	set_deferred("monitoring", true)
	fade = 1.0
	_activate()

func _wait_player_walk(distance: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null:
		return
	var walked := 0.0
	var last := player.global_position
	while walked < distance:
		await get_tree().process_frame
		if not is_instance_valid(player) or state == GhostState.GONE:
			return
		walked += player.global_position.distance_to(last)
		last = player.global_position

func _warn_flicker() -> void:
	if randf() >= behavior.flicker_chance or not Flashlight.active():
		return
	Flashlight.flicker(0.6)
	await get_tree().create_timer(0.7).timeout

func _facing_direction(player: Node2D) -> Vector2:
	if Flashlight.has_flashlight:
		return Flashlight.direction
	var body := player as CharacterBody2D
	if body and body.velocity.length() > 1.0:
		return body.velocity.normalized()
	return Vector2.RIGHT

func _relocate_near_player(behind_only: bool) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	var points_root := get_tree().current_scene.get_node_or_null("GhostSpawnPoints")
	if player == null or points_root == null:
		return
	
	var facing := _facing_direction(player)
	var best: Marker2D = null
	var best_score := -INF
	
	for strict in ([true, false] if behind_only else [false]):
		for p in points_root.get_children():
			var m := p as Marker2D
			if m == null:
				continue
			var to_p := m.global_position - player.global_position
			var d := to_p.length()
			if d < behavior.spawn_min_distance or d > behavior.spawn_max_distance:
				continue
			var behind := -facing.dot(to_p.normalized())
			if strict and behind < 0.3:
				continue
			var score := (behind if behind_only else 0.0) + randf() * 0.5
			if score > best_score:
				best_score = score
				best = m
		if best != null:
			break
	
	if best == null:
		return
	global_position = best.global_position
	# Si corre, que cruce por donde está el jugador
	_run_dir = (player.global_position - global_position).normalized().rotated(randf_range(-0.5, 0.5))

# ---------------------------------------------------------------- activación

func _setup_proximity() -> void:
	var shape: CircleShape2D = proximity.get_node("CollisionShape2D").shape
	shape.radius = behavior.detection_radius
	proximity.body_entered.connect(_on_proximity_entered)

func _on_proximity_entered(body: Node2D) -> void:
	if state != GhostState.IDLE or not body.is_in_group("player"):
		return
	proximity.set_deferred("monitoring", false)
	_activate()

func _activate() -> void:
	if behavior.mode != GhostBehavior.Mode.IDLE_ONLY:
		_play_detection_sfx()
	
	match behavior.mode:
		GhostBehavior.Mode.RUN_PAST:
			state = GhostState.ACTIVE
			anim.play("ghost_run")
			run_start_position = global_position
		GhostBehavior.Mode.FLASH:
			anim.play("ghost_idle")
			fade = 1.0
			await get_tree().create_timer(behavior.flash_duration).timeout
			await vanish()
			queue_free()
		GhostBehavior.Mode.CHASE:
			state = GhostState.ACTIVE
			anim.play("ghost_idle")
			_warning_left = behavior.warning_time
			chase_elapsed = 0.0

func _play_detection_sfx() -> void:
	if detection_sfx.is_empty():
		return
	
	var random_index: int = randi() % detection_sfx.size()
	if detection_sfx.size() > 1:
		while random_index == last_sfx_index:
			random_index = randi() % detection_sfx.size()
	
	last_sfx_index = random_index
	
	var player := AudioStreamPlayer2D.new()
	get_tree().current_scene.add_child(player)
	player.stream = detection_sfx[random_index]
	player.global_position = global_position
	player.bus = "SFX"
	player.play()
	player.finished.connect(player.queue_free)

func _physics_process(delta: float) -> void:
	if state != GhostState.ACTIVE:
		return

	match behavior.mode:
		GhostBehavior.Mode.RUN_PAST:
			global_position += _run_dir.normalized() * behavior.run_speed * delta
			if global_position.distance_to(run_start_position) > behavior.run_distance:
				_go_gone()
		GhostBehavior.Mode.CHASE:
			if _warning_left > 0.0:
				_warning_left -= delta
				if _warning_left <= 0.0:
					anim.play("ghost_run")
				return
			chase_elapsed += delta
			var player := get_tree().get_first_node_in_group("player")
			if player:
				var to_player = (player.global_position - global_position).normalized()
				global_position += to_player * behavior.chase_speed * delta
			if chase_elapsed >= behavior.chase_duration:
				_go_gone()

func _on_body_entered(body: Node2D) -> void:
	if not body.is_in_group("player") or state == GhostState.GONE:
		return

	if behavior.mode == GhostBehavior.Mode.CHASE and state == GhostState.ACTIVE:
		if _warning_left > 0.0:
			return
		state = GhostState.GONE
		set_deferred("monitoring", false)
		player_caught.emit()
		queue_free()
		return

	_go_gone()

func _on_portal_crossed() -> void:
	_go_gone()

func _go_gone() -> void:
	if state == GhostState.GONE:
		return
	state = GhostState.GONE
	set_deferred("monitoring", false)
	await vanish()
	queue_free()

func vanish() -> void:
	var tween = create_tween()
	tween.tween_property(self, "fade", 0.0, 0.5)
	await tween.finished
