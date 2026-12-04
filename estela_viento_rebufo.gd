class_name EstelaVientoRebufo
extends MeshInstance3D

## Estela aerodinámica de viento / rebufo visible detrás de cada vehículo rápido
## (tanto jugadores como rivales IA). Usa un solo ImmediateMesh en espacio global
## con transparencia suave y sin impacto en el frame rate.

const MAX_PUNTOS := 20
const DISTANCIA_MIN_PASO := 0.55

var _puntos_der_sup: Array[Vector3] = []
var _puntos_izq_sup: Array[Vector3] = []
var _puntos_der_inf: Array[Vector3] = []
var _puntos_izq_inf: Array[Vector3] = []

var _inm: ImmediateMesh = null
var _mat: StandardMaterial3D = null
var _pj: Node3D = null
var _ultima_pos_carro: Vector3 = Vector3.ZERO
var _tiene_pos_previa := false
var _opacidad_suave: float = 0.0
var _intensidad_suave: float = 0.0
var _tiempo: float = 0.0

func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_pj = get_parent() as Node3D
	_inm = ImmediateMesh.new()
	mesh = _inm

	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat.vertex_color_use_as_albedo = true
	_mat.albedo_color = Color.WHITE
	material_override = _mat

func limpiar() -> void:
	_puntos_der_sup.clear()
	_puntos_izq_sup.clear()
	_puntos_der_inf.clear()
	_puntos_izq_inf.clear()
	_tiene_pos_previa = false
	_opacidad_suave = 0.0
	if _inm:
		_inm.clear_surfaces()

func actualizar(delta: float, vel_horiz: float, en_succion: bool = false, en_impulso: bool = false) -> void:
	if not is_instance_valid(_pj) or not _pj.is_inside_tree():
		return

	global_transform = Transform3D.IDENTITY
	_tiempo += delta

	var pos_carro := _pj.global_position
	if _tiene_pos_previa and pos_carro.distance_squared_to(_ultima_pos_carro) > 36.0:
		# Si hubo teletransporte/respawn, reiniciar sin estirar cintas por toda la pista
		limpiar()
	_ultima_pos_carro = pos_carro
	_tiene_pos_previa = true

	var t_vel := clampf((vel_horiz - 11.5) / 14.0, 0.0, 1.0)
	var intensidad_obj := 1.0 if en_impulso else (0.65 if en_succion else 0.0)
	_opacidad_suave = lerpf(_opacidad_suave, t_vel, clampf(6.0 * delta, 0.0, 1.0))
	_intensidad_suave = lerpf(_intensidad_suave, intensidad_obj, clampf(8.0 * delta, 0.0, 1.0))

	if t_vel > 0.05:
		var debe_muestrear := _puntos_der_sup.is_empty()
		if not debe_muestrear:
			var trans := _pj.global_transform
			var p_ref := trans * Vector3(0.84, 0.94, 1.60)
			if p_ref.distance_squared_to(_puntos_der_sup[0]) >= DISTANCIA_MIN_PASO * DISTANCIA_MIN_PASO:
				debe_muestrear = true

		if debe_muestrear:
			var trans := _pj.global_transform
			var onda_a := sin(_tiempo * 14.0) * 0.045
			var onda_b := cos(_tiempo * 11.5) * 0.045
			_agregar_punto(_puntos_der_sup, trans * Vector3(0.84 + onda_a, 0.96 + onda_b * 0.5, 1.62))
			_agregar_punto(_puntos_izq_sup, trans * Vector3(-0.84 - onda_a, 0.96 - onda_b * 0.5, 1.62))
			_agregar_punto(_puntos_der_inf, trans * Vector3(0.92 - onda_b, 0.40 + onda_a * 0.4, 1.80))
			_agregar_punto(_puntos_izq_inf, trans * Vector3(-0.92 + onda_b, 0.40 - onda_a * 0.4, 1.80))
	else:
		_retraer_colas()

	if _opacidad_suave < 0.02 and _puntos_der_sup.is_empty():
		_inm.clear_surfaces()
		return

	_dibujar()

