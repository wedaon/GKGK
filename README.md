# CarBigHun

게임 만들기 아루룽

저격총 하나로 싸우고 그 반동으로 날아다니는 여우 무녀 '여우비'의 사후세계 2D 액션 플랫포머 (Godot 4.7).
가제 '쓰담쓰담 넋길' — 사라진 넋들을 찾아 넋길을 거슬러 오르는 이야기 (`game/STORY.md`). 지금 방향: 멋지고 타격감 중심.

## 실행

Godot 4.7 로 `game/project.godot` 을 열고 F5. 따로 받을 그림은 없습니다.

## 폴더

- `game/` — Godot 프로젝트. 자세한 설명은 `game/README.md`, 이야기는 `game/STORY.md`.
- `tools/` — 그림·소리를 만드는 Node.js 도구 (지형 타일, 적 픽셀 그림, 효과음·배경음악 합성, AI 시안 자르기 등).
  - `tools/character-editor.html` — **캐릭터 파트 편집기**: 브라우저로 열면 여우비 그림이 보이고, 귀·옷·꼬리 같은 파트를 클릭해
    색·크기·위치를 바꾸거나 직접 칠할 수 있음. 'PNG 모두 저장' 한 파일을 `game/assets/sprites/player_inari/` 에 덮어쓰면 게임에 들어감.
    (여우비 그림이 바뀌면 `node tools/build-character-editor.js game tools/character-editor.html` 로 다시 만든다)
- `assets-src/` — 도구로 다시 만들 때 쓰는 원본 (AI 시안 캡처, CC0 이펙트 원본).

## 그림·소리 출처

- 지형 타일, 적, 소품, 배경, 효과음·배경음악: 코드로 직접 만든 것 (`tools/`).
- 주인공 여우비: ChatGPT 이미지 시안을 잘라 줄인 것. 염라대왕: ChatGPT. 넋(할머니·아이·떠도는 넋·넋 불빛): Gemini.
- 총구 섬광·연기: Kenney Smoke Particles (CC0, `game/assets/vfx/CREDITS.md`).
- 펫(고양이) 그림은 출처 팩의 라이선스를 몰라 저장소에 넣지 않았습니다 (펫은 지금 게임에서 꺼져 있음).

## 테스트

```
godot --headless --path game --fixed-fps 120 res://tests/test_runner.tscn
```
