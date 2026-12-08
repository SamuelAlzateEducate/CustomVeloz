extends Control

## Fila horizontal de 3 cuadros de poderes estilo Blur / Mario Kart.
## Se reutiliza tanto en el HUD del Jugador 1 (1P y 2P) como en el de Jugador 2 (2P).

const MAX_SLOTS := 3

var tecla_usar: String = "E"
var tecla_rotar: String = "Q"
var tam_slot: float = 58.0
var separacion: float = 10.0

var _poderes: Array[String] = []
var _pulso_t: float = 0.0
var _font: Font = ThemeDB.fallback_font

func configurar(p_tecla_usar: String, p_tecla_rotar: String, p_tam_slot: float = 58.0, p_sep: float = 10.0) -> void:
	tecla_usar = p_tecla_usar
	tecla_rotar = p_tecla_rotar
	tam_slot = p_tam_slot
	separacion = p_sep
	var total_w := tam_slot * MAX_SLOTS + separacion * (MAX_SLOTS - 1)
	custom_minimum_size = Vector2(total_w, tam_slot + 18.0)
	size = custom_minimum_size
	queue_redraw()

func actualizar_poderes(nuevos: Array) -> void:
	var cambio := nuevos.size() != _poderes.size()
	if not cambio:
		for i in nuevos.size():
			if str(nuevos[i]) != _poderes[i]:
				cambio = true
				break
	if cambio:
		_poderes.clear()
		for item in nuevos:
			_poderes.append(str(item))
		_pulso_t = 0.25
		queue_redraw()

func _process(delta: float) -> void:
	if _pulso_t > 0.0:
		_pulso_t = maxf(_pulso_t - delta, 0.0)
		queue_redraw()

func _color_poder(tipo: String) -> Color:
	match tipo:
		"cohete":
			return Color(1.0, 0.30, 0.10, 1.0)
		"aleron":
			return Color(0.0, 0.95, 0.32, 1.0)
		"turbo":
			return Color(1.0, 0.85, 0.0, 1.0)
	return Color(0.35, 0.45, 0.55, 0.65)

func _nombre_corto(tipo: String) -> String:
	match tipo:
		"cohete":
			return "MISIL"
		"aleron":
			return "+15 VEL"
		"turbo":
			return "TURBO"
	return ""

func _draw() -> void:
	var lleno := _poderes.size() >= MAX_SLOTS
	for i in MAX_SLOTS:
		var x := i * (tam_slot + separacion)
		var rect := Rect2(Vector2(x, 0.0), Vector2(tam_slot, tam_slot))
		var tipo := _poderes[i] if i < _poderes.size() else ""
		var tiene := tipo != ""
		var activo := (i == 0 and tiene)
		var col := _color_poder(tipo)

		var bg := Color(0.04, 0.07, 0.12, 0.78) if not tiene else Color(0.06, 0.10, 0.17, 0.92)
		if activo and _pulso_t > 0.0:
			bg = bg.lerp(col, 0.25 * (_pulso_t / 0.25))
		draw_rect(rect, bg, true)

		var borde := Color(0.25, 0.38, 0.50, 0.55)
		var grosor := 1.5
		if tiene:
			borde = col if activo else col.darkened(0.22)
			grosor = 2.8 if activo else 1.8
		draw_rect(rect, borde, false, grosor)

		if activo:
			# Esquina superior brillante para marcar el poder listo para usarse
			draw_rect(Rect2(Vector2(x + 2.0, 2.0), Vector2(tam_slot - 4.0, 3.0)), col, true)

		var centro := rect.position + rect.size * 0.5
		if tiene:
			_dibujar_icono(tipo, centro + Vector2(0.0, -3.0), tam_slot * 0.32, col)
			var etiqueta := _nombre_corto(tipo)
			draw_string(_font, Vector2(x, tam_slot - 5.0), etiqueta, HORIZONTAL_ALIGNMENT_CENTER, tam_slot, 9, Color(0.95, 0.97, 1.0, 0.95))
		else:
			draw_circle(centro, 3.0, Color(0.32, 0.44, 0.56, 0.45))

		# Indicador de tecla debajo del cuadro 1 (o "ROTAR" / "LLENO") con fondo oscuro legible
		if i == 0:
			var hint := "[%s] USAR" % tecla_usar if tiene else "[%s]" % tecla_usar
			var hint_col := Color(1.0, 0.92, 0.25, 1.0) if tiene else Color(0.75, 0.82, 0.90, 0.85)
			draw_rect(Rect2(Vector2(x - 2.0, tam_slot + 2.0), Vector2(tam_slot + 4.0, 14.0)), Color(0.03, 0.05, 0.10, 0.82), true)
			draw_string(_font, Vector2(x - 3.0, tam_slot + 13.0), hint, HORIZONTAL_ALIGNMENT_CENTER, tam_slot + 6.0, 9, hint_col)
		elif i == 1 and _poderes.size() >= 2:
			draw_rect(Rect2(Vector2(x - 2.0, tam_slot + 2.0), Vector2(tam_slot + 4.0, 14.0)), Color(0.03, 0.05, 0.10, 0.82), true)
			draw_string(_font, Vector2(x - 3.0, tam_slot + 13.0), "[%s] ROTAR" % tecla_rotar, HORIZONTAL_ALIGNMENT_CENTER, tam_slot + 6.0, 9, Color(0.62, 0.90, 1.0, 0.95))
		elif i == 2 and lleno:
			draw_rect(Rect2(Vector2(x, tam_slot + 2.0), Vector2(tam_slot, 14.0)), Color(0.03, 0.05, 0.10, 0.82), true)
			draw_string(_font, Vector2(x, tam_slot + 13.0), "LLENO", HORIZONTAL_ALIGNMENT_CENTER, tam_slot, 9, Color(1.0, 0.48, 0.32, 1.0))

