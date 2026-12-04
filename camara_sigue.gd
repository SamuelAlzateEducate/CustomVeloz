extends Camera3D

# Cámara de persecución estilo arcade clásico (Ridge Racer / Top Gear Rally):
# cercana, baja respecto al asfalto, mirando hacia adelante en la pista
# y con FOV/altura/vibración dinámicos ligados a la velocidad real.

@export var objetivo: Node3D
@export var distancia := Vector3(0.0, 1.74, 4.35) # Cercana y baja detrás del carro
@export var suavizado := 36.0 # Seguimiento firme para que el carro no se "aleje" al acelerar
@export var suavizado_giro := 5.5 # Qué tan rápido se alinea en curvas normales
@export var suavizado_giro_derrape := 3.4 # Más suelta al derrapar para lucir el ángulo lateral
@export var adelante_mirada := 5.2 # Metros delante del carro hacia donde apunta la cámara
@export var altura_mirada := 0.15 # Altura del punto de mira delante del carro
@export var usar_limites := false # Límites del nivel (Nivel 3): apagados en el circuito
@export var limite_min := Vector2(-14, -14)
@export var limite_max := Vector2(14, 14)

@export_group("Sensación de Velocidad")
@export var fov_normal := 64.0 # FOV en reposo: el carro se ve grande y cercano
@export var fov_vel_max := 76.0 # FOV a velocidad máxima base (90 km/h)
@export var fov_turbo := 86.0 # FOV con turbo / nitro activo (120+ km/h)
@export var vel_referencia := 25.0 # m/s (90 km/h) de referencia para escalar FOV
@export var suavizado_fov := 7.0
@export var bajada_altura_vel := 0.14 # m que baja la cámara hacia el asfalto a alta velocidad
@export var empuje_z_turbo := 0.25 # Leve retroceso elástico al activar turbo
@export var inclinacion_curva_deg := 1.8 # Leve inclinación lateral de la cámara en curvas
@export var temblor_velocidad := 0.008 # Micro-vibración sutil del asfalto a alta velocidad
@export var temblor_fuerza := 0.032 # Vibración arcade al activar turbo

@export_group("Impactos")
@export_range(0.0, 0.3, 0.01) var shake_duracion_impacto := 0.14
@export_range(0.0, 0.3, 0.01) var shake_fuerza_max := 0.12
@export_range(0.0, 1.0, 0.05) var shake_ruido := 0.25
@export_range(0.0, 12.0, 0.5) var fov_golpe_max := 5.0
@export var recuperacion_fov_impacto := 14.0

var yaw := 0.0
var _nitro_nodo: Node
var _pitch_suave := 0.0
var _empuje_z_actual := 0.0
var _roll_actual := 0.0
var _fov_base_actual := 64.0
var _fov_impulso_impacto := 0.0
var _shake_timer_impacto := 0.0
var _shake_intensidad_impacto := 0.0
var _shake_direccion_impacto := Vector3.ZERO

func _yaw_del_objetivo() -> float:
	var ade := -objetivo.global_transform.basis.z
	return atan2(-ade.x, -ade.z)

func _calcular_punto_mirada(foco: Vector3, pitch: float) -> Vector3:
	var dir_horiz := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var dir_mirada := (dir_horiz + Vector3.UP * pitch).normalized()
	return foco + dir_mirada * adelante_mirada + Vector3.UP * altura_mirada

func _ready() -> void:
	top_level = true
	fov = fov_normal
	_fov_base_actual = fov_normal
	if objetivo:
		yaw = _yaw_del_objetivo()
		var ade := -objetivo.global_transform.basis.z
		_pitch_suave = clampf(ade.y, -0.35, 0.35)
		var foco := objetivo.global_position
		look_at_from_position(foco + Basis(Vector3.UP, yaw) * distancia, _calcular_punto_mirada(foco, _pitch_suave))

