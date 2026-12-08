extends RefCounted

## Respuesta arcade compartida para los vehículos CharacterBody3D.
## Usa el punto real del golpe para transferir empuje, yaw, raspado continuo y señales de impacto.

const UMBRAL_CIERRE := 1.4
const VELOCIDAD_IMPULSO := 0.28
const IMPULSO_MAXIMO := 5.8
const COOLDOWN_PAREJA_SEGUNDOS := 0.16
const COOLDOWN_CHISPAS_RASPADO := 0.045
const COOLDOWN_CHISPAS_ROCE_AUTO := 0.065
const COOLDOWN_RASPADO_METALICO := 0.30
const SONIDO_CHOQUE := "res://Sonidos_Carros/CarroRally_Personaje/choque_carro.wav"
const SONIDO_RASPADO_METALICO := "res://Sonidos_Carros/CarroRally_Personaje/raspado_metalico.wav"

static var _token_hitstop: int = 0
static var _hitstop_activo: bool = false
static var _escala_tiempo_previa: float = 1.0
static var _malla_chispa: BoxMesh = null
static var _curva_chispa: Curve = null
static var _gradiente_chispa: Gradient = null

static func procesar(carro: CharacterBody3D, colision: KinematicCollision3D, velocidad_previa: Vector3) -> bool:
	var otro: Object = colision.get_collider()
	if otro == null:
		return false

	var normal: Vector3 = colision.get_normal()
	if absf(normal.y) > 0.65:
		return false # El suelo y las rampas suaves no son impactos de carrocería.
	var normal_plana := Vector3(normal.x, 0.0, normal.z)
	if normal_plana.length_squared() < 0.01:
		return false
	normal_plana = normal_plana.normalized()

	var otro_vehiculo := otro as CharacterBody3D
	var es_vehiculo := otro_vehiculo != null and (otro_vehiculo.is_in_group("jugador") or otro_vehiculo.is_in_group("rival"))
	var es_barrera_con_respuesta := otro is RigidBody3D and otro.has_method("al_chocar")
	var es_baranda_estatica := not es_vehiculo and otro is StaticBody3D and absf(normal.y) <= 0.65
	var velocidad_otro: Vector3 = otro_vehiculo.velocity if es_vehiculo else colision.get_collider_velocity()
	var velocidad_relativa: Vector3 = velocidad_previa - velocidad_otro
	var cierre := maxf(0.0, -velocidad_relativa.dot(normal_plana))
	var tangente_vel := velocidad_previa - normal_plana * velocidad_previa.dot(normal_plana)
	var velocidad_lateral_relativa := absf(velocidad_relativa.dot(Vector3.UP.cross(normal_plana)))
	var punto_global: Vector3 = colision.get_position()
	var local_hit_origen: Vector3 = carro.global_transform.basis.inverse() * (punto_global - carro.global_position)
	var local_hit_otro := Vector3.ZERO
	if es_vehiculo:
		local_hit_otro = otro_vehiculo.global_transform.basis.inverse() * (punto_global - otro_vehiculo.global_position)
	var golpe_esquina_trasera := es_vehiculo and local_hit_otro.z > 0.20 and absf(local_hit_otro.x) > 0.30
	var contacto_lateral := es_vehiculo and velocidad_lateral_relativa > 0.1 and (absf(local_hit_otro.x) > 0.42 or absf(local_hit_origen.x) > 0.42)
	var velocidad_contacto := cierre
	if contacto_lateral or golpe_esquina_trasera or es_baranda_estatica:
		velocidad_contacto = maxf(cierre, velocidad_lateral_relativa * 0.78)
		var umbral_lateral := 0.75 if es_baranda_estatica else _leer_ajuste(carro, "umbral_lateral_impacto", 0.55)
		if velocidad_contacto < umbral_lateral:
			return false
	else:
		var umbral_cierre := _leer_ajuste(carro, "umbral_cierre_impacto", UMBRAL_CIERRE)
		if cierre < umbral_cierre:
			return false

	var cuadro := Engine.get_physics_frames()
	var velocidad_impacto := maxf(velocidad_relativa.length(), velocidad_contacto)
	var cooldown_pareja := _leer_ajuste(carro, "cooldown_impacto_pareja", COOLDOWN_PAREJA_SEGUNDOS)
	if not _registrar_impacto_pareja(carro, otro, cuadro, velocidad_contacto, cooldown_pareja):
		if es_baranda_estatica:
			_emitir_feedback_metalico(carro, otro, punto_global, normal_plana, tangente_vel, velocidad_contacto, true)
		elif es_vehiculo:
			_procesar_empuje_continuo(carro, otro_vehiculo, punto_global, normal_plana, tangente_vel, velocidad_previa, velocidad_otro, cuadro)
		return false

	var ganancia_impulso := _leer_ajuste(carro, "ganancia_impulso_impacto", VELOCIDAD_IMPULSO)
	var impulso_maximo := _leer_ajuste(carro, "impulso_maximo_impacto", IMPULSO_MAXIMO)
	var fuerza := clampf(velocidad_contacto * ganancia_impulso, 0.85, impulso_maximo)
	if golpe_esquina_trasera or contacto_lateral:
		fuerza = minf(fuerza * 1.25, impulso_maximo)
	var impulso_carro := normal_plana * fuerza
	var rapidez_para_perdida := velocidad_contacto if es_vehiculo else cierre
	var perdida_velocidad := clampf(rapidez_para_perdida * _leer_ajuste(carro, "perdida_velocidad_impacto", 0.08), 0.35, 2.2)

	if es_vehiculo:
		var jugador := carro if carro.is_in_group("jugador") else otro_vehiculo if otro_vehiculo.is_in_group("jugador") else null
		var rival := carro if carro.is_in_group("rival") else otro_vehiculo if otro_vehiculo.is_in_group("rival") else null
		var vel_j := velocidad_previa if carro == jugador else velocidad_otro
		var vel_r := velocidad_otro if carro == jugador else velocidad_previa
		var prioridad_jugador := jugador != null and rival != null and _jugador_atacando_con_prioridad(jugador, rival, vel_j, vel_r, punto_global)
		var prioridad_rival := jugador != null and rival != null and not prioridad_jugador and _rival_atacando_con_prioridad(rival, jugador, vel_r, vel_j, punto_global)
		if prioridad_jugador:
			var impulso_jugador := normal_plana * (fuerza * 0.22) if carro == jugador else -normal_plana * (fuerza * 0.22)
			var impulso_rival := -normal_plana * (fuerza * 1.45) if carro == jugador else normal_plana * (fuerza * 1.45)
			_agregar_impulso(jugador, impulso_jugador)
			_agregar_impulso(rival, impulso_rival)
			_aplicar_perdida(jugador, perdida_velocidad * 0.14)
			_aplicar_perdida(rival, perdida_velocidad * 0.55)
			_notificar_impacto(jugador, punto_global, impulso_jugador, maxf(velocidad_impacto * 0.40, 1.8), false)
			_notificar_impacto(rival, punto_global, impulso_rival, maxf(velocidad_impacto, fuerza * 2.2), true)
		elif prioridad_rival:
			var impulso_jugador := normal_plana * (fuerza * 1.38) if carro == jugador else -normal_plana * (fuerza * 1.38)
			var impulso_rival := -normal_plana * (fuerza * 0.24) if carro == jugador else normal_plana * (fuerza * 0.24)
			_agregar_impulso(jugador, impulso_jugador)
			_agregar_impulso(rival, impulso_rival)
			_aplicar_perdida(jugador, perdida_velocidad * 0.50)
			_aplicar_perdida(rival, perdida_velocidad * 0.16)
			_notificar_impacto(jugador, punto_global, impulso_jugador, maxf(velocidad_impacto, fuerza * 2.1), true)
			_notificar_impacto(rival, punto_global, impulso_rival, maxf(velocidad_impacto * 0.42, 1.8), false)
			if jugador.has_method("marcar_golpe_rival"):
				jugador.call("marcar_golpe_rival")
		else:
			# Quien embiste con más intención/momentum mantiene mejor trayectoria; quien recibe cede espacio.
			var puntaje_carro := _puntaje_empuje_hacia(carro, otro_vehiculo, velocidad_previa - velocidad_otro, -normal_plana)
			var puntaje_otro := _puntaje_empuje_hacia(otro_vehiculo, carro, velocidad_otro - velocidad_previa, normal_plana)
			var carro_es_victima := puntaje_otro > puntaje_carro + 0.20
			var mult_carro := 1.05 if carro_es_victima else 0.45
			var mult_otro := 0.45 if carro_es_victima else 1.05
			var impulso_final_carro := normal_plana * (fuerza * mult_carro)
			var impulso_final_otro := -normal_plana * (fuerza * mult_otro)
			_agregar_impulso(carro, impulso_final_carro)
			_agregar_impulso(otro_vehiculo, impulso_final_otro)
			_aplicar_perdida(carro, perdida_velocidad * (0.85 if carro_es_victima else 0.35))
			_aplicar_perdida(otro_vehiculo, perdida_velocidad * (0.35 if carro_es_victima else 0.85))
			_notificar_impacto(carro, punto_global, impulso_final_carro, velocidad_impacto, carro_es_victima)
			_notificar_impacto(otro_vehiculo, punto_global, impulso_final_otro, velocidad_impacto, not carro_es_victima)
			if carro.is_in_group("jugador") and otro_vehiculo.is_in_group("jugador"):
				if (carro_es_victima or velocidad_impacto >= 8.0) and carro.has_method("marcar_golpe_jugador"):
					carro.call("marcar_golpe_jugador")
				if ((not carro_es_victima) or velocidad_impacto >= 8.0) and otro_vehiculo.has_method("marcar_golpe_jugador"):
					otro_vehiculo.call("marcar_golpe_jugador")
			elif jugador != null and rival != null:
				var j_es_victima := (carro == jugador and carro_es_victima) or (otro_vehiculo == jugador and not carro_es_victima)
				if (j_es_victima or velocidad_impacto >= 5.5) and jugador.has_method("marcar_golpe_rival"):
					jugador.call("marcar_golpe_rival")
	else:
		_agregar_impulso(carro, impulso_carro * (0.45 if es_baranda_estatica else 1.0))
		if not es_barrera_con_respuesta:
			_aplicar_perdida(carro, perdida_velocidad * (0.55 if es_baranda_estatica else 1.0))
			if otro is RigidBody3D:
				otro.apply_central_impulse(-normal_plana * fuerza * otro.mass * 0.22)
		if not es_barrera_con_respuesta and carro.has_method("recibir_impacto_barrera"):
			var es_borde_duro := es_baranda_estatica or es_barrera_con_respuesta
			carro.recibir_impacto_barrera(cierre, normal_plana, punto_global, es_borde_duro)

	if es_baranda_estatica:
		_emitir_feedback_metalico(carro, otro, punto_global, normal_plana, tangente_vel, velocidad_contacto, false)
	elif not es_barrera_con_respuesta:
		generar_chispas_impacto(carro, punto_global, normal_plana, tangente_vel, velocidad_contacto, false)
	if not es_barrera_con_respuesta and not es_baranda_estatica:
		_reproducir_sonido(carro, punto_global, velocidad_impacto)

	var involucra_jugador := carro.is_in_group("jugador") or (es_vehiculo and otro_vehiculo.is_in_group("jugador"))
	var chocado_auto := (carro.has_method("fue_golpeado_por_jugador") and bool(carro.call("fue_golpeado_por_jugador"))) or (carro.has_method("fue_golpeado_por_rival") and bool(carro.call("fue_golpeado_por_rival")))
	if ConfigJuego.dos_jugadores:
		# En 2 jugadores aplica hitstop cuando ambos jugadores chocan entre sí o en un Wall Takedown provocado por otro vehículo.
		involucra_jugador = (es_vehiculo and carro.is_in_group("jugador") and otro_vehiculo.is_in_group("jugador")) or (es_baranda_estatica and chocado_auto)
	elif not involucra_jugador and es_baranda_estatica and chocado_auto:
		involucra_jugador = true
	if involucra_jugador:
		var umbral_hitstop := _leer_ajuste(carro, "umbral_hitstop_choque", 15.0)
		var velocidad_para_hitstop := cierre if es_baranda_estatica else velocidad_impacto
		if velocidad_para_hitstop >= umbral_hitstop:
			_aplicar_hitstop(carro.get_tree(), _leer_ajuste(carro, "duracion_hitstop_choque", 0.03), _leer_ajuste(carro, "escala_hitstop_choque", 0.10))
	return true

