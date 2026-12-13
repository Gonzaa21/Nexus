extends CanvasLayer

@export var next_scene: String = "res://game/credits/credits.tscn"
@export var world_map: Texture2D
@export var total := 247
@export var final_count := 244
@export var count_duration := 9.0

const FONT := preload("res://assets/fonts/Silkscreen-Regular.ttf")
const CRT_SHADER := preload("res://game/fragments/popups/cctv.gdshader")

const TEXT_COLOR := Color(0.9, 0.95, 0.9)
const WARN_COLOR := Color(0.9, 0.3, 0.3)
const GLITCH_FROM := 190
const GLITCH_COLORS := [
	Color(0.9, 0.3, 0.3),
	Color(0.3, 0.9, 0.9),
	Color(1.0, 0.2, 1.0),
	Color(1.0, 1.0, 0.3),
	Color(1.0, 1.0, 1.0),
]
const CRT_GRAIN := 0.05
const CRT_ABERRATION := 0.0015

const MAP_SIZE := Vector2(400, 200)
# [nombre, latitud, longitud]. NEXUS-01 es la ciudad del jugador (ubicación provisoria, cámbiala).
const CITIES := [
	["NEXUS-01", -34.6, -58.4],
	["NEXUS-02", 47.4, 8.5],
	["NEXUS-03", 15.0, 121.5],
	["NEXUS-04", -9.9, 18.4],
	["NEXUS-05", -33.9, 148.2],
	["NEXUS-06", 43.7, -79.4],
]
const EDGES := [[0, 1], [0, 3], [0, 5], [1, 2], [1, 3], [1, 5], [2, 4], [3, 4]]

@onready var heartbeat: AudioStreamPlayer = $Heartbeat

var _world: Control
var _monitor: Control
var _box: VBoxContainer
var _header: Label
var _counter: Label
var _ecg: Ecg
var _map: Control
var _map_area: Control
var _map_draw: MapDraw
var _map_title: Label
var _line: ColorRect
var _static_rect: ColorRect
var _crt: ColorRect
var _crt_mat: ShaderMaterial
var _frame: Panel
var _dots: Array[ColorRect] = []
var _labels: Array[Label] = []

var _shown := 0
var _glitch_amount := 0.0
var _glitch_wait := 0.0
var _glitch_base_db := 0.0
var _beating := false
var _beat_timer := 0.0

func _ready() -> void:
	layer = 50
	Global.input_locked = true
	Global.pause_allowed = false
	_build_ui()
	
	var g := get_node_or_null("GlitchSfx") as AudioStreamPlayer
	if g: _glitch_base_db = g.volume_db
	
	GameManager.lower_background_music(-80.0, 1.5)
	var gen := GameManager.generator_player
	if gen and gen.playing:
		var tw := create_tween()
		tw.tween_property(gen, "volume_db", -80.0, 2.0)
		tw.tween_callback(gen.stop)
	
	heartbeat.bus = "SFX"
	_play_sequence()


# ---------------------------------------------------------------- audio (helpers)


func _sfx(node_name: String, pitch := 1.0, bus := "SFX") -> void:
	var p := get_node_or_null(node_name) as AudioStreamPlayer
	if p == null or p.stream == null:
		return
	p.bus = bus
	p.pitch_scale = pitch
	p.play()

func _start_loop(node_name: String, bus := "SFX", fade_in := 0.0) -> void:
	var p := get_node_or_null(node_name) as AudioStreamPlayer
	if p == null or p.stream == null:
		return
	p.bus = bus
	if not p.finished.is_connected(p.play):
		p.finished.connect(p.play)
	var target := p.volume_db
	if fade_in > 0.0:
		p.volume_db = -60.0
		p.play()
		create_tween().tween_property(p, "volume_db", target, fade_in)
	else:
		p.play()

func _fade_out_sfx(node_name: String, duration: float) -> void:
	var p := get_node_or_null(node_name) as AudioStreamPlayer
	if p == null or not p.playing:
		return
	var tw := create_tween()
	tw.tween_property(p, "volume_db", -80.0, duration)
	tw.tween_callback(p.stop)

func _glitch_sfx() -> void:
	var g := get_node_or_null("GlitchSfx") as AudioStreamPlayer
	if g == null or g.stream == null:
		return
	g.bus = "SFX"
	g.volume_db = _glitch_base_db - (1.0 - _glitch_amount) * 14.0
	g.pitch_scale = randf_range(0.8, 1.3)
	g.play()


# ---------------------------------------------------------------- construcción


