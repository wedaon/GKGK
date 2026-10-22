extends Node
## 전역 시그널 버스.
## 게임플레이(플레이어/무기/적/레벨)와 표현 계층(카메라/FX/HUD)을 느슨하게 연결한다.
## 게임플레이 코드는 "무슨 일이 일어났는지"만 알리고, 연출은 구독자가 결정한다.

## 저격 (총구 위치, 탄착 지점, 적 처치 여부)
signal shot_fired(origin: Vector2, hit_point: Vector2, hit_enemy: bool)
## 적 처치 (적 노드, 처치 위치)
signal enemy_killed(enemy: Node2D, position: Vector2)
## 한 발로 2명 이상 관통 처치 (처치 수, 탄착 지점) → 임팩트 프레임 연출
signal multi_kill(count: int, position: Vector2)
## 착지 (충돌 직전 낙하 속도)
signal player_landed(impact_speed: float)
## 플레이어 피격 (피해량, 남은 HP, 위치)
signal player_damaged(amount: int, hp: int, position: Vector2)
## 플레이어 사망 (HP 0)
signal player_died(position: Vector2)
## 반동으로 몸이 튕겨 나감 (반동 후 속도)
signal recoil_launched(velocity: Vector2)
## 리스폰 완료 → 레벨이 적을 되살린다
signal player_respawned
## 체크포인트 활성화 (리스폰 지점, 몸 중심)
signal checkpoint_reached(position: Vector2)
## 속도 돌파: 플레이어 속력이 임계값을 넘어선 순간
signal speed_barrier_broken(speed: float)
## 저승문(출구)에 들어섬 → 메인이 다음 장을 불러온다
signal level_exit_reached
## 새 장이 시작됨 (장 번호 0부터)
signal level_started(index: int)
## 점프 (발을 뗀 순간)
signal player_jumped
## 달리며 발이 땅을 디딘 순간 (발소리)
signal player_stepped
## 장전이 끝나 다시 쏠 수 있게 됨
signal rifle_reloaded
## 적이 공격 예비 동작을 시작함 / 공격을 휘두름 (적 위치)
signal enemy_telegraph(position: Vector2)
signal enemy_attacked(position: Vector2)
## 따라오던 풀린 넋들이 석등(또는 장 끝 문)에서 하늘로 올라감 (올라간 수, 석등 빛 위치)
signal souls_guided(count: int, position: Vector2)
