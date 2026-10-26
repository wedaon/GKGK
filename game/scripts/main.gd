extends Node2D
## 메인 씬: 장(레벨)을 불러와 플레이어·카메라·배경에 연결하고, 장 끝 문에 닿으면 화면을 어둡게 한 뒤 다음 장으로 넘긴다.
## 장 순서와 이름은 LevelCatalog. 이야기(대화·넋 인물)는 StoryDirector, 따라오는 풀린 넋은 SoulTrail.
## 마지막 장의 저승문을 지나면 엔딩 이야기(StoryStage) 뒤 타이틀로 돌아간다.

## 시작할 장 (0부터). 스크린샷 도구가 바꿔서 쓴다. 타이틀에서 들어오면 SaveGame.pending 이 우선.
@export var start_level: int = 0
@export var fade_time: float = 0.8
## 마지막 장을 깨면 엔딩 뒤 타이틀로 돌아간다 (끄면 끝맺음 카드 뒤 제1장으로 — 테스트용)
@export var return_to_title: bool = true
## 이야기 대화·넋 인물. 2026-10-26 사용자 요청("대화창 나오는것도 빼줘")으로 꺼 둠 — 켜면 장마다 대화·넋 인물·엔딩 이야기
@export var story_enabled: bool = false

const TITLE_SCENE := "res://scenes/menu/title.tscn"
const STORY_SCENE := "res://scenes/story/story.tscn"

@onready var level: AsciiLevel = $Level
@onready var player: Player = $Player
@onready var game_camera: GameCamera = $GameCamera
@onready var backdrop: ShrineBackdrop = $Background/ShrineBackdrop
@onready var title_card: TitleCard = $Overlay/TitleCard
@onready var fader: ColorRect = $Overlay/Fader

var level_index: int = 0
var _transitioning := false
var pause_menu: PauseMenu
var trail: SoulTrail
var story: StoryDirector
var dialog: StoryDialog
## 화면 후처리 충격 (처치·피격 순간 색 번짐·블러·섬광)
var screen_fx: ScreenFx


func _enter_tree() -> void:
	# Level 은 자기 _ready 에서 맵을 만들므로, 그보다 먼저 첫 장의 맵과 장식 설정을 넣어 둔다.
	if SaveGame.pending.has("chapter"):
		start_level = int(SaveGame.pending["chapter"])
	level_index = clampi(start_level, 0, LevelCatalog.count() - 1)
	_configure_level(get_node("Level") as AsciiLevel, LevelCatalog.get_level(level_index))


func _ready() -> void:
	add_to_group(&"main")
	GameEvents.level_exit_reached.connect(_on_level_exit_reached)
	GameEvents.checkpoint_reached.connect(_on_checkpoint_reached)
	trail = SoulTrail.new()
	trail.player_path = NodePath("../Player")
	add_child(trail)
	if story_enabled:
		dialog = StoryDialog.new()
		add_child(dialog)
		story = StoryDirector.new()
		story.setup(self, dialog, trail)
		add_child(story)
	screen_fx = ScreenFx.new()
	screen_fx.add_to_group(&"screen_fx")
	add_child(screen_fx)
	pause_menu = PauseMenu.new()
	add_child(pause_menu)
	_begin_level()


## 지금 장에서 x 좌표가 속한 구간 이름 (체크포인트 알림용)
func area_name_at(x: float) -> String:
	return LevelCatalog.area_name(level_index, int(x / level.tile_size))


## 대화가 떠 있는지 (일시정지 메뉴가 묻는다)
func is_story_active() -> bool:
	return dialog != null and dialog.is_active()


func _configure_level(target: AsciiLevel, info: Dictionary) -> void:
	target.map_file = info["file"]
	target.flower_density = info.get("flowers", 0.3)


## 레벨이 만들어진 뒤: 시작점·경계·배경을 맞추고 제목 카드를 띄운다.
func _begin_level() -> void:
	var info := LevelCatalog.get_level(level_index)
	backdrop.theme = info["theme"]
	player.set_checkpoint_feet(level.player_spawn)
	# 이어하기: 저장된 체크포인트에서 시작
	if SaveGame.pending.get("chapter", -1) == level_index and SaveGame.pending.has("feet"):
		player.set_checkpoint_feet(SaveGame.pending["feet"])
	SaveGame.pending = {}
	player.kill_plane_y = level.bounds.end.y + 300.0
	game_camera.limit_left = int(level.bounds.position.x)
	game_camera.limit_top = int(level.bounds.position.y) - 400
	game_camera.limit_right = int(level.bounds.end.x)
	game_camera.limit_bottom = int(level.bounds.end.y) + 200
	player.respawn()  # 시작점으로 옮기고 HP 를 채운다 (카메라도 바로 따라붙음)
	trail.clear()
	title_card.show_chapter(info["chapter"], info["title"], info["subtitle"])
	SaveGame.save_progress(level_index, player.checkpoint_feet())
	GameEvents.level_started.emit(level_index)
	if story != null:
		story.begin_chapter(level_index)


## 체크포인트에 불이 켜지면 그 자리를 저장
func _on_checkpoint_reached(_position: Vector2) -> void:
	SaveGame.save_progress(level_index, player.checkpoint_feet())


func _on_level_exit_reached() -> void:
	if _transitioning:
		return
	_transitioning = true
	# 따라오던 넋들은 문 안 빛 장막으로 함께 올라간다
	if not level.exits.is_empty():
		trail.guide_all(level.exits[0] + Vector2(0, -60))
	if story != null:
		await story.play_exit()
	var tween := create_tween()
	tween.tween_property(fader, "color:a", 1.0, fade_time)
	await tween.finished
	var next := level_index + 1
	if next >= LevelCatalog.count():
		if return_to_title and story_enabled:
			# 엔딩 이야기 → 타이틀
			SaveGame.finish_game(LevelCatalog.count() - 1)
			Audio.stop_music(1.0)
			SaveGame.pending = {"story": [&"ending", &"epilogue"], "then": TITLE_SCENE}
			get_tree().change_scene_to_file(STORY_SCENE)
			return
		title_card.show_ending()
		await get_tree().create_timer(title_card.fade_in + title_card.hold + title_card.fade_out).timeout
		if return_to_title:
			SaveGame.finish_game(LevelCatalog.count() - 1)
			Audio.stop_music(1.0)
			get_tree().change_scene_to_file(TITLE_SCENE)
			return
		next = 0
	go_to_level(next)
	tween = create_tween()
	tween.tween_property(fader, "color:a", 0.0, fade_time)
	_transitioning = false


## 장을 바로 바꾼다 (화면 전환 없이)
func go_to_level(index: int) -> void:
	level_index = clampi(index, 0, LevelCatalog.count() - 1)
	_configure_level(level, LevelCatalog.get_level(level_index))
	level.load_map(level.map_file)
	_begin_level()
