@tool
class_name ConoObstaculo
extends RigidBody3D

## ConoObstaculo - Cono de tráfico dinámico con física realista
## Reacciona al impacto de los carros volando y rodando por la pista
## sin frenar en seco el carro ni causar caídas bruscas en las RPM del motor.



var fue_golpeado := false
var _cooldown_sonido := 0.0

func _ready() -> void:
	mass = 0.65 # Plástico PVC ligero, no bloque de cemento
	gravity_scale = 1.15
	linear_damp = 0.15
	angular_damp = 0.22
	var mat_fisica := PhysicsMaterial.new()
	mat_fisica.bounce = 0.48
	mat_fisica.friction = 0.38
	physics_material_override = mat_fisica

	# Capa 16 (solo conos) para que move_and_slide de los carros nunca se trabe ni frene como muro rígido
	collision_layer = 16
	collision_mask = 1 | 16 # Rebota contra pista/muros (1) y empuja otros conos (16)
	contact_monitor = true
	max_contacts_reported = 4
	body_entered.connect(_on_body_entered)
	
	# Detector de impacto mediante Area3D para registrar el roce real del carro sin trabar el chasis
	var detector := Area3D.new()
	detector.name = "DetectorCarro"
	detector.collision_layer = 0
	detector.collision_mask = 1 | 8 # Detecta jugador en capa 1 y rivales en capa 8
	var col_shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.42
	cyl.height = 0.80
	col_shape.shape = cyl
	detector.add_child(col_shape)
	add_child(detector)
	detector.body_entered.connect(_on_detector_body_entered)

func _physics_process(delta: float) -> void:
	if _cooldown_sonido > 0.0:
		_cooldown_sonido = maxf(0.0, _cooldown_sonido - delta)

func _on_detector_body_entered(body: Node) -> void:
	if body.is_in_group("jugador") or body.is_in_group("rival"):
		al_chocar(body)

func _on_body_entered(body: Node) -> void:
	if body.is_in_group("jugador") or body.is_in_group("rival"):
		al_chocar(body)

func al_chocar(carro: Node) -> void:
	# Evitar que el cuerpo del cono rebote rígidamente contra el chasis del carro tras el golpe
	if carro is PhysicsBody3D:
		add_collision_exception_with(carro)
	sleeping = false

	var vel_carro: Vector3 = Vector3.ZERO
	if "velocity" in carro and carro.velocity.length() > 0.5:
		vel_carro = carro.velocity
	else:
		vel_carro = -carro.global_transform.basis.z * 15.0
	
	var speed: float = vel_carro.length()
	var dir: Vector3 = Vector3(vel_carro.x, 0.0, vel_carro.z)
	if dir.length_squared() < 0.01:
		dir = -carro.global_transform.basis.z
	dir = dir.normalized()
	
	if not fue_golpeado:
		fue_golpeado = true
		_reproducir_sonido()
		
		# Roce realista de cono plástico: pérdida mínima (~1.6 km/h) sin trabar el carro
		var perdida_ms: float = 0.45
		if carro.has_method("frenar_por_obstaculo"):
			carro.frenar_por_obstaculo(perdida_ms, 0.25)
		elif "rapidez_actual" in carro:
			if carro.rapidez_actual > 0.0:
				carro.rapidez_actual = maxf(carro.rapidez_actual - perdida_ms, 0.0)
			elif carro.rapidez_actual < 0.0:
				carro.rapidez_actual = minf(carro.rapidez_actual + perdida_ms, 0.0)
		elif "velocidad_actual" in carro:
			carro.velocidad_actual = maxf(carro.velocidad_actual - perdida_ms, 0.0)
	elif _cooldown_sonido <= 0.0:
		_reproducir_sonido()
	
	_cooldown_sonido = 0.25
	
	# Desviación lateral según qué esquina del parachoques golpeó el cono
	var der_carro: Vector3 = carro.global_transform.basis.x
	der_carro.y = 0.0
	der_carro = der_carro.normalized()
	var offset_lat: float = der_carro.dot(global_position - carro.global_position)
	var signo_lat: float = signf(offset_lat)
	if absf(offset_lat) < 0.18:
		signo_lat = -1.0 if randf() < 0.5 else 1.0
	var empuje_lat: Vector3 = der_carro * signo_lat * clampf(speed * 0.42, 2.2, 8.5)
	var elevacion: float = clampf(speed * 0.26 + 2.2, 3.5, 9.5)
	var impulso: Vector3 = dir * clampf(speed * 0.85, 8.0, 26.0) + empuje_lat + Vector3(0.0, elevacion, 0.0)
	apply_central_impulse(impulso * mass)

	# Rotación realista (voltereta hacia atrás/costado al ser golpeado desde la base)
	var eje_voltereta: Vector3 = Vector3.UP.cross(dir).normalized()
	var torque: Vector3 = eje_voltereta * clampf(speed * 0.65, 4.0, 14.0)
	torque += Vector3(randf_range(-3.5, 3.5), signo_lat * randf_range(5.0, 11.0), randf_range(-3.5, 3.5))
	apply_torque_impulse(torque * mass)

func _reproducir_sonido() -> void:
	var snd_path := "res://Sonidos_Carros/CarroRally_Personaje/impacto_cono.wav"
	if not ResourceLoader.exists(snd_path):
		return
	var stream: AudioStream = load(snd_path) as AudioStream
	if not stream:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.pitch_scale = randf_range(0.96, 1.14) # Tono plástico limpio y natural
	p.volume_db = -3.0
	p.max_distance = 45.0
	var contenedor: Node = get_tree().current_scene if get_tree().current_scene else get_tree().root
	contenedor.add_child(p)
	p.global_position = global_position
	p.play()
	p.finished.connect(p.queue_free)
