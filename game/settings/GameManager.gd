extends Node

signal fragment_collected(fragment_id)
@warning_ignore("unused_signal")
signal open_lab_door
@warning_ignore("unused_signal")
signal lab_door_locked
var lab_door_is_open: bool = false
signal omega_triggered

signal basement_system_changed(system_id: String, active: bool)

# starting cinematic
# fragments var
var fragments_database = {}
var fragments_collected = []
# computer vars
var computer_has_battery = false
var has_instructor = false
var instructor_collected: bool = false
var instruction_file_used: bool = false
var computer_password = "20483"
var password_hint_shown = false
var computer_has_booted: bool = false
var computer_logged_in: bool = false
var computer_unlocked_permanent: bool = false
# pc terminal vars
var filesystem_data: Dictionary = {}
var current_directory: String = "C:\\Users\\User"
var phoenix_viewed: bool = false
var omega_decrypted: bool = false
var degradation_speed_multiplier: float = 0.5
var degradation_elapsed: float = 0.0
var degradation_limit: float = 540
var glitch_timer: Timer
var omega_acceleration_triggered: bool = false
# audio
var background_sound: AudioStreamPlayer
var current_music_volume: float = -10.0
# inventory
var current_inventory_icon: Texture2D = null
var current_item_id: String = ""
# lab
var key_code: Array = []
#level2
var level2_unlocked: bool = false
var unlock_echo_sound: AudioStream
#level3
const GEN_DB_SILENT := -80.0
const GEN_DB_WORKSHOP := -5.0
const GEN_DB_OUTSIDE := -20.0
const GEN_STARTUP_FADE := 0.5
const GEN_ZONE_FADE := 1.5 
var generator_player: AudioStreamPlayer
var generator_tween: Tween
var generator_in_workshop: bool = true
var generator_pieces: Dictionary = { "A": false, "B": false,  "C": false }
var items_collected: Dictionary = { "A": false, "B": false, "C": false }
var lab_door_powered: bool = false
var generator_repaired: bool = false
var chain_auth: Dictionary = { "terminal_1": false, "terminal_2": false, "terminal_3": false }
var terminal_lock_until: Dictionary = {}
var photo_lots: Array = []
# subsuelo del laboratorio
const BASEMENT_SYSTEMS: Array[String] = ["switches", "wires", "cooling"]
const SWITCH_ORDERS: Array = [[2, 4, 1, 3], [3, 1, 4, 2], [4, 2, 3, 1], [1, 3, 2, 4]]
var basement_done: Dictionary = {}
var switch_progress: Array = []
var cooling_level: float = 0.0
var emergency_disabled: bool = false
var _switch_order_idx: int = -1
var opened_doors: Dictionary = {}
# finales
var ending_ambient: AudioStreamPlayer
const MENU_MUSIC := "res://assets/sound/music/Repetition Relay - background_act1.mp3"

func load_database():
	var file = FileAccess.open("res://game/fragments/fragments.json",FileAccess.READ)
	if file == null:
		print("ERROR: No se pudo abrir fragments.json")
		return
	
	var content = file.get_as_text()
	
	var result = JSON.parse_string(content)
	if result == null: return
		
	fragments_database = result
	pass

func has_fragment(fragment_id: String) -> bool:
	return fragment_id in fragments_collected

func collect_fragment(fragment_id: String) -> bool:
	if fragment_id in fragments_collected:
		return false
	else:
		fragments_collected.append(fragment_id)
		emit_signal("fragment_collected", fragment_id)
		return true
		

func load_filesystem():
	var file = FileAccess.open("res://game/pc/filesystem.json", FileAccess.READ)
	if file:
		var json_string = file.get_as_text()
		var json = JSON.new()
		var parse_result = json.parse(json_string)
		
		if parse_result == OK:
			filesystem_data = json.data
			current_directory = filesystem_data.get("current_directory", "C:\\Users\\User")
			
			var special = filesystem_data.get("special_files", {})
			phoenix_viewed = special.get("phoenix_viewed", false)
			omega_decrypted = special.get("omega_decrypted", false)
			
			print("Filesystem cargado correctamente")
		else:
			print("ERROR: No se pudo parsear filesystem.json")
		
		file.close()
	else:
		print("ERROR: No se pudo abrir filesystem.json")