static func _procesar_empuje_continuo(carro: CharacterBody3D, otro_vehiculo: CharacterBody3D, punto_global: Vector3, normal_plana: Vector3, tangente_vel: Vector3, vel_carro: Vector3, vel_otro: Vector3, cuadro: int) -> void:
	var id_otro := str(otro_vehiculo.get_instance_id())
	var id_carro := str(carro.get_instance_id())
	var registros: Dictionary = carro.get_meta("ultimo_empuje_continuo_por_objeto", {})
	var registros_otro: Dictionary = otro_vehiculo.get_meta("ultimo_empuje_continuo_por_objeto", {})
	if int(registros.get(id_otro, -1)) == cuadro or int(registros_otro.get(id_carro, -1)) == cuadro:
		return
	registros[id_otro] = cuadro
	registros_otro[id_carro] = cuadro
	carro.set_meta("ultimo_empuje_continuo_por_objeto", registros)
	otro_vehiculo.set_meta("ultimo_empuje_continuo_por_objeto", registros_otro)

	var delta: float = maxf(carro.get_physics_process_delta_time(), 0.001)
	var puntaje_carro := _puntaje_empuje_hacia(carro, otro_vehiculo, vel_carro - vel_otro, -normal_plana)
	var puntaje_otro := _puntaje_empuje_hacia(otro_vehiculo, carro, vel_otro - vel_carro, normal_plana)
	var ambos_jugadores := carro.is_in_group("jugador") and otro_vehiculo.is_in_group("jugador")
	var empujador: CharacterBody3D = null
	var victima: CharacterBody3D = null
	var dir_empuje_victima: Vector3 = Vector3.ZERO
	var fuerza_empuje := 18.0
	var retroceso := 2.5

	if carro.is_in_group("jugador") and otro_vehiculo.is_in_group("rival"):
		if puntaje_carro > 0.20 and puntaje_carro >= puntaje_otro - 0.10:
			empujador = carro
			victima = otro_vehiculo
			dir_empuje_victima = -normal_plana
		elif (otro_vehiculo.has_method("esta_atacando_embestida") and bool(otro_vehiculo.call("esta_atacando_embestida")) and puntaje_otro > puntaje_carro + 0.10) or puntaje_otro > puntaje_carro + 0.35:
			empujador = otro_vehiculo
			victima = carro
			dir_empuje_victima = normal_plana
			fuerza_empuje = 14.0 if bool(otro_vehiculo.call("esta_atacando_embestida")) else 11.5
			retroceso = 3.2
	elif otro_vehiculo.is_in_group("jugador") and carro.is_in_group("rival"):
		if puntaje_otro > 0.20 and puntaje_otro >= puntaje_carro - 0.10:
			empujador = otro_vehiculo
			victima = carro
			dir_empuje_victima = normal_plana
		elif (carro.has_method("esta_atacando_embestida") and bool(carro.call("esta_atacando_embestida")) and puntaje_carro > puntaje_otro + 0.10) or puntaje_carro > puntaje_otro + 0.35:
			empujador = carro
			victima = otro_vehiculo
			dir_empuje_victima = -normal_plana
			fuerza_empuje = 14.0 if bool(carro.call("esta_atacando_embestida")) else 11.5
			retroceso = 3.2
	elif ambos_jugadores:
		fuerza_empuje = 14.5
		retroceso = 3.5
		if puntaje_carro > 0.20 and puntaje_carro >= puntaje_otro + 0.15:
			empujador = carro
			victima = otro_vehiculo
			dir_empuje_victima = -normal_plana
		elif puntaje_otro > 0.20 and puntaje_otro >= puntaje_carro + 0.15:
			empujador = otro_vehiculo
			victima = carro
			dir_empuje_victima = normal_plana
		elif puntaje_carro > 0.20 and puntaje_otro > 0.20:
			# Duelo parejo puerta con puerta entre J1 y J2: roce mutuo con chispas.
			_aplicar_empuje_en_victima(carro, normal_plana * (6.5 * delta), punto_global, true)
			_aplicar_empuje_en_victima(otro_vehiculo, -normal_plana * (6.5 * delta), punto_global, true)
			var rap_duelo := maxf(vel_carro.length(), vel_otro.length())
			if rap_duelo > 4.0:
				_emitir_roce_vehicular(carro, otro_vehiculo, punto_global, normal_plana, tangente_vel, rap_duelo)
			return

	if empujador == null or victima == null:
		return

	_aplicar_empuje_en_victima(victima, dir_empuje_victima * (fuerza_empuje * delta), punto_global, empujador.is_in_group("jugador"))
	_agregar_impulso(empujador, -dir_empuje_victima * (retroceso * delta))
	_aplicar_perdida(empujador, 0.45 * delta)

	var rap_tang := maxf(vel_carro.length(), vel_otro.length())
	if rap_tang > 4.0:
		_emitir_roce_vehicular(empujador, victima, punto_global, normal_plana, tangente_vel, rap_tang)

