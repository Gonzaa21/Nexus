extends CanvasLayer

const FADE_IN_DURATION := 1.2
var _fade_tw: Tween

const FONT := preload("res://assets/fonts/Silkscreen-Regular.ttf")
const VIEW := Vector2(480, 272)
const BAR_H := 136.0
const FEED_DATE := "06/09/2025"
const CUT_TEXT := "07/09/2025  03:47 AM"

# Reloj del feed (minutos desde las 00:00).
const CLOCK_START := 494.0 # 08:14 AM
const CLOCK_END := 510.0   # 08:30 AM
const CLOCK_DELAY := 1.5
const CLOCK_DURATION := 8.0

# Momentos de la cinemática. Coincidir con la animación "intro".
const T_FEED_ON := 1.5  # aparece el feed (plaza de día)
const T_JUMP := 9.5     # salto a 03:47 AM (plaza de noche)
const T_BLACK := 12.3   # corte a negro y apertura de las barras

const DEBUG := false

const FIGURES_VANISH_AT := T_BLACK

const SUSPENSE_START_DB := 0.0
const SUSPENSE_PEAK_DB := 10.0
const SUSPENSE_RISE := 1.4

# --- Figuras ---------------------------------------------------------------

const LABEL_MARGIN := Vector2(16.0, 12.0) 
const ANIM_WALK := {
	"up": "walk_up",
	"down": "walk_down",
	"left": "walk_left",
	"right": "walk_right",
}
const ANIM_LOOK := "look"
const SPEED_MIN := 12.0
const SPEED_MAX := 24.0
const USE_TINTS := true
const TINTS := [
	Color(1.0, 1.0, 1.0),
	Color(0.953, 0.904, 0.904, 1.0),
	Color(0.877, 0.939, 0.908, 1.0),
	Color(0.917, 0.917, 1.0, 1.0),
	Color(1.0, 0.933, 0.789, 1.0),
	Color(0.949, 0.909, 0.974, 1.0),
]

@export var variants: Array[SpriteFrames] = []

@onready var background: ColorRect = $Background
@onready var _fade_overlay: ColorRect = $ColorRect
@onready var plaza_day := get_node_or_null("PlazaDia") as TextureRect
@onready var plaza_night := get_node_or_null("PlazaNoche") as TextureRect
@onready var routes_node := get_node_or_null("Routes") as Node2D            # Line2D con los recorridos
@onready var cctv := get_node_or_null("Cctv") as ColorRect                  # opcional: filtro de cámara
@onready var figures: Node2D = $Figures
@onready var marco: TextureRect = $Marco
@onready var timestamp: Label = $Timestamp
@onready var glitch: ColorRect = $Glitch
@onready var bar_up: ColorRect = $BarUp
@onready var bar_down: ColorRect = $BarDown
@onready var anim: AnimationPlayer = $AnimationPlayer
@onready var ambient: AudioStreamPlayer = $AudioStreamPlayer
@onready var static_sfx: AudioStreamPlayer = $AudioStreamPlayer2
@onready var hum: AudioStreamPlayer = $AudioStreamPlayer3
@onready var suspense := get_node_or_null("Suspense") as AudioStreamPlayer
var suspense_offset_db := 0.0

var _clock_running := true
var _walking := true
var _walkers: Array[Dictionary] = []

@export var clock_minutes: float = CLOCK_START:
	set(value):
		clock_minutes = value
		if is_node_ready() and _clock_running:
			_refresh_clock()

func _ready() -> void:
	print("[StartingCinematic] _ready -> current_scene: ", get_tree().current_scene)
	layer = 100
	_ensure_fade_overlay()
	_fade_overlay.color.a = 1.0
	for p in [ambient, static_sfx, hum, suspense]:
		p.bus = "SFX"
	_layout()
	_style_label(timestamp)
	_fix_draw_order()
	timestamp.position = LABEL_MARGIN
	_start_figures()
	_build_marco_placeholder()
	_reset_state()
	_refresh_clock()
	
	if get_tree().current_scene == self:
		run_sequence()

