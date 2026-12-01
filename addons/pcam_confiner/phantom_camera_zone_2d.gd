class_name PhantomCameraZone2D
extends Node2D
## =====================================================================
## 一个「相机分区」：一台 PhantomCamera2D + 属于它的区域
##
## 【用法】把它挂成 PhantomCameraZoneSwitcher2D（场景根节点）的【子节点】，
## 每台相机挂一个：
##
##   SceneRoot (PhantomCameraZoneSwitcher2D)
##   ├── ZoneLeft   (PhantomCameraZone2D)  pcam = LeftPcam   region = LeftArea
##   ├── ZoneMiddle (PhantomCameraZone2D)  pcam = MiddlePcam region = MiddleArea
##   └── ZoneRight  (PhantomCameraZone2D)  pcam = RightPcam  region = RightArea
##
## 主角走进哪个分区的区域，切换器就把那台相机的 priority 提到最高，剩下的
## （谁激活、补间多久）全部由插件自己的机制完成。
##
## 每台相机的【画面限制范围】由挂在它下面的 PhantomCameraConfiner2D 各自负责，
## 两者分工：本节点回答"该用哪台相机"，Confiner 回答"这台相机能拍到哪"。
## =====================================================================

@export_group("分区")
## 这个分区对应的 PhantomCamera2D。路径相对于本节点（写 "../XxxPcam" 最方便）。
## 检视器只能选到 PhantomCamera2D，选错类型编辑器会直接拦下。
@export_node_path("PhantomCamera2D") var pcam_path: NodePath
## 该相机生效的区域（Area2D，下面可挂多个 CollisionShape2D 拼复合形状）。
## 每个路径只能是 Area2D 或 CollisionShape2D；留空 = 自动收集场景根下的所有
## Area2D（只有单分区时才建议这么用）。
@export_node_path("Area2D", "CollisionShape2D") var region_paths: Array[NodePath] = []
## 该分区被激活时，除 priority 之外额外叠加的值。
## 多个分区同时覆盖主角时用它决定谁优先（值大的赢）
@export var priority_bonus: int = 0
