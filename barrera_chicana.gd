@tool
class_name BarreraChicana
extends RigidBody3D

## Obstáculo pesado: absorbe parte del impacto, cede con giro y puede derribar a un rival aturdido.

@export_group("Respuesta al choque")
@export var cooldown_por_vehiculo: float = 0.28
@export var perdida_impacto_lateral: float = 0.55
@export var perdida_impacto_frontal: float = 2.78
@export var impulso_maximo_barrera: float = 150.0
@export var fuerza_giro_barrera: float = 0.75

var luz_advertencia: OmniLight3D = null
var _tiempo_luz := 0.0
var _ultimo_impacto_por_auto: Dictionary = {}
var _ultimo_contacto_visto_por_auto: Dictionary = {}

func _ready() -> void:
	mass = 140.0
	gravity_scale = 2.0
	collision_layer = 2
	collision_mask = 1 | 2 | 8
	contact_monitor = true
	max_contacts_reported = 4
	var detector := Area3D.new()
	detector.name = "DetectorCarro"
	detector.collision_layer = 0
	detector.collision_mask = 1 | 8
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(5.6, 1.3, 1.1)
	col.shape = box
	col.position = Vector3(0.0, 0.65, 0.0)
	detector.add_child(col)
	add_child(detector)
	detector.body_entered.connect(_on_detector_body_entered)

func _process(delta: float) -> void:
	if luz_advertencia and is_instance_valid(luz_advertencia):
		_tiempo_luz += delta
		luz_advertencia.light_energy = 3.8 if fmod(_tiempo_luz, 0.40) < 0.20 else 0.4

func _on_detector_body_entered(body: Node3D) -> void:
	if body.is_in_group("jugador") or body.is_in_group("rival"):
		al_chocar(body)

## Puede llamarse desde el Area3D o desde el resultado de move_and_slide().
func al_chocar(carro: Node3D, punto_impacto: Vector3 = Vector3.ZERO, normal_contacto: Vector3 = Vector3.ZERO, cierre_reportado: float = -1.0) -> void:
	if not is_instance_valid(carro) or not _registrar_impacto(carro):
		return

	var velocidad_auto := Vector3.ZERO
	if "velocity" in carro:
		velocidad_auto = carro.get("velocity")
	if velocidad_auto.length_squared() < 1.0:
		if "rapidez_actual" in carro:
			velocidad_auto = -carro.global_transform.basis.z * absf(float(carro.get("rapidez_actual")))
		elif "velocidad_actual" in carro:
			velocidad_auto = -carro.global_transform.basis.z * absf(float(carro.get("velocidad_actual")))
	var rapidez := velocidad_auto.length()
	var normal_barrera := global_transform.basis.z.normalized()
	if normal_contacto.length_squared() > 0.01:
		normal_barrera = normal_contacto.normalized()
	var cierre := cierre_reportado if cierre_reportado >= 0.0 else rapidez
	var frontalidad := absf(velocidad_auto.normalized().dot(normal_barrera)) if rapidez > 0.1 else 1.0
	var energia := clampf(frontalidad * cierre / 18.0, 0.0, 1.0)
	var perdida := lerpf(perdida_impacto_lateral, perdida_impacto_frontal, energia)

	if carro.has_method("impactar_barrera_pesada"):
		carro.impactar_barrera_pesada(perdida)
	if carro.has_method("recibir_impacto_barrera"):
		carro.recibir_impacto_barrera(cierre, normal_barrera, punto_impacto, true)

	var direccion := velocidad_auto.normalized() if rapidez > 0.1 else -carro.global_transform.basis.z
	var impulso := clampf(cierre * mass * 0.045, 18.0, impulso_maximo_barrera)
	apply_central_impulse(direccion * impulso + Vector3.UP * clampf(cierre * 0.08, 1.0, 5.0))
	var lado := signf(normal_barrera.dot(global_transform.basis.x))
	var giro := clampf(cierre * fuerza_giro_barrera, 2.0, 22.0)
	apply_torque_impulse(Vector3(-lado * giro * 0.35, lado * giro, lado * giro * 0.25))
	_reproducir_impacto(energia)

func _registrar_impacto(carro: Node3D) -> bool:
	var id_auto := str(carro.get_instance_id())
	var cuadro := Engine.get_physics_frames()
	var cuadro_visto := int(_ultimo_contacto_visto_por_auto.get(id_auto, -1000000))
	_ultimo_contacto_visto_por_auto[id_auto] = cuadro
	# Area + contacto físico pueden reportar el mismo golpe durante varios cuadros.
	if cuadro - cuadro_visto <= 1:
		return false
	var cuadro_previo := int(_ultimo_impacto_por_auto.get(id_auto, -1000000))
	var limite := maxi(1, int(round(cooldown_por_vehiculo * Engine.physics_ticks_per_second)))
	if cuadro - cuadro_previo < limite:
		return false
	_ultimo_impacto_por_auto[id_auto] = cuadro
	for id in _ultimo_impacto_por_auto.keys():
		if cuadro - int(_ultimo_impacto_por_auto[id]) > Engine.physics_ticks_per_second * 30:
			_ultimo_impacto_por_auto.erase(id)
	return true

func _reproducir_impacto(intensidad: float) -> void:
	var snd_path := "res://Sonidos_Carros/CarroRally_Personaje/choque_carro.wav"
	if not ResourceLoader.exists(snd_path):
		return
	var sonido := AudioStreamPlayer3D.new()
	sonido.stream = load(snd_path)
	sonido.pitch_scale = clampf(1.08 - intensidad * 0.16 + randf_range(-0.025, 0.025), 0.82, 1.12)
	sonido.volume_db = lerpf(-7.0, 0.0, intensidad)
	sonido.max_distance = 60.0
	get_tree().root.add_child(sonido)
	sonido.global_position = global_position
	sonido.play()
	sonido.finished.connect(sonido.queue_free)
