extends Node
## 소리 담당 (자동 로드 "Audio").
## 게임 이벤트(GameEvents)를 듣고 알맞은 효과음을 내고, 장이 바뀌면 배경음악을 부드럽게 바꾼다.
## 게임플레이 코드는 소리를 직접 부르지 않는다 — 다른 연출(FX·카메라)과 같은 방식.
## 소리 파일은 spirit-sniper/tools/make-sfx.js · make-music.js 가 코드로 합성한 것.

const SFX_DIR := "res://assets/audio/sfx/"
const MUSIC_DIR := "res://assets/audio/music/"
## 효과음별 기본 음량 (dB). 파일은 모두 비슷한 최대 음량으로 만들어져 있어 여기서 균형을 잡는다.
const SFX_LEVELS := {
	&"shoot": 0.0, &"reload": -5.0, &"kill": -3.0, &"multikill": -2.0,
	&"hurt": -2.0, &"death": -2.0, &"jump": -9.0, &"land": -9.0, &"step": -14.0,
	&"launch": -9.0, &"speed": -9.0, &"checkpoint": -4.0, &"respawn": -6.0, &"gate": -3.0,
	&"telegraph": -11.0, &"enemy_attack": -11.0,
	&"ui_move": -8.0, &"ui_confirm": -4.0, &"ui_back": -5.0, &"pause": -5.0,
}
## 같은 소리가 반복돼도 덜 질리게 음높이를 조금씩 흔든다 (비율)
const PITCH_JITTER := {&"shoot": 0.04, &"step": 0.12, &"jump": 0.05, &"land": 0.08, &"kill": 0.04, &"enemy_attack": 0.08, &"ui_move": 0.03}
## 같은 소리를 이보다 짧은 간격으로는 다시 내지 않는다 (초) — 여러 적이 한꺼번에 죽을 때 등
const MIN_INTERVAL := 0.045
const CHAPTER_MUSIC: Array[StringName] = [&"ch1", &"ch2", &"ch3"]
const VOICES := 14
## 소리를 잠시 모두 꺼 둔다 (2026-10-22 사용자 요청 "사운드 아직은 꺼 주고"). 효과음·음악을 고르는 규칙은 그대로 두고
## 마스터 버스만 음소거한다 (Settings.apply 가 함께 본다). 다시 켜려면 false 로.
const MUTED := true
## 일시정지 중 배경음악을 줄이는 양 (dB)
const PAUSE_DUCK_DB := -8.0

var _sfx: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _last_played: Dictionary = {}
var _music: Array[AudioStreamPlayer] = []
var _music_index := 0
var current_music: StringName = &""
var _music_tween: Tween


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # 일시정지 메뉴에서도 소리가 나도록
	ensure_buses()


## 음악·효과음 버스 (설정에서 따로 크기를 조절). 이미 있으면 그대로.
static func ensure_buses() -> void:
	for bus_name in [&"Music", &"SFX"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var index := AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, bus_name)
			AudioServer.set_bus_send(index, &"Master")


