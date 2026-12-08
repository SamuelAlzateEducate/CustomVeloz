extends CanvasLayer

# HUD de la carrera: vuelta, cronómetros Time Trial, récords, deltas, velocidad y turbo.

const PODERES_FILA_SCN := preload("res://hud_poderes_fila.gd")

const C_UI := Color("#FFEA00")
const C_AMBIENTE := Color("#00E5FF")
const C_VERDE_DELTA := Color("#00E676")
const C_ROJO_DELTA := Color("#FF5252")
const C_DORADO := Color("#FFD700")

var l_vuelta: Label
var l_tiempo_vuelta: Label
var l_tiempo_total: Label
var l_pb: Label
var l_delta: Label
var l_ayuda: Label

var l_vel: Label
var l_cuenta: Label
var l_nitro: Label
var l_aleron: Label
var l_rebufo: Label
var pb_nitro: ProgressBar
var barra_poderes: Control

# Panel de Posición
var panel_pos: Panel
var l_pos_titulo: Label
var l_pos_numero: Label
var l_pos_total: Label

# Radar / Minimapa
var panel_minimapa: Panel
var l_mapa_titulo: Label
var ctrl_minimapa: Control

# Control de volumen de música en HUD
var panel_volumen: Panel
var slider_musica: HSlider
var l_vol_pct: Label

# Geometría y proyección del minimapa
var _mapa_listo: bool = false
var _min_x: float = 0.0
var _min_z: float = 0.0
var _escala_mapa: float = 1.0
var _offset_mapa: Vector2 = Vector2.ZERO
var _puntos_mapa: PackedVector2Array = PackedVector2Array()
var _meta_p1: Vector2 = Vector2.ZERO
var _meta_p2: Vector2 = Vector2.ZERO

