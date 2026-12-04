extends Node

# CustomVeloz - Sistema de Modo Time Trial y Gestión de Carrera

enum Estado { JUGANDO, GANO, PERDIO }

const RUTA_RECORDS := "user://records.cfg"
const RUTA_LOBBY := "res://lobby.tscn"
const FUENTE_TITULO := preload("res://fuentes/RussoOne-Regular.ttf")
const FUENTE_UI_BOLD := preload("res://fuentes/ChakraPetch-Bold.ttf")
const FUENTE_UI := preload("res://fuentes/ChakraPetch-SemiBold.ttf")

@export var metas: int = 3
@export var espera_reinicio: float = 2.5

static var intentos: int = 1

var estado = Estado.JUGANDO
var _pausado: bool = false
var _overlay_pausa: CanvasLayer = null
var _overlay_fin: CanvasLayer = null
var hechas: int = 0
var reloj: float = 0.0

# Modo 2 jugadores: vueltas individuales
var vueltas_p1: int = 0
var vueltas_p2: int = 0

# Cronómetros Time Trial
var tiempo_carrera: float = 0.0
var tiempo_vuelta: float = 0.0
var tiempo_vuelta_p2: float = 0.0
var carrera_iniciada: bool = false

# Récords persistentes (Cargados de user://records.cfg)
var mejor_vuelta: float = 0.0
var mejor_total: float = 0.0
var splits_mejor_vuelta: Dictionary = {} # cp_index -> float (tiempo de vuelta en ese CP)
var splits_actuales: Dictionary = {}

# Feedback visual de deltas
var delta_cp: float = 0.0
var mostrar_delta_t: float = 0.0
var aviso_record_t: float = 0.0

var musica_carrera: AudioStreamPlayer = null

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("partida")
	cargar_records()
	_iniciar_musica_carrera()
	print("[TimeTrial] Intento ", intentos, " | PB Vuelta: ", formato_tiempo(mejor_vuelta, true), " | PB Total: ", formato_tiempo(mejor_total, true))

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.is_echo():
		if event.keycode == KEY_ESCAPE:
			if estado == Estado.JUGANDO:
				_alternar_pausa()
			else:
				volver_al_lobby()
		elif event.keycode == KEY_R:
			reiniciar()
		elif event.keycode == KEY_F12:
			capturar_pantalla("capturas/c4_escenario_manual.png")

func _physics_process(delta: float) -> void:
	# Decrementar temporizadores de aviso en HUD
	if mostrar_delta_t > 0.0:
		mostrar_delta_t = maxf(0.0, mostrar_delta_t - delta)
	if aviso_record_t > 0.0:
		aviso_record_t = maxf(0.0, aviso_record_t - delta)

	if estado != Estado.JUGANDO or _pausado:
		return
	
	var pista := get_tree().get_first_node_in_group("pista")
	if pista and pista.get("en_cuenta") == true:
		carrera_iniciada = false
		return
	
	carrera_iniciada = true
	tiempo_carrera += delta
	tiempo_vuelta += delta
	tiempo_vuelta_p2 += delta

func registrar_checkpoint_split(cp_index: int) -> void:
	splits_actuales[cp_index] = tiempo_vuelta
	if splits_mejor_vuelta.has(cp_index):
		var t_ref: float = float(splits_mejor_vuelta[cp_index])
		delta_cp = tiempo_vuelta - t_ref
		mostrar_delta_t = 2.8 # Mostrar 2.8 segundos en el HUD
		print("[TimeTrial] CP %d: %.2fs (%s%.2fs)" % [cp_index + 1, tiempo_vuelta, "+" if delta_cp > 0 else "", delta_cp])

func avisar_meta() -> void:
	if estado != Estado.JUGANDO:
		return
	hechas += 1
	var tiempo_esta_vuelta := tiempo_vuelta
	print("[TimeTrial] Vuelta %d completada en %s" % [hechas, formato_tiempo(tiempo_esta_vuelta)])
	
	# Verificar si bate el récord de vuelta
	if mejor_vuelta <= 0.001 or tiempo_esta_vuelta < mejor_vuelta:
		mejor_vuelta = tiempo_esta_vuelta
		splits_mejor_vuelta = splits_actuales.duplicate()
		aviso_record_t = 3.5
		guardar_records()
		print("[TimeTrial] ¡¡¡NUEVO RÉCORD PERSONAL DE VUELTA: %s!!!" % formato_tiempo(mejor_vuelta))
	
	splits_actuales.clear()
	tiempo_vuelta = 0.0
	
	if metas > 0 and hechas >= metas:
		ganar()

