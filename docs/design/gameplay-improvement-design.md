# 딸기게임 · 플레이 개선 구현 설계

> 기준 문서: [gameplay-plan.md](gameplay-plan.md)
> 기준 코드: `cd099f3` (Godot 4.6.1, GDScript)
> 범위: 기획서 2장의 4개 항목과 3장의 경계 사례(초기 보드에 가능한 수 보장)

---

## 0. 요약

| # | 항목 | 핵심 설계 | 주요 파일 |
|---|---|---|---|
| 0 | 선행 리팩터링 | `Field`를 보드 크기·숫자·입력 허용 여부를 주입받는 재사용 컴포넌트로 바꾼다. 합계칩은 화면 좌표 UI(`SumChip`)로 분리한다. | Field.gd, Main.gd, GameManager.gd, 신규 SumChip.gd |
| 1 | 선택 범위·합계 표시 | 선택 상태 4단계(없음/부족/정확히 10/초과). 사각형은 윤곽선만, 셀은 모서리 표시, 합계칩은 뷰포트 안으로 위치를 보정한다. 손을 놓은 위치로 선택을 다시 계산한다. | Field.gd, SelectionBox.gd, Apple.gd, SumChip.gd, UI.gd |
| 2 | 일일 도전 입장 안내 | 타이틀에 상태별 버튼 문구와 안내 문구 3종을 둔다. 저장 형식은 바꾸지 않는다. | Title.gd, 번역 CSV |
| 3 | 빈칸 활용 미니 레슨 | 독립 오버레이 `Lesson`이 `Field`를 1×4 보드(3·4·6·7)로 재사용한다. 게임·기록 상태에 접근하지 않는다. | 신규 Lesson.gd/Lesson.tscn, Title.gd, Settings.gd |
| 4 | 같은 판 기록 비교 | `GameSession`에 저장하지 않는 비교 기준(시드, 직전 점수)을 둔다. 연습 결과창에 차이를 표시한다. | GameSession.gd, UI.gd |
| 5 | 초기 보드 가능 수 보장 | 생성 직후 가능한 수가 없으면 같은 RNG로 다시 생성한다. 기존 시드의 보드는 바뀌지 않는다. | Field.gd |

구현 순서: **0 → 5 → 1 → 2 → 4 → 3**. 레슨(3)은 0·1이 끝나야 같은 피드백을 재사용할 수 있으므로 마지막에 둔다.

---

## 1. 현재 구조와 문제 지점

```
Main (Node2D)
├── GameManager   상태 READY/PLAYING/PAUSED/OVER, 점수, 종료 판정
├── Field         17×10 보드 생성(GameSession.board_seed), 드래그 입력, 합 계산, 힌트
│   ├── AppleContainer → Apple ×170 (TextureButton: Label, ColorRect 순서)
│   ├── SelectionBox  (ColorRect, 채움색 빨강/파랑)
│   ├── sum_label     (Field 로컬 좌표, 포인터 +18,-48 고정)
│   └── hint_box
└── Ui (CanvasLayer)  HUD, 결과창, 설정 열기
```

| 문제 | 원인 코드 | 영향 |
|---|---|---|
| 합계가 화면 밖으로 밀림 | `Field._on_drag_update`: `sum_label.position = pos + Vector2(18, -48)`. Field 로컬 좌표이고 Field 스케일을 받는다. | 상단·우측 끝, 배너 영역에서 숫자가 잘린다. |
| 성공색이 숫자를 가림 | `Apple.tscn`에서 `ColorRect`가 `Label` 뒤 형제라 숫자 위에 칠해진다. `COLOR_VALID`가 빨간 딸기 위에 빨강. | 선택된 숫자를 읽기 어렵다. |
| 놓은 위치와 판정 불일치 | `_on_drag_end`는 마지막 MouseMotion의 `selected_apples`를 그대로 쓴다. | 손을 떼는 순간의 미세 이동이 반영되지 않는다. |
| 레슨에 재사용 불가 | `Field`가 `COLS/ROWS` 상수, `../GameManager`, `GameSession.board_seed`에 직접 의존한다. | 독립 예제 보드를 만들려면 같은 로직을 복제해야 한다. |
| 초기 가능 수 미보장 | `_generate_numbers`는 합이 10의 배수인지만 본다. | 첫 튜토리얼(READY, 타이머 정지)에서 이론상 진행 불가. |

