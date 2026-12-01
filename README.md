# Phantom Camera Confiner 2D

给 [Phantom Camera 2D](https://github.com/ramokz/phantom-camera) 补上 Unity Cinemachine **Confiner2D** 的能力：
**一台相机的画面永远不越出「由多个碰撞体拼成的复合区域」，且全程平滑跟手 —— 没有跳切，也没有卡死。**

> Godot 4 · GDScript · MIT License

![复合区域示意](docs/images/architecture.svg)

相机跟着主角穿过全部区域（起点房 → 走廊 → L 形主厅 → 竖井），画面边缘始终不露出区域之外。

---

## 目录

- [它能做什么](#它能做什么)
- [为什么不用插件自带的 limit](#为什么不用插件自带的-limit)
- [安装](#安装)
- [用法一：单相机 + 复合区域](#用法一单相机--复合区域)
- [用法二：多相机 + 分区切换](#用法二多相机--分区切换)
- [参数说明](#参数说明)
- [工作原理](#工作原理)
- [运行示例工程](#运行示例工程)
- [常见问题](#常见问题)
- [兼容性](#兼容性)
- [目录结构](#目录结构)

---

## 它能做什么

| 能力 | 说明 |
|---|---|
| **复合区域** | 一个 `Area2D` 下挂任意多个 `CollisionShape2D`，拼出 L 形、十字、U 形、带走廊的房间群。相邻/重叠的区域会自动连通，不会在接缝处把相机卡住 |
| **画面不越界** | 精确几何计算（形态学腐蚀），不是采样近似。任何一帧画面都完整落在区域内 |
| **平滑跟手** | 二阶临界阻尼（Unity `SmoothDamp` 同款）跟随，稳态 1:1 贴合主角，速度连续无突变 |
| **尊重插件原生行为** | 只把 `follow_target` 指向内部代理，**不改** `follow_mode` / `follow_offset` / 死区 / `follow_damping` / `lookahead` / tween 等任何参数；这些参数还会被读取，自动换算成边界余量 |
| **多相机分区切换** | 主角走到哪个区域，就把那台相机的 `priority` 提到最高，切换补间完全交给插件 |
| **编辑器友好** | 所有节点路径都用 `@export_node_path` 做了类型过滤，选错类型选不到；运行时再兜一道类型校验，配置错了直接报明确错误 |

---

## 为什么不用插件自带的 limit

Phantom Camera 的 limit 只有 `left / top / right / bottom` 四个值，内部实现是 `update_limit_all_sides()`：
它对任何 `CollisionShape2D` 都只取 `get_rect()`，把多边形、复合体一律塌成一个轴对齐包围盒。

所以它**天生只能表达一个矩形**。想做 L 形房间、或者「主厅 + 竖井」这种连通结构，只能靠多台相机切换 ——
而多相机按 priority 硬切，正是画面跳切的根源。

本项目的做法是：接管 `follow_target`，自己维护一台相机的位置，把「复合区域」真正算出来。

---

## 安装

### 1. 先安装 Phantom Camera 2D

本仓库**不包含** Phantom Camera 插件本体，请先安装：

- 编辑器 `AssetLib` 搜索 **Phantom Camera**，或
- GitHub: <https://github.com/ramokz/phantom-camera>

安装后确认 `res://addons/phantom_camera/plugin.cfg` 存在。本项目在 **Phantom Camera 0.11.0.3 + Godot 4.7.1** 下开发和验证。

### 2. 拷贝脚本

把本仓库的 `addons/pcam_confiner/` 整个目录拷到你项目的 `addons/` 下。它只是三个脚本，**不需要在插件面板里启用**。

```
your_project/
└── addons/
    ├── phantom_camera/        ← 插件本体（自行安装）
    └── pcam_confiner/         ← 本项目
        ├── phantom_camera_confiner_2d.gd
        ├── phantom_camera_zone_2d.gd
        └── phantom_camera_zone_switcher_2d.gd
```

### 3. 要求

- 每台被限制的相机的 `follow_mode` 必须是 `Framed`（推荐）/ `Simple` / `Glued`，不能是 `None`。
- **不要**再给这些相机设置插件自带的 `limit_target`，两者会互相打架。
- 相机保持默认的 `follow_mode = Framed` 即可，死区大小随便调 —— 脚本会读取它并留出对应余量。

---

## 用法一：单相机 + 复合区域

场景结构：

```
RoomScene (Node2D)
├── Regions                         ← 区域放在固定不动的节点下
│   ├── RoomStartArea2D (Area2D)    ← CollisionShape2D 可以有多个
│   │   └── CollisionShape2D
│   ├── CorridorArea2D (Area2D)
│   │   └── CollisionShape2D
│   └── HallArea2D (Area2D)         ← 复合：两个 CollisionShape2D 拼成 L 形
│       ├── CollisionShape2D
│       └── CollisionShape2D
├── Player (CharacterBody2D)
├── MainCamera2D (Camera2D)         ← 场景里那台真实相机
│   └── PhantomCameraHost
└── MainPhantomCamera2D (PhantomCamera2D)
    └── Confiner2D (PhantomCameraConfiner2D)   ← 挂这里
```

步骤：

1. 用若干 `Area2D` + `CollisionShape2D` 圈出相机可拍摄的全部区域。**一个 Area2D 里放多个 CollisionShape2D 就是复合区域**。
2. 在 `PhantomCamera2D` 下新建一个 `Node2D`，挂上 `phantom_camera_confiner_2d.gd`。
3. 把 `region_paths` 填上那些 `Area2D`（留空 = 自动收集场景根下所有 `Area2D`）。
4. 完成。相机现在被限制在这些区域里了。

> 区域必须是**静止**的：别把 `Area2D` 挂到相机会移动的节点下面，否则区域跟着相机漂。

---

## 用法二：多相机 + 分区切换

每台相机各自带一个限制器，再在**场景根节点**挂一个切换器：

```
RoomScene (Node2D)  ← 挂 PhantomCameraZoneSwitcher2D（如果只有一个分区可省略）
├── ZoneA (PhantomCameraZone2D)     pcam_path = ../CamAPhantomCamera2D
│                                   region_paths = [../Regions/RoomAArea2D]
├── ZoneB (PhantomCameraZone2D)     pcam_path = ../CamBPhantomCamera2D
│                                   region_paths = [../Regions/RoomBArea2D]
├── Regions/
│   ├── RoomAArea2D (Area2D)
│   └── RoomBArea2D (Area2D)
├── CamAPhantomCamera2D (PhantomCamera2D)  priority = 0
│   └── Confiner2D (PhantomCameraConfiner2D)
├── CamBPhantomCamera2D (PhantomCamera2D)  priority = 0
│   └── Confiner2D (PhantomCameraConfiner2D)
└── Player
```

切换规则（刻意做得极简，避免抖动）：

- 主角**还在**当前分区里 → 不动（区域重叠时不会来回切）
- 主角**离开**当前分区 → 切到「包含主角、且 `priority_bonus` 最高」的分区
- 主角**不在任何分区**里（走在缝隙上）→ 保持当前分区

切换动作只有一件事：把那台相机的 `priority` 抬到 `所有分区原始 priority 最大值 + priority_boost`。
**谁激活、怎么补间、补间多久，全部由 Phantom Camera 自己决定**，脚本不碰画面。

---

## 参数说明

### PhantomCameraConfiner2D

| 参数 | 默认 | 说明 |
|---|---|---|
| `pcam_path` | 空 | 要限制的相机。留空 = 用父节点那台（正常用法就是挂在哪台相机下限制哪台） |
| `player_path` | 空 | 主角。留空 = `"Player"` 分组 / 场景内第一个 `CharacterBody2D` |
| `region_paths` | 空 | 区域节点，只能是 `Area2D` 或 `CollisionShape2D`。留空 = 场景根下所有 `Area2D` |
| `follow_offset` | `(0, -80)` | **本脚本**期望的画面中心相对主角的偏移，与相机的 `follow_offset` 相互独立 |
| `smooth_time` | `0.25` | 跟随平滑时间（秒）。越小越跟手，`0.15` 很跟手，`0.3` 偏电影感 |
| `shrink` | `(0, 0)` | 允许画面越出区域边界的像素。走廊比画面还窄时调大它可保持连通 |
| `extra_margin` | `(0, 0)` | 额外安全边距，给相机 noise（震动）等留余量 |
| `respect_dead_zone` | `true` | 把 Framed 死区换算成边界余量（相机中心最多偏 ±半画面×死区比例） |
| `respect_lookahead` | `true` | 把 lookahead 位移上限 `lookahead_max_value × lookahead_time` 计入余量 |
| `debug_log` | `false` | 打印区域矩形、合法域（含连通块数量） |

### PhantomCameraZoneSwitcher2D

| 参数 | 默认 | 说明 |
|---|---|---|
| `zone_paths` | 空 | 分区列表，只能是 `PhantomCameraZone2D`。留空 = 自动收集本节点下的所有分区 |
| `player_path` | 空 | 主角 |
| `priority_boost` | `20` | 激活相机在「所有分区原始 priority 最大值」之上叠加的值，保证它一定是最高 |
| `debug_log` | `false` | 打印切换过程 |

### PhantomCameraZone2D

| 参数 | 默认 | 说明 |
|---|---|---|
| `pcam_path` | 空 | 这个分区对应哪台相机（相对本节点，写 `../CamAPhantomCamera2D` 最方便） |
| `region_paths` | 空 | 这个分区的区域（`Area2D` / `CollisionShape2D`） |
| `priority_bonus` | `0` | 多个分区同时覆盖主角时，数值大的赢 |

---

## 工作原理

一句话：**把「画面完整落在区域内」翻译成一个几何约束，然后每帧求最近合法点，再用二阶弹簧平滑过去。**

记 `V` = 半画面尺寸（视口 / zoom），`U` = 所有区域矩形的**并集**，`M` = 死区/前瞻/额外余量。
那么「相机中心 `c` 合法」等价于：

```
c ∈ U ⊖ (V ⊕ M)        （⊖ 是形态学腐蚀，⊕ 是膨胀）
```

因为 `V ⊕ M` 仍是轴对齐矩形，腐蚀可以分离成两次一维运算：先沿 x、再沿 y。
实现上是「按边界切条带 → 带内合并区间 → 两端内缩」——**合并区间这一步是关键**：
相邻的两个房间如果不先合并，各自内缩会在接缝处留下约一个画面宽的缝，相机就被锁死在单间里。

得到合法域 `G` 之后：

1. **目标** = 期望位置在 `G` 上的最近点。最近点映射是 1-Lipschitz 的，输入连续则输出连续。
2. **位置**用临界阻尼弹簧跟随（而不是一阶 lerp）。凹角处目标仍会有小阶跃，一阶 lerp 会把它变成速度突变，二阶系统的速度是连续的。
3. **速度**每帧由真实位移反推 —— 贴边被夹住时自然归零，不会积累"幽灵动量"然后突然窜出。
4. 每帧末尾再投影一次，保证**任何一帧**都不越界。

更详细的推导见 [docs/algorithm.md](docs/algorithm.md)。

---

## 运行示例工程

```bash
git clone https://github.com/YukinoWD/godot-phantom-camera-confiner.git
```

然后把 Phantom Camera 插件装到工程根的 `addons/phantom_camera/`（见[安装](#安装)），用 Godot 打开工程根目录，按 **F5**。

| 场景 | 内容 |
|---|---|
| `demo/confiner_free_move_2d.tscn` | 单相机 + 4 个区域（起点房 / 窄走廊 / L 形主厅 / 竖井）。走一圈，画面全程不越出彩色区域 |
| `demo/confiner_zone_switch_2d.tscn` | 两台相机（zoom 1.5 / 2.5）+ 两个分区。走进右侧橙色区，相机自动切到 B 区那台，补间由插件完成 |

操作：`WASD` / 方向键移动，`Shift` 加速。主角是**无碰撞**的调试用控制器，所以能走进任何窄缝。

> 两个 demo 都是纯几何验证场景：主角不参与物理，出现的任何滞后都确定来自相机。

---

## 常见问题

### 相机卡住不动，然后突然瞬移几千像素？

看 `debug_log` 的「连通块」数量。**如果 > 1，说明可行域被撕成了多块** ——
走廊或两块区域的接缝比画面还窄，腐蚀之后中间根本没有合法点，相机**在几何上就不可能**不露白地走过去。
这不是算法 bug。解决办法：把接缝加宽 / 调大 `shrink` / 降低相机 zoom。

日志里会直接给警告：

```
[Confiner2D] 相机 X 的可行域在当前画面尺寸下断成了 2 块：走廊或两块区域的接缝比画面还窄……
```

### 贴边时画面偶尔露白？

- 相机开了 `lookahead` 但没设上限 → 位移无界，固定余量兜不住。打开 `lookahead_max`，或手动加 `extra_margin`。
- 相机挂了 noise emitter（落地震动）→ 用 `extra_margin` 留出振幅。

### 相机明显滞后于主角？

- 把相机的 `follow_damping` **关掉**：本脚本的 `smooth_time` 已经负责平滑，两层叠加会明显迟滞。
- 或把 `smooth_time` 调小到 `0.05 ~ 0.1`。

### 切换相机时画面跳了一下？

那是 Phantom Camera 自己的 tween，检查两点：

- 两台相机的 `tween_resource.duration` 是否为 0（0 = 硬切）。
- 两台相机 `zoom` 差异很大时，切换必然伴随缩放，属正常表现。

### 编辑器里为什么选不到某些节点？

`pcam_path` / `region_paths` / `zone_paths` 都做了类型过滤，**选不到就是类型不对**：

- 相机槽只能选 `PhantomCamera2D`
- 区域槽只能选 `Area2D` 或 `CollisionShape2D`
- 分区槽只能选 `PhantomCameraZone2D`

运行时也会校验并报错，不会静默失败。

### 本工程里 `.tscn` 的 uid 会不会冲突？

不会 —— 除非你把本仓库和它来源的项目同时挂进同一个 Godot 工程。真遇到再说：删掉场景里的 `uid="..."`，只用 `path` 即可。

---

## 兼容性

| 项 | 版本 |
|---|---|
| Godot | 4.1+（用到 `@export_node_path`），实测 **4.7.1** |
| Phantom Camera | 0.11.x，实测 **0.11.0.3** |
| 渲染器 | 无要求（纯 2D 逻辑） |
| 语言 | GDScript（不依赖 C#） |

---

## 目录结构

```
.
├── addons/pcam_confiner/
│   ├── phantom_camera_confiner_2d.gd        # 复合区域限制器（挂相机下）
│   ├── phantom_camera_zone_2d.gd            # 分区数据节点（挂 switcher 下）
│   └── phantom_camera_zone_switcher_2d.gd   # 分区切换器（挂场景根）
├── demo/
│   ├── confiner_free_move_2d.tscn           # 单相机复合区域演示
│   ├── confiner_zone_switch_2d.tscn         # 多相机分区切换演示
│   ├── free_move_player_2d.gd               # 无碰撞的四向移动控制器
│   └── world_grid_2d.gd                     # 网格背景，便于肉眼判断跟手
├── docs/
│   └── algorithm.md                         # 算法与推导
├── project.godot
└── LICENSE
```

---

## 许可

[MIT](LICENSE)。欢迎 issue / PR。

Phantom Camera 2D 由 [Marcus Skov (ramokz)](https://github.com/ramokz/phantom-camera) 开发，同样以 MIT 许可发布；本仓库不包含其源码。