func ganar() -> void:
	if mejor_total <= 0.001 or tiempo_carrera < mejor_total:
		mejor_total = tiempo_carrera
		guardar_records()
		print("[TimeTrial] ¡¡¡NUEVO RÉCORD TOTAL DE CARRERA: %s!!!" % formato_tiempo(mejor_total))
	terminar(Estado.GANO, "¡Carrera completada!")

func perder(motivo: String) -> void:
	terminar(Estado.PERDIO, motivo)

func terminar(nuevo: Estado, motivo: String) -> void:
	if estado != Estado.JUGANDO:
		return
	estado = nuevo
	if _pausado:
		_cerrar_pausa()
	print("fin: ", Estado.keys()[estado], " cuadro ", Engine.get_physics_frames(), " (", motivo, ")")
	if is_instance_valid(musica_carrera) and musica_carrera.playing:
		var tw := create_tween()
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.tween_property(musica_carrera, "volume_db", -40.0, 1.5)
	get_tree().paused = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	reloj = espera_reinicio
	if not is_instance_valid(_overlay_fin):
		_mostrar_fin_carrera(nuevo == Estado.GANO, motivo)

func reiniciar() -> void:
	intentos += 1
	_pausado = false
	ConfigJuego.ganador = 0
	if is_instance_valid(_overlay_pausa):
		_overlay_pausa.queue_free()
		_overlay_pausa = null
	if is_instance_valid(_overlay_fin):
		_overlay_fin.queue_free()
		_overlay_fin = null
	get_tree().paused = false
	get_tree().reload_current_scene()

func volver_al_lobby() -> void:
	_pausado = false
	ConfigJuego.ganador = 0
	if is_instance_valid(_overlay_pausa):
		_overlay_pausa.queue_free()
		_overlay_pausa = null
	if is_instance_valid(_overlay_fin):
		_overlay_fin.queue_free()
		_overlay_fin = null
	if is_instance_valid(musica_carrera) and musica_carrera.playing:
		musica_carrera.stop()
	get_tree().paused = false
	if ResourceLoader.exists(RUTA_LOBBY):
		get_tree().change_scene_to_file(RUTA_LOBBY)

# ------------------------------------------------------------------ Música de Carrera
func _iniciar_musica_carrera() -> void:
	musica_carrera = AudioStreamPlayer.new()
	musica_carrera.name = "MusicaCarrera"
	musica_carrera.process_mode = Node.PROCESS_MODE_ALWAYS
	musica_carrera.bus = "Master"
	ConfigJuego.aplicar_volumen_musica(musica_carrera)
	
	var stream := _cargar_stream_musica("res://Musica_Carrera.mp3")
	if not stream:
		stream = _cargar_stream_musica("res://cyberpunck.mp3")
	
	if stream:
		musica_carrera.stream = stream
		musica_carrera.finished.connect(_on_musica_terminada)
		add_child(musica_carrera)
		musica_carrera.play()
		print("[Audio] Música de carrera iniciada en bucle: ", musica_carrera.stream)

func _cargar_stream_musica(ruta: String) -> AudioStream:
	if ResourceLoader.exists(ruta):
		var res = load(ruta)
		if res is AudioStream:
			if "loop" in res:
				res.set("loop", true)
			return res
	if FileAccess.file_exists(ruta):
		var f := FileAccess.open(ruta, FileAccess.READ)
		if f:
			var s := AudioStreamMP3.new()
			s.data = f.get_buffer(f.get_length())
			s.loop = true
			return s
	return null

func _on_musica_terminada() -> void:
	# Bucle continuo: mientras la carrera no haya finalizado, seguir en ciclo
	if estado == Estado.JUGANDO and is_instance_valid(musica_carrera):
		musica_carrera.play()

# ------------------------------------------------------------------ Persistencia
func cargar_records() -> void:
	var cfg := ConfigFile.new()
	var err := cfg.load(RUTA_RECORDS)
	if err == OK:
		mejor_vuelta = float(cfg.get_value("records", "mejor_vuelta", 0.0))
		mejor_total = float(cfg.get_value("records", "mejor_total", 0.0))
		var sp = cfg.get_value("records", "splits_mejor_vuelta", {})
		if sp is Dictionary:
			splits_mejor_vuelta = sp
	else:
		mejor_vuelta = 0.0
		mejor_total = 0.0
		splits_mejor_vuelta = {}

func guardar_records() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("records", "mejor_vuelta", mejor_vuelta)
	cfg.set_value("records", "mejor_total", mejor_total)
	cfg.set_value("records", "splits_mejor_vuelta", splits_mejor_vuelta)
	cfg.save(RUTA_RECORDS)

static func formato_tiempo(segundos: float, es_record: bool = false) -> String:
	if es_record and segundos <= 0.001:
		return "--:--.--"
	var total_seg := maxf(0.0, segundos)
	var mins := int(total_seg / 60.0)
	var segs := int(total_seg) % 60
	var cent := int((total_seg - floorf(total_seg)) * 100.0)
	return "%d:%02d.%02d" % [mins, segs, cent]