func run_sequence() -> void:
	if not anim.has_animation("intro"):
		push_warning("StartingCinematic: falta la animación 'intro'.")
		return
	_drop_script_tracks()
	clock_minutes = CLOCK_START
	
	var clock_tw := create_tween()
	clock_tw.tween_interval(CLOCK_DELAY)
	clock_tw.tween_property(self, "clock_minutes", CLOCK_END, CLOCK_DURATION)
	
	var phase_tw := create_tween()
	phase_tw.tween_interval(T_FEED_ON)
	phase_tw.tween_callback(_set_phase.bind("day"))
	phase_tw.tween_interval(T_JUMP - T_FEED_ON)
	phase_tw.tween_callback(_set_phase.bind("night"))
	phase_tw.tween_interval(T_BLACK - T_JUMP)
	phase_tw.tween_callback(_set_phase.bind("off"))
	
	var vanish_tw := create_tween()
	vanish_tw.tween_interval(FIGURES_VANISH_AT)
	vanish_tw.tween_callback(func(): figures.visible = false)
	
	GameManager.lower_background_music(-40.0, 0.5)
	anim.play("intro")
	await anim.animation_finished

func _set_phase(phase: String) -> void:
	if plaza_day:
		plaza_day.visible = (phase == "day")
	if plaza_night:
		plaza_night.visible = (phase == "night")
	if cctv:
		cctv.visible = (phase != "off")
	figures.visible = (phase == "day" or phase == "night")
	if phase == "day":
		_fade_in_screen(FADE_IN_DURATION)
	if DEBUG:
		print("[Cinemática] fase = ", phase, "  caminantes = ", _walkers.size())

func _drop_script_tracks() -> void:
	var a := anim.get_animation("intro")
	for path in [".:clock_minutes", "PlazaDia:visible", "PlazaNoche:visible", "Figures:visible"]:
		var idx := a.find_track(NodePath(path), Animation.TYPE_VALUE)
		while idx != -1:
			a.remove_track(idx)
			idx = a.find_track(NodePath(path), Animation.TYPE_VALUE)

func _ensure_fade_overlay() -> void:
	if _fade_overlay == null:
		_fade_overlay = ColorRect.new()
		_fade_overlay.name = "FadeOverlay"
		add_child(_fade_overlay)
	_fade_overlay.color = Color(0.0, 0.0, 0.0, 1.0)
	_fade_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if bar_up and bar_up.get_parent() == self:
		move_child(_fade_overlay, bar_up.get_index())

func _fade_in_screen(duration: float) -> void:
	_ensure_fade_overlay()
	if _fade_tw and _fade_tw.is_valid():
		_fade_tw.kill()
	_fade_overlay.visible = true
	_fade_overlay.color.a = 1.0
	_fade_tw = create_tween()
	_fade_tw.tween_property(_fade_overlay, "color:a", 0.0, duration)
	_fade_tw.tween_callback(func() -> void:
		_fade_overlay.visible = false
	)


# ---------------------------------------------------------------- layout


#func _fix_draw_order() -> void:
	#move_child(glitch, marco.get_index())

func _fix_draw_order() -> void:
	var order: Array = [background, plaza_day, plaza_night, figures, marco, timestamp, glitch, cctv, _fade_overlay, bar_up, bar_down]
	var i := 0
	for n in order:
		if n != null and n.get_parent() == self:
			move_child(n, i)
			i += 1

func _layout() -> void:
	for c in [background, marco, glitch]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		
	if cctv:
		cctv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cctv.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		
	for tex in [plaza_day, plaza_night]:
		if tex == null:
			continue
		tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.stretch_mode = TextureRect.STRETCH_SCALE
		tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	
	for bar in [bar_up, bar_down]:
		bar.color = Color.BLACK
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.set_anchors_preset(Control.PRESET_TOP_LEFT)
		bar.offset_left = 0.0
		bar.offset_top = 0.0
		bar.offset_right = 0.0
		bar.offset_bottom = 0.0
		bar.size = Vector2(VIEW.x, BAR_H)
	
	bar_up.position = Vector2(0, -BAR_H - 2.0)
	bar_down.position = Vector2(0, VIEW.y + 2.0)

