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

enum Estado { CORRER, REBASAR, EMPUJAR, TURBO, IMPACTADO, LENTO }

# --- Parámetros de Rendimiento (configurables en Inspector) ---
@export var velocidad_maxima: float = 25.5     # m/s base (~92 km/h, comparable al jugador)
@export var aceleracion: float = 8.5          # m/s²
@export var velocidad_giro: float = 3.4       # rad/s de velocidad angular
@export var distancia_llegada: float = 6.5    # metros para avanzar al próximo waypoint
@export var agresividad: float = 0.75         # 0.0 a 1.0 (nivel de hostilidad y empuje)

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
var _lado_rebase_preferido: float = 1.0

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

# --- Jugador Objetivo ---
var jugador: Node3D = null

func _ready() -> void:
	add_to_group("rival")
	floor_snap_length = 3.0
	floor_constant_speed = true
	collision_layer = 8
	collision_mask = 1 | 2 | 8 # Capa 1 (pista y jugador) + Capa 2 (obstáculos) + Capa 8 (rivales)
	
	_modelo = get_node_or_null("Modelo")
	_buscar_jugador()
	_crear_faros_delanteros()
	_crear_visual_turbo()
	
	# Desfase lateral según el rival para no calcar exactamente la misma línea
	if "Fenyr" in name or "1" in name:
		_desplazamiento_lateral = 1.2
	else:
		_desplazamiento_lateral = -1.2
	_desplazamiento_objetivo = _desplazamiento_lateral
	
	_timer_misil = randf_range(12.0, 22.0)
	_timer_turbo = randf_range(7.0, 16.0)

func _buscar_jugador() -> void:
	var jugadores: Array[Node] = get_tree().get_nodes_in_group("jugador")
	if jugadores.is_empty():
		return
	var mejor_dist: float = 999999.0
	var mejor_j: Node3D = null
	for j in jugadores:
		if j is Node3D and is_instance_valid(j):
			var d: float = global_position.distance_to(j.global_position)
			if d < mejor_dist:
				mejor_dist = d
				mejor_j = j as Node3D
	jugador = mejor_j

func _physics_process(delta: float) -> void:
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
	
	# 5. Reducción realista de velocidad en curvas cerradas o evasión de obstáculos
	var factor_curva: float = 1.0
	if absf(volante) > 0.35:
		factor_curva = clampf(1.0 - (absf(volante) - 0.35) * 0.30, 0.72, 1.0)
	
	var factor_obstaculo: float = 1.0
	if _urgencia_evasion > 0.35:
		factor_obstaculo = clampf(1.0 - (_urgencia_evasion - 0.35) * 0.34, 0.70, 1.0)
	
	# 6. Cálculo de velocidad objetivo según estado
	var tope: float = (velocidad_maxima + _mejora_velocidad_temporal) * _factor_rubber_band * factor_curva * factor_obstaculo
	
	if reloj_impactado > 0.0:
		estado = Estado.IMPACTADO
		tope = 1.0
		volante = 0.0 # Pierde control durante el trompo
		_aceleracion_actual = aceleracion * 2.0
	elif reloj_lento > 0.0:
		estado = Estado.LENTO
		tope = (velocidad_maxima - castigo) * 0.8
		_aceleracion_actual = aceleracion * 0.7
	elif _turbo_activo:
		estado = Estado.TURBO
		tope = velocidad_maxima * 1.34
		_aceleracion_actual = aceleracion * 2.4
	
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
	
	_procesar_colisiones_fisicas()

