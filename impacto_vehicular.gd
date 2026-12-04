extends RefCounted

## Respuesta arcade compartida para los vehículos CharacterBody3D.
## Usa el punto real del golpe para transferir empuje, yaw y señales de impacto.

const UMBRAL_CIERRE := 2.2
const VELOCIDAD_IMPULSO := 0.12
const IMPULSO_MAXIMO := 2.8
const COOLDOWN_PAREJA_SEGUNDOS := 0.16
const SONIDO_CHOQUE := "res://Sonidos_Carros/CarroRally_Personaje/choque_carro.wav"

static var _token_hitstop: int = 0
static var _hitstop_activo: bool = false
static var _escala_tiempo_previa: float = 1.0

static func procesar(carro: CharacterBody3D, colision: KinematicCollision3D, velocidad_previa: Vector3) -> bool:
	var otro: Object = colision.get_collider()
	if otro == null:
		return false

	var normal: Vector3 = colision.get_normal()
	if normal.y > 0.65:
		return false # El suelo y las rampas suaves no son impactos de carrocería.
	var normal_plana := Vector3(normal.x, 0.0, normal.z)
	if normal_plana.length_squared() < 0.01:
		return false
	normal_plana = normal_plana.normalized()

	var otro_vehiculo := otro as CharacterBody3D
	var es_vehiculo := otro_vehiculo != null and (otro_vehiculo.is_in_group("jugador") or otro_vehiculo.is_in_group("rival"))
	var velocidad_otro: Vector3 = otro_vehiculo.velocity if es_vehiculo else colision.get_collider_velocity()
	var velocidad_relativa: Vector3 = velocidad_previa - velocidad_otro
	var umbral_cierre := _leer_ajuste(carro, "umbral_cierre_impacto", UMBRAL_CIERRE)
	var cierre := maxf(0.0, -velocidad_relativa.dot(normal_plana))
	if cierre < umbral_cierre:
		return false

	var cuadro := Engine.get_physics_frames()
	var velocidad_impacto := velocidad_relativa.length()
	var cooldown_pareja := _leer_ajuste(carro, "cooldown_impacto_pareja", COOLDOWN_PAREJA_SEGUNDOS)
	if not _registrar_impacto_pareja(carro, otro, cuadro, cierre, cooldown_pareja):
		return false

	var punto_global: Vector3 = colision.get_position()
	var ganancia_impulso := _leer_ajuste(carro, "ganancia_impulso_impacto", VELOCIDAD_IMPULSO)
	var impulso_maximo := _leer_ajuste(carro, "impulso_maximo_impacto", IMPULSO_MAXIMO)
	var fuerza := clampf(cierre * ganancia_impulso, 0.45, impulso_maximo)
	var impulso_carro := normal_plana * fuerza
	_agregar_impulso(carro, impulso_carro)
	var perdida_velocidad := clampf(cierre * _leer_ajuste(carro, "perdida_velocidad_impacto", 0.08), 0.35, 2.0)
	
	if es_vehiculo:
		var impulso_otro := -normal_plana * fuerza * 0.8
		_agregar_impulso(otro_vehiculo, impulso_otro)
		_aplicar_perdida(carro, perdida_velocidad)
		_aplicar_perdida(otro_vehiculo, perdida_velocidad * 0.8)
		_notificar_impacto(carro, punto_global, impulso_carro, velocidad_impacto, false)
		_notificar_impacto(otro_vehiculo, punto_global, impulso_otro, velocidad_impacto, true)
	else:
		var es_barrera_con_respuesta := otro is RigidBody3D and otro.has_method("al_chocar")
		if not es_barrera_con_respuesta:
			_aplicar_perdida(carro, perdida_velocidad)
			if otro is RigidBody3D:
				otro.apply_central_impulse(-normal_plana * fuerza * otro.mass * 0.22)
		if not es_barrera_con_respuesta and carro.has_method("recibir_impacto_barrera"):
			carro.recibir_impacto_barrera(cierre, normal_plana, punto_global, es_barrera_con_respuesta)

	_generar_chispas(carro, punto_global, normal_plana, cierre)
	if not (otro is RigidBody3D and otro.has_method("al_chocar")):
		_reproducir_sonido(carro, punto_global, velocidad_impacto)
	
	var umbral_hitstop := float(carro.get("umbral_hitstop_choque"))
	if velocidad_impacto >= umbral_hitstop:
		_aplicar_hitstop(carro.get_tree(), float(carro.get("duracion_hitstop_choque")), float(carro.get("escala_hitstop_choque")))
	return true

static func _registrar_impacto_pareja(origen: Node, otro: Object, cuadro: int, fuerza: float, cooldown: float) -> bool:
	var id_otro := str(otro.get_instance_id())
	var ticks_cooldown := maxi(1, int(round(cooldown * Engine.physics_ticks_per_second)))
	var registros: Dictionary = origen.get_meta("ultimo_impacto_por_objeto", {})
	var previo: Dictionary = registros.get(id_otro, {})
	if not previo.is_empty():
		var cuadros_desde := cuadro - int(previo.get("cuadro", -1000000))
		var contacto_continuo := cuadro - int(previo.get("visto", -1000000)) <= 1
		var escala_fuerte := fuerza >= float(previo.get("fuerza", 0.0)) * 1.65
		_marcar_contacto_visto(origen, otro, id_otro, cuadro)
		if contacto_continuo and (not escala_fuerte or cuadros_desde < 4):
			return false
		if cuadros_desde < ticks_cooldown and not escala_fuerte:
			return false
	
	_guardar_impacto(origen, id_otro, cuadro, fuerza)
	if otro is Node:
		_guardar_impacto(otro, str(origen.get_instance_id()), cuadro, fuerza)
	return true

