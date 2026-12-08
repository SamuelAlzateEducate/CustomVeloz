extends CharacterBody3D

const RESPUESTA_IMPACTO := preload("res://impacto_vehicular.gd")

# ---- Nivel 3: estados con un número cada uno (CustomVeloz) ----
enum Estado { QUIETO, ANDANDO, NITRO }
# El número de cada estado es su rapidez máxima en km/h, en el orden del enum
const VELOCIDAD_KMH = [0.0, 90.0, 120.0]
const COHETE_SCN := preload("res://proyectil_cohete.tscn")
const ESTELA_VIENTO_SCN := preload("res://estela_viento_rebufo.gd")

# ---- Nivel 1 y 2: rapidez y arranque (números del juego, ver tabla del Taller 7) ----
@export var camara: Camera3D
@export var speed_caminar = 25.0 # 90 km/h ÷ 3.6 = 25 m/s (rapidez máxima de base)
@export var speed_correr = 33.33 # 120 km/h ÷ 3.6 = 33.33 m/s (con nitro, tecla Shift)
@export var tiempo_arranque = 3.0 # s en llegar a la rapidez máxima

## Jugador 1 usa WASD+SHIFT+ESPACIO+E; Jugador 2 usa Flechas+KP1+KP0+KP2
@export var jugador_id: int = 1

@export_group("Impactos arcade")
@export var umbral_cierre_impacto: float = 1.4
@export var ganancia_impulso_impacto: float = 0.28
@export var impulso_maximo_impacto: float = 5.8
@export var cooldown_impacto_pareja: float = 0.16
@export var perdida_velocidad_impacto: float = 0.08
@export var umbral_lateral_impacto: float = 0.55
@export_range(0.0, 0.5, 0.01) var ganancia_yaw_impacto: float = 0.12
@export_range(0.0, 0.8, 0.01) var inclinacion_impacto_max: float = 0.42
@export_range(0.0, 0.08, 0.005) var duracion_hitstop_choque: float = 0.03
@export var umbral_hitstop_choque: float = 15.0
@export_range(0.04, 0.4, 0.01) var escala_hitstop_choque: float = 0.10
@export var umbral_takedown_velocidad: float = 17.5
@export var umbral_takedown_barrera: float = 7.0
@export var umbral_takedown_barrera_empujado: float = 5.2
@export var umbral_takedown_yaw: float = 1.35
@export var duracion_takedown: float = 1.35
@export var impulso_vertical_takedown: float = 3.8
@export var ganancia_yaw_pit: float = 0.22
@export var yaw_impacto_maximo: float = 3.4

@export var estado := Estado.QUIETO

@export_enum("Ninguna", "Avanzar 60 cuadros", "Avanzar 60 y soltar", "Avanzar y la acción desde el cuadro 30", "Mantener la acción 2 s", "Avanzar con la acción 60 cuadros", "Diagonal W+D 60 cuadros") var prueba: String = "Ninguna"
@export var accion_prueba = ""

# ---- Ajustes de Manejo e Interpolación del Carro ----
@export_group("Manejo e Interpolación")
@export var velocidad_giro: float = 2.4 # Radianes/s de rotación al voltear
@export var suavizado_volante_entrada: float = 4.8 # Suavizado al presionar tecla de giro (más bajo = más progresivo en teclado)
@export var suavizado_volante_retorno: float = 9.5 # Suavizado al soltar la tecla (retorno rápido al centro)
@export var factor_atenuacion_alta_vel: float = 0.58 # Sensibilidad en curvas a alta velocidad (evita trompos en teclado)
@export var suavizado_inercia_giro: float = 10.0 # Factor de inercia y fluidez en la rotación del carro
@export var max_angulo_ruedas: float = 0.50 # ~28° ángulo máximo de dirección de ruedas
@export var agarre_lateral: float = 9.0 # Factor de agarre lateral en conducción normal (firme y preciso)
@export var agarre_derrape: float = 1.4 # Agarre lateral (1/s) del eje trasero con las ruedas bloqueadas por el freno de mano (más bajo = cola más suelta)
@export var max_angulo_derrape_deg: float = 45.0 # Ángulo máximo de derrape antes de amortiguar el giro (evita trompos incontrolables)
@export var velocidad_min_derrape: float = 2.0 # Rapidez mínima (~7 km/h) para derrape o freno de mano
@export var impulso_salida_derrape: float = 1.08 # Impulso de tracción al soltar el derrape acelerando
@export var suavizado_suspension: float = 8.5 # Factor de interpolación (lerpf) de la suspensión
@export var radio_rueda: float = 0.35 # Radio estimado de llanta para rodamiento realista
@export var gravedad_en_aire: float = 2.5 # Multiplicador de gravedad cuando está en el aire (más alto = cae más rápido)
@export var pegado_al_suelo: float = 3.0 # Metros que "chupa" al suelo en bajadas y baches (floor_snap_length)
@export var suavizado_volante: float = 12.0 # Mantenido por retrocompatibilidad

# ---- Derrape realista: modelo de neumáticos + geometría medida del carro (rally.glb) ----
@export_group("Derrape Realista")
@export var tiempo_recuperacion_agarre: float = 0.75 # s que tarda el eje trasero en recuperar el agarre al soltar espacio (más alto = derrape más largo)
@export var friccion_derrape: float = 1.0 # μ de los neumáticos al deslizar: pérdida de velocidad = μ·g·sen(ángulo). 0.8 = suelo suelto, 1.0 = asfalto
@export var freno_mano_recta: float = 7.5 # m/s² de frenada con el freno de mano SIN girar (ruedas traseras bloqueadas)
@export var ganancia_giro_derrape: float = 1.5 # Cuánto más rota el carro con el eje trasero suelto (sobreviraje)
@export var inercia_giro_derrape: float = 4.5 # Inercia de giro en derrape (más bajo = el carro sigue rotando más tiempo)
@export var impulso_giro_entrada: float = 1.1 # rad/s de "latigazo" al meter el freno de mano girando
@export var autoalineo_trasero: float = 0.6 # Fuerza con la que el eje trasero devuelve la cola a la trayectoria
@export var traccion_en_derrape: float = 0.5 # Fracción de la aceleración que llega al piso mientras se desliza
@export var rozamiento_en_derrape: float = 5.0 # s que tardaría en perder toda la rapidez soltando el acelerador en derrape
@export var exageracion_visual_derrape: float = 0.3 # Cuánto más se ve girada la carrocería (solo visual) respecto al ángulo real
@export var reparto_peso_delantero: float = 0.52 # 0.52 = 52% del peso sobre el eje delantero
@export var altura_cg: float = 0.52 # m, altura del centro de gravedad (transferencia de peso al frenar)

@export_group("Sonido de Derrape")
@export var ruta_sonido_derrape: String = "res://Sonidos_Carros/CarroRally_Personaje/Derrape_Rally.mp3"

# Los tres enchufes (otros scripts los cambian; no se borran)
var multiplicador = 1.0 # 1 = normal, 0.5 = mitad, 0 = quieto
var empuje = Vector3.ZERO # m/s que se suman (dash, retroceso)
var _empuje_choque_temporal: Vector3 = Vector3.ZERO
var _velocidad_derrape_choque: Vector3 = Vector3.ZERO
var accion = "" # nombre de una animación que pisa idle/walk

var avance = Vector3.ZERO # la parte de la velocidad que dan las teclas
var nitro_ok = true # lo pone el nodo Nitro: false si no queda carga
var quiere_nitro = false # leído por nitro.gd para activar el turbo
var corre = false # true mientras Shift está presionada y hay nitro
var kmh = 0.0 # rapidez máxima del estado actual

# Checkpoint y vueltas (para modo 2J)
var siguiente_cp: int = 0
var vueltas_completadas: int = 0

# Estado de impacto (trompo por cohete)
var _impacto_t: float = 0.0
var _impacto_dura: float = 1.8
var _tween_trompo: Tween = null

# Referencias a componentes y ruedas
@onready var modelo_nodo: Node3D = get_node_or_null("Modelo")
@onready var anim = get_node_or_null("Modelo/AnimationPlayer")

# ---- Sistema de Armas / Fila de Poderes (Máx 3 slots) ----
const MAX_PODERES := 3
var poderes_cola: Array[String] = [] # Hasta 3 poderes en cola horizontal ("cohete", "aleron", "turbo")
var cohetes_cargados := 0          # Cantidad de "cohete" actualmente en poderes_cola
var _cohete_montado: Node3D = null # nodo visual del cohete en el techo
var _snd_equipado: AudioStreamPlayer = null
var _cohete_tecla_previa: bool = false # para detectar just_pressed manual en P2
var _rotar_poder_tecla_previa: bool = false

var rueda_del_izq: Node3D = null # wheels_019
var rueda_del_der: Node3D = null # wheels_040
var rueda_tras_izq: Node3D = null # wheels_018
var rueda_tras_der: Node3D = null # wheels_041

# Estados internos de interpolación
var rapidez_actual: float = 0.0
var volante_actual: float = 0.0
var giro_angular_actual: float = 0.0
var angulo_ruedas_actual: float = 0.0
var rotacion_rodaje: float = 0.0
var roll_chasis: float = 0.0
var pitch_chasis: float = 0.0
var _yaw_choque: float = 0.0
var _roll_choque: float = 0.0
var _roll_choque_velocidad: float = 0.0
var _pitch_choque: float = 0.0
var _stun_timer: float = 0.0
var _stun_duracion_total: float = 0.0
var _stun_intensidad: float = 0.0
var _ultimo_golpe_jugador_timer: float = 0.0
var _ultimo_golpe_rival_timer: float = 0.0
var _takedown_activo: bool = false
var _takedown_timer: float = 0.0
var _takedown_yaw: float = 0.0
var _ultima_posicion_segura: Vector3 = Vector3.ZERO
var _ultima_rotacion_segura: Vector3 = Vector3.ZERO
var _modelo_rot_base: Vector3 = Vector3(0.0, PI, 0.0)
var esta_derrapando: bool = false
var intensidad_derrape: float = 0.0
var comp_lateral_actual: float = 0.0
var sonido_derrape: AudioStreamPlayer = null

# ---- Sistema de Rebufo (Slipstream / Drafting) ----
var en_rebufo: bool = false
var tiempo_rebufo: float = 0.0
var impulso_rebase: float = 0.0
var multiplicador_rebufo: float = 1.0
var multiplicador_persecucion: float = 1.0
var multiplicador_recarga_nitro: float = 1.0
var bonus_persecucion_pct: int = 0
var _snd_rebufo: AudioStreamPlayer = null
var _cooldown_snd_rebufo: float = 0.0
var _estela_viento: ESTELA_VIENTO_SCN = null
var _pista_ref: Node = null
var _partida_ref: Node = null