func _reset_state() -> void:
	_fade_overlay.visible = true
	background.visible = true
	background.color = Color.BLACK
	for tex in [plaza_day, plaza_night, cctv]:
		if tex:
			tex.visible = false
	figures.visible = false
	marco.visible = false
	timestamp.visible = false
	var mat := glitch.material as ShaderMaterial
	if mat:
		mat.set_shader_parameter("intensity", 0.0)

func _style_label(l: Label) -> void:
	l.add_theme_font_override("font", FONT)
	l.add_theme_font_size_override("font_size", 8)
	l.add_theme_color_override("font_color", Color(0.9, 0.95, 0.9))
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.85)
	bg.content_margin_left = 4.0
	bg.content_margin_right = 4.0
	l.add_theme_stylebox_override("normal", bg)
	l.custom_minimum_size = Vector2.ZERO
	l.size = Vector2.ZERO
	l.reset_size()


# ---------------------------------------------------------------- timestamp


func _refresh_clock() -> void:
	var total := int(clock_minutes)
	var h24 := floori(total / 60.0) % 24
	var minutes := total % 60
	var suffix := "AM" if h24 < 12 else "PM"
	var h12 := h24 % 12
	if h12 == 0:
		h12 = 12
	timestamp.text = "%s  %02d:%02d %s" % [FEED_DATE, h12, minutes, suffix]

func jump_timestamp() -> void:
	_clock_running = false
	timestamp.text = CUT_TEXT


# ---------------------------------------------------------------- figuras


func _start_figures() -> void:
	figures.y_sort_enabled = true
	var route_lines: Array[Line2D] = []
	if routes_node:
		routes_node.visible = false # solo se ve en el editor
		for c in routes_node.get_children():
			var l := c as Line2D
			if l and l.get_point_count() >= 2:
				route_lines.append(l)
	if route_lines.is_empty():
		push_warning("Faltan rutas: agregá un Node2D 'Routes' con Line2D hijos (2 o más puntos). Las figuras quedan quietas.")
		
	var rng := RandomNumberGenerator.new()
	rng.seed = 247
	var i := 0
	for f in figures.get_children():
		var s := f as AnimatedSprite2D
		if s == null:
			continue
		if not variants.is_empty():
			s.sprite_frames = variants[i % variants.size()]
		if s.sprite_frames == null or not s.sprite_frames.has_animation(ANIM_LOOK):
			push_warning("La figura '%s' necesita la animación '%s'." % [s.name, ANIM_LOOK])
			i += 1
			continue
		if USE_TINTS:
			s.modulate = TINTS[i % TINTS.size()]
		s.speed_scale = rng.randf_range(0.85, 1.15)
		if route_lines.is_empty():
			s.play(ANIM_LOOK)
			i += 1
			continue
		
		var line := route_lines[i % route_lines.size()]
		var pts := PackedVector2Array()
		for p in line.points:
			pts.append(line.to_global(p))
		var seg := rng.randi() % (pts.size() - 1)
		s.global_position = pts[seg].lerp(pts[seg + 1], rng.randf())
		var forward := rng.randf() > 0.5
		_walkers.append({
			"sprite": s,
			"pts": pts,
			"target": (seg + 1) if forward else seg,
			"step": 1 if forward else -1,
			"speed": rng.randf_range(SPEED_MIN, SPEED_MAX),
			"dir": "",
		})
		i += 1

func _process(delta: float) -> void:
	if not _walking:
		return
	for w in _walkers:
		_step_walker(w, delta)