func _etiqueta(tam: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 6)
	add_child(l)
	return l

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	
	# Panel superior izquierdo: Vueltas, tiempos y PB
	l_vuelta = _etiqueta(32, C_UI)
	l_vuelta.position = Vector2(24, 16)
	
	l_tiempo_vuelta = _etiqueta(24, C_AMBIENTE)
	l_tiempo_vuelta.position = Vector2(24, 56)
	
	l_tiempo_total = _etiqueta(18, Color("#B0BEC5"))
	l_tiempo_total.position = Vector2(24, 88)
	
	l_pb = _etiqueta(18, C_DORADO)
	l_pb.position = Vector2(24, 114)
	
	# Indicador central de Deltas y Nuevo Récord
	l_delta = _etiqueta(38, C_VERDE_DELTA)
	l_delta.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	l_delta.offset_left = -300
	l_delta.offset_right = 300
	l_delta.offset_top = 210
	l_delta.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l_delta.add_theme_constant_override("outline_size", 8)
	
	# Panel de control de volumen en la carrera
	panel_volumen = Panel.new()
	panel_volumen.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	panel_volumen.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel_volumen.offset_left = 24
	panel_volumen.offset_bottom = -46
	panel_volumen.offset_top = -80
	panel_volumen.offset_right = 270
	
	var sb_vol := StyleBoxFlat.new()
	sb_vol.bg_color = Color(0.04, 0.07, 0.12, 0.85)
	sb_vol.border_color = Color(0.0, 0.85, 1.0, 0.35)
	sb_vol.set_border_width_all(1)
	sb_vol.set_corner_radius_all(6)
	panel_volumen.add_theme_stylebox_override("panel", sb_vol)
	add_child(panel_volumen)
	
	var hbox_v := HBoxContainer.new()
	hbox_v.set_anchors_preset(Control.PRESET_FULL_RECT)
	hbox_v.offset_left = 8
	hbox_v.offset_right = -8
	hbox_v.offset_top = 4
	hbox_v.offset_bottom = -4
	hbox_v.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox_v.add_theme_constant_override("separation", 8)
	panel_volumen.add_child(hbox_v)
	
	var l_vol_lbl := Label.new()
	l_vol_lbl.text = "🎵 MÚSICA:"
	l_vol_lbl.add_theme_font_size_override("font_size", 12)
	l_vol_lbl.add_theme_color_override("font_color", Color("#00E5FF"))
	l_vol_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l_vol_lbl.add_theme_constant_override("outline_size", 4)
	hbox_v.add_child(l_vol_lbl)
	
	slider_musica = HSlider.new()
	slider_musica.min_value = 0.0
	slider_musica.max_value = 1.0
	slider_musica.step = 0.05
	slider_musica.value = ConfigJuego.volumen_musica
	slider_musica.custom_minimum_size = Vector2(95, 16)
	slider_musica.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider_musica.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider_musica.value_changed.connect(_on_volumen_musica_changed)
	hbox_v.add_child(slider_musica)
	
	l_vol_pct = Label.new()
	l_vol_pct.text = "%d%%" % int(round(ConfigJuego.volumen_musica * 100.0))
	l_vol_pct.add_theme_font_size_override("font_size", 12)
	l_vol_pct.add_theme_color_override("font_color", Color("#FFEA00"))
	l_vol_pct.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l_vol_pct.add_theme_constant_override("outline_size", 4)
	l_vol_pct.custom_minimum_size = Vector2(36, 16)
	hbox_v.add_child(l_vol_pct)

	# Ayuda en la esquina inferior izquierda
	l_ayuda = _etiqueta(14, Color("#78909C"))
	l_ayuda.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	l_ayuda.grow_vertical = Control.GROW_DIRECTION_BEGIN
	l_ayuda.offset_left = 24
	l_ayuda.offset_bottom = -16
	l_ayuda.offset_top = -42
	l_ayuda.offset_right = 720
	l_ayuda.text = "[ESC] Pausa   [R] Reiniciar   [ESPACIO] Derrapar   [SHIFT] Turbo   [+ / -] Volumen"

	# Panel inferior derecho: Velocímetro y Turbo
	l_vel = _etiqueta(44, C_UI)
	l_vel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	l_vel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	l_vel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	l_vel.offset_left = -300
	l_vel.offset_top = -80
	l_vel.offset_right = -24
	l_vel.offset_bottom = -20
	l_vel.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	
	l_nitro = _etiqueta(18, C_UI)
	l_nitro.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	l_nitro.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	l_nitro.grow_vertical = Control.GROW_DIRECTION_BEGIN
	l_nitro.offset_left = -300
	l_nitro.offset_top = -120
	l_nitro.offset_right = -24
	l_nitro.offset_bottom = -96
	l_nitro.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l_nitro.text = "TURBO [SHIFT]"
	
	l_aleron = _etiqueta(16, Color(0.0, 1.0, 0.25))
	l_aleron.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	l_aleron.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	l_aleron.grow_vertical = Control.GROW_DIRECTION_BEGIN
	l_aleron.offset_left = -300
	l_aleron.offset_top = -148
	l_aleron.offset_right = -24
	l_aleron.offset_bottom = -124
	l_aleron.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l_aleron.text = ""
	
	l_rebufo = _etiqueta(16, Color("#00E5FF"))
	l_rebufo.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	l_rebufo.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	l_rebufo.grow_vertical = Control.GROW_DIRECTION_BEGIN
	l_rebufo.offset_left = -300
	l_rebufo.offset_top = -174
	l_rebufo.offset_right = -24
	l_rebufo.offset_bottom = -150
	l_rebufo.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l_rebufo.text = ""
	
	pb_nitro = ProgressBar.new()
	pb_nitro.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	pb_nitro.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	pb_nitro.grow_vertical = Control.GROW_DIRECTION_BEGIN
	pb_nitro.offset_left = -300
	pb_nitro.offset_top = -94
	pb_nitro.offset_right = -24
	pb_nitro.offset_bottom = -84
	pb_nitro.show_percentage = false
	pb_nitro.max_value = 100.0
	pb_nitro.value = 100.0
	
	var sb_fill := StyleBoxFlat.new()
	sb_fill.bg_color = C_UI
	sb_fill.set_corner_radius_all(3)
	pb_nitro.add_theme_stylebox_override("fill", sb_fill)
	
	var sb_bg := StyleBoxFlat.new()
	sb_bg.bg_color = Color(0.1, 0.12, 0.14, 0.8)
	sb_bg.set_corner_radius_all(3)
	pb_nitro.add_theme_stylebox_override("background", sb_bg)
	add_child(pb_nitro)
	
	l_cuenta = _etiqueta(120, C_UI)
	l_cuenta.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	l_cuenta.offset_left = -200
	l_cuenta.offset_right = 200
	l_cuenta.offset_top = 100
	l_cuenta.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	# Fila horizontal de 3 cuadros de poderes estilo Blur / Mario Kart
	barra_poderes = PODERES_FILA_SCN.new()
	barra_poderes.configurar("E", "Q", 58.0, 10.0)
	barra_poderes.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	barra_poderes.offset_left = -97
	barra_poderes.offset_right = 97
	barra_poderes.offset_top = 12
	barra_poderes.offset_bottom = 88
	barra_poderes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(barra_poderes)

	# --- Panel superior derecho: Posición en Carrera ---
	panel_pos = Panel.new()
	panel_pos.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	panel_pos.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel_pos.offset_left = -170
	panel_pos.offset_right = -20
	panel_pos.offset_top = 16
	panel_pos.offset_bottom = 68
	
	var sb_pos := StyleBoxFlat.new()
	sb_pos.bg_color = Color(0.04, 0.07, 0.12, 0.85)
	sb_pos.border_color = Color(0.0, 0.85, 1.0, 0.45)
	sb_pos.set_border_width_all(2)
	sb_pos.set_corner_radius_all(8)
	panel_pos.add_theme_stylebox_override("panel", sb_pos)
	add_child(panel_pos)
	
	l_pos_titulo = Label.new()
	l_pos_titulo.text = "POSICIÓN"
	l_pos_titulo.add_theme_font_size_override("font_size", 11)
	l_pos_titulo.add_theme_color_override("font_color", Color("#90CAF9"))
	l_pos_titulo.position = Vector2(14, 5)
	panel_pos.add_child(l_pos_titulo)
	
	l_pos_numero = Label.new()
	l_pos_numero.text = "1º"
	l_pos_numero.add_theme_font_size_override("font_size", 30)
	l_pos_numero.add_theme_color_override("font_color", C_DORADO)
	l_pos_numero.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l_pos_numero.add_theme_constant_override("outline_size", 6)
	l_pos_numero.position = Vector2(14, 18)
	panel_pos.add_child(l_pos_numero)
	
	l_pos_total = Label.new()
	l_pos_total.text = "/ 3"
	l_pos_total.add_theme_font_size_override("font_size", 16)
	l_pos_total.add_theme_color_override("font_color", Color("#78909C"))
	l_pos_total.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l_pos_total.add_theme_constant_override("outline_size", 4)
	l_pos_total.position = Vector2(64, 28)
	panel_pos.add_child(l_pos_total)

	# --- Panel superior derecho: Radar / Minimapa del Circuito ---
	panel_minimapa = Panel.new()
	panel_minimapa.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	panel_minimapa.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel_minimapa.offset_left = -170
	panel_minimapa.offset_right = -20
	panel_minimapa.offset_top = 76
	panel_minimapa.offset_bottom = 296
	
	var sb_mapa := StyleBoxFlat.new()
	sb_mapa.bg_color = Color(0.04, 0.07, 0.12, 0.85)
	sb_mapa.border_color = Color(0.0, 0.85, 1.0, 0.45)
	sb_mapa.set_border_width_all(2)
	sb_mapa.set_corner_radius_all(8)
	panel_minimapa.add_theme_stylebox_override("panel", sb_mapa)
	add_child(panel_minimapa)
	
	l_mapa_titulo = Label.new()
	l_mapa_titulo.text = "CIRCUITO"
	l_mapa_titulo.add_theme_font_size_override("font_size", 11)
	l_mapa_titulo.add_theme_color_override("font_color", Color("#90CAF9"))
	l_mapa_titulo.position = Vector2(12, 6)
	panel_minimapa.add_child(l_mapa_titulo)
	
	ctrl_minimapa = Control.new()
	ctrl_minimapa.set_anchors_preset(Control.PRESET_FULL_RECT)
	ctrl_minimapa.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ctrl_minimapa.draw.connect(_dibujar_minimapa)
	panel_minimapa.add_child(ctrl_minimapa)

	layer = 10
	if ConfigJuego.dos_jugadores:
		# Adaptar posiciones para la mitad superior de la pantalla
		var mitad_y := 360.0
		l_vuelta.text = "J1: VUELTA 1 / 3"
		
		# Adaptar minimapa y posición para pantalla dividida (mitad superior)
		panel_pos.offset_top = 8
		panel_pos.offset_bottom = 54
		panel_minimapa.offset_top = 60
		panel_minimapa.offset_bottom = 198
		
		l_vel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		l_vel.offset_left = -260
		l_vel.offset_right = -24
		l_vel.offset_top = mitad_y - 65
		l_vel.offset_bottom = mitad_y - 20
		l_vel.add_theme_font_size_override("font_size", 38)
		
		l_nitro.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		l_nitro.offset_left = -260
		l_nitro.offset_right = -24
		l_nitro.offset_top = mitad_y - 98
		l_nitro.offset_bottom = mitad_y - 76
		l_nitro.add_theme_font_size_override("font_size", 14)
		
		pb_nitro.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		pb_nitro.offset_left = -260
		pb_nitro.offset_right = -24
		pb_nitro.offset_top = mitad_y - 75
		pb_nitro.offset_bottom = mitad_y - 67
		
		l_aleron.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		l_aleron.offset_left = -260
		l_aleron.offset_right = -24
		l_aleron.offset_top = mitad_y - 120
		l_aleron.offset_bottom = mitad_y - 100

		l_rebufo.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		l_rebufo.offset_left = -260
		l_rebufo.offset_right = -24
		l_rebufo.offset_top = mitad_y - 148
		l_rebufo.offset_bottom = mitad_y - 124
		
		panel_volumen.set_anchors_preset(Control.PRESET_TOP_LEFT)
		panel_volumen.grow_vertical = Control.GROW_DIRECTION_END
		panel_volumen.offset_top = mitad_y - 70
		panel_volumen.offset_bottom = mitad_y - 38

		l_ayuda.set_anchors_preset(Control.PRESET_TOP_LEFT)
		l_ayuda.grow_vertical = Control.GROW_DIRECTION_END
		l_ayuda.offset_left = 24
		l_ayuda.offset_right = 650
		l_ayuda.offset_top = mitad_y - 34
		l_ayuda.offset_bottom = mitad_y - 14
		l_ayuda.add_theme_font_size_override("font_size", 12)
		l_ayuda.text = "[W/A/S/D] Conducir   [ESPACIO] Derrape   [SHIFT] Turbo   [+ / -] Volumen"
		
		l_delta.offset_top = 110
		l_delta.add_theme_font_size_override("font_size", 28)
		
		l_cuenta.offset_top = 74
		l_cuenta.add_theme_font_size_override("font_size", 72)

		if barra_poderes:
			barra_poderes.configurar("E", "Q", 48.0, 8.0)
			barra_poderes.offset_left = -80
			barra_poderes.offset_right = 80
			barra_poderes.offset_top = 6
			barra_poderes.offset_bottom = 72