static func _aplicar_empuje_en_victima(victima: CharacterBody3D, impulso_frame: Vector3, punto_global: Vector3, de_jugador: bool) -> void:
	var dir_horiz := Vector3(impulso_frame.x, 0.0, impulso_frame.z)
	var dir_norm := dir_horiz.normalized() if dir_horiz.length_squared() > 0.0001 else Vector3.ZERO
	var local_hit: Vector3 = victima.global_transform.basis.inverse() * (punto_global - victima.global_position)
	var impulso_local: Vector3 = victima.global_transform.basis.inverse() * dir_norm
	var torque_yaw := local_hit.z * impulso_local.x - local_hit.x * impulso_local.z
	if victima.has_method("recibir_empuje_continuo"):
		victima.call("recibir_empuje_continuo", impulso_frame, torque_yaw * 4.2, de_jugador)
	else:
		_agregar_impulso(victima, impulso_frame)

static func _puntaje_empuje_hacia(atacante: CharacterBody3D, objetivo: CharacterBody3D, vel_rel: Vector3, dir_a_objetivo: Vector3) -> float:
	var puntaje := clampf(vel_rel.dot(dir_a_objetivo), 0.0, 6.0) * 0.45
	var volante := _leer_ajuste(atacante, "volante_actual", 0.0)
	if absf(volante) > 0.12:
		var lateral_volante := atacante.global_transform.basis.x * signf(volante)
		var hacia := (objetivo.global_position - atacante.global_position)
		hacia.y = 0.0
		if hacia.length_squared() > 0.01 and lateral_volante.dot(hacia.normalized()) > 0.20:
			puntaje += clampf(absf(volante), 0.15, 1.0) * 1.25
	if _leer_bool(atacante, "corre") or _leer_bool(atacante, "_turbo_activo") or _leer_bool(atacante, "en_rebufo") or _leer_ajuste(atacante, "impulso_rebase", 0.0) > 0.05:
		puntaje += 0.85
	return puntaje