func _step_walker(w: Dictionary, delta: float) -> void:
	var s: AnimatedSprite2D = w["sprite"]
	var pts: PackedVector2Array = w["pts"]
	var target: Vector2 = pts[int(w["target"])]
	var to_target := target - s.global_position
	var dist := to_target.length()
	var move := float(w["speed"]) * delta
	if dist <= move:
		s.global_position = target
		var next := int(w["target"]) + int(w["step"])
		if next < 0 or next >= pts.size():
			w["step"] = -int(w["step"])
			next = int(w["target"]) + int(w["step"])
		w["target"] = next
		return
	s.global_position += to_target / dist * move
	_play_walk(w, to_target)

func _play_walk(w: Dictionary, dir: Vector2) -> void:
	var key: String
	if absf(dir.x) > absf(dir.y):
		key = "right" if dir.x > 0.0 else "left"
	else:
		key = "down" if dir.y > 0.0 else "up"
	if w["dir"] == key:
		return
	w["dir"] = key
	var s: AnimatedSprite2D = w["sprite"]
	var anim_name: String = ANIM_WALK[key]
	if s.sprite_frames.has_animation(anim_name):
		s.flip_h = false
		s.play(anim_name)
	elif s.sprite_frames.has_animation("walk"):
		s.flip_h = (key == "left")
		s.play("walk")

func _look_at_camera() -> void:
	_walking = false
	for f in figures.get_children():
		var s := f as AnimatedSprite2D
		if s == null or s.sprite_frames == null or not s.sprite_frames.has_animation(ANIM_LOOK):
			continue
		s.flip_h = false
		s.speed_scale = 1.0
		s.play(ANIM_LOOK)


# ---------------------------------------------------------------- marco


func _build_marco_placeholder() -> void:
	if marco.texture != null:
		return
	
	var cam := Label.new()
	cam.text = "CAM 03 · PLAZA CENTRAL"
	_style_label(cam)
	marco.add_child(cam)
	cam.size = cam.get_combined_minimum_size()
	cam.position = Vector2(LABEL_MARGIN.x, VIEW.y - LABEL_MARGIN.y - cam.size.y)
	
	var rec := Label.new()
	rec.text = "● REC"
	_style_label(rec)
	rec.add_theme_color_override("font_color", Color(0.9, 0.2, 0.2))
	marco.add_child(rec)
	rec.size = rec.get_combined_minimum_size()
	rec.position = Vector2(VIEW.x - LABEL_MARGIN.x - rec.size.x, LABEL_MARGIN.y)
	
	var tw := create_tween().set_loops()
	tw.tween_property(rec, "modulate:a", 0.2, 0.5)
	tw.tween_property(rec, "modulate:a", 1.0, 0.5)


# ---------------------------------------------------------------- audio / eventos


func _play(p: AudioStreamPlayer) -> void:
	if p.stream:
		p.play()

func start_hum() -> void:
	hum.pitch_scale = 1.0
	_play(hum)

func start_ambience() -> void:
	_play(ambient)

func on_stare() -> void:
	_look_at_camera()
	ambient.stop()
	hum.stop()
	_start_suspense()

func play_static() -> void:
	_play(static_sfx)

func on_cut_to_black() -> void:
	static_sfx.stop()
	_stop_suspense()
	if hum.stream:
		hum.pitch_scale = 0.5
		hum.volume_db = -8.0
		hum.play()
		var tw := create_tween()
		tw.tween_property(hum, "volume_db", -80.0, 2.2)
		tw.tween_callback(hum.stop)

func _start_suspense() -> void:
	if suspense == null or suspense.stream == null:
		return
	if suspense.playing:
		return
	suspense.volume_db = SUSPENSE_START_DB + suspense_offset_db
	suspense.play()
	var tw := create_tween()
	tw.tween_interval(0.4)
	tw.tween_property(suspense, "volume_db", SUSPENSE_PEAK_DB + suspense_offset_db, SUSPENSE_RISE)

func _stop_suspense() -> void:
	if suspense == null or not suspense.playing:
		return
	var tw := create_tween()
	tw.tween_property(suspense, "volume_db", -80.0, 0.6)
	tw.tween_callback(suspense.stop)
