# AdManager.gd  – AutoLoad Singleton
# Owns the single Admob node so banner/interstitial persist across scene changes.
# UMP(User Messaging Platform) 동의 플로우 포함:
#   1) initialize()
#   2) update_consent_info()  → 동의 폼 필요 여부 확인
#   3) 필요 시 load_consent_form() → show_consent_form()
#   4) 동의 플로우 종료 후에만 load_banner_ad() / load_interstitial_ad()

extends Node

# ── 공개 시그널 ──────────────────────────────────────
signal interstitial_dismissed
signal banner_measured(banner_vp_height: float)
signal privacy_options_availability_changed(available: bool)
signal rewarded_availability_changed(available: bool)
signal rewarded_earned
signal rewarded_closed

# ── 실제 광고 ID (테스트 ID 사용 안 함 — 모든 빌드가 실제 광고) ──
const ANDROID_APPLICATION_ID    := "ca-app-pub-9870344980241367~4120992883"
const ANDROID_BANNER_ID         := "ca-app-pub-9870344980241367/4977215885"
const ANDROID_INTERSTITIAL_ID   := "ca-app-pub-9870344980241367/6314348284"
const ANDROID_REWARDED_ID       := "ca-app-pub-9870344980241367/4176639339"

# ── 내부 상태 ────────────────────────────────────────
var admob: Node = null
var _interstitial_loaded: bool  = false
var _banner_px_height:    float = 0.0
var _banner_vp_height:    float = 0.0

# UMP / 광고 로드 상태
var _ads_requested: bool = false  # 광고 로드를 이미 트리거했는지
var _privacy_options_available: bool = false  # 재진입 버튼 노출 가능 여부

# ── 전면광고 스로틀 ───────────────────────────────────
# 매 N번째 show_interstitial() 호출에서만 실제로 광고를 띄웁니다.
# 첫 게임 직후(1회째)는 건너뛰어 첫인상 체감을 지키고, 이후 3판마다 1회 노출.
const INTERSTITIAL_EVERY_N := 3
const INTERSTITIAL_MIN_INTERVAL_SEC := 90.0  # 너무 잦으면 스킵 (시간 기준 추가 가드)
var _interstitial_request_count: int   = 0
var _last_interstitial_shown_ms: int   = -1000000  # 큰 과거값 → 최초 허용

# ── 로드 실패 재시도 (지수 백오프) ─────────────────────
const RETRY_MIN_SEC := 15.0
const RETRY_MAX_SEC := 300.0
var _retry_delay: Dictionary = {}   # "banner" / "interstitial" / "rewarded" → 다음 대기 초

# ── 보상형 ───────────────────────────────────────────
var _rewarded_loaded: bool = false

# ────────────────────────────────────────────────────
func _ready() -> void:
	var admob_script = load("res://addons/AdmobPlugin/Admob.gd")
	if admob_script == null:
		push_warning("AdManager: Admob.gd not found – ads disabled.")
		return

	admob = admob_script.new()
	admob.name = "Admob"

	# ── 광고 ID 설정 ──────────────────────────────────
	admob.banner_position                 = 1   # BOTTOM

	admob.android_debug_application_id   = ANDROID_APPLICATION_ID
	admob.android_real_application_id    = ANDROID_APPLICATION_ID
	admob.android_real_banner_id         = ANDROID_BANNER_ID
	admob.android_real_interstitial_id   = ANDROID_INTERSTITIAL_ID
	admob.android_real_rewarded_id       = ANDROID_REWARDED_ID

	# 디버그/배포 빌드 모두 실제 광고 ID 사용.
	# Admob._ready() 가 이 값으로 광고 ID를 고르므로 반드시 add_child() 전에 설정.
	admob.is_real = true

	add_child(admob)

	# ── 광고 시그널 연결 ──────────────────────────────
	admob.initialization_completed.connect(_on_initialized)
	admob.banner_ad_loaded.connect(_on_banner_loaded)
	admob.banner_ad_failed_to_load.connect(_on_banner_failed)
	admob.banner_ad_size_measured.connect(_on_banner_measured)
	admob.interstitial_ad_loaded.connect(_on_interstitial_loaded)
	admob.interstitial_ad_failed_to_load.connect(_on_interstitial_failed)
	admob.interstitial_ad_dismissed_full_screen_content.connect(_on_interstitial_dismissed)
	admob.interstitial_ad_failed_to_show_full_screen_content.connect(_on_interstitial_failed_to_show)
	admob.rewarded_ad_loaded.connect(_on_rewarded_loaded)
	admob.rewarded_ad_failed_to_load.connect(_on_rewarded_failed)
	admob.rewarded_ad_user_earned_reward.connect(_on_rewarded_earned)
	admob.rewarded_ad_dismissed_full_screen_content.connect(_on_rewarded_dismissed)
	admob.rewarded_ad_failed_to_show_full_screen_content.connect(_on_rewarded_failed_to_show)

	# ── UMP 시그널 연결 ───────────────────────────────
	admob.consent_info_updated.connect(_on_consent_info_updated)
	admob.consent_info_update_failed.connect(_on_consent_info_update_failed)
	admob.consent_form_loaded.connect(_on_consent_form_loaded)
	admob.consent_form_dismissed.connect(_on_consent_form_dismissed)
	admob.consent_form_failed_to_load.connect(_on_consent_form_failed_to_load)

	admob.initialize.call_deferred()

