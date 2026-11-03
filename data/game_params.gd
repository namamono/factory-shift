class_name GameParams
extends Resource
## ゲーム全体の調整パラメータ。設計書「パラメータ初期値」をそのまま @export にしたもの。
##
## 単位について: 長さは全て「半径」で統一する。
## 設計書の「素材の直径 100」「穴の直径 60〜80」は、内部では半径 50 / 30〜40 として扱う。
## 公差・削り量・溶接量も同じ半径単位。比率は実測しながら調整する。
##
## 調整の順序(設計書より):
##   1. 刃の慣性(blade_stiffness / blade_damping) … 前工程の誤差幅が決まる
##   2. 公差 3 段階(tolerances) … 1 の誤差幅に対して「入る/ぎりぎり/入らない」に合わせる
##   3. 後工程の操作速度(cut_step / key_repeat_*)
##   4. 得点(scores)

@export_group("Time")
## 制限時間(秒)。前工程と後工程で共有する
@export var time_limit_sec: float = 180.0
## パスしたときの時間ロック(秒)
@export var pass_lock_sec: float = 3.0
## 検品で不合格を確定したときの時間ロック(秒)
@export var fail_lock_sec: float = 5.0

@export_group("Part")
## 棒を長さ方向に分割する区間数 N。難度つまみにもなる(数字キー 1〜0 に対応するので最大 10)
@export_range(1, 10) var section_count: int = 10
## 素材の初期半径(全区間一律)
@export var material_radius: float = 50.0
## 穴の半径の下限。部品ごとにシードから決まる
@export var hole_radius_min: float = 30.0
## 穴の半径の上限
@export var hole_radius_max: float = 40.0
## 穴の半径の刻み(0.5 なら 30.0, 30.5, 31.0 …)
@export var hole_radius_step: float = 0.5
## 公差(緩い / 中 / 厳しい)。穴の半径からこの値だけ細くても合格
@export var tolerances: PackedFloat32Array = PackedFloat32Array([6.0, 3.0, 1.0])
## 得点(緩い / 中 / 厳しい)
@export var scores: PackedInt32Array = PackedInt32Array([100, 250, 600])
## 袋方式の 1 袋あたりの個数(緩い / 中 / 厳しい)
@export var bag_counts: PackedInt32Array = PackedInt32Array([2, 2, 1])

@export_group("Back stage")
## 後工程の数字キー 1 打あたりの削り量
@export var cut_step: float = 0.5
## Shift + 数字キー 1 打あたりの肉盛り溶接の量(対象区間)
@export var weld_amount: float = 8.0
## 溶接時に隣の区間へ広がる量(熱の広がり)
@export var weld_spread: float = 2.0
## キーリピートが始まるまでの遅延(秒)
@export var key_repeat_delay: float = 0.25
## キーリピートの間隔(秒)
@export var key_repeat_interval: float = 0.06

@export_group("Blade")
## 刃がマウスに追従するばねの強さ。大きいほど機敏
@export var blade_stiffness: float = 60.0
## 刃の減衰。小さいほど行き過ぎる(=前工程の「粗さ」が増える)
@export var blade_damping: float = 6.0
## 物理更新の最大刻み(秒)。フレームが長くても安定させるための内部値
@export var blade_max_substep: float = 1.0 / 120.0


## 公差クラス(0=緩い, 1=中, 2=厳しい)から公差を返す
func tolerance_of(tol_class: int) -> float:
	return tolerances[clampi(tol_class, 0, tolerances.size() - 1)]


## 公差クラスから得点を返す
func score_of(tol_class: int) -> int:
	return scores[clampi(tol_class, 0, scores.size() - 1)]