func _obtener_jugador_por_id(jid: int) -> Node3D:
	for j in get_tree().get_nodes_in_group("jugador"):
		if is_instance_valid(j) and (j is Node3D):
			var id_val: Variant = j.get("jugador_id")
			if (id_val == null and jid == 1) or int(id_val) == jid:
				return j as Node3D
	return get_tree().get_first_node_in_group("jugador") as Node3D

func _process(_delta: float) -> void:
	var partida := get_tree().get_first_node_in_group("partida")
	var pista := get_tree().get_first_node_in_group("pista")
	var jugador := _obtener_jugador_por_id(1)
	
	if partida:
		var v := mini(int(partida.hechas) + 1, int(partida.metas))
		if ConfigJuego.dos_jugadores:
			l_vuelta.text = "J1: VUELTA %d / %d" % [v, int(partida.metas)]
		else:
			l_vuelta.text = "VUELTA %d / %d" % [v, int(partida.metas)]
		
		var t_v: float = partida.get("tiempo_vuelta") if partida.get("tiempo_vuelta") != null else 0.0
		var t_c: float = partida.get("tiempo_carrera") if partida.get("tiempo_carrera") != null else 0.0
		var pb_v: float = partida.get("mejor_vuelta") if partida.get("mejor_vuelta") != null else 0.0
		
		l_tiempo_vuelta.text = "VUELTA  %s" % partida.formato_tiempo(t_v)
		l_tiempo_total.text  = "TOTAL    %s" % partida.formato_tiempo(t_c)
		l_pb.text            = "RÉCORD  %s" % partida.formato_tiempo(pb_v, true)
		
		# Feedback de Split / Récord
		if partida.get("aviso_record_t") != null and partida.aviso_record_t > 0.0:
			l_delta.text = "¡NUEVO RÉCORD DE VUELTA!"
			l_delta.add_theme_color_override("font_color", C_DORADO)
		elif partida.get("mostrar_delta_t") != null and partida.mostrar_delta_t > 0.0:
			var d: float = partida.delta_cp
			if d <= 0.0:
				l_delta.text = "%.2fs" % d
				l_delta.add_theme_color_override("font_color", C_VERDE_DELTA)
			else:
				l_delta.text = "+%.2fs" % d
				l_delta.add_theme_color_override("font_color", C_ROJO_DELTA)
		else:
			l_delta.text = ""

	if jugador:
		var kmh := Vector2(jugador.velocity.x, jugador.velocity.z).length() * 3.6
		l_vel.text = "%d km/h" % int(round(kmh))
		if jugador.has_node("Nitro"):
			var n = jugador.get_node("Nitro")
			pb_nitro.value = n.carga * 100.0
			var sb := pb_nitro.get_theme_stylebox("fill") as StyleBoxFlat
			if n.activo:
				l_nitro.text = "¡TURBO ACTIVO!"
				l_nitro.add_theme_color_override("font_color", Color("#FF5722"))
				if sb: sb.bg_color = Color("#FF5722")
			elif n.bloqueado:
				l_nitro.text = "TURBO AGOTADO (RECARGANDO)"
				l_nitro.add_theme_color_override("font_color", Color("#90A4AE"))
				if sb: sb.bg_color = Color("#546E7A")
			else:
				l_nitro.text = "TURBO [SHIFT] %d%%" % int(round(n.carga * 100.0))
				l_nitro.add_theme_color_override("font_color", C_UI)
				if sb: sb.bg_color = C_UI
		if jugador.get("mejoras_t") != null and jugador.mejoras_t.size() > 0:
			var t_max: float = 0.0
			for t_val in jugador.mejoras_t:
				t_max = maxf(t_max, float(t_val))
			if t_max > 0.05:
				if t_max < 2.5:
					l_aleron.text = "ALERÓN EXPIRANDO: %.1fs" % t_max
					l_aleron.add_theme_color_override("font_color", Color("#FF5722"))
				else:
					l_aleron.text = "ALERÓN [+15 km/h]: %.1fs" % t_max
					l_aleron.add_theme_color_override("font_color", Color(0.0, 1.0, 0.25))
			else:
				l_aleron.text = ""
		else:
			l_aleron.text = ""
		if l_rebufo:
			if jugador.get("impulso_rebase") != null and jugador.impulso_rebase > 0.0:
				l_rebufo.text = "¡¡REBASE ACTIVADO!!"
				l_rebufo.add_theme_color_override("font_color", Color("#FFD700"))
			elif jugador.get("en_rebufo") == true:
				l_rebufo.text = ">> REBUFO (SUCCIÓN) <<"
				l_rebufo.add_theme_color_override("font_color", Color("#00E5FF"))
			elif jugador.get("bonus_persecucion_pct") != null and int(jugador.bonus_persecucion_pct) > 1:
				l_rebufo.text = "IMPULSO PERSECUCIÓN +%d%%" % int(jugador.bonus_persecucion_pct)
				l_rebufo.add_theme_color_override("font_color", Color("#FF9100"))
			else:
				l_rebufo.text = ""
		var poderes_val: Variant = jugador.get("poderes_cola")
		var lista_poderes: Array = poderes_val if poderes_val is Array else []
		if barra_poderes:
			barra_poderes.actualizar_poderes(lista_poderes)
		if lista_poderes.size() > 0:
			var sufijo := "[E] USAR PODER (%d/3)" % lista_poderes.size()
			if lista_poderes.size() >= 2:
				sufijo += "   [Q] ROTAR"
			if ConfigJuego.dos_jugadores:
				l_ayuda.text = "[ESC] Pausa   [W/A/S/D] Conducir   [ESPACIO] Derrape   [SHIFT] Turbo   " + sufijo
			else:
				l_ayuda.text = "[ESC] Pausa   [R] Reiniciar   [ESPACIO] Derrapar   [SHIFT] Turbo   " + sufijo
		else:
			if ConfigJuego.dos_jugadores:
				l_ayuda.text = "[ESC] Pausa   [W/A/S/D] Conducir   [ESPACIO] Derrape   [SHIFT] Turbo"
			else:
				l_ayuda.text = "[ESC] Pausa   [R] Reiniciar   [ESPACIO] Derrapar   [SHIFT] Turbo"
	if pista:
		l_cuenta.text = pista.texto_cuenta
		l_cuenta.add_theme_color_override("font_color", C_UI if pista.en_cuenta else Color("#76FF03"))

	# Actualizar Minimapa
	if not _mapa_listo and pista and "centro" in pista and pista.centro.size() > 0:
		_inicializar_geometria_minimapa(pista)
	if ctrl_minimapa and _mapa_listo:
		ctrl_minimapa.queue_redraw()

	# Calcular Posición en Carrera en tiempo real (J1)
	if pista and jugador and is_instance_valid(jugador) and ("progreso_carrera" in pista):
		var autos: Array = []
		var v_j: int = int(partida.hechas) if partida else 0
		var ini_j: bool = int(jugador.get("siguiente_cp")) == 0 if jugador.get("siguiente_cp") != null else false
		var dist_j: float = pista.progreso_carrera(jugador.global_position, v_j, ini_j)
		autos.append({"nodo": jugador, "dist": dist_j, "orden": 1})
		
		var rivales := get_tree().get_nodes_in_group("rival")
		for idx_r in rivales.size():
			var r: Node = rivales[idx_r]
			if is_instance_valid(r) and (r is Node3D):
				var v_r: int = int(r.get("vueltas")) if r.get("vueltas") != null else 0
				var ini_r: bool = int(r.get("indice")) <= 2 if r.get("indice") != null else false
				var dist_r: float = pista.progreso_carrera((r as Node3D).global_position, v_r, ini_r)
				autos.append({"nodo": r, "dist": dist_r, "orden": 10 + idx_r})
		
		if ConfigJuego.dos_jugadores:
			var j2 := _obtener_jugador_por_id(2)
			if is_instance_valid(j2) and j2 != jugador:
				var v_j2: int = int(partida.get("vueltas_p2")) if (partida and "vueltas_p2" in partida) else 0
				var ini_j2: bool = int(j2.get("siguiente_cp")) == 0 if j2.get("siguiente_cp") != null else false
				var dist_j2: float = pista.progreso_carrera(j2.global_position, v_j2, ini_j2)
				autos.append({"nodo": j2, "dist": dist_j2, "orden": 2})
		
		autos.sort_custom(func(a, b):
			if absf(float(a["dist"]) - float(b["dist"])) < 0.05:
				return int(a["orden"]) < int(b["orden"])
			return float(a["dist"]) > float(b["dist"])
		)
		
		var pos_actual := 1
		for i in autos.size():
			if autos[i]["nodo"] == jugador:
				pos_actual = i + 1
				break
		
		if l_pos_numero:
			if pos_actual == 1:
				l_pos_numero.text = "1º"
				l_pos_numero.add_theme_color_override("font_color", C_DORADO)
			elif pos_actual == 2:
				l_pos_numero.text = "2º"
				l_pos_numero.add_theme_color_override("font_color", Color("#00E5FF"))
			elif pos_actual == 3:
				l_pos_numero.text = "3º"
				l_pos_numero.add_theme_color_override("font_color", Color("#FF9100"))
			else:
				l_pos_numero.text = "%dº" % pos_actual
				l_pos_numero.add_theme_color_override("font_color", Color("#B0BEC5"))
		
		if l_pos_total:
			l_pos_total.text = "/ %d" % maxi(autos.size(), 3)

