extends CharacterBody3D

const RESPUESTA_IMPACTO := preload("res://impacto_vehicular.gd")
const ESTELA_VIENTO_SCN := preload("res://estela_viento_rebufo.gd")

## Rival AI - Sistema de Conducción Competitiva y Combate Arcade
## Diseñado para emular el comportamiento de un jugador real en pista:
##  1. Rubber-band adaptativo: regula dinámicamente la velocidad según la distancia relativa
##     al jugador para mantener carreras cerradas y emocionantes.
##  2. Pure Pursuit con Look-Ahead: anticipa las curvas con suavizado de dirección y reducción
##     realista de velocidad en el vértice para evitar salidas de pista.
##  3. Rebase y Rebufo (Slipstream): al rodar detrás del jugador, aprovecha el rebufo para
##     tomar la línea exterior/interior y ejecutar adelantamientos limpios.
##  4. Embestida / Estrellamiento Físico: si rueda rueda-a-rueda con el jugador, busca el
##     contacto intencional para empujarlo fuera de la trazada ideal con chispas de colisión.
##  5. Uso Autónomo de Poderes:
##     - Cohetes: dispara proyectiles guiados al jugador cuando éste va al frente.
##     - Turbo Nitro: activa aceleración explosiva con llamas en el escape.
##     - Recolección de Esferas: reacciona y aprovecha las esferas de la pista.
##  6. Reacción al Daño: trompo acrobático, humo y pérdida de control al ser impactado.

enum Estado { CORRER, REBASAR, EMPUJAR, TURBO, IMPACTADO, LENTO, REVERSA }

# --- Parámetros de Rendimiento (configurables en Inspector) ---
@export var velocidad_maxima: float = 26.4     # m/s base (~95 km/h, ritmo competitivo constante)
@export var aceleracion: float = 9.6          # m/s²
@export var velocidad_giro: float = 3.4       # rad/s de velocidad angular
@export var distancia_llegada: float = 5.0    # metros para avanzar al próximo waypoint
@export var agresividad: float = 1.0         # 0.0 a 1.0 (nivel de hostilidad y empuje)

@export_group("PIT y descontrol")
@export var umbral_cierre_impacto: float = 1.4
@export var ganancia_impulso_impacto: float = 0.28
@export var impulso_maximo_impacto: float = 5.8
@export var cooldown_impacto_pareja: float = 0.16
@export var perdida_velocidad_impacto: float = 0.08
@export var umbral_lateral_impacto: float = 0.55
@export var velocidad_min_stun: float = 1.8
@export var duracion_stun_min: float = 0.26
@export var duracion_stun_max: float = 0.88
@export_range(0.0, 1.0, 0.01) var autoridad_direccion_stun: float = 0.08
@export var agarre_lateral_stun: float = 1.65
@export var amortiguacion_yaw_impacto: float = 4.2
@export var ganancia_yaw_pit: float = 0.22
@export var yaw_impacto_maximo: float = 3.4

@export_group("Takedown y recuperación")
@export var umbral_takedown_velocidad: float = 18.0
@export var umbral_takedown_barrera: float = 7.2
@export var umbral_takedown_yaw: float = 1.4
@export var duracion_takedown: float = 1.35
@export var impulso_vertical_takedown: float = 3.4

@export_group("Game Feel")
@export_range(0.0, 0.08, 0.005) var duracion_hitstop_choque: float = 0.03
@export var umbral_hitstop_choque: float = 15.0
@export_range(0.04, 0.4, 0.01) var escala_hitstop_choque: float = 0.10

# --- Tiempos y Castigos (compatibilidad) ---
@export var radio_onda: float = 5.0
@export var recarga_onda: float = 5.0
@export var castigo: float = 2.78
@export var tiempo_lento: float = 3.0

# --- Ruta y Progreso (inyectada por pista.gd) ---
@export var ruta: Array[Vector3] = []
var indice: int = 0
var vueltas: int = 0

# --- Estado Interno ---
var estado: Estado = Estado.CORRER
var velocidad_actual: float = 0.0
var _empuje_choque_temporal: Vector3 = Vector3.ZERO
var _velocidad_derrape_impacto: Vector3 = Vector3.ZERO
var _yaw_choque: float = 0.0
var _stun_timer: float = 0.0
var _stun_intensidad: float = 0.0
var _stun_duracion_total: float = 0.0
var _bloqueo_ia_choque_timer: float = 0.0
var _ultimo_golpe_jugador_timer: float = 0.0
var _roll_choque: float = 0.0
var _pitch_choque: float = 0.0
var _takedown_activo: bool = false
var _takedown_timer: float = 0.0
var _takedown_yaw: float = 0.0
var _ultima_posicion_segura: Vector3 = Vector3.ZERO
var _ultima_rotacion_segura: Vector3 = Vector3.ZERO
var _velocidad_objetivo: float = 25.5
var _aceleracion_actual: float = 8.5
var _factor_rubber_band: float = 1.0

# --- Desplazamiento Lateral de Carril ---
var _desplazamiento_lateral: float = 0.0
var _desplazamiento_objetivo: float = 0.0

# --- Sensores de Evasión de Obstáculos y Rebase ---
var _sesgo_evasion_volante: float = 0.0
var _urgencia_evasion: float = 0.0
var _cooldown_rebase_lado: float = 0.0

# --- Detección de Atasco y Maniobra de Reversa ---
var _tiempo_atascado: float = 0.0
var _empuje_lateral_muro: float = 0.0
var _maniobra_reversa: bool = false
var _timer_reversa: float = 0.0
var _giro_reversa: float = 0.0

# --- Navegación NavMesh (pathfinding real que rodea muros) ---
var _nav_agent: NavigationAgent3D = null

# --- Combate y Poderes ---
@export var cohetes_cargados: int = 1
var _timer_misil: float = 12.0
var _timer_turbo: float = 8.0
var _turbo_activo: bool = false
var _turbo_tiempo_restante: float = 0.0
var _mejora_velocidad_temporal: float = 0.0
var _timer_mejora: float = 0.0

# --- Tiempos de Impacto y Ataque ---
var reloj_impactado: float = 0.0
var reloj_lento: float = 0.0
var reloj_onda: float = 15.0
var _cooldown_choque: float = 0.0
var _ya_rebaso_aviso: bool = false
var _embestida_timer: float = 0.0
var _cooldown_embestida: float = 4.0
var _eval_embestida_timer: float = 0.5
var _modo_ataque_pit: bool = false
var _objetivo_embestida: Node3D = null
var volante_actual: float = 0.0

# --- Efectos Visuales ---
var _llamas_turbo: Array[MeshInstance3D] = []
var _luz_turbo: OmniLight3D = null
var _modelo: Node3D = null
var _modelo_rot_base: Vector3 = Vector3(0.0, PI, 0.0)
var _tween_trompo: Tween = null
var _estela_viento: ESTELA_VIENTO_SCN = null

# --- Jugador Objetivo y Referencias de Pista ---
var jugador: Node3D = null
var _pista_ref: Node = null
var _partida_ref: Node = null

func _ready() -> void:
	add_to_group("rival")
	floor_snap_length = 3.0
	floor_constant_speed = true
	collision_layer = 8
	collision_mask = 1 | 2 | 8 # Capa 1 (pista y jugador) + Capa 2 (obstáculos) + Capa 8 (rivales)
	_ultima_posicion_segura = global_position
	_ultima_rotacion_segura = rotation
	
	_modelo = get_node_or_null("Modelo")
	if _modelo:
		_modelo_rot_base = _modelo.rotation
	_buscar_jugador()
	_crear_faros_delanteros()
	_crear_visual_turbo()
	_estela_viento = ESTELA_VIENTO_SCN.new()
	_estela_viento.name = "EstelaVientoRebufo"
	add_child(_estela_viento)
	
	# Desfase lateral según el rival para no calcar exactamente la misma línea
	if "Fenyr" in name or "1" in name:
		_desplazamiento_lateral = 1.2
	else:
		_desplazamiento_lateral = -1.2
	_desplazamiento_objetivo = _desplazamiento_lateral
	
	_timer_misil = randf_range(7.0, 14.0)
	_timer_turbo = randf_range(4.5, 10.0)
	
	# --- NavigationAgent3D: pathfinding real que rodea muros ---
	_nav_agent = NavigationAgent3D.new()
	_nav_agent.name = "NavAgente"
	_nav_agent.path_desired_distance = 2.0        # distancia para avanzar al siguiente nodo del path
	_nav_agent.target_desired_distance = distancia_llegada
	_nav_agent.max_speed = velocidad_maxima * 1.4
	_nav_agent.path_max_distance = 8.0            # re-calcula si se desvía más de 8m del path
	_nav_agent.avoidance_enabled = true           # evasión RVO entre rivales
	_nav_agent.radius = 1.6                       # radio del agente (mismo que NavMesh)
	_nav_agent.avoidance_layers = 8               # capa 8 (rivales se evitan entre sí)
	_nav_agent.avoidance_mask  = 8
	add_child(_nav_agent)

