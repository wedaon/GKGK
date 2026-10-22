extends Node
## 설정 (자동 로드 "Settings"): 소리 크기(전체·음악·효과음), 전체 화면, 화면 흔들림 세기.
## 바꾸면 바로 적용하고 user://settings.cfg 에 저장한다.

signal changed

const DEFAULT_PATH := "user://settings.cfg"
## 저장 위치 (테스트는 다른 파일을 쓴다)
var path: String = DEFAULT_PATH

## 0..1
var master_volume: float = 0.8
var music_volume: float = 0.7
var sfx_volume: float = 0.8
var fullscreen: bool = false
## 0..1 (0 이면 화면이 흔들리지 않음)
var screen_shake: float = 1.0

const KEYS := [&"master_volume", &"music_volume", &"sfx_volume", &"fullscreen", &"screen_shake"]


func _ready() -> void:
	load_settings()
	apply()


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	for key: StringName in KEYS:
		set(key, cfg.get_value("settings", String(key), get(key)))


func save_settings() -> void:
	var cfg := ConfigFile.new()
	for key: StringName in KEYS:
		cfg.set_value("settings", String(key), get(key))
	cfg.save(path)


## 값 하나를 바꾸고 적용·저장한다
func set_value(key: StringName, value: Variant) -> void:
	set(key, value)
	apply()
	save_settings()
	changed.emit()


## 0..1 크기 → 버스 dB (0 이면 거의 무음)
static func bus_db(volume: float) -> float:
	return linear_to_db(maxf(volume, 0.0001))


func apply() -> void:
	Audio.ensure_buses()
	for pair in [[&"Master", master_volume], [&"Music", music_volume], [&"SFX", sfx_volume]]:
		var index := AudioServer.get_bus_index(pair[0])
		if index >= 0:
			AudioServer.set_bus_volume_db(index, bus_db(pair[1]))
			AudioServer.set_bus_mute(index, pair[1] <= 0.001 or (pair[0] == &"Master" and Audio.MUTED))
	if DisplayServer.get_name() != "headless":
		var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != mode:
			DisplayServer.window_set_mode(mode)