# ---- Estado del derrape realista ----
var freno_mano_activo: bool = false   # true mientras se mantiene espacio (con velocidad suficiente)
var agarre_trasero: float = 1.0       # 1 = agarre total · ~0.15 = neumáticos traseros bloqueados (freno de mano)
var angulo_deslizamiento: float = 0.0 # rad: diferencia entre hacia dónde apunta el carro y hacia dónde se mueve (+ = se mueve a su derecha)
var yaw_visual_actual: float = 0.0    # rad: giro extra de la carrocería (solo visual) en derrape
var derrape_t: float = 0.0            # s que lleva el derrape actual
var distancia_ejes: float = 2.56      # m entre eje delantero y trasero (se mide del modelo 3D en _ready)
var ancho_via: float = 1.55           # m entre ruedas izquierda y derecha (se mide del modelo 3D en _ready)
var _derrape_prev_tecla: bool = false
var _slip_max_derrape: float = 0.0
var _ax_filtrada: float = 0.0
var _comp_fwd_prev: float = 0.0

func _ready():
	floor_snap_length = pegado_al_suelo
	# Capa 1 (pista, muros y carros) + Capa 2 (conos) + Capa 8 (rivales)
	collision_mask = 1 | 2 | 8
	floor_constant_speed = true # misma rapidez en subida y bajada
	_ultima_posicion_segura = global_position
	_ultima_rotacion_segura = rotation
	if is_instance_valid(modelo_nodo):
		_modelo_rot_base = modelo_nodo.rotation
	if camara == null:
		camara = get_viewport().get_camera_3d()
	
	_buscar_ruedas()
	_inicializar_sonido_derrape()
	_inicializar_sonido_rebufo()
	_inicializar_estela_viento()
	
	_calcular_geometria_carro()
	
	if prueba != "Ninguna":
		_aplicar_prueba(1)

## Mide el carro real (rally.glb) con la posición de sus 4 ruedas, en el espacio local del Personaje.
## Con esto el derrape se adapta al modelo: distancia entre ejes y vía salen del modelo 3D, no de números inventados.
func _calcular_geometria_carro() -> void:
	if not (rueda_del_izq and rueda_del_der and rueda_tras_izq and rueda_tras_der):
		return
	var inv := global_transform.affine_inverse()
	var d_izq: Vector3 = inv * rueda_del_izq.global_position
	var d_der: Vector3 = inv * rueda_del_der.global_position
	var t_izq: Vector3 = inv * rueda_tras_izq.global_position
	var t_der: Vector3 = inv * rueda_tras_der.global_position
	var medida_ejes := absf((t_izq.z + t_der.z) * 0.5 - (d_izq.z + d_der.z) * 0.5)
	var medida_via := (absf(d_izq.x - d_der.x) + absf(t_izq.x - t_der.x)) * 0.5
	if medida_ejes > 0.5:
		distancia_ejes = medida_ejes
	if medida_via > 0.5:
		ancho_via = medida_via
	print("[personaje] geometría medida del modelo: distancia entre ejes ", snappedf(distancia_ejes, 0.01), " m · vía ", snappedf(ancho_via, 0.01), " m")

func _inicializar_sonido_derrape() -> void:
	sonido_derrape = AudioStreamPlayer.new()
	sonido_derrape.name = "SonidoDerrape"
	var stream: Resource = null
	if ResourceLoader.exists(ruta_sonido_derrape):
		stream = load(ruta_sonido_derrape)
		if stream is AudioStreamMP3:
			stream.loop = true
	elif ResourceLoader.exists("res://Sonidos_Carros/CarroRally_Personaje/derrape_loop.wav"):
		stream = load("res://Sonidos_Carros/CarroRally_Personaje/derrape_loop.wav")
	
	if stream:
		sonido_derrape.stream = stream
		print("[personaje] Sonido de derrape inicializado en CharacterBody3D: ", stream.resource_path)
	sonido_derrape.volume_db = -80.0
	sonido_derrape.bus = "Master"
	add_child(sonido_derrape)

func detener_sonido_derrape() -> void:
	if sonido_derrape and is_instance_valid(sonido_derrape):
		sonido_derrape.volume_db = -80.0
		if sonido_derrape.playing:
			sonido_derrape.stop()

func _inicializar_sonido_rebufo() -> void:
	_snd_rebufo = AudioStreamPlayer.new()
	_snd_rebufo.name = "SonidoRebufo"
	if ResourceLoader.exists("res://Sonidos_Carros/CarroRally_Personaje/rebufo_viento.wav"):
		_snd_rebufo.stream = load("res://Sonidos_Carros/CarroRally_Personaje/rebufo_viento.wav")
	_snd_rebufo.volume_db = -16.0
	_snd_rebufo.bus = "Master"
	add_child(_snd_rebufo)

func _inicializar_estela_viento() -> void:
	_estela_viento = ESTELA_VIENTO_SCN.new()
	_estela_viento.name = "EstelaVientoRebufo"
	add_child(_estela_viento)

func limpiar_estela_viento() -> void:
	if is_instance_valid(_estela_viento):
		_estela_viento.limpiar()

func _buscar_ruedas() -> void:
	if not modelo_nodo:
		return
	
	# Búsqueda directa por jerarquía conocida (Rally)
	rueda_del_izq = modelo_nodo.get_node_or_null("rally/wheels_019")
	rueda_del_der = modelo_nodo.get_node_or_null("rally/wheels_040")
	rueda_tras_izq = modelo_nodo.get_node_or_null("rally/wheels_018")
	rueda_tras_der = modelo_nodo.get_node_or_null("rally/wheels_041")
	
	# Clasificación geométrica en espacio local del carro para cualquier modelo (ej. Fenyr azul):
	# Delanteras = menor Z (-Z es adelante); Traseras = mayor Z (+Z es atrás); Izq = menor X, Der = mayor X
	if not (rueda_del_izq and rueda_del_der and rueda_tras_izq and rueda_tras_der):
		var ruedas: Array[Node3D] = []
		for c in modelo_nodo.find_children("*wheel*", "Node3D", true, false):
			if c is Node3D:
				ruedas.append(c as Node3D)
		if ruedas.size() >= 4:
			var inv := global_transform.affine_inverse()
			ruedas.sort_custom(func(a: Node3D, b: Node3D) -> bool:
				return (inv * a.global_position).z < (inv * b.global_position).z
			)
			var del_a: Node3D = ruedas[0]
			var del_b: Node3D = ruedas[1]
			if (inv * del_a.global_position).x <= (inv * del_b.global_position).x:
				rueda_del_izq = del_a
				rueda_del_der = del_b
			else:
				rueda_del_izq = del_b
				rueda_del_der = del_a

			var tras_a: Node3D = ruedas[ruedas.size() - 2]
			var tras_b: Node3D = ruedas[ruedas.size() - 1]
			if (inv * tras_a.global_position).x <= (inv * tras_b.global_position).x:
				rueda_tras_izq = tras_a
				rueda_tras_der = tras_b
			else:
				rueda_tras_izq = tras_b
				rueda_tras_der = tras_a

