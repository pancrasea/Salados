extends Node

const POOL_SIZE: int = 5
## Volúmenes iniciales y preferencias persistidas del jugador (escala 0–1).
const DEFAULT_SFX_VOLUME: float = 0.50
const DEFAULT_MUSIC_VOLUME: float = 0.65
const AUDIO_SETTINGS_PATH: String = "user://audio_settings.cfg"
var sfx_volume_scale: float = DEFAULT_SFX_VOLUME
var music_volume_scale: float = DEFAULT_MUSIC_VOLUME
var _music_base_db: float = -10.0
var _boss_music_base_db: float = -10.0
## Segundo guardado del tema del jefe entre la cinemática y cada combate.
var _boss_music_position: float = 0.0
## Igualación respecto a GAME_TRACK (-15.95 LUFS); se aplica antes del slider.
const MINIGAME_BASE_DB: float = -16.385
var _music_muffle_bus: int = -1
var _music_muffle_effect: int = -1

@onready var music_player: AudioStreamPlayer = $MusicStreamPlayer
@onready var minigame_player: AudioStreamPlayer = $MinigameMusicPlayer
@onready var boss_music_player: AudioStreamPlayer = $BossMusicPlayer
@onready var rain_player: AudioStreamPlayer = $RainPlayer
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
	MONKEY,
	ANGRY_MAN,
	ANGRY_WOMAN,
	BELL,
	LUXXO_GROWL_2,
	LUXXO_GROWL_3,
	HORN,
}

enum MUSIC {
	MAIN_THEME,
	GAME_TRACK
}

@export var SFX_DIC: Dictionary[SFX, AudioSetting]
@export var MUSIC_DIC: Dictionary[MUSIC, AudioSetting]

func _ready() -> void:
	_load_audio_settings()
	_prepare_music_muffle()
	_prepare_rain_loop()
	var minigame_stream := minigame_player.stream as AudioStreamMP3
	if minigame_stream != null:
		minigame_stream.loop = true
	minigame_player.volume_db = _scaled_volume_db(MINIGAME_BASE_DB, music_volume_scale)
	# El minijuego se procesa aunque la jornada quede pausada.
	minigame_player.process_mode = Node.PROCESS_MODE_ALWAYS
	call_deferred("_bind_rain_effect")
	# Los efectos breves deben terminar de sonar aunque el árbol se pause.
	effects_pool.process_mode = Node.PROCESS_MODE_ALWAYS
	for i in range(0, POOL_SIZE):
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		effects_pool.add_child(player)
		sfx_players.append(player)


## El filtro vive solo en MUSIC. Crea ese bus si el layout del proyecto no
## lo trae, sin afectar los efectos de sonido ni cambiar la pista actual.
func _prepare_music_muffle() -> void:
	_music_muffle_bus = AudioServer.get_bus_index(&"MUSIC")
	if _music_muffle_bus < 0:
		AudioServer.add_bus()
		_music_muffle_bus = AudioServer.get_bus_count() - 1
		AudioServer.set_bus_name(_music_muffle_bus, "MUSIC")
		AudioServer.set_bus_send(_music_muffle_bus, &"Master")
	var filter := AudioEffectLowPassFilter.new()
	filter.cutoff_hz = 900.0
	filter.db = AudioEffectFilter.FILTER_24DB
	AudioServer.add_bus_effect(_music_muffle_bus, filter)
	_music_muffle_effect = AudioServer.get_bus_effect_count(_music_muffle_bus) - 1
	AudioServer.set_bus_effect_enabled(_music_muffle_bus, _music_muffle_effect, false)


## Mantiene la música reproduciéndose mientras el menú pausa el árbol y
## activa un paso bajo; al salir restaura el sonido y el modo de proceso.
func set_music_muffled(enabled: bool) -> void:
	if _music_muffle_bus < 0 or _music_muffle_effect < 0:
		return
	music_player.process_mode = Node.PROCESS_MODE_ALWAYS if enabled else Node.PROCESS_MODE_INHERIT
	rain_player.process_mode = Node.PROCESS_MODE_ALWAYS if enabled else Node.PROCESS_MODE_INHERIT
	AudioServer.set_bus_effect_enabled(_music_muffle_bus, _music_muffle_effect, enabled)


## Repite los 20 segundos importados sin modificar el recurso WAV compartido.
func _prepare_rain_loop() -> void:
	var source := rain_player.stream as AudioStreamWAV
	if source == null:
		push_warning("RainPlayer necesita rain.wav como AudioStreamWAV.")
		return
	var loop := source.duplicate() as AudioStreamWAV
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_begin = 0
	loop.loop_end = int(roundf(loop.get_length() * loop.mix_rate))
	rain_player.stream = loop
	rain_player.volume_db = _scaled_volume_db(_music_base_db, music_volume_scale)