func _ready() -> void:
	for sfx_name in SFX_LEVELS:
		var path := SFX_DIR + String(sfx_name) + ".wav"
		if ResourceLoader.exists(path):
			_sfx[sfx_name] = load(path)
	for i in VOICES:
		var player := AudioStreamPlayer.new()
		player.bus = &"SFX"
		add_child(player)
		_pool.append(player)
	for i in 2:
		var player := AudioStreamPlayer.new()
		player.bus = &"Music"
		player.volume_db = -80.0
		add_child(player)
		_music.append(player)
	GameEvents.shot_fired.connect(func(_o: Vector2, _h: Vector2, _e: bool) -> void: play(&"shoot"))
	GameEvents.enemy_killed.connect(func(_e: Node2D, _p: Vector2) -> void: play(&"kill"))
	GameEvents.multi_kill.connect(func(_c: int, _p: Vector2) -> void: play(&"multikill"))
	GameEvents.player_landed.connect(_on_landed)
	GameEvents.player_damaged.connect(func(_a: int, hp: int, _p: Vector2) -> void:
		if hp > 0:  # 쓰러지는 한 방이면 쓰러짐 소리만
			play(&"hurt"))
	GameEvents.player_died.connect(func(_p: Vector2) -> void: play(&"death"))
	GameEvents.recoil_launched.connect(func(_v: Vector2) -> void: play(&"launch"))
	GameEvents.player_respawned.connect(func() -> void: play(&"respawn"))
	GameEvents.checkpoint_reached.connect(func(_p: Vector2) -> void: play(&"checkpoint"))
	GameEvents.speed_barrier_broken.connect(func(_s: float) -> void: play(&"speed"))
	GameEvents.level_exit_reached.connect(func() -> void: play(&"gate"))
	GameEvents.level_started.connect(func(index: int) -> void: play_music(CHAPTER_MUSIC[clampi(index, 0, CHAPTER_MUSIC.size() - 1)]))
	GameEvents.player_jumped.connect(func() -> void: play(&"jump"))
	GameEvents.player_stepped.connect(func() -> void: play(&"step"))
	GameEvents.rifle_reloaded.connect(func() -> void: play(&"reload"))
	GameEvents.enemy_telegraph.connect(func(_p: Vector2) -> void: play(&"telegraph"))
	GameEvents.enemy_attacked.connect(func(_p: Vector2) -> void: play(&"enemy_attack"))


## 효과음 하나를 낸다. volume_db 는 기본 음량에 더하는 값.
func play(sfx_name: StringName, volume_db: float = 0.0, pitch: float = 1.0) -> AudioStreamPlayer:
	if not _sfx.has(sfx_name):
		return null
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_last_played.get(sfx_name, -1.0)) < MIN_INTERVAL:
		return null
	_last_played[sfx_name] = now
	var player := _free_voice()
	player.stream = _sfx[sfx_name]
	player.volume_db = float(SFX_LEVELS.get(sfx_name, 0.0)) + volume_db
	var jitter: float = PITCH_JITTER.get(sfx_name, 0.0)
	player.pitch_scale = pitch * (1.0 + randf_range(-jitter, jitter))
	player.play()
	return player


## 놀고 있는 목소리, 없으면 가장 오래 울린 목소리를 빌린다
func _free_voice() -> AudioStreamPlayer:
	var oldest := _pool[0]
	for player in _pool:
		if not player.playing:
			return player
		if player.get_playback_position() > oldest.get_playback_position():
			oldest = player
	return oldest


func _on_landed(impact_speed: float) -> void:
	if impact_speed > 260.0:
		play(&"land", lerpf(-6.0, 2.0, clampf((impact_speed - 260.0) / 900.0, 0.0, 1.0)))


## 배경음악을 바꾼다 (같은 곡이면 그대로). 이전 곡은 fade 초 동안 줄이고 새 곡을 키운다.
func play_music(music_name: StringName, fade: float = 1.2) -> void:
	if music_name == current_music:
		return
	var path := MUSIC_DIR + String(music_name) + ".wav"
	if not ResourceLoader.exists(path):
		return
	current_music = music_name
	var old := _music[_music_index]
	_music_index = 1 - _music_index
	var new := _music[_music_index]
	new.stream = load(path)
	new.volume_db = -40.0
	new.play()
	if _music_tween:
		_music_tween.kill()
	_music_tween = create_tween().set_parallel(true)
	_music_tween.tween_property(new, "volume_db", 0.0, fade).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if old.playing:
		_music_tween.tween_property(old, "volume_db", -60.0, fade).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		_music_tween.chain().tween_callback(old.stop)


func stop_music(fade: float = 0.8) -> void:
	current_music = &""
	if _music_tween:
		_music_tween.kill()
	_music_tween = create_tween().set_parallel(true)
	for player in _music:
		if player.playing:
			_music_tween.tween_property(player, "volume_db", -60.0, fade)
	_music_tween.chain().tween_callback(func() -> void:
		for player in _music:
			player.stop())


## 일시정지 중에는 음악을 조금 줄인다
func set_paused_duck(on: bool) -> void:
	var bus := AudioServer.get_bus_index(&"Music")
	if bus >= 0:
		AudioServer.set_bus_volume_db(bus, Settings.bus_db(Settings.music_volume) + (PAUSE_DUCK_DB if on else 0.0))
