extends Area2D
enum PopupStyle { WARNING, DOCUMENT, DIARY, NOTES, DIALOGUE, IMAGE, FILE }

@export var fragment_id: String = ""
@export var popup_style: PopupStyle = PopupStyle.DOCUMENT 
@onready var sprite = $Sprite2D
@onready var icon = $CanvasLayer/TextureRect
@export var image_texture: Texture2D
@export var file_texture: Texture2D

var player_nearby: bool = false
var already_collected: bool = false

var collect_sound: AudioStream
var audio_player: AudioStreamPlayer

func _ready() -> void:
	if GameManager.has_fragment(fragment_id):
		already_collected = true
	setup_audio()

func setup_audio():
	audio_player = AudioStreamPlayer.new()
	add_child(audio_player)
	audio_player.volume_db = -8
	audio_player.bus = "SFX"
	
	collect_sound = load("res://assets/sound/effects/collect/paper_slide.mp3")

func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("player"):
		player_nearby = true
		if !already_collected: icon.visible = true

func _on_body_exited(body: Node2D) -> void:
	if body.is_in_group("player"):
		player_nearby = false
		icon.visible = false

func _process(_delta):
	if player_nearby and Input.is_action_just_pressed("interact"):
		interact()

func interact():
	if already_collected: return
	var success = GameManager.collect_fragment(fragment_id)
	if success:
		already_collected = true
		icon.visible = false
		sprite.modulate = Color(0, 0, 0, 0)
		
		if should_play_collect_sound():
			if collect_sound and audio_player:
				audio_player.stream = collect_sound
				audio_player.pitch_scale = randf_range(0.9, 1.05)
				audio_player.play()
		
		var popup_node_name = ""
		var is_diary = false
		
		match popup_style:
			PopupStyle.WARNING:
				popup_node_name = "FragmentPopupWarn"
			PopupStyle.DOCUMENT:
				popup_node_name = "FragmentPopupDoc"
				is_diary = false
			PopupStyle.DIARY:
				popup_node_name = "FragmentPopupDoc"
				is_diary = true
			PopupStyle.NOTES:
				popup_node_name = "FragmentPopupNotes"
			PopupStyle.DIALOGUE:
				var dialogue_popup = get_tree().current_scene.get_node_or_null("DialoguePopup")
				if dialogue_popup:
					dialogue_popup.show_fragment(fragment_id)
			PopupStyle.IMAGE:
				var image_popup = get_tree().current_scene.get_node_or_null("FragmentPopupPhoto")
				if image_popup: image_popup.show_photo(image_texture, [])
			PopupStyle.FILE:
				var file_popup = get_tree().current_scene.get_node_or_null("FragmentPopupFile")
				if file_popup:
					if file_popup.has_method("show_file"):
						file_popup.show_file(fragment_id, file_texture)
					elif file_popup.has_method("show_fragment"):
						file_popup.show_fragment(fragment_id, false, false)
		
		if popup_node_name != "":
			var popup = get_tree().current_scene.get_node_or_null(popup_node_name)
			if popup and popup.has_method("show_fragment"):
				if popup_node_name == "FragmentPopupDoc":
					var is_doc := popup_style == PopupStyle.DOCUMENT
					popup.show_fragment(fragment_id, is_diary, is_doc)
				else:
					popup.show_fragment(fragment_id, false, false)
				print("¡Fragmento recolectado! ID: ", fragment_id)

func should_play_collect_sound() -> bool:
	return (
		popup_style == PopupStyle.DOCUMENT
		or popup_style == PopupStyle.NOTES
		or popup_style == PopupStyle.IMAGE
		or popup_style == PopupStyle.DIARY
		or popup_style == PopupStyle.FILE
	)
