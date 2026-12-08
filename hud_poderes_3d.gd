extends Node

## Renderiza 3 mini SubViewports 3D compartidos para mostrar modelos 3D reales
## rotando dentro de los cuadros del HUD (Misil, Alerón Verde y Turbo Dorado).

const TAM_ICONO := Vector2i(96, 96)

var _viewports: Dictionary = {}
var _pivotes: Dictionary = {}

static func obtener_o_crear(arbol: SceneTree) -> Node:
	if arbol == null:
		return null
	var raiz: Node = arbol.current_scene if arbol.current_scene else arbol.root
	var existente := raiz.get_node_or_null("CacheIconosPoderes3D")
	if is_instance_valid(existente):
		return existente
	const META_CACHE := &"_cache_iconos_poderes_3d"
	if raiz.has_meta(META_CACHE):
		var pendiente: Variant = raiz.get_meta(META_CACHE)
		if pendiente is Node and is_instance_valid(pendiente) and not pendiente.is_queued_for_deletion():
			return pendiente
	var script_actual: Script = preload("res://hud_poderes_3d.gd")
	var nodo: Node = script_actual.new()
	nodo.name = "CacheIconosPoderes3D"
	raiz.set_meta(META_CACHE, nodo)
	if raiz.is_node_ready():
		raiz.add_child(nodo)
	else:
		raiz.add_child.call_deferred(nodo)
	return nodo

func _ready() -> void:
	_crear_viewport_poder("cohete")
	_crear_viewport_poder("aleron")
	_crear_viewport_poder("turbo")

func obtener_textura(tipo: String) -> ViewportTexture:
	if _viewports.has(tipo):
		var vp: SubViewport = _viewports[tipo]
		if is_instance_valid(vp):
			return vp.get_texture()
	return null

func _process(delta: float) -> void:
	for tipo in _pivotes.keys():
		var piv: Node3D = _pivotes[tipo]
		if is_instance_valid(piv):
			piv.rotate_y(delta * 1.9)

func _crear_viewport_poder(tipo: String) -> void:
	var vp := SubViewport.new()
	vp.name = "VP_" + tipo
	vp.size = TAM_ICONO
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)

	# Iluminación propia limpia del icono 3D
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.92, 1.0)
	env.ambient_light_energy = 0.75
	we.environment = env
	vp.add_child(we)

	var dir_luz := DirectionalLight3D.new()
	dir_luz.rotation_degrees = Vector3(-35.0, 25.0, 0.0)
	dir_luz.light_energy = 2.0
	vp.add_child(dir_luz)

	var omni_luz := OmniLight3D.new()
	omni_luz.position = Vector3(0.6, 0.8, 1.8)
	omni_luz.light_energy = 1.6
	omni_luz.omni_range = 6.0
	vp.add_child(omni_luz)

	var cam := Camera3D.new()
	cam.fov = 38.0
	vp.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 0.22, 2.25), Vector3.ZERO, Vector3.UP)

	var pivote := Node3D.new()
	vp.add_child(pivote)
	_pivotes[tipo] = pivote

	match tipo:
		"cohete":
			_poblar_modelo_cohete(pivote)
		"aleron":
			_poblar_modelo_aleron(pivote)
		"turbo":
			_poblar_modelo_turbo(pivote)

	_viewports[tipo] = vp

func _mat_brillo(col: Color, energia: float, rough: float = 0.25) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energia
	return m

func _poblar_modelo_cohete(pivote: Node3D) -> void:
	# Solo el modelo 3D real del cohete, sin esfera ni aro alrededor
	var scn_path := "res://Modelos_Armas/cohete.glb"
	if ResourceLoader.exists(scn_path):
		var scn := load(scn_path) as PackedScene
		if scn:
			var mod := scn.instantiate()
			var sop := mod.get_node_or_null("Soporte_Techo")
			if sop:
				sop.queue_free()
			var n_coh := mod.get_node_or_null("Cohete")
			if n_coh:
				n_coh.position = Vector3.ZERO
			mod.scale = Vector3(2.25, 2.25, 2.25)
			mod.position = Vector3(0.0, 0.0, 0.05)
			mod.rotation_degrees = Vector3(14.0, 54.0, 22.0)
			pivote.add_child(mod)
			return

	# Respaldo geométrico 3D si no estuviera el glb
	var cuerpo := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.02
	cm.bottom_radius = 0.24
	cm.height = 1.10
	cm.material = _mat_brillo(Color(1.0, 0.35, 0.08), 1.8)
	cuerpo.mesh = cm
	cuerpo.rotation_degrees = Vector3(0.0, 0.0, -35.0)
	pivote.add_child(cuerpo)

