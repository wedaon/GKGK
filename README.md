# CarBigHun

게임 만들기 아루룽

저격총 하나로 싸우고 그 반동으로 날아다니는, 귀여운 여우 무녀의 사후세계 2D 액션 플랫포머 (Godot 4.7).

## 실행

Godot 4.7 로 `game/project.godot` 을 열고 F5. 따로 받을 그림은 없습니다.

## 폴더

- `game/` — Godot 프로젝트. 자세한 설명은 `game/README.md`.
- `tools/` — 그림·소리를 코드로 만드는 Node.js 도구 (지형 타일, 적 픽셀 그림, 효과음·배경음악 합성 등).

## 그림·소리 출처

- 지형 타일, 적, 소품, 배경, 효과음·배경음악: 모두 코드로 직접 만든 것 (`tools/`).
- 펫(고양이) 그림은 출처 팩의 라이선스를 몰라 저장소에 넣지 않았습니다 (펫은 지금 게임에서 꺼져 있음).

## 테스트

```
godot --headless --path game --fixed-fps 120 res://tests/test_runner.tscn
```