func _progreso_auto(auto: Node3D) -> float:
	if not is_instance_valid(_pista_ref):
		_pista_ref = get_tree().get_first_node_in_group("pista")
	if not is_instance_valid(_partida_ref):
		_partida_ref = get_tree().get_first_node_in_group("partida")
	if not is_instance_valid(_pista_ref) or not ("progreso_carrera" in _pista_ref):
		return 0.0
	var v := 0
	var en_inicio := false
	if auto.is_in_group("jugador"):
		if is_instance_valid(_partida_ref):
			if auto.get("jugador_id") == 2 and "vueltas_p2" in _partida_ref:
				v = int(_partida_ref.vueltas_p2)
			elif "hechas" in _partida_ref:
				v = int(_partida_ref.hechas)
		if "siguiente_cp" in auto:
			en_inicio = int(auto.siguiente_cp) == 0
	elif "vueltas" in auto:
		v = int(auto.vueltas)
		if "indice" in auto:
			en_inicio = int(auto.indice) <= 2
	return float(_pista_ref.progreso_carrera(auto.global_position, v, en_inicio))

func _buscar_jugador() -> void:
	var jugadores: Array[Node] = get_tree().get_nodes_in_group("jugador")
	if jugadores.is_empty():
		return
	var mejor_prog: float = -999999.0
	var mejor_j: Node3D = null
	for j in jugadores:
		if j is Node3D and is_instance_valid(j) and j.is_inside_tree():
			var prog_j: float = _progreso_auto(j as Node3D)
			if prog_j > mejor_prog:
				mejor_prog = prog_j
				mejor_j = j as Node3D
	jugador = mejor_j

func _jugador_cercano(max_dist: float = 999999.0) -> Node3D:
	var jugadores: Array[Node] = get_tree().get_nodes_in_group("jugador")
	var mejor_d: float = max_dist
	var mejor_j: Node3D = null
	for j in jugadores:
		if j is Node3D and is_instance_valid(j) and j.is_inside_tree():
			var d: float = global_position.distance_to(j.global_position)
			if d < mejor_d:
				mejor_d = d
				mejor_j = j as Node3D
	return mejor_j

func _physics_process(delta: float) -> void:
	_empuje_choque_temporal = _empuje_choque_temporal.move_toward(Vector3.ZERO, 14.0 * delta)
	_stun_timer = maxf(_stun_timer - delta, 0.0)
	_bloqueo_ia_choque_timer = maxf(_bloqueo_ia_choque_timer - delta, 0.0)
	_ultimo_golpe_jugador_timer = maxf(_ultimo_golpe_jugador_timer - delta, 0.0)
	_cooldown_embestida = maxf(_cooldown_embestida - delta, 0.0)
	_eval_embestida_timer = maxf(_eval_embestida_timer - delta, 0.0)
	if _embestida_timer > 0.0:
		_embestida_timer = maxf(_embestida_timer - delta, 0.0)
		if _embestida_timer <= 0.0:
			_objetivo_embestida = null
			if estado == Estado.EMPUJAR:
				estado = Estado.CORRER
	_stun_intensidad = clampf(_stun_timer / maxf(_stun_duracion_total, 0.001), 0.0, 1.0)
	_yaw_choque = move_toward(_yaw_choque, 0.0, amortiguacion_yaw_impacto * delta)
	var agarre_actual := lerpf(9.5, agarre_lateral_stun, _stun_intensidad)
	_velocidad_derrape_impacto = _velocidad_derrape_impacto.move_toward(Vector3.ZERO, agarre_actual * delta)
	_roll_choque = move_toward(_roll_choque, 0.0, (1.8 + agarre_actual) * delta)
	_pitch_choque = move_toward(_pitch_choque, 0.0, (1.5 + agarre_actual) * delta)
	if _takedown_activo:
		_procesar_takedown(delta)
		return
	# Manejo de Maniobra de Reversa (desatasco inteligente si chocó con un muro/barrera)
	if _maniobra_reversa:
		estado = Estado.REVERSA
		_timer_reversa -= delta
		if _timer_reversa <= 0.0:
			_maniobra_reversa = false
			velocidad_actual = 6.0
			_tiempo_atascado = 0.0
			estado = Estado.CORRER
			if not ruta.is_empty():
				indice = (indice + 1) % ruta.size()
		else:
			# Retroceder brevemente con suave corrección angular (sin dar media vuelta)
			rotate_y(_giro_reversa * 1.0 * delta)
			velocity += get_gravity() * delta
			var atras_vec: Vector3 = transform.basis.z * 6.5 + _empuje_choque_temporal
			velocity.x = atras_vec.x
			velocity.z = atras_vec.z
			var velocidad_previa_reversa: Vector3 = velocity
			move_and_slide()
			_procesar_colisiones_fisicas(velocidad_previa_reversa)
			return

	# Refrescar referencia al jugador periódicamente si es necesario
	if not is_instance_valid(jugador) or Engine.get_physics_frames() % 60 == 0:
		_buscar_jugador()
	
	# 1. Temporizadores de impacto y poderes
	reloj_impactado = maxf(reloj_impactado - delta, 0.0)
	reloj_lento = maxf(reloj_lento - delta, 0.0)
	_cooldown_choque = maxf(_cooldown_choque - delta, 0.0)
	
	if _timer_mejora > 0.0:
		_timer_mejora = maxf(_timer_mejora - delta, 0.0)
		if _timer_mejora <= 0.0:
			_mejora_velocidad_temporal = 0.0
	
	# Manejo de turbo
	if _turbo_activo:
		_turbo_tiempo_restante -= delta
		if _turbo_tiempo_restante <= 0.0:
			_desactivar_turbo()
	else:
		_timer_turbo -= delta
		if _timer_turbo <= 0.0 and reloj_impactado <= 0.0:
			_intentar_activar_turbo()
	
	# Manejo de disparo de misiles
	_timer_misil -= delta
	if _timer_misil <= 0.0 and reloj_impactado <= 0.0:
		_intentar_disparar_cohete()
	
	# 2. Rubber-banding y evaluación de estado relativo al jugador
	_actualizar_rubber_band()
	
	# 3. Escaneo sensorial de obstáculos frontales, chicanas y rebase
	_escanear_entorno(delta)
	_evaluar_oportunidad_embestida()
	
	# 4. Navegación y Volante (Pure Pursuit + Evasión sensorial)
	var volante: float = _calcular_volante(delta)
	var autoridad_direccion := lerpf(1.0, autoridad_direccion_stun, _stun_intensidad)
	volante_actual = clampf(-volante * autoridad_direccion, -1.0, 1.0)
	
	# 5. Reducción mínima de velocidad en curvas cerradas o tráfico para mantener presión alta
	var factor_curva: float = 1.0
	if absf(volante) > 0.42:
		factor_curva = clampf(1.0 - (absf(volante) - 0.42) * 0.18, 0.88, 1.0)
	
	var factor_obstaculo: float = 1.0
	if _urgencia_evasion > 0.40:
		factor_obstaculo = clampf(1.0 - (_urgencia_evasion - 0.40) * 0.25, 0.82, 1.0)
	
	# 6. Cálculo de velocidad objetivo según estado
	var tope: float = (velocidad_maxima + _mejora_velocidad_temporal) * _factor_rubber_band * factor_curva * factor_obstaculo
	_aceleracion_actual = aceleracion * 1.15
	
	if reloj_impactado > 0.0:
		estado = Estado.IMPACTADO
		tope = 1.0
		volante = 0.0 # Pierde control durante el trompo
		_aceleracion_actual = aceleracion * 2.0
	elif reloj_lento > 0.0:
		estado = Estado.LENTO
		tope = (velocidad_maxima - castigo) * 0.85
		_aceleracion_actual = aceleracion * 0.85
	elif _turbo_activo:
		estado = Estado.TURBO
		tope = maxf(tope, velocidad_maxima * _factor_rubber_band) * 1.34
		_aceleracion_actual = aceleracion * 2.8
	elif estado == Estado.EMPUJAR:
		tope *= 1.08
	elif _stun_timer <= 0.0 and _embestida_timer <= 0.0:
		estado = Estado.CORRER
	if _stun_intensidad > 0.0 and reloj_impactado <= 0.0:
		# La IA deja de pelear contra el empuje y conserva casi toda su velocidad.
		_aceleracion_actual *= lerpf(1.0, 0.28, _stun_intensidad)
	
	_velocidad_objetivo = tope
	velocidad_actual = move_toward(velocidad_actual, _velocidad_objetivo, _aceleracion_actual * delta)
	
	# 6. Rotación y Dirección
	var proporcion_giro: float = clampf(velocidad_actual / velocidad_maxima, 0.0, 1.3)
	rotate_y((volante * autoridad_direccion * velocidad_giro * proporcion_giro + _yaw_choque) * delta)
	
	# 7. Vectores de movimiento y gravedad
	velocity += get_gravity() * delta
	var adelante_vec: Vector3 = -transform.basis.z * velocidad_actual + _empuje_choque_temporal + _velocidad_derrape_impacto
	velocity.x = adelante_vec.x
	velocity.z = adelante_vec.z
	
	if is_on_floor() and reloj_impactado <= 0.0:
		floor_snap_length = 3.0
		var nf: Vector3 = get_floor_normal()
		if nf.y > 0.3:
			velocity.y = -(nf.x * velocity.x + nf.z * velocity.z) / nf.y
	
	# 8. Mover y procesar colisiones físicas arcade (empuje/estrellamiento)
	var velocidad_previa_impacto: Vector3 = velocity
	move_and_slide()
	
	if not is_on_floor() and reloj_impactado <= 0.0:
		apply_floor_snap()
	
	# Garantizar que el modelo visual vuelva siempre a su alineación frontal tras un impacto
	if is_instance_valid(_modelo) and reloj_impactado <= 0.0 and (not _tween_trompo or not _tween_trompo.is_running()):
		_modelo.rotation.x = lerp_angle(_modelo.rotation.x, _modelo_rot_base.x + _pitch_choque, 1.0 - exp(-10.0 * delta))
		_modelo.rotation.y = lerp_angle(_modelo.rotation.y, _modelo_rot_base.y, 1.0 - exp(-14.0 * delta))
		_modelo.rotation.z = lerp_angle(_modelo.rotation.z, _modelo_rot_base.z + _roll_choque, 1.0 - exp(-10.0 * delta))
	
	_procesar_colisiones_fisicas(velocidad_previa_impacto)
	_detectar_y_escapar_atasco(delta)
	if is_instance_valid(_estela_viento):
		var vel_h_viento := Vector2(velocity.x, velocity.z).length()
		_estela_viento.actualizar(delta, vel_h_viento, estado == Estado.REBASAR, _turbo_activo)
	if is_on_floor() and get_slide_collision_count() == 0 and _stun_timer <= 0.0 and _bloqueo_ia_choque_timer <= 0.0:
		_ultima_posicion_segura = global_position
		_ultima_rotacion_segura = rotation

