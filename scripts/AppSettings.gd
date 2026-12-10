# AppSettings.gd — AutoLoad Singleton
# 앱 전역 설정(사운드, 언어)을 영구 저장 및 로드합니다.
# 저장 파일은 GameManager의 save_data.cfg와 동일하며 [Settings] 섹션을 사용합니다.

extends Node

signal sound_changed(is_on: bool)
signal locale_changed(locale: String)

const SAVE_PATH   := "user://save_data.cfg"
const SECTION_KEY := "Settings"

const DEFAULT_SOUND_ON := true
const DEFAULT_LOCALE   := ""   # 빈 문자열 = OS 기본

var sound_on: bool   = DEFAULT_SOUND_ON
var locale:   String = DEFAULT_LOCALE

func _ready() -> void:
	_load()
	_apply_sound()
	_apply_locale()

# ──────────────────────────────────────────────
#  Load / Save
# ──────────────────────────────────────────────
func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return   # 파일 없음 → 기본값 유지
	sound_on = cfg.get_value(SECTION_KEY, "sound_on", DEFAULT_SOUND_ON)
	locale   = cfg.get_value(SECTION_KEY, "locale",   DEFAULT_LOCALE)

func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)   # 기존 데이터(best_score 등) 유지
	cfg.set_value(SECTION_KEY, "sound_on", sound_on)
	cfg.set_value(SECTION_KEY, "locale",   locale)
	cfg.save(SAVE_PATH)

# ──────────────────────────────────────────────
#  Apply (엔진 상태 반영)
# ──────────────────────────────────────────────
func _apply_sound() -> void:
	var master_idx: int = AudioServer.get_bus_index("Master")
	if master_idx >= 0:
		AudioServer.set_bus_mute(master_idx, not sound_on)

func _apply_locale() -> void:
	if locale != "":
		TranslationServer.set_locale(locale)

# ──────────────────────────────────────────────
#  Public API
# ──────────────────────────────────────────────
func set_sound(is_on: bool) -> void:
	if sound_on == is_on:
		return
	sound_on = is_on
	_apply_sound()
	_save()
	sound_changed.emit(is_on)

func set_locale(new_locale: String) -> void:
	if locale == new_locale:
		return
	locale = new_locale
	_apply_locale()
	_save()
	locale_changed.emit(new_locale)