static func _leer_ajuste(nodo: Object, propiedad: String, valor_defecto: float) -> float:
	return float(nodo.get(propiedad)) if propiedad in nodo else valor_defecto

static func _guardar_impacto(origen: Node, id_otro: String, cuadro: int, fuerza: float) -> void:
	var registros: Dictionary = origen.get_meta("ultimo_impacto_por_objeto", {})
	registros[id_otro] = {"cuadro": cuadro, "visto": cuadro, "fuerza": fuerza}
	for id in registros.keys():
		if cuadro - int(registros[id].get("cuadro", cuadro)) > Engine.physics_ticks_per_second * 30:
			registros.erase(id)
	origen.set_meta("ultimo_impacto_por_objeto", registros)

static func _marcar_contacto_visto(origen: Node, otro: Object, id_otro: String, cuadro: int) -> void:
	_guardar_visto(origen, id_otro, cuadro)
	if otro is Node:
		_guardar_visto(otro, str(origen.get_instance_id()), cuadro)

static func _guardar_visto(origen: Node, id_otro: String, cuadro: int) -> void:
	var registros: Dictionary = origen.get_meta("ultimo_impacto_por_objeto", {})
	if registros.has(id_otro):
		var registro: Dictionary = registros[id_otro]
		registro["visto"] = cuadro
		registros[id_otro] = registro
		origen.set_meta("ultimo_impacto_por_objeto", registros)

static func _notificar_impacto(vehiculo: CharacterBody3D, punto: Vector3, impulso: Vector3, velocidad: float, es_victima: bool) -> void:
	if not vehiculo.has_method("recibir_impacto_vehicular"):
		return
	var local_hit: Vector3 = vehiculo.global_transform.basis.inverse() * (punto - vehiculo.global_position)
	var impulso_local: Vector3 = vehiculo.global_transform.basis.inverse() * impulso
	# (r x J).y conserva el signo correcto del brazo de palanca en espacio local.
	var yaw_impulso := local_hit.z * impulso_local.x - local_hit.x * impulso_local.z
	vehiculo.recibir_impacto_vehicular(impulso, yaw_impulso, velocidad, local_hit, punto, es_victima)

static func _agregar_impulso(vehiculo: CharacterBody3D, impulso: Vector3) -> void:
	if vehiculo.has_method("agregar_impulso_choque"):
		vehiculo.agregar_impulso_choque(impulso)

static func _aplicar_perdida(vehiculo: CharacterBody3D, perdida_ms: float) -> void:
	if vehiculo.has_method("aplicar_perdida_choque"):
		vehiculo.aplicar_perdida_choque(perdida_ms)

static func _aplicar_hitstop(arbol: SceneTree, duracion: float, escala: float) -> void:
	if duracion <= 0.0 or arbol == null:
		return
	if not _hitstop_activo:
		_escala_tiempo_previa = Engine.time_scale
	_hitstop_activo = true
	_token_hitstop += 1
	var token_actual := _token_hitstop
	Engine.time_scale = minf(Engine.time_scale, clampf(escala, 0.04, 0.4))
	arbol.create_timer(duracion, true, false, true).timeout.connect(func():
		if token_actual == _token_hitstop:
			Engine.time_scale = _escala_tiempo_previa
			_hitstop_activo = false
	)

static func _generar_chispas(carro: CharacterBody3D, posicion: Vector3, normal: Vector3, cierre: float) -> void:
	var particulas := CPUParticles3D.new()
	particulas.name = "ChispasChoque"
	particulas.one_shot = true
	particulas.explosiveness = 0.96
	particulas.amount = int(clampf(8.0 + cierre * 0.45, 10.0, 24.0))
	particulas.lifetime = 0.32
	particulas.direction = (normal + Vector3.UP * 0.6).normalized()
	particulas.spread = 42.0
	particulas.gravity = Vector3(0.0, -4.5, 0.0)
	particulas.initial_velocity_min = 2.2
	particulas.initial_velocity_max = clampf(cierre * 0.45, 4.0, 10.0)
	particulas.scale_amount_min = 0.035
	particulas.scale_amount_max = 0.09
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(1.0, 0.72, 0.18)
	material.emission_enabled = true
	material.emission = Color(1.0, 0.38, 0.04)
	material.emission_energy_multiplier = 2.8
	var malla := QuadMesh.new()
	malla.size = Vector2(0.08, 0.08)
	malla.material = material
	particulas.mesh = malla
	var contenedor: Node = carro.get_tree().current_scene if carro.get_tree().current_scene else carro.get_tree().root
	contenedor.add_child(particulas)
	particulas.global_position = posicion
	carro.get_tree().create_timer(0.48, true, false, true).timeout.connect(func():
		if is_instance_valid(particulas):
			particulas.queue_free()
	)

static func _reproducir_sonido(carro: CharacterBody3D, posicion: Vector3, intensidad: float) -> void:
	if not ResourceLoader.exists(SONIDO_CHOQUE):
		return
	var stream := load(SONIDO_CHOQUE) as AudioStream
	if stream == null:
		return
	var sonido := AudioStreamPlayer3D.new()
	sonido.name = "SonidoChoqueAuto"
	sonido.stream = stream
	sonido.volume_db = clampf(-12.0 + intensidad * 0.32, -8.0, -1.0)
	sonido.pitch_scale = clampf(1.18 - intensidad * 0.012 + randf_range(-0.035, 0.035), 0.78, 1.12)
	sonido.max_distance = 55.0
	var contenedor: Node = carro.get_tree().current_scene if carro.get_tree().current_scene else carro.get_tree().root
	contenedor.add_child(sonido)
	sonido.global_position = posicion
	sonido.play()
	sonido.finished.connect(sonido.queue_free)