static func _emitir_roce_vehicular(carro: CharacterBody3D, otro: Object, punto: Vector3, normal: Vector3, tangente_vel: Vector3, rapidez: float) -> void:
	var id_otro := str(otro.get_instance_id())
	var cuadro := Engine.get_physics_frames()
	var reg_chispas: Dictionary = carro.get_meta("ultima_chispa_auto_por_objeto", {})
	var cd_chispas := maxi(1, int(round(COOLDOWN_CHISPAS_ROCE_AUTO * Engine.physics_ticks_per_second)))
	if cuadro - int(reg_chispas.get(id_otro, -1000000)) >= cd_chispas:
		reg_chispas[id_otro] = cuadro
		carro.set_meta("ultima_chispa_auto_por_objeto", reg_chispas)
		generar_chispas_impacto(carro, punto, normal, tangente_vel, rapidez, true)

	var reg_snd: Dictionary = carro.get_meta("ultimo_sonido_roce_auto", {})
	var cd_snd := maxi(1, int(round(0.38 * Engine.physics_ticks_per_second)))
	if cuadro - int(reg_snd.get(id_otro, -1000000)) >= cd_snd:
		reg_snd[id_otro] = cuadro
		carro.set_meta("ultimo_sonido_roce_auto", reg_snd)
		_reproducir_sonido_metal(carro, punto, rapidez, true)