func _poblar_modelo_aleron(pivote: Node3D) -> void:
	# Solo el alerón deportivo 3D verde neón, sin punto ni aro
	var grupo_al := Node3D.new()
	grupo_al.position = Vector3(0.0, -0.06, 0.0)
	grupo_al.scale = Vector3(1.42, 1.42, 1.42)
	grupo_al.rotation_degrees = Vector3(18.0, 26.0, 0.0)
	var mat_v := _mat_brillo(Color(0.05, 1.0, 0.35), 2.3)
	var mat_s := _mat_brillo(Color(0.24, 0.30, 0.36), 0.25, 0.45)

	var ala := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.16, 0.08, 0.36)
	bm.material = mat_v
	ala.mesh = bm
	ala.position = Vector3(0.0, 0.16, 0.0)
	grupo_al.add_child(ala)

	for lado in [-0.34, 0.34]:
		var sop := MeshInstance3D.new()
		var bms := BoxMesh.new()
		bms.size = Vector3(0.08, 0.24, 0.14)
		bms.material = mat_s
		sop.mesh = bms
		sop.position = Vector3(lado, 0.04, 0.0)
		grupo_al.add_child(sop)

	for lado in [-0.58, 0.58]:
		var aleta := MeshInstance3D.new()
		var bma := BoxMesh.new()
		bma.size = Vector3(0.055, 0.19, 0.42)
		bma.material = mat_v
		aleta.mesh = bma
		aleta.position = Vector3(lado, 0.18, 0.0)
		grupo_al.add_child(aleta)

	pivote.add_child(grupo_al)

func _poblar_modelo_turbo(pivote: Node3D) -> void:
	# Líneas de viento / estelas amarillas de velocidad en 3D (sin esfera ni aro)
	var grupo_viento := Node3D.new()
	grupo_viento.rotation_degrees = Vector3(12.0, -16.0, 18.0)
	pivote.add_child(grupo_viento)

	var mat_oro := _mat_brillo(Color(1.0, 0.84, 0.05), 2.5)
	var mat_claro := _mat_brillo(Color(1.0, 0.96, 0.48), 2.8)
	var mat_ambar := _mat_brillo(Color(1.0, 0.65, 0.0), 2.1)

	# Ráfagas horizontales de viento amarillo en distintas alturas y profundidades
	var trazos := [
		{"pos": Vector3(-0.08, 0.34, 0.10), "tam": Vector3(0.95, 0.065, 0.08), "mat": mat_claro},
		{"pos": Vector3(0.10, 0.16, -0.10), "tam": Vector3(1.18, 0.085, 0.09), "mat": mat_oro},
		{"pos": Vector3(-0.04, 0.0, 0.16), "tam": Vector3(1.28, 0.095, 0.10), "mat": mat_claro},
		{"pos": Vector3(0.08, -0.18, -0.06), "tam": Vector3(1.08, 0.08, 0.08), "mat": mat_oro},
		{"pos": Vector3(-0.14, -0.35, 0.08), "tam": Vector3(0.86, 0.06, 0.075), "mat": mat_ambar},
	]
	for trazo in trazos:
		var m := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = trazo["tam"]
		bm.material = trazo["mat"]
		m.mesh = bm
		m.position = trazo["pos"]
		grupo_viento.add_child(m)

	# Dos puntas de ráfaga en V ('>>') para acentuar el impulso
	for x_off in [-0.14, 0.34]:
		for sign_y in [-1.0, 1.0]:
			var ala_v := MeshInstance3D.new()
			var bmv := BoxMesh.new()
			bmv.size = Vector3(0.36, 0.08, 0.10)
			bmv.material = mat_claro if x_off > 0.0 else mat_oro
			ala_v.mesh = bmv
			ala_v.position = Vector3(x_off, sign_y * 0.11, 0.02)
			ala_v.rotation_degrees = Vector3(0.0, 0.0, -34.0 * sign_y)
			grupo_viento.add_child(ala_v)