func _calcular_volante(delta: float) -> float:
	if ruta.is_empty():
		return 0.0
	
	var destino_base: Vector3 = ruta[indice]
	
	# Look-ahead: interpolar con el punto siguiente para un trazado suave
	var idx_sig: int = (indice + 1) % ruta.size()
	var p_sig: Vector3 = ruta[idx_sig]
	var seg_fwd: Vector3 = (p_sig - destino_base).normalized()
	if seg_fwd.length_squared() < 0.001:
		seg_fwd = -global_transform.basis.z
	var seg_der: Vector3 = Vector3(-seg_fwd.z, 0.0, seg_fwd.x)
	
	# Progreso a lo largo del trazado de pista (independiente de la rotación del carro)
	var dist_p: float = plana(global_position, destino_base)
	var hacia_tr: Vector3 = global_position - destino_base
	hacia_tr.y = 0.0
	var prog_tramo: float = hacia_tr.dot(seg_fwd)
	
	# Avanzar al siguiente waypoint si se alcanzó o si ya quedó atrás en la pista
	if dist_p < distancia_llegada or (prog_tramo > 1.5 and dist_p < 14.0):
		indice = (indice + 1) % ruta.size()
		if indice == 0:
			vueltas += 1
			print(name, " completó vuelta ", vueltas)
			_verificar_victoria_rival()
		destino_base = ruta[indice]
		idx_sig = (indice + 1) % ruta.size()
		p_sig = ruta[idx_sig]
		seg_fwd = (p_sig - destino_base).normalized()
		if seg_fwd.length_squared() < 0.001:
			seg_fwd = -global_transform.basis.z
		seg_der = Vector3(-seg_fwd.z, 0.0, seg_fwd.x)
	
	# =================================================================
	# CONTROL ANTI-SENTIDO CONTRARIO:
	# El carro SIEMPRE debe avanzar en la dirección de la carrera (seg_fwd).
	# Si por un choque o trompo quedó mirando hacia atrás (alineacion < 0.2),
	# fuerza un giro correctivo inmediato hacia el sentido de la pista.
	# =================================================================
	var fwd_carro: Vector3 = -global_transform.basis.z
	fwd_carro.y = 0.0
	fwd_carro = fwd_carro.normalized()
	var alineacion: float = fwd_carro.dot(seg_fwd)
	if alineacion < 0.2 and _stun_intensidad < 0.45:
		var cross_y: float = fwd_carro.cross(seg_fwd).y
		if absf(cross_y) < 0.05:
			cross_y = -1.0 # Si está a 180° exactos, girar a la derecha
		return clampf(cross_y * 3.0, -1.0, 1.0)
	
	# Suavizado del carril lateral (en pausa breve tras recibir un choque para no rebotar a la línea)
	if _stun_timer <= 0.05 and _bloqueo_ia_choque_timer <= 0.05:
		var tasa_carril: float = 5.8 if _urgencia_evasion > 0.20 else 2.5
		_desplazamiento_lateral = move_toward(_desplazamiento_lateral, _desplazamiento_objetivo, tasa_carril * delta)
	
	# Destino final con offset de carril
	var destino_carril: Vector3 = destino_base + seg_der * _desplazamiento_lateral
	
	# =================================================================
	# PATHFINDING CON NAVMESH (NavigationAgent3D)
	# Si el NavMesh ya está horneado, el agente calcula el mejor camino
	# rodeando muros y obstáculos automáticamente. Si aún no está listo
	# o el bot está recuperándose de un golpe, usa trazado directo sin pelear contra el empuje.
	# =================================================================
	var punto_objetivo: Vector3
	
	var nav_ok: bool = (
		_nav_agent != null
		and _stun_timer <= 0.0
		and _bloqueo_ia_choque_timer <= 0.0
		and not _nav_agent.is_navigation_finished()
		and NavigationServer3D.map_get_iteration_id(
			_nav_agent.get_navigation_map()) > 0
	)
	
	if nav_ok:
		# Actualizar destino en el NavAgent solo si cambió (evita recalcular cada frame)
		if _nav_agent.target_position.distance_squared_to(destino_carril) > 4.0:
			_nav_agent.target_position = destino_carril
		
		# get_next_path_position() devuelve el SIGUIENTE nodo real del path NavMesh
		# → el carro sigue una ruta que ya evita muros desde el origen
		punto_objetivo = _nav_agent.get_next_path_position()
	else:
		# Fallback: Pure Pursuit directo al waypoint (mientras el NavMesh hornea)
		var punto_actual_carril: Vector3 = destino_carril
		var punto_sig_carril: Vector3 = p_sig + seg_der * _desplazamiento_lateral
		punto_objetivo = punto_actual_carril.lerp(punto_sig_carril, 0.35)
	
	# Pure Pursuit: calcular ángulo de giro hacia el punto objetivo
	var hacia: Vector3 = punto_objetivo - global_position
	hacia.y = 0.0
	var local: Vector3 = transform.basis.inverse() * hacia
	var volante: float = clampf(-local.x / maxf(local.z, 2.0), -1.0, 1.0)
	
	# Inyección inmediata del sesgo de evasión sensorial (frontal + lateral de muros)
	# Con NavMesh activo se reduce el peso de los raycasts (el path ya evita paredes)
	var peso_raycasts: float = 0.4 if nav_ok else 1.0
	volante = clampf(volante + (_sesgo_evasion_volante + _empuje_lateral_muro) * peso_raycasts, -1.0, 1.0)
	
	# Embestida oportunista e intencional (solo durante ventana activa _embestida_timer)
	if _embestida_timer > 0.0 and is_instance_valid(_objetivo_embestida) and reloj_impactado <= 0.0 and _urgencia_evasion < 0.30 and _stun_timer <= 0.0 and _bloqueo_ia_choque_timer <= 0.0:
		var punto_ataque: Vector3 = _objetivo_embestida.global_position
		if _modo_ataque_pit:
			# Apuntar a la esquina trasera del jugador para desequilibrar la cola
			punto_ataque += _objetivo_embestida.global_transform.basis.z * 1.35
		else:
			# Apuntar a la puerta lateral adelantando un poco el morro
			punto_ataque -= _objetivo_embestida.global_transform.basis.z * 0.55
		var a_obj: Vector3 = punto_ataque - global_position
		var local_obj: Vector3 = transform.basis.inverse() * a_obj
		if absf(local_obj.z) < 7.0 and absf(local_obj.x) < 5.5:
			var sesgo_choque: float = clampf(-local_obj.x * 0.72, -0.70, 0.70)
			volante = clampf(volante + sesgo_choque * agresividad, -1.0, 1.0)
			estado = Estado.EMPUJAR
		else:
			_embestida_timer = 0.0
			_objetivo_embestida = null
	
	return volante