func mark_phoenix_viewed():
	phoenix_viewed = true
	var phoenix_dir = "C:\\Users\\User\\Downloads\\SOP_PROTOCOL_ENFORCEMENT"
	if filesystem_data["directories"].has(phoenix_dir):
		var files = filesystem_data["directories"][phoenix_dir]["files"]
		files.erase("4271PRTO_INT-85U37_PHNX.txt")
	print("Protocolo Phoenix eliminado permanentemente")

func trigger_omega_acceleration(multiplier: float = 3.0) -> void:
	if omega_acceleration_triggered: return
	omega_acceleration_triggered = true
	degradation_speed_multiplier = multiplier
	omega_triggered.emit()

func background_music():
	background_sound = AudioStreamPlayer.new()
	add_child(background_sound)
	
	var music = load("res://assets/sound/music/Repetition Relay - background_act1.mp3")
	if music:
		background_sound.stream = music
		background_sound.volume_db = current_music_volume
		background_sound.bus = "Music"
		background_sound.play()

func lower_background_music(target_volume: float = -30.0, duration: float = 1.5):
	if background_sound:
		var tween = create_tween()
		tween.tween_property(background_sound, "volume_db", target_volume, duration)

func restore_background_music(duration: float = 1.5):
	if background_sound:
		var tween = create_tween()
		tween.tween_property(background_sound, "volume_db", current_music_volume, duration)

func change_music(new_music_path: String, fade_duration: float = 1.5):
	if not background_sound:
		return
	
	var tween_out = create_tween()
	tween_out.tween_property(background_sound, "volume_db", -80.0, fade_duration)
	
	tween_out.finished.connect(func():
		var new_music = load(new_music_path)
		if new_music:
			background_sound.stream = new_music
			background_sound.play()
			
			background_sound.volume_db = -80.0
			var tween_in = create_tween()
			tween_in.tween_property(background_sound, "volume_db", current_music_volume, fade_duration)
	)

func unlock_audio():
	unlock_echo_sound = load("res://assets/sound/effects/eco.wav")

func unlock_level2():
	if level2_unlocked:
		return
	level2_unlocked = true
	print("desbloqueado bosuqe")
	unlock_echo()

func unlock_echo():
	if unlock_echo_sound:
		var echo_player = AudioStreamPlayer.new()
		add_child(echo_player)
		echo_player.stream = unlock_echo_sound
		echo_player.volume_db = -5
		echo_player.bus = "SFX"
		echo_player.play()
		
		echo_player.finished.connect(func(): echo_player.queue_free())

func _generator_target_db() -> float:
	return GEN_DB_WORKSHOP if generator_in_workshop else GEN_DB_OUTSIDE

func _fade_generator_to(target_db: float, duration: float) -> void:
	if generator_tween and generator_tween.is_valid():
		generator_tween.kill()
	generator_tween = create_tween()
	generator_tween.set_trans(Tween.TRANS_SINE)
	generator_tween.set_ease(Tween.EASE_IN_OUT)
	generator_tween.tween_property(generator_player, "volume_db", target_db, duration)

func start_sound_generator(in_workshop: bool = true) -> void:
	if not generator_repaired:
		return
	generator_in_workshop = in_workshop
	
	if generator_player.playing:
		_fade_generator_to(_generator_target_db(), GEN_ZONE_FADE)
		return
	
	generator_player.volume_db = GEN_DB_SILENT
	generator_player.play()
	_fade_generator_to(_generator_target_db(), GEN_STARTUP_FADE)
 
func adjust_sound_zone(workshop: bool) -> void:
	generator_in_workshop = workshop
	if not generator_player.playing:
		return
	_fade_generator_to(_generator_target_db(), GEN_ZONE_FADE)
 
