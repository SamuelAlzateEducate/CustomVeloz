extends Node

## SplitScreenCarrera - Orquesta la pantalla dividida horizontal para 2 jugadores.

const PODERES_FILA_SCN := preload("res://hud_poderes_fila.gd")

var _vbox: VBoxContainer = null
var _svc_p1: SubViewportContainer = null
var _svc_p2: SubViewportContainer = null
var _sv_p1: SubViewport = null
var _sv_p2: SubViewport = null
var _cam_p1: Camera3D = null
var _cam_p2: Camera3D = null
var _jugador1: CharacterBody3D = null
var _jugador2: CharacterBody3D = null
var _viewport_cl: CanvasLayer = null
var _hud_p2_cl: CanvasLayer = null

# HUD labels P2
var _l2_vel: Label = null
var _l2_vuelta: Label = null
var _l2_tiempo_vuelta: Label = null
var _l2_tiempo_total: Label = null
var _l2_pb: Label = null
var _l2_cuenta: Label = null
var _l2_nitro: Label = null
var _l2_aleron: Label = null
var _l2_rebufo: Label = null
var _l2_cohete: Label = null
var _pb2_nitro: ProgressBar = null
var _barra2_poderes: Control = null

# Panel de Posición y Minimapa P2
var _panel2_pos: Panel = null
var _l2_pos_numero: Label = null
var _l2_pos_total: Label = null
var _panel2_minimapa: Panel = null
var _ctrl2_minimapa: Control = null
var _mapa2_listo: bool = false
var _min2_x: float = 0.0
var _min2_z: float = 0.0
var _escala2_mapa: float = 1.0
var _offset2_mapa: Vector2 = Vector2.ZERO
var _puntos2_mapa: PackedVector2Array = PackedVector2Array()
var _meta2_p1: Vector2 = Vector2.ZERO
var _meta2_p2: Vector2 = Vector2.ZERO

func _ready() -> void:
	if not ConfigJuego.dos_jugadores:
		queue_free()
		return
	await get_tree().process_frame
	_configurar()