func capturar_pantalla(ruta: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img:
		img.save_png(ruta)
		print("[captura] guardada en ", ruta)


## Solo en modo 2 jugadores: cada jugador reporta sus vueltas individualmente.
func avisar_meta_jugador(jugador_id: int) -> void:
	if estado != Estado.JUGANDO:
		return
	var vueltas_max := metas
	if jugador_id == 1:
		vueltas_p1 += 1
		hechas = vueltas_p1
		tiempo_vuelta = 0.0
		print("[2J] J1 Vuelta %d completada" % vueltas_p1)
		if vueltas_p1 >= vueltas_max:
			ConfigJuego.ganador = 1
			_mostrar_ganador(1)
			terminar(Estado.GANO, "¡JUGADOR 1 GANA!")
	elif jugador_id == 2:
		vueltas_p2 += 1
		tiempo_vuelta_p2 = 0.0
		print("[2J] J2 Vuelta %d completada" % vueltas_p2)
		if vueltas_p2 >= vueltas_max:
			ConfigJuego.ganador = 2
			_mostrar_ganador(2)
			terminar(Estado.GANO, "¡JUGADOR 2 GANA!")

func _alternar_pausa() -> void:
	if estado != Estado.JUGANDO:
		return
	if _pausado:
		_cerrar_pausa()
	else:
		_abrir_pausa()

func _abrir_pausa() -> void:
	_pausado = true
	get_tree().paused = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if is_instance_valid(musica_carrera) and musica_carrera.playing:
		musica_carrera.stream_paused = true
	if is_instance_valid(_overlay_pausa):
		_overlay_pausa.queue_free()
	_overlay_pausa = _crear_overlay_modal(
		"⏸  CARRERA EN PAUSA",
		"Modo 2 Jugadores" if ConfigJuego.dos_jugadores else "Carrera Individual",
		"Tiempo actual: %s" % formato_tiempo(tiempo_carrera),
		Color(0.0, 0.90, 1.0),
		true
	)
	add_child(_overlay_pausa)

func _cerrar_pausa() -> void:
	_pausado = false
	if is_instance_valid(_overlay_pausa):
		_overlay_pausa.queue_free()
		_overlay_pausa = null
	if is_instance_valid(musica_carrera):
		musica_carrera.stream_paused = false
	get_tree().paused = false

func _mostrar_ganador(jid: int) -> void:
	var modelo_txt := "Rally #1 (Amarillo)" if jid == 1 else "Fenyr #2 (Azul)"
	var col_ganador := Color(1.0, 0.88, 0.08) if jid == 1 else Color(1.0, 0.56, 0.08)
	var detalle := "Tiempo total: %s   ·   Vueltas: J1 %d/%d  |  J2 %d/%d" % [
		formato_tiempo(tiempo_carrera),
		mini(vueltas_p1, metas), metas,
		mini(vueltas_p2, metas), metas
	]
	if is_instance_valid(_overlay_fin):
		_overlay_fin.queue_free()
	_overlay_fin = _crear_overlay_modal(
		"🏆  ¡JUGADOR %d GANA!" % jid,
		"%s cruzó la meta primero" % modelo_txt,
		detalle,
		col_ganador,
		false
	)
	add_child(_overlay_fin)

func _mostrar_fin_carrera(victoria: bool, motivo: String) -> void:
	var titulo := "🏆  ¡VICTORIA!" if victoria else "✖  DERROTA"
	var color_acento := Color(1.0, 0.88, 0.08) if victoria else Color(1.0, 0.34, 0.34)
	var subtitulo := motivo if motivo != "" else ("¡Completaste las %d vueltas!" % metas if victoria else "Un rival cruzó la meta primero")
	var detalle := "Tiempo total: %s   ·   Mejor vuelta: %s" % [
		formato_tiempo(tiempo_carrera),
		formato_tiempo(mejor_vuelta, true)
	]
	_overlay_fin = _crear_overlay_modal(titulo, subtitulo, detalle, color_acento, false)
	add_child(_overlay_fin)

func _crear_overlay_modal(titulo: String, subtitulo: String, detalle: String, color_acento: Color, es_pausa: bool) -> CanvasLayer:
	var c := CanvasLayer.new()
	c.layer = 100
	c.process_mode = Node.PROCESS_MODE_ALWAYS

	var fondo := ColorRect.new()
	fondo.set_anchors_preset(Control.PRESET_FULL_RECT)
	fondo.color = Color(0.02, 0.04, 0.07, 0.78)
	fondo.mouse_filter = Control.MOUSE_FILTER_STOP
	c.add_child(fondo)

	var centro := CenterContainer.new()
	centro.set_anchors_preset(Control.PRESET_FULL_RECT)
	fondo.add_child(centro)

	var tarjeta := PanelContainer.new()
	tarjeta.custom_minimum_size = Vector2(460, 0)
	var sb_card := StyleBoxFlat.new()
	sb_card.bg_color = Color(0.06, 0.09, 0.14, 0.96)
	sb_card.border_color = Color(color_acento.r, color_acento.g, color_acento.b, 0.85)
	sb_card.set_border_width_all(2)
	sb_card.set_corner_radius_all(8)
	sb_card.shadow_color = Color(0, 0, 0, 0.65)
	sb_card.shadow_size = 20
	tarjeta.add_theme_stylebox_override("panel", sb_card)
	centro.add_child(tarjeta)

	var margen := MarginContainer.new()
	margen.add_theme_constant_override("margin_left", 32)
	margen.add_theme_constant_override("margin_right", 32)
	margen.add_theme_constant_override("margin_top", 26)
	margen.add_theme_constant_override("margin_bottom", 26)
	tarjeta.add_child(margen)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	margen.add_child(vb)

	var l_titulo := Label.new()
	l_titulo.text = titulo
	l_titulo.add_theme_font_override("font", FUENTE_TITULO)
	l_titulo.add_theme_font_size_override("font_size", 32)
	l_titulo.add_theme_color_override("font_color", color_acento)
	l_titulo.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	l_titulo.add_theme_constant_override("outline_size", 5)
	l_titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(l_titulo)

	var l_sub := Label.new()
	l_sub.text = subtitulo
	l_sub.add_theme_font_override("font", FUENTE_UI_BOLD)
	l_sub.add_theme_font_size_override("font_size", 18)
	l_sub.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0))
	l_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(l_sub)

	var l_det := Label.new()
	l_det.text = detalle
	l_det.add_theme_font_override("font", FUENTE_UI)
	l_det.add_theme_font_size_override("font_size", 14)
	l_det.add_theme_color_override("font_color", Color(0.0, 0.90, 1.0))
	l_det.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(l_det)

	var sep := HSeparator.new()
	vb.add_child(sep)

	var vb_btns := VBoxContainer.new()
	vb_btns.add_theme_constant_override("separation", 10)
	vb_btns.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(vb_btns)

	if es_pausa:
		var btn_cont := _crear_boton_modal("▶  CONTINUAR  [ESC]", Color(1.0, 0.90, 0.0), Color(0.06, 0.07, 0.09), Color(1.0, 1.0, 0.75))
		btn_cont.pressed.connect(_cerrar_pausa)
		vb_btns.add_child(btn_cont)

	var btn_reiniciar := _crear_boton_modal("↻  REINICIAR  [R]", Color(0.0, 0.78, 0.92), Color(0.04, 0.06, 0.09), Color(0.6, 1.0, 1.0))
	btn_reiniciar.pressed.connect(reiniciar)
	vb_btns.add_child(btn_reiniciar)

	var btn_lobby := _crear_boton_modal("🏠  VOLVER AL LOBBY", Color(0.14, 0.18, 0.25), Color(0.94, 0.97, 1.0), Color(0.0, 0.90, 1.0, 0.7))
	btn_lobby.pressed.connect(volver_al_lobby)
	vb_btns.add_child(btn_lobby)

	return c

