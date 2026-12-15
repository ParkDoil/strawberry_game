extends PanelContainer
## 드래그 중 합계칩. 화면(CanvasLayer) 좌표에 그려 보드 스케일과 무관하게 읽히고,
## 화면 끝·하단 배너에 닿으면 반대쪽으로 뒤집어 안전 영역 안에 둔다.

const OFFSET     := 24.0   # 포인터와 칩 사이 간격
const FLIP_BELOW := 40.0   # 위가 막혀 아래로 뒤집을 때 손가락을 피하는 거리

const BG_NORMAL := Color(0.10, 0.12, 0.16, 0.92)
const BG_EXACT  := Color(1.0, 0.949, 0.804)          # 크림 #FFF2CD
const BG_OVER   := Color(1.0, 0.698, 0.357)          # 주황 #FFB25B
const INK       := Color(0.141, 0.176, 0.208)        # 잉크 #242D35

const UiIcons := preload("res://scripts/UiIcons.gd")

var _label: Label
var _check: TextureRect
var _style: StyleBoxFlat

func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 60
	_style = StyleBoxFlat.new()
	_style.set_corner_radius_all(10)
	_style.content_margin_left   = 12
	_style.content_margin_right  = 12
	_style.content_margin_top    = 4
	_style.content_margin_bottom = 4
	add_theme_stylebox_override("panel", _style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	# 정확히 10 일 때만 체크 아이콘 (크림색 원본을 잉크색으로 곱해 크림 배경 위에서 보이게)
	_check = TextureRect.new()
	_check.texture = UiIcons.tex("check")
	_check.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_check.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_check.custom_minimum_size = Vector2(22, 22)
	_check.modulate = INK
	_check.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_check)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 24)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_label)

## total/count: 현재 선택. screen_pos: 포인터 화면 좌표. safe_rect: 칩이 들어가야 할 영역.
func show_sum(total: int, count: int, screen_pos: Vector2, safe_rect: Rect2) -> void:
	if count == 0:
		hide_chip()
		return
	_check.visible = total == 10
	if total == 10:
		_label.text = tr("SUM_EXACT")
		_style.bg_color = BG_EXACT
		_label.add_theme_color_override("font_color", INK)
	elif total > 10:
		_label.text = tr("SUM_OVER") % total
		_style.bg_color = BG_OVER
		_label.add_theme_color_override("font_color", INK)
	else:
		_label.text = tr("SUM_PROGRESS") % total
		_style.bg_color = BG_NORMAL
		_label.add_theme_color_override("font_color", Color.WHITE)
	reset_size()   # 문구 길이에 맞춰 크기 재계산
	position = place(get_combined_minimum_size(), screen_pos, safe_rect)
	visible = true

func hide_chip() -> void:
	visible = false

## 기본은 포인터 오른쪽 위. 오른쪽이 넘치면 왼쪽, 위가 넘치면 아래로 뒤집고 마지막에 clamp.
static func place(chip_size: Vector2, pointer: Vector2, safe: Rect2) -> Vector2:
	var pos := Vector2(pointer.x + OFFSET, pointer.y - OFFSET - chip_size.y)
	if pos.x + chip_size.x > safe.end.x:
		pos.x = pointer.x - OFFSET - chip_size.x
	if pos.y < safe.position.y:
		pos.y = pointer.y + FLIP_BELOW
	pos.x = clampf(pos.x, safe.position.x, maxf(safe.position.x, safe.end.x - chip_size.x))
	pos.y = clampf(pos.y, safe.position.y, maxf(safe.position.y, safe.end.y - chip_size.y))
	return pos

## 제거 확정 후 득점 팝업 ("+2"). 위로 떠오르며 사라짐. 본 게임(UI)과 레슨이 함께 씀.
static func popup(parent: Node, text: String, screen_pos: Vector2) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 28)
	lbl.add_theme_color_override("font_color", Color(1.0, 0.95, 0.2, 1.0))
	lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	lbl.add_theme_constant_override("outline_size", 4)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.position = screen_pos - Vector2(24, 20)
	lbl.z_index = 50
	parent.add_child(lbl)
	var tween := lbl.create_tween().set_parallel(true)
	tween.tween_property(lbl, "position:y", lbl.position.y - 70, 0.75)\
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUART)
	tween.tween_property(lbl, "modulate:a", 0.0, 0.75).set_delay(0.2)
	tween.finished.connect(lbl.queue_free)

## 뷰포트에서 하단 배너를 뺀 영역
static func safe_rect_for(viewport: Viewport) -> Rect2:
	var r := viewport.get_visible_rect()
	var ad_mgr := viewport.get_tree().root.get_node_or_null("AdManager")
	if ad_mgr:
		r.size.y -= ad_mgr.get_banner_vp_height()
	return r
