class_name GhostBehavior
extends Resource

enum Mode {
	IDLE_ONLY,
	RUN_PAST,
	FLASH,
	CHASE
}

@export var mode: Mode

@export var run_distance: float = 150.0
@export var detection_radius: float = 100.0

@export var run_speed: float = 80.0
@export var run_direction: Vector2 = Vector2.RIGHT

@export var flash_duration: float = 0.15

@export var chase_speed: float = 100.0
@export var chase_duration: float = 4.0 

@export var warning_time: float = 0.8

enum Trigger { PROXIMITY, TIMER, BEHIND }

@export var trigger: Trigger = Trigger.PROXIMITY

@export_group("Disparadores retardados")
@export var timer_min: float = 2.0
@export var timer_max: float = 5.0
@export var behind_walk_distance: float = 50.0
@export var flicker_chance: float = 0.3
@export var spawn_min_distance: float = 70.0
@export var spawn_max_distance: float = 150.0
