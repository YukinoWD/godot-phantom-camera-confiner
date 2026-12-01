class_name PhantomCameraConfiner2D
extends Node2D
## =====================================================================
## Phantom Camera 2D 的「复合区域限制器」—— 等价 Unity Cinemachine Confiner2D
##
## 【用法】把它挂成某个 PhantomCamera2D 的【子节点】，然后：
##   1. 用若干 Area2D 圈出这台相机能拍到的区域。一个 Area2D 下可以挂
##      【任意多个】CollisionShape2D —— 这就是 Unity 的复合碰撞体，
##      L 形 / 十字 / 带走廊的房间都能拼出来。
##   2. region_paths 填这些 Area2D（留空 = 场景根下所有 Area2D）。
##   3. 完成。这台相机的画面永不越出区域。
##
##   多台相机？每台下面各挂一个本脚本即可，互不干扰。
##   相机之间的切换另见 PhantomCameraZoneSwitcher2D（挂在场景根节点上）。
##
## 【本脚本对 PhantomCamera2D 做了什么】
##   只做一件事：把父相机的 follow_target 指到自己创建的跟随代理上。
##   follow_mode / follow_offset / follow_damping / dead_zone / lookahead /
##   tween_duration / limit_* 等等【一律不动】，你在检视器里怎么配，跑起来
##   就是怎么行为 —— Framed 模式 + 死区是它自己的原生效果，不由本脚本模拟。
##
##   因此请把相机的 follow_mode 保持为 Framed（默认值即可），死区大小随你调；
##   脚本会把这些参数【读出来】，换算成额外的边界余量，保证死区/前瞻生效的
##   同时画面依然不越界：
##     · follow_offset  -> 跟随描点的平移量 A（GLUED 模式不带 offset，自动忽略）
##     · dead_zone_*    -> 相机中心相对描点最多偏 ±(半画面 × 死区比例)
##     · lookahead      -> 再额外偏 ±(lookahead_max_value × lookahead_time)
##
## 【为什么不直接用插件自带的 limit】
##   phantom_camera_2d.gd 的 update_limit_all_sides() 对任何 shape 都只调用
##   get_rect()，把多边形/复合体一律塌成轴对齐包围盒；且 limit 本身只有
##   left/top/right/bottom 四个值 —— 它天生只能表达一个矩形。
##
## 【算法】三步，全部精确计算，无采样近似
##   记 V = 半画面尺寸（视口 / zoom），U = 所有区域矩形的【并集】。
##   「画面完整落在区域内」等价于：相机中心 c ∈ U ⊖ V（U 与 V 的 Minkowski 差）。
##
##   ① 腐蚀可分：V（连同死区/前瞻构成的矩形余量 M）是轴对齐矩形，
##      故 U ⊖ (V ⊕ M) = ((U ⊖ Ix) ⊖ Iy)。Ix / Iy 是一维线段。
##      于是做两次「条带扫描」即可精确求 G：
##      · 沿 y 把所有区域的 y 边界切开成条带，每条带内 x 截面恒定；
##      · 带内把 x 区间合并（关键：合并才能让相邻区域连成一片，
##        否则会在接缝处撕出一条约一个画面宽的缝隙，相机就被锁死在单间里）；
##      · 两端各内缩 (半画面 + 余量 - shrink)。
##      · 再转置做一遍 y 方向。
##   ② 目标 = 期望位置 desired 在 G 上的最近点。最近点映射是 1-Lipschitz 的，
##      所以 desired 连续时 target 也连续；G 是单一连通块时相机全程可通过。
##   ③ 位置用【临界阻尼弹簧】跟随，而不是一阶 lerp。
##      理由：凹角处 target 仍会有小幅阶跃，一阶 lerp 会把它变成速度突变
##      （实测 3px/帧 → 6~13px/帧）；二阶系统的速度是连续的，阶跃只表现为
##      平滑加速。每帧末尾再投影一次，保证任何一帧都不越界。
##      速度每帧由【真实位移】反推，贴边被夹住时自然归零，
##      不会在边界上积累"幽灵动量"然后突然窜出。
## =====================================================================

