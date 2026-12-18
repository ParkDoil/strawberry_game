# 사운드 구현 설계

2026-12-18 · [sound-design-plan.md](sound-design-plan.md)를 현재 코드에 적용한 범위와 방법

## 1. 범위 (2026-12-18 결정)

기획서의 신규 음원 8개 중 **ui_click.wav 하나만** 추가한다. 나머지는 만들지 않는다.

| 기획서 항목 | 결정 |
|---|---|
| sum_ready (합 10 확인음) | 제외. 기능도 넣지 않음 |
| big_harvest (5알 이상) | 음원 없이 match_strawberry 연타로 표현 (아래 `play_harvest`) |
| puzzle_clear (퍼즐 성공) | 제외. 지금처럼 마지막 수확음으로 끝남 |
| perfect_clear (완전 제거) | 제외. game_over.wav를 그대로 사용 |
| countdown (마지막 5초) | 제외. 기능도 넣지 않음 |
| ui_click | **추가** |
| title_bgm · puzzle_bgm | 제외. 타이틀과 수확 퍼즐은 지금처럼 BGM 없음 |

## 2. 구조

- 신규 Autoload `SoundManager`가 모든 BGM과 효과음을 재생한다. Main·Puzzle 장면의 AudioStreamPlayer 노드 4개는 삭제했다. 등록 순서는 AppSettings 다음, GameSession 앞이다.
- 버스는 `Master` / `BGM` / `SFX` 세 개다([default_bus_layout.tres](../../default_bus_layout.tres)). 사용자 설정은 BGM·SFX 버스를 음소거하고, 광고 중 일시정지는 Master를 음소거한다. 두 상태가 서로 덮어쓰지 않는다.
- 음원 파일이 없으면 무음이다. 같은 이름의 파일을 `assets/audio/`에 넣으면 코드 수정 없이 재생된다.

| SoundManager 함수 | 동작 |
|---|---|
| `play_bgm()` | normal_bgm을 처음부터 반복 재생한다. |
| `stop_bgm()` | 정지 |
| `duck(on)` | BGM 버스를 -6 dB 낮추고 복구한다. 횟수로 관리해서 설정 위에 규칙 보기를 겹쳐 열어도 둘 다 닫혀야 복구된다. |
| `play_harvest(count)` | match_strawberry를 알 수만큼 60ms 간격으로 연타하며 한 음씩 올린다(pitch 1.00·1.12·1.26·1.50·1.68·2.00, 도레미솔라도). 6알 이상은 6번. 음높이만 바꾸던 방식은 2~5알 구분이 안 돼 바꿨다. |
| `play_end(sound)` | 결과음. 마지막 연타음 뒤 0.2초(5알 이상 0.4초)가 안 지났으면 남은 만큼 기다렸다가 재생한다. |
| `clear_round()` | 예약된 결과음을 취소하고 재생 중인 결과음을 멈춘다. |
| `set_ad_pause(on)` | Master 음소거와 BGM 일시정지 |
| `apply_settings()` | AppSettings의 배경음악·효과음 값을 버스에 반영한다. |
| `wait_until(ms)` | 실제 시각 기준 대기. SceneTree 타이머는 직전 프레임 길이만큼 일찍 끝날 수 있어서 시각을 다시 확인한다. |

## 3. 연결 지점

| 파일 | 내용 |
|---|---|
| Field.gd | 제거 확정 시 `apples_removed` 발생 직전에 `play_harvest(count)`. 일반 게임, 퍼즐, 규칙 보기가 같은 Field를 쓰므로 한 곳에서 처리한다. |
| GameManager.gd | `start_game()`: `clear_round()` 후 normal BGM을 처음부터 재생. `_end_game()`: BGM 정지. 결과음은 여기서 내지 않는다. |
| UI.gd | 결과창 표시를 `_show_result()` 하나로 모았다. 광고 없는 경로와 전면광고 닫힘 경로가 함께 쓰고, 여기서 game_over를 낸다. 그래서 광고 뒤에서 결과음이 울리지 않는다. |
| Title.gd | `clear_round()` 후 BGM 정지. 게임 도중 설정에서 타이틀로 나와도 BGM이 남지 않는다. |
| Puzzle.gd | 장면의 효과음 노드만 삭제. 수확음은 Field가 낸다. |
| Settings.gd · Lesson.gd | 열 때 `duck(true)`, 닫을 때 `duck(false)` |
| AdManager.gd | 전면·보상형 광고를 실제로 띄울 때 `set_ad_pause(true)`. 닫힘과 표시 실패(닫힘으로 처리됨)에서 `false` |

**버튼음**: `SoundManager`가 트리에 추가되는 모든 `Button`의 `pressed`에 클릭음을 한 번 연결한다. 비활성 버튼, 버튼 밖에서 손 떼기, 스크롤은 `pressed`가 발생하지 않아 무음이다. 화면 코드는 버튼을 트리에 넣기 전에 자기 핸들러를 먼저 연결한다. 그래서 효과음 끄기 버튼은 음소거가 먼저 적용되어 소리가 나지 않고, 켜기 버튼은 켜진 뒤 소리가 난다. 딸기 칸은 `TextureButton`이고 입력을 받지 않아 대상이 아니다.

## 4. 설정

- AppSettings: `sound_on`을 `music_on` / `sfx_on`으로 나눴다. 1.2.1까지의 저장은 `sound_on` 값을 두 항목에 똑같이 넣는다. 저장할 때는 새 키만 쓰고 `sound_on`은 지운다.
- Settings: 사운드 한 줄을 반씩 나눈 **배경음악 / 효과음** 두 버튼으로 바꿨다. 설정창 줄 수는 그대로이고, 아이콘은 기존 sound_on / sound_off를 쓴다.
- 번역: `MUSIC_BUTTON_ON/OFF`, `SFX_BUTTON_ON/OFF`를 추가하고 `SOUND_BUTTON_*`는 삭제했다.

## 5. 남은 확인

- Android 기기: 광고 중 소리가 실제로 멈추는지, 버튼음과 수확음의 음량 균형
- ui_click.wav를 넣은 뒤 청취 확인