func _physics_process(delta):
	_empuje_choque_temporal = _empuje_choque_temporal.move_toward(Vector3.ZERO, 18.0 * delta)
	_velocidad_derrape_choque = _velocidad_derrape_choque.move_toward(Vector3.ZERO, 5.2 * delta)
	_stun_timer = maxf(_stun_timer - delta, 0.0)
	_stun_intensidad = clampf(_stun_timer / maxf(_stun_duracion_total, 0.001), 0.0, 1.0)
	_ultimo_golpe_jugador_timer = maxf(_ultimo_golpe_jugador_timer - delta, 0.0)
	_ultimo_golpe_rival_timer = maxf(_ultimo_golpe_rival_timer - delta, 0.0)
	_yaw_choque = move_toward(_yaw_choque, 0.0, 6.0 * delta)
	_roll_choque_velocidad += (-_roll_choque * 30.0 - _roll_choque_velocidad * 8.0) * delta
	_roll_choque = clampf(_roll_choque + _roll_choque_velocidad * delta, -inclinacion_impacto_max, inclinacion_impacto_max)
	_pitch_choque = move_toward(_pitch_choque, 0.0, 1.2 * delta)
	_actualizar_mejoras(delta)
	_actualizar_cohete(delta)
	_actualizar_rebufo(delta)
	_actualizar_persecucion_2j(delta)
	if _takedown_activo:
		_procesar_takedown(delta)
		return
	# Trompo de impacto: si está siendo impactado bloquear controles
	if _impacto_t > 0.0:
		_impacto_t = maxf(0.0, _impacto_t - delta)
		var factor_gravedad2 = 1.0 if is_on_floor() else gravedad_en_aire
		velocity += get_gravity() * factor_gravedad2 * delta
		move_and_slide()
		return
	# Gravedad: en el aire cae más rápido (arcade) para que el carro no flote
	var factor_gravedad = 1.0 if is_on_floor() else gravedad_en_aire
	velocity += get_gravity() * factor_gravedad * delta
	
	if camara == null:
		camara = get_viewport().get_camera_3d()
	
	# Entradas de control separadas por jugador_id
	var input_x: float
	var acelerar: bool
	var frenar: bool
	var tecla_derrape: bool
	var tecla_nitro: bool
	
	if jugador_id == 2:
		# Jugador 2: Flechas + Numpad o Teclas cercanas (M / N / B)
		input_x = float(Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_LEFT))
		acelerar = Input.is_key_pressed(KEY_UP)
		frenar = Input.is_key_pressed(KEY_DOWN)
		tecla_derrape = (
			Input.is_key_pressed(KEY_KP_0) 
			or Input.is_key_pressed(KEY_0) 
			or Input.is_key_pressed(KEY_M)
		)
		tecla_nitro = (
			Input.is_key_pressed(KEY_KP_1) 
			or Input.is_key_pressed(KEY_1) 
			or Input.is_key_pressed(KEY_N)
			or Input.is_key_pressed(KEY_ENTER)
			or Input.is_key_pressed(KEY_KP_ENTER)
		)
	else:
		# Jugador 1: WASD + Shift + Espacio + E
		if ConfigJuego.dos_jugadores:
			# Separar flechas de WASD en modo 2J
			input_x = float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A))
			acelerar = Input.is_key_pressed(KEY_W)
			frenar = Input.is_key_pressed(KEY_S)
			tecla_derrape = Input.is_key_pressed(KEY_SPACE)
			tecla_nitro = Input.is_key_pressed(KEY_SHIFT)
		else:
			# Modo 1J: actions normales
			input_x = Input.get_axis("move_left", "move_right")
			acelerar = Input.is_action_pressed("move_up")
			frenar = Input.is_action_pressed("move_down")
			tecla_derrape = Input.is_action_pressed("derrapar") if InputMap.has_action("derrapar") else Input.is_key_pressed(KEY_SPACE)
			tecla_nitro = Input.is_action_pressed("correr") or Input.is_key_pressed(KEY_SHIFT)
	
	quiere_nitro = tecla_nitro
	corre = tecla_nitro and nitro_ok
	var speed_max: float = (speed_correr if corre else speed_caminar) * multiplicador * multiplicador_rebufo * multiplicador_persecucion
	
	# Control de estado de derrape activo (Mecánica de rally arcade / Freno de mano)
	var puede_derrapar := rapidez_actual >= velocidad_min_derrape and is_on_floor()
	var freno_mano_nuevo := tecla_derrape and not _derrape_prev_tecla
	_derrape_prev_tecla = tecla_derrape
	var derrape_previo := esta_derrapando
	# Se activa derrape / freno de mano si se pulsa espacio y hay velocidad suficiente (en recta o en curva)
	if tecla_derrape and puede_derrapar:
		freno_mano_activo = true
	elif not tecla_derrape:
		freno_mano_activo = false
	
	# ---- DERRAPE REALISTA ----
	# Geometría del carro (medida del modelo): reparto de pesos entre ejes y radio de giro² (por unidad de masa)
	var dist_cg_tras := distancia_ejes * reparto_peso_delantero # b: del centro de gravedad al eje trasero
	var dist_cg_del := distancia_ejes - dist_cg_tras            # a: del centro de gravedad al eje delantero
	var peso_del := dist_cg_tras / distancia_ejes               # fracción del peso sobre el eje delantero
	var peso_tras := 1.0 - peso_del
	var inercia_yaw := maxf(dist_cg_del * dist_cg_tras, 0.5)
	
	# Agarre del eje trasero: el freno de mano bloquea las ruedas traseras (cae rápido) y al soltar
	# se recupera de forma PROGRESIVA (así el derrape no se corta de golpe al soltar espacio)
	var agarre_min := clampf(agarre_derrape / maxf(agarre_lateral, 0.01), 0.02, 1.0)
	if freno_mano_activo:
		agarre_trasero = move_toward(agarre_trasero, agarre_min, 14.0 * delta)
	else:
		var tasa_recuperacion := (1.0 / maxf(tiempo_recuperacion_agarre, 0.05)) * (1.0 + 2.0 * (1.0 - clampf(rapidez_actual / 8.0, 0.0, 1.0)))
		agarre_trasero = move_toward(agarre_trasero, 1.0, tasa_recuperacion * delta)
	# 0 = conducción normal · 1 = derrape completo (todo se mezcla con este valor, sin saltos bruscos)
	var derrape_f := clampf((1.0 - agarre_trasero) / maxf(1.0 - agarre_min, 0.01), 0.0, 1.0)
	# "Derrapando" = el eje trasero sigue suelto (aunque ya se haya soltado la tecla)
	esta_derrapando = freno_mano_activo or derrape_f > 0.12
	
	# Salida del derrape con empuje de tracción si el jugador sigue acelerando
	if derrape_previo and not esta_derrapando and acelerar and rapidez_actual > 8.0 and _slip_max_derrape > deg_to_rad(10.0) and derrape_t > 0.5:
		rapidez_actual = minf(rapidez_actual * impulso_salida_derrape, speed_max)
	if derrape_previo and not esta_derrapando:
		derrape_t = 0.0
		_slip_max_derrape = 0.0
	if esta_derrapando:
		derrape_t += delta
	
	# 1. INTERPOLACIÓN ASIMÉTRICA DEL VOLANTE (Entrada progresiva y retorno ágil para teclado)
	var tasa_volante := suavizado_volante_entrada
	# Si se suelta la tecla o se contravolantea hacia el lado opuesto, regresa con mayor agilidad
	if absf(input_x) < 0.01 or (signf(input_x) != signf(volante_actual) and absf(volante_actual) > 0.05):
		tasa_volante = suavizado_volante_retorno
	volante_actual = lerpf(volante_actual, input_x, clampf(tasa_volante * delta, 0.0, 1.0))
	
	# Curva de respuesta progresiva: toques suaves dan microajustes; mantener presionado da giro completo
	var volante_curva := signf(volante_actual) * pow(absf(volante_actual), 1.25)
	
	# Atenuación de sensibilidad dependiente de velocidad (speed-sensitive steering):
	# A alta velocidad (90-120 km/h) modera la sensibilidad para evitar derrapes bruscos o choques en teclado.
	# Si se está derrapando activamente, se libera para permitir contravolantear y controlar la cruzada.
	var factor_alta_vel := 1.0
	if derrape_f < 1.0:
		var t_vel = clampf((absf(rapidez_actual) - 8.0) / maxf(speed_correr - 8.0, 1.0), 0.0, 1.0)
		factor_alta_vel = lerpf(1.0, factor_atenuacion_alta_vel, t_vel)
		# En derrape se libera la atenuación (mezcla suave) para poder contravolantear
		factor_alta_vel = lerpf(factor_alta_vel, 1.0, derrape_f)
	
	# 2. INTERPOLACIÓN DEL ÁNGULO DE LAS RUEDAS DELANTERAS (lerpf)
	# Nota: Se invierte el signo (-volante_curva) porque el modelo 3D hijo está rotado 180° en Y;
	# así, girar a la derecha apunta las ruedas a la derecha y a la izquierda hacia la izquierda.
	var angulo_obj = -volante_curva * max_angulo_ruedas * factor_alta_vel
	# Durante el derrape las ruedas delanteras apuntan hacia donde se mueve el eje delantero (contravolante real)
	if derrape_f > 0.0 and absf(rapidez_actual) > 2.0:
		var lat_delantero := comp_lateral_actual - dist_cg_del * giro_angular_actual
		var angulo_fisico := atan2(lat_delantero, maxf(absf(rapidez_actual), 3.0))
		angulo_obj = clampf(lerpf(angulo_obj, -angulo_fisico, 0.7 * derrape_f), -max_angulo_ruedas, max_angulo_ruedas)
	angulo_ruedas_actual = lerpf(angulo_ruedas_actual, angulo_obj, clampf(suavizado_volante_retorno * delta, 0.0, 1.0))
	
	# 3. ACELERACIÓN, FRENADO Y MARCHA ATRÁS (Con freno de mano funcional en recta y curva)
	var tasa_acel = (speed_max / maxf(tiempo_arranque, 0.05)) * (1.35 if (en_rebufo or impulso_rebase > 0.0) else 1.0) * multiplicador_persecucion
	if esta_derrapando and is_on_floor():
		# Freno de mano: ya NO frena en seco. En derrape el carro conserva su impulso y la rapidez la resuelve la sección 6 (momentum + fricción de los neumáticos)
		pass
		# (antes aquí se frenaba a speed_max/1.1 por segundo ≈ 2.3 g: por eso el derrape "frenaba mucho")
	elif acelerar or corre:
		rapidez_actual = move_toward(rapidez_actual, speed_max, tasa_acel * delta)
	elif frenar:
		if rapidez_actual > 0.5:
			# Frenada normal hacia 0
			rapidez_actual = move_toward(rapidez_actual, 0.0, (speed_max / 0.75) * delta)
		else:
			# Reversa controlada
			rapidez_actual = move_toward(rapidez_actual, -speed_max * 0.35, (speed_max / 1.8) * delta)
	else:
		# Desaceleración natural por rozamiento
		rapidez_actual = move_toward(rapidez_actual, 0.0, (speed_max / 3.5) * delta)
	
	# 4. INTERPOLACIÓN DEL GIRO / ROTACIÓN DEL VEHÍCULO CON CONTROL DE ÁNGULO EN DERRAPE
	# El giro es proporcional a la velocidad (un carro no gira quieto en su propio eje)
	var factor_velocidad_giro = clampf(absf(rapidez_actual) / maxf(speed_caminar * 0.25, 1.0), 0.15, 1.0)
	var signo_direccion = -1.0 if rapidez_actual < -0.1 else 1.0
	
	# Control de derrape: limita el ángulo de deslizamiento para que el carro no trompee ni se descontrole
	var max_slip_rad := deg_to_rad(max_angulo_derrape_deg)
	var factor_limite_derrape := 1.0
	if esta_derrapando:
		var vel_h_norm = Vector3(velocity.x, 0.0, velocity.z)
		if vel_h_norm.length_squared() > 4.0:
			var dir_fwd = -transform.basis.z
			dir_fwd.y = 0.0
			dir_fwd = dir_fwd.normalized()
			var dir_mov = vel_h_norm.normalized()
			var slip_actual = -dir_fwd.signed_angle_to(dir_mov, Vector3.UP) # + = el carro se mueve hacia su derecha
			angulo_deslizamiento = slip_actual
			var sentido_giro = -signf(volante_curva)
			# Si el volante intenta sobrevirar más allá del límite, amortiguar progresivamente el giro
			if signf(slip_actual) == sentido_giro:
				var margen = clampf(1.0 - (absf(slip_actual) / max_slip_rad), 0.0, 1.0)
				factor_limite_derrape = pow(margen, 0.6)
	
	var mult_giro = lerpf(1.0, ganancia_giro_derrape * factor_limite_derrape, derrape_f)
	var factor_alta = factor_alta_vel # ya viene mezclado con el derrape (se libera para poder contravolantear)
	var giro_objetivo = -volante_curva * velocidad_giro * factor_velocidad_giro * factor_alta * signo_direccion * mult_giro
	var inercia_giro := lerpf(suavizado_inercia_giro, inercia_giro_derrape, derrape_f)
	giro_angular_actual = lerpf(giro_angular_actual, giro_objetivo, clampf(inercia_giro * delta, 0.0, 1.0))
	
	# Latigazo de entrada: al meter el freno de mano girando, el eje trasero se suelta y el carro rota de golpe hacia la curva
	if freno_mano_nuevo and puede_derrapar and absf(volante_actual) > 0.15:
		giro_angular_actual += -signf(volante_actual) * impulso_giro_entrada * clampf(rapidez_actual / 15.0, 0.3, 1.0)
	
	# Par de autoalineación del eje trasero (modelo de bicicleta): las ruedas traseras se resisten a deslizar de lado y,
	# al recuperar agarre, devuelven la cola a la trayectoria. Depende de la distancia entre ejes y del reparto de pesos del modelo.
	# Al frenar/soltar el acelerador el peso se va adelante y el eje trasero pierde agarre (transferencia de peso).
	if derrape_f > 0.0:
		var carga_trasera := clampf(1.0 + minf(_ax_filtrada, 0.0) * altura_cg / (9.81 * distancia_ejes * peso_tras), 0.7, 1.0)
		var kr := peso_tras * agarre_lateral * agarre_trasero * carga_trasera
		var v_lat_trasero := comp_lateral_actual + dist_cg_tras * giro_angular_actual # velocidad lateral del eje trasero (+ = a la derecha)
		var par := (dist_cg_tras / inercia_yaw) * (-kr * v_lat_trasero) * autoalineo_trasero * derrape_f
		giro_angular_actual += clampf(par, -40.0, 40.0) * delta
	if absf(rapidez_actual) < 0.05:
		giro_angular_actual = 0.0
	rotate_y((giro_angular_actual + _yaw_choque) * delta)
	
	# 5. ADAPTACIÓN SUAVE A LA INCLINACIÓN DEL SUELO Y PEGADO A LA PENDIENTE
	var space_state := get_world_3d().direct_space_state
	var sobre_pista := false
	var normal_piso := Vector3.UP
	var dist_piso := 999.0
	if space_state:
		var origen_rayo := global_position + Vector3.UP * 0.6
		var destino_rayo := global_position + Vector3.DOWN * 4.5
		var query := PhysicsRayQueryParameters3D.create(origen_rayo, destino_rayo, 1) # capa 1 = pista
		var hit := space_state.intersect_ray(query)
		if hit:
			sobre_pista = true
			normal_piso = hit.normal
			dist_piso = maxf(0.0, origen_rayo.y - hit.position.y - 0.6)
	
	if is_on_floor():
		var nf := get_floor_normal()
		if nf.y > 0.3:
			normal_piso = nf
			dist_piso = 0.0
			sobre_pista = true

	var up_actual = transform.basis.y
	var up_suave = up_actual.lerp(normal_piso if sobre_pista and dist_piso < 2.5 else Vector3.UP, clampf(12.0 * delta, 0.0, 1.0)).normalized()
	var adelante_vector = -transform.basis.z
	adelante_vector = (adelante_vector - up_suave * adelante_vector.dot(up_suave)).normalized()
	if adelante_vector.length_squared() > 0.001:
		var lateral = adelante_vector.cross(up_suave).normalized() # derecha del carro (base sin espejo)
		transform.basis = Basis(lateral, up_suave, -adelante_vector).orthonormalized()
	
	# 6. VELOCIDAD Y AGARRE LATERAL / DERRAPE
	# Descomponemos la velocidad sobre el plano horizontal de la pista en componentes frontal y lateral
	var v_fwd = -transform.basis.z
	v_fwd = (v_fwd - up_suave * v_fwd.dot(up_suave)).normalized()
	var v_lat = transform.basis.x
	v_lat = (v_lat - up_suave * v_lat.dot(up_suave)).normalized()
	
	var vel_plano = Vector3(velocity.x, 0.0, velocity.z)
	var comp_fwd = vel_plano.dot(v_fwd)
	var comp_lat = vel_plano.dot(v_lat)
	
	# DERRAPE REALISTA (momentum): el carro conserva su impulso. La fricción lateral de cada eje GIRA el vector velocidad
	# hacia donde apunta el carro: el eje delantero conserva el agarre y el trasero lo ha perdido (agarre_trasero).
	# La velocidad que se pierde es la fricción real al deslizar de lado: μ·g·sen(ángulo de deslizamiento).
	var recto := absf(volante_actual) < 0.12
	if esta_derrapando:
		var v_mag_antes := Vector2(comp_fwd, comp_lat).length()
		var k_lateral := peso_del * agarre_lateral + peso_tras * agarre_lateral * agarre_trasero
		comp_lat = lerpf(comp_lat, 0.0, 1.0 - exp(-k_lateral * delta))
		# La fricción lateral gira la velocidad (no la destruye): se conserva el módulo y la pérdida se aplica explícita
		var v_mag_desp := Vector2(comp_fwd, comp_lat).length()
		if v_mag_desp > 0.01:
			comp_fwd *= v_mag_antes / v_mag_desp
			comp_lat *= v_mag_antes / v_mag_desp
		var perdida: float = friccion_derrape * 9.81 * (absf(comp_lat) / maxf(v_mag_antes, 1.0)) * delta
		var v_mag := Vector2(comp_fwd, comp_lat).length()
		if v_mag > 0.1:
			comp_fwd *= maxf(v_mag - perdida, 0.0) / v_mag
			comp_lat *= maxf(v_mag - perdida, 0.0) / v_mag
	
	if esta_derrapando:
		if freno_mano_activo and recto:
			# Freno de mano sin girar: ruedas traseras bloqueadas, frena de forma moderada (freno_mano_recta) y sin trompo
			# (la fricción lateral de este caso ya se aplicó arriba: así, si queda deslizamiento previo, no se corta de golpe)
			comp_fwd = move_toward(comp_fwd, 0.0, freno_mano_recta * delta)
		else:
			# Derrape con impulso: el deslizamiento sale del ángulo real entre el carro y su trayectoria, ya no se "fabrica" con un número fijo
			# Longitudinal: el acelerador empuja con tracción reducida (el carro desliza); soltarlo casi no frena (rozamiento_en_derrape)
			if acelerar or corre:
				comp_fwd = move_toward(comp_fwd, speed_max, tasa_acel * lerpf(1.0, traccion_en_derrape, derrape_f) * delta)
			elif frenar:
				comp_fwd = move_toward(comp_fwd, 0.0, (speed_max / 0.75) * delta)
			else:
				comp_fwd = move_toward(comp_fwd, 0.0, (speed_max / lerpf(3.5, maxf(rozamiento_en_derrape, 3.5), derrape_f)) * delta)
	else:
		# Conducción normal con agarre total
		comp_lat = lerpf(comp_lat, 0.0, clampf(agarre_lateral * delta, 0.0, 1.0))
		comp_fwd = lerpf(comp_fwd, rapidez_actual, clampf(agarre_lateral * delta, 0.0, 1.0))
	
	if esta_derrapando:
		# El módulo de la velocidad nunca supera la rapidez máxima y la rapidez "recordada" sigue al impulso real
		var v_final := Vector2(comp_fwd, comp_lat).length()
		if v_final > speed_max and v_final > 0.01:
			comp_fwd *= speed_max / v_final
			comp_lat *= speed_max / v_final
		rapidez_actual = comp_fwd
	# Aceleración longitudinal filtrada (para la transferencia de peso al frenar)
	_ax_filtrada = lerpf(_ax_filtrada, clampf((comp_fwd - _comp_fwd_prev) / maxf(delta, 0.0001), -15.0, 15.0), clampf(10.0 * delta, 0.0, 1.0))
	_comp_fwd_prev = comp_fwd
	comp_lateral_actual = comp_lat
	var slip_real := absf(atan2(comp_lat, maxf(absf(comp_fwd), 0.1)))
	if esta_derrapando:
		_slip_max_derrape = maxf(_slip_max_derrape, slip_real)
	# Intensidad (0-1) = ángulo de deslizamiento real; con el freno de mano recto las ruedas bloqueadas chillan aunque no haya ángulo
	intensidad_derrape = clampf(slip_real / deg_to_rad(22.0), 0.0, 1.0)
	if freno_mano_activo and recto and absf(rapidez_actual) > 2.0:
		intensidad_derrape = maxf(intensidad_derrape, 0.9)
	
	var nueva_vel: Vector3 = v_fwd * comp_fwd + v_lat * comp_lat
	avance.x = nueva_vel.x
	avance.z = nueva_vel.z
	velocity.x = nueva_vel.x + empuje.x + _empuje_choque_temporal.x + _velocidad_derrape_choque.x
	velocity.z = nueva_vel.z + empuje.z + _empuje_choque_temporal.z + _velocidad_derrape_choque.z
	
	# Pegado firme al suelo: en pendientes, bajadas y crestas el carro sigue la superficie y no "flota"
	if sobre_pista and dist_piso < 2.5 and normal_piso.y > 0.25:
		var vel_y_pendiente = -(normal_piso.x * velocity.x + normal_piso.z * velocity.z) / normal_piso.y
		if is_on_floor():
			velocity.y = vel_y_pendiente
		else:
			# Si está cerca del piso pero perdiendo contacto en bajada, lo succiona a la pista
			velocity.y = minf(velocity.y, vel_y_pendiente) - (dist_piso * 8.0)
	elif is_on_floor():
		velocity.y = nueva_vel.y
	# 7. ANIMACIÓN E INTERPOLACIÓN DE LAS 4 LLANTAS SEPARADAS
	if radio_rueda > 0.01:
		rotacion_rodaje -= (rapidez_actual / radio_rueda) * delta
	
	if rueda_del_izq:
		rueda_del_izq.rotation = Vector3(rotacion_rodaje, angulo_ruedas_actual, 0.0)
	if rueda_del_der:
		rueda_del_der.rotation = Vector3(rotacion_rodaje, angulo_ruedas_actual, 0.0)
	if rueda_tras_izq:
		rueda_tras_izq.rotation = Vector3(rotacion_rodaje, 0.0, 0.0)
	if rueda_tras_der:
		rueda_tras_der.rotation = Vector3(rotacion_rodaje, 0.0, 0.0)
	
	# 8. INTERPOLACIÓN DEL BALANCEO DE CARROCERÍA (Suspensión activa con lerpf)
	if modelo_nodo:
		# Roll: inclinación lateral centrífuga en curvas y derrapes
		var factor_roll = lerpf(1.0, 1.35, derrape_f)
		var roll_obj = clampf(-volante_curva * (rapidez_actual / speed_caminar) * 0.05 * factor_roll, -0.09, 0.09)
		roll_chasis = lerpf(roll_chasis, roll_obj, clampf(suavizado_suspension * delta, 0.0, 1.0))
		
		# Pitch: cabeceo al acelerar (squat), frenar (dive) o freno de mano
		var pitch_obj = 0.0
		if acelerar:
			pitch_obj = -0.03 if not corre else -0.05
		elif (frenar or (tecla_derrape and absf(volante_actual) < 0.2)) and absf(rapidez_actual) > 1.0:
			pitch_obj = 0.04
		pitch_chasis = lerpf(pitch_chasis, pitch_obj, clampf(suavizado_suspension * delta, 0.0, 1.0))
		
		# Giro extra de la carrocería (solo visual) para que el ángulo del derrape se note: la cola se ve salir más que en la física
		var yaw_visual_obj := clampf(angulo_deslizamiento * exageracion_visual_derrape * derrape_f, -0.35, 0.35)
		yaw_visual_actual = lerpf(yaw_visual_actual, yaw_visual_obj, clampf(8.0 * delta, 0.0, 1.0))
		modelo_nodo.rotation = Vector3(pitch_chasis + _pitch_choque, PI + yaw_visual_actual, roll_chasis + _roll_choque)
	
	# Ejecutar movimiento físico
	var velocidad_previa_impacto: Vector3 = velocity
	move_and_slide()
	
	# Empuje físico dinámico a obstáculos (conos RigidBody3D)
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		var collider := col.get_collider()
		RESPUESTA_IMPACTO.procesar(self, col, velocidad_previa_impacto)
		if collider is RigidBody3D:
			if collider.has_method("al_chocar"):
				var normal_contacto: Vector3 = col.get_normal()
				var normal_plana := Vector3(normal_contacto.x, 0.0, normal_contacto.z).normalized()
				var velocidad_cierre := maxf(0.0, -(velocidad_previa_impacto - col.get_collider_velocity()).dot(normal_plana))
				collider.al_chocar(self, col.get_position(), normal_contacto, velocidad_cierre)
			else:
				var dir_empuje := -col.get_normal()
				var fuerza := maxf(velocity.length(), 10.0) * 3.5
				collider.apply_central_impulse(dir_empuje * fuerza + Vector3(0, 3.5, 0))
	if not _takedown_activo and _impacto_t <= 0.0 and sobre_pista and dist_piso < 2.5:
		apply_floor_snap()
		if is_on_floor() and velocity.y > 0.0 and normal_piso.y > 0.3:
			velocity.y = minf(velocity.y, 0.0)
	if not _takedown_activo and _impacto_t <= 0.0 and is_on_floor() and get_slide_collision_count() == 0 and _stun_timer <= 0.0:
		_ultima_posicion_segura = global_position
		_ultima_rotacion_segura = rotation
	var antes = estado
	estado = elegir_estado()
	kmh = VELOCIDAD_KMH[estado]
	if estado != antes:
		print("estado ", Estado.keys()[estado], " · rapidez máxima ", kmh, " km/h = ", snappedf(kmh / 3.6, 0.01), " m/s")
		animar()
	
	# 9. CONTROL DIRECTO DEL SONIDO DE DERRAPE (Derrape_Rally.mp3 en el momento exacto)
	if sonido_derrape and sonido_derrape.stream:
		var en_freno_mano = freno_mano_activo and absf(rapidez_actual) > 1.2
		var en_derrape_curva = esta_derrapando and (absf(comp_lateral_actual) > 0.9 or intensidad_derrape > 0.12) # sigue sonando mientras la cola desliza, aunque ya se haya soltado espacio
		var debe_sonar = is_on_floor() and absf(rapidez_actual) > 1.2 and (en_freno_mano or en_derrape_curva)
		
		if debe_sonar:
			if not sonido_derrape.playing:
				sonido_derrape.play()
			if sonido_derrape.volume_db < -25.0:
				sonido_derrape.volume_db = -10.0 # Ataque sonoro instantáneo en el momento justo
			
			var factor_vel = clampf(absf(rapidez_actual) / 22.0, 0.3, 1.0)
			var fuerza = clampf(0.4 + intensidad_derrape * 0.6, 0.4, 1.0) # más ángulo de deslizamiento = más chillido
			var boost_mano = 3.0 if en_freno_mano else 0.0
			var target_vol = lerpf(-8.0, 3.5, factor_vel * fuerza) + boost_mano
			sonido_derrape.volume_db = lerpf(sonido_derrape.volume_db, target_vol, clampf(delta * 18.0, 0.0, 1.0))
			sonido_derrape.pitch_scale = lerpf(0.94, 1.14, factor_vel) + intensidad_derrape * 0.04
		else:
			sonido_derrape.volume_db = move_toward(sonido_derrape.volume_db, -80.0, 90.0 * delta) # cola de sonido: se apaga en ~0.5 s, no corta de golpe
			if sonido_derrape.volume_db < -50.0 and sonido_derrape.playing:
				sonido_derrape.stop()
	
	_prueba()