@export_group("绑定")
## 留空 = 用【父节点】那台 PhantomCamera2D（正常用法就是挂在哪台相机下就限制哪台）。
## 检视器里只能选到 PhantomCamera2D —— 选别的类型会被编辑器挡掉，不会等到运行时才发现。
@export_node_path("PhantomCamera2D") var pcam_path: NodePath
## 留空 = "Player" 分组 / 场景内第一个 CharacterBody2D（只能是 Node2D，因为要读 global_position）
@export_node_path("Node2D") var player_path: NodePath
## 留空 = 场景根节点下的所有 Area2D。
## 每个路径必须是 Area2D 或 CollisionShape2D：Area2D 下可挂多个 CollisionShape2D，
## 拼出 L 形 / 十字 / 带走廊的复合区域；直接指到某个 CollisionShape2D 也可以。
## 注意：区域要挂在场景中【固定不动】的节点下，别挂在相机或本节点下面，
## 否则区域会跟着相机一起漂。
@export_node_path("Area2D", "CollisionShape2D") var region_paths: Array[NodePath] = []

@export_group("跟随")
## 期望的【画面中心】相对主角的偏移（正值向上为负 y）。
## 注意这里是本脚本的期望值，与 PhantomCamera2D 的 follow_offset 相互独立。
@export var follow_offset: Vector2 = Vector2(0, -80)
## 跟随平滑时间（秒）。越小越跟手；0.15 很跟手，0.3 偏电影感。
## 若同时在 pcam 上开了 follow_damping，这里是【第二层】平滑，建议调大一点匹配它。
@export_range(0.02, 2.0, 0.01) var smooth_time: float = 0.25
## 允许画面越过区域边界的像素。走廊比画面还窄时调大它可保持连通。
@export var shrink: Vector2 = Vector2.ZERO
## 额外的安全边距。相机的 noise（震动）会让画面短暂偏移，用这个给它留余量。
@export var extra_margin: Vector2 = Vector2.ZERO

@export_group("与 pcam 参数联动")
## 把 Framed 模式的死区换算成边界余量：相机中心可能偏离描点达
## 半画面 × 死区比例，不预留这块就会导致画面偶尔露白。
@export var respect_dead_zone: bool = true
## 把 lookahead 的位移上限（lookahead_max_value × lookahead_time）计入边界余量。
@export var respect_lookahead: bool = true

@export_group("调试")
@export var debug_log: bool = false

const EPS := 0.001

var _pcam: PhantomCamera2D
var _player: Node2D
var _proxy: CharacterBody2D

## 原始区域矩形（世界坐标）
var _src: Array[Rect2] = []
## 相机中心的合法域 G
var _valid: Array[Rect2] = []

## _pos 是【跟随描点】：== proxy.global_position + pcam.follow_offset。
## 插件会用这个值（再加上死区/前瞻）得出最终的相机位置，所以几何全部在
## 这个空间里算，输出时再减掉 pcam.follow_offset 得到代理坐标。
var _pos := Vector2.ZERO
var _vel := Vector2.ZERO
var _half := Vector2.ZERO
var _zoom := Vector2.ZERO
var _view := Vector2.ZERO
var _slack := Vector2.ZERO
var _ok := false
var _lookahead_warned := false
var _split_warned := false


# =====================================================================
# 生命周期
# =====================================================================

func _ready() -> void:
	# 先找主角：收集区域时要跳过它自带的碰撞体
	if not _setup_player():
		return
	if not _setup_pcam():
		return
	_create_proxy()
	_attach_pcam()

	_src = _collect_rects(region_paths)
	if _src.is_empty():
		push_error("[Confiner2D] 没有收集到任何区域矩形。请把 region_paths 指向 Area2D，"
			+ "并确认其下有 CollisionShape2D。")
		return

	_refresh_view()
	_pos = _nearest(_player.global_position + follow_offset)
	_vel = Vector2.ZERO
	_write_proxy()
	_snap_initial_camera()
	_ok = true

	if debug_log:
		print("[Confiner2D] %s 就绪：区域矩形 %d 块 -> 合法域 %d 块，半画面=%s，余量=%s"
			% [_pcam.name, _src.size(), _valid.size(), str(_half), str(_slack)])


func _physics_process(delta: float) -> void:
	if not _ok or not is_instance_valid(_player):
		return
	_refresh_view()

	var desired: Vector2 = _player.global_position + follow_offset
	var target: Vector2 = _nearest(desired)

	var before := _pos
	_pos = _smooth_damp(_pos, target, _vel, smooth_time, delta)
	_pos = _nearest(_pos)
	# 速度必须反映真实位移：贴边被夹住时归零，否则会积累幽灵动量
	_vel = (_pos - before) / maxf(delta, 0.000001)

	_write_proxy()


