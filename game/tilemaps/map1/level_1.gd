extends Node2D

const CINEMATIC_SCENE := preload("res://game/cinematics/introduction/starting_cinematic.tscn")

func _ready() -> void:
	if Global.next_spawn_id != "":
		var spawn := get_node("SpawnOffice")
		$Player.global_position = spawn.global_position
		Global.next_spawn_id = ""

	if not Global.intro_played:
		Global.intro_played = true
		await _play_intro()

func _play_intro() -> void:
	Global.input_locked = true
	var player := get_tree().get_first_node_in_group("player")
	if player:
		player.set_process_input(false)
	
	var cine := CINEMATIC_SCENE.instantiate()
	add_child(cine)
	await cine.run_sequence()
	cine.queue_free()
	
	GameManager.restore_background_music()
	if is_instance_valid(player):
		player.set_process_input(true)
	Global.input_locked = false
