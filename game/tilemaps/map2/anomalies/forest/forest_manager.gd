extends Node
signal player_crossed_portal

var spawner: AnomalySpawner
var current_scene: Node
var unlock_echo_sound: AudioStream

var current_level: int = 0
var levels_completed: int = 0
var TOTAL_LEVELS: int = 5

var has_anomaly: bool = false
var current_anomaly: Anomaly = null
var anomaly_pool: Array[Anomaly] = []

enum EntrySide { LEFT, RIGHT }
var current_entry_side: EntrySide = EntrySide.LEFT

var ambient_player: AudioStreamPlayer
var ambient_timer: Timer
var ambient_sounds: Array[AudioStream] = []

const AMBIENT_MIN_WAIT := 18.0
const AMBIENT_MAX_WAIT := 30.0

var current_anomalies: Array[Anomaly] = []
const ANOMALY_CHANCE := 0.75
const MAX_CLEAN_STREAK := 1

var _clean_streak := 0
var _caught := false

const CAUGHT_SFX := [
	"res://assets/sound/horror/jumpscare1.mp3",
	"res://assets/sound/horror/jumpscare2.mp3",
	"res://assets/sound/horror/jumpscare3.mp3",
	"res://assets/sound/horror/jumpscare4.mp3",
]

const CONFLICTS := [
	[Anomaly.Effect.INVISIBLE, Anomaly.Effect.SCALE],
	[Anomaly.Effect.INVISIBLE, Anomaly.Effect.COLOR],
	[Anomaly.Effect.INVISIBLE, Anomaly.Effect.EYES],
]

const RECENT_ANOMALY_HISTORY := 1
const BLOCK_RECENT_EFFECTS := true

var _recent_anomalies: Array[Anomaly] = []
var _recent_effects: Array[int] = []

const FAKE_FLICKER_CHANCE := 0.5
const FAKE_FLICKER_MIN := 6.0
const FAKE_FLICKER_MAX := 20.0

var _fake_timer: Timer

func _ready() -> void:
	_setup_ambient()
	_setup_anomalies()
	_fake_timer = Timer.new()
	_fake_timer.one_shot = true
	add_child(_fake_timer)
	_fake_timer.timeout.connect(func() -> void:
		Flashlight.flicker(randf_range(0.4, 0.9))
	)

func _setup_ambient() -> void:
	var paths = [
		"res://assets/sound/horror/ambient_terror1.mp3",
		"res://assets/sound/horror/ambient_terror2.mp3",
		"res://assets/sound/horror/ambient_terror3.mp3",
	]
	for path in paths:
		var stream = load(path)
		if stream:
			ambient_sounds.append(stream)
		else:
			push_warning("ForestManager: no se pudo cargar " + path)

	ambient_player = AudioStreamPlayer.new()
	add_child(ambient_player)
	ambient_player.bus = "SFX"
	ambient_player.volume_db = -30

	ambient_timer = Timer.new()
	add_child(ambient_timer)
	ambient_timer.one_shot = true
	ambient_timer.timeout.connect(_on_ambient_timer_timeout)

func _start_ambient_cycle() -> void:
	if ambient_sounds.is_empty():
		return
	_schedule_next_ambient()

func _schedule_next_ambient() -> void:
	ambient_timer.start(randf_range(AMBIENT_MIN_WAIT, AMBIENT_MAX_WAIT))

func _on_ambient_timer_timeout() -> void:
	_play_random_ambient()
	_schedule_next_ambient()

func _play_random_ambient() -> void:
	if ambient_sounds.is_empty():
		return
	ambient_player.stream = ambient_sounds.pick_random()
	ambient_player.play()

func _stop_ambient_cycle() -> void:
	ambient_timer.stop()
	ambient_player.stop()
	_fake_timer.stop()

func start_forest(scene: Node, anomaly_spawner: AnomalySpawner):
	current_scene = scene
	spawner = anomaly_spawner
	_clean_streak = 0
	_caught = false
	current_level = 0
	levels_completed = 0
	_recent_anomalies.clear()
	_recent_effects.clear()
	current_entry_side = EntrySide.LEFT
	_start_ambient_cycle()
	GameManager.change_music("res://assets/sound/music/Triptych III  Desolation - Bosque.mp3")
	generate_level()