func _build_ui() -> void:
	var vp := get_viewport().get_visible_rect().size
	
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	
	_world = _full_rect(self)
	
	# Fase 1: monitor vital (ECG detrás del contador)
	_monitor = _full_rect(_world)
	_ecg = Ecg.new()
	_ecg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_monitor.add_child(_ecg)
	_ecg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	
	_box = VBoxContainer.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_box.add_theme_constant_override("separation", 6)
	_monitor.add_child(_box)
	_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_header = _make_label("SEÑALES VITALES", 8, TEXT_COLOR, _box)
	_counter = _make_label("000 / %d" % total, 16, TEXT_COLOR, _box)
	for l in [_header, _counter]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.modulate.a = 0.0
	
	# Fase 2: mapa
	_build_map(vp)
	
	# Efectos de transición (encima de las dos fases)
	_line = ColorRect.new()
	_line.color = Color.WHITE
	_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_line.visible = false
	_world.add_child(_line)
	
	_static_rect = ColorRect.new()
	_static_rect.color = Color.WHITE
	_static_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_static_rect.visible = false
	_world.add_child(_static_rect)
	_static_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	
	# Filtro de monitor viejo: afecta todo lo de arriba
	_crt = ColorRect.new()
	_crt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_crt)
	_crt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_crt_mat = ShaderMaterial.new()
	_crt_mat.shader = CRT_SHADER
	_crt.material = _crt_mat
	
	# Marco: va encima del filtro para que no se deforme
	_frame = Panel.new()
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.border_color = Color(0.014, 0.014, 0.014, 1.0)
	sb.set_border_width_all(8)
	sb.set_corner_radius_all(28)
	_frame.add_theme_stylebox_override("panel", sb)
	add_child(_frame)
	_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _build_map(vp: Vector2) -> void:
	_map = _full_rect(_world)
	_map.hide()
	
	_map_area = Control.new()
	_map_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map.add_child(_map_area)
	_map_area.size = MAP_SIZE
	_map_area.position = (vp - MAP_SIZE) * 0.5
	_map_area.pivot_offset = MAP_SIZE * 0.5
	
	if world_map:
		var tex := TextureRect.new()
		tex.texture = world_map
		tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.stretch_mode = TextureRect.STRETCH_SCALE
		tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tex.modulate = Color(0.6, 0.85, 0.7, 0.75)
		tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_map_area.add_child(tex)
		tex.size = MAP_SIZE
	
	var pts := PackedVector2Array()
	for c in CITIES:
		pts.append(_geo_to_map(c[1], c[2]))
	
	_map_draw = MapDraw.new()
	_map_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_area.add_child(_map_draw)
	_map_draw.size = MAP_SIZE
	_map_draw.points = pts
	_map_draw.edges = EDGES
	_map_draw.alive.resize(CITIES.size())
	_map_draw.alive.fill(true)
	
	for i in CITIES.size():
		var dot := ColorRect.new()
		dot.color = TEXT_COLOR
		dot.size = Vector2(3, 3)
		dot.position = pts[i] - dot.size * 0.5
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot.visible = false
		_map_area.add_child(dot)
		_dots.append(dot)
		
		var lab := _make_label(CITIES[i][0], 6, TEXT_COLOR, _map_area)
		lab.position = pts[i] + Vector2(5, -5)
		lab.visible = false
		_labels.append(lab)
	
	_map_title = _make_label("RED NEXUS · NODOS", 6, TEXT_COLOR, _map)
	_map_title.position = _map_area.position + Vector2(0, -14)
	_map_title.modulate.a = 0.7

func _full_rect(parent: Node) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return c

func _make_label(text: String, size: int, color: Color, parent: Node) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", FONT)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l

func _geo_to_map(lat: float, lon: float) -> Vector2:
	return Vector2((lon + 180.0) / 360.0 * MAP_SIZE.x, (90.0 - lat) / 180.0 * MAP_SIZE.y)

func _crt_param(param: String, value: float) -> void:
	_crt_mat.set_shader_parameter(param, value)


# ---------------------------------------------------------------- secuencia


func _play_sequence() -> void:
	# 1) Negro y silencio, luego el monitor se enciende
	await get_tree().create_timer(4.0).timeout
	await _power_on()
	_start_loop("HumSfx")
	
	# 2) Contador con latidos y ECG
	_beating = true
	_beat_timer = 0.3
	var tw := create_tween()
	tw.tween_property(_header, "modulate:a", 1.0, 1.0)
	tw.parallel().tween_property(_counter, "modulate:a", 1.0, 1.0)
	tw.tween_method(_set_count, 0, final_count, count_duration)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await tw.finished
	await get_tree().create_timer(1.8).timeout
	
	# 3) Corte: latido fuera, línea plana, número fijo en rojo
	_beating = false
	_glitch_amount = 0.0
	_reset_counter_look()
	_counter.add_theme_color_override("font_color", WARN_COLOR)
	_ecg.amplitude = Ecg.BASE_AMPLITUDE
	_crt_param("aberration", CRT_ABERRATION)
	_start_loop("RingSfx")
	await get_tree().create_timer(1.8).timeout
	
	# 4) El glitch hace de transición hacia el mapa
	await _transition_to_map()
	await _run_map()
	_finish()