@export var duracion_mejora := 8.0 # s que dura el extra de velocidad de cada esfera verde (el alerón se desvanece con él)
var mejoras: Array = [] # km/h de cada esfera verde recogida (la última se pierde al reaparecer)
var piezas: Array = [] # alerones visibles, uno por mejora
var mejoras_t: Array = [] # segundos que le quedan a cada mejora
var mejoras_ap: Array = [] # m/s que cada mejora está sumando ahora mismo (baja poco a poco hasta 0)
var mats_aleron: Array = [] # materiales de cada alerón (para desvanecerlos)

# La mejora se va gastando: el extra de velocidad baja linealmente y el alerón se desvanece
# encogiéndose y parpadeando en los últimos segundos hasta desaparecer.
func _actualizar_mejoras(delta: float) -> void:
	var i := mejoras_t.size() - 1
	while i >= 0:
		mejoras_t[i] -= delta
		var f := clampf(mejoras_t[i] / duracion_mejora, 0.0, 1.0)
		var objetivo: float = float(mejoras[i]) / 3.6 * f
		var d: float = objetivo - float(mejoras_ap[i])
		speed_caminar += d
		speed_correr += d
		mejoras_ap[i] = objetivo
		
		# Feedback visual inconfundible del alerón
		var pieza = piezas[i]
		if is_instance_valid(pieza):
			# En los últimos 2.5s parpadea avisando que se apaga
			if mejoras_t[i] < 2.5:
				var parpadeo := sin(Time.get_ticks_msec() * 0.025) > 0.0
				pieza.visible = parpadeo
			else:
				pieza.visible = true
			# Encogimiento suave progresivo para que se vea cómo se desvanece
			var escala := clampf(f * 1.25, 0.05, 1.0)
			pieza.scale = Vector3(escala, escala, escala)
			
		for mat in mats_aleron[i]:
			if mat is StandardMaterial3D:
				var c: Color = mat.albedo_color
				c.a = f
				mat.albedo_color = c
				mat.emission = Color(0.0, 1.0, 0.25) * f
				mat.emission_energy_multiplier = 2.5 * f
				
		if mejoras_t[i] <= 0.0:
			var pieza_fin = piezas[i]
			if is_instance_valid(pieza_fin):
				pieza_fin.queue_free()
			mejoras.remove_at(i)
			piezas.remove_at(i)
			mejoras_t.remove_at(i)
			mejoras_ap.remove_at(i)
			mats_aleron.remove_at(i)
			print("[mejora] el alerón se desvaneció: base ", snappedf(speed_caminar * 3.6, 0.1), " km/h")
		i -= 1