func switch_order_index() -> int:
	if _switch_order_idx < 0:
		_switch_order_idx = randi() % SWITCH_ORDERS.size()
	return _switch_order_idx

func switch_order() -> Array:
	return SWITCH_ORDERS[switch_order_index()]

func set_basement_system(system_id: String, active: bool) -> void:
	if basement_done.get(system_id, false) == active:
		return
	basement_done[system_id] = active
	basement_system_changed.emit(system_id, active)

func complete_basement_system(system_id: String) -> void:
	set_basement_system(system_id, true)

func all_basement_systems_done() -> bool:
	for id in BASEMENT_SYSTEMS:
		if not basement_done.get(id, false):
			return false
	return true

func reset_basement() -> void:
	basement_done.clear()
	switch_progress.clear()
	cooling_level = 0.0
	emergency_disabled = false
	_switch_order_idx = -1
	items_collected["KEY"] = false
	for k in opened_doors.keys():
		if String(k).contains("LaboratoryInterior"):
			opened_doors.erase(k)

func is_cooling_active() -> bool:
	return basement_done.get("cooling", false)

func reset_state() -> void:
	# general
	lab_door_is_open = false
	opened_doors.clear()
	fragments_collected = []
	load_database()
	
	# computadora y terminal
	computer_has_battery = false
	has_instructor = false
	instructor_collected = false
	instruction_file_used = false
	password_hint_shown = false
	computer_has_booted = false
	computer_logged_in = false
	computer_unlocked_permanent = false
	phoenix_viewed = false
	omega_decrypted = false
	load_filesystem()
	omega_acceleration_triggered = false
	degradation_speed_multiplier = 0.5
	degradation_elapsed = 0.0
	if glitch_timer and is_instance_valid(glitch_timer):
		glitch_timer.stop()
	
	# inventario y laboratorio
	current_inventory_icon = null
	current_item_id = ""
	key_code = []
	
	# niveles
	level2_unlocked = false
	generator_pieces = { "A": false, "B": false, "C": false }
	items_collected = { "A": false, "B": false, "C": false }
	lab_door_powered = false
	generator_repaired = false
	chain_auth = { "terminal_1": false, "terminal_2": false, "terminal_3": false }
	terminal_lock_until.clear()
	photo_lots = []
	reset_basement()
	
	# audio
	stop_ending_ambient(1.5)
	if generator_tween and generator_tween.is_valid():
		generator_tween.kill()
	if generator_player:
		generator_player.stop()
		generator_player.volume_db = GEN_DB_SILENT
	generator_in_workshop = true
	change_music(MENU_MUSIC)

func continue_ambient(source: AudioStreamPlayer) -> void:
	if source == null or source.stream == null or not source.playing:
		return
	var stream := source.stream
	if "loop" in stream:
		stream.loop = true
	
	if ending_ambient == null or not is_instance_valid(ending_ambient):
		ending_ambient = AudioStreamPlayer.new()
		add_child(ending_ambient)
		ending_ambient.finished.connect(ending_ambient.play)
	
	ending_ambient.stream = stream
	ending_ambient.bus = source.bus
	ending_ambient.volume_db = source.volume_db
	var pos := source.get_playback_position()
	source.stop()
	ending_ambient.play(pos)

func stop_ending_ambient(duration: float = 1.5) -> void:
	if ending_ambient == null or not is_instance_valid(ending_ambient):
		return
	var p := ending_ambient
	ending_ambient = null
	var tw := create_tween()
	tw.tween_property(p, "volume_db", -80.0, duration)
	tw.tween_callback(p.queue_free)

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_database()
	load_filesystem()
	background_music()
	unlock_audio()
	print("Fragmentos cargados: ", fragments_database.size())
	
	generator_player = AudioStreamPlayer.new()
	add_child(generator_player)
	var gen_stream = load("res://assets/sound/effects/electric_generator.mp3")
	if gen_stream is AudioStreamMP3:
		gen_stream.loop = true
	generator_player.stream = gen_stream
	generator_player.bus = "SFX"
	generator_player.volume_db = GEN_DB_SILENT
