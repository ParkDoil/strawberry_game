extends Node
## Google Play Games Services manager.
##
## GodotPlayGameServices autoload를 전역 식별자로 참조하지 않고
## Engine.get_singleton()으로 Kotlin 플러그인에 직접 접근합니다.
## (컴파일 타임 의존성 없음)

const LEADERBOARD_ID := "CgkI9cHN4oAGEAIQAg"

# Achievement IDs (ordered by points, low to high)
const ACH_FIRST_HARVEST := "CgkI9cHN4oAGEAIQAw"  # 5pt  - 첫 번째 수확: complete one game
const ACH_BERRY_HUNTER  := "CgkI9cHN4oAGEAIQBA"  # 10pt - 딸기 사냥꾼: remove 50+ strawberries
const ACH_ONE_BITE      := "CgkI9cHN4oAGEAIQBQ"  # 15pt - 한 입에 쏙: 5+ in one selection
const ACH_SCORE_KING    := "CgkI9cHN4oAGEAIQBg"  # 20pt - 점수왕: reach score 100+
const ACH_BERRY_LEGEND  := "CgkI9cHN4oAGEAIQBw"  # 30pt - 딸기의 전설: reach score 150+ (단판 상한 170 + 완벽 클리어 보너스)

const LEGEND_SCORE := 150

const PLUGIN_NAME := "GodotPlayGameServices"

# Kotlin Android 플러그인 싱글톤
var _plugin: Object = null
var _is_authenticated: bool = false

func _ready() -> void:
	call_deferred("_initialize")

func _initialize() -> void:
	if not Engine.has_singleton(PLUGIN_NAME):
		print("GPGSManager: '%s' Android singleton not found. Running on non-Android or plugin not loaded." % PLUGIN_NAME)
		return

	_plugin = Engine.get_singleton(PLUGIN_NAME)
	_plugin.initialize()

	if not _plugin.userAuthenticated.is_connected(_on_user_authenticated):
		_plugin.userAuthenticated.connect(_on_user_authenticated)

	_plugin.isAuthenticated()
	print("GPGSManager: initialized, checking authentication...")

func _on_user_authenticated(is_authenticated: bool) -> void:
	_is_authenticated = is_authenticated
	if is_authenticated:
		print("GPGSManager: signed in to Google Play Games.")
	else:
		print("GPGSManager: not signed in, attempting sign-in.")
		if _plugin:
			_plugin.signIn()

## Call this when a game ends.
func on_game_over(score: int, strawberries_removed: int, best_single_clear: int) -> void:
	if not _plugin or not _is_authenticated:
		return

	_plugin.submitScore(LEADERBOARD_ID, score)

	# 첫 번째 수확: 게임 1회 완료 (항상)
	_plugin.unlockAchievement(ACH_FIRST_HARVEST)

	# 딸기 사냥꾼: 50개 이상 제거
	if strawberries_removed >= 50:
		_plugin.unlockAchievement(ACH_BERRY_HUNTER)

	# 한 입에 쏙: 한 번에 5개 이상 제거
	if best_single_clear >= 5:
		_plugin.unlockAchievement(ACH_ONE_BITE)

	# 점수왕: 100점 이상
	if score >= 100:
		_plugin.unlockAchievement(ACH_SCORE_KING)

	# 딸기의 전설: 150점 이상 (기존 200점은 17x10=170 상한이라 달성 불가였음)
	if score >= LEGEND_SCORE:
		_plugin.unlockAchievement(ACH_BERRY_LEGEND)

## 구글 플레이 리더보드 화면을 엽니다.
func show_leaderboard() -> void:
	if not _plugin:
		print("GPGSManager: plugin not loaded.")
		return
	_plugin.showLeaderboard(LEADERBOARD_ID)

## 구글 플레이 업적 화면을 엽니다.
func show_achievements() -> void:
	if not _plugin:
		print("GPGSManager: plugin not loaded.")
		return
	_plugin.showAchievements()