# Esfera verde (Documento de concepto, mecánica 1): +15 km/h de velocidad máxima y una pieza visible (alerón)
func aplicar_mejora(kmh_extra: float) -> void:
	mejoras.append(kmh_extra)
	mejoras_t.append(duracion_mejora)
	mejoras_ap.append(kmh_extra / 3.6)
	speed_caminar += kmh_extra / 3.6
	speed_correr += kmh_extra / 3.6
	
	# Construir alerón deportivo estilizado (soporte + alerón)
	var contenedor := Node3D.new()
	contenedor.name = "Aleron_%d" % piezas.size()
	
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.0, 1.0, 0.25) # Verde Neón Esmeralda Puro
	mat.emission_enabled = true
	mat.emission = Color(0.0, 1.0, 0.25)
	mat.emission_energy_multiplier = 2.5
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	
	# Ala principal
	var ala := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.5, 0.06, 0.45)
	ala.mesh = bm
	ala.material_override = mat
	ala.position = Vector3(0.0, 0.22, 0.0)
	contenedor.add_child(ala)
	
	# Soportes laterales
	var mat_soporte := StandardMaterial3D.new()
	mat_soporte.albedo_color = Color(0.1, 0.12, 0.14)
	mat_soporte.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for lado in [-0.5, 0.5]:
		var soporte := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.06, 0.24, 0.12)
		soporte.mesh = sm
		soporte.material_override = mat_soporte
		soporte.position = Vector3(lado, 0.11, 0.0)
		contenedor.add_child(soporte)
		
	# Aletas laterales verticales
	for lado in [-0.75, 0.75]:
		var aleta := MeshInstance3D.new()
		var am := BoxMesh.new()
		am.size = Vector3(0.04, 0.15, 0.5)
		aleta.mesh = am
		aleta.material_override = mat
		aleta.position = Vector3(lado, 0.25, 0.0)
		contenedor.add_child(aleta)
	
	add_child(contenedor)
	# Posicionado sobre el maletero trasero
	contenedor.position = Vector3(0.0, 1.05 + 0.15 * piezas.size(), 1.65)
	piezas.append(contenedor)
	mats_aleron.append([mat, mat_soporte])
	
	# Destello blanco de 0.3s (Documento de concepto: "destello blanco de 0.3s en la pieza recién instalada")
	var destello := StandardMaterial3D.new()
	destello.albedo_color = Color(1.0, 1.0, 1.0)
	destello.emission_enabled = true
	destello.emission = Color(1.0, 1.0, 1.0)
	destello.emission_energy_multiplier = 4.0
	ala.material_override = destello
	var tw := create_tween()
	tw.tween_interval(0.3)
	tw.tween_callback(func(): if is_instance_valid(ala): ala.material_override = mat)
	
	# Efecto de sonido al recoger la esfera de mejora (Chime arcade suave y limpio)
	var snd := AudioStreamPlayer.new()
	var s_path := "res://Sonidos_Carros/CarroRally_Personaje/mejora_pickup.wav"
	if ResourceLoader.exists(s_path):
		snd.stream = load(s_path)
		snd.pitch_scale = 1.0
		snd.volume_db = -12.0
		add_child(snd)
		snd.play()
		snd.finished.connect(snd.queue_free)
	
	print("[mejora] esfera verde recogida -> velocidad máxima base ", snappedf(speed_caminar * 3.6, 0.1), " km/h")

