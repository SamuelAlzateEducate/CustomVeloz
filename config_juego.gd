class_name ConfigJuego
extends RefCounted

## Configuración global persistente de modo de carrera para CustomVeloz
static var dos_jugadores: bool = false
static var vueltas_carrera: int = 3
static var ganador: int = 0 # 0 = en curso, 1 = Jugador 1, 2 = Jugador 2
static var volumen_musica: float = 1.0 # 0.0 a 1.0 (100% volumen por defecto)

static func aplicar_volumen_musica(player: AudioStreamPlayer) -> void:
	if player and is_instance_valid(player):
		if volumen_musica <= 0.001:
			player.volume_db = -80.0
		else:
			# 1.0 -> 0.0 dB (volumen completo sin atenuación), 0.5 -> -6.0 dB, etc.
			player.volume_db = linear_to_db(volumen_musica)