func _agregar_punto(arr: Array[Vector3], p: Vector3) -> void:
	arr.push_front(p)
	if arr.size() > MAX_PUNTOS:
		arr.resize(MAX_PUNTOS)

func _retraer_colas() -> void:
	for arr in [_puntos_der_sup, _puntos_izq_sup, _puntos_der_inf, _puntos_izq_inf]:
		if not arr.is_empty():
			arr.pop_back()

func _dibujar() -> void:
	_inm.clear_surfaces()
	if _puntos_der_sup.size() < 2 or _opacidad_suave < 0.02:
		return

	var col_base := Color(0.84, 0.95, 1.0).lerp(Color(0.35, 0.93, 1.0), _intensidad_suave)
	var alpha_max := lerpf(0.26, 0.46, _intensidad_suave) * _opacidad_suave

	_inm.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _mat)
	_dibujar_cinta_cruzada(_puntos_der_sup, 0.085, col_base, alpha_max)
	_dibujar_cinta_cruzada(_puntos_izq_sup, 0.085, col_base, alpha_max)
	_dibujar_cinta_cruzada(_puntos_der_inf, 0.065, col_base, alpha_max * 0.78)
	_dibujar_cinta_cruzada(_puntos_izq_inf, 0.065, col_base, alpha_max * 0.78)
	_inm.surface_end()

func _dibujar_cinta_cruzada(puntos: Array[Vector3], ancho_base: float, color_rgb: Color, alpha_max: float) -> void:
	var total := puntos.size()
	if total < 2:
		return

	var cam_up := Vector3.UP
	for i in range(total - 1):
		var p0 := puntos[i]
		var p1 := puntos[i + 1]
		var t0 := float(i) / float(total - 1)
		var t1 := float(i + 1) / float(total - 1)

		# Aparición suave desde el vehículo y disipación natural en el aire
		var env0 := clampf(t0 / 0.16, 0.0, 1.0) * pow(1.0 - t0, 1.35)
		var env1 := clampf(t1 / 0.16, 0.0, 1.0) * pow(1.0 - t1, 1.35)

		var c0 := Color(color_rgb.r, color_rgb.g, color_rgb.b, alpha_max * env0)
		var c1 := Color(color_rgb.r, color_rgb.g, color_rgb.b, alpha_max * env1)

		var w0 := ancho_base * lerpf(0.65, 1.35, t0) * 0.5
		var w1 := ancho_base * lerpf(0.65, 1.35, t1) * 0.5

		var dir := p1 - p0
		dir.y = 0.0
		var side := cam_up.cross(dir).normalized() if dir.length_squared() > 0.0001 else Vector3.RIGHT

		# Cintas cruzadas (horizontal + vertical) simétricas desde atrás, arriba o los costados
		var h0 := side * w0
		var h1 := side * w1
		_agregar_quad(p0 + h0, p0 - h0, p1 + h1, p1 - h1, c0, c1)
		var v0 := cam_up * (w0 * 0.8)
		var v1 := cam_up * (w1 * 0.8)
		_agregar_quad(p0 + v0, p0 - v0, p1 + v1, p1 - v1, c0, c1)

func _agregar_quad(a0: Vector3, b0: Vector3, a1: Vector3, b1: Vector3, c0: Color, c1: Color) -> void:
	_inm.surface_set_color(c0)
	_inm.surface_add_vertex(a0)
	_inm.surface_set_color(c1)
	_inm.surface_add_vertex(a1)
	_inm.surface_set_color(c0)
	_inm.surface_add_vertex(b0)

	_inm.surface_set_color(c0)
	_inm.surface_add_vertex(b0)
	_inm.surface_set_color(c1)
	_inm.surface_add_vertex(a1)
	_inm.surface_set_color(c1)
	_inm.surface_add_vertex(b1)