func _configurar() -> void:
	var root_scene: Node = get_parent()
	if not root_scene:
		return

	# --- 1. Jugador 1 ---
	_jugador1 = root_scene.get_node_or_null("Personaje") as CharacterBody3D
	if not _jugador1:
		push_error("[SplitScreen] No se encontró el nodo Personaje")
		return
	_jugador1.set("jugador_id", 1)

	# --- 2. Deshabilitar y eliminar Rival1_Fenyr de la IA (sustituido por Jugador 2) ---
	var rival1: Node = root_scene.get_node_or_null("Rival1_Fenyr")
	if rival1:
		rival1.set_physics_process(false)
		rival1.set_process(false)
		if rival1 is CollisionObject3D:
			rival1.collision_layer = 0
			rival1.collision_mask = 0
		if rival1.is_in_group("rival"):
			rival1.remove_from_group("rival")
		rival1.queue_free()

	# --- 3. Instanciar Jugador 2 con modelo Fenyr ---
	var pj_scn: PackedScene = load("res://personaje.tscn") as PackedScene
	if pj_scn:
		_jugador2 = pj_scn.instantiate() as CharacterBody3D
		_jugador2.name = "Personaje2"
		_jugador2.set("jugador_id", 2)
		_jugador2.transform = Transform3D(Basis(), Vector3(3.5, 0.05, 11.0))
		_jugador2.set_meta("ultimo_cp", Vector3(3.5, 0.05, 11.0))
		_jugador2.set_meta("ultimo_yaw", 0.0)
		
		# Sustituir modelo visual por Fenyr antes de añadirlo a la escena
		var mod_rally: Node = _jugador2.get_node_or_null("Modelo")
		if mod_rally:
			mod_rally.name = "ModeloViejo"
			mod_rally.queue_free()
		var fenyr_path: String = "res://Modelos_Carros/Carro_Contrincante1/fenyr.glb"
		if ResourceLoader.exists(fenyr_path):
			var fenyr_scn: PackedScene = load(fenyr_path) as PackedScene
			if fenyr_scn:
				var fenyr_inst: Node = fenyr_scn.instantiate()
				fenyr_inst.name = "Modelo"
				fenyr_inst.transform = Transform3D(Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1)), Vector3.ZERO)
				_jugador2.add_child(fenyr_inst)
				_jugador2.modelo_nodo = fenyr_inst

		# Faros delanteros para Jugador 2 (iluminación idéntica a Jugador 1)
		var faro_izq := LuzJugador.new()
		faro_izq.name = "FaroIzq"
		faro_izq.lado = -1.0
		faro_izq.probar_funciones = false
		faro_izq.light_color = Color(1, 0.93, 0.70, 1)
		faro_izq.light_energy = 2.5
		faro_izq.spot_angle = 30.0
		_jugador2.add_child(faro_izq)

		var faro_der := LuzJugador.new()
		faro_der.name = "FaroDer"
		faro_der.lado = 1.0
		faro_der.probar_funciones = false
		faro_der.light_color = Color(1, 0.93, 0.70, 1)
		faro_der.light_energy = 2.5
		faro_der.spot_angle = 30.0
		_jugador2.add_child(faro_der)
		
		root_scene.add_child(_jugador2)
		if not _jugador2.is_in_group("jugador"):
			_jugador2.add_to_group("jugador")
		
		# Faros potentes para Jugador 2
		var luz_script: Script = load("res://luz_jugador.gd") as Script
		for lado_faro in [-1.0, 1.0]:
			var faro := SpotLight3D.new()
			faro.name = "FaroIzq2" if lado_faro < 0.0 else "FaroDer2"
			if luz_script:
				faro.set_script(luz_script)
			faro.set("lado", lado_faro)
			_jugador2.add_child(faro)
		
		# Congelar si la carrera está en cuenta regresiva
		var pista_ref: Node = root_scene.get_node_or_null("Pista")
		if pista_ref:
			var en_cuenta_val: Variant = pista_ref.get("en_cuenta")
			if en_cuenta_val == true:
				_jugador2.set_physics_process(false)

	# --- 4. Encontrar la cámara original ---
	var cam_original: Camera3D = root_scene.get_node_or_null("Camera3D") as Camera3D
	if not cam_original:
		push_error("[SplitScreen] No se encontró Camera3D")
		return
	var cam_script: Script = cam_original.get_script() as Script

	# --- 5. Capa de renderizado de SubViewports (Layer 0 para que los HUDs queden encima) ---
	_viewport_cl = CanvasLayer.new()
	_viewport_cl.layer = 0
	root_scene.add_child(_viewport_cl)

	# Contenedor VBox vertical para dividir exactamente 50% arriba y 50% abajo
	_vbox = VBoxContainer.new()
	_vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vbox.add_theme_constant_override("separation", 0)
	_viewport_cl.add_child(_vbox)

	var compartido_world: World3D = get_viewport().find_world_3d()

	# SubViewport P1 (Arriba)
	_svc_p1 = SubViewportContainer.new()
	_svc_p1.stretch = true
	_svc_p1.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_sv_p1 = SubViewport.new()
	_sv_p1.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_sv_p1.world_3d = compartido_world
	_sv_p1.transparent_bg = false
	_sv_p1.audio_listener_enable_3d = true
	_svc_p1.add_child(_sv_p1)
	_vbox.add_child(_svc_p1)

	# Separador Neón Cian (#00E5FF)
	var sep := ColorRect.new()
	sep.custom_minimum_size = Vector2(0, 4)
	sep.color = Color(0, 0.9, 1, 1)
	_vbox.add_child(sep)

	# SubViewport P2 (Abajo)
	_svc_p2 = SubViewportContainer.new()
	_svc_p2.stretch = true
	_svc_p2.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_sv_p2 = SubViewport.new()
	_sv_p2.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_sv_p2.world_3d = compartido_world
	_sv_p2.transparent_bg = false
	_sv_p2.audio_listener_enable_3d = true
	_svc_p2.add_child(_sv_p2)
	_vbox.add_child(_svc_p2)

	# --- 6. Cámaras independientes ---
	# Cámara P1 dentro del SubViewport 1
	cam_original.reparent(_sv_p1)
	cam_original.current = true
	_cam_p1 = cam_original
	if "camara" in _jugador1:
		_jugador1.camara = _cam_p1

	# Cámara P2 dentro del SubViewport 2
	_cam_p2 = Camera3D.new()
	_cam_p2.fov = cam_original.fov
	if cam_script:
		_cam_p2.set_script(cam_script)
	_cam_p2.set("objetivo", _jugador2)
	_sv_p2.add_child(_cam_p2)
	_cam_p2.current = true
	if _jugador2 and "camara" in _jugador2:
		_jugador2.camara = _cam_p2

	# --- 7. Crear HUD de Jugador 2 (mitad inferior) ---
	_crear_hud_p2(root_scene)

	print("[SplitScreen] Pantalla dividida inicializada con éxito (P1=Rally, P2=Fenyr).")

