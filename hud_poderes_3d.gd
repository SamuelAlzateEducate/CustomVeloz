extends Node

## Renderiza 3 mini SubViewports 3D compartidos para mostrar modelos 3D reales
## rotando dentro de los cuadros del HUD (Misil, Alerón Verde y Turbo Dorado).

const TAM_ICONO := Vector2i(96, 96)

var _viewports: Dictionary = {}
var _pivotes: Dictionary = {}
var _anillos: Dictionary = {}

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
	for tipo in _anillos.keys():
		var an: Node3D = _anillos[tipo]
		if is_instance_valid(an):
			an.rotate_x(delta * 2.4)
			an.rotate_z(delta * 1.4)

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
			_poblar_modelo_cohete(pivote, tipo)
		"aleron":
			_poblar_modelo_aleron(pivote, tipo)
		"turbo":
			_poblar_modelo_turbo(pivote, tipo)

	_viewports[tipo] = vp

func _mat_brillo(col: Color, energia: float, rough: float = 0.25) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energia
	return m

func _poblar_modelo_cohete(pivote: Node3D, tipo: String) -> void:
	# Esfera roja combate + anillo rojo orbital + modelo real cohete.glb visible de lado/diagonal
	var esf := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.28
	sm.height = 0.56
	sm.radial_segments = 14
	sm.rings = 8
	sm.material = _mat_brillo(Color(1.0, 0.14, 0.05), 2.5)
	esf.mesh = sm
	esf.position = Vector3(0.0, -0.08, -0.10)
	pivote.add_child(esf)

	var anillo := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.54
	tm.outer_radius = 0.68
	tm.rings = 18
	tm.ring_segments = 8
	tm.material = _mat_brillo(Color(1.0, 0.22, 0.05), 2.4)
	anillo.mesh = tm
	anillo.rotation_degrees = Vector3(45.0, 12.0, 0.0)
	pivote.add_child(anillo)
	_anillos[tipo] = anillo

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
			mod.scale = Vector3(1.55, 1.55, 1.55)
			mod.position = Vector3(0.0, 0.08, 0.22)
			mod.rotation_degrees = Vector3(18.0, 62.0, 28.0)
			pivote.add_child(mod)
			return

	# Respaldo geométrico 3D si no estuviera el glb
	var cuerpo := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.02
	cm.bottom_radius = 0.22
	cm.height = 0.95
	cm.material = _mat_brillo(Color(1.0, 0.35, 0.08), 1.8)
	cuerpo.mesh = cm
	cuerpo.rotation_degrees = Vector3(0.0, 0.0, -35.0)
	pivote.add_child(cuerpo)

func _poblar_modelo_aleron(pivote: Node3D, tipo: String) -> void:
	# Esfera verde neón de pista + alerón deportivo 3D igual al montado en el carro
	var esf := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.32
	sm.height = 0.64
	sm.radial_segments = 14
	sm.rings = 8
	sm.material = _mat_brillo(Color(0.0, 1.0, 0.25), 2.2)
	esf.mesh = sm
	esf.position = Vector3(0.0, -0.18, 0.0)
	pivote.add_child(esf)

	var anillo := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.54
	tm.outer_radius = 0.68
	tm.rings = 18
	tm.ring_segments = 8
	tm.material = _mat_brillo(Color(0.0, 1.0, 0.35), 2.0)
	anillo.mesh = tm
	anillo.rotation_degrees = Vector3(50.0, 0.0, 0.0)
	pivote.add_child(anillo)
	_anillos[tipo] = anillo

	# Mini alerón deportivo 3D encima
	var grupo_al := Node3D.new()
	grupo_al.position = Vector3(0.0, 0.22, 0.0)
	grupo_al.rotation_degrees = Vector3(12.0, 22.0, 0.0)
	var mat_v := _mat_brillo(Color(0.05, 1.0, 0.35), 2.4)
	var mat_s := _mat_brillo(Color(0.18, 0.24, 0.28), 0.2, 0.5)

	var ala := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.12, 0.07, 0.34)
	bm.material = mat_v
	ala.mesh = bm
	ala.position = Vector3(0.0, 0.16, 0.0)
	grupo_al.add_child(ala)

	for lado in [-0.34, 0.34]:
		var sop := MeshInstance3D.new()
		var bms := BoxMesh.new()
		bms.size = Vector3(0.07, 0.22, 0.12)
		bms.material = mat_s
		sop.mesh = bms
		sop.position = Vector3(lado, 0.05, 0.0)
		grupo_al.add_child(sop)

	for lado in [-0.56, 0.56]:
		var aleta := MeshInstance3D.new()
		var bma := BoxMesh.new()
		bma.size = Vector3(0.05, 0.17, 0.40)
		bma.material = mat_v
		aleta.mesh = bma
		aleta.position = Vector3(lado, 0.19, 0.0)
		grupo_al.add_child(aleta)

	pivote.add_child(grupo_al)

func _poblar_modelo_turbo(pivote: Node3D, tipo: String) -> void:
	# Réplica 3D exacta de la EsferaTurbo de pista + doble anillo orbital y núcleo ardiente
	var esf := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.42
	sm.height = 0.84
	sm.radial_segments = 16
	sm.rings = 8
	sm.material = _mat_brillo(Color(1.0, 0.84, 0.0), 2.6)
	esf.mesh = sm
	pivote.add_child(esf)

	var anillo := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.58
	tm.outer_radius = 0.76
	tm.rings = 18
	tm.ring_segments = 8
	tm.material = _mat_brillo(Color(1.0, 0.68, 0.0), 2.2)
	anillo.mesh = tm
	anillo.rotation_degrees = Vector3(45.0, 20.0, 0.0)
	pivote.add_child(anillo)
	_anillos[tipo] = anillo

	var anillo2 := MeshInstance3D.new()
	var tm2 := TorusMesh.new()
	tm2.inner_radius = 0.50
	tm2.outer_radius = 0.58
	tm2.rings = 16
	tm2.ring_segments = 6
	tm2.material = _mat_brillo(Color(1.0, 0.95, 0.45), 2.4)
	anillo2.mesh = tm2
	anillo2.rotation_degrees = Vector3(-55.0, 15.0, 35.0)
	pivote.add_child(anillo2)
