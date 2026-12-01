# Changelog

遵循 [语义化版本](https://semver.org/lang/zh-CN/)。

## [1.0.0] - 2026-12-01

首个公开版本。

### 新增

- `PhantomCameraConfiner2D`：复合区域限制器。挂在 `PhantomCamera2D` 下即可，支持
  一个 `Area2D` 下多个 `CollisionShape2D` 组成的复合区域、相邻/重叠区域自动连通、
  精确可分离形态学腐蚀、最近点投影、临界阻尼跟随、死区/前瞻余量换算、可行域连通块诊断。
- `PhantomCameraZoneSwitcher2D`：分区切换器。挂场景根节点，按主角所在区域调整相机 `priority`，
  补间完全交给 Phantom Camera。
- `PhantomCameraZone2D`：分区数据节点（相机 + 区域 + `priority_bonus`）。
- 两个可运行示例场景：单相机复合区域、双相机分区切换。
- 所有节点路径导出项使用 `@export_node_path` 做编辑器类型过滤，并附带运行时类型校验。
- 文档：`README.md` / `README.en.md` / `docs/algorithm.md`。

### 设计取舍

- 不修改 Phantom Camera 的任何参数，仅接管 `follow_target`。死区、前瞻、damping、tween、
  limit 全部保持场景里的原始配置。
- 分区切换只改 `priority`，不做预放宽、不做零跳变处理 —— 切换观感由插件自己的 tween 决定。