func _crear_boton_modal(texto: String, fondo_col: Color, texto_col: Color, borde_col: Color) -> Button:
	var btn := Button.new()
	btn.text = texto
	btn.custom_minimum_size = Vector2(240, 42)
	btn.process_mode = Node.PROCESS_MODE_ALWAYS
	btn.add_theme_font_override("font", FUENTE_UI_BOLD)
	btn.add_theme_font_size_override("font_size", 16)
	btn.add_theme_color_override("font_color", texto_col)
	btn.add_theme_color_override("font_hover_color", texto_col)
	btn.add_theme_color_override("font_pressed_color", texto_col)
	btn.add_theme_color_override("font_focus_color", texto_col)

	var sb_n := StyleBoxFlat.new()
	sb_n.bg_color = fondo_col
	sb_n.border_color = borde_col
	sb_n.set_border_width_all(2)
	sb_n.set_corner_radius_all(4)
	btn.add_theme_stylebox_override("normal", sb_n)

	var sb_h := sb_n.duplicate() as StyleBoxFlat
	sb_h.bg_color = fondo_col.lightened(0.15)
	sb_h.border_color = Color.WHITE
	btn.add_theme_stylebox_override("hover", sb_h)
	btn.add_theme_stylebox_override("pressed", sb_h)
	btn.add_theme_stylebox_override("focus", sb_h)
	return btn