func _crear_hud_p2(root: Node) -> void:
	_hud_p2_cl = CanvasLayer.new()
	_hud_p2_cl.layer = 15
	root.add_child(_hud_p2_cl)

	# Cuenta regresiva P2 (centro pantalla inferior)
	_l2_cuenta = _etiqueta(_hud_p2_cl, 72, Color("#FFEA00"))
	_l2_cuenta.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_l2_cuenta.offset_left = -200
	_l2_cuenta.offset_right = 200
	_l2_cuenta.offset_top = -240
	_l2_cuenta.offset_bottom = -160
	_l2_cuenta.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	# Cronómetros P2 (arriba a la izquierda de la mitad inferior)
	_l2_vuelta = _etiqueta(_hud_p2_cl, 24, Color(1, 0.92, 0, 1))
	_l2_vuelta.position = Vector2(24, 376)
	_l2_vuelta.text = "J2: VUELTA 1 / 3"

	_l2_tiempo_vuelta = _etiqueta(_hud_p2_cl, 20, Color("#00E5FF"))
	_l2_tiempo_vuelta.position = Vector2(24, 406)
	_l2_tiempo_vuelta.text = "VUELTA  0:00.00"

	_l2_tiempo_total = _etiqueta(_hud_p2_cl, 16, Color("#B0BEC5"))
	_l2_tiempo_total.position = Vector2(24, 434)
	_l2_tiempo_total.text = "TOTAL    0:00.00"

	_l2_pb = _etiqueta(_hud_p2_cl, 16, Color("#FFD700"))
	_l2_pb.position = Vector2(24, 456)
	_l2_pb.text = "RÉCORD  --:--.--"

	# Alerón P2 (abajo a la derecha, sobre turbo)
	_l2_aleron = _etiqueta(_hud_p2_cl, 16, Color(0.0, 1.0, 0.25))
	_l2_aleron.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_l2_aleron.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_l2_aleron.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_l2_aleron.offset_left = -260
	_l2_aleron.offset_top = -148
	_l2_aleron.offset_right = -24
	_l2_aleron.offset_bottom = -124
	_l2_aleron.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_l2_aleron.text = ""

	# Rebufo P2 (sobre aleron)
	_l2_rebufo = _etiqueta(_hud_p2_cl, 16, Color("#00E5FF"))
	_l2_rebufo.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_l2_rebufo.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_l2_rebufo.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_l2_rebufo.offset_left = -260
	_l2_rebufo.offset_top = -174
	_l2_rebufo.offset_right = -24
	_l2_rebufo.offset_bottom = -150
	_l2_rebufo.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_l2_rebufo.text = ""

	# Velocímetro P2 (abajo derecha)
	_l2_vel = _etiqueta(_hud_p2_cl, 38, Color(1, 0.92, 0, 1))
	_l2_vel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_l2_vel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_l2_vel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_l2_vel.offset_left = -260
	_l2_vel.offset_top = -65
	_l2_vel.offset_right = -24
	_l2_vel.offset_bottom = -20
	_l2_vel.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_l2_vel.text = "0 km/h"

	# Barra de Nitro P2
	_l2_nitro = _etiqueta(_hud_p2_cl, 14, Color(1, 0.92, 0, 1))
	_l2_nitro.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_l2_nitro.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_l2_nitro.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_l2_nitro.offset_left = -260
	_l2_nitro.offset_top = -98
	_l2_nitro.offset_right = -24
	_l2_nitro.offset_bottom = -76
	_l2_nitro.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_l2_nitro.text = "TURBO [NUM 1] 100%"

	_pb2_nitro = ProgressBar.new()
	_pb2_nitro.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_pb2_nitro.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_pb2_nitro.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_pb2_nitro.offset_left = -260
	_pb2_nitro.offset_top = -75
	_pb2_nitro.offset_right = -24
	_pb2_nitro.offset_bottom = -67
	_pb2_nitro.show_percentage = false
	_pb2_nitro.max_value = 100.0
	_pb2_nitro.value = 100.0
	var sb_fill := StyleBoxFlat.new()
	sb_fill.bg_color = Color(1, 0.92, 0, 1)
	sb_fill.set_corner_radius_all(2)
	_pb2_nitro.add_theme_stylebox_override("fill", sb_fill)
	var sb_bg := StyleBoxFlat.new()
	sb_bg.bg_color = Color(0.1, 0.12, 0.14, 0.8)
	sb_bg.set_corner_radius_all(2)
	_pb2_nitro.add_theme_stylebox_override("background", sb_bg)
	_hud_p2_cl.add_child(_pb2_nitro)

	# Cohete P2
	_l2_cohete = _etiqueta(_hud_p2_cl, 14, Color(1, 0.35, 0, 1))
	_l2_cohete.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_l2_cohete.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_l2_cohete.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_l2_cohete.offset_left = -260
	_l2_cohete.offset_top = -120
	_l2_cohete.offset_right = -24
	_l2_cohete.offset_bottom = -100
	_l2_cohete.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_l2_cohete.text = ""

	# Fila horizontal de 3 cuadros de poderes para Jugador 2 (arriba-centro de mitad inferior)
	_barra2_poderes = PODERES_FILA_SCN.new()
	_barra2_poderes.configurar("B", "C", 48.0, 8.0)
	_barra2_poderes.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_barra2_poderes.offset_left = -80
	_barra2_poderes.offset_right = 80
	_barra2_poderes.offset_top = 368
	_barra2_poderes.offset_bottom = 434
	_barra2_poderes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_p2_cl.add_child(_barra2_poderes)

	# Controles P2 abajo a la izquierda
	var l_ctrl := _etiqueta(_hud_p2_cl, 12, Color(0.5, 0.65, 0.75, 1))
	l_ctrl.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	l_ctrl.grow_vertical = Control.GROW_DIRECTION_BEGIN
	l_ctrl.offset_left = 24
	l_ctrl.offset_top = -34
	l_ctrl.offset_right = 700
	l_ctrl.offset_bottom = -14
	l_ctrl.text = "[FLECHAS] Conducir   [NUM 0 / M] Derrape   [NUM 1 / N] Turbo   [B / 2] Poder   [C] Rotar"

	# --- Panel de Posición P2 (arriba a la derecha de la mitad inferior) ---
	_panel2_pos = Panel.new()
	_panel2_pos.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_panel2_pos.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_panel2_pos.offset_left = -170
	_panel2_pos.offset_right = -20
	_panel2_pos.offset_top = 368
	_panel2_pos.offset_bottom = 414

	var sb2_pos := StyleBoxFlat.new()
	sb2_pos.bg_color = Color(0.04, 0.07, 0.12, 0.85)
	sb2_pos.border_color = Color(1.0, 0.57, 0.0, 0.55)
	sb2_pos.set_border_width_all(2)
	sb2_pos.set_corner_radius_all(8)
	_panel2_pos.add_theme_stylebox_override("panel", sb2_pos)
	_hud_p2_cl.add_child(_panel2_pos)

	var l2_pos_titulo := Label.new()
	l2_pos_titulo.text = "POSICIÓN"
	l2_pos_titulo.add_theme_font_size_override("font_size", 11)
	l2_pos_titulo.add_theme_color_override("font_color", Color("#90CAF9"))
	l2_pos_titulo.position = Vector2(14, 5)
	_panel2_pos.add_child(l2_pos_titulo)

	_l2_pos_numero = Label.new()
	_l2_pos_numero.text = "2º"
	_l2_pos_numero.add_theme_font_size_override("font_size", 28)
	_l2_pos_numero.add_theme_color_override("font_color", Color("#00E5FF"))
	_l2_pos_numero.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_l2_pos_numero.add_theme_constant_override("outline_size", 6)
	_l2_pos_numero.position = Vector2(14, 16)
	_panel2_pos.add_child(_l2_pos_numero)

	_l2_pos_total = Label.new()
	_l2_pos_total.text = "/ 3"
	_l2_pos_total.add_theme_font_size_override("font_size", 15)
	_l2_pos_total.add_theme_color_override("font_color", Color("#78909C"))
	_l2_pos_total.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_l2_pos_total.add_theme_constant_override("outline_size", 4)
	_l2_pos_total.position = Vector2(64, 26)
	_panel2_pos.add_child(_l2_pos_total)

	# --- Minimapa P2 (debajo del panel de posición en mitad inferior) ---
	_panel2_minimapa = Panel.new()
	_panel2_minimapa.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_panel2_minimapa.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_panel2_minimapa.offset_left = -170
	_panel2_minimapa.offset_right = -20
	_panel2_minimapa.offset_top = 420
	_panel2_minimapa.offset_bottom = 542

	var sb2_mapa := StyleBoxFlat.new()
	sb2_mapa.bg_color = Color(0.04, 0.07, 0.12, 0.85)
	sb2_mapa.border_color = Color(1.0, 0.57, 0.0, 0.50)
	sb2_mapa.set_border_width_all(2)
	sb2_mapa.set_corner_radius_all(8)
	_panel2_minimapa.add_theme_stylebox_override("panel", sb2_mapa)
	_hud_p2_cl.add_child(_panel2_minimapa)

	var l2_mapa_titulo := Label.new()
	l2_mapa_titulo.text = "CIRCUITO"
	l2_mapa_titulo.add_theme_font_size_override("font_size", 11)
	l2_mapa_titulo.add_theme_color_override("font_color", Color("#90CAF9"))
	l2_mapa_titulo.position = Vector2(12, 5)
	_panel2_minimapa.add_child(l2_mapa_titulo)

	_ctrl2_minimapa = Control.new()
	_ctrl2_minimapa.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ctrl2_minimapa.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ctrl2_minimapa.draw.connect(_dibujar_minimapa_p2)
	_panel2_minimapa.add_child(_ctrl2_minimapa)