# ────────────────────────────────────────────────────
#  초기화 → UMP 동의 체크 시작
# ────────────────────────────────────────────────────
func _on_initialized(_status) -> void:
	if admob == null:
		return
	# AdMob SDK 초기화 완료 — 광고 로드 전에 동의 상태부터 확인
	admob.update_consent_info()

# ────────────────────────────────────────────────────
#  UMP 콜백
# ────────────────────────────────────────────────────
func _on_consent_info_updated() -> void:
	if admob == null:
		return
	# 재진입 버튼 노출 가능 여부 갱신
	_set_privacy_options_available(admob.is_consent_form_available())
	# 폼이 필요한지 확인
	if admob.is_consent_form_available():
		# 폼 로드 → _on_consent_form_loaded 에서 상태에 따라 show 결정
		admob.load_consent_form()
	else:
		# 폼이 필요 없는 지역/상태 — 즉시 광고 로드
		_start_ads_if_allowed()

func _on_consent_info_update_failed(_error_data) -> void:
	# UMP 조회 실패 시에도 광고는 로드 (비개인화로 자동 처리됨)
	_start_ads_if_allowed()

func _on_consent_form_loaded() -> void:
	if admob == null:
		return
	var status = admob.get_consent_status()
	# REQUIRED 상태면 폼을 실제로 표시
	if status != null and status.status == UserConsent.Status.REQUIRED:
		admob.show_consent_form()
	else:
		# OBTAINED / NOT_REQUIRED / UNKNOWN → 표시 없이 광고 로드 진행
		_start_ads_if_allowed()

func _on_consent_form_dismissed(_error_data) -> void:
	# 사용자가 선택을 마쳤거나 닫음 → 광고 로드 진행
	_start_ads_if_allowed()

func _on_consent_form_failed_to_load(_error_data) -> void:
	# 폼 로드 실패 시에도 앱이 블록되지 않도록 광고 로드 진행
	_start_ads_if_allowed()

## 동의 플로우가 끝난 뒤(또는 불필요한 경우) 배너/전면광고를 로드한다.
## 중복 호출 방지를 위해 한 번만 실행된다.
func _start_ads_if_allowed() -> void:
	if _ads_requested or admob == null:
		return
	_ads_requested = true
	admob.load_banner_ad()
	admob.load_interstitial_ad()
	if _rewarded_configured():
		admob.load_rewarded_ad()

## 로드 실패 시 15초 → 30초 → … 최대 5분 간격으로 다시 요청
func _schedule_retry(kind: String) -> void:
	var delay: float = _retry_delay.get(kind, RETRY_MIN_SEC)
	_retry_delay[kind] = minf(delay * 2.0, RETRY_MAX_SEC)
	await get_tree().create_timer(delay).timeout
	if admob == null:
		return
	match kind:
		"banner":       admob.load_banner_ad()
		"interstitial": admob.load_interstitial_ad()
		"rewarded":     admob.load_rewarded_ad()

## Settings 화면의 "광고 개인정보 설정" 버튼에서 호출.
## 사용자가 언제든지 동의를 변경할 수 있어야 한다는 정책 요건을 만족시킨다.
func show_privacy_options_form() -> void:
	if admob == null:
		return
	if admob.is_consent_form_available():
		admob.load_consent_form()
	else:
		# 폼이 없으면 정보 업데이트 후 다시 시도
		admob.update_consent_info()

## "광고 개인정보 설정" 버튼을 노출해도 되는지 여부.
## Google 정책: 동의가 필요 없는 지역(예: 한국)에서는 버튼을 숨겨야 함.
func is_privacy_options_available() -> bool:
	return _privacy_options_available

func _set_privacy_options_available(v: bool) -> void:
	if _privacy_options_available == v:
		return
	_privacy_options_available = v
	privacy_options_availability_changed.emit(v)

# ────────────────────────────────────────────────────
#  배너
# ────────────────────────────────────────────────────
func _on_banner_loaded(_ad_info, _response_info) -> void:
	_retry_delay.erase("banner")
	if admob:
		admob.show_banner_ad()