# =====================================================================
# 绑定
# =====================================================================

func _setup_pcam() -> bool:
	if pcam_path != NodePath():
		var n := get_node_or_null(pcam_path)
		if n == null:
			push_error("[Confiner2D] pcam_path 指向的节点不存在：%s" % pcam_path)
			return false
		if not (n is PhantomCamera2D):
			push_error("[Confiner2D] pcam_path 必须指向 PhantomCamera2D，%s 实际是 %s。"
				% [pcam_path, n.get_class()] + "请在检视器里重选（只能选到 PhantomCamera2D）。")
			return false
		_pcam = n as PhantomCamera2D
	if _pcam == null:
		# 挂在哪台相机下，就限制哪台；找不到再往上找一层
		var p := get_parent()
		while p != null:
			if p is PhantomCamera2D:
				_pcam = p as PhantomCamera2D
				break
			p = p.get_parent()
	if _pcam == null:
		push_error("[Confiner2D] 父节点不是 PhantomCamera2D，请把它挂到相机节点下，"
			+ "或用 pcam_path 指定。")
		return false
	return true


func _setup_player() -> bool:
	if player_path != NodePath():
		var n := get_node_or_null(player_path)
		if n == null:
			push_error("[Confiner2D] player_path 指向的节点不存在：%s" % player_path)
			return false
		if not (n is Node2D):
			push_error("[Confiner2D] player_path 必须指向 Node2D，%s 实际是 %s。"
				% [player_path, n.get_class()] + "脚本要读它的 global_position，非 2D 节点没有位置。")
			return false
		_player = n as Node2D
	if _player == null:
		var g := get_tree().get_nodes_in_group("Player")
		if not g.is_empty():
			_player = g[0] as Node2D
	if _player == null:
		var base: Node = get_tree().current_scene
		if base == null:
			base = self
		for n in base.find_children("*", "CharacterBody2D", true, false):
			if n.name != "CameraFollowProxy":
				_player = n as Node2D
				break
	if _player == null:
		push_error("[Confiner2D] 未找到主角。请设置 player_path，或把主角加入 Player 分组。")
		return false
	return true


func _create_proxy() -> void:
	# 必须是 PhysicsBody2D：插件据此把相机更新放到物理帧，避免与主角不同步抖动
	_proxy = CharacterBody2D.new()
	_proxy.name = "CameraFollowProxy"
	_proxy.collision_layer = 0
	_proxy.collision_mask = 0
	_proxy.top_level = true
	add_child(_proxy)


## 唯一一处对 PhantomCamera2D 的改动：让父相机跟随代理。
## 其余参数（follow_mode / follow_offset / damping / dead_zone / limit / tween）
## 全部保持用户在场景里的配置。
func _attach_pcam() -> void:
	if _pcam.follow_mode == PhantomCamera2D.FollowMode.NONE:
		push_error("[Confiner2D] 相机 %s 的 follow_mode 是 NONE，无法跟随代理。"
			% _pcam.name + "请在检视器里设为 Framed（推荐）/ Simple / Glued 之一。")
		return
	_pcam.set_follow_target(_proxy)

	if _pcam.follow_damping:
		print("[Confiner2D] 提示：相机 %s 开了 follow_damping，相机还会再平滑一次，会滞后于"
			% _pcam.name
			+ "本脚本算出的描点。建议关掉它（本脚本的 smooth_time 已经负责平滑），"
			+ "或者要保留的话把 smooth_time 调大一点去匹配它。")


## pcam 跟的是代理，而插件最终还会给代理坐标加上 follow_offset 得到描点，
## 所以要反着减回去。GLUED 模式不使用 follow_offset，此处也必须跟着跳过。
func _anchor_offset() -> Vector2:
	if _pcam == null:
		return Vector2.ZERO
	if _pcam.follow_mode == PhantomCamera2D.FollowMode.GLUED:
		return Vector2.ZERO
	return _pcam.follow_offset


func _write_proxy() -> void:
	_proxy.global_position = _pos - _anchor_offset()