func _etiqueta(parent: Node, tam: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 5)
	parent.add_child(l)
	return l

func _process(_delta: float) -> void:
	if not ConfigJuego.dos_jugadores:
		return
	_actualizar_hud_p2()

func _actualizar_hud_p2() -> void:
	if not _jugador2 or not is_instance_valid(_jugador2):
		return

	# Cuenta regresiva P2
	var pista: Node = get_tree().get_first_node_in_group("pista")
	if _l2_cuenta and pista:
		_l2_cuenta.text = pista.texto_cuenta
		_l2_cuenta.add_theme_color_override("font_color", Color("#FFEA00") if pista.en_cuenta else Color("#76FF03"))

	# Tiempos y vueltas P2
	var partida: Node = get_tree().get_first_node_in_group("partida")
	if partida:
		var tv: float = float(partida.get("tiempo_vuelta_p2")) if "tiempo_vuelta_p2" in partida else (float(partida.get("tiempo_vuelta")) if "tiempo_vuelta" in partida else 0.0)
		var tc: float = partida.get("tiempo_carrera") if partida.get("tiempo_carrera") != null else 0.0
		var pb_v: float = partida.get("mejor_vuelta") if partida.get("mejor_vuelta") != null else 0.0
		if _l2_tiempo_vuelta:
			_l2_tiempo_vuelta.text = "VUELTA  %s" % partida.formato_tiempo(tv)
		if _l2_tiempo_total:
			_l2_tiempo_total.text  = "TOTAL    %s" % partida.formato_tiempo(tc)
		if _l2_pb:
			_l2_pb.text            = "RÉCORD  %s" % partida.formato_tiempo(pb_v, true)
		if _l2_vuelta:
			var vp2_val: Variant = partida.get("vueltas_p2") if "vueltas_p2" in partida else 0
			var vp2: int = int(vp2_val)
			var vmax_val: Variant = partida.get("metas") if "metas" in partida else 3
			var vmax: int = int(vmax_val)
			_l2_vuelta.text = "J2: VUELTA %d / %d" % [mini(vp2 + 1, vmax), vmax]

	# Alerón P2
	if _l2_aleron:
		if _jugador2.get("mejoras_t") != null and _jugador2.mejoras_t.size() > 0:
			var t_max: float = 0.0
			for t_val in _jugador2.mejoras_t:
				t_max = maxf(t_max, float(t_val))
			if t_max > 0.05:
				if t_max < 2.5:
					_l2_aleron.text = "ALERÓN EXPIRANDO: %.1fs" % t_max
					_l2_aleron.add_theme_color_override("font_color", Color("#FF5722"))
				else:
					_l2_aleron.text = "ALERÓN [+15 km/h]: %.1fs" % t_max
					_l2_aleron.add_theme_color_override("font_color", Color(0.0, 1.0, 0.25))
			else:
				_l2_aleron.text = ""
		else:
			_l2_aleron.text = ""

	# Rebufo / Persecución P2
	if _l2_rebufo:
		if _jugador2.get("impulso_rebase") != null and _jugador2.impulso_rebase > 0.0:
			_l2_rebufo.text = "¡¡REBASE ACTIVADO!!"
			_l2_rebufo.add_theme_color_override("font_color", Color("#FFD700"))
		elif _jugador2.get("en_rebufo") == true:
			_l2_rebufo.text = ">> REBUFO (SUCCIÓN) <<"
			_l2_rebufo.add_theme_color_override("font_color", Color("#00E5FF"))
		elif _jugador2.get("bonus_persecucion_pct") != null and int(_jugador2.bonus_persecucion_pct) > 1:
			_l2_rebufo.text = "IMPULSO PERSECUCIÓN +%d%%" % int(_jugador2.bonus_persecucion_pct)
			_l2_rebufo.add_theme_color_override("font_color", Color("#FF9100"))
		else:
			_l2_rebufo.text = ""

	# Velocidad P2
	var kmh: float = Vector2(_jugador2.velocity.x, _jugador2.velocity.z).length() * 3.6
	if _l2_vel:
		_l2_vel.text = "%d km/h" % int(round(kmh))

	# Nitro P2
	if _jugador2.has_node("Nitro"):
		var n: Node = _jugador2.get_node("Nitro")
		if _pb2_nitro:
			_pb2_nitro.value = n.carga * 100.0
		if _l2_nitro:
			if n.activo:
				_l2_nitro.text = "¡TURBO ACTIVO!"
				_l2_nitro.add_theme_color_override("font_color", Color(1, 0.35, 0, 1))
			elif n.bloqueado:
				_l2_nitro.text = "TURBO AGOTADO"
				_l2_nitro.add_theme_color_override("font_color", Color(0.5, 0.6, 0.65, 1))
			else:
				_l2_nitro.text = "TURBO [NUM 1 / N] %d%%" % int(round(n.carga * 100.0))
				_l2_nitro.add_theme_color_override("font_color", Color(1, 0.92, 0, 1))

	# Fila de poderes P2
	var poderes2_val: Variant = _jugador2.get("poderes_cola")
	var lista2: Array = poderes2_val if poderes2_val is Array else []
	if _barra2_poderes:
		_barra2_poderes.actualizar_poderes(lista2)
	if _l2_cohete:
		_l2_cohete.text = ""

	# Minimapa P2
	if not _mapa2_listo and pista and "centro" in pista and pista.centro.size() > 0:
		_inicializar_minimapa_p2(pista)
	if _ctrl2_minimapa and _mapa2_listo:
		_ctrl2_minimapa.queue_redraw()

	# Posición independiente de P2 en carrera
	if pista and ("progreso_carrera" in pista):
		var autos: Array = []
		if is_instance_valid(_jugador1):
			var v1: int = int(partida.hechas) if partida else 0
			var ini1: bool = int(_jugador1.get("siguiente_cp")) == 0 if _jugador1.get("siguiente_cp") != null else false
			autos.append({"nodo": _jugador1, "dist": pista.progreso_carrera(_jugador1.global_position, v1, ini1), "orden": 1})

		var v2: int = int(partida.get("vueltas_p2")) if (partida and "vueltas_p2" in partida) else 0
		var ini2: bool = int(_jugador2.get("siguiente_cp")) == 0 if _jugador2.get("siguiente_cp") != null else false
		autos.append({"nodo": _jugador2, "dist": pista.progreso_carrera(_jugador2.global_position, v2, ini2), "orden": 2})

		var rivales := get_tree().get_nodes_in_group("rival")
		for idx_r in rivales.size():
			var r: Node = rivales[idx_r]
			if is_instance_valid(r) and (r is Node3D):
				var vr: int = int(r.get("vueltas")) if r.get("vueltas") != null else 0
				var inir: bool = int(r.get("indice")) <= 2 if r.get("indice") != null else false
				autos.append({"nodo": r, "dist": pista.progreso_carrera((r as Node3D).global_position, vr, inir), "orden": 10 + idx_r})

		autos.sort_custom(func(a, b):
			if absf(float(a["dist"]) - float(b["dist"])) < 0.05:
				return int(a["orden"]) < int(b["orden"])
			return float(a["dist"]) > float(b["dist"])
		)

		var pos_p2 := 1
		for i in autos.size():
			if autos[i]["nodo"] == _jugador2:
				pos_p2 = i + 1
				break

		if _l2_pos_numero:
			if pos_p2 == 1:
				_l2_pos_numero.text = "1º"
				_l2_pos_numero.add_theme_color_override("font_color", Color("#FFD700"))
			elif pos_p2 == 2:
				_l2_pos_numero.text = "2º"
				_l2_pos_numero.add_theme_color_override("font_color", Color("#00E5FF"))
			elif pos_p2 == 3:
				_l2_pos_numero.text = "3º"
				_l2_pos_numero.add_theme_color_override("font_color", Color("#FF9100"))
			else:
				_l2_pos_numero.text = "%dº" % pos_p2
				_l2_pos_numero.add_theme_color_override("font_color", Color("#B0BEC5"))
		if _l2_pos_total:
			_l2_pos_total.text = "/ %d" % maxi(autos.size(), 3)