static func _emitir_feedback_metalico(carro: CharacterBody3D, superficie: Object, punto: Vector3, normal: Vector3, tangente_vel: Vector3, intensidad: float, raspando: bool) -> void:
	var id_superficie := str(superficie.get_instance_id())
	var cuadro := Engine.get_physics_frames()

	# Las chispas salen de forma continua al rozar rápido contra la baranda (~22 ráfagas/s).
	if not raspando or intensidad >= 1.2:
		var registros_chispas: Dictionary = carro.get_meta("ultima_chispa_metalica_por_superficie", {})
		var cooldown_chispas := maxi(1, int(round(COOLDOWN_CHISPAS_RASPADO * Engine.physics_ticks_per_second)))
		var cuadro_chispas_prev := int(registros_chispas.get(id_superficie, -1000000))
		if not raspando or cuadro - cuadro_chispas_prev >= cooldown_chispas:
			registros_chispas[id_superficie] = cuadro
			carro.set_meta("ultima_chispa_metalica_por_superficie", registros_chispas)
			generar_chispas_impacto(carro, punto, normal, tangente_vel, intensidad, raspando)

	# El sonido mantiene un cooldown más espaciado para no saturar al raspar.
	var registros_sonido: Dictionary = carro.get_meta("ultimo_feedback_metalico_por_superficie", {})
	var cooldown_sonido := maxi(1, int(round(COOLDOWN_RASPADO_METALICO * Engine.physics_ticks_per_second)))
	var cuadro_sonido_prev := int(registros_sonido.get(id_superficie, -1000000))
	if raspando and cuadro - cuadro_sonido_prev < cooldown_sonido:
		return
	registros_sonido[id_superficie] = cuadro
	carro.set_meta("ultimo_feedback_metalico_por_superficie", registros_sonido)
	_reproducir_sonido_metal(carro, punto, intensidad, raspando)