func _power_on() -> void:
	_sfx("PowerOnSfx")
	var vp := get_viewport().get_visible_rect().size
	_line.show()
	_line.size = Vector2(vp.x, 2.0)
	_line.position = Vector2(0.0, vp.y * 0.5 - 1.0)
	_line.pivot_offset = _line.size * 0.5
	_line.scale = Vector2(0.0, 1.0)
	_line.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_property(_line, "scale:x", 1.0, 0.35)\
		.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_property(_line, "scale:y", vp.y * 0.5, 0.2)
	tw.tween_property(_line, "modulate:a", 0.0, 0.5)
	await tw.finished
	_line.hide()

func _transition_to_map() -> void:
	_sfx("StaticSfx")
	_fade_out_sfx("RingSfx", 0.2)
	_fade_out_sfx("HumSfx", 0.6) 
	_static_rect.show()
	_crt_param("grain", 0.35)
	_crt_param("aberration", 0.01)
	var t := 0.0
	while t < 0.7:
		_static_rect.color = Color(1, 1, 1, randf_range(0.2, 0.9))
		if t >= 0.35 and _monitor.visible:
			_monitor.hide()
		var step := randf_range(0.03, 0.07)
		await get_tree().create_timer(step).timeout
		t += step
	_static_rect.hide()
	_crt_param("grain", CRT_GRAIN)
	_crt_param("aberration", CRT_ABERRATION)

func _run_map() -> void:
	_map.show()
	_map.modulate.a = 0.0
	_start_loop("Ambient", "Music", 3.0) 
	
	# Zoom muy lento durante toda la fase (quítalo si el texto se ve borroso)
	create_tween().tween_property(_map_area, "scale", Vector2(1.05, 1.05), 14.0)
	
	var fade := create_tween()
	fade.tween_property(_map, "modulate:a", 1.0, 0.6)
	await fade.finished
	
	for i in CITIES.size():
		_dots[i].show()
		_labels[i].show()
		_sfx("PingSfx", 1.0 + 0.1 * i) 
		await get_tree().create_timer(0.35).timeout
	
	_sfx("NetworkSfx")
	var links := create_tween()
	links.tween_property(_map_draw, "edge_alpha", 1.0, 1.2)
	await links.finished
	await get_tree().create_timer(1.5).timeout
	
	await _drop_city(0)
	await get_tree().create_timer(3.5).timeout
	
	var out := create_tween()
	out.tween_property(_map, "modulate:a", 0.0, 1.5)
	await out.finished
	await get_tree().create_timer(7.0).timeout

func _drop_city(i: int) -> void:
	_sfx("StutterSfx")
	# La señal de la ciudad parpadea y se pierde
	for n in 5:
		_dots[i].visible = not _dots[i].visible
		await get_tree().create_timer(0.08).timeout
	_dots[i].hide()
	_map_draw.kill(i)
	_labels[i].text = "%s ····· SIN SEÑAL" % CITIES[i][0]
	_labels[i].add_theme_color_override("font_color", WARN_COLOR)
	_sfx("LostSfx")
	_sfx("SwellSfx")
	
	# Todas las demás reaccionan en el mismo instante
	var tw := create_tween().set_parallel(true)
	for j in CITIES.size():
		if j == i:
			continue
		_dots[j].modulate = Color(3, 3, 3, 1)
		_labels[j].modulate = Color(3, 3, 3, 1)
		tw.tween_property(_dots[j], "modulate", Color.WHITE, 0.7)
		tw.tween_property(_labels[j], "modulate", Color.WHITE, 0.7)
	await tw.finished


# ---------------------------------------------------------------- contador y latidos


func _set_count(v) -> void:
	_shown = int(v)
	_glitch_amount = clampf(inverse_lerp(float(GLITCH_FROM), float(final_count), float(_shown)), 0.0, 1.0)
	_counter.text = "%03d / %d" % [_shown, total]

func _reset_counter_look() -> void:
	_counter.add_theme_color_override("font_color", TEXT_COLOR)
	_counter.rotation = 0.0
	_counter.text = "%03d / %d" % [_shown, total]

