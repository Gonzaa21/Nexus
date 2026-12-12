extends Node

var next_spawn_id: String = ""
var input_locked := false
var intro_played: bool
var ending_chosen: String = ""


func reset_game() -> void:
	next_spawn_id = ""
	input_locked = false
	intro_played = false
	ending_chosen = ""
	
	GameManager.reset_state()
	
	AlarmManager.reset(false)
	AlarmManager.in_basement = false
	AlarmManager.time_left = 0.0
	
	ForestManager.reset_state()
	
	MorseManager.stop_transmission()
	MorseManager.generate_new_message()