static func generar_chispas_impacto(origen: Node3D, punto: Vector3, normal: Vector3, tangente_vel: Vector3, intensidad: float, raspando: bool) -> void:
	if origen == null or not is_instance_valid(origen) or origen.get_tree() == null:
		return
	var arbol := origen.get_tree()
	var contenedor: Node = arbol.current_scene if arbol.current_scene else arbol.root
	if contenedor == null:
		return

	_asegurar_recursos_chispa()
	var norm_segura := normal.normalized() if normal.length_squared() > 0.001 else Vector3.UP

	var particulas := CPUParticles3D.new()
	particulas.name = "ChispasMetalImpacto"
	particulas.one_shot = true
	particulas.explosiveness = 0.92
	var cantidad_base := 9 if raspando else 22
	if not raspando and intensidad > 10.0:
		cantidad_base = 28
	particulas.amount = cantidad_base
	particulas.lifetime = 0.34 if raspando else 0.42
	particulas.set_particle_flag(CPUParticles3D.PARTICLE_FLAG_ALIGN_Y_TO_VELOCITY, true)

	# Dirigir chispas hacia afuera del metal, arriba y ligeramente atrás respecto al movimiento
	var tang_horiz := Vector3(tangente_vel.x, 0.0, tangente_vel.z)
	var dir_atras := -tang_horiz.normalized() if tang_horiz.length_squared() > 1.0 else Vector3.ZERO
	var dir_chorro := (norm_segura * 0.72 + Vector3.UP * 0.52 + dir_atras * 0.45).normalized()
	particulas.direction = dir_chorro
	particulas.spread = 38.0 if raspando else 52.0
	particulas.gravity = Vector3(0.0, -14.0, 0.0)
	particulas.initial_velocity_min = 4.0 if raspando else 5.0
	particulas.initial_velocity_max = clampf(5.5 + intensidad * 0.35, 7.5, 13.5)
	particulas.scale_amount_min = 0.65
	particulas.scale_amount_max = 1.25
	particulas.scale_amount_curve = _curva_chispa
	particulas.color_ramp = _gradiente_chispa
	particulas.mesh = _malla_chispa

	contenedor.add_child(particulas)
	# Desplazar 15 cm fuera del plano para evitar que la malla de la baranda o carro las tape
	particulas.global_position = punto + norm_segura * 0.15 + Vector3.UP * 0.12
	arbol.create_timer(0.55, true, false, true).timeout.connect(func():
		if is_instance_valid(particulas):
			particulas.queue_free()
	)

