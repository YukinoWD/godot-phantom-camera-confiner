class_name PhantomCameraZoneSwitcher2D
extends Node2D
## =====================================================================
## 相机分区切换器（挂场景根节点上）
##
## 【干什么】主角走进哪个分区的区域，就把那台 PhantomCamera2D 的 priority
## 提到最高 —— 剩下的（谁激活、怎么补间、补间多久）全部交给 Phantom Camera
## 插件自己的机制完成，本脚本不插手画面、不做补间、不改相机参数。
##
## 【用法】
##   1. 挂到场景根节点上。
##   2. 在本节点下加若干 PhantomCameraZone2D 子节点，每个指向一台相机 + 它的区域。
##   3. 每台相机下面各挂一个 PhantomCameraConfiner2D 限制它的画面范围。
##   4. 完成。
##
## 【切换规则】（刻意做得很简单，避免抖动）
##   · 主角还在当前分区里 -> 不动（区域重叠时不会来回切）
##   · 主角离开了当前分区     -> 切到"包含主角、且 priority_bonus 最高"的分区
##   · 主角不在任何分区里     -> 保持当前分区
##
## 【为什么不直接用插件的 priority 手写】
##   插件只按 priority 选相机，不提供"主角进入某区域"的判定；
##   本脚本补的就是这个判定，判定完只改 priority，切换体验完全由插件决定。
## =====================================================================

@export_group("绑定")
## 留空 = 自动收集本节点下所有 PhantomCameraZone2D 子节点。
## 检视器只能选到 PhantomCameraZone2D，别的类型会被编辑器挡掉。
@export_node_path("PhantomCameraZone2D") var zone_paths: Array[NodePath] = []
## 留空 = "Player" 分组 / 场景内第一个 CharacterBody2D（只能是 Node2D，因为要读 global_position）
@export_node_path("Node2D") var player_path: NodePath

@export_group("切换")
## 激活的相机在【所有分区原始 priority 的最大值】之上再叠加的值，
## 保证它一定是场景里 priority 最高的那台
@export var priority_boost: int = 20

@export_group("调试")
@export var debug_log: bool = false

var _zones: Array[Zone] = []
var _player: Node2D
var _cur := -1
var _max_priority := 0


func _ready() -> void:
	if not _setup_player():
		return
	if not _setup_zones():
		return
	_cur = _pick_zone()
	_activate(_cur)
	if debug_log:
		print("[ZoneSwitcher] 就绪：%d 个分区，初始激活 %d（%s）"
			% [_zones.size(), _cur, _zones[_cur].pcam.name])


func _physics_process(_delta: float) -> void:
	if _zones.size() <= 1 or _player == null:
		return
	var want := _pick_zone()
	if want != _cur:
		if debug_log:
			print("[ZoneSwitcher] 切换 %d -> %d（%s），交给插件自己补间"
				% [_cur, want, _zones[want].pcam.name])
		_cur = want
		_activate(_cur)


# =====================================================================
# 配置
# =====================================================================