func _actualizar_rubber_band() -> void:
	if not is_instance_valid(jugador):
		_factor_rubber_band = 1.0
		return
	
	var fwd: Vector3 = -global_transform.basis.z
	var diff: Vector3 = jugador.global_position - global_position
	var dist_proyectada: float = diff.dot(fwd)
	if is_instance_valid(_pista_ref) and ("progreso_carrera" in _pista_ref):
		dist_proyectada = _progreso_auto(jugador) - _progreso_auto(self)
	
	if dist_proyectada > 1.0:
		_ya_rebaso_aviso = false
		# El jugador líder va al frente (1J o 2J) -> Catch-up progresivo más firme si los dejan botados
		if dist_proyectada > 90.0:
			_factor_rubber_band = 1.38
		elif dist_proyectada > 45.0:
			_factor_rubber_band = 1.29
		elif dist_proyectada > 18.0:
			_factor_rubber_band = 1.19
		elif dist_proyectada > 4.0:
			_factor_rubber_band = 1.10
		else:
			_factor_rubber_band = 1.05
		
		# Rebufo y adelantamiento: cambiar de carril para rebasar limpiamente
		if dist_proyectada < 16.0 and diff.length() < 18.0 and _urgencia_evasion < 0.30:
			estado = Estado.REBASAR
			_factor_rubber_band = maxf(_factor_rubber_band, 1.15)
			var diff_local: Vector3 = transform.basis.inverse() * diff
			var lado_jugador: float = signf(diff_local.x) if absf(diff_local.x) > 0.4 else -signf(_desplazamiento_lateral)
			_desplazamiento_objetivo = -lado_jugador * randf_range(2.2, 3.6)
	else:
		# El rival lidera sobre el jugador: mantiene carrera reñida sin escaparse de forma inalcanzable
		var ventaja: float = -dist_proyectada
		if ventaja > 95.0:
			_factor_rubber_band = 0.90
		elif ventaja > 50.0:
			_factor_rubber_band = 0.94
		elif ventaja > 18.0:
			_factor_rubber_band = 0.98
		else:
			_factor_rubber_band = 1.05
		# Bloqueo defensivo si el jugador intenta atacar por detrás (< 15m) y no estamos bajo impacto
		if ventaja > 1.5 and ventaja < 15.0 and _urgencia_evasion < 0.25 and _bloqueo_ia_choque_timer <= 0.0:
			var diff_local_b: Vector3 = transform.basis.inverse() * diff
			_desplazamiento_objetivo = clampf(_desplazamiento_lateral + clampf(diff_local_b.x * 0.4, -1.5, 1.5), -4.2, 4.2)

func _intentar_disparar_cohete() -> void:
	var blanco := _jugador_cercano(85.0)
	if not is_instance_valid(blanco) or reloj_impactado > 0.0:
		_timer_misil = 2.0
		return
	
	var diff: Vector3 = blanco.global_position - global_position
	var fwd: Vector3 = -global_transform.basis.z
	var dist: float = diff.length()
	
	# Disparar con frecuencia agresiva si el jugador está en el rango frontal de 8m a 85m
	if dist >= 8.0 and dist <= 85.0:
		var dir: Vector3 = diff.normalized()
		if fwd.dot(dir) > 0.25:
			_ejecutar_disparo_cohete()
			_timer_misil = randf_range(8.0, 14.5)
			return
	
	_timer_misil = 2.0

func _ejecutar_disparo_cohete() -> void:
	var scn_path := "res://proyectil_cohete.tscn"
	if not ResourceLoader.exists(scn_path):
		return
	var scn: PackedScene = load(scn_path) as PackedScene
	if not scn:
		return
	var p: Node3D = scn.instantiate() as Node3D
	if p.has_method("inicializar"):
		p.inicializar(self)
	var contenedor: Node = get_tree().current_scene if get_tree().current_scene else get_tree().root
	contenedor.add_child(p)
	p.global_transform = global_transform
	p.global_position = global_position + (-global_transform.basis.z * 2.2) + Vector3(0.0, 0.9, 0.0)
	
	var snd_path := "res://Sonidos_Armas/cohete_disparo.mp3"
	if ResourceLoader.exists(snd_path):
		var snd := AudioStreamPlayer3D.new()
		snd.stream = load(snd_path)
		snd.volume_db = 2.0
		snd.max_distance = 60.0
		contenedor.add_child(snd)
		snd.global_position = global_position
		snd.play()
		snd.finished.connect(snd.queue_free)
	
	print("[Rival ", name, "] ¡DISPARÓ COHETE CONTRA EL JUGADOR!")

func _intentar_activar_turbo() -> void:
	var necesita_turbo: bool = false
	var ventaja_actual: float = 0.0
	if is_instance_valid(jugador):
		if is_instance_valid(_pista_ref) and ("progreso_carrera" in _pista_ref):
			ventaja_actual = _progreso_auto(self) - _progreso_auto(jugador)
			necesita_turbo = (-ventaja_actual) > 8.0
		else:
			var diff: Vector3 = jugador.global_position - global_position
			var fwd: Vector3 = -global_transform.basis.z
			necesita_turbo = diff.dot(fwd) > 8.0

	if ventaja_actual > 45.0:
		_timer_turbo = 3.5
		return
	
	var muy_rezagado: bool = (-ventaja_actual) > 25.0
	if muy_rezagado:
		activar_turbo(randf_range(2.8, 3.8))
		_timer_turbo = randf_range(5.2, 8.8)
	elif necesita_turbo or randf() < 0.72:
		activar_turbo(randf_range(2.4, 3.3))
		_timer_turbo = randf_range(7.5, 13.0)
	else:
		_timer_turbo = 2.5

func activar_turbo(duracion: float = 2.4) -> void:
	if reloj_impactado > 0.0:
		return
	_turbo_activo = true
	_turbo_tiempo_restante = duracion
	estado = Estado.TURBO
	
	for m in _llamas_turbo:
		if is_instance_valid(m):
			m.visible = true
	if is_instance_valid(_luz_turbo):
		_luz_turbo.light_energy = 2.5
	
	print("[Rival ", name, "] ¡ACTIVÓ TURBO NITRO!")

func _desactivar_turbo() -> void:
	_turbo_activo = false
	for m in _llamas_turbo:
		if is_instance_valid(m):
			m.visible = false
	if is_instance_valid(_luz_turbo):
		_luz_turbo.light_energy = 0.0
	if estado == Estado.TURBO:
		estado = Estado.CORRER

