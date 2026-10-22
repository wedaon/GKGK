extends Node
## 진행 저장 (자동 로드 "SaveGame"): 지금 장, 마지막 체크포인트(발 위치), 열린 장 수.
## 장을 시작할 때와 체크포인트에 불을 켤 때 저장하고, 타이틀의 "이어하기"가 그 자리에서 다시 시작한다.

const DEFAULT_PATH := "user://save.cfg"
## 저장 위치 (테스트는 다른 파일을 쓴다)
var path: String = DEFAULT_PATH

## 타이틀에서 고른 시작 지점을 메인 씬에 넘기는 칸: {"chapter": int, "feet": Vector2 (없으면 장 시작점)}
var pending: Dictionary = {}


func has_save() -> bool:
	return FileAccess.file_exists(path) and not load_progress().is_empty()


## 진행을 저장한다. 열린 장 수는 지금까지 가장 멀리 간 장을 기억한다.
func save_progress(chapter: int, feet: Vector2) -> void:
	var cfg := ConfigFile.new()
	cfg.load(path)
	cfg.set_value("progress", "chapter", chapter)
	cfg.set_value("progress", "feet", feet)
	cfg.set_value("progress", "unlocked", maxi(chapter, int(cfg.get_value("progress", "unlocked", 0))))
	cfg.save(path)


## {"chapter", "feet", "unlocked"} — 저장이 없으면 빈 사전
func load_progress() -> Dictionary:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK or not cfg.has_section_key("progress", "chapter"):
		return {}
	return {
		"chapter": int(cfg.get_value("progress", "chapter", 0)),
		"feet": cfg.get_value("progress", "feet", Vector2.ZERO),
		"unlocked": int(cfg.get_value("progress", "unlocked", 0)),
	}


## 지금까지 열린 마지막 장 번호 (장 선택에 쓴다). 저장이 없으면 0.
func unlocked_chapter() -> int:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return 0
	return int(cfg.get_value("progress", "unlocked", 0))


## 끝까지 깼을 때: 이어할 자리는 지우되 열린 장은 남긴다
func finish_game(last_chapter: int) -> void:
	var cfg := ConfigFile.new()
	cfg.load(path)
	cfg.set_value("progress", "unlocked", maxi(last_chapter, int(cfg.get_value("progress", "unlocked", 0))))
	cfg.set_value("progress", "cleared", true)
	if cfg.has_section_key("progress", "chapter"):
		cfg.erase_section_key("progress", "chapter")
	if cfg.has_section_key("progress", "feet"):
		cfg.erase_section_key("progress", "feet")
	cfg.save(path)


## 이야기: 이미 본 이야기 지점(StoryScript 의 id)은 다시 띄우지 않는다
func story_seen(id: String) -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return false
	return (cfg.get_value("story", "seen", PackedStringArray()) as PackedStringArray).has(id)


func mark_story_seen(id: String) -> void:
	var cfg := ConfigFile.new()
	cfg.load(path)
	var seen: PackedStringArray = cfg.get_value("story", "seen", PackedStringArray())
	if not seen.has(id):
		seen.append(id)
		cfg.set_value("story", "seen", seen)
		cfg.save(path)


## 처음부터 시작할 때: 본 이야기를 모두 잊는다
func reset_story() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(path) == OK and cfg.has_section("story"):
		cfg.erase_section("story")
		cfg.save(path)


func clear() -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