func _dibujar_icono(tipo: String, c: Vector2, r: float, col: Color) -> void:
	match tipo:
		"cohete":
			# Cohete inclinado hacia arriba-derecha con aletas y llama
			var nose := c + Vector2(r * 0.72, -r * 0.72)
			var body_tr := c + Vector2(r * 0.32, -r * 0.02)
			var body_tl := c + Vector2(r * 0.02, -r * 0.32)
			var body_br := c + Vector2(-r * 0.20, r * 0.50)
			var body_bl := c + Vector2(-r * 0.50, r * 0.20)
			draw_colored_polygon(PackedVector2Array([nose, body_tr, body_br, body_bl, body_tl]), col)
			# Ojiva blanca/dorada
			draw_colored_polygon(PackedVector2Array([nose, body_tr, body_tl]), Color(1.0, 0.92, 0.70, 1.0))
			# Aletas laterales
			draw_colored_polygon(PackedVector2Array([body_tl, body_bl, c + Vector2(-r * 0.75, -r * 0.08)]), Color(0.95, 0.2, 0.05))
			draw_colored_polygon(PackedVector2Array([body_tr, body_br, c + Vector2(r * 0.08, r * 0.75)]), Color(0.95, 0.2, 0.05))
			# Propulsor
			draw_circle(c + Vector2(-r * 0.52, r * 0.52), r * 0.22, Color(1.0, 0.88, 0.15, 1.0))
		"aleron":
			# Aleron deportivo + doble flecha de velocidad
			var y_top := c.y - r * 0.48
			draw_colored_polygon(PackedVector2Array([
				Vector2(c.x - r * 0.95, y_top),
				Vector2(c.x + r * 0.95, y_top),
				Vector2(c.x + r * 0.75, y_top + r * 0.32),
				Vector2(c.x - r * 0.75, y_top + r * 0.32),
			]), col)
			draw_rect(Rect2(Vector2(c.x - r * 0.48, y_top + r * 0.30), Vector2(r * 0.16, r * 0.38)), Color(0.85, 1.0, 0.90), true)
			draw_rect(Rect2(Vector2(c.x + r * 0.32, y_top + r * 0.30), Vector2(r * 0.16, r * 0.38)), Color(0.85, 1.0, 0.90), true)
			# Chevrons >> de velocidad abajo
			var offs: Array[float] = [-r * 0.15, r * 0.22]
			for off in offs:
				var y_ch: float = c.y + off + r * 0.36
				draw_polyline(PackedVector2Array([
					Vector2(c.x - r * 0.45, y_ch + r * 0.20),
					Vector2(c.x, y_ch - r * 0.06),
					Vector2(c.x + r * 0.45, y_ch + r * 0.20),
				]), Color(0.75, 1.0, 0.85, 1.0), 2.4)
		"turbo":
			# Rayo dorado energetico
			var pts := PackedVector2Array([
				c + Vector2(r * 0.22, -r * 0.90),
				c + Vector2(-r * 0.55, r * 0.06),
				c + Vector2(-r * 0.05, r * 0.06),
				c + Vector2(-r * 0.28, r * 0.90),
				c + Vector2(r * 0.58, -r * 0.10),
				c + Vector2(r * 0.08, -r * 0.10),
			])
			draw_colored_polygon(pts, col)
			var pts_borde := pts.duplicate()
			pts_borde.append(pts[0])
			draw_polyline(pts_borde, Color(1.0, 0.98, 0.78, 0.95), 1.5)