# Reaparición (mecánica 5): pierde la última pieza obtenida
func quitar_ultima_mejora() -> void:
	if mejoras.is_empty():
		return
	mejoras.pop_back()
	mejoras_t.pop_back()
	mats_aleron.pop_back()
	var ap_ms: float = mejoras_ap.pop_back() # lo que ese alerón sumaba en este momento
	speed_caminar -= ap_ms
	speed_correr -= ap_ms
	var pieza = piezas.pop_back()
	if is_instance_valid(pieza):
		pieza.queue_free()
	print("[mejora] pierde la última pieza: base ", snappedf(speed_caminar * 3.6, 0.1), " km/h")

func elegir_estado():
	var rapidez = Vector2(velocity.x, velocity.z).length()
	if rapidez < 0.1:
		return Estado.QUIETO
	if rapidez > speed_caminar + 0.1:
		return Estado.NITRO
	return Estado.ANDANDO

func animar():
	if accion != "":
		_reproducir(accion)
		return
	match estado:
		Estado.QUIETO:
			_reproducir("idle")
		Estado.ANDANDO:
			_reproducir("walk")
		Estado.NITRO:
			_reproducir("sprint")

func _reproducir(nombre):
	if anim and anim.has_animation(nombre):
		anim.play(nombre)

# ================================================================
# SISTEMA DE PODERES EN FILA (MAX 3 SLOTS TIPO BLUR / MARIO KART)
# ================================================================

func puede_recoger_poder() -> bool:
	return poderes_cola.size() < MAX_PODERES

func recoger_poder(tipo: String) -> bool:
	if poderes_cola.size() >= MAX_PODERES:
		return false
	if tipo != "cohete" and tipo != "aleron" and tipo != "turbo":
		return false
	poderes_cola.append(tipo)
	_sincronizar_cohetes()
	if tipo == "cohete":
		_sonido_equipado()
	else:
		_sonido_pickup_poder()
	print("[poder] recogido '%s' -> cola (%d/3): %s" % [tipo, poderes_cola.size(), str(poderes_cola)])
	return true

func rotar_poderes() -> void:
	if poderes_cola.size() < 2:
		return
	var primero: String = poderes_cola.pop_front()
	poderes_cola.push_back(primero)

func _sincronizar_cohetes() -> void:
	var cuenta := 0
	for p in poderes_cola:
		if p == "cohete":
			cuenta += 1
	cohetes_cargados = cuenta
	if cohetes_cargados > 0:
		_montar_cohete_visual()
	else:
		_desmontar_cohete_visual()

## Compatibilidad con llamadas directas existentes.
func recoger_cohete() -> void:
	recoger_poder("cohete")

func activar_turbo_esfera() -> void:
	var n := get_node_or_null("Nitro")
	if n and n.has_method("recargar_nitro"):
		n.recargar_nitro(1.0)
	var mult_impulso: float = multiplicador * multiplicador_rebufo * multiplicador_persecucion
	var tope_turbo: float = speed_correr * mult_impulso
	rapidez_actual = maxf(rapidez_actual + 4.5, minf(tope_turbo, maxf(rapidez_actual, speed_caminar * 1.15)))
	velocity += (-global_transform.basis.z) * 5.0
	_sonido_pickup_poder()

func _sonido_pickup_poder() -> void:
	var snd_path := "res://Sonidos_Carros/CarroRally_Personaje/mejora_pickup.wav"
	if not ResourceLoader.exists(snd_path):
		return
	var snd := AudioStreamPlayer.new()
	snd.stream = load(snd_path)
	snd.volume_db = -6.0
	add_child(snd)
	snd.play()
	snd.finished.connect(snd.queue_free)

## Llamado por _physics_process cada frame; gestiona usar/rotar poderes de la cola.
func _actualizar_cohete(_delta: float) -> void:
	var usar_ok := false
	var rotar_ok := false
	if jugador_id == 2:
		usar_ok = (
			Input.is_key_pressed(KEY_KP_2)
			or Input.is_key_pressed(KEY_2)
			or Input.is_key_pressed(KEY_B)
			or Input.is_key_pressed(KEY_COMMA)
		)
		if usar_ok and not _cohete_tecla_previa:
			_cohete_tecla_previa = true
			usar_poder_actual()
		elif not usar_ok:
			_cohete_tecla_previa = false

		rotar_ok = Input.is_key_pressed(KEY_C) or Input.is_key_pressed(KEY_KP_3)
	else:
		if Input.is_action_just_pressed("disparar_cohete"):
			usar_poder_actual()
		rotar_ok = Input.is_key_pressed(KEY_Q)

	if rotar_ok and not _rotar_poder_tecla_previa:
		_rotar_poder_tecla_previa = true
		rotar_poderes()
	elif not rotar_ok:
		_rotar_poder_tecla_previa = false

func usar_poder_actual() -> void:
	if poderes_cola.is_empty():
		return
	var tipo: String = poderes_cola.pop_front()
	_sincronizar_cohetes()
	match tipo:
		"cohete":
			_lanzar_proyectil_cohete()
		"aleron":
			aplicar_mejora(15.0)
		"turbo":
			activar_turbo_esfera()
	print("[poder] activado '%s' -> restantes: %s" % [tipo, str(poderes_cola)])

func _lanzar_proyectil_cohete() -> void:
	# Crear proyectil en la posición frontal del carro (dentro de la escena actual)
	var contenedor: Node = get_tree().current_scene if get_tree().current_scene else get_tree().root
	var p = COHETE_SCN.instantiate()
	p.inicializar(self)
	contenedor.add_child(p)

	# Posicionar en el morro/techo, apuntando hacia adelante del carro
	p.global_transform = global_transform
	p.global_position = global_position + (-global_transform.basis.z * 2.2) + Vector3(0, 0.9, 0)

	# Sonido de disparo (en el mundo para que tenga atenuación espacial)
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

	print("[cohete] ¡DISPARADO! restantes en cola: ", cohetes_cargados)

## Llamado por proyectil_cohete cuando impacta a este jugador.
func recibir_impacto() -> void:
	_impacto_t = _impacto_dura
	# Detener carro bruscamente
	rapidez_actual = minf(rapidez_actual * 0.15, 3.0)
	velocity = velocity * 0.1
	velocity.y = 5.0
	floor_snap_length = 0.0
	# Trompo del modelo
	_animar_trompo_impacto()
	# Partículas de daño
	_generar_particulas_danio()
	# Sonido de impacto
	_sonido_impacto_jugador()
	print("[cohete] ¡Jugador ", jugador_id, " impactado! Trompo ", _impacto_dura, "s")

## Empuje corto reservado para contactos físicos; no modifica la lógica de conducción.
func agregar_impulso_choque(impulso: Vector3) -> void:
	_empuje_choque_temporal += impulso

## Pérdida de velocidad aplicada solo al comienzo de un impacto.
func aplicar_perdida_choque(perdida_ms: float) -> void:
	rapidez_actual = move_toward(rapidez_actual, 0.0, maxf(perdida_ms, 0.0))

## Marca al jugador como golpeado recientemente por otro jugador (habilita Takedowns en 2J).
func marcar_golpe_jugador() -> void:
	_ultimo_golpe_jugador_timer = 2.6

func marcar_golpe_rival() -> void:
	_ultimo_golpe_rival_timer = 2.6

func fue_golpeado_por_jugador() -> bool:
	return _ultimo_golpe_jugador_timer > 0.0

func fue_golpeado_por_rival() -> bool:
	return _ultimo_golpe_rival_timer > 0.0

## Empuje sostenido puerta con puerta entre jugadores o contra rivales.
func recibir_empuje_continuo(impulso_frame: Vector3, torque_yaw: float, de_jugador: bool = false) -> void:
	var horiz := Vector3(impulso_frame.x, 0.0, impulso_frame.z)
	_velocidad_derrape_choque += horiz * 0.90
	if _velocidad_derrape_choque.length() > 8.0:
		_velocidad_derrape_choque = _velocidad_derrape_choque.normalized() * 8.0
	_empuje_choque_temporal += horiz * 0.35
	_yaw_choque = clampf(_yaw_choque + torque_yaw * 0.04, -1.2, 1.2)
	var lado := signf(horiz.dot(global_transform.basis.x))
	if absf(lado) > 0.1:
		_roll_choque_velocidad -= lado * 0.12
	if de_jugador:
		_ultimo_golpe_jugador_timer = 2.6
		_stun_duracion_total = maxf(_stun_duracion_total, 0.28)
		_stun_timer = maxf(_stun_timer, 0.24)
		_stun_intensidad = clampf(_stun_timer / maxf(_stun_duracion_total, 0.001), 0.0, 1.0)
	elif horiz.length() > 0.01:
		_ultimo_golpe_rival_timer = 2.6
		_stun_duracion_total = maxf(_stun_duracion_total, 0.26)
		_stun_timer = maxf(_stun_timer, 0.22)
		_stun_intensidad = clampf(_stun_timer / maxf(_stun_duracion_total, 0.001), 0.0, 1.0)
	if camara and camara.has_method("aplicar_impacto"):
		camara.call("aplicar_impacto", 0.12, horiz)

## Reacción corta al choque: yaw por brazo de palanca, deslizamiento lateral y pose elástica.
func recibir_impacto_vehicular(impulso: Vector3, torque_yaw: float, velocidad_impacto: float, local_hit: Vector3, punto_global: Vector3, es_victima: bool) -> void:
	var impacto := clampf((velocidad_impacto - 1.5) / 18.0, 0.0, 1.0)
	var horiz := Vector3(impulso.x, 0.0, impulso.z)
	_velocidad_derrape_choque += horiz * (0.72 if es_victima else 0.30)
	if _velocidad_derrape_choque.length() > 8.5:
		_velocidad_derrape_choque = _velocidad_derrape_choque.normalized() * 8.5
	_yaw_choque = clampf(_yaw_choque + torque_yaw * ganancia_yaw_impacto, -1.4, 1.4)
	var lado := signf(local_hit.x) if absf(local_hit.x) > 0.15 else signf(torque_yaw)
	_roll_choque_velocidad += lado * lerpf(0.6, 2.0, impacto) * (1.0 if es_victima else 0.65)
	_pitch_choque = clampf(_pitch_choque + clampf((0.7 - punto_global.y + global_position.y) * impacto * 0.08, -0.12, 0.12), -0.22, 0.22)
	if camara and camara.has_method("aplicar_impacto"):
		camara.call("aplicar_impacto", impacto, impulso)
	if es_victima and velocidad_impacto >= 1.8:
		var dur_stun := lerpf(0.24, 0.72, clampf((velocidad_impacto - 1.8) / maxf(umbral_takedown_velocidad - 1.8, 0.01), 0.0, 1.0))
		_stun_duracion_total = maxf(_stun_duracion_total, dur_stun)
		_stun_timer = maxf(_stun_timer, dur_stun)
		_stun_intensidad = maxf(_stun_intensidad, clampf(impacto, 0.35, 1.0))
		if _ultimo_golpe_jugador_timer <= 0.0:
			_ultimo_golpe_rival_timer = 2.6
	var golpeado_reciente := _ultimo_golpe_jugador_timer > 0.0 or _ultimo_golpe_rival_timer > 0.0
	if es_victima and golpeado_reciente:
		var golpe_pit := local_hit.z > 0.25 and absf(local_hit.x) > 0.35
		var ya_inestable := _stun_intensidad > 0.55 or absf(_yaw_choque) > umbral_takedown_yaw
		if (velocidad_impacto >= umbral_takedown_velocidad and (golpe_pit or ya_inestable)) or (golpe_pit and ya_inestable and velocidad_impacto >= 11.5):
			_iniciar_takedown(impulso, torque_yaw)

