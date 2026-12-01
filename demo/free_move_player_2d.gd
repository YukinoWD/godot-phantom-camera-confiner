class_name FreeMovePlayer2D
extends CharacterBody2D
## =====================================================================
## 测试用的四向自由移动控制器
##
## WASD / 方向键驱动 Input.get_vector("Left","Right","Up","Down")，
## 项目 project.godot 里已定义这四个 action。
##
## 设计取舍（为了让相机测试结论可信）：
##   · 无重力、无地形碰撞 —— collision_mask = 0，纯粹拖拽主角做几何验证，
##     地图里任何地方都能走到，方便刻意走进窄走廊测试限制器。
##   · 默认瞬时启停（move_smoothing = 0）—— 主角速度不引入额外平滑，
##     这样相机出现的任何延迟/滞后都确定来自相机，而不是来自主角。
##   · MOTION_MODE_FLOATING —— 不做地面吸附，四向对称。
## =====================================================================

@export_category("移动")
## 基础速度（像素/秒）
@export var move_speed: float = 520.0
## 按住 Shift 的加速倍率
@export var fast_multiplier: float = 2.5
## 加速/减速的平滑时间（秒）。0 = 瞬时启停；0.1~0.2 有一点惯性手感
@export_range(0.0, 0.5, 0.01) var move_smoothing: float = 0.0

@export_category("外观")
@export var tint: Color = Color(1.0, 0.72, 0.28, 1.0)

@onready var _sprite: Sprite2D = get_node_or_null("Visual/Sprite2D_Body") as Sprite2D


func _ready() -> void:
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	# 不与任何东西碰撞：本场景只验证相机，不验证物理
	collision_layer = 0
	collision_mask = 0
	if not is_in_group("Player"):
		add_to_group("Player")
	if _sprite != null:
		_sprite.modulate = tint


func _physics_process(delta: float) -> void:
	var dir := Input.get_vector("Left", "Right", "Up", "Down")

	var target := dir * move_speed
	if Input.is_key_pressed(KEY_SHIFT) or Input.is_key_pressed(KEY_CTRL):
		target *= fast_multiplier

	if move_smoothing > 0.001:
		var k: float = 1.0 - exp(-delta / move_smoothing)
		velocity = velocity.lerp(target, k)
	else:
		velocity = target

	move_and_slide()