---

## 2. 선행 리팩터링 — Field 재사용화

### 2.1 Field 공개 API

```gdscript
# Field.gd
signal apples_removed(count: int, world_pos: Vector2)
signal difficulty_calculated(level: int)
signal selection_changed(total: int, count: int, screen_pos: Vector2)  # 신규
signal selection_cleared                                               # 신규

var cols: int = 17
var rows: int = 10
var input_gate: Callable = func() -> bool: return true   # 입력 허용 여부

func setup_random(board_seed: int) -> void        # 기존 generate_field(seed) 대체
func setup_numbers(numbers: Array[int], c: int, r: int) -> void  # 레슨·테스트용 주입
```

- `COLS/ROWS` 상수는 `cols/rows` 변수로 바꾼다. `APPLE_SIZE`(50)는 상수로 유지한다.
- `_ready()`에서 보드를 자동 생성하지 않는다. 소유자가 `setup_*`을 호출한다.
  - Main: 초기화 순서를 `Main._ready()` 한 곳에서 정한다. Godot은 자식의 `_ready`를 먼저 실행하므로, 부모인 Main의 `_ready` 시점에는 GameManager·Field·Ui가 모두 준비되어 있다.
    ```gdscript
    # Main._ready()
    field.input_gate = gm.accepts_input
    field.setup_random(GameSession.board_seed)   # 시드 0이면 새 시드 (현행 동작 유지)
    gm.start_game()
    ui.on_game_started()                          # 튜토리얼 안내·힌트 버튼 초기 표시
    ```
    `GameManager._ready()`나 `UI._ready()`에서 보드를 만들거나 `start_game()`을 부르지 않는다. 형제 사이의 `_ready` 순서(GameManager → Field → Ui)에 의존하면 Field의 `@onready` 참조가 비어 있는 시점에 호출될 수 있기 때문이다.
  - Lesson: `setup_numbers([3, 4, 6, 7], 4, 1)`.
- `get_node("../GameManager")` 의존을 제거한다. 입력 차단은 `input_gate.call()`로만 판단한다.
- 난이도 평가(`_evaluate_difficulty`)는 `setup_random`에서만 실행한다. 17×10 기준으로 튜닝된 값이기 때문이다.
- `Main.gd`의 `COLS/ROWS/BASE_*` 스케일 계산은 그대로 둔다(본 게임은 계속 17×10).

### 2.2 합계칩 분리 — SumChip

합계칩은 Field 자식이 아니라 각 화면의 CanvasLayer에 둔다. 위치 보정과 글자 크기가 보드 스케일의 영향을 받지 않게 하기 위해서다.

```gdscript
# SumChip.gd (PanelContainer + Label, mouse_filter = IGNORE)
func show_sum(total: int, count: int, screen_pos: Vector2, safe_rect: Rect2) -> void
func hide_chip() -> void
static func place(chip_size: Vector2, pointer: Vector2, safe_rect: Rect2) -> Vector2  # 순수 함수, 테스트 대상
```

- UI와 Lesson이 각각 하나씩 생성하고, 해당 Field의 `selection_changed/selection_cleared`에 연결한다.
- `screen_pos`는 Field가 `get_global_transform_with_canvas() * local_pos`로 변환해서 보낸다.

---

## 3. 선택 범위와 합계 표시

### 3.1 상태 정의

`Field`가 드래그 갱신마다 선택 상태를 계산한다.

| 상태 | 조건 | 사각형(SelectionBox) | 셀(Apple) | 합계칩 |
|---|---|---|---|---|
| `NONE` | 선택 0개 | 얇은 윤곽 2px, 크림 #FFF2CD 60% | 표시 없음 | 숨김 |
| `UNDER` | 합 1~9 | 얇은 윤곽 2px, 크림 | 네 모서리 L자 표시(크림) | `7 / 10` |
| `EXACT` | 합 = 10 | 굵은 윤곽 4px, 크림 100% | 모서리 표시 + 연한 채움(크림 25%) | `✓ 10` (강조 배경) |
| `OVER` | 합 > 10 | 얇은 윤곽 2px, 주황 #FFB25B | 모서리 표시(주황) | `12 / 10 ↑` (주황 배경) |