func activar_turbo_esfera() -> void:
	activar_turbo(3.0)
	velocity += -global_transform.basis.z * 6.0

func aplicar_mejora(kmh: float) -> void:
	_mejora_velocidad_temporal = kmh / 3.6
	_timer_mejora = 8.0
	var snd_path := "res://Sonidos_Carros/CarroRally_Personaje/mejora_pickup.wav"
	if ResourceLoader.exists(snd_path):
		var snd := AudioStreamPlayer3D.new()
		snd.stream = load(snd_path)
		snd.volume_db = 1.0
		snd.max_distance = 40.0
		add_child(snd)
		snd.play()
		snd.finished.connect(snd.queue_free)

func recoger_cohete() -> void:
	cohetes_cargados = mini(cohetes_cargados + 1, 3)
	if _timer_misil > 3.0:
		_timer_misil = 2.0

func agregar_impulso_choque(impulso: Vector3) -> void:
	_empuje_choque_temporal += impulso

func aplicar_perdida_choque(perdida_ms: float) -> void:
	velocidad_actual = move_toward(velocidad_actual, 0.0, maxf(perdida_ms, 0.0))

func esta_atacando_embestida() -> bool:
	return _embestida_timer > 0.0 and _stun_timer <= 0.0 and _bloqueo_ia_choque_timer <= 0.0 and reloj_impactado <= 0.0

func _evaluar_oportunidad_embestida() -> void:
	if _embestida_timer > 0.0:
		if _stun_timer > 0.0 or _bloqueo_ia_choque_timer > 0.0 or reloj_impactado > 0.0 or _urgencia_evasion > 0.34 or _maniobra_reversa or not is_instance_valid(_objetivo_embestida):
			_embestida_timer = 0.0
			_objetivo_embestida = null
			_cooldown_embestida = maxf(_cooldown_embestida, 5.0)
			if estado == Estado.EMPUJAR:
				estado = Estado.CORRER
		return

	if _cooldown_embestida > 0.0 or _eval_embestida_timer > 0.0 or agresividad <= 0.05:
		return
	if _stun_timer > 0.0 or _bloqueo_ia_choque_timer > 0.0 or reloj_impactado > 0.0 or _urgencia_evasion > 0.22 or _maniobra_reversa or _takedown_activo:
		return

	_eval_embestida_timer = 0.55
	var j_cerca := _jugador_cercano(11.0)
	if not is_instance_valid(j_cerca):
		return
	var a_jug: Vector3 = j_cerca.global_position - global_position
	var local_j: Vector3 = transform.basis.inverse() * a_jug
	if local_j.z < -8.0 or local_j.z > 3.0 or absf(local_j.x) < 0.75 or absf(local_j.x) > 5.0:
		return
	if randf() < clampf(0.68 * agresividad, 0.0, 0.92):
		_objetivo_embestida = j_cerca
		_modo_ataque_pit = local_j.z < -1.2
		_embestida_timer = randf_range(1.05, 1.65)
		_cooldown_embestida = randf_range(4.0, 7.2)

func fue_golpeado_por_jugador() -> bool:
	return _ultimo_golpe_jugador_timer > 0.0

func _sincronizar_carril_actual() -> void:
	if ruta.is_empty():
		return
	var destino_base: Vector3 = ruta[indice]
	var idx_sig: int = (indice + 1) % ruta.size()
	var p_sig: Vector3 = ruta[idx_sig]
	var seg_fwd: Vector3 = (p_sig - destino_base).normalized()
	if seg_fwd.length_squared() < 0.001:
		seg_fwd = -global_transform.basis.z
	var seg_der: Vector3 = Vector3(-seg_fwd.z, 0.0, seg_fwd.x)
	var offset_real: float = clampf((global_position - destino_base).dot(seg_der), -5.4, 5.4)
	_desplazamiento_lateral = offset_real
	_desplazamiento_objetivo = offset_real

func recibir_empuje_continuo(impulso_frame: Vector3, torque_yaw: float, de_jugador: bool) -> void:
	var horiz := Vector3(impulso_frame.x, 0.0, impulso_frame.z)
	_velocidad_derrape_impacto += horiz
	if _velocidad_derrape_impacto.length() > 11.5:
		_velocidad_derrape_impacto = _velocidad_derrape_impacto.normalized() * 11.5
	_empuje_choque_temporal += horiz * 0.45
	_yaw_choque = clampf(_yaw_choque + torque_yaw * 0.06, -yaw_impacto_maximo, yaw_impacto_maximo)
	var lado_local: float = signf(horiz.dot(global_transform.basis.x))
	if absf(lado_local) > 0.1:
		_roll_choque = clampf(_roll_choque - lado_local * 0.025, -0.85, 0.85)
	_stun_duracion_total = maxf(_stun_duracion_total, 0.28)
	_stun_timer = maxf(_stun_timer, 0.24)
	_stun_intensidad = clampf(_stun_timer / maxf(_stun_duracion_total, 0.001), 0.0, 1.0)
	_bloqueo_ia_choque_timer = maxf(_bloqueo_ia_choque_timer, 0.70)
	if de_jugador:
		_ultimo_golpe_jugador_timer = 2.6
	_sincronizar_carril_actual()

func recibir_impacto_vehicular(impulso: Vector3, torque_yaw: float, velocidad_impacto: float, local_hit: Vector3, _punto_global: Vector3, es_victima: bool) -> void:
	var intensidad := clampf((velocidad_impacto - velocidad_min_stun) / maxf(umbral_takedown_velocidad - velocidad_min_stun, 0.01), 0.0, 1.0)
	var respuesta_contacto := clampf(velocidad_impacto / maxf(velocidad_min_stun, 0.01), 0.35, 1.0)
	_yaw_choque = clampf(_yaw_choque + torque_yaw * ganancia_yaw_pit * lerpf(0.60, 1.15, maxf(intensidad, 0.25)), -yaw_impacto_maximo, yaw_impacto_maximo)
	var horizontal := Vector3(impulso.x, 0.0, impulso.z)
	_velocidad_derrape_impacto += horizontal * (1.28 if es_victima else 0.55) * respuesta_contacto
	if _velocidad_derrape_impacto.length() > 12.5:
		_velocidad_derrape_impacto = _velocidad_derrape_impacto.normalized() * 12.5
	_roll_choque = clampf(_roll_choque + signf(local_hit.x) * lerpf(0.10, 0.68, maxf(intensidad, respuesta_contacto * 0.45)), -1.15, 1.15)
	_pitch_choque = clampf(_pitch_choque + clampf(-local_hit.z * 0.08 * maxf(intensidad, 0.25), -0.32, 0.32), -0.5, 0.5)
	if es_victima:
		_ultimo_golpe_jugador_timer = 2.6
		_bloqueo_ia_choque_timer = maxf(_bloqueo_ia_choque_timer, 0.55)
		_embestida_timer = 0.0
		_objetivo_embestida = null
	elif _embestida_timer > 0.0:
		# Terminar la maniobra poco después de acertar el toque y retomar la carrera normal
		_embestida_timer = minf(_embestida_timer, 0.28)
	_sincronizar_carril_actual()
	if velocidad_impacto < velocidad_min_stun:
		if es_victima and velocidad_impacto >= 1.2:
			_stun_duracion_total = maxf(_stun_duracion_total, 0.22)
			_stun_timer = maxf(_stun_timer, 0.20)
			_stun_intensidad = clampf(_stun_timer / maxf(_stun_duracion_total, 0.001), 0.0, 1.0)
		return
	_stun_duracion_total = maxf(_stun_duracion_total, lerpf(duracion_stun_min, duracion_stun_max, intensidad))
	_stun_timer = maxf(_stun_timer, lerpf(duracion_stun_min, duracion_stun_max, intensidad))
	_stun_intensidad = maxf(_stun_intensidad, clampf(maxf(intensidad, 0.35), 0.0, 1.0))
	_bloqueo_ia_choque_timer = maxf(_bloqueo_ia_choque_timer, _stun_timer + 0.55)
	var golpe_pit := local_hit.z > 0.25 and absf(local_hit.x) > 0.35
	var ya_inestable := _stun_intensidad > 0.55 or absf(_yaw_choque) > umbral_takedown_yaw
	if velocidad_impacto >= umbral_takedown_velocidad and (golpe_pit or ya_inestable):
		_iniciar_takedown(impulso, torque_yaw)