## Las barreras también deben inclinar el modelo, comunicar el golpe a su cámara y disparar Takedowns (1J y 2J).
func recibir_impacto_barrera(velocidad_cierre: float, normal: Vector3, _punto_global: Vector3, es_barrera: bool = false) -> void:
	var impacto := clampf((velocidad_cierre - 2.0) / 18.0, 0.0, 1.0)
	var lado := signf(normal.dot(global_transform.basis.x))
	_roll_choque_velocidad += lado * lerpf(0.5, 1.7, impacto)
	_pitch_choque = clampf(_pitch_choque + impacto * 0.08, -0.22, 0.22)
	if camara and camara.has_method("aplicar_impacto"):
		camara.call("aplicar_impacto", impacto, normal)
	var empujado_por_auto := _ultimo_golpe_jugador_timer > 0.0 or _ultimo_golpe_rival_timer > 0.0
	var recientemente_chocado := empujado_por_auto or _stun_timer > 0.05
	if es_barrera and recientemente_chocado:
		if velocidad_cierre >= umbral_takedown_barrera or (empujado_por_auto and velocidad_cierre >= umbral_takedown_barrera_empujado):
			var rebote := Vector3(normal.x, 0.0, normal.z) * clampf(velocidad_cierre * 0.22, 1.6, 4.2)
			_iniciar_takedown(rebote, lado * velocidad_cierre * 0.16)
			return

func _iniciar_takedown(impulso: Vector3, torque_yaw: float) -> void:
	if _takedown_activo:
		return
	_takedown_activo = true
	_takedown_timer = duracion_takedown
	_takedown_yaw = clampf(_yaw_choque + torque_yaw * ganancia_yaw_pit, -yaw_impacto_maximo * 1.7, yaw_impacto_maximo * 1.7)
	quiere_nitro = false
	corre = false
	esta_derrapando = false
	freno_mano_activo = false
	intensidad_derrape = 0.0
	detener_sonido_derrape()
	limpiar_estela_viento()
	velocity.x += impulso.x
	velocity.z += impulso.z
	velocity.y = maxf(velocity.y, impulso_vertical_takedown)
	floor_snap_length = 0.0
	_generar_particulas_danio()
	_generar_humo_takedown()
	_sonido_impacto_jugador()
	if camara and camara.has_method("aplicar_impacto"):
		camara.call("aplicar_impacto", 1.0, impulso)
	print("[Takedown] Jugador ", jugador_id, " salió volando tras un impacto PIT/barrera")

func _procesar_takedown(delta: float) -> void:
	_takedown_timer = maxf(_takedown_timer - delta, 0.0)
	rotate_y(_takedown_yaw * delta)
	_takedown_yaw = move_toward(_takedown_yaw, 0.0, 0.85 * delta)
	velocity += get_gravity() * delta
	velocity.x = move_toward(velocity.x, 0.0, 0.65 * delta)
	velocity.z = move_toward(velocity.z, 0.0, 0.65 * delta)
	move_and_slide()
	if is_instance_valid(modelo_nodo):
		var progreso := 1.0 - _takedown_timer / maxf(duracion_takedown, 0.001)
		var factor := sin(progreso * PI)
		var lado := signf(_roll_choque) if absf(_roll_choque) > 0.1 else 1.0
		modelo_nodo.rotation = _modelo_rot_base + Vector3(0.75 * factor, 2.0 * PI * progreso, lado * 1.75 * factor)
	if _takedown_timer <= 0.0:
		_recuperar_takedown()

func _recuperar_takedown() -> void:
	_takedown_activo = false
	_takedown_timer = 0.0
	_takedown_yaw = 0.0
	if _ultima_posicion_segura != Vector3.ZERO:
		global_position = _ultima_posicion_segura + Vector3.UP * 0.25
		rotation = _ultima_rotacion_segura
	velocity = Vector3.ZERO
	rapidez_actual = 8.0
	avance = Vector3.ZERO
	empuje = Vector3.ZERO
	_empuje_choque_temporal = Vector3.ZERO
	_velocidad_derrape_choque = Vector3.ZERO
	_yaw_choque = 0.0
	_roll_choque = 0.0
	_roll_choque_velocidad = 0.0
	_pitch_choque = 0.0
	_stun_timer = 0.0
	_stun_intensidad = 0.0
	_ultimo_golpe_jugador_timer = 0.0
	_ultimo_golpe_rival_timer = 0.0
	giro_angular_actual = 0.0
	volante_actual = 0.0
	angulo_ruedas_actual = 0.0
	esta_derrapando = false
	freno_mano_activo = false
	agarre_trasero = 1.0
	intensidad_derrape = 0.0
	comp_lateral_actual = 0.0
	floor_snap_length = pegado_al_suelo
	if is_instance_valid(modelo_nodo):
		modelo_nodo.rotation = _modelo_rot_base
	limpiar_estela_viento()

func cancelar_takedown() -> void:
	_takedown_activo = false
	_takedown_timer = 0.0
	_takedown_yaw = 0.0
	_stun_timer = 0.0
	_stun_intensidad = 0.0
	_ultimo_golpe_jugador_timer = 0.0
	_ultimo_golpe_rival_timer = 0.0
	floor_snap_length = pegado_al_suelo
	if is_instance_valid(modelo_nodo):
		modelo_nodo.rotation = _modelo_rot_base

func _generar_humo_takedown() -> void:
	var p_humo := CPUParticles3D.new()
	p_humo.name = "HumoTakedownJugador"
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
	get_tree().create_timer(1.8).timeout.connect(func():
		if is_instance_valid(p_humo):
			p_humo.queue_free()
	)

## Castigo moderado de una barrera pesada: conserva la respuesta original del auto.
func impactar_barrera_pesada(perdida_ms: float = 2.78) -> void:
	if rapidez_actual >= 0.0:
		rapidez_actual = maxf(rapidez_actual - perdida_ms, 0.0)
	else:
		rapidez_actual = minf(rapidez_actual + perdida_ms, 0.0)