func _on_banner_failed(_ad_info, _error_data) -> void:
	_schedule_retry("banner")

func _on_banner_measured(_ad_info) -> void:
	if admob == null:
		return
	var dim: Vector2 = admob.get_banner_dimension_in_pixels()
	if dim.y <= 0.0:
		return
	_banner_px_height = dim.y
	_recalc_banner_vp_height()
	banner_measured.emit(_banner_vp_height)

func _recalc_banner_vp_height() -> void:
	if _banner_px_height <= 0.0:
		return
	var screen_px_h: float = float(DisplayServer.screen_get_size().y)
	if screen_px_h <= 0.0:
		return
	var viewport_h: float = get_viewport().get_visible_rect().size.y
	_banner_vp_height = _banner_px_height * (viewport_h / screen_px_h)

## 배너 높이를 뷰포트 픽셀 단위로 반환 (현재 화면 크기 기준으로 재계산)
func get_banner_vp_height() -> float:
	_recalc_banner_vp_height()
	return _banner_vp_height

# ────────────────────────────────────────────────────
#  전면 광고
# ────────────────────────────────────────────────────
func _on_interstitial_loaded(_ad_info, _response_info) -> void:
	_interstitial_loaded = true
	_retry_delay.erase("interstitial")

func _on_interstitial_failed(_ad_info, _error_data) -> void:
	_interstitial_loaded = false
	_schedule_retry("interstitial")

func _on_interstitial_dismissed(_ad_info) -> void:
	SoundManager.set_ad_pause(false)   # 결과창 소리보다 먼저 복구
	_interstitial_loaded = false
	if admob:
		admob.load_interstitial_ad()
	interstitial_dismissed.emit()

## 표시 단계 실패도 "닫힘"으로 처리 — 결과창/타이틀 이동이 멈추지 않게 함
func _on_interstitial_failed_to_show(ad_info, _error_data) -> void:
	_on_interstitial_dismissed(ad_info)

func is_interstitial_loaded() -> bool:
	return _interstitial_loaded

## 전면 광고를 표시합니다. 준비된 경우 true를 반환합니다.
## 스로틀 정책: 매 N번째 호출에서만 노출되며, 최소 간격(초)도 지켜야 합니다.
## 실제로 광고가 뜨지 않으면 false를 반환하여 호출자가 즉시 후속 흐름을 이어갈 수 있게 합니다.
func show_interstitial() -> bool:
	_interstitial_request_count += 1

	# 1) 카운트 기반 스로틀 — N번째가 아니면 건너뜀
	if _interstitial_request_count % INTERSTITIAL_EVERY_N != 0:
		return false

	# 2) 최소 간격 — 직전 광고 후 충분히 시간이 지났는가
	var now_ms: int = Time.get_ticks_msec()
	if (now_ms - _last_interstitial_shown_ms) < int(INTERSTITIAL_MIN_INTERVAL_SEC * 1000.0):
		return false

	# 3) 실제 노출
	if _interstitial_loaded and admob != null:
		_interstitial_loaded = false
		_last_interstitial_shown_ms = now_ms
		SoundManager.set_ad_pause(true)
		admob.show_interstitial_ad()
		return true
	return false

# ────────────────────────────────────────────────────
#  보상형 광고 (연습 모드 힌트)
# ────────────────────────────────────────────────────
func _rewarded_configured() -> bool:
	return ANDROID_REWARDED_ID != ""

func is_rewarded_available() -> bool:
	return admob != null and _rewarded_loaded

## 준비돼 있으면 표시하고 true. rewarded_earned → (보상) / rewarded_closed → (닫힘)
func show_rewarded() -> bool:
	if not is_rewarded_available():
		return false
	_set_rewarded_loaded(false)
	SoundManager.set_ad_pause(true)
	admob.show_rewarded_ad()
	return true

func _set_rewarded_loaded(v: bool) -> void:
	if _rewarded_loaded == v:
		return
	_rewarded_loaded = v
	rewarded_availability_changed.emit(v)

func _on_rewarded_loaded(_ad_info, _response_info) -> void:
	_retry_delay.erase("rewarded")
	_set_rewarded_loaded(true)

func _on_rewarded_failed(_ad_info, _error_data) -> void:
	_set_rewarded_loaded(false)
	_schedule_retry("rewarded")

func _on_rewarded_earned(_ad_info, _reward_data) -> void:
	rewarded_earned.emit()

func _on_rewarded_dismissed(_ad_info) -> void:
	SoundManager.set_ad_pause(false)
	if admob:
		admob.load_rewarded_ad()
	rewarded_closed.emit()

func _on_rewarded_failed_to_show(ad_info, _error_data) -> void:
	_on_rewarded_dismissed(ad_info)