func recibir_impacto_barrera(velocidad_cierre: float, normal: Vector3, _punto_global: Vector3, es_barrera: bool = false) -> void:
	var lado := signf(normal.dot(global_transform.basis.x))
	_roll_choque = clampf(_roll_choque + lado * clampf(velocidad_cierre * 0.03, 0.08, 0.55), -0.95, 0.95)
	_pitch_choque = clampf(_pitch_choque + clampf(velocidad_cierre * 0.01, 0.0, 0.25), -0.5, 0.5)
	var recientemente_chocado := _stun_timer > 0.05 or _ultimo_golpe_jugador_timer > 0.0 or _bloqueo_ia_choque_timer > 0.05
	if es_barrera and recientemente_chocado:
		if velocidad_cierre >= umbral_takedown_barrera or (_ultimo_golpe_jugador_timer > 0.0 and velocidad_cierre >= 6.0):
			_iniciar_takedown(Vector3(normal.x, 0.0, normal.z) * clampf(velocidad_cierre * 0.16, 1.2, 3.5), lado * velocidad_cierre * 0.14)
			return
		if velocidad_cierre >= 2.8:
			_stun_duracion_total = maxf(_stun_duracion_total, 0.42)
			_stun_timer = maxf(_stun_timer, 0.38)
			_bloqueo_ia_choque_timer = maxf(_bloqueo_ia_choque_timer, 0.60)
			_velocidad_derrape_impacto += Vector3(normal.x, 0.0, normal.z) * clampf(velocidad_cierre * 0.45, 1.5, 4.5)
			velocidad_actual = maxf(velocidad_actual - clampf(velocidad_cierre * 0.40, 1.2, 5.5), 4.0)
			_sincronizar_carril_actual()

func _iniciar_takedown(impulso: Vector3, torque_yaw: float) -> void:
	if _takedown_activo:
		return
	_takedown_activo = true
	_takedown_timer = duracion_takedown
	_takedown_yaw = clampf(_yaw_choque + torque_yaw * ganancia_yaw_pit, -yaw_impacto_maximo * 1.7, yaw_impacto_maximo * 1.7)
	_desactivar_turbo()
	_maniobra_reversa = false
	velocity.x += impulso.x
	velocity.z += impulso.z
	velocity.y = maxf(velocity.y, impulso_vertical_takedown)
	floor_snap_length = 0.0
	estado = Estado.IMPACTADO
	_generar_particulas_daño()
	_reproducir_sonido_impacto()
	print("[Takedown] ", name, " perdió el control tras un impacto PIT/barrera")

func _procesar_takedown(delta: float) -> void:
	_takedown_timer = maxf(_takedown_timer - delta, 0.0)
	rotate_y(_takedown_yaw * delta)
	_takedown_yaw = move_toward(_takedown_yaw, 0.0, 0.85 * delta)
	velocity += get_gravity() * delta
	velocity.x = move_toward(velocity.x, 0.0, 0.65 * delta)
	velocity.z = move_toward(velocity.z, 0.0, 0.65 * delta)
	move_and_slide()
	if _modelo:
		var progreso := 1.0 - _takedown_timer / maxf(duracion_takedown, 0.001)
		var factor := sin(progreso * PI)
		var lado := signf(_roll_choque) if absf(_roll_choque) > 0.1 else 1.0
		_modelo.rotation = _modelo_rot_base + Vector3(0.75 * factor, 2.0 * PI * progreso, lado * 1.75 * factor)
	if _takedown_timer <= 0.0:
		_recuperar_takedown()

func _recuperar_takedown() -> void:
	_takedown_activo = false
	global_position = _ultima_posicion_segura + Vector3.UP * 0.25
	rotation = _ultima_rotacion_segura
	velocity = Vector3.ZERO
	velocidad_actual = 6.0
	_velocidad_derrape_impacto = Vector3.ZERO
	_empuje_choque_temporal = Vector3.ZERO
	_yaw_choque = 0.0
	_stun_timer = 0.0
	_stun_intensidad = 0.0
	_bloqueo_ia_choque_timer = 0.0
	_ultimo_golpe_jugador_timer = 0.0
	_roll_choque = 0.0
	_pitch_choque = 0.0
	floor_snap_length = 3.0
	estado = Estado.CORRER
	if _modelo:
		_modelo.rotation = _modelo_rot_base
	_tiempo_atascado = 0.0
	_sincronizar_carril_actual()
	if is_instance_valid(_estela_viento):
		_estela_viento.limpiar()

func _procesar_colisiones_fisicas(velocidad_previa: Vector3) -> void:
	for ci in get_slide_collision_count():
		var col: KinematicCollision3D = get_slide_collision(ci)
		RESPUESTA_IMPACTO.procesar(self, col, velocidad_previa)
		var otro := col.get_collider()
		if otro is RigidBody3D and otro.has_method("al_chocar"):
			var normal_contacto: Vector3 = col.get_normal()
			var normal_plana := Vector3(normal_contacto.x, 0.0, normal_contacto.z).normalized()
			var velocidad_cierre := maxf(0.0, -(velocidad_previa - col.get_collider_velocity()).dot(normal_plana))
			otro.al_chocar(self, col.get_position(), normal_contacto, velocidad_cierre)

func _verificar_victoria_rival() -> void:
	if vueltas >= 3:
		var partida: Node = get_tree().get_first_node_in_group("partida")
		if partida and partida.has_method("perder") and not ConfigJuego.dos_jugadores:
			partida.perder("¡%s cruzó la meta primero!" % name)

## ============================================================
## SISTEMA DE ESCAPE DE ATASCO / MANIOBRA DE REVERSA
## ============================================================
## Si el rival choca contra un obstáculo o muro y su avance queda
## bloqueado, activa la marcha atrás para retroceder, girar el morro
## hacia el centro de la pista y retomar la carrera sin quedarse trabado.
func _detectar_y_escapar_atasco(delta: float) -> void:
	if reloj_impactado > 0.0 or _maniobra_reversa or _stun_timer > 0.0 or _takedown_activo:
		_tiempo_atascado = 0.0
		return
	
	# Velocidad real horizontal del cuerpo
	var vel_real: float = Vector2(velocity.x, velocity.z).length()
	
	# Si deberíamos ir rápido pero estamos prácticamente detenidos (bloqueados)
	if velocidad_actual > 3.0 and vel_real < 1.0:
		_tiempo_atascado += delta
	else:
		_tiempo_atascado = maxf(_tiempo_atascado - delta * 2.5, 0.0)
	
	# Si lleva más de 0.35s bloqueado contra un obstáculo/muro
	if _tiempo_atascado > 0.35:
		_maniobra_reversa = true
		_timer_reversa = 0.38 # Breve despegue de 0.38s (~2.4m hacia atrás) sin dar media vuelta
		
		# Detectar de qué lado está el obstáculo/muro para girar alejándose de él
		var origen: Vector3 = global_position + Vector3(0.0, 0.5, 0.0)
		var der: Vector3 = global_transform.basis.x
		var espacio := get_world_3d().direct_space_state
		var hit_der := espacio.intersect_ray(PhysicsRayQueryParameters3D.create(origen, origen + der * 4.0, 1 | 2, [self]))
		var hit_izq := espacio.intersect_ray(PhysicsRayQueryParameters3D.create(origen, origen - der * 4.0, 1 | 2, [self]))
		
		if not hit_izq.is_empty():
			# Muro a la izquierda: al retroceder, girar a la izquierda para que el frente apunte a la derecha
			_giro_reversa = 1.0
			_desplazamiento_objetivo = 2.4
		elif not hit_der.is_empty():
			# Muro a la derecha: al retroceder, girar a la derecha para que el frente apunte a la izquierda
			_giro_reversa = -1.0
			_desplazamiento_objetivo = -2.4
		else:
			# Chocó de frente: alejarse del carril actual
			_giro_reversa = 1.0 if _desplazamiento_lateral < 0.0 else -1.0
			_desplazamiento_objetivo = -signf(_desplazamiento_lateral) * 2.4
		
		# Reducir velocidad actual para la transición
		velocidad_actual = 2.0
		print("[Rival ", name, "] ¡ATASCADO! Ejecutando marcha atrás para desatascarse.")