func _process(delta: float) -> void:
	if _beating:
		_beat_timer -= delta
		if _beat_timer <= 0.0:
			var p := clampf(float(_shown) / float(final_count), 0.0, 1.0)
			_beat_timer = lerpf(1.1, 0.55, p)
			_beat(p)
	
	if _glitch_amount <= 0.0:
		return
	_glitch_wait -= delta
	if _glitch_wait > 0.0:
		return
	_glitch_wait = randf_range(0.04, 0.16)
	_counter.pivot_offset = _counter.size * 0.5
	
	if randf() > _glitch_amount:
		_reset_counter_look()
		_ecg.amplitude = Ecg.BASE_AMPLITUDE
		_crt_param("aberration", CRT_ABERRATION)
		return
	
	_counter.add_theme_color_override("font_color", GLITCH_COLORS.pick_random())
	_counter.rotation = randf_range(-0.06, 0.06)
	if randf() < 0.4:
		_counter.text = "%03d / %d" % [randi_range(0, 999), total]
	else:
		_counter.text = "%03d / %d" % [_shown, total]
	_ecg.amplitude = Ecg.BASE_AMPLITUDE * (1.0 + randf() * _glitch_amount)
	_crt_param("aberration", CRT_ABERRATION + randf() * 0.008 * _glitch_amount)
	if randf() < 0.6: _glitch_sfx()

func _beat(p: float) -> void:
	if heartbeat.stream:
		heartbeat.volume_db = lerpf(-24.0, -8.0, p)
		heartbeat.pitch_scale = 1.0 + 0.25 * p
		heartbeat.play()
	_sfx("BlipSfx", 1.0 + 0.15 * p)
	_ecg.pulse()

func _finish() -> void:
	Global.input_locked = false
	GameManager.continue_ambient(get_node_or_null("Ambient") as AudioStreamPlayer)
	if next_scene != "" and ResourceLoader.exists(next_scene):
		TransitionEffect.fade_to_scene(next_scene)
	else:
		push_warning("EndingGood: next_scene no existe todavía (%s)" % next_scene)


# ---------------------------------------------------------------- clases auxiliares


class Ecg extends Control:
	const BASE_AMPLITUDE := 36.0
	const POINTS := 240
	const STEP := 1.0 / 50.0
	const BEAT := [0.0, 0.1, 0.18, 0.1, 0.0, -0.12, -0.3, 0.9, 1.0, -0.45,
		-0.1, 0.0, 0.0, 0.08, 0.2, 0.28, 0.2, 0.08, 0.0]
	
	var amplitude := BASE_AMPLITUDE
	var line_color := Color(0.9, 0.95, 0.9, 0.35)
	var _samples := PackedFloat32Array()
	var _queue: Array = []
	var _acc := 0.0
	
	func _init() -> void:
		_samples.resize(POINTS)
		_samples.fill(0.0)
	
	func pulse() -> void:
		_queue.append_array(BEAT)
	
	func _process(delta: float) -> void:
		_acc += delta
		var moved := false
		while _acc >= STEP:
			_acc -= STEP
			_samples.remove_at(0)
			_samples.append(float(_queue.pop_front()) if not _queue.is_empty() else 0.0)
			moved = true
		if moved:
			queue_redraw()
	
	func _draw() -> void:
		var pts := PackedVector2Array()
		var cy := size.y * 0.5
		for i in POINTS:
			pts.append(Vector2(size.x * i / float(POINTS - 1), cy - _samples[i] * amplitude))
		draw_polyline(pts, line_color, 1.0)

class MapDraw extends Control:
	var points := PackedVector2Array()
	var edges: Array = []
	var alive: Array = []
	var grid_color := Color(0.9, 0.95, 0.9, 0.10)
	var link_color := Color(0.9, 0.95, 0.9, 0.5)
	var edge_alpha := 0.0:
		set(v):
			edge_alpha = v
			queue_redraw()
	
	func kill(i: int) -> void:
		alive[i] = false
		queue_redraw()
	
	func _draw() -> void:
		for lon in range(-180, 181, 30):
			var x := (lon + 180.0) / 360.0 * size.x
			draw_line(Vector2(x, 0.0), Vector2(x, size.y), grid_color, 1.0)
		for lat in range(-90, 91, 30):
			var y := (90.0 - lat) / 180.0 * size.y
			draw_line(Vector2(0.0, y), Vector2(size.x, y), grid_color, 1.0)
		
		var c := link_color
		c.a *= edge_alpha
		for e in edges:
			if alive[e[0]] and alive[e[1]]:
				draw_line(points[e[0]], points[e[1]], c, 1.0)
