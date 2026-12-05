@tool
extends EditorScript

const LENGTH := 14.5
const VIEW_H := 272.0
const BAR_H := 136.0


func _run() -> void:
	var root := get_scene()
	if root == null or root.name != "StartingCinematic":
		push_error("Abrí starting_cinematic.tscn como escena activa y volvé a ejecutar.")
		return
	if not (root.get_node_or_null("Background") is ColorRect):
		push_error("Background tiene que ser un ColorRect (clic derecho > Cambiar tipo).")
		return
	var glitch := root.get_node_or_null("Glitch") as ColorRect
	var mat := (glitch.material as ShaderMaterial) if glitch else null
	if mat == null or mat.shader == null:
		push_error("Glitch necesita un ShaderMaterial con glitch.gdshader asignado.")
		return
	var player := root.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if player == null:
		push_error("No encuentro el AnimationPlayer.")
		return

	var a := Animation.new()
	a.length = LENGTH
	var feed := Color(0.17, 0.2, 0.22)
	var night := Color(0.1, 0.04, 0.18)

	# --- visibilidad por tramos (discretas)
	_value(a, "Background:visible", [[0.0, true], [12.3, false]], true)
	_value(a, "Marco:visible", [[0.0, false], [1.5, true], [12.3, false]], true)
	_value(a, "Timestamp:visible", [[0.0, false], [1.5, true], [12.3, false]], true)

	# --- color del fondo (se ve solo si no cargaste las imágenes de la plaza)
	_value(a, "Background:color", [
		[0.0, Color.BLACK], [1.4, Color.BLACK], [1.5, feed],
		[9.4, feed], [9.5, night]])

	# --- glitch
	_value(a, "Glitch:material:shader_parameter/intensity", [
		[0.0, 0.0], [9.45, 0.0], [9.5, 1.0], [9.7, 0.3], [9.9, 0.9],
		[10.3, 0.25], [12.0, 0.15], [12.3, 0.0]])

	# --- barras: cierran de golpe a los 12.3 dejando una línea de 2 px y se abren
	_value(a, "BarUp:position:y", [
		[0.0, -BAR_H - 2.0], [12.29, -BAR_H - 2.0], [12.3, -1.0],
		[12.5, -1.0], [14.5, -BAR_H - 1.0]])
	_value(a, "BarDown:position:y", [
		[0.0, VIEW_H + 2.0], [12.29, VIEW_H + 2.0], [12.3, BAR_H + 1.0],
		[12.5, BAR_H + 1.0], [14.5, VIEW_H + 1.0]])

	# --- llamadas a funciones del script
	_call(a, [
		[0.0, "start_hum"],
		[1.5, "start_ambience"],
		[6.5, "on_stare"],
		[9.3, "play_static"],
		[9.5, "jump_timestamp"],
		[12.3, "on_cut_to_black"]])

	var lib: AnimationLibrary
	if player.has_animation_library(""):
		lib = player.get_animation_library("")
	else:
		lib = AnimationLibrary.new()
		player.add_animation_library("", lib)
	if lib.has_animation("intro"):
		lib.remove_animation("intro")
	lib.add_animation("intro", a)
	EditorInterface.save_scene()
	print("Animación 'intro' generada con %d pistas y escena guardada." % a.get_track_count())


func _value(a: Animation, path: String, keys: Array, discrete: bool = false) -> void:
	var t := a.add_track(Animation.TYPE_VALUE)
	a.track_set_path(t, NodePath(path))
	if discrete:
		a.value_track_set_update_mode(t, Animation.UPDATE_DISCRETE)
		a.track_set_interpolation_type(t, Animation.INTERPOLATION_NEAREST)
	for k in keys:
		a.track_insert_key(t, k[0], k[1])


func _call(a: Animation, keys: Array) -> void:
	var t := a.add_track(Animation.TYPE_METHOD)
	a.track_set_path(t, NodePath("."))
	for k in keys:
		a.track_insert_key(t, k[0], {"method": k[1], "args": []})
