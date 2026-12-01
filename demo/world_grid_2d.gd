extends Node2D
## =====================================================================
## 世界网格背景（单节点 _draw 一次性绘制，无子节点开销）
##
## 用途：让「镜头是否真的在动」肉眼可见。纯色背景下相机移动完全看不出来，
## 有网格就能直接判断跟随是否平顺、有没有顿挫。每 5 格一条加亮主线。
## =====================================================================

@export var bounds: Rect2 = Rect2(-1600, -1700, 4400, 2900)
@export var cell: Vector2 = Vector2(160, 160)
@export var minor_color: Color = Color(1, 1, 1, 0.055)
@export var major_color: Color = Color(1, 1, 1, 0.14)
@export var major_every: int = 5


func _ready() -> void:
	z_index = -10


func _draw() -> void:
	var x0 := snappedf(bounds.position.x, cell.x)
	var y0 := snappedf(bounds.position.y, cell.y)
	var x1: float = bounds.position.x + bounds.size.x
	var y1: float = bounds.position.y + bounds.size.y

	var ix := 0
	var x := x0
	while x <= x1:
		var c := major_color if ix % major_every == 0 else minor_color
		draw_line(Vector2(x, y0), Vector2(x, y1), c)
		x += cell.x
		ix += 1

	var iy := 0
	var y := y0
	while y <= y1:
		var c := major_color if iy % major_every == 0 else minor_color
		draw_line(Vector2(x0, y), Vector2(x1, y), c)
		y += cell.y
		iy += 1
