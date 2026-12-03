extends CharacterBody3D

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
@export var velocidad_maxima: float = 25.5     # m/s base (~92 km/h, comparable al jugador)
@export var aceleracion: float = 8.5          # m/s²
@export var velocidad_giro: float = 3.4       # rad/s de velocidad angular
@export var distancia_llegada: float = 5.0    # metros para avanzar al próximo waypoint
@export var agresividad: float = 1.0         # 0.0 a 1.0 (nivel de hostilidad y empuje)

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

# --- Efectos Visuales ---
var _llamas_turbo: Array[MeshInstance3D] = []
var _luz_turbo: OmniLight3D = null
var _modelo: Node3D = null
var _modelo_rot_base: Vector3 = Vector3(0.0, PI, 0.0)
var _tween_trompo: Tween = null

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
	
	_modelo = get_node_or_null("Modelo")
	if _modelo:
		_modelo_rot_base = _modelo.rotation
	_buscar_jugador()
	_crear_faros_delanteros()
	_crear_visual_turbo()
	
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
			var atras_vec: Vector3 = transform.basis.z * 6.5
			velocity.x = atras_vec.x
			velocity.z = atras_vec.z
			move_and_slide()
			_procesar_colisiones_fisicas()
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
	
	# 4. Navegación y Volante (Pure Pursuit + Evasión sensorial)
	var volante: float = _calcular_volante(delta)
	
	# 5. Reducción mínima de velocidad en curvas cerradas o tráfico para mantener presión alta
	var factor_curva: float = 1.0
	if absf(volante) > 0.42:
		factor_curva = clampf(1.0 - (absf(volante) - 0.42) * 0.22, 0.84, 1.0)
	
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
		tope = maxf(tope, velocidad_maxima * _factor_rubber_band) * 1.32
		_aceleracion_actual = aceleracion * 2.6
	elif estado == Estado.EMPUJAR:
		tope *= 1.06
	
	_velocidad_objetivo = tope
	velocidad_actual = move_toward(velocidad_actual, _velocidad_objetivo, _aceleracion_actual * delta)
	
	# 6. Rotación y Dirección
	var proporcion_giro: float = clampf(velocidad_actual / velocidad_maxima, 0.0, 1.3)
	rotate_y(volante * velocidad_giro * proporcion_giro * delta)
	
	# 7. Vectores de movimiento y gravedad
	velocity += get_gravity() * delta
	var adelante_vec: Vector3 = -transform.basis.z * velocidad_actual
	velocity.x = adelante_vec.x
	velocity.z = adelante_vec.z
	
	if is_on_floor() and reloj_impactado <= 0.0:
		floor_snap_length = 3.0
		var nf: Vector3 = get_floor_normal()
		if nf.y > 0.3:
			velocity.y = -(nf.x * velocity.x + nf.z * velocity.z) / nf.y
	
	# 8. Mover y procesar colisiones físicas arcade (empuje/estrellamiento)
	move_and_slide()
	
	if not is_on_floor() and reloj_impactado <= 0.0:
		apply_floor_snap()
	
	# Garantizar que el modelo visual vuelva siempre a su alineación frontal tras un impacto
	if is_instance_valid(_modelo) and reloj_impactado <= 0.0 and (not _tween_trompo or not _tween_trompo.is_running()):
		_modelo.rotation.x = lerp_angle(_modelo.rotation.x, _modelo_rot_base.x, 1.0 - exp(-14.0 * delta))
		_modelo.rotation.y = lerp_angle(_modelo.rotation.y, _modelo_rot_base.y, 1.0 - exp(-14.0 * delta))
		_modelo.rotation.z = lerp_angle(_modelo.rotation.z, _modelo_rot_base.z, 1.0 - exp(-14.0 * delta))
	
	_procesar_colisiones_fisicas()
	_detectar_y_escapar_atasco(delta)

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
	if alineacion < 0.2:
		var cross_y: float = fwd_carro.cross(seg_fwd).y
		if absf(cross_y) < 0.05:
			cross_y = -1.0 # Si está a 180° exactos, girar a la derecha
		return clampf(cross_y * 3.0, -1.0, 1.0)
	
	# Suavizado del carril lateral (más ágil si hay urgencia de evasión)
	var tasa_carril: float = 5.8 if _urgencia_evasion > 0.20 else 2.5
	_desplazamiento_lateral = move_toward(_desplazamiento_lateral, _desplazamiento_objetivo, tasa_carril * delta)
	
	# Destino final con offset de carril
	var destino_carril: Vector3 = destino_base + seg_der * _desplazamiento_lateral
	
	# =================================================================
	# PATHFINDING CON NAVMESH (NavigationAgent3D)
	# Si el NavMesh ya está horneado, el agente calcula el mejor camino
	# rodeando muros y obstáculos automáticamente. Si aún no está listo,
	# usa el Pure Pursuit clásico como fallback.
	# =================================================================
	var punto_objetivo: Vector3
	
	var nav_ok: bool = (
		_nav_agent != null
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
	
	# Embestida intencional si algún jugador está rueda a rueda (solo si la pista está despejada)
	var j_cerca := _jugador_cercano(8.5)
	if is_instance_valid(j_cerca) and reloj_impactado <= 0.0 and _urgencia_evasion < 0.25:
		var a_jug: Vector3 = j_cerca.global_position - global_position
		var local_j: Vector3 = transform.basis.inverse() * a_jug
		if absf(local_j.z) < 5.2 and absf(local_j.x) < 5.0:
			var sesgo_choque: float = clampf(-local_j.x * 0.95, -0.82, 0.82)
			volante = clampf(volante + sesgo_choque * agresividad, -1.0, 1.0)
			estado = Estado.EMPUJAR
	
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
		# El jugador va al frente -> Catch-up agresivo en distancia real de pista
		if dist_proyectada > 45.0:
			_factor_rubber_band = 1.28
		elif dist_proyectada > 20.0:
			_factor_rubber_band = 1.18
		elif dist_proyectada > 5.0:
			_factor_rubber_band = 1.09
		else:
			_factor_rubber_band = 1.04
		
		# Rebufo y adelantamiento: cambiar de carril para rebasar limpiamente
		if dist_proyectada < 16.0 and diff.length() < 18.0 and _urgencia_evasion < 0.30:
			estado = Estado.REBASAR
			_factor_rubber_band = maxf(_factor_rubber_band, 1.14)
			var diff_local: Vector3 = transform.basis.inverse() * diff
			var lado_jugador: float = signf(diff_local.x) if absf(diff_local.x) > 0.4 else -signf(_desplazamiento_lateral)
			_desplazamiento_objetivo = -lado_jugador * randf_range(2.2, 3.6)
	else:
		# El rival lidera sobre el jugador: defiende el primer puesto con ritmo alto
		var ventaja: float = -dist_proyectada
		if ventaja > 55.0:
			_factor_rubber_band = 0.96
		elif ventaja > 18.0:
			_factor_rubber_band = 1.00
		else:
			_factor_rubber_band = 1.04
		# Bloqueo defensivo si el jugador intenta atacar por detrás (< 15m)
		if ventaja > 1.5 and ventaja < 15.0 and _urgencia_evasion < 0.25:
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
			_timer_misil = randf_range(10.0, 18.0)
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
	if is_instance_valid(jugador):
		if is_instance_valid(_pista_ref) and ("progreso_carrera" in _pista_ref):
			necesita_turbo = (_progreso_auto(jugador) - _progreso_auto(self)) > 8.0
		else:
			var diff: Vector3 = jugador.global_position - global_position
			var fwd: Vector3 = -global_transform.basis.z
			necesita_turbo = diff.dot(fwd) > 8.0
	
	if necesita_turbo or randf() < 0.65:
		activar_turbo(randf_range(2.4, 3.2))
		_timer_turbo = randf_range(8.5, 15.0)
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

func _procesar_colisiones_fisicas() -> void:
	for ci in get_slide_collision_count():
		var col: KinematicCollision3D = get_slide_collision(ci)
		var otro: Object = col.get_collider()
		if not otro:
			continue
		
		if otro is CharacterBody3D and (otro.is_in_group("jugador") or otro.is_in_group("rival")):
			var n: Vector3 = col.get_normal()
			var empuje_dir: Vector3 = -Vector3(n.x, 0.0, n.z)
			if empuje_dir.length_squared() > 0.001:
				empuje_dir = empuje_dir.normalized()
				var fuerza: float = clampf(velocidad_actual * 0.55, 7.0, 14.0)
				if "velocity" in otro:
					otro.velocity += empuje_dir * fuerza
				velocity += Vector3(n.x, 0.0, n.z).normalized() * (fuerza * 0.35)
			
			if _cooldown_choque <= 0.0:
				_cooldown_choque = 0.25
				_generar_chispas_choque(col.get_position(), col.get_normal())

func _generar_chispas_choque(pos: Vector3, normal: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.amount = 14
	p.lifetime = 0.3
	p.one_shot = true
	p.explosiveness = 0.95
	p.direction = normal + Vector3(0.0, 0.5, 0.0)
	p.spread = 45.0
	p.initial_velocity_min = 4.0
	p.initial_velocity_max = 9.0
	p.scale_amount_min = 0.04
	p.scale_amount_max = 0.1
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.85, 0.2)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.85, 0.2)
	mat.emission_energy_multiplier = 4.0
	var qm := QuadMesh.new()
	qm.size = Vector2(0.08, 0.08)
	qm.material = mat
	p.mesh = qm
	var contenedor: Node = get_tree().current_scene if get_tree().current_scene else get_tree().root
	contenedor.add_child(p)
	p.global_position = pos
	get_tree().create_timer(0.4).timeout.connect(p.queue_free)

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
	if reloj_impactado > 0.0 or _maniobra_reversa:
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
		
		if not hit.is_empty():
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
	
	if not hit_lat_izq.is_empty():
		var n_i: Vector3 = hit_lat_izq.get("normal", Vector3.ZERO)
		if n_i.y < 0.6:
			var d: float = (hit_lat_izq["position"] - origen).length()
			presion_izq = clampf(1.0 - d / dist_lateral, 0.0, 1.0)
			# Muro a la izquierda: desplazar carril deseado hacia la derecha (+)
			_desplazamiento_objetivo = clampf(_desplazamiento_objetivo + presion_izq * 3.5 * delta * 60.0, -5.0, 5.0)
	
	if not hit_lat_der.is_empty():
		var n_d: Vector3 = hit_lat_der.get("normal", Vector3.ZERO)
		if n_d.y < 0.6:
			var d: float = (hit_lat_der["position"] - origen).length()
			presion_der = clampf(1.0 - d / dist_lateral, 0.0, 1.0)
			# Muro a la derecha: desplazar carril deseado hacia la izquierda (-)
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
	
	# Si el centro está bloqueado o hay peligro significativo
	if clearance_centro < 0.85 or peligro_max > 0.15:
		if clearance_der > clearance_izq + 0.08:
			# El pasillo derecho está más libre -> girar a la derecha (volante NEGATIVO)
			nuevo_sesgo = -clampf((clearance_der - clearance_izq) * 1.6, 0.35, 1.0)
			_desplazamiento_objetivo = clampf(_desplazamiento_objetivo + 2.5 * delta * 60.0, -5.0, 5.0)
		elif clearance_izq > clearance_der + 0.08:
			# El pasillo izquierdo está más libre -> girar a la izquierda (volante POSITIVO)
			nuevo_sesgo = clampf((clearance_izq - clearance_der) * 1.6, 0.35, 1.0)
			_desplazamiento_objetivo = clampf(_desplazamiento_objetivo - 2.5 * delta * 60.0, -5.0, 5.0)
		else:
			# Empate: esquivar hacia el lado contrario a la posición relativa del carril
			var lado_escape: float = -signf(_desplazamiento_lateral)
			nuevo_sesgo = -lado_escape * 0.6
	elif peligro_max < 0.05:
		# Pista despejada: retornar suavemente al carril base asignado
		var carril_base: float = 1.6 if ("Fenyr" in name or "1" in name) else -1.6
		_desplazamiento_objetivo = move_toward(_desplazamiento_objetivo, carril_base, 1.5 * delta)
	
	var tasa_urg: float = lerp(5.0, 14.0, peligro_max)
	var tasa_sg: float = lerp(4.0, 12.0, peligro_max)
	_urgencia_evasion = move_toward(_urgencia_evasion, peligro_max, tasa_urg * delta)
	_sesgo_evasion_volante = move_toward(_sesgo_evasion_volante, nuevo_sesgo, tasa_sg * delta)
	
	# ---- DINÁMICA DE REBASE Y AMAGUES CON EL JUGADOR ----
	var j_combat := _jugador_cercano(24.0)
	if is_instance_valid(j_combat) and reloj_impactado <= 0.0 and not _maniobra_reversa:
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

func impactar_barrera_pesada(penalizacion_ms: float = 11.0) -> void:
	velocidad_actual = maxf(velocidad_actual - penalizacion_ms, 2.0)
	reloj_lento = maxf(reloj_lento, 2.4) # Retraso notable para que el choque se sienta severo
	_desactivar_turbo()
	# Leve empuje de desestabilización
	rotate_y(randf_range(-0.30, 0.30))
	print("[Rival ", name, "] ¡CHOCÓ CONTRA BARRERA! Penalización: ", penalizacion_ms, " m/s")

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
