# SoundManager.gd — AutoLoad Singleton
# 모든 BGM과 효과음을 재생한다. 설계: docs/design/sound-implementation-design.md
# 버스: 사용자 설정 = BGM·SFX 음소거, 광고 중 일시정지 = Master 음소거 (서로 덮어쓰지 않음)
# 음원 파일이 없으면 무음 — 같은 이름의 파일을 assets/audio/ 에 넣으면 코드 수정 없이 재생됨

extends Node

## 재생을 요청할 때마다 (파일이 없어 무음이어도). 테스트에서 이름과 pitch 를 확인한다.
signal played(sound: StringName, pitch: float)

const DIR := "res://assets/audio/"
const BGM_FILE := "normal_bgm.mp3"   # 일반·오늘의 퍼즐·연습. 타이틀·퍼즐은 BGM 없음
const SFX_FILES := {
	&"match":     "match_strawberry.wav",
	&"game_over": "game_over.wav",
	&"click":     "ui_click.wav",
}

## 한 번에 수확한 알 수만큼 match 를 연타하며 한 음씩 올림 (도레미솔라도). 6알 이상은 6번
const NOTE_PITCH        := [1.0, 1.122, 1.26, 1.498, 1.682, 2.0]
const NOTE_GAP_MS       := 60     # match 음원 약 95ms — 앞 음이 끝나기 전에 다음 음
const BIG_HARVEST_COUNT := 5      # GameManager.big_clears 와 같은 기준
const END_GAP           := 0.2    # 마지막 연타음 → 결과음 최소 간격
const END_GAP_BIG       := 0.4
const DUCK_DB           := -6.0

var _bgm: AudioStreamPlayer
var _sfx: Dictionary = {}            # 이름 → AudioStreamPlayer (파일이 있는 것만)
var _duck_count := 0
var _round := 0                      # clear_round() 마다 증가 → 예약된 결과음 무효화
var _last_harvest_ms  := -100000
var _last_harvest_big := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bgm = AudioStreamPlayer.new()
	_bgm.bus = &"BGM"
	_bgm.stream = load(DIR + BGM_FILE)
	_bgm.stream.loop = true
	add_child(_bgm)
	for sound in SFX_FILES:
		var path: String = DIR + SFX_FILES[sound]
		if not ResourceLoader.exists(path):
			continue
		var p := AudioStreamPlayer.new()
		p.stream = load(path)
		p.bus = &"SFX"
		p.max_polyphony = 3   # 수확음·버튼음이 연달아 나도 끊기지 않게
		add_child(p)
		_sfx[sound] = p
	get_tree().node_added.connect(_on_node_added)
	apply_settings()

# ──────────────────────────────────────────────
#  설정 · 광고
# ──────────────────────────────────────────────
func apply_settings() -> void:
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"BGM"), not AppSettings.music_on)
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"SFX"), not AppSettings.sfx_on)

## 전면·보상형 광고가 화면을 덮는 동안. 사용자 음소거(BGM·SFX 버스)와 별개
func set_ad_pause(on: bool) -> void:
	AudioServer.set_bus_mute(0, on)
	_bgm.stream_paused = on

# ──────────────────────────────────────────────
#  BGM
# ──────────────────────────────────────────────
## 처음부터 재생
func play_bgm() -> void:
	_bgm.play()

func stop_bgm() -> void:
	_bgm.stop()

## BGM 을 6dB 낮춤. 횟수로 관리 — 설정 위에 규칙 보기를 겹쳐 열어도 둘 다 닫혀야 복구
func duck(on: bool) -> void:
	_duck_count = maxi(_duck_count + (1 if on else -1), 0)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(&"BGM"), DUCK_DB if _duck_count > 0 else 0.0)

# ──────────────────────────────────────────────
#  효과음
# ──────────────────────────────────────────────
func play_click() -> void:
	_play(&"click")

func play_harvest(count: int) -> void:
	var notes := clampi(count, 1, NOTE_PITCH.size())
	var start := Time.get_ticks_msec()
	_last_harvest_ms  = start + (notes - 1) * NOTE_GAP_MS   # 결과음 간격은 마지막 음 기준
	_last_harvest_big = count >= BIG_HARVEST_COUNT
	for i in notes:
		await wait_until(start + i * NOTE_GAP_MS)   # 첫 음은 바로
		_play(&"match", NOTE_PITCH[i])

## 결과음. 마지막 연타음 시작 뒤 0.2초(5알 이상 0.4초)가 안 지났으면 남은 만큼 기다림
func play_end(sound: StringName) -> void:
	var round_id := _round
	await wait_until(_last_harvest_ms + int((END_GAP_BIG if _last_harvest_big else END_GAP) * 1000.0))
	if round_id == _round:
		_play(sound)

## 새 판·목록·타이틀로 갈 때 — 예약된 결과음 취소, 재생 중인 결과음 정지
func clear_round() -> void:
	_round += 1
	if _sfx.has(&"game_over"):
		_sfx[&"game_over"].stop()

## Time.get_ticks_msec() 가 due 에 이를 때까지 대기 (이미 지났으면 바로 반환).
## SceneTree 타이머는 직전 프레임 길이만큼 일찍 끝날 수 있어 실제 시각으로 다시 확인한다.
func wait_until(due_ms: int) -> void:
	while Time.get_ticks_msec() < due_ms:
		await get_tree().create_timer((due_ms - Time.get_ticks_msec()) / 1000.0).timeout

func _play(sound: StringName, pitch: float = 1.0) -> void:
	played.emit(sound, pitch)
	var p: AudioStreamPlayer = _sfx.get(sound)
	if p:
		p.pitch_scale = pitch
		p.play()

## 모든 Button 의 pressed 에 클릭음 — 비활성·버튼 밖 손 떼기·스크롤은 pressed 가 없어 무음.
## 화면 코드가 버튼을 트리에 넣기 전에 자기 핸들러를 먼저 연결하므로,
## 효과음 끄기 버튼은 음소거가 먼저 적용되고 켜기 버튼은 켜진 뒤 소리가 난다.
func _on_node_added(node: Node) -> void:
	if node is Button and not node.pressed.is_connected(play_click):
		node.pressed.connect(play_click)