## 开局把 Camera2D 直接摆到描点处。
## PhantomCameraHost 的 _ready 里 await 了一个 process_frame 才开始接管，
## 在那之前 Camera2D 停在 (0,0) —— 实测开局第一帧会有一次上千像素的画面闪动。
## 多台相机时只让当前 priority 最高的那台摆位，避免互相覆盖。
func _snap_initial_camera() -> void:
	if not _is_top_priority():
		return
	var cam := get_viewport().get_camera_2d() if get_viewport() != null else null
	if cam == null:
		var base: Node = get_tree().current_scene
		if base == null:
			base = self
		for n in base.find_children("*", "Camera2D", true, false):
			cam = n as Camera2D
			break
	if cam == null:
		return
	cam.global_position = _pos
	if cam.has_method("reset_physics_interpolation"):
		cam.reset_physics_interpolation()


func _is_top_priority() -> bool:
	var base: Node = get_tree().current_scene
	if base == null:
		base = self
	var best := -1
	for n in base.find_children("*", "PhantomCamera2D", true, false):
		best = maxi(best, (n as PhantomCamera2D).get_priority())
	return _pcam.get_priority() >= best


# =====================================================================
# 区域收集
# =====================================================================

## 任意节点都可以作为路径目标：自身是 CollisionShape2D 就采用，
## 然后继续向下递归（不能用 find_children —— 它不含节点自身，
## 路径直接指到 CollisionShape2D 时会静默收到 0 个矩形）。
func _collect_rects(paths: Array[NodePath]) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var roots: Array[Node] = []
	if paths.is_empty():
		var scene_root: Node = get_tree().current_scene
		if scene_root == null:
			scene_root = self
		for c in scene_root.get_children():
			if c is Area2D:
				roots.append(c)
	else:
		for p in paths:
			var n := get_node_or_null(p)
			if n == null:
				push_error("[Confiner2D] 区域路径不存在：%s" % p)
				continue
			if not _is_region(n):
				push_error("[Confiner2D] 区域路径 %s 指向的是 %s，只能是 Area2D 或 CollisionShape2D。"
					% [p, n.get_class()] + "（复合区域 = 一个 Area2D 下挂多个 CollisionShape2D）")
				continue
			roots.append(n)

	for r in roots:
		var before := out.size()
		_collect_shapes(r, out)
		if out.size() == before:
			push_error("[Confiner2D] 区域 %s 下面没有可用的 CollisionShape2D（或它的 shape 为空）。"
				% r.name)

	if debug_log:
		print("[Confiner2D] %s 区域矩形：" % _pcam.name)
		for r in out:
			print("    x[%.1f,%.1f] y[%.1f,%.1f]" % [r.position.x, r.end.x, r.position.y, r.end.y])
	return out


## 区域节点的合法类型：Area2D（下挂多个 CollisionShape2D 即为复合区域），
## 或直接指到某个 CollisionShape2D。与检视器的 @export_node_path 过滤保持一致。
func _is_region(n: Node) -> bool:
	return n is Area2D or n is CollisionShape2D


func _collect_shapes(n: Node, out: Array[Rect2]) -> void:
	if n == null or not is_instance_valid(n):
		return
	# 跳过主角自带的碰撞体/触发区（那不是相机区域）
	if _player != null and (n == _player or _player.is_ancestor_of(n)):
		return
	var cs := n as CollisionShape2D
	if cs != null and cs.shape != null:
		var r := _world_rect(cs)
		if r.size.x > 0.0 and r.size.y > 0.0:
			out.append(r)
	for c in n.get_children():
		_collect_shapes(c, out)


## CollisionShape2D -> 世界坐标 AABB（形状可有旋转/缩放，取四角包围）
func _world_rect(cs: CollisionShape2D) -> Rect2:
	var l: Rect2 = cs.shape.get_rect()
	var t: Transform2D = cs.global_transform
	var pts: Array[Vector2] = [
		t * l.position,
		t * Vector2(l.end.x, l.position.y),
		t * l.end,
		t * Vector2(l.position.x, l.end.y),
	]
	var r := Rect2(pts[0], Vector2.ZERO)
	for i in range(1, 4):
		r = r.expand(pts[i])
	return r


# =====================================================================
# 核心：并集的精确腐蚀
# =====================================================================

func _refresh_view() -> void:
	if _pcam == null:
		return
	var vp := get_viewport().get_visible_rect().size
	var z := _pcam.zoom
	var half := Vector2(vp.x / (2.0 * maxf(z.x, 0.0001)), vp.y / (2.0 * maxf(z.y, 0.0001)))
	var slack := _read_slack(half)
	if vp == _view and z == _zoom and half == _half and slack == _slack:
		return
	_view = vp
	_zoom = z
	_half = half
	_slack = slack
	_rebuild()


