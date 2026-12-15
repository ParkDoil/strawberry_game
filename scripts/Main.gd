extends Node2D

const COLS            := 17
const ROWS            := 10
const BASE_APPLE_SIZE := 50
const BASE_WIDTH      := 1020.0
const BASE_HEIGHT     := 620.0
const BANNER_MARGIN   := 4.0

const BG_COLOR := Color(0x23 / 255.0, 0x3c / 255.0, 0x3a / 255.0)   # 짙은 청록 #233C3A (image-production-plan)

## 초기화 순서는 여기 한 곳에서 정한다.
## 자식(GameManager → Field → Ui)의 _ready 가 모두 끝난 뒤라 서로의 참조가 준비되어 있다.
func _ready() -> void:
	_apply_background()
	_apply_scale()
	_try_adjust_for_banner()

	var gm := $GameManager
	var field := $Field
	field.input_gate = gm.accepts_input
	if GameSession.board_seed == 0:   # 에디터에서 Main 씬을 바로 실행한 경우
		GameSession.board_seed = randi() + 1
	field.setup_random(GameSession.board_seed)
	gm.start_game()
	$Ui.on_game_started()

# ────────────────────────────────────────────────────
#  배경
# ────────────────────────────────────────────────────
func _apply_background() -> void:
	var bg = get_node_or_null("Background")
	if not (bg is ColorRect):
		if bg:
			bg.queue_free()
		bg = ColorRect.new()
		bg.name = "Background"
		bg.z_index = -10
		add_child(bg)
		move_child(bg, 0)
	var screen_size: Vector2 = get_viewport().get_visible_rect().size
	(bg as ColorRect).color        = BG_COLOR
	(bg as ColorRect).size         = screen_size
	(bg as ColorRect).position     = Vector2.ZERO
	(bg as ColorRect).mouse_filter = Control.MOUSE_FILTER_IGNORE

# ────────────────────────────────────────────────────
#  기본 스케일 (화면 중앙 배치)
# ────────────────────────────────────────────────────
func _apply_scale() -> void:
	var field := get_node_or_null("Field")
	if field == null:
		return
	var screen_size: Vector2 = get_viewport().get_visible_rect().size
	var scale_x: float = screen_size.x / BASE_WIDTH
	var scale_y: float = screen_size.y / BASE_HEIGHT
	var scale: float   = minf(scale_x, scale_y)
	field.scale = Vector2(scale, scale)
	var field_size := Vector2(COLS * BASE_APPLE_SIZE * scale, ROWS * BASE_APPLE_SIZE * scale)
	field.position = (screen_size - field_size) / 2.0

# ────────────────────────────────────────────────────
#  배너를 위한 필드 위치 조정
# ────────────────────────────────────────────────────
func _try_adjust_for_banner() -> void:
	var ad_mgr: Node = get_node_or_null("/root/AdManager")
	if ad_mgr == null:
		return
	var h: float = ad_mgr.get_banner_vp_height()
	if h > 0.0:
		_adjust_for_banner(h)
	elif not ad_mgr.banner_measured.is_connected(_on_banner_measured):
		ad_mgr.banner_measured.connect(_on_banner_measured)

func _on_banner_measured(banner_vp_h: float) -> void:
	_apply_scale()
	_adjust_for_banner(banner_vp_h)

func _adjust_for_banner(banner_vp_h: float) -> void:
	var field := get_node_or_null("Field")
	if field == null:
		return

	var screen_size: Vector2 = get_viewport().get_visible_rect().size
	var scale_x: float = screen_size.x / BASE_WIDTH
	var scale_y: float = screen_size.y / BASE_HEIGHT
	var scale: float   = minf(scale_x, scale_y)
	var field_w: float = COLS * BASE_APPLE_SIZE * scale
	var field_h: float = ROWS * BASE_APPLE_SIZE * scale

	# 중앙 배치 기준값
	var natural_top:    float = (screen_size.y - field_h) / 2.0
	var natural_bottom: float = natural_top + field_h

	# 배너가 차지하는 상단 경계 (여백 포함)
	var banner_top: float = screen_size.y - banner_vp_h
	var overlap:    float = natural_bottom - (banner_top - BANNER_MARGIN)

	if overlap <= 0.0:
		return  # 겹침 없음 → 조정 불필요

	# ① 위로 올리기 시도
	var new_top: float = natural_top - overlap
	if new_top >= 0.0:
		field.position = Vector2((screen_size.x - field_w) / 2.0, new_top)
	else:
		# ② 화면 위로 벗어날 경우 → 스케일 축소로 폴백
		var avail_h:   float = screen_size.y - banner_vp_h - BANNER_MARGIN
		var new_sx:    float = screen_size.x / BASE_WIDTH
		var new_sy:    float = avail_h / BASE_HEIGHT
		var new_scale: float = minf(new_sx, new_sy)
		field.scale = Vector2(new_scale, new_scale)
		var new_fw: float = COLS * BASE_APPLE_SIZE * new_scale
		var new_fh: float = ROWS * BASE_APPLE_SIZE * new_scale
		field.position = Vector2(
			(screen_size.x - new_fw) / 2.0,
			(avail_h - new_fh) / 2.0
		)

# ────────────────────────────────────────────────────
#  화면 크기 변경 (폴드/언폴드)
# ────────────────────────────────────────────────────
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_SIZE_CHANGED:
		_apply_background()
		_apply_scale()
		_try_adjust_for_banner()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_F11:
			if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			else:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