func _calcular_volante(delta: float) -> float:
	if ruta.is_empty():
		return 0.0
	
	var destino_base: Vector3 = ruta[indice]
	
	# Avanzar al siguiente waypoint si se alcanzó el actual
	if plana(global_position, destino_base) < distancia_llegada:
		indice = (indice + 1) % ruta.size()
		if indice == 0:
			vueltas += 1
			print(name, " completó vuelta ", vueltas)
			_verificar_victoria_rival()
		destino_base = ruta[indice]
	
	# Look-ahead: interpolar con el punto siguiente para un trazado suave
	var idx_sig: int = (indice + 1) % ruta.size()
	var p_sig: Vector3 = ruta[idx_sig]
	var seg_fwd: Vector3 = (p_sig - destino_base).normalized()
	if seg_fwd.length_squared() < 0.001:
		seg_fwd = -global_transform.basis.z
	var seg_der: Vector3 = Vector3(-seg_fwd.z, 0.0, seg_fwd.x)
	
	# Suavizado del carril lateral (más ágil si hay urgencia de evasión)
	var tasa_carril: float = 5.8 if _urgencia_evasion > 0.20 else 2.5
	_desplazamiento_lateral = move_toward(_desplazamiento_lateral, _desplazamiento_objetivo, tasa_carril * delta)
	
	var punto_actual_carril: Vector3 = destino_base + seg_der * _desplazamiento_lateral
	var punto_sig_carril: Vector3 = p_sig + seg_der * _desplazamiento_lateral
	var destino_final: Vector3 = punto_actual_carril.lerp(punto_sig_carril, 0.35)
	
	# Pure Pursuit: ángulo en espacio local
	var hacia: Vector3 = destino_final - global_position
	hacia.y = 0.0
	var local: Vector3 = transform.basis.inverse() * hacia
	var volante: float = clampf(-local.x / maxf(local.z, 2.0), -1.0, 1.0)
	
	# Inyección inmediata del sesgo de evasión sensorial
	volante = clampf(volante + _sesgo_evasion_volante, -1.0, 1.0)
	
	# Embestida intencional si el jugador está rueda a rueda (solo si la pista está despejada)
	if is_instance_valid(jugador) and reloj_impactado <= 0.0 and _urgencia_evasion < 0.25:
		var a_jug: Vector3 = jugador.global_position - global_position
		var d_jug: float = a_jug.length()
		if d_jug < 6.5:
			var local_j: Vector3 = transform.basis.inverse() * a_jug
			if absf(local_j.z) < 4.5 and absf(local_j.x) < 4.0:
				var sesgo_choque: float = clampf(-local_j.x * 0.85, -0.65, 0.65)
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
	
	if dist_proyectada > 2.0:
		_ya_rebaso_aviso = false
		# El jugador va al frente -> Catch-up adaptativo
		if dist_proyectada > 45.0:
			_factor_rubber_band = 1.22 # Aceleración fuerte para recortar
		elif dist_proyectada > 20.0:
			_factor_rubber_band = 1.14
		elif dist_proyectada > 6.0:
			_factor_rubber_band = 1.07
		else:
			_factor_rubber_band = 1.03
		
		# Rebufo y adelantamiento: cambiar de carril para rebasar limpiamente
		if dist_proyectada < 14.0 and absf(diff.x) < 3.2 and _urgencia_evasion < 0.30:
			estado = Estado.REBASAR
			_factor_rubber_band = 1.12
			# Elegir el lado contrario al que está el jugador (el carril libre)
			var diff_local: Vector3 = transform.basis.inverse() * diff
			var lado_jugador: float = signf(diff_local.x) if absf(diff_local.x) > 0.4 else -signf(_desplazamiento_lateral)
			_desplazamiento_objetivo = -lado_jugador * randf_range(2.4, 3.6)
	else:
		# El rival lidera sobre el jugador
		var ventaja: float = -dist_proyectada
		if ventaja > 40.0:
			_factor_rubber_band = 0.92 # Frenar ritmo para que la carrera sea reñida
		elif ventaja > 18.0:
			_factor_rubber_band = 0.96
		else:
			_factor_rubber_band = 1.00 # Lucha por el primer lugar

func _intentar_disparar_cohete() -> void:
	if not is_instance_valid(jugador) or reloj_impactado > 0.0:
		return
	
	var diff: Vector3 = jugador.global_position - global_position
	var fwd: Vector3 = -global_transform.basis.z
	var dist: float = diff.length()
	
	# Disparar si el jugador está dentro del rango frontal de 10m a 75m
	if dist >= 10.0 and dist <= 75.0:
		var dir: Vector3 = diff.normalized()
		if fwd.dot(dir) > 0.35:
			_ejecutar_disparo_cohete()
			_timer_misil = randf_range(20.0, 36.0)
			return
	
	_timer_misil = 3.5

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
	get_tree().root.add_child(p)
	p.global_transform = global_transform
	p.global_position = global_position + (-global_transform.basis.z * 2.2) + Vector3(0.0, 0.9, 0.0)
	
	var snd_path := "res://Sonidos_Armas/cohete_disparo.mp3"
	if ResourceLoader.exists(snd_path):
		var snd := AudioStreamPlayer3D.new()
		snd.stream = load(snd_path)
		snd.volume_db = 2.0
		snd.max_distance = 60.0
		get_tree().root.add_child(snd)
		snd.global_position = global_position
		snd.play()
		snd.finished.connect(snd.queue_free)
	
	print("[Rival ", name, "] ¡DISPARÓ COHETE CONTRA EL JUGADOR!")