func _animar_trompo_impacto() -> void:
	var mod := get_node_or_null("Modelo")
	if not mod:
		return
	if is_instance_valid(_tween_trompo):
		_tween_trompo.kill()
	mod.rotation = Vector3(0.0, PI, 0.0)
	_tween_trompo = create_tween()
	_tween_trompo.set_parallel(true)
	_tween_trompo.tween_property(mod, "rotation_degrees:y", 180.0 + 720.0, 1.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween_trompo.tween_property(mod, "rotation_degrees:z", 28.0, 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween_trompo.tween_property(mod, "rotation_degrees:z", -16.0, 0.45).set_delay(0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween_trompo.tween_property(mod, "rotation_degrees:z", 0.0, 0.75).set_delay(0.80).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween_trompo.finished.connect(func():
		if is_instance_valid(mod):
			mod.rotation = Vector3(0.0, PI, 0.0)
	)
	await get_tree().create_timer(1.0).timeout
	if is_instance_valid(self):
		floor_snap_length = pegado_al_suelo

func _generar_particulas_danio() -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.6
	p.amount = 24
	p.lifetime = 0.8
	p.direction = Vector3.UP
	p.spread = 55.0
	p.gravity = Vector3(0, -4.0, 0)
	p.initial_velocity_min = 2.5
	p.initial_velocity_max = 7.0
	p.scale_amount_min = 0.08
	p.scale_amount_max = 0.22
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.35, 0.0)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.35, 0.0)
	mat.emission_energy_multiplier = 4.0
	var q := QuadMesh.new()
	q.size = Vector2(0.14, 0.14)
	q.material = mat
	p.mesh = q
	p.position = Vector3(0, 0.6, 0)
	add_child(p)
	get_tree().create_timer(2.0).timeout.connect(func():
		if is_instance_valid(p): p.queue_free()
	)

func _sonido_impacto_jugador() -> void:
	var snd_path := "res://Sonidos_Armas/cohete_impacto.mp3"
	if ResourceLoader.exists(snd_path):
		var snd := AudioStreamPlayer3D.new()
		snd.stream = load(snd_path)
		snd.volume_db = 1.0
		snd.max_distance = 60.0
		add_child(snd)
		snd.play()
		snd.finished.connect(snd.queue_free)

## Montar el modelo visual del cohete sobre el techo del carro.
## Solo muestra un cohete (el primero); si ya hay uno montado no duplica.
func _montar_cohete_visual() -> void:
	if is_instance_valid(_cohete_montado):
		return # ya hay uno visible
	var path := "res://Modelos_Armas/cohete.glb"
	if not ResourceLoader.exists(path):
		return
	var scn = load(path)
	if scn == null:
		return
	_cohete_montado = scn.instantiate()
	add_child(_cohete_montado)
	# El GLB ya tiene los nodos internos posicionados en Blender:
	#   Cohete -> Y=1.575, Z=-0.3 (techo del carro, levemente hacia el centro)
	#   Soporte_Techo -> Y=1.425, Z=-0.3
	# Colocamos el raíz en el origen del Personaje y rotamos 180° en Y para que apunte hacia -Z (adelante).
	_cohete_montado.position = Vector3(0.0, 0.0, 0.0)
	_cohete_montado.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	print("[cohete] modelo montado en el techo")

func _desmontar_cohete_visual() -> void:
	if is_instance_valid(_cohete_montado):
		_cohete_montado.queue_free()
		_cohete_montado = null

func _sonido_equipado() -> void:
	# Sonido limpio y nítido al armar el cohete (arcade pickup brillante sin ruidos sordos)
	var snd_path := "res://Sonidos_Carros/CarroRally_Personaje/mejora_pickup.wav"
	if not ResourceLoader.exists(snd_path):
		return
	if is_instance_valid(_snd_equipado):
		_snd_equipado.stop()
		_snd_equipado.queue_free()
	_snd_equipado = AudioStreamPlayer.new()
	_snd_equipado.stream = load(snd_path)
	_snd_equipado.pitch_scale = 1.35 # Tono distintivo y enérgico para el arma
	_snd_equipado.volume_db = -10.0
	add_child(_snd_equipado)
	_snd_equipado.play()
	_snd_equipado.finished.connect(_snd_equipado.queue_free)

# ==============================================================================
# SISTEMA DE REBUFO (SLIPSTREAM / DRAFTING)
# ==============================================================================
## Permite al auto que va detrás ganar velocidad en el túnel aerodinámico de otro carro.
## Tras mantenerse 0.75s detrás, otorga un impulso de rebase (slingshot) con sonido de viento.
func _actualizar_rebufo(delta: float) -> void:
	_cooldown_snd_rebufo = maxf(_cooldown_snd_rebufo - delta, 0.0)
	if impulso_rebase > 0.0:
		impulso_rebase = maxf(impulso_rebase - delta, 0.0)

	var fwd := -global_transform.basis.z.normalized()
	var der := global_transform.basis.x.normalized()
	var pos_mi := global_position

	var carro_lider: Node3D = null
	var min_dist := 999.0

	var candidatos: Array = get_tree().get_nodes_in_group("jugador") + get_tree().get_nodes_in_group("rival")
	for otro in candidatos:
		if otro == self or not is_instance_valid(otro) or not otro.is_inside_tree():
			continue
		var diff: Vector3 = otro.global_position - pos_mi
		var dist_adelante: float = diff.dot(fwd)
		# Cono de rebufo: de 2.0m a 26.0m por delante
		if dist_adelante > 2.0 and dist_adelante < 26.0:
			var dist_lateral: float = absf(diff.dot(der))
			# Alineación transversal dentro del flujo de aire (máximo 2.8m de desvío)
			if dist_lateral < 2.8:
				var fwd_otro: Vector3 = -otro.global_transform.basis.z.normalized()
				# Mismo sentido de marcha
				if fwd.dot(fwd_otro) > 0.60:
					if dist_adelante < min_dist:
						min_dist = dist_adelante
						carro_lider = otro

	# Activo solo si hay un carro adelante y nos desplazamos a buena velocidad (> 35 km/h ≈ 9.5 m/s)
	if carro_lider != null and absf(rapidez_actual) > 9.5:
		en_rebufo = true
		tiempo_rebufo += delta
		# Si se mantiene 0.65s dentro de la estela aerodinámica, activa el slingshot de rebase
		if tiempo_rebufo >= 0.65 and impulso_rebase <= 0.0:
			impulso_rebase = 1.9 # 1.9 segundos de sobreimpulso equilibrado para adelantar
			tiempo_rebufo = 0.0
			if _snd_rebufo and _snd_rebufo.stream and not _snd_rebufo.playing and _cooldown_snd_rebufo <= 0.0:
				_cooldown_snd_rebufo = 3.5 # Evitar repeticiones molestas consecutivas
				_snd_rebufo.pitch_scale = randf_range(0.96, 1.04)
				_snd_rebufo.volume_db = -16.0
				_snd_rebufo.play()
	else:
		en_rebufo = false
		tiempo_rebufo = maxf(tiempo_rebufo - delta * 1.5, 0.0)

	# Multiplicador aerodinámico calibrado (punto medio ágil sin exagerar):
	# - En succión constante: +11% de velocidad máxima
	# - En impulso de rebase (slingshot): +18% de velocidad máxima
	if impulso_rebase > 0.0:
		multiplicador_rebufo = 1.18
	elif en_rebufo:
		multiplicador_rebufo = 1.11
	else:
		multiplicador_rebufo = 1.0

	if is_instance_valid(_estela_viento):
		var vel_h := Vector2(velocity.x, velocity.z).length()
		_estela_viento.actualizar(delta, vel_h, en_rebufo, impulso_rebase > 0.0)

func _progreso_auto_en_pista(auto: Node3D) -> float:
	if not is_instance_valid(_pista_ref) or not ("progreso_carrera" in _pista_ref):
		return 0.0
	var vueltas_auto := 0
	var en_inicio := false
	if auto.is_in_group("jugador"):
		if is_instance_valid(_partida_ref):
			if auto.get("jugador_id") == 2 and "vueltas_p2" in _partida_ref:
				vueltas_auto = int(_partida_ref.vueltas_p2)
			elif "hechas" in _partida_ref:
				vueltas_auto = int(_partida_ref.hechas)
		if "siguiente_cp" in auto:
			en_inicio = int(auto.siguiente_cp) == 0
	elif "vueltas" in auto:
		vueltas_auto = int(auto.vueltas)
		if "indice" in auto:
			en_inicio = int(auto.indice) <= 2
	return float(_pista_ref.progreso_carrera(auto.global_position, vueltas_auto, en_inicio))

# Bono progresivo de persecución (catch-up) en 1J y 2J: ayuda a recortar distancia si un choque o misil te dejó muy atrás
func _actualizar_persecucion_2j(delta: float) -> void:
	if not is_instance_valid(_pista_ref):
		_pista_ref = get_tree().get_first_node_in_group("pista")
	if not is_instance_valid(_partida_ref):
		_partida_ref = get_tree().get_first_node_in_group("partida")
	if not is_instance_valid(_pista_ref) or not ("progreso_carrera" in _pista_ref):
		multiplicador_persecucion = 1.0
		multiplicador_recarga_nitro = 1.0
		bonus_persecucion_pct = 0
		return

	var mi_prog := _progreso_auto_en_pista(self)
	var max_prog := mi_prog
	for auto in get_tree().get_nodes_in_group("jugador") + get_tree().get_nodes_in_group("rival"):
		if auto == self or not is_instance_valid(auto) or not (auto is Node3D) or not auto.is_inside_tree():
			continue
		max_prog = maxf(max_prog, _progreso_auto_en_pista(auto as Node3D))

	var rezago := max_prog - mi_prog
	if rezago > 15.0:
		# Curva progresiva moderada: suave al inicio (+3% a 15m), controlada muy atrás (hasta +16% a 150m+)
		var f := clampf((rezago - 15.0) / 135.0, 0.0, 1.0)
		var obj := lerpf(1.03, 1.16, pow(f, 0.90))
		multiplicador_persecucion = lerpf(multiplicador_persecucion, obj, 1.0 - exp(-3.0 * delta))
		multiplicador_recarga_nitro = lerpf(multiplicador_recarga_nitro, lerpf(1.10, 1.65, f), 1.0 - exp(-3.0 * delta))
	else:
		multiplicador_persecucion = lerpf(multiplicador_persecucion, 1.0, 1.0 - exp(-4.0 * delta))
		multiplicador_recarga_nitro = lerpf(multiplicador_recarga_nitro, 1.0, 1.0 - exp(-4.0 * delta))
	bonus_persecucion_pct = int(round((multiplicador_persecucion - 1.0) * 100.0))

# ---------------- Prueba automática ----------------
var _cuadro = 0
var _terminada = false
var _estados_previos = {}

func _plan(f):
	# devuelve [w, d, accion, total] para el cuadro f
	match prueba:
		"Avanzar 60 cuadros":
			return [f <= 60, false, false, 60]
		"Avanzar 60 y soltar":
			return [f <= 60, false, false, 90]
		"Avanzar y la acción desde el cuadro 30":
			return [f <= 90, false, f >= 31, 90]
		"Mantener la acción 2 s":
			return [false, false, f <= 120, 120]
		"Avanzar con la acción 60 cuadros":
			return [f <= 60, false, f <= 60, 60]
		"Diagonal W+D 60 cuadros":
			return [f <= 60, f <= 60, false, 60]
	return [false, false, false, 0]

func _set_accion(nombre, presionada):
	if nombre == "" or not InputMap.has_action(nombre):
		return
	if presionada:
		Input.action_press(nombre)
	else:
		Input.action_release(nombre)

func _aplicar_prueba(f):
	var p = _plan(f)
	_set_accion("move_up", p[0])
	_set_accion("move_right", p[1])
	_set_accion(accion_prueba, p[2])

func _nombre_estado(nodo, valor):
	if nodo == self:
		return Estado.keys()[valor]
	var scr = nodo.get_script()
	if scr:
		var mapa = scr.get_script_constant_map()
		if mapa.has("Estado"):
			var clave = mapa["Estado"].find_key(valor)
			if clave != null:
				return clave
	return str(valor)

func _prueba():
	if prueba == "Ninguna":
		_cuadro = 0
		_terminada = false
		_estados_previos.clear()
		return
	if _terminada:
		return
	
	if _cuadro == 0:
		if prueba.contains("acción") and accion_prueba == "":
			print("[prueba] escriban el nombre de la acción en 'Accion Prueba'")
		elif accion_prueba != "" and not InputMap.has_action(accion_prueba):
			print("[prueba] falta la acción '", accion_prueba, "' en el Input Map")
	
	_cuadro += 1
	var total = _plan(_cuadro)[3]
	
	# cambios de estado (del Personaje y de sus nodos hijos que tengan 'estado')
	var nodos = [self]
	nodos.append_array(get_children())
	for n in nodos:
		if "estado" in n:
			var previo = _estados_previos.get(n.name, null)
			if previo != null and previo != n.estado:
				print("[prueba] cuadro ", _cuadro, ": ", n.name, ".estado cambia a ", _nombre_estado(n, n.estado))
			_estados_previos[n.name] = n.estado
	
	var mostrar = [1, 2, 3, 5, 10, 15, 20, 30, 31, 32, 35, 40, 45, 50, 59, 60, 61, 62, 65, 70, 75, 80, 90, 120]
	if _cuadro in mostrar or _cuadro == total:
		var rapidez = Vector2(velocity.x, velocity.z).length()
		var p = global_position
		var nombre_anim = anim.current_animation if anim else "-"
		print("[prueba] cuadro ", _cuadro, ": posición (", snappedf(p.x, 0.01), ", ", snappedf(p.y, 0.01), ", ", snappedf(p.z, 0.01),
			") · rapidez ", snappedf(rapidez, 0.01), " · y ", snappedf(p.y, 0.01), " · animación ", nombre_anim, " · Personaje.estado ", Estado.keys()[estado])
	
	if _cuadro >= total:
		_set_accion("move_up", false)
		_set_accion("move_right", false)
		_set_accion(accion_prueba, false)
		print("[prueba] fin. Dejen Prueba en Ninguna.")
		_terminada = true
	else:
		_aplicar_prueba(_cuadro + 1)