## GameManager se crea después de AudioManager; enlaza su señal al diferido.
func _bind_rain_effect() -> void:
	var game_manager := get_node_or_null("/root/GameManager")
	if game_manager == null:
		return
	var effect_signal: Signal = game_manager.get("salinity_effect_changed")
	effect_signal.connect(_on_salinity_effect_changed)
	_on_salinity_effect_changed(game_manager.get("active_salinity_effect") as LevelEffect)


func _on_salinity_effect_changed(effect: LevelEffect) -> void:
	if effect != null and effect.effect_id == "rain":
		if not rain_player.playing:
			rain_player.volume_db = music_player.volume_db
			rain_player.play()
	else:
		stop_rain()


## Detiene el ambiente al terminar o abandonar el nivel.
func stop_rain() -> void:
	rain_player.stop()
	
## Un volumen opcional permite previsualizar un efecto al nivel del slider
## que se está moviendo. El multiplicador de pitch solo afecta esta reproducción.
func play_sound(sfx: SFX, volume_override: float = -1.0, pitch_multiplier: float = 1.0) -> void:
	var player: AudioStreamPlayer = get_next_sfx_player()
	var setting: AudioSetting = SFX_DIC.get(sfx)
	if not setting:
		return

	player.stream = setting.source
	player.set_meta("base_volume_db", setting.volume_db)
	var scale := sfx_volume_scale if volume_override < 0.0 else clampf(volume_override, 0.0, 1.0)
	player.volume_db = _scaled_volume_db(setting.volume_db, scale)
	player.pitch_scale = get_random_pitch(setting.pitch_randomness) * pitch_multiplier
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
	# Las pistas de nivel se repiten aunque un MP3 nuevo aún no se haya reimportado.
	var mp3 := stream as AudioStreamMP3
	if mp3 != null:
		mp3.loop = true
	music_player.stream = stream
	_music_base_db = volume_db
	music_player.volume_db = _scaled_volume_db(_music_base_db, music_volume_scale)
	rain_player.volume_db = music_player.volume_db
	music_player.bus = "MUSIC"
	music_player.play()
	music_player.stream_paused = false


## Aplica el volumen de música al instante y lo conserva entre sesiones.
func set_music_volume(value: float) -> void:
	music_volume_scale = clampf(value, 0.0, 1.0)
	music_player.volume_db = _scaled_volume_db(_music_base_db, music_volume_scale)
	minigame_player.volume_db = _scaled_volume_db(MINIGAME_BASE_DB, music_volume_scale)
	boss_music_player.volume_db = _scaled_volume_db(_boss_music_base_db, music_volume_scale)
	rain_player.volume_db = music_player.volume_db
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


## Inicia o reanuda el tema del gusanito sin perder su posición entre cinemática y combate.
## minimum_position permite saltar la introducción al entrar al combate.
## Devuelve si la música normal se pausó para que el llamador pueda restaurarla.
func play_boss_music(stream: AudioStream, volume_db: float, minimum_position: float = 0.0) -> bool:
	if stream == null:
		return false
	var resume_level := pause_music()
	if boss_music_player.stream != stream:
		boss_music_player.stop()
		boss_music_player.stream = stream
		_boss_music_position = 0.0
	var mp3 := stream as AudioStreamMP3
	if mp3 != null:
		mp3.loop = true
	_boss_music_base_db = volume_db
	boss_music_player.volume_db = _scaled_volume_db(volume_db, music_volume_scale)
	if boss_music_player.playing:
		_boss_music_position = boss_music_player.get_playback_position()
		if _boss_music_position >= minimum_position:
			return resume_level
	# Detener antes de iniciar desde otro segundo evita solapar la reproducción anterior.
	boss_music_player.stop()
	boss_music_player.stream_paused = false
	boss_music_player.play(maxf(_boss_music_position, minimum_position))
	return resume_level


## Pausa el tema especial conservando el segundo exacto de reproducción.
func pause_boss_music() -> void:
	if boss_music_player.playing:
		_boss_music_position = boss_music_player.get_playback_position()
		boss_music_player.stop()


## Libera la pista al finalizar el encuentro o salir del nivel.
func stop_boss_music() -> void:
	boss_music_player.stop()
	boss_music_player.stream_paused = false
	boss_music_player.stream = null
	_boss_music_position = 0.0


## Pausa la pista del nivel y continúa la pista compartida de minijuegos.
## Devuelve si la pista del nivel estaba sonando para restaurarla al cerrar.
func begin_minigame_music() -> bool:
	var resume_level := pause_music()
	if minigame_player.stream_paused:
		minigame_player.stream_paused = false
	elif not minigame_player.playing:
		minigame_player.play()
	return resume_level


## Conserva el segundo actual de la pista de minijuegos para la próxima vez.
func end_minigame_music(resume_level: bool) -> void:
	if minigame_player.playing and not minigame_player.stream_paused:
		minigame_player.stream_paused = true
	if resume_level:
		resume_music()
