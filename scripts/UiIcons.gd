extends RefCounted
## assets/ui 아이콘을 버튼에 붙이는 공용 헬퍼 (Title · Settings · UI · SumChip)
## 목록 버튼은 모두 "아이콘 + 왼쪽 정렬 문구"로 맞춘다. 아이콘이 없는 같은 목록의 버튼은
## indent() 로 같은 폭의 빈 아이콘을 넣어 문구 시작 위치를 맞춘다.

const DIR   := "res://assets/ui/"
const BERRY := "res://assets/berry_icon_fg.png"   # 새 게임 시작 아이콘 (런처용 1024² 캔버스)
const BERRY_REGION := Rect2(205, 205, 614, 614)   # 그림이 있는 가운데 60% 만 잘라 다른 아이콘과 크기 맞춤

const ICON_SIZE := 26   # 목록 버튼 아이콘 폭
const ICON_GAP  := 12   # 아이콘과 문구 사이
const PAD_LEFT  := 14   # 버튼 왼쪽 안쪽 여백

static var _blank: Texture2D
static var _berry: AtlasTexture

static func tex(name: String) -> Texture2D:
	if name == "berry":
		if _berry == null:
			_berry = AtlasTexture.new()
			_berry.atlas = load(BERRY)
			_berry.region = BERRY_REGION
		return _berry
	return load(DIR + name + ".png")

## 목록 버튼: 왼쪽 아이콘 + 왼쪽 정렬 문구
static func apply(btn: Button, name: String, size: int = ICON_SIZE) -> void:
	btn.icon = tex(name)
	if name == "berry":   # 컬러 딸기 — PrimaryButton 의 어두운 아이콘 색을 곱하지 않음
		for c in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color", "icon_focus_color"]:
			btn.add_theme_color_override(c, Color.WHITE)
	_layout(btn, size)

## 아이콘만 있는 버튼 (닫기 · HUD 설정): 가운데
static func apply_icon_only(btn: Button, name: String, size: int) -> void:
	btn.icon = tex(name)
	btn.add_theme_constant_override("icon_max_width", size)
	btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER

## 아이콘 없는 버튼을 아이콘 버튼과 같은 문구 시작 위치로
static func indent(btn: Button, size: int = ICON_SIZE) -> void:
	if _blank == null:
		var img := Image.create(ICON_SIZE, ICON_SIZE, false, Image.FORMAT_RGBA8)   # 투명. icon_max_width 는 축소만 하므로 실제 크기로
		_blank = ImageTexture.create_from_image(img)
	btn.icon = _blank
	_layout(btn, size)

static func _layout(btn: Button, size: int) -> void:
	btn.add_theme_constant_override("icon_max_width", size)
	btn.add_theme_constant_override("h_separation", ICON_GAP)
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	# 트리 밖에서는 프로젝트 Theme 의 variation(PrimaryButton 등)이 조회되지 않음 → 붙은 뒤 복제
	if not btn.is_inside_tree():
		btn.tree_entered.connect(_pad_left.bind(btn), CONNECT_ONE_SHOT)
	else:
		_pad_left(btn)

static func _pad_left(btn: Button) -> void:
	# 테마 기본 여백(약 4px)은 너무 좁음 → 상태별 스타일을 복제해 왼쪽 여백만 넓힘
	for state in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		var sb := btn.get_theme_stylebox(state)
		if sb:
			sb = sb.duplicate()
			sb.content_margin_left = PAD_LEFT
			btn.add_theme_stylebox_override(state, sb)
