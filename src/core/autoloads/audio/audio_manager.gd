extends Node

const POOL_SIZE: int = 5
## Volúmenes iniciales y preferencias persistidas del jugador (escala 0–1).
const DEFAULT_SFX_VOLUME: float = 0.50
const DEFAULT_MUSIC_VOLUME: float = 0.65
const AUDIO_SETTINGS_PATH: String = "user://audio_settings.cfg"
var sfx_volume_scale: float = DEFAULT_SFX_VOLUME
var music_volume_scale: float = DEFAULT_MUSIC_VOLUME
var _music_base_db: float = -10.0

@onready var music_player: AudioStreamPlayer = $MusicStreamPlayer
@onready var effects_pool: Node = $EffectsPool

var sfx_players: Array[AudioStreamPlayer] = []

#TODO: AQUI SE AGREGAN LAS REFERENCIAS A LOS AUDIOS (KEYNAME)
enum SFX {
	UI_HOVER,
	UI_CONFIRM,
	UI_BACK,
	Cortando_Cebolla,
	Cortar_Yuca,
	Deshilachar,
	Exprimir_Limon,
	Encebollado_Basura,
	PAUSE,
	CORRECT_ORDER,
	KNIFE_CUT,
	PICKUP,
	MINIGAME_WIN,
	HIT,
	CORRECT_COIN,
	MONKEY
}

enum MUSIC {
	MAIN_THEME,
	GAME_TRACK
}

@export var SFX_DIC: Dictionary[SFX, AudioSetting]
@export var MUSIC_DIC: Dictionary[MUSIC, AudioSetting]

func _ready() -> void:
	_load_audio_settings()
	# Los efectos breves deben terminar de sonar aunque el árbol se pause.
	effects_pool.process_mode = Node.PROCESS_MODE_ALWAYS
	for i in range(0, POOL_SIZE):
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		effects_pool.add_child(player)
		sfx_players.append(player)
	
## Un volumen opcional permite previsualizar un efecto al nivel del slider
## que se está moviendo, sin alterar la preferencia guardada de efectos.
func play_sound(sfx: SFX, volume_override: float = -1.0) -> void:
	var player: AudioStreamPlayer = get_next_sfx_player()
	var setting: AudioSetting = SFX_DIC.get(sfx)
	if not setting:
		return

	player.stream = setting.source
	player.set_meta("base_volume_db", setting.volume_db)
	var scale := sfx_volume_scale if volume_override < 0.0 else clampf(volume_override, 0.0, 1.0)
	player.volume_db = _scaled_volume_db(setting.volume_db, scale)
	player.pitch_scale = get_random_pitch(setting.pitch_randomness)
	player.bus = "SFX"
	player.play()


func get_next_sfx_player() -> AudioStreamPlayer:
	for player: AudioStreamPlayer in sfx_players:
		if not player.playing:
			return player
	
	var player: AudioStreamPlayer = AudioStreamPlayer.new()
	player.set_meta("temp", true)
	player.finished.connect(on_player_finished.bind(player))
	
	effects_pool.add_child(player)
	return player
	
func on_player_finished(player: AudioStreamPlayer) -> void:
	if player.has_meta("temp"):
		player.queue_free()
	
func get_random_pitch(randomness: float) -> float:
	if randomness == 0:
		return 1.0
	
	return randf_range(1.0 - randomness, 1.0 + randomness)

func play_music(music: MUSIC) -> void:
	var setting: AudioSetting = MUSIC_DIC.get(music)
	if not setting:
		return
	play_stream(setting.source, setting.volume_db)


## Música definida por LevelConfig; conserva el bus MUSIC.
func play_stream(stream: AudioStream, volume_db: float = -10.0) -> void:
	if stream == null:
		return
	music_player.stream = stream
	_music_base_db = volume_db
	music_player.volume_db = _scaled_volume_db(_music_base_db, music_volume_scale)
	music_player.bus = "MUSIC"
	music_player.play()


## Aplica el volumen de música al instante y lo conserva entre sesiones.
func set_music_volume(value: float) -> void:
	music_volume_scale = clampf(value, 0.0, 1.0)
	music_player.volume_db = _scaled_volume_db(_music_base_db, music_volume_scale)
	_save_audio_settings()


## Aplica el volumen de efectos, incluso a los que ya están reproduciéndose.
func set_sfx_volume(value: float) -> void:
	sfx_volume_scale = clampf(value, 0.0, 1.0)
	for child in effects_pool.get_children():
		var player := child as AudioStreamPlayer
		if player != null and player.has_meta("base_volume_db"):
			player.volume_db = _scaled_volume_db(
				float(player.get_meta("base_volume_db")), sfx_volume_scale
			)
	_save_audio_settings()


func _scaled_volume_db(base_db: float, scale: float) -> float:
	return base_db + linear_to_db(scale) if scale > 0.0 else -80.0


func _load_audio_settings() -> void:
	var file := ConfigFile.new()
	if file.load(AUDIO_SETTINGS_PATH) != OK:
		return
	music_volume_scale = clampf(float(file.get_value("audio", "music", DEFAULT_MUSIC_VOLUME)), 0.0, 1.0)
	sfx_volume_scale = clampf(float(file.get_value("audio", "sfx", DEFAULT_SFX_VOLUME)), 0.0, 1.0)


func _save_audio_settings() -> void:
	var file := ConfigFile.new()
	file.set_value("audio", "music", music_volume_scale)
	file.set_value("audio", "sfx", sfx_volume_scale)
	if file.save(AUDIO_SETTINGS_PATH) != OK:
		push_warning("No se pudo guardar el volumen de audio.")


## Pausa la pista actual sin perder su posición; devuelve si cambió el estado.
func pause_music() -> bool:
	if not music_player.playing or music_player.stream_paused:
		return false
	music_player.stream_paused = true
	return true


## Continúa la misma pista desde donde quedó pausada.
func resume_music() -> void:
	if music_player.stream_paused:
		music_player.stream_paused = false