func _intentar_activar_turbo() -> void:
	# Activar turbo si vamos persiguiendo o en rectas
	var necesita_turbo: bool = false
	if is_instance_valid(jugador):
		var diff: Vector3 = jugador.global_position - global_position
		var fwd: Vector3 = -global_transform.basis.z
		if diff.dot(fwd) > 8.0:
			necesita_turbo = true
	
	if necesita_turbo or randf() < 0.4:
		activar_turbo(randf_range(2.0, 2.8))
		_timer_turbo = randf_range(16.0, 28.0)
	else:
		_timer_turbo = 4.0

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
				var fuerza: float = clampf(velocidad_actual * 0.42, 5.0, 11.0)
				if "velocity" in otro:
					otro.velocity += empuje_dir * fuerza
				velocity += Vector3(n.x, 0.0, n.z).normalized() * (fuerza * 0.4)
			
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
	get_tree().root.add_child(p)
	p.global_position = pos
	get_tree().create_timer(0.4).timeout.connect(p.queue_free)

func _verificar_victoria_rival() -> void:
	if vueltas >= 3:
		var partida: Node = get_tree().get_first_node_in_group("partida")
		if partida and partida.has_method("perder") and not ConfigJuego.dos_jugadores:
			partida.perder("¡%s cruzó la meta primero!" % name)

