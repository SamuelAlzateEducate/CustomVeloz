@tool
class_name ConoObstaculo
extends RigidBody3D

## ConoObstaculo - Cono de tráfico dinámico con física realista
## Reacciona al impacto de los carros volando y rodando por la pista
## sin frenar en seco el carro ni causar caídas bruscas en las RPM del motor.



var fue_golpeado := false
var _cooldown_sonido := 0.0

func _ready() -> void:
	mass = 2.0
	gravity_scale = 1.6
	collision_layer = 2 # Capa 2 (conos / obstáculos)
	collision_mask = 1 | 2 | 8 # Pista y jugador (1), otros conos (2), rivales (8)
	contact_monitor = true
	max_contacts_reported = 4
	body_entered.connect(_on_body_entered)
	
	# Detector de impacto mediante Area3D para registrar el paso del carro
	# sin que move_and_slide lo detenga como un muro de concreto
	var detector := Area3D.new()
	detector.name = "DetectorCarro"
	detector.collision_layer = 0
	detector.collision_mask = 1 | 8 # Detecta jugador en capa 1 y rivales en capa 8
	var col_shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.55
	cyl.height = 0.85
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
	var vel_carro: Vector3 = Vector3.ZERO
	if "velocity" in carro and carro.velocity.length() > 0.5:
		vel_carro = carro.velocity
	else:
		vel_carro = -carro.global_transform.basis.z * 15.0
	
	var speed: float = vel_carro.length()
	var dir: Vector3 = vel_carro.normalized()
	
	if not fue_golpeado:
		fue_golpeado = true
		_reproducir_sonido()
		
		# Penalización perceptible al chocar: 1.6 m/s ≈ 5.8 km/h por cono.
		# Chocar contra 1 cono quita ~5.8 km/h; chocar contra 3 en fila quita ~17.3 km/h.
		var perdida_ms: float = 1.6
		if carro.has_method("frenar_por_obstaculo"):
			carro.frenar_por_obstaculo(perdida_ms, 0.8)
		elif "rapidez_actual" in carro:
			if carro.rapidez_actual > 0.0:
				carro.rapidez_actual = maxf(carro.rapidez_actual - perdida_ms, 0.0)
			elif carro.rapidez_actual < 0.0:
				carro.rapidez_actual = minf(carro.rapidez_actual + perdida_ms, 0.0)
		elif "velocidad_actual" in carro:
			carro.velocidad_actual = maxf(carro.velocidad_actual - perdida_ms, 0.0)
	elif _cooldown_sonido <= 0.0:
		_reproducir_sonido()
	
	_cooldown_sonido = 0.30
	
	# Impulso físico espectacular en la dirección del impacto con elevación y volteo
	var impulso := dir * maxf(speed * 0.9, 14.0) + Vector3(randf_range(-1.5, 1.5), randf_range(4.0, 7.0), randf_range(-1.5, 1.5))
	apply_central_impulse(impulso)
	var torque := Vector3(randf_range(-14.0, 14.0), randf_range(-18.0, 18.0), randf_range(-14.0, 14.0))
	apply_torque_impulse(torque)

func _reproducir_sonido() -> void:
	var snd_path := "res://Sonidos_Carros/CarroRally_Personaje/impacto_cono.wav"
	if not ResourceLoader.exists(snd_path):
		return
	var stream: AudioStream = load(snd_path) as AudioStream
	if not stream:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.pitch_scale = randf_range(0.96, 1.12) # Tono plástico limpio y natural
	p.volume_db = -2.0 # Volumen equilibrado y agradable
	p.max_distance = 45.0
	get_tree().root.add_child(p)
	p.global_position = global_position
	p.play()
	p.finished.connect(p.queue_free)