static func _asegurar_recursos_chispa() -> void:
	if _malla_chispa == null:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.vertex_color_use_as_albedo = true
		mat.albedo_color = Color.WHITE
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.62, 0.14)
		mat.emission_energy_multiplier = 3.6
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var box := BoxMesh.new()
		box.size = Vector3(0.032, 0.24, 0.032)
		box.material = mat
		_malla_chispa = box
	if _curva_chispa == null:
		var c := Curve.new()
		c.add_point(Vector2(0.0, 1.0))
		c.add_point(Vector2(0.65, 0.75))
		c.add_point(Vector2(1.0, 0.08))
		_curva_chispa = c
	if _gradiente_chispa == null:
		var g := Gradient.new()
		g.set_color(0, Color(1.0, 0.96, 0.78, 1.0))
		g.add_point(0.35, Color(1.0, 0.58, 0.10, 1.0))
		g.set_color(1, Color(0.95, 0.20, 0.02, 0.0))
		_gradiente_chispa = g

static func _reproducir_sonido_metal(carro: CharacterBody3D, punto: Vector3, intensidad: float, raspando: bool) -> void:
	if not ResourceLoader.exists(SONIDO_RASPADO_METALICO):
		return
	var stream := load(SONIDO_RASPADO_METALICO) as AudioStream
	if stream == null:
		return
	var sonido := AudioStreamPlayer3D.new()
	sonido.stream = stream
	sonido.pitch_scale = clampf((1.12 if raspando else 1.0) + randf_range(-0.05, 0.05) - intensidad * 0.12, 0.82, 1.2)
	sonido.volume_db = -14.0 if raspando else lerpf(-8.0, 0.0, clampf(intensidad / 18.0, 0.0, 1.0))
	sonido.max_distance = 60.0
	carro.get_tree().root.add_child(sonido)
	sonido.global_position = punto
	sonido.play()
	sonido.finished.connect(sonido.queue_free)