## ============================================================
## SISTEMA DE EVASIÓN SENSORIAL Y SELECCIÓN DE CAMINO LIBRE
## ============================================================
## Técnica de Steering de Pasillo Libre (Context-Based Navigation):
## Lanza 7 sensores en abanico frontal (-45° a +45°) y 2 laterales (90°).
## Evalúa qué lado tiene el paso despejado (conos, barreras, muros o jugador).
## Si el jugador se mueve para tapar el camino ("amague"), el rival detecta
## el nuevo pasillo libre y cambia de lado dinámicamente.
func _escanear_entorno(delta: float) -> void:
	_cooldown_rebase_lado = maxf(_cooldown_rebase_lado - delta, 0.0)
	
	if reloj_impactado > 0.0 or _maniobra_reversa:
		_sesgo_evasion_volante = move_toward(_sesgo_evasion_volante, 0.0, 4.0 * delta)
		_urgencia_evasion = move_toward(_urgencia_evasion, 0.0, 3.0 * delta)
		_empuje_lateral_muro = move_toward(_empuje_lateral_muro, 0.0, 4.0 * delta)
		return
	
	var origen: Vector3 = global_position + Vector3(0.0, 0.5, 0.0)
	var fwd: Vector3 = -global_transform.basis.z
	var der: Vector3 = global_transform.basis.x
	
	# Distancia de visión adaptativa (mínimo 10m, máximo 25m)
	var dist_vista: float = clampf(7.0 + velocidad_actual * 0.65, 10.0, 25.0)
	
	# Capa 1: Pista y Jugador | Capa 2: Barreras y Conos | Capa 8: Rivales
	var mask_escaneo: int = 1 | 2 | 8
	var espacio := get_world_3d().direct_space_state
	
	# 7 sensores en abanico: Izq Extrema, Izq Media, Izq Centro, Centro, Der Centro, Der Media, Der Extrema
	var angulos: Array = [-0.75, -0.45, -0.20, 0.0, 0.20, 0.45, 0.75]
	var clearance: Array[float] = [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0]
	
	var peligro_max: float = 0.0
	
	for i in angulos.size():
		var ang: float = angulos[i]
		var dir_rayo: Vector3 = (fwd * cos(ang) + der * sin(ang)).normalized()
		var ray_params := PhysicsRayQueryParameters3D.create(origen, origen + dir_rayo * dist_vista, mask_escaneo)
		ray_params.exclude = [self]
		var hit: Dictionary = espacio.intersect_ray(ray_params)
		
		if not hit.is_empty() and (_embestida_timer <= 0.0 or hit.get("collider") != _objetivo_embestida):
			var normal_hit: Vector3 = hit.get("normal", Vector3.UP)
			# Ignorar suelo horizontal (pista llana)
			if normal_hit.y <= 0.65:
				var dist_hit: float = (hit["position"] - origen).length()
				var ratio: float = clampf(dist_hit / dist_vista, 0.0, 1.0)
				clearance[i] = ratio
				var urg: float = (1.0 - ratio) * (1.0 - ratio)
				peligro_max = maxf(peligro_max, urg)
	
	# ---- BIGOTES LATERALES A 90°: Protección de bordes de pista ----
	var dist_lateral: float = clampf(2.5 + velocidad_actual * 0.08, 2.5, 4.5)
	var hit_lat_der := espacio.intersect_ray(PhysicsRayQueryParameters3D.create(origen, origen + der * dist_lateral, 1 | 2, [self]))
	var hit_lat_izq := espacio.intersect_ray(PhysicsRayQueryParameters3D.create(origen, origen - der * dist_lateral, 1 | 2, [self]))
	
	var presion_izq: float = 0.0
	var presion_der: float = 0.0
	
	if not hit_lat_izq.is_empty() and (_embestida_timer <= 0.0 or hit_lat_izq.get("collider") != _objetivo_embestida):
		var n_i: Vector3 = hit_lat_izq.get("normal", Vector3.ZERO)
		if n_i.y < 0.6:
			var d: float = (hit_lat_izq["position"] - origen).length()
			presion_izq = clampf(1.0 - d / dist_lateral, 0.0, 1.0)
			# Muro a la izquierda: desplazar carril deseado hacia la derecha (+)
			if _stun_timer <= 0.0 and _bloqueo_ia_choque_timer <= 0.0:
				_desplazamiento_objetivo = clampf(_desplazamiento_objetivo + presion_izq * 3.5 * delta * 60.0, -5.0, 5.0)
	
	if not hit_lat_der.is_empty() and (_embestida_timer <= 0.0 or hit_lat_der.get("collider") != _objetivo_embestida):
		var n_d: Vector3 = hit_lat_der.get("normal", Vector3.ZERO)
		if n_d.y < 0.6:
			var d: float = (hit_lat_der["position"] - origen).length()
			presion_der = clampf(1.0 - d / dist_lateral, 0.0, 1.0)
			# Muro a la derecha: desplazar carril deseado hacia la izquierda (-)
			if _stun_timer <= 0.0 and _bloqueo_ia_choque_timer <= 0.0:
				_desplazamiento_objetivo = clampf(_desplazamiento_objetivo - presion_der * 3.5 * delta * 60.0, -5.0, 5.0)
	
	# Muro a la izq -> girar a la derecha (negativo). Muro a la der -> girar a la izquierda (positivo).
	var empuje_muro_target: float = -(presion_izq - presion_der) * 0.85
	_empuje_lateral_muro = move_toward(_empuje_lateral_muro, empuje_muro_target, 10.0 * delta)
	# ---- FIN BIGOTES LATERALES ----
	
	# ---- EVALUACIÓN DE PASILLO LIBRE FRONTAL ----
	var clearance_izq: float = (clearance[0] * 0.3 + clearance[1] * 0.4 + clearance[2] * 0.3)
	var clearance_der: float = (clearance[4] * 0.3 + clearance[5] * 0.4 + clearance[6] * 0.3)
	var clearance_centro: float = clearance[3]
	
	var nuevo_sesgo: float = 0.0
	var puede_ajustar_carril: bool = _stun_timer <= 0.0 and _bloqueo_ia_choque_timer <= 0.0
	
	# Si el centro está bloqueado o hay peligro significativo
	if clearance_centro < 0.85 or peligro_max > 0.15:
		if clearance_der > clearance_izq + 0.08:
			# El pasillo derecho está más libre -> girar a la derecha (volante NEGATIVO)
			nuevo_sesgo = -clampf((clearance_der - clearance_izq) * 1.6, 0.35, 1.0)
			if puede_ajustar_carril:
				_desplazamiento_objetivo = clampf(_desplazamiento_objetivo + 2.5 * delta * 60.0, -5.0, 5.0)
		elif clearance_izq > clearance_der + 0.08:
			# El pasillo izquierdo está más libre -> girar a la izquierda (volante POSITIVO)
			nuevo_sesgo = clampf((clearance_izq - clearance_der) * 1.6, 0.35, 1.0)
			if puede_ajustar_carril:
				_desplazamiento_objetivo = clampf(_desplazamiento_objetivo - 2.5 * delta * 60.0, -5.0, 5.0)
		else:
			# Empate: esquivar hacia el lado contrario a la posición relativa del carril
			var lado_escape: float = -signf(_desplazamiento_lateral)
			nuevo_sesgo = -lado_escape * 0.6
	elif peligro_max < 0.05 and puede_ajustar_carril:
		# Pista despejada: retornar suavemente al carril base asignado
		var carril_base: float = 1.6 if ("Fenyr" in name or "1" in name) else -1.6
		_desplazamiento_objetivo = move_toward(_desplazamiento_objetivo, carril_base, 1.5 * delta)
	
	var tasa_urg: float = lerp(5.0, 14.0, peligro_max)
	var tasa_sg: float = lerp(4.0, 12.0, peligro_max)
	_urgencia_evasion = move_toward(_urgencia_evasion, peligro_max, tasa_urg * delta)
	_sesgo_evasion_volante = move_toward(_sesgo_evasion_volante, nuevo_sesgo, tasa_sg * delta)
	
	# ---- DINÁMICA DE REBASE Y AMAGUES CON EL JUGADOR ----
	var j_combat := _jugador_cercano(24.0)
	if is_instance_valid(j_combat) and reloj_impactado <= 0.0 and not _maniobra_reversa and puede_ajustar_carril and (_embestida_timer <= 0.0 or j_combat != _objetivo_embestida):
		var a_jug: Vector3 = j_combat.global_position - global_position
		a_jug.y = 0.0
		var dist_jug: float = a_jug.length()
		var local_jug: Vector3 = transform.basis.inverse() * a_jug
		
		# Si el jugador está al frente en trayectoria de colisión (< 22m)
		if dist_jug < 22.0 and local_jug.z < -1.5 and local_jug.z > -20.0 and absf(local_jug.x) < 3.8:
			# Si el jugador está cubriendo un lado, tomar inmediatamente el lado opuesto abierto
			var lado_abierto_jug: float = -signf(local_jug.x) if absf(local_jug.x) > 0.4 else -signf(_desplazamiento_lateral)
			if lado_abierto_jug == 0.0:
				lado_abierto_jug = 1.0
			_desplazamiento_objetivo = clampf(lado_abierto_jug * 3.2, -4.8, 4.8)
		
		# Si rueda rueda-a-rueda (< 6.5m de lado), mantener separación de seguridad lateral
		elif dist_jug < 6.5 and absf(local_jug.x) > 1.4 and absf(local_jug.z) < 4.0:
			var lado_alejarse: float = -signf(local_jug.x)
			_desplazamiento_objetivo = clampf(_desplazamiento_objetivo + lado_alejarse * 2.0 * delta, -4.8, 4.8)