func generate_level():
	current_level += 1
	spawner.save_original_state()
	
	has_anomaly = randf() < ANOMALY_CHANCE or _clean_streak >= MAX_CLEAN_STREAK
	_clean_streak = 0 if has_anomaly else _clean_streak + 1
	
	current_anomalies.clear()
	current_anomaly = null
	if has_anomaly:
		current_anomalies = _pick_anomalies(_anomaly_count())
		for a in current_anomalies:
			spawner.apply_anomaly(a)
		if not current_anomalies.is_empty():
			current_anomaly = current_anomalies[0]
		if has_anomaly and not current_anomalies.is_empty():
			_record_recent_anomalies(current_anomalies)
	
	#if OS.is_debug_build():
		#print("Nivel %d | completados=%d | anomalías=%s" % [
			#current_level, levels_completed,
			#current_anomalies.map(func(a): return a.resource_path.get_file())
		#])
	
	_fake_timer.stop()
	if has_anomaly and randf() < FAKE_FLICKER_CHANCE:
		_fake_timer.start(randf_range(FAKE_FLICKER_MIN, FAKE_FLICKER_MAX))

func validate_choice(portal_crossed: EntrySide):
	var back = (portal_crossed == current_entry_side)
	var target_marker = "LevelExit" if portal_crossed == EntrySide.LEFT else "LevelEntrance"
	var correct = (back == has_anomaly)
	current_entry_side = EntrySide.RIGHT if portal_crossed == EntrySide.LEFT else EntrySide.LEFT
	player_crossed_portal.emit()
	
	if correct:
		levels_completed += 1
		if levels_completed >= TOTAL_LEVELS:
			exit_forest()
		else:
			next_level(target_marker)
	else:
		reset_progress(target_marker)

func _anomaly_count() -> int:
	if levels_completed >= 4: return 3
	if levels_completed >= 2: return 2
	return 1

func _conflicts_with_picked(effect: int, used: Dictionary) -> bool:
	for pair in CONFLICTS:
		if effect == pair[0] and used.has(pair[1]):
			return true
		if effect == pair[1] and used.has(pair[0]):
			return true
	return false
	
func _record_recent_anomalies(picked: Array[Anomaly]) -> void:
	for a in picked:
		_recent_anomalies.append(a)
		if BLOCK_RECENT_EFFECTS:
			_recent_effects.append(a.effect)
	
	var max_items := RECENT_ANOMALY_HISTORY * 3
	while _recent_anomalies.size() > max_items:
		_recent_anomalies.pop_front()
	while _recent_effects.size() > max_items:
		_recent_effects.pop_front()

func _pick_anomalies(count: int) -> Array[Anomaly]:
	var pool: Array = anomaly_pool.duplicate()
	pool.shuffle()
	var picked: Array[Anomaly] = []
	var used := {}
	for a in pool:
		if picked.size() >= count:
			break
		if used.has(a.effect) or _conflicts_with_picked(a.effect, used):
			continue
		if a in _recent_anomalies:
			continue
		if BLOCK_RECENT_EFFECTS and a.effect in _recent_effects:
			continue
		used[a.effect] = true
		picked.append(a)
	if picked.size() < count:
		for a in pool:
			if picked.size() >= count:
				break
			if a in picked:
				continue
			if used.has(a.effect) or _conflicts_with_picked(a.effect, used):
				continue
			used[a.effect] = true
			picked.append(a)
	return picked

func on_player_caught() -> void:
	if _caught or spawner == null:
		return
	_caught = true
	Global.input_locked = true
	
	var sfx := AudioStreamPlayer.new()
	sfx.stream = load(CAUGHT_SFX.pick_random())
	sfx.bus = "SFX"
	add_child(sfx)
	sfx.finished.connect(sfx.queue_free)
	sfx.play()
	
	var layer := CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	var rect := ColorRect.new()
	rect.color = Color.WHITE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(rect)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	
	var tw := create_tween()
	tw.tween_interval(0.08)
	tw.tween_property(rect, "color", Color.BLACK, 0.15)
	tw.tween_interval(0.5)
	tw.tween_callback(func() -> void:
		current_entry_side = EntrySide.LEFT
		reset_progress("LevelEntrance")
	)
	tw.tween_property(rect, "color:a", 0.0, 0.6)
	tw.tween_callback(func() -> void:
		layer.queue_free()
		_caught = false
		Global.input_locked = false
	)

func play_echo():
	if unlock_echo_sound:
		var echo_player = AudioStreamPlayer.new()
		add_child(echo_player)
		echo_player.stream = unlock_echo_sound
		echo_player.volume_db = -5
		echo_player.bus = "SFX"
		echo_player.play()
		echo_player.finished.connect(func(): echo_player.queue_free())

func reset_player_position(target_marker_name: String):
	var player = spawner.pool.get_player()
	var target = current_scene.get_node(target_marker_name)
	if player and target:
		player.global_position = target.global_position