static func _jugador_atacando_con_prioridad(jugador: CharacterBody3D, rival: CharacterBody3D, velocidad_jugador: Vector3, velocidad_rival: Vector3, punto_global: Vector3) -> bool:
	var hacia_rival := rival.global_position - jugador.global_position
	if hacia_rival.length_squared() < 0.01:
		return false
	var hacia_rival_normalizado := hacia_rival.normalized()
	var frente_jugador := -jugador.global_transform.basis.z
	if hacia_rival_normalizado.dot(frente_jugador) < -0.35:
		return false
	var velocidad_de_cierre := (velocidad_jugador - velocidad_rival).dot(hacia_rival_normalizado)
	if velocidad_de_cierre < -1.0:
		return false
	var local_hit_rival: Vector3 = rival.global_transform.basis.inverse() * (punto_global - rival.global_position)
	var golpe_esquina_trasera := local_hit_rival.z > 0.18 and absf(local_hit_rival.x) > 0.28
	var golpe_lateral := absf(local_hit_rival.x) > 0.40 and absf(local_hit_rival.z) < 1.55
	var embestida_frontal := hacia_rival_normalizado.dot(frente_jugador) > 0.25 and velocidad_de_cierre >= 1.5
	var impulso_lateral := absf(velocidad_jugador.dot(jugador.global_transform.basis.x)) > 1.0
	var maniobra := impulso_lateral or _leer_bool(jugador, "freno_mano_activo") or absf(_leer_ajuste(jugador, "angulo_deslizamiento", 0.0)) > 0.12 or absf(_leer_ajuste(jugador, "volante_actual", 0.0)) > 0.14 or absf(_leer_ajuste(jugador, "giro_angular_actual", 0.0)) > 0.25
	var turbo_o_rebufo := _leer_bool(jugador, "corre") or _leer_bool(jugador, "en_rebufo") or _leer_ajuste(jugador, "impulso_rebase", 0.0) > 0.05
	if rival.has_method("esta_atacando_embestida") and bool(rival.call("esta_atacando_embestida")) and not turbo_o_rebufo:
		var local_hit_jugador: Vector3 = jugador.global_transform.basis.inverse() * (punto_global - jugador.global_position)
		var pit_al_jugador := local_hit_jugador.z > 0.20 and absf(local_hit_jugador.x) > 0.28
		var puntaje_rival := _puntaje_empuje_hacia(rival, jugador, velocidad_rival - velocidad_jugador, -hacia_rival_normalizado)
		var puntaje_jugador := _puntaje_empuje_hacia(jugador, rival, velocidad_jugador - velocidad_rival, hacia_rival_normalizado)
		if pit_al_jugador or puntaje_rival > puntaje_jugador + 0.20:
			return false
	return turbo_o_rebufo or embestida_frontal or golpe_esquina_trasera or (golpe_lateral and maniobra)

static func _rival_atacando_con_prioridad(rival: CharacterBody3D, jugador: CharacterBody3D, velocidad_rival: Vector3, velocidad_jugador: Vector3, punto_global: Vector3) -> bool:
	var local_hit_jugador: Vector3 = jugador.global_transform.basis.inverse() * (punto_global - jugador.global_position)
	var pit_al_jugador := local_hit_jugador.z > 0.20 and absf(local_hit_jugador.x) > 0.28
	var hacia_j := jugador.global_position - rival.global_position
	if hacia_j.length_squared() < 0.01:
		return false
	var dir_r_j := Vector3(hacia_j.x, 0.0, hacia_j.z).normalized()
	var puntaje_r := _puntaje_empuje_hacia(rival, jugador, velocidad_rival - velocidad_jugador, dir_r_j)
	var puntaje_j := _puntaje_empuje_hacia(jugador, rival, velocidad_jugador - velocidad_rival, -dir_r_j)
	var en_embestida := rival.has_method("esta_atacando_embestida") and bool(rival.call("esta_atacando_embestida"))
	if en_embestida and (pit_al_jugador or puntaje_r >= puntaje_j):
		return true
	return pit_al_jugador and puntaje_r > puntaje_j + 0.20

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
	if nodo == null or not (propiedad in nodo):
		return valor_defecto
	var val: Variant = nodo.get(propiedad)
	return float(val) if val != null else valor_defecto

static func _leer_bool(nodo: Object, propiedad: String) -> bool:
	if nodo == null or not (propiedad in nodo):
		return false
	var val: Variant = nodo.get(propiedad)
	return bool(val) if val != null else false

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