func _physics_process(delta: float) -> void:
	if not objetivo or not is_instance_valid(objetivo):
		return

	if _nitro_nodo == null:
		_nitro_nodo = objetivo.get_node_or_null("Nitro")

	var es_turbo := false
	if _nitro_nodo and "activo" in _nitro_nodo:
		es_turbo = bool(_nitro_nodo.activo)

	var vel := Vector3.ZERO
	if "velocity" in objetivo:
		vel = objetivo.velocity
	var vel_h := Vector2(vel.x, vel.z).length()
	var ade := -objetivo.global_transform.basis.z
	var ade_horiz := Vector3(ade.x, 0.0, ade.z)
	if ade_horiz.length_squared() > 0.0001:
		ade_horiz = ade_horiz.normalized()
	var vel_adelante := Vector3(vel.x, 0.0, vel.z).dot(ade_horiz)

	var en_derrape := false
	if "esta_derrapando" in objetivo:
		en_derrape = bool(objetivo.esta_derrapando)

	# FOV progresivo según rapidez real + empuje extra con turbo
	var t_vel := clampf(vel_h / maxf(vel_referencia, 1.0), 0.0, 1.4)
	var target_fov := lerpf(fov_normal, fov_vel_max, pow(minf(t_vel, 1.0), 1.15))
	if t_vel > 1.0:
		target_fov = minf(target_fov + (t_vel - 1.0) * 14.0, fov_turbo)
	if es_turbo:
		target_fov = maxf(target_fov, fov_turbo)
	_fov_base_actual = lerpf(_fov_base_actual, target_fov, 1.0 - exp(-suavizado_fov * delta))
	_fov_impulso_impacto = move_toward(_fov_impulso_impacto, 0.0, recuperacion_fov_impacto * delta)
	fov = _fov_base_actual + _fov_impulso_impacto

	# Seguimiento angular: al derrapar mezcla parte de la trayectoria para lucir la cruzada
	var yaw_nariz := _yaw_del_objetivo()
	var yaw_obj := yaw_nariz
	if vel_adelante > 4.0:
		var yaw_trayectoria := atan2(-vel.x, -vel.z)
		var mezcla_tray := 0.38 if en_derrape else 0.15
		yaw_obj = lerp_angle(yaw_nariz, yaw_trayectoria, mezcla_tray)
	var tasa_giro := suavizado_giro_derrape if en_derrape else suavizado_giro
	yaw = lerp_angle(yaw, yaw_obj, 1.0 - exp(-tasa_giro * delta))

	# Acompañar suavemente subidas y bajadas de la pista
	_pitch_suave = lerpf(_pitch_suave, clampf(ade.y, -0.35, 0.35), 1.0 - exp(-6.0 * delta))

	var foco := objetivo.global_position
	if usar_limites:
		foco.x = clampf(foco.x, limite_min.x, limite_max.x)
		foco.z = clampf(foco.z, limite_min.y, limite_max.y)

	# Desfase dinámico: baja hacia el asfalto con la velocidad y abre ángulo en curva
	_empuje_z_actual = lerpf(_empuje_z_actual, empuje_z_turbo if es_turbo else 0.0, 1.0 - exp(-6.0 * delta))
	var diff_yaw := wrapf(yaw_nariz - yaw, -PI, PI)
	var dist_dinamica := distancia
	dist_dinamica.y -= bajada_altura_vel * minf(t_vel, 1.0)
	dist_dinamica.z += _empuje_z_actual
	dist_dinamica.x += clampf(diff_yaw * 0.45, -0.40, 0.40)

	var destino := foco + Basis(Vector3.UP, yaw) * dist_dinamica
	if _shake_timer_impacto > 0.0:
		_shake_timer_impacto = maxf(_shake_timer_impacto - delta, 0.0)
		var sobrevida := _shake_timer_impacto / maxf(shake_duracion_impacto, 0.001)
		var fuerza_golpe := shake_fuerza_max * _shake_intensidad_impacto * sobrevida
		var dir_pantalla := Vector3(_shake_direccion_impacto.dot(global_transform.basis.x), _shake_direccion_impacto.dot(global_transform.basis.y), 0.0)
		var fase_golpe := (shake_duracion_impacto - _shake_timer_impacto) * 48.0
		var onda_golpe := Vector3(sin(fase_golpe), cos(fase_golpe * 0.83), 0.0) * shake_ruido
		destino += global_transform.basis * (dir_pantalla + onda_golpe) * fuerza_golpe

	# Micro-vibración sutil del asfalto a alta velocidad + vibración fuerte con turbo
	var fuerza_temblor := 0.0
	if vel_h > 12.0:
		fuerza_temblor += temblor_velocidad * clampf((vel_h - 12.0) / 15.0, 0.0, 1.0)
	if es_turbo:
		fuerza_temblor += temblor_fuerza
	if fuerza_temblor > 0.0:
		var temblor := Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), 0.0) * fuerza_temblor
		destino += Basis(Vector3.UP, yaw) * temblor

	# Si el carro reaparece lejos (respawn), evitar que la cámara cruce toda la pista
	if global_position.distance_squared_to(destino) > 225.0:
		global_position = destino
		yaw = yaw_nariz
	else:
		global_position = global_position.lerp(destino, 1.0 - exp(-suavizado * delta))

	look_at(_calcular_punto_mirada(foco, _pitch_suave), Vector3.UP)

	# Leve balanceo lateral de cámara en curvas (estilo arcade)
	var max_roll := deg_to_rad(inclinacion_curva_deg)
	var roll_obj := clampf(-diff_yaw * 0.09, -max_roll, max_roll)
	_roll_actual = lerpf(_roll_actual, roll_obj, 1.0 - exp(-8.0 * delta))
	rotate_object_local(Vector3.FORWARD, _roll_actual)

## Shake direccional y golpe breve de FOV. La cámara de cada jugador del split screen
## recibe el mismo método de forma independiente.
func aplicar_impacto(intensidad: float, direccion_global: Vector3) -> void:
	var fuerza := clampf(intensidad, 0.0, 1.0)
	if fuerza <= 0.0:
		return
	_shake_timer_impacto = maxf(_shake_timer_impacto, shake_duracion_impacto * lerpf(0.55, 1.0, fuerza))
	_shake_intensidad_impacto = maxf(_shake_intensidad_impacto * 0.75, fuerza)
	_shake_direccion_impacto = direccion_global.normalized() if direccion_global.length_squared() > 0.001 else -global_transform.basis.z
	_fov_impulso_impacto = minf(_fov_impulso_impacto + fov_golpe_max * fuerza, fov_golpe_max)