func frenar_por_obstaculo(perdida_ms: float, tiempo_afectado: float = 0.8) -> void:
	velocidad_actual = maxf(velocidad_actual - perdida_ms, 2.0)
	reloj_lento = maxf(reloj_lento, tiempo_afectado)
	_desactivar_turbo()

func impactar_barrera_pesada(penalizacion_ms: float = 2.78) -> void:
	velocidad_actual = maxf(velocidad_actual - penalizacion_ms, 0.0)
	print("[Rival ", name, "] impacto contra barrera. Pérdida: ", penalizacion_ms, " m/s")

func recibir_impacto() -> void:
	estado = Estado.IMPACTADO
	reloj_impactado = 1.8
	reloj_lento = tiempo_lento + 1.8
	_desactivar_turbo()
	
	velocidad_actual = maxf(velocidad_actual * 0.15, 1.5)
	floor_snap_length = 0.0
	velocity.y = 6.2
	
	_animar_trompo_impacto()
	_generar_particulas_daño()
	_reproducir_sonido_impacto()
	
	print(name, " ¡IMPACTADO POR COHETE! Entra en trompo y pierde el control")

func _animar_trompo_impacto() -> void:
	if not is_instance_valid(_modelo):
		_modelo = get_node_or_null("Modelo")
	if not is_instance_valid(_modelo):
		return
	if is_instance_valid(_tween_trompo):
		_tween_trompo.kill()
	_modelo.rotation = _modelo_rot_base
	var rot_y_base: float = rad_to_deg(_modelo_rot_base.y)
	_tween_trompo = create_tween()
	_tween_trompo.set_parallel(true)
	_tween_trompo.tween_property(_modelo, "rotation_degrees:y", rot_y_base + 720.0, 1.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween_trompo.tween_property(_modelo, "rotation_degrees:z", 28.0, 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween_trompo.tween_property(_modelo, "rotation_degrees:z", -16.0, 0.45).set_delay(0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween_trompo.tween_property(_modelo, "rotation_degrees:z", 0.0, 0.75).set_delay(0.80).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween_trompo.finished.connect(func():
		if is_instance_valid(_modelo):
			_modelo.rotation = _modelo_rot_base
	)

func _generar_particulas_daño() -> void:
	var p_humo := CPUParticles3D.new()
	p_humo.name = "HumoImpactoRival"
	p_humo.amount = 22
	p_humo.lifetime = 0.9
	p_humo.explosiveness = 0.0
	p_humo.direction = Vector3.UP
	p_humo.spread = 40.0
	p_humo.gravity = Vector3(0, 3.0, 0)
	p_humo.initial_velocity_min = 2.0
	p_humo.initial_velocity_max = 5.0
	p_humo.scale_amount_min = 0.18
	p_humo.scale_amount_max = 0.45
	var mat_humo := StandardMaterial3D.new()
	mat_humo.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_humo.albedo_color = Color(0.12, 0.12, 0.15, 0.75)
	mat_humo.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var q_humo := QuadMesh.new()
	q_humo.size = Vector2(0.35, 0.35)
	q_humo.material = mat_humo
	p_humo.mesh = q_humo
	p_humo.position = Vector3(0, 0.7, 0)
	add_child(p_humo)

	var p_fuego := CPUParticles3D.new()
	p_fuego.name = "FuegoImpactoRival"
	p_fuego.amount = 16
	p_fuego.lifetime = 0.35
	p_fuego.explosiveness = 0.2
	p_fuego.direction = Vector3.UP
	p_fuego.spread = 50.0
	p_fuego.gravity = Vector3(0, -4.0, 0)
	p_fuego.initial_velocity_min = 3.0
	p_fuego.initial_velocity_max = 7.0
	p_fuego.scale_amount_min = 0.05
	p_fuego.scale_amount_max = 0.14
	var mat_fuego := StandardMaterial3D.new()
	mat_fuego.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_fuego.albedo_color = Color(1.0, 0.35, 0.0)
	mat_fuego.emission_enabled = true
	mat_fuego.emission = Color(1.0, 0.35, 0.0)
	mat_fuego.emission_energy_multiplier = 4.0
	var q_fuego := QuadMesh.new()
	q_fuego.size = Vector2(0.1, 0.1)
	q_fuego.material = mat_fuego
	p_fuego.mesh = q_fuego
	p_fuego.position = Vector3(0, 0.5, 0)
	add_child(p_fuego)

	get_tree().create_timer(1.9).timeout.connect(func():
		if is_instance_valid(p_humo): p_humo.queue_free()
		if is_instance_valid(p_fuego): p_fuego.queue_free()
	)

func _reproducir_sonido_impacto() -> void:
	var snd_path := "res://Sonidos_Armas/cohete_impacto.mp3"
	if ResourceLoader.exists(snd_path):
		var snd := AudioStreamPlayer3D.new()
		snd.stream = load(snd_path)
		snd.volume_db = 1.0
		snd.max_distance = 60.0
		add_child(snd)
		snd.play()
		snd.finished.connect(snd.queue_free)

func _crear_faros_delanteros() -> void:
	var luz_script: Script = load("res://luz_jugador.gd") as Script
	for lado_faro in [-1.0, 1.0]:
		var faro := SpotLight3D.new()
		faro.name = "FaroIzqRival" if lado_faro < 0.0 else "FaroDerRival"
		if luz_script:
			faro.set_script(luz_script)
		faro.set("lado", lado_faro)
		add_child(faro)

func _crear_visual_turbo() -> void:
	var mat_llama := StandardMaterial3D.new()
	mat_llama.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_llama.albedo_color = Color(1.0, 0.4, 0.0)
	mat_llama.emission_enabled = true
	mat_llama.emission = Color(1.0, 0.5, 0.0)
	mat_llama.emission_energy_multiplier = 3.5
	
	for x in [-0.48, 0.48]:
		var m := MeshInstance3D.new()
		var cono := CylinderMesh.new()
		cono.top_radius = 0.0
		cono.bottom_radius = 0.16
		cono.height = 1.1
		cono.radial_segments = 8
		m.mesh = cono
		m.material_override = mat_llama
		m.name = "LlamaTurboRival"
		m.visible = false
		m.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		m.position = Vector3(x, 0.55, 2.3)
		add_child(m)
		_llamas_turbo.append(m)
	
	_luz_turbo = OmniLight3D.new()
	_luz_turbo.name = "LuzTurboRival"
	_luz_turbo.light_color = Color(1.0, 0.45, 0.1)
	_luz_turbo.omni_range = 8.0
	_luz_turbo.light_energy = 0.0
	_luz_turbo.position = Vector3(0.0, 0.7, 2.8)
	add_child(_luz_turbo)

func plana(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