## ============================================================
## SISTEMA DE EVASIÓN SENSORIAL
## ============================================================
## Proyecta 5 "bigotes" radiales frente al carro (centro, +L, -L, +LL, -LL).
## Si algún bigote choca con obstáculo (cono, barrera, pista) calcula
## hacia qué lado hay más espacio libre y sesga el volante en esa dirección.
## También gestiona el rebase al jugador moviéndose al carril opuesto.
func _escanear_entorno(delta: float) -> void:
	_cooldown_rebase_lado = maxf(_cooldown_rebase_lado - delta, 0.0)
	
	# No esquivar mientras estamos en trompo o impactados
	if reloj_impactado > 0.0:
		_sesgo_evasion_volante = move_toward(_sesgo_evasion_volante, 0.0, 4.0 * delta)
		_urgencia_evasion = move_toward(_urgencia_evasion, 0.0, 3.0 * delta)
		return
	
	var origen: Vector3 = global_position + Vector3(0.0, 0.5, 0.0)
	var fwd: Vector3 = -global_transform.basis.z
	var der: Vector3 = global_transform.basis.x
	
	# Distancia de visión proporcional a la velocidad (mínimo 8m, máximo 20m)
	var dist_vista: float = clampf(5.0 + velocidad_actual * 0.55, 8.0, 20.0)
	
	# Capas a detectar: capa 2 (obstáculos/barreras)
	var capa_obstaculos: int = 2
	var mask_escaneo: int = capa_obstaculos  # solo conos y barreras
	
	# 5 bigotes: izquierda-lejano, izquierda, centro, derecha, derecha-lejano
	# Positivo = empuja a la derecha (el carril opuesto libre)
	# Negativo = empuja a la izquierda
	var angulos: Array = [-0.55, -0.25, 0.0, 0.25, 0.55] # radianes
	var pesos: Array   = [-1.0,  -0.6,  0.0,  0.6,  1.0] # peso de evasión
	
	var peligro_izq: float = 0.0
	var peligro_der: float = 0.0
	var peligro_max: float = 0.0
	
	var espacio = get_world_3d().direct_space_state
	
	for i in angulos.size():
		var ang: float = angulos[i]
		var dir_bigote: Vector3 = (fwd * cos(ang) + der * sin(ang)).normalized()
		
		var ray_params := PhysicsRayQueryParameters3D.create(
			origen,
			origen + dir_bigote * dist_vista,
			mask_escaneo
		)
		ray_params.exclude = [self]
		var hit: Dictionary = espacio.intersect_ray(ray_params)
		
		if hit.is_empty():
			continue
		
		var dist_hit: float = (hit["position"] - origen).length()
		# Urgencia: 1.0 justo delante, 0.0 en el límite de visión
		var urgencia: float = 1.0 - clampf(dist_hit / dist_vista, 0.0, 1.0)
		urgencia = urgencia * urgencia  # curva cuadrática: más urgente cuanto más cerca
		
		peligro_max = maxf(peligro_max, urgencia)
		if pesos[i] < 0.0:   # bigote izquierdo detectó algo
			peligro_izq = maxf(peligro_izq, urgencia * absf(float(pesos[i])))
		elif pesos[i] > 0.0: # bigote derecho detectó algo
			peligro_der = maxf(peligro_der, urgencia * float(pesos[i]))
	
	# Calcular sesgo: si hay más peligro a la izquierda, girar derecha (+), y viceversa
	var nuevo_sesgo: float = 0.0
	if peligro_izq > 0.05 or peligro_der > 0.05:
		if peligro_izq > peligro_der:
			nuevo_sesgo = peligro_izq * 0.9       # girar derecha
		elif peligro_der > peligro_izq:
			nuevo_sesgo = -peligro_der * 0.9      # girar izquierda
		else:
			# Empate: usar lado preferido (alterna cada vez que se activa)
			nuevo_sesgo = _lado_rebase_preferido * 0.5
	
	# Si se detecta obstáculo también desplazar el carril
	if peligro_max > 0.30:
		var despl_objetivo: float = clampf(-nuevo_sesgo * 4.5, -5.5, 5.5)
		# Solo actualizar si no estamos ya en ese carril
		if absf(despl_objetivo - _desplazamiento_objetivo) > 0.5:
			_desplazamiento_objetivo = despl_objetivo
	elif peligro_max < 0.10:
		# Pista despejada: volver gradualmente al carril base
		_desplazamiento_objetivo = move_toward(_desplazamiento_objetivo, 
			(1.2 if ("Fenyr" in name or "1" in name) else -1.2), 1.2 * delta)
	
	_urgencia_evasion = move_toward(_urgencia_evasion, peligro_max, 6.0 * delta)
	_sesgo_evasion_volante = move_toward(_sesgo_evasion_volante, nuevo_sesgo, 5.0 * delta)
	
	# MANIOBRA DE REBASE AL JUGADOR
	# Si el jugador está justo adelante, moverse al carril contrario para adelantarlo
	if is_instance_valid(jugador) and reloj_impactado <= 0.0 and _cooldown_rebase_lado <= 0.0:
		var a_jug: Vector3 = jugador.global_position - global_position
		a_jug.y = 0.0
		var dist_jug: float = a_jug.length()
		var local_jug: Vector3 = transform.basis.inverse() * a_jug
		
		# El jugador está justo delante (no muy lejos ni muy cerca)
		if dist_jug < 20.0 and local_jug.z < -1.5 and local_jug.z > -16.0 and absf(local_jug.x) < 3.5:
			# El lado libre es el contrario al lado donde está el jugador
			var lado_jug_local: float = signf(local_jug.x) if absf(local_jug.x) > 0.3 else _lado_rebase_preferido
			var carril_rebase: float = -lado_jug_local * randf_range(2.5, 4.5)
			
			if _urgencia_evasion < 0.25:  # solo rebasar si la pista está despejada
				_desplazamiento_objetivo = clampf(carril_rebase, -5.5, 5.5)
				_lado_rebase_preferido = -_lado_rebase_preferido  # alternar para la próxima
				_cooldown_rebase_lado = randf_range(3.0, 6.0)   # esperar antes del próximo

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
	var mod: Node = get_node_or_null("Modelo")
	if not mod:
		return
	var tw: Tween = create_tween()
	var rot_y_orig: float = mod.rotation_degrees.y
	tw.set_parallel(true)
	tw.tween_property(mod, "rotation_degrees:y", rot_y_orig + 720.0, 1.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(mod, "rotation_degrees:z", 32.0, 0.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.chain().tween_property(mod, "rotation_degrees:z", -18.0, 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.chain().tween_property(mod, "rotation_degrees:z", 0.0, 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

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
