extends Control

## Fila horizontal de 3 cuadros de poderes estilo Blur / Mario Kart
## con vista 3D en tiempo real del propio modelo/esfera de cada poder.

const CACHE_3D := preload("res://hud_poderes_3d.gd")
const MAX_SLOTS := 3

var tecla_usar: String = "E"
var tecla_rotar: String = "Q"
var tam_slot: float = 64.0
var separacion: float = 10.0

var _poderes: Array[String] = []
var _pulso_t: float = 0.0
var _font: Font = ThemeDB.fallback_font
var _tex_slots: Array[TextureRect] = []
var _cache_3d: Node = null
var _texturas_pendientes: bool = false

func _ready() -> void:
	_asegurar_slots_tex()
	_asegurar_cache_3d()
	_refrescar_texturas()

func _asegurar_slots_tex() -> void:
	if _tex_slots.size() == MAX_SLOTS:
		return
	for i in MAX_SLOTS:
		var slot_tex := TextureRect.new()
		slot_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		slot_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		slot_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_tex.visible = false
		add_child(slot_tex)
		_tex_slots.append(slot_tex)
	_reposicionar_slots_tex()

func _reposicionar_slots_tex() -> void:
	if _tex_slots.size() != MAX_SLOTS:
		return
	for i in MAX_SLOTS:
		var x := i * (tam_slot + separacion)
		var slot_tex := _tex_slots[i]
		slot_tex.position = Vector2(x + 4.0, 3.0)
		slot_tex.size = Vector2(tam_slot - 8.0, tam_slot - 14.0)

func _asegurar_cache_3d() -> void:
	if not is_instance_valid(_cache_3d) and is_inside_tree():
		_cache_3d = CACHE_3D.obtener_o_crear(get_tree())

func configurar(p_tecla_usar: String, p_tecla_rotar: String, p_tam_slot: float = 64.0, p_sep: float = 10.0) -> void:
	tecla_usar = p_tecla_usar
	tecla_rotar = p_tecla_rotar
	tam_slot = p_tam_slot
	separacion = p_sep
	var total_w := tam_slot * MAX_SLOTS + separacion * (MAX_SLOTS - 1)
	custom_minimum_size = Vector2(total_w, tam_slot + 18.0)
	size = custom_minimum_size
	_asegurar_slots_tex()
	_reposicionar_slots_tex()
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
		_refrescar_texturas()
		queue_redraw()

func _refrescar_texturas() -> void:
	_asegurar_slots_tex()
	_asegurar_cache_3d()
	_texturas_pendientes = false
	for i in MAX_SLOTS:
		var slot_tex := _tex_slots[i]
		var tipo := _poderes[i] if i < _poderes.size() else ""
		if tipo != "" and is_instance_valid(_cache_3d) and _cache_3d.has_method("obtener_textura"):
			var tex: Texture2D = _cache_3d.call("obtener_textura", tipo) as Texture2D
			slot_tex.texture = tex
			slot_tex.visible = tex != null
			if tex == null:
				_texturas_pendientes = true
		else:
			slot_tex.texture = null
			slot_tex.visible = false
			if tipo != "":
				_texturas_pendientes = true

func _process(delta: float) -> void:
	if _texturas_pendientes or (not is_instance_valid(_cache_3d) and _poderes.size() > 0):
		_refrescar_texturas()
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

		var bg := Color(0.04, 0.07, 0.12, 0.72) if not tiene else Color(0.05, 0.09, 0.16, 0.88)
		if activo and _pulso_t > 0.0:
			bg = bg.lerp(col, 0.25 * (_pulso_t / 0.25))
		draw_rect(rect, bg, true)

		var borde := Color(0.25, 0.38, 0.50, 0.50)
		var grosor := 1.4
		if tiene:
			borde = col if activo else col.darkened(0.20)
			grosor = 2.6 if activo else 1.8
		draw_rect(rect, borde, false, grosor)

		if activo:
			draw_rect(Rect2(Vector2(x + 2.0, 2.0), Vector2(tam_slot - 4.0, 2.5)), col, true)

		if tiene:
			var etiqueta := _nombre_corto(tipo)
			draw_string(_font, Vector2(x, tam_slot - 4.0), etiqueta, HORIZONTAL_ALIGNMENT_CENTER, tam_slot, 9, Color(0.95, 0.97, 1.0, 0.96))
		else:
			draw_circle(rect.position + rect.size * 0.5, 3.0, Color(0.32, 0.44, 0.56, 0.45))

		# Indicador de tecla debajo del cuadro con fondo oscuro legible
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