func _inicializar_minimapa_p2(pista: Node) -> void:
	if not pista or not ("centro" in pista) or pista.centro.is_empty():
		return
	var min_x_val := INF
	var max_x_val := -INF
	var min_z_val := INF
	var max_z_val := -INF
	for p in pista.centro:
		min_x_val = minf(min_x_val, p.x)
		max_x_val = maxf(max_x_val, p.x)
		min_z_val = minf(min_z_val, p.z)
		max_z_val = maxf(max_z_val, p.z)
	min_x_val -= 16.0
	max_x_val += 16.0
	min_z_val -= 16.0
	max_z_val += 16.0
	_min2_x = min_x_val
	_min2_z = min_z_val
	var ancho_mundo := max_x_val - min_x_val
	var alto_mundo := max_z_val - min_z_val
	if ancho_mundo <= 0.0 or alto_mundo <= 0.0:
		return
	var tam_c := _ctrl2_minimapa.size if _ctrl2_minimapa else Vector2.ZERO
	if tam_c.x <= 10.0 or tam_c.y <= 10.0:
		tam_c = _panel2_minimapa.size if _panel2_minimapa else Vector2(150, 122)
	var pad_x := 10.0
	var pad_top := 20.0
	var pad_bot := 8.0
	var area_w := maxf(10.0, tam_c.x - pad_x * 2.0)
	var area_h := maxf(10.0, tam_c.y - pad_top - pad_bot)
	_escala2_mapa = minf(area_w / ancho_mundo, area_h / alto_mundo)
	_offset2_mapa = Vector2(
		pad_x + (area_w - ancho_mundo * _escala2_mapa) * 0.5,
		pad_top + (area_h - alto_mundo * _escala2_mapa) * 0.5
	)
	_puntos2_mapa.clear()
	for p in pista.centro:
		_puntos2_mapa.append(_mundo_a_minimapa_p2(p))
	if _puntos2_mapa.size() > 1:
		_puntos2_mapa.append(_puntos2_mapa[0])
	var ancho_pista: float = pista.get("ancho") if pista.get("ancho") != null else 12.0
	var s_m: float = pista.get("s_meta") if pista.get("s_meta") != null else 0.0
	_meta2_p1 = _mundo_a_minimapa_p2(pista.pos_en(s_m) - pista.der_en(s_m) * (ancho_pista * 0.5))
	_meta2_p2 = _mundo_a_minimapa_p2(pista.pos_en(s_m) + pista.der_en(s_m) * (ancho_pista * 0.5))
	_mapa2_listo = true

