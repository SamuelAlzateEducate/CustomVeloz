extends Node3D

## Construye la ambientación 3D de taller clandestino alrededor del carro del Lobby
## (rampa con tiras LED, elevadores de 2 postes, paredes industriales, llantas, banco de trabajo,
## luces de garaje, chispas ambientales y faros encendidos en CarroPivot).

func _ready() -> void:
	_configurar_camara()
	_construir_rampa_taller()
	_construir_estructura_garaje()
	_construir_elevadores()
	_construir_mobiliario_y_llantas()
	_construir_iluminacion_y_chispas()
	_encender_faros_carro()

func _configurar_camara() -> void:
	var cam := get_parent().get_node_or_null("Camera3D") as Camera3D
	if cam:
		cam.position = Vector3(1.85, 1.48, 5.25)
		cam.fov = 44.0
		cam.look_at(Vector3(-0.62, 0.72, 0.0), Vector3.UP)

func _crear_mat(albedo: Color, rough: float = 0.7, metal: float = 0.1, emision: Color = Color.BLACK, emision_e: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.roughness = rough
	m.metallic = metal
	if emision_e > 0.0:
		m.emission_enabled = true
		m.emission = emision
		m.emission_energy_multiplier = emision_e
	return m

func _agregar_caja(parent: Node3D, tam: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = tam
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi

func _construir_rampa_taller() -> void:
	var mat_acero := _crear_mat(Color(0.08, 0.10, 0.13), 0.45, 0.65)
	var mat_led_ambar := _crear_mat(Color(1.0, 0.78, 0.12), 0.3, 0.0, Color(1.0, 0.75, 0.10), 3.4)
	var mat_led_cian := _crear_mat(Color(0.0, 0.9, 1.0), 0.3, 0.0, Color(0.0, 0.9, 1.0), 2.8)

	# Dos carriles metálicos de rampa debajo del carro (giran fijo con el piso, el carro rota encima)
	for x in [-0.82, 0.82]:
		_agregar_caja(self, Vector3(0.72, 0.07, 4.4), Vector3(x, 0.035, 0.0), mat_acero)
		# Rampa inclinada delantera y trasera
		_agregar_caja(self, Vector3(0.72, 0.06, 0.65), Vector3(x, 0.018, 2.45), mat_acero, Vector3(6.5, 0.0, 0.0))
		_agregar_caja(self, Vector3(0.72, 0.06, 0.65), Vector3(x, 0.018, -2.45), mat_acero, Vector3(-6.5, 0.0, 0.0))
		# Tira LED ámbar lateral
		var signo := signf(x)
		_agregar_caja(self, Vector3(0.04, 0.025, 3.9), Vector3(x + signo * 0.37, 0.04, 0.0), mat_led_ambar)

	# Placa central baja con acento cian
	_agregar_caja(self, Vector3(0.9, 0.03, 3.6), Vector3(0.0, 0.015, 0.0), mat_acero)
	_agregar_caja(self, Vector3(0.05, 0.02, 3.2), Vector3(0.0, 0.032, 0.0), mat_led_cian)

func _construir_estructura_garaje() -> void:
	var mat_muro := _crear_mat(Color(0.07, 0.08, 0.10), 0.92, 0.08)
	var mat_zocalo := _crear_mat(Color(0.04, 0.05, 0.07), 0.85, 0.18)
	var mat_viga := _crear_mat(Color(0.11, 0.13, 0.17), 0.55, 0.65)
	var mat_techo := _crear_mat(Color(0.03, 0.04, 0.06), 0.9, 0.2)

	# Pared trasera y paredes laterales
	_agregar_caja(self, Vector3(24.0, 7.2, 0.4), Vector3(0.0, 3.4, -7.8), mat_muro)
	_agregar_caja(self, Vector3(24.0, 1.3, 0.45), Vector3(0.0, 0.55, -7.75), mat_zocalo)
	_agregar_caja(self, Vector3(0.4, 7.2, 20.0), Vector3(-9.5, 3.4, 0.0), mat_muro)
	_agregar_caja(self, Vector3(0.4, 7.2, 20.0), Vector3(9.5, 3.4, 0.0), mat_muro)
	# Techo industrial oscuro
	_agregar_caja(self, Vector3(24.0, 0.3, 20.0), Vector3(0.0, 7.0, 0.0), mat_techo)

	# Columnas metálicas y vigas de techo
	for x in [-7.8, -3.9, 0.0, 3.9, 7.8]:
		_agregar_caja(self, Vector3(0.32, 7.0, 0.32), Vector3(x, 3.4, -7.45), mat_viga)
	for z in [-5.8, -2.6, 0.8]:
		_agregar_caja(self, Vector3(19.2, 0.28, 0.26), Vector3(0.0, 6.4, z), mat_viga)

	# Portón enrollable metálico al fondo a la izquierda
	var mat_porton := _crear_mat(Color(0.10, 0.12, 0.15), 0.6, 0.45)
	_agregar_caja(self, Vector3(4.2, 4.0, 0.12), Vector3(-5.6, 2.0, -7.52), mat_porton)
	for y_lam in range(8):
		_agregar_caja(self, Vector3(4.25, 0.04, 0.16), Vector3(-5.6, 0.4 + y_lam * 0.48, -7.50), mat_viga)

func _construir_elevadores() -> void:
	var mat_azul := _crear_mat(Color(0.08, 0.28, 0.58), 0.42, 0.55)
	var mat_acero := _crear_mat(Color(0.14, 0.16, 0.20), 0.4, 0.75)

	# Dos elevadores de 2 postes al fondo (izquierda-centro y derecha)
	for cx in [-2.8, 4.4]:
		for lado in [-1.15, 1.15]:
			var px: float = cx + lado
			_agregar_caja(self, Vector3(0.28, 4.2, 0.32), Vector3(px, 2.1, -5.2), mat_azul)
			_agregar_caja(self, Vector3(0.55, 0.08, 0.55), Vector3(px, 0.04, -5.2), mat_acero)
			# Brazo hidráulico horizontal
			_agregar_caja(self, Vector3(0.75, 0.12, 0.14), Vector3(px - signf(lado) * 0.42, 0.45, -5.2), mat_acero)
		# Travesaño superior del elevador
		_agregar_caja(self, Vector3(2.6, 0.16, 0.22), Vector3(cx, 4.18, -5.2), mat_azul)

func _construir_mobiliario_y_llantas() -> void:
	var mat_mesa := _crear_mat(Color(0.12, 0.14, 0.17), 0.65, 0.4)
	var mat_tablero := _crear_mat(Color(0.16, 0.18, 0.22), 0.55, 0.5)
	var mat_rojo := _crear_mat(Color(0.58, 0.08, 0.08), 0.38, 0.45)
	var mat_caucho := _crear_mat(Color(0.05, 0.05, 0.06), 0.88, 0.05)
	var mat_rin := _crear_mat(Color(0.35, 0.38, 0.42), 0.3, 0.85)
	var mat_tubo_luz := _crear_mat(Color(0.95, 0.98, 1.0), 0.2, 0.0, Color(0.85, 0.95, 1.0), 4.5)
	var mat_neon_rosa := _crear_mat(Color(0.85, 0.15, 1.0), 0.2, 0.0, Color(0.78, 0.12, 1.0), 3.6)

	# Banco de trabajo izquierdo + tablero de herramientas + fluorescente
	_agregar_caja(self, Vector3(2.8, 0.9, 0.9), Vector3(-5.6, 0.45, -6.5), mat_mesa)
	_agregar_caja(self, Vector3(2.5, 1.2, 0.08), Vector3(-5.6, 1.65, -6.9), mat_tablero)
	_agregar_caja(self, Vector3(1.8, 0.08, 0.14), Vector3(-5.6, 2.55, -6.65), mat_tubo_luz)

	# Gabinete de herramientas rojo a la derecha
	_agregar_caja(self, Vector3(1.5, 1.35, 0.85), Vector3(6.8, 0.675, -5.8), mat_rojo)
	_agregar_caja(self, Vector3(1.38, 0.06, 0.05), Vector3(6.8, 1.10, -5.36), mat_rin)
	_agregar_caja(self, Vector3(1.38, 0.06, 0.05), Vector3(6.8, 0.82, -5.36), mat_rin)
	_agregar_caja(self, Vector3(1.38, 0.06, 0.05), Vector3(6.8, 0.54, -5.36), mat_rin)

	# Tira neón púrpura en la pared derecha (estética taller nocturno)
	_agregar_caja(self, Vector3(3.4, 0.10, 0.08), Vector3(5.6, 2.75, -7.54), mat_neon_rosa, Vector3(0.0, 0.0, -5.0))
	_agregar_caja(self, Vector3(2.4, 0.08, 0.08), Vector3(5.9, 2.35, -7.54), _crear_mat(Color(0.0, 0.9, 1.0), 0.2, 0.0, Color(0.0, 0.9, 1.0), 3.0), Vector3(0.0, 0.0, 4.0))

	# Pilas de llantas en el taller
	var tm := TorusMesh.new()
	tm.inner_radius = 0.22
	tm.outer_radius = 0.42
	tm.rings = 20
	tm.ring_segments = 12
	var pilas := [
		Vector3(-3.8, 0.0, -6.4),
		Vector3(-3.0, 0.0, -6.7),
		Vector3(2.8, 0.0, -6.6),
		Vector3(6.1, 0.0, -3.5)
	]
	for p_base in pilas:
		var cant := 3 if p_base.x < 0.0 else 2
		for k in range(cant):
			var ll := MeshInstance3D.new()
			ll.mesh = tm
			ll.material_override = mat_caucho
			ll.position = p_base + Vector3(randf_range(-0.04, 0.04), 0.18 + k * 0.34, randf_range(-0.04, 0.04))
			add_child(ll)

func _construir_iluminacion_y_chispas() -> void:
	# Luz fría del banco izquierdo
	var l_banco := OmniLight3D.new()
	l_banco.position = Vector3(-5.4, 2.4, -5.9)
	l_banco.light_color = Color(0.85, 0.95, 1.0)
	l_banco.light_energy = 2.6
	l_banco.omni_range = 8.5
	add_child(l_banco)

	# Luz púrpura/neón derecha (contraste cyberpunk)
	var l_neon := OmniLight3D.new()
	l_neon.position = Vector3(5.2, 2.8, -5.6)
	l_neon.light_color = Color(0.75, 0.25, 1.0)
	l_neon.light_energy = 3.2
	l_neon.omni_range = 9.5
	add_child(l_neon)

	# Luz cálida trasera para volumen detrás del carro
	var l_calida := OmniLight3D.new()
	l_calida.position = Vector3(-0.6, 1.3, -3.4)
	l_calida.light_color = Color(1.0, 0.65, 0.30)
	l_calida.light_energy = 1.8
	l_calida.omni_range = 7.0
	add_child(l_calida)

	# Chispas sutiles flotando al fondo del taller
	var part := CPUParticles3D.new()
	part.name = "ChispasAmbienteTaller"
	part.position = Vector3(-0.8, 1.1, -3.0)
	part.amount = 28
	part.lifetime = 2.6
	part.preprocess = 1.5
	part.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	part.emission_box_extents = Vector3(3.2, 1.2, 1.5)
	part.direction = Vector3(0.15, 0.6, 0.1)
	part.spread = 45.0
	part.gravity = Vector3(0.0, -0.35, 0.0)
	part.initial_velocity_min = 0.25
	part.initial_velocity_max = 0.85
	part.scale_amount_min = 0.6
	part.scale_amount_max = 1.3

	var mat_p := StandardMaterial3D.new()
	mat_p.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_p.albedo_color = Color(1.0, 0.72, 0.25, 0.9)
	mat_p.emission_enabled = true
	mat_p.emission = Color(1.0, 0.55, 0.15)
	mat_p.emission_energy_multiplier = 3.2
	mat_p.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var box := BoxMesh.new()
	box.size = Vector3(0.025, 0.025, 0.025)
	box.material = mat_p
	part.mesh = box
	add_child(part)

func _encender_faros_carro() -> void:
	var pivote := get_parent().get_node_or_null("CarroPivot") as Node3D
	if not pivote:
		return
	var mat_halo := _crear_mat(Color(1.0, 0.98, 0.90), 0.2, 0.0, Color(0.92, 0.97, 1.0), 4.5)
	var sph := SphereMesh.new()
	sph.radius = 0.09
	sph.height = 0.14
	sph.material = mat_halo

	# El modelo Rally en CarroPivot apunta hacia +Z local (rotado 180° en Y)
	for x in [-0.66, 0.66]:
		var faro := SpotLight3D.new()
		faro.name = "FaroLobby_%s" % ("Izq" if x < 0.0 else "Der")
		faro.position = Vector3(x, 0.62, 1.88)
		faro.rotation_degrees = Vector3(-12.0, 180.0, 0.0)
		faro.light_color = Color(0.92, 0.97, 1.0)
		faro.light_energy = 4.2
		faro.spot_range = 10.5
		faro.spot_angle = 36.0
		pivote.add_child(faro)

		var halo := MeshInstance3D.new()
		halo.mesh = sph
		halo.position = Vector3(x, 0.62, 1.84)
		halo.scale = Vector3(1.4, 0.75, 0.5)
		pivote.add_child(halo)
