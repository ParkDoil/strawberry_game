# AppSettings.gd — AutoLoad Singleton
# 앱 전역 설정(사운드, 언어)을 영구 저장 및 로드합니다.
# 저장 파일은 GameManager의 save_data.cfg와 동일하며 [Settings] 섹션을 사용합니다.

extends Node

signal locale_changed(locale: String)

const SAVE_PATH   := "user://save_data.cfg"
const SECTION_KEY := "Settings"

const DEFAULT_LOCALE   := ""   # 빈 문자열 = OS 기본

var music_on: bool   = true   # 배경음악 (BGM 버스)
var sfx_on:   bool   = true   # 효과음 (SFX 버스)
var locale:   String = DEFAULT_LOCALE

func _ready() -> void:
	_load()
	_apply_locale()   # 사운드는 SoundManager 가 _ready 에서 반영 (이 노드 다음에 로드됨)

# ──────────────────────────────────────────────
#  Load / Save
# ──────────────────────────────────────────────
func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return   # 파일 없음 → 기본값 유지
	# 1.2.1까지의 저장은 sound_on 하나 → 두 항목에 같은 값
	var old_sound: bool = cfg.get_value(SECTION_KEY, "sound_on", true)
	music_on = cfg.get_value(SECTION_KEY, "music_on", old_sound)
	sfx_on   = cfg.get_value(SECTION_KEY, "sfx_on",   old_sound)
	locale   = cfg.get_value(SECTION_KEY, "locale",   DEFAULT_LOCALE)

func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)   # 기존 데이터(best_score 등) 유지
	if cfg.has_section_key(SECTION_KEY, "sound_on"):
		cfg.erase_section_key(SECTION_KEY, "sound_on")
	cfg.set_value(SECTION_KEY, "music_on", music_on)
	cfg.set_value(SECTION_KEY, "sfx_on",   sfx_on)
	cfg.set_value(SECTION_KEY, "locale",   locale)
	cfg.save(SAVE_PATH)

# ──────────────────────────────────────────────
#  Apply (엔진 상태 반영)
# ──────────────────────────────────────────────
func _apply_locale() -> void:
	if locale != "":
		TranslationServer.set_locale(locale)

# ──────────────────────────────────────────────
#  Public API
# ──────────────────────────────────────────────
func set_music(is_on: bool) -> void:
	music_on = is_on
	SoundManager.apply_settings()
	_save()

func set_sfx(is_on: bool) -> void:
	sfx_on = is_on
	SoundManager.apply_settings()
	_save()

func set_locale(new_locale: String) -> void:
	if locale == new_locale:
		return
	locale = new_locale
	_apply_locale()
	_save()
	locale_changed.emit(new_locale)