func _inicializar_geometria_minimapa(pista: Node) -> void:
	if not pista or not ("centro" in pista) or pista.centro.is_empty():
		return
	
	var min_x_val := INF
	var max_x_val := -INF
	var min_z_val := INF
	var max_z_val := -INF
	
	for p in pista.centro:
		if p.x < min_x_val: min_x_val = p.x
		if p.x > max_x_val: max_x_val = p.x
		if p.z < min_z_val: min_z_val = p.z
		if p.z > max_z_val: max_z_val = p.z
	
	# Margen de seguridad alrededor del trazado (16 metros)
	min_x_val -= 16.0
	max_x_val += 16.0
	min_z_val -= 16.0
	max_z_val += 16.0
	
	_min_x = min_x_val
	_min_z = min_z_val
	
	var ancho_mundo: float = max_x_val - min_x_val
	var alto_mundo: float = max_z_val - min_z_val
	if ancho_mundo <= 0.0 or alto_mundo <= 0.0:
		return
	
	var tam_c := ctrl_minimapa.size if ctrl_minimapa else Vector2.ZERO
	if tam_c.x <= 10.0 or tam_c.y <= 10.0:
		tam_c = panel_minimapa.size if panel_minimapa else Vector2(150, 220)
	
	var pad_x := 10.0
	var pad_top := 22.0
	var pad_bot := 10.0
	
	var area_w: float = maxf(10.0, tam_c.x - pad_x * 2.0)
	var area_h: float = maxf(10.0, tam_c.y - pad_top - pad_bot)
	
	_escala_mapa = minf(area_w / ancho_mundo, area_h / alto_mundo)
	_offset_mapa = Vector2(
		pad_x + (area_w - ancho_mundo * _escala_mapa) * 0.5,
		pad_top + (area_h - alto_mundo * _escala_mapa) * 0.5
	)
	
	# Proyectar circuito completo a 2D
	_puntos_mapa.clear()
	for p in pista.centro:
		_puntos_mapa.append(_mundo_a_minimapa(p))
	if _puntos_mapa.size() > 1:
		_puntos_mapa.append(_puntos_mapa[0]) # Cerrar loop
	
	# Línea transversal de la meta
	var ancho_pista: float = pista.get("ancho") if pista.get("ancho") != null else 12.0
	var s_m: float = pista.get("s_meta") if pista.get("s_meta") != null else 0.0
	var m_izq: Vector3 = pista.pos_en(s_m) - pista.der_en(s_m) * (ancho_pista * 0.5)
	var m_der: Vector3 = pista.pos_en(s_m) + pista.der_en(s_m) * (ancho_pista * 0.5)
	_meta_p1 = _mundo_a_minimapa(m_izq)
	_meta_p2 = _mundo_a_minimapa(m_der)
	
	_mapa_listo = true