func _setup_player() -> bool:
	if player_path != NodePath():
		var n := get_node_or_null(player_path)
		if n == null:
			push_error("[ZoneSwitcher] player_path 指向的节点不存在：%s" % player_path)
			return false
		if not (n is Node2D):
			push_error("[ZoneSwitcher] player_path 必须指向 Node2D，%s 实际是 %s。"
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
		push_error("[ZoneSwitcher] 未找到主角。请设置 player_path，或把主角加入 Player 分组。")
		return false
	return true


func _setup_zones() -> bool:
	var nodes: Array[Node] = []
	_zones.clear()
	if zone_paths.is_empty():
		for c in get_children():
			if c is PhantomCameraZone2D:
				nodes.append(c)
	else:
		for p in zone_paths:
			var n := get_node_or_null(p)
			if n == null:
				push_error("[ZoneSwitcher] zone_paths 路径不存在：%s" % p)
				continue
			if not (n is PhantomCameraZone2D):
				push_error("[ZoneSwitcher] zone_paths 里的 %s 是 %s，只能是 PhantomCameraZone2D。"
					% [p, n.get_class()] + "请在检视器里重选（只能选到 PhantomCameraZone2D）。")
				continue
			nodes.append(n)

	var max_base := 0
	for n in nodes:
		var zn := n as PhantomCameraZone2D
		var z := Zone.new()
		z.pcam = _resolve_pcam(n, zn.pcam_path)
		if z.pcam == null:
			push_error("[ZoneSwitcher] 分区 %s 没找到 PhantomCamera2D，请设置 pcam_path。" % n.name)
			continue
		z.base_priority = z.pcam.get_priority()
		z.bonus = zn.priority_bonus
		z.rects = _collect_rects(n, zn.region_paths)
		if z.rects.is_empty():
			push_error("[ZoneSwitcher] 分区 %s 没收到区域矩形，请设置 region_paths。" % n.name)
			continue
		max_base = maxi(max_base, z.base_priority)
		_zones.append(z)

	if _zones.is_empty():
		push_error("[ZoneSwitcher] 没有任何可用的分区。")
		return false

	_max_priority = max_base + priority_boost
	return true


func _resolve_pcam(from: Node, p: NodePath) -> PhantomCamera2D:
	if p == NodePath():
		push_error("[ZoneSwitcher] 分区 %s 没填 pcam_path。" % from.name)
		return null
	var n: Node = from.get_node_or_null(p)
	if n == null:
		var base: Node = get_tree().current_scene
		if base != null:
			n = base.get_node_or_null(p)
	if n == null:
		push_error("[ZoneSwitcher] 分区 %s 的 pcam_path 指向的节点不存在：%s" % [from.name, p])
		return null
	if not (n is PhantomCamera2D):
		push_error("[ZoneSwitcher] 分区 %s 的 pcam_path 是 %s，只能指向 PhantomCamera2D。"
			% [from.name, n.get_class()])
		return null
	return n as PhantomCamera2D


## 区域 = 若干矩形的并集；路径相对于分区节点
func _collect_rects(from: Node, paths: Array[NodePath]) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var roots: Array[Node] = []
	if paths.is_empty():
		var base: Node = get_tree().current_scene
		if base == null:
			base = self
		for c in base.get_children():
			if c is Area2D:
				roots.append(c)
	else:
		for p in paths:
			var n := from.get_node_or_null(p)
			if n == null:
				push_error("[ZoneSwitcher] 分区 %s 的区域路径不存在：%s" % [from.name, p])
				continue
			if not (n is Area2D or n is CollisionShape2D):
				push_error("[ZoneSwitcher] 分区 %s 的区域路径 %s 是 %s，只能是 Area2D 或"
					% [from.name, p, n.get_class()] + " CollisionShape2D。")
				continue
			roots.append(n)
	for r in roots:
		var before := out.size()
		_collect_shapes(r, out)
		if out.size() == before:
			push_error("[ZoneSwitcher] 分区 %s 的区域 %s 下没有可用的 CollisionShape2D。"
				% [from.name, r.name])
	return out


func _collect_shapes(n: Node, out: Array[Rect2]) -> void:
	if n == null or not is_instance_valid(n):
		return
	var cs := n as CollisionShape2D
	if cs != null and cs.shape != null:
		var r := _world_rect(cs)
		if r.size.x > 0.0 and r.size.y > 0.0:
			out.append(r)
	for c in n.get_children():
		_collect_shapes(c, out)


func _world_rect(cs: CollisionShape2D) -> Rect2:
	var l: Rect2 = cs.shape.get_rect()
	var t: Transform2D = cs.global_transform
	var r := Rect2(t * l.position, Vector2.ZERO)
	r = r.expand(t * Vector2(l.end.x, l.position.y))
	r = r.expand(t * l.end)
	r = r.expand(t * Vector2(l.position.x, l.end.y))
	return r


# =====================================================================
# 判定与切换
# =====================================================================

func _pick_zone() -> int:
	if _cur >= 0 and _contains(_cur, _player.global_position):
		return _cur
	var best := -1
	var best_bonus := -2147483647
	for i in _zones.size():
		if i == _cur:
			continue
		if _contains(i, _player.global_position):
			if _zones[i].bonus > best_bonus:
				best_bonus = _zones[i].bonus
				best = i
	# 主角不在任何分区里（走在缝隙上）-> 保持原来的
	return best if best != -1 else (_cur if _cur >= 0 else 0)


func _contains(idx: int, p: Vector2) -> bool:
	for r in _zones[idx].rects:
		if r.has_point(p):
			return true
	return false


## 只改 priority，切换动画由插件自己的 tween 负责
func _activate(idx: int) -> void:
	_zones[idx].pcam.set_priority(_max_priority + _zones[idx].bonus)
	for i in _zones.size():
		if i == idx:
			continue
		if _zones[i].pcam == null or not is_instance_valid(_zones[i].pcam):
			continue
		_zones[i].pcam.set_priority(_zones[i].base_priority)


class Zone:
	var pcam: PhantomCamera2D
	var rects: Array[Rect2] = []
	var base_priority: int = 0
	var bonus: int = 0