func _mundo_a_minimapa_p2(pos: Vector3) -> Vector2:
	return Vector2(
		_offset2_mapa.x + (pos.x - _min2_x) * _escala2_mapa,
		_offset2_mapa.y + (pos.z - _min2_z) * _escala2_mapa
	)

func _dibujar_minimapa_p2() -> void:
	if not _mapa2_listo or _puntos2_mapa.size() < 2 or not _ctrl2_minimapa:
		return
	_ctrl2_minimapa.draw_polyline(_puntos2_mapa, Color(0.14, 0.18, 0.26, 0.95), 7.0, true)
	_ctrl2_minimapa.draw_polyline(_puntos2_mapa, Color(0.0, 0.85, 1.0, 0.75), 2.2, true)
	if _meta2_p1 != Vector2.ZERO or _meta2_p2 != Vector2.ZERO:
		_ctrl2_minimapa.draw_line(_meta2_p1, _meta2_p2, Color(1.0, 0.92, 0.2, 0.95), 2.5, true)

	var rivales := get_tree().get_nodes_in_group("rival")
	for idx in rivales.size():
		var r: Node = rivales[idx]
		if not is_instance_valid(r) or not (r is Node3D):
			continue
		var r_pos2d := _mundo_a_minimapa_p2((r as Node3D).global_position)
		var col_rival: Color = Color("#FF1744") if idx == 0 else Color("#E040FB")
		_ctrl2_minimapa.draw_circle(r_pos2d, 4.2, Color(0, 0, 0, 0.9))
		_ctrl2_minimapa.draw_circle(r_pos2d, 3.2, col_rival)
		_ctrl2_minimapa.draw_circle(r_pos2d, 1.1, Color(1, 1, 1, 0.9))

	if is_instance_valid(_jugador1):
		var j1_pos2d := _mundo_a_minimapa_p2(_jugador1.global_position)
		_ctrl2_minimapa.draw_circle(j1_pos2d, 4.8, Color(0, 0, 0, 0.9))
		_ctrl2_minimapa.draw_circle(j1_pos2d, 3.6, Color("#00E676"))
		_ctrl2_minimapa.draw_circle(j1_pos2d, 1.4, Color(1, 1, 1, 1.0))

	if is_instance_valid(_jugador2):
		var j2_pos2d := _mundo_a_minimapa_p2(_jugador2.global_position)
		var t := Time.get_ticks_msec() * 0.006
		var pulso := (sin(t) + 1.0) * 0.5
		_ctrl2_minimapa.draw_arc(j2_pos2d, 6.2 + pulso * 2.2, 0.0, TAU, 16, Color(1.0, 0.57, 0.0, 0.5 * (1.0 - pulso * 0.5)), 1.5, true)
		_ctrl2_minimapa.draw_circle(j2_pos2d, 5.2, Color(0, 0, 0, 0.9))
		_ctrl2_minimapa.draw_circle(j2_pos2d, 3.8, Color("#FF9100"))
		_ctrl2_minimapa.draw_circle(j2_pos2d, 1.6, Color(1, 1, 1, 1.0))
		var fwd := -_jugador2.global_transform.basis.z
		var fwd_2d := Vector2(fwd.x, fwd.z).normalized()
		if fwd_2d.length_squared() > 0.01:
			_ctrl2_minimapa.draw_line(j2_pos2d, j2_pos2d + fwd_2d * 7.5, Color(1, 1, 1, 0.95), 2.0, true)