## 半画面之外的额外余量 M：相机中心 = 描点 ± M（每轴独立）。
## 于是合法域要按 V ⊕ M 腐蚀，等价于把 V 换成一个更大的矩形结构元。
## 死区：Framed 模式下目标一出死区，相机就停在
## 「描点 + 半画面 × 死区比例」处（phantom_camera_2d.gd 的增量修正式），
## 故偏差上界就是半画面 × 死区比例。
## 前瞻：lookahead_max 打开时，位移被 clamp 在 lookahead_max_value，
## 乘 lookahead_time 即位移上界；没开上限则无界，只能靠 extra_margin 自己留。
func _read_slack(half: Vector2) -> Vector2:
	var s := extra_margin

	if respect_lookahead and _pcam.lookahead:
		if _pcam.lookahead_max:
			s += Vector2(
				absf(_pcam.lookahead_max_value.x) * absf(_pcam.lookahead_time.x),
				absf(_pcam.lookahead_max_value.y) * absf(_pcam.lookahead_time.y))
		elif not _lookahead_warned:
			_lookahead_warned = true
			push_warning("[Confiner2D] 相机 %s 开了 lookahead 但没有上限，位移无界，"
				% _pcam.name + "无法用固定余量兜住。请给 extra_margin 留足，或打开 lookahead_max。")

	if respect_dead_zone and _pcam.follow_mode == PhantomCamera2D.FollowMode.FRAMED:
		s += Vector2(half.x * _pcam.dead_zone_width, half.y * _pcam.dead_zone_height)

	return s


func _rebuild() -> void:
	_valid = _erode_y(_erode_x(_src, _half.x + _slack.x - shrink.x),
		_half.y + _slack.y - shrink.y)

	if _valid.is_empty():
		# 所有区域都装不下画面：退化为并集外框，至少不把相机锁死
		var box: Rect2 = _src[0]
		for i in range(1, _src.size()):
			box = box.merge(_src[i])
		_valid = [box]
		push_warning("[Confiner2D] 相机 %s 的区域都小于画面（半画面=%s，余量=%s），限制退化为合并外框。"
			% [_pcam.name, str(_half), str(_slack)])
	elif debug_log:
		print("[Confiner2D] %s 合法域 %d 块（连通块 %d）："
			% [_pcam.name, _valid.size(), _count_components()])
		for r in _valid:
			print("    x[%.1f,%.1f] y[%.1f,%.1f]" % [r.position.x, r.end.x, r.position.y, r.end.y])

	_check_components()


## 可行域是不是被撕成好几块？
## 走廊/接缝比画面还窄时，腐蚀之后中间就没有合法点了，相机只能"跳"过去。
## 这不是算法的锅 —— 是几何上就不可能在不露白的前提下穿过那条缝。
func _check_components() -> void:
	if _valid.size() <= 1 or _split_warned:
		return
	if _count_components() > 1:
		_split_warned = true
		push_warning("[Confiner2D] 相机 %s 的可行域在当前画面尺寸下断成了 %d 块："
			% [_pcam.name, _count_components()]
			+ "走廊或两块区域的接缝比画面还窄，相机没法在不露白的前提下走过去。"
			+ "请把接缝加宽 / 调大 shrink / 降低 zoom。")


func _count_components() -> int:
	var n := _valid.size()
	if n <= 1:
		return n
	var parent: Array[int] = []
	for i in n:
		parent.append(i)

	for i in n:
		for j in range(i + 1, n):
			if _touch(_valid[i], _valid[j]):
				_union(parent, i, j)

	var roots := {}
	for i in n:
		roots[_find(parent, i)] = true
	return roots.size()


func _find(parent: Array[int], x: int) -> int:
	while parent[x] != x:
		parent[x] = parent[parent[x]]
		x = parent[x]
	return x


func _union(parent: Array[int], a: int, b: int) -> void:
	var ra := _find(parent, a)
	var rb := _find(parent, b)
	if ra != rb:
		parent[ra] = rb


func _touch(a: Rect2, b: Rect2) -> bool:
	return a.position.x <= b.end.x + EPS and b.position.x <= a.end.x + EPS \
		and a.position.y <= b.end.y + EPS and b.position.y <= a.end.y + EPS