- 드래그 시작 후 4px 미만 이동은 기존과 같이 단순 탭으로 보고 아무것도 표시하지 않는다.
- 색은 [image-production-plan.md](image-production-plan.md)의 강조색(#FFF2CD)을 따른다. 새 딸기 이미지 적용 전후 모두 같은 규칙으로 동작한다.
- 상태값은 `enum SelState { NONE, UNDER, EXACT, OVER }`로 Field에 두고, Apple과 SelectionBox에 그대로 넘긴다.

### 3.2 SelectionBox — 채움 대신 윤곽

- 기존 빈 스텁 `SelectionBox.gd`를 `extends Control`로 바꾸고 `_draw()`에서 `draw_rect(Rect2(Vector2.ZERO, size), color, false, width)`로 윤곽만 그린다.
- `Field.tscn`의 `SelectionBox` 노드 타입을 `ColorRect`에서 `Control`로 바꾼다.
- 공개 함수: `set_state(state: int)` → 색·두께 갱신 후 `queue_redraw()`.

### 3.3 Apple — 숫자를 상태색보다 앞에

- `Apple._ready()`에서 `move_child(overlay, 0)`으로 `ColorRect`를 `Label` 앞(아래)으로 옮긴다. `.tscn` 수정 없이 그리기 순서를 바꾼다.
- 모서리 표시는 `Apple._draw()`에서 그린다. Control의 `_draw()`는 텍스처 위, 자식 Label 아래에 그려진다.
  - 길이 12px, 두께 3px의 L자 네 개를 셀 외곽(1px 안쪽)에 그린다.
- 상태 API를 단순화한다.

```gdscript
enum State { NORMAL, SELECTED, REMOVED }
func set_state(new_state: State, sel: int = 0) -> void   # sel = Field.SelState
```

### 3.4 합계칩 위치 규칙 (`SumChip.place`)

입력은 칩 크기 `s`, 포인터 화면 좌표 `p`, 안전 영역 `safe`다.

1. 기본 위치는 포인터 오른쪽 위다: `(p.x + 24, p.y - 24 - s.y)`. 손가락에 가리지 않는다.
2. 오른쪽이 `safe.end.x`를 넘으면 왼쪽으로 뒤집는다: `x = p.x - 24 - s.x`.
3. 위쪽이 `safe.position.y`보다 작으면 아래로 뒤집는다: `y = p.y + 40`.
4. 마지막으로 `safe` 안으로 clamp한다.

`safe`는 뷰포트 전체에서 하단 배너 높이(`AdManager.get_banner_vp_height()`)를 뺀 영역이다. 레슨에서도 같은 값을 쓴다.

### 3.5 판정 변경

| 변경 | 내용 | 이유 |
|---|---|---|
| 놓은 위치로 재계산 | `_on_drag_end(pos)`에서 `get_apples_in_rect(Rect2(drag_start, pos - drag_start).abs())`로 다시 계산한 뒤 판정한다. | 마지막 미세 이동을 반영한다. 기획서의 "범위를 줄이면 즉시 새 합계로 복귀"와 같은 결과를 놓는 순간에도 보장한다. |
| 경계 포함 | 중심점 판정을 `Rect2.has_point`(오른쪽·아래 경계 제외)에서 양 끝을 포함하는 비교로 바꾼다. | 높이나 너비가 0인 직선 드래그도 중심을 지나면 선택된다. 네 방향 드래그의 결과가 같아진다. |
| 연출과 입력 분리 | 제거 연출(0.18초 페이드)은 지금처럼 트윈만 쓰고 입력 잠금을 두지 않는다. 성공 시 합계칩은 즉시 숨긴다. | 다음 드래그를 막지 않는다. |

### 3.6 글리프 확인

`✓`는 글리프 대신 `assets/ui/check.png` 아이콘(잉크색으로 곱함)을 합계칩 앞에 그린다. `↑`는 기본 폰트에 없을 수 있어 Godot 시스템 폰트 대체에 의존한다. 실기기에서 깨지면 번역 키 `SUM_OVER`의 문구만 바꾼다.

| 키 | ko | en | ja |
|---|---|---|---|
| `SUM_PROGRESS` | `%d / 10` | `%d / 10` | `%d / 10` |
| `SUM_EXACT` | `10` (앞에 체크 아이콘) | `10` | `10` |
| `SUM_OVER` | `%d / 10 ↑` | `%d / 10 ↑` | `%d / 10 ↑` |

---

## 4. 일일 도전 입장 안내

### 4.1 표시 상태

저장값은 현행 `daily_date`, `daily_score`(-1 = 미완료)를 그대로 쓴다.

| 상태 | 판정 | 버튼 문구 | 버튼 아래 안내 |
|---|---|---|---|
| 오늘 미입장 | `daily_date != today` | 오늘의 퍼즐 | 오늘의 첫 판만 기록돼요. 시작하면 도전 기회가 사용돼요. |
| 오늘 완료 | `daily_date == today` 이고 `daily_score >= 0` | 오늘 판 연습 · 첫 기록 82점 | (숨김) |
| 입장 후 미완료 | `daily_date == today` 이고 `daily_score == -1` | 오늘 판 연습 · 첫 도전 미완료 | (숨김) |

- 0점 완료는 `daily_score == 0`이므로 "첫 기록 0점"으로 표시되어 미완료와 구분된다.
- 확인창은 추가하지 않는다.

### 4.2 구현

- `Title.gd`: `daily_note` Label(폰트 14, 자동 줄바꿈)을 `daily_btn` 바로 아래에 추가한다. `_refresh_ui()`에서 위 표대로 갱신한다.
- 날짜가 바뀌는 경우: `NOTIFICATION_APPLICATION_FOCUS_IN`에서 `_refresh_ui()`를 호출한다. 기존의 "누를 때 표시 상태와 실제 상태가 다르면 갱신만 하고 시작하지 않음" 방어는 유지한다.
- 타이틀 세로 공간: 현재 VBox 합계가 약 460px이고, 안내(약 40px)와 규칙 보기 버튼(5장, 48px)을 더하면 620px 뷰포트에 빠듯하다. VBox `separation`을 20 → 12, 버튼 높이를 64/56 → 56/48로 줄인다.

| 키 | ko | en | ja |
|---|---|---|---|
| `DAILY_NOTE` | 오늘의 첫 판만 기록돼요. 시작하면 도전 기회가 사용돼요. | Only today's first game is recorded. Starting uses your attempt. | 記録されるのは今日の最初の1回だけ。開始すると挑戦権を使います。 |
| `DAILY_PRACTICE_SCORE` | 오늘 판 연습 · 첫 기록 %d점 | Practice today's board · First score %d | 今日の盤面で練習・初回記録 %d点 |
| `DAILY_PRACTICE_INCOMPLETE` | 오늘 판 연습 · 첫 도전 미완료 | Practice today's board · First try unfinished | 今日の盤面で練習・初回未完了 |

`DAILY_PRACTICE_BUTTON` 키는 쓰지 않게 되므로 삭제한다.

### 4.3 검증 시나리오와 기대값

| 순서 | 조작 | 기대 |
|---|---|---|
| 1 | 미입장 상태에서 타이틀 | 버튼 "오늘의 퍼즐", 안내 표시 |
| 2 | 일일 입장 직후 앱 종료 → 재실행 | "첫 도전 미완료", 안내 숨김 |
| 3 | (다른 날) 일일 0점으로 종료 | "첫 기록 0점" |
| 4 | (다른 날) 일일 양수 점수 종료 | "첫 기록 N점" |
| 5 | 일반 게임·일일 연습 플레이 | `daily_score` 불변 |
| 6 | 다음 날 첫 진입 | 1번 상태로 복귀 |

---

## 5. 빈칸 활용 미니 레슨

### 5.1 진입점

| 위치 | 추가 요소 | 동작 |
|---|---|---|
| 타이틀 | `규칙 보기` 버튼(설정 버튼 위) | 레슨 오버레이를 연다. |
| 설정창(타이틀·인게임 공통) | `규칙 보기` 버튼 | 설정창 위(layer 20)에 레슨을 연다. 닫으면 설정창으로 돌아온다. |

인게임에서 설정을 열면 이미 `GameManager.pause_game()` 상태다. 레슨은 GameManager를 건드리지 않으므로 레슨을 닫고 설정을 닫으면 기존 `resume_game()`이 "열기 전 상태"를 그대로 복원한다. 레슨 자체에는 정지·복원 로직이 필요 없다.

설정창은 지금도 개인정보 옵션까지 보이면 높이가 650px로 620px 뷰포트를 넘는다. 버튼을 추가하므로 메인 패널 내용을 `ScrollContainer`로 감싸고, 패널 높이를 `min(계산값, 뷰포트 높이 - 20)`으로 제한한다.

### 5.2 구성 — `scenes/Lesson.tscn` + `scripts/Lesson.gd`

```
Lesson (CanvasLayer, layer = 20)
├── Dim        ColorRect 전체 화면, 검정 70%, mouse_filter = STOP (아래 UI 클릭 차단)
├── Panel      중앙 520×300
│   ├── Message  Label (단계 안내)
│   ├── Board    Field 인스턴스 (setup_numbers([3,4,6,7], 4, 1), 스케일 1.6)
│   └── CloseBtn Button (항상 표시, 완료 후 문구가 "돌아가기"로 바뀜)
└── SumChip
```

- `Field.input_gate`는 `func(): return step != Step.DONE`이다.
- 본 게임 Field의 입력은 이미 `accepts_input() == false`(PAUSED)라 무시되고, 타이틀에는 Field가 없다. 두 Field가 동시에 입력을 처리하는 경우는 없다.

### 5.3 진행 규칙

보드 `3 · 4 · 6 · 7`에서 합 10인 직사각형은 `[4,6]` 하나뿐이다. 이를 지우면 `3 · _ · _ · 7`에서 `[3,7]`(빈칸 포함)만 남는다. 따라서 별도 정답 검사 없이 Field의 기존 판정만으로 순서가 강제된다.

| 단계 | 안내 문구 | 다음 단계 조건 |
|---|---|---|
| `STEP1` | 가운데 4와 6을 감싸세요. | `apples_removed` 1회 |
| `STEP2` | 이번엔 양끝의 3과 7을 함께 감싸세요. | `apples_removed` 1회 |
| `DONE` | 빈칸은 합계에 들어가지 않아요. | 입력 잠금, 버튼 "돌아가기" |

잘못된 선택(예: 3+4=7, 6+7=13)은 합계칩에 그대로 표시되고, 손을 놓으면 해제된다(3장과 동일).

### 5.4 격리 보장

`Lesson.gd`는 `GameSession`, `GameManager`, `AdManager`, `GPGSManager`, `AppSettings`를 참조하지 않는다. 효과음도 내지 않는다(Field는 소리를 내지 않고, GameManager가 낸다). 다음 값이 레슨 전후로 같아야 한다.

- 본 게임: 보드 숫자 배열, `time_left`, `score`, `state`
- 저장값: `best_score`, `best_by_diff`, `recent`, `daily_date`, `daily_score`, `mission_progress`, `tutorial_done`

| 키 | ko | en | ja |
|---|---|---|---|
| `RULES_BUTTON` | 규칙 보기 | How to Play | 遊び方 |
| `LESSON_STEP1` | 가운데 4와 6을 감싸세요. | Drag around the 4 and 6 in the middle. | 真ん中の4と6を囲んでください。 |
| `LESSON_STEP2` | 이번엔 양끝의 3과 7을 함께 감싸세요. | Now drag around the 3 and 7 at both ends. | 今度は両端の3と7を一緒に囲んでください。 |
| `LESSON_DONE` | 빈칸은 합계에 들어가지 않아요. | Empty spaces don't count toward the sum. | 空いたマスは合計に入りません。 |
| `LESSON_CLOSE` | 돌아가기 | Back | 戻る |

---

## 6. 같은 판 기록 비교

### 6.1 데이터 — GameSession (저장하지 않음)

```gdscript
var compare_seed:  int = 0    # 비교 기준 보드
var compare_score: int = -1   # 직전 완료 점수 (-1 = 없음)

func replay(prev_score: int = -1) -> void:
	if prev_score >= 0:
		compare_seed  = board_seed
		compare_score = prev_score
	elif compare_seed != board_seed:
		clear_compare()
	start(Mode.PRACTICE, board_seed)

func clear_compare() -> void:
	compare_seed  = 0
	compare_score = -1
```

| 호출 지점 | 호출 | 비교 기준 |
|---|---|---|
| 결과창 "같은 판 연습" | `replay(gm.score)` | 방금 끝낸 점수로 갱신 |
| 설정 "다시 시작"(연습·일일 중) | `restart()` → `replay()` | 같은 보드면 유지, 아니면 초기화 |
| 결과창 "다시 시작", 타이틀 "게임 시작" | `start(Mode.NORMAL)` | 초기화 (`start()`에서 `mode != PRACTICE`일 때) |
| 타이틀 진입 | `Title._ready()`에서 `clear_compare()` | 초기화 |
| 타이틀 "오늘 판 연습" | `start_daily()` | 타이틀에서 이미 초기화 → 비교 없음 |

`record_game()`은 바꾸지 않는다. 연습은 지금처럼 최고점·난이도별 최고점·최근 기록·주간 미션·GPGS에 반영되지 않는다.

### 6.2 결과창 (UI.gd, 연습 모드)

| 조건 | 최종 점수 바로 아래 줄 |
|---|---|
| `compare_seed == board_seed` 이고 `compare_score >= 0` | 이번 연습 91점 · 직전 같은 판보다 +9점 (음수면 -3점, 같으면 "같은 점수") |
| 비교값 없음 | 이번 연습 91점 |

- 연습 결과창에서는 `recent_label`과 `diff_best_label`을 숨긴다. `best_score_label`은 기존 "연습 모드 · 기록에 반영되지 않음"을 유지한다.
- 표시 후 비교 기준은 바꾸지 않는다. "같은 판 연습"을 다시 누를 때 `replay(91)`로 새 기준이 된다.

| 키 | ko | en | ja |
|---|---|---|---|
| `COMPARE_SCORE` | 이번 연습 %d점 | This practice: %d | 今回の練習 %d点 |
| `COMPARE_DIFF` | 직전 같은 판보다 %s점 | %s vs. last try on this board | 前回の同じ盤面より %s点 |
| `COMPARE_SAME` | 직전 같은 판과 같은 점수 | Same as last try on this board | 前回の同じ盤面と同点 |

`%s`에는 코드에서 부호를 붙인 문자열(`"+9"`, `"-3"`)을 넣는다.

### 6.3 검증 시나리오 (기획서 3장 4번)

| 순서 | 조작 | 결과창 표시 | 저장값 |
|---|---|---|---|
| 1 | 일반 게임 82점 → "같은 판 연습" | — | best/recent/미션에 82 반영 |
| 2 | 연습 91점 | 이번 연습 91점 · +9점 | 변화 없음 |
| 3 | "같은 판 연습" → 연습 85점 | 이번 연습 85점 · -6점 | 변화 없음 |
| 4 | "다시 시작"(일반) | 비교 줄 없음 | 새 판만 반영 |

---

## 7. 초기 보드 가능 수 보장

### 7.1 설계

`find_valid_move`의 누적합 탐색 핵심을 숫자 배열용 순수 함수로 분리한다.

```gdscript
static func _find_move_rect(values: PackedInt32Array, c: int, r: int) -> Array  # [r1,c1,r2,c2] 또는 []
func find_valid_move() -> Array   # 현재 grid → values 변환 후 _find_move_rect 호출
```

`setup_random`의 생성 루프:

```gdscript
var numbers := _generate_numbers(rng)
var tries := 1
while _find_move_rect(PackedInt32Array(numbers), cols, rows).is_empty() and tries < 50:
	numbers = _generate_numbers(rng)   # 같은 rng를 이어서 사용 → 시드별 결정적
	tries += 1
```

- 가능한 수가 있는 보드는 RNG 호출 순서가 그대로라 **기존 시드의 보드가 바뀌지 않는다**. 같은 날짜의 일일 퍼즐이 버전 간에도 같다(재생성이 일어난 시드만 다르고, 그 보드는 원래 진행 불가였다).
- 시도 50회 제한은 무한 루프 방어다. 170칸 무작위 배열에서 가능한 수가 없을 확률은 사실상 0이다.
- `setup_numbers`(주입)는 검사하지 않는다. 테스트에서 막힌 배열을 그대로 넣을 수 있어야 하기 때문이다.

### 7.2 시작 시점 막힘 방어

주입 보드나 극단적 경우를 위해 `GameManager.start_game()` 끝에서 `field.find_valid_move().is_empty()`면 즉시 `_end_game(NO_MOVES)`로 보낸다. 튜토리얼 READY 상태에서 멈추는 일이 없어진다.

---

## 8. 변경 파일 목록

| 파일 | 변경 |
|---|---|
| scripts/Field.gd | cols/rows 변수화, setup_random/setup_numbers, input_gate, 선택 상태·시그널, 놓은 위치 재계산, 경계 포함 판정, `_find_move_rect` 분리, 초기 보드 재생성, sum_label 제거 |
| scripts/SelectionBox.gd | Control 윤곽 그리기 |
| scenes/Field.tscn | SelectionBox 타입 ColorRect → Control |
| scripts/Apple.gd | 상태 단순화, overlay 순서 변경, 모서리 `_draw` |
| scripts/SumChip.gd (신규) | 합계칩 표시·위치 규칙 |
| scripts/Main.gd | 초기화 순서(Field 설정 → start_game → UI 시작 표시) 담당 |
| scripts/GameManager.gd | 시작 시 막힘 검사 |
| scripts/UI.gd | start_game 호출 제거·`on_game_started()` 추가, SumChip 연결, 연습 비교 줄, 연습 시 최근 기록 숨김, replay(gm.score) |
| scripts/GameSession.gd | compare_seed/compare_score, replay(prev_score), clear_compare |
| scripts/Title.gd | 일일 안내·상태 문구, 규칙 보기 버튼, 포커스 복귀 갱신, 레이아웃 축소, clear_compare |
| scripts/Settings.gd | 규칙 보기 버튼, 메인 패널 스크롤·높이 제한 |
| scripts/Lesson.gd, scenes/Lesson.tscn (신규) | 미니 레슨 오버레이 |
| assets/translations/translations.csv | 신규 키 14개, `DAILY_PRACTICE_BUTTON` 삭제 |

## 9. 자동 검증 (헤드리스 스모크 테스트에 추가)

| 대상 | 확인 |
|---|---|
| SumChip.place | 네 모서리·배너 영역에서 칩 사각형이 safe_rect 안에 있음 |
| 선택 상태 | 4+6 → EXACT, 4+6+3 → OVER(13), 4 단독 → UNDER, 네 방향 드래그 결과 동일, 높이 0 직선 드래그로 4+6 선택 |
| 놓은 위치 재계산 | 마지막 motion은 13, release 위치는 10 → 제거됨 |
| 초기 보드 | 기존 시드 12345의 배열이 변경 전과 동일. 막힌 배열 주입 시 start_game 직후 OVER(NO_MOVES) |
| 레슨 | 4+6 → STEP2, 3+7 → DONE. GameSession 저장값과 본 게임 상태 불변 |
| 같은 판 비교 | 6.3 표의 1~4 순서대로 compare 값과 저장값 |
| 일일 안내 | 4.3 표의 상태별 버튼·안내 문구 (날짜는 `daily_date` 조작으로 재현) |

실기기 확인 항목(자동화 불가): Android 가로 터치에서 합계칩이 손가락에 가리지 않는지, `✓`·`↑` 글리프 표시, 세 언어 줄바꿈, 하단 배너와 칩 겹침.

## 10. 범위 밖

- 이미지 교체(새 딸기 타일, 타이틀 배경, 결과 바구니, 앱 아이콘)는 [image-production-plan.md](image-production-plan.md)를 따른다. 이 설계의 색·그리기 순서는 새 이미지에도 그대로 적용된다.
- 같은 판 비교의 영구 저장(앱 재시작 후 유지)은 첫 버전에서 제외한다.
