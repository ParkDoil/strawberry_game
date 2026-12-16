extends RefCounted
## 수확 퍼즐 고정 문제 (docs/design/strawberry-puzzle-set.md 6장).
## id 는 완료 기록의 저장 키 — 순서를 바꾸거나 문제를 끼워 넣어도 되지만 id 는 바꾸지 않는다.
## 제목 번역 키 = "PUZZLE_" + id 대문자. numbers 는 위→아래, 왼쪽→오른쪽.

const LIST := [
	{"id": "three_at_once",   "rows": 1, "cols": 5, "target": 3,  "limit": 1,
		"numbers": [2, 5, 5, 3, 2]},
	{"id": "over_the_gap",    "rows": 2, "cols": 3, "target": 6,  "limit": 2,
		"numbers": [2, 4, 3,  3, 6, 2]},
	{"id": "first_move",      "rows": 3, "cols": 3, "target": 9,  "limit": 3,
		"numbers": [3, 5, 2,  2, 5, 1,  3, 6, 3]},
	{"id": "inside_out",      "rows": 1, "cols": 8, "target": 8,  "limit": 4,
		"numbers": [9, 8, 2, 1, 7, 2, 8, 3]},
	{"id": "step_back",       "rows": 2, "cols": 4, "target": 7,  "limit": 2,
		"numbers": [5, 5, 2, 3,  2, 2, 1, 4]},
	{"id": "big_finish",      "rows": 3, "cols": 4, "target": 12, "limit": 4,
		"numbers": [9, 1, 7, 3,  2, 1, 1, 1,  1, 8, 2, 4]},
	{"id": "which_one",       "rows": 3, "cols": 4, "target": 12, "limit": 4,
		"numbers": [1, 4, 1, 9,  6, 4, 1, 1,  5, 2, 1, 5]},
	{"id": "leave_two",       "rows": 3, "cols": 4, "target": 10, "limit": 3,
		"numbers": [3, 2, 3, 5,  2, 3, 6, 1,  5, 2, 5, 3]},
	{"id": "two_nines",       "rows": 4, "cols": 4, "target": 16, "limit": 6,
		"numbers": [1, 9, 3, 7,  4, 3, 2, 4,  5, 1, 1, 1,  4, 1, 9, 5]},
	{"id": "three_four_five", "rows": 4, "cols": 4, "target": 12, "limit": 3,
		"numbers": [3, 1, 2, 1,  1, 5, 1, 4,  2, 3, 4, 6,  2, 1, 4, 1]},
	{"id": "only_start",      "rows": 4, "cols": 4, "target": 16, "limit": 5,
		"numbers": [2, 4, 1, 6,  1, 2, 4, 1,  6, 8, 2, 2,  2, 3, 5, 1]},
	{"id": "last_harvest",    "rows": 4, "cols": 5, "target": 20, "limit": 6,
		"numbers": [1, 4, 1, 2, 2,  6, 5, 2, 3, 1,  1, 3, 2, 1, 1,  9, 3, 9, 3, 1]},
]