func next_level(target_marker: String = "LevelEntrance"):
	spawner.restore_state()
	reset_player_position(target_marker)
	play_echo()
	generate_level()
	var player = spawner.pool.get_player()
	var camera: Camera2D = player.get_node("Camera2D")
	camera.reset_smoothing()

func reset_progress(target_marker: String = "LevelEntrance"):
	spawner.restore_state()
	reset_player_position(target_marker)
	levels_completed = 0
	current_level = 0
	generate_level()
	var player = spawner.pool.get_player()
	var camera: Camera2D = player.get_node("Camera2D")
	camera.reset_smoothing()

func reset_state() -> void:
	_stop_ambient_cycle()
	current_anomalies.clear()
	spawner = null
	current_scene = null
	current_level = 0
	levels_completed = 0
	_clean_streak = 0
	_caught = false
	has_anomaly = false
	current_anomaly = null
	current_entry_side = EntrySide.LEFT
	_recent_anomalies.clear()
	_recent_effects.clear()

func exit_forest():
	GameManager.change_music("res://assets/sound/music/River's Bend - background_act3.mp3")
	TransitionEffect.fade_to_scene("res://game/tilemaps/map3/level_3.tscn")
	_stop_ambient_cycle()
	pass

func _setup_anomalies() -> void:
	anomaly_pool.append(preload("res://game/tilemaps/map2/anomalies/trees/scale/trees_global_giant.tres"))
	anomaly_pool.append(preload("res://game/tilemaps/map2/anomalies/trees/scale/trees_global_tiny.tres"))
	anomaly_pool.append(preload("res://game/tilemaps/map2/anomalies/trees/scale/trees_multiple_giant.tres"))
	anomaly_pool.append(preload("res://game/tilemaps/map2/anomalies/trees/scale/trees_multiple_tiny.tres"))
	anomaly_pool.append(preload("res://game/tilemaps/map2/anomalies/trees/color/trees_color_global.tres"))
	anomaly_pool.append(preload("res://game/tilemaps/map2/anomalies/trees/color/trees_color_multiples.tres"))
	anomaly_pool.append(preload("res://game/tilemaps/map2/anomalies/player/speed/player_fast.tres"))
	anomaly_pool.append(preload("res://game/tilemaps/map2/anomalies/player/speed/player_slow.tres"))
	anomaly_pool.append(preload("res://game/tilemaps/map2/anomalies/player/size/player_giant.tres"))
	anomaly_pool.append(preload("res://game/tilemaps/map2/anomalies/player/size/player_tiny.tres"))
	anomaly_pool.append(preload("res://game/tilemaps/map2/anomalies/trees/invisibility/trees_missing.tres"))
	anomaly_pool.append(preload("res://game/tilemaps/map2/anomalies/trees/invisibility/trees_normal_missing.tres"))
	anomaly_pool.append(preload("res://game/global_anomalies/ghost/anomaly_ghost/global/anomaly_ghost_chase.tres"))
	anomaly_pool.append(preload("res://game/global_anomalies/ghost/anomaly_ghost/global/anomaly_ghost_flash.tres"))
	anomaly_pool.append(preload("res://game/global_anomalies/ghost/anomaly_ghost/global/anomaly_ghost_run.tres"))
	anomaly_pool.append(preload("res://game/global_anomalies/ghost/anomaly_ghost/global/anomaly_ghost_idle.tres"))
	anomaly_pool.append(preload("res://game/global_anomalies/ghost/anomaly_ghost/multiple/anomaly_ghost_chase.tres"))
	anomaly_pool.append(preload("res://game/global_anomalies/ghost/anomaly_ghost/multiple/anomaly_ghost_flash.tres"))
	anomaly_pool.append(preload("res://game/global_anomalies/ghost/anomaly_ghost/multiple/anomaly_ghost_idle.tres"))
	anomaly_pool.append(preload("res://game/global_anomalies/ghost/anomaly_ghost/multiple/anomaly_ghost_run.tres"))
	anomaly_pool.append(preload("res://game/tilemaps/map2/anomalies/objects/signs/anomaly_sign1.tres"))
	anomaly_pool.append(preload("res://game/tilemaps/map2/anomalies/objects/signs/anomaly_sign2.tres"))
	anomaly_pool.append(preload("res://game/tilemaps/map2/anomalies/objects/signs/anomaly_sign3.tres"))
	anomaly_pool.append(preload("res://game/tilemaps/map2/anomalies/objects/signs/anomaly_sign4.tres"))
	anomaly_pool.append(preload("res://game/global_anomalies/eye/anomaly_multiple_eye.tres"))
	anomaly_pool.append(preload("res://game/global_anomalies/eye/anomaly_global_eye.tres"))
	unlock_echo_sound = load("res://assets/sound/effects/eco.wav")