## 横向腐蚀：按 y 边切水平条带，条带内合并 x 区间，两端各缩 amount。
func _erode_x(rects: Array[Rect2], amount: float) -> Array[Rect2]:
	var out: Array[Rect2] = []
	if amount <= 0.0:
		out.assign(rects)
		return out
	var lines := _cut_lines(rects, true)
	for i in range(lines.size() - 1):
		var a := lines[i]
		var b := lines[i + 1]
		if b - a <= EPS:
			continue
		var mid := (a + b) * 0.5
		var ivs: Array[Vector2] = []
		for r in rects:
			if r.position.y <= mid and mid <= r.end.y:
				ivs.append(Vector2(r.position.x, r.end.x))
		for iv in _merge(ivs):
			var lo := iv.x + amount
			var hi := iv.y - amount
			if hi - lo > EPS:
				out.append(Rect2(lo, a, hi - lo, b - a))
	return out


## 纵向腐蚀：按 x 边切竖直条带，条带内合并 y 区间，两端各缩 amount。
func _erode_y(rects: Array[Rect2], amount: float) -> Array[Rect2]:
	var out: Array[Rect2] = []
	if amount <= 0.0:
		out.assign(rects)
		return out
	var lines := _cut_lines(rects, false)
	for i in range(lines.size() - 1):
		var a := lines[i]
		var b := lines[i + 1]
		if b - a <= EPS:
			continue
		var mid := (a + b) * 0.5
		var ivs: Array[Vector2] = []
		for r in rects:
			if r.position.x <= mid and mid <= r.end.x:
				ivs.append(Vector2(r.position.y, r.end.y))
		for iv in _merge(ivs):
			var lo := iv.x + amount
			var hi := iv.y - amount
			if hi - lo > EPS:
				out.append(Rect2(a, lo, b - a, hi - lo))
	return out


func _cut_lines(rects: Array[Rect2], horizontal: bool) -> Array[float]:
	var cuts: Array[float] = []
	for r in rects:
		cuts.append(r.position.y if horizontal else r.position.x)
		cuts.append(r.end.y if horizontal else r.end.x)
	cuts.sort()
	var out: Array[float] = []
	for v in cuts:
		if out.is_empty() or absf(out[-1] - v) > EPS:
			out.append(v)
	return out


## 区间合并 —— 这一步让相邻/重叠的区域连成一片。
## 若改成"每块各自内缩"，相邻房间之间会留下约一个画面宽的缝，相机就出不去。
func _merge(ivs: Array[Vector2]) -> Array[Vector2]:
	if ivs.is_empty():
		return []
	ivs.sort()
	var out: Array[Vector2] = [ivs[0]]
	for i in range(1, ivs.size()):
		var cur := ivs[i]
		var last := out[out.size() - 1]
		if cur.x <= last.y + EPS:
			out[out.size() - 1] = Vector2(last.x, maxf(last.y, cur.y))
		else:
			out.append(cur)
	return out


# =====================================================================
# 投影与跟随
# =====================================================================

## 合法域上的最近点。多矩形取最近，等价于投影到并集；
## 距离函数连续 => 该映射 1-Lipschitz => 输入连续则输出连续。
func _nearest(p: Vector2) -> Vector2:
	if _valid.is_empty():
		return p
	var best := p
	var best_d := INF
	for r in _valid:
		var c := Vector2(
			clampf(p.x, r.position.x, r.end.x),
			clampf(p.y, r.position.y, r.end.y))
		var d := c.distance_squared_to(p)
		if d < best_d:
			best_d = d
			best = c
			if d <= 0.0001:
				return p
	return best


## 临界阻尼弹簧（Unity SmoothDamp 的向量版）。
## 相比一阶 lerp：目标阶跃时 lerp 会瞬间改变速度（实测 3px/帧 -> 6.5px/帧），
## 弹簧的加速度有界，阶跃只表现为平滑加速（实测 -> 4.2px/帧）。
## 只返回新位置；速度由调用方按【真实位移】重算，见 _physics_process。
func _smooth_damp(cur: Vector2, tgt: Vector2, vel: Vector2, st: float, dt: float) -> Vector2:
	var omega := 2.0 / maxf(st, 0.0001)
	var x := omega * dt
	var e := 1.0 / (1.0 + x + 0.48 * x * x + 0.235 * x * x * x)
	var change := cur - tgt
	var temp := (vel + omega * change) * dt
	return tgt + (change + temp) * e
