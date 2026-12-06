extends Control

@export_file("*.tscn") var escena_carrera: String = "res://zona_c.tscn"

@onready var btn_jugar: Button = get_node_or_null("MargenUI/VBoxIzquierda/VBoxBotones/BtnJugar")
@onready var btn_dos_j: Button = get_node_or_null("MargenUI/VBoxIzquierda/VBoxBotones/BtnDosJugadores")
@onready var btn_salir: Button = get_node_or_null("MargenUI/VBoxIzquierda/VBoxBotones/BtnSalir")
@onready var audio_ui: AudioStreamPlayer = get_node_or_null("AudioUI")

const FUENTE_UI := preload("res://fuentes/ChakraPetch-SemiBold.ttf")

var musica_lobby: AudioStreamPlayer = null
var _cambiando_escena: bool = false

func _ready() -> void:
	get_tree().paused = false
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	ConfigJuego.dos_jugadores = false
	ConfigJuego.ganador = 0
	_iniciar_musica_lobby()

	if btn_jugar:
		btn_jugar.pivot_offset = btn_jugar.size / 2.0
		btn_jugar.pressed.connect(_on_btn_jugar_pressed)
		btn_jugar.mouse_entered.connect(_on_btn_mouse_entered.bind(btn_jugar))
		btn_jugar.mouse_exited.connect(_on_btn_mouse_exited.bind(btn_jugar))
	
	if btn_dos_j:
		btn_dos_j.pivot_offset = btn_dos_j.size / 2.0
		btn_dos_j.pressed.connect(_on_btn_dos_j_pressed)
		btn_dos_j.mouse_entered.connect(_on_btn_mouse_entered.bind(btn_dos_j))
		btn_dos_j.mouse_exited.connect(_on_btn_mouse_exited.bind(btn_dos_j))

	if btn_salir:
		if OS.has_feature("web"):
			btn_salir.visible = false
		else:
			btn_salir.pivot_offset = btn_salir.size / 2.0
			btn_salir.pressed.connect(_on_btn_salir_pressed)
			btn_salir.mouse_entered.connect(_on_btn_mouse_entered.bind(btn_salir))
			btn_salir.mouse_exited.connect(_on_btn_mouse_exited.bind(btn_salir))

	# Control de volumen de música compacto en Lobby
	var vbox_botones := get_node_or_null("MargenUI/VBoxIzquierda/VBoxBotones")
	if vbox_botones:
		var hbox_vol := HBoxContainer.new()
		hbox_vol.custom_minimum_size = Vector2(205, 24)
		hbox_vol.alignment = BoxContainer.ALIGNMENT_BEGIN
		hbox_vol.add_theme_constant_override("separation", 8)
		
		var l_vol := Label.new()
		l_vol.text = "🎵 MÚSICA"
		l_vol.add_theme_font_override("font", FUENTE_UI)
		l_vol.add_theme_font_size_override("font_size", 12)
		l_vol.add_theme_color_override("font_color", Color("#00E5FF"))
		hbox_vol.add_child(l_vol)
		
		var slider_vol := HSlider.new()
		slider_vol.min_value = 0.0
		slider_vol.max_value = 1.0
		slider_vol.step = 0.05
		slider_vol.value = ConfigJuego.volumen_musica
		slider_vol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider_vol.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hbox_vol.add_child(slider_vol)
		
		var l_pct := Label.new()
		l_pct.text = "%d%%" % int(round(ConfigJuego.volumen_musica * 100.0))
		l_pct.add_theme_font_override("font", FUENTE_UI)
		l_pct.add_theme_font_size_override("font_size", 12)
		l_pct.add_theme_color_override("font_color", Color("#FFEA00"))
		l_pct.custom_minimum_size = Vector2(36, 16)
		l_pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		hbox_vol.add_child(l_pct)
		
		slider_vol.value_changed.connect(func(val: float):
			ConfigJuego.volumen_musica = val
			l_pct.text = "%d%%" % int(round(val * 100.0))
			if musica_lobby:
				ConfigJuego.aplicar_volumen_musica(musica_lobby)
		)
		vbox_botones.add_child(hbox_vol)

func _on_btn_mouse_entered(btn: Button) -> void:
	btn.pivot_offset = btn.size / 2.0
	var tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(btn, "scale", Vector2(1.05, 1.05), 0.15)

func _on_btn_mouse_exited(btn: Button) -> void:
	var tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(btn, "scale", Vector2(1.0, 1.0), 0.15)

func _iniciar_musica_lobby() -> void:
	musica_lobby = AudioStreamPlayer.new()
	musica_lobby.name = "MusicaLobby"
	var ruta_musica := "res://SonidoLobby.mp3"
	if ResourceLoader.exists(ruta_musica):
		var stream := load(ruta_musica)
		if stream is AudioStreamMP3:
			stream.loop = true
		musica_lobby.stream = stream
	musica_lobby.bus = "Master"
	ConfigJuego.aplicar_volumen_musica(musica_lobby)
	add_child(musica_lobby)
	musica_lobby.play()

func _on_btn_jugar_pressed() -> void:
	if _cambiando_escena:
		return
	_cambiando_escena = true
	ConfigJuego.dos_jugadores = false
	ConfigJuego.ganador = 0
	if musica_lobby and is_instance_valid(musica_lobby) and musica_lobby.playing:
		var tw := create_tween()
		tw.tween_property(musica_lobby, "volume_db", -40.0, 0.15)
	if escena_carrera != "":
		get_tree().change_scene_to_file(escena_carrera)

func _on_btn_dos_j_pressed() -> void:
	if _cambiando_escena:
		return
	_cambiando_escena = true
	ConfigJuego.dos_jugadores = true
	ConfigJuego.ganador = 0
	if musica_lobby and is_instance_valid(musica_lobby) and musica_lobby.playing:
		var tw := create_tween()
		tw.tween_property(musica_lobby, "volume_db", -40.0, 0.15)
	if escena_carrera != "":
		get_tree().change_scene_to_file(escena_carrera)

func _on_btn_salir_pressed() -> void:
	get_tree().quit()