func _mundo_a_minimapa(pos: Vector3) -> Vector2:
	return Vector2(
		_offset_mapa.x + (pos.x - _min_x) * _escala_mapa,
		_offset_mapa.y + (pos.z - _min_z) * _escala_mapa
	)

func _dibujar_minimapa() -> void:
	if not _mapa_listo or _puntos_mapa.size() < 2 or not ctrl_minimapa:
		return
	
	# 1. Asfalto del circuito (trazo base oscuro)
	ctrl_minimapa.draw_polyline(_puntos_mapa, Color(0.14, 0.18, 0.26, 0.95), 8.0, true)
	
	# 2. Línea central de neón
	ctrl_minimapa.draw_polyline(_puntos_mapa, Color(0.0, 0.85, 1.0, 0.75), 2.5, true)
	
	# 3. Línea de Meta (amarillo dorado brillante)
	if _meta_p1 != Vector2.ZERO or _meta_p2 != Vector2.ZERO:
		ctrl_minimapa.draw_line(_meta_p1, _meta_p2, Color(1.0, 0.92, 0.2, 0.95), 3.0, true)
	
	# 4. Rivales IA (Rojo y Fucsia neón)
	var rivales := get_tree().get_nodes_in_group("rival")
	for idx in rivales.size():
		var r: Node = rivales[idx]
		if not is_instance_valid(r) or not (r is Node3D):
			continue
		var r_pos2d := _mundo_a_minimapa((r as Node3D).global_position)
		var col_rival: Color = Color("#FF1744") if idx == 0 else Color("#E040FB")
		
		# Borde negro para contraste
		ctrl_minimapa.draw_circle(r_pos2d, 4.5, Color(0, 0, 0, 0.9))
		# Punto del carro rival
		ctrl_minimapa.draw_circle(r_pos2d, 3.5, col_rival)
		# Centro blanco
		ctrl_minimapa.draw_circle(r_pos2d, 1.2, Color(1, 1, 1, 0.9))

	# 5. Jugador 2 (si modo 2 jugadores está activo)
	if ConfigJuego.dos_jugadores:
		var j2 := _obtener_jugador_por_id(2)
		if is_instance_valid(j2):
			var j2_pos2d := _mundo_a_minimapa(j2.global_position)
			ctrl_minimapa.draw_circle(j2_pos2d, 5.0, Color(0, 0, 0, 0.9))
			ctrl_minimapa.draw_circle(j2_pos2d, 3.8, Color("#FF9100")) # Naranja J2
			ctrl_minimapa.draw_circle(j2_pos2d, 1.5, Color(1, 1, 1, 1.0))

	# 6. Jugador Principal J1 (Verde neón destacado con pulso y flecha de dirección)
	var jugador := _obtener_jugador_por_id(1)
	if is_instance_valid(jugador):
		var j_pos2d := _mundo_a_minimapa(jugador.global_position)
		var t := Time.get_ticks_msec() * 0.006
		var pulso := (sin(t) + 1.0) * 0.5
		
		# Anillo de radar pulsante
		ctrl_minimapa.draw_arc(j_pos2d, 6.5 + pulso * 2.5, 0.0, TAU, 16, Color(0.0, 1.0, 0.5, 0.45 * (1.0 - pulso * 0.5)), 1.5, true)
		# Borde exterior negro
		ctrl_minimapa.draw_circle(j_pos2d, 5.5, Color(0, 0, 0, 0.9))
		# Relleno verde esmeralda neón
		ctrl_minimapa.draw_circle(j_pos2d, 4.0, Color("#00E676"))
		# Núcleo blanco
		ctrl_minimapa.draw_circle(j_pos2d, 1.8, Color(1, 1, 1, 1.0))
		
		# Flecha/vector de orientación hacia donde mira el carro
		var fwd := -jugador.global_transform.basis.z
		var fwd_2d := Vector2(fwd.x, fwd.z).normalized()
		if fwd_2d.length_squared() > 0.01:
			ctrl_minimapa.draw_line(j_pos2d, j_pos2d + fwd_2d * 8.0, Color(1, 1, 1, 0.95), 2.0, true)

func _on_volumen_musica_changed(nuevo_vol: float) -> void:
	ConfigJuego.volumen_musica = clampf(nuevo_vol, 0.0, 1.0)
	if l_vol_pct:
		l_vol_pct.text = "%d%%" % int(round(ConfigJuego.volumen_musica * 100.0))
	var partida = get_tree().get_first_node_in_group("partida")
	if partida and "musica_carrera" in partida:
		ConfigJuego.aplicar_volumen_musica(partida.musica_carrera)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_EQUAL or event.keycode == KEY_PLUS or event.keycode == KEY_KP_ADD:
			_ajustar_volumen(0.05)
		elif event.keycode == KEY_MINUS or event.keycode == KEY_KP_SUBTRACT:
			_ajustar_volumen(-0.05)

func _ajustar_volumen(cambio: float) -> void:
	var nuevo := clampf(ConfigJuego.volumen_musica + cambio, 0.0, 1.0)
	if slider_musica:
		slider_musica.value = nuevo
