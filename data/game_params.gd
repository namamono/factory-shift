class_name GameParams
extends Resource
## ゲーム全体の調整パラメータ。設計書「パラメータ初期値」をそのまま @export にしたもの。
##
## 単位について:
##   - 半径(太さ)は全て「半径」で統一する。設計書の「素材の直径 100」「穴の直径 60〜80」は、
##     内部では半径 50 / 30〜40 として扱う。公差・削り量・溶接量も同じ半径単位。
##   - 長さ方向は bar_length を全長とする独自単位(既定 100)。棒は sample_count 個のサンプルに
##     分けて半径を持つ(無段階の近似)。刃や工具の幅もこの長さ単位。
##
## 調整の順序(設計書より):
##   1. 刃の慣性(blade_stiffness / blade_damping) … 前工程の誤差幅が決まる
##   2. 公差 3 段階(tolerances) … 1 の誤差幅に対して「入る/ぎりぎり/入らない」に合わせる
##   3. 後工程の操作速度(cursor_speed / cut_step / key_repeat_*)
##   4. 得点(scores)

@export_group("Time")
## 制限時間(秒)。前工程と後工程で共有する
@export var time_limit_sec: float = 180.0
## パスしたときの時間ロック(秒)
@export var pass_lock_sec: float = 3.0
## 検品で不合格を確定したときの時間ロック(秒)
@export var fail_lock_sec: float = 5.0
## 後工程で部品を破棄したときの時間ロック(秒)
@export var scrap_lock_sec: float = 5.0
## 前工程で、残り時間がこの秒数を切ったら SHIFT CHANGE ボタンを点滅させる(切り替え忘れの防止)
@export var shift_warn_sec: float = 60.0

@export_group("Part")
## 棒の全長(長さ単位)。刃や工具の幅、カーソル速度はこの単位で指定する
@export var bar_length: float = 100.0
## 棒を長さ方向に分けるサンプル数。多いほど滑らか(描画と判定のコストは線形に増える)
@export_range(10, 1000) var sample_count: int = 200
## 素材の初期半径(全長で一律)
@export var material_radius: float = 50.0
## 目標半径(ゲージの半径)の下限。部品ごとにシードから決まる
@export var hole_radius_min: float = 30.0
## 目標半径の上限
@export var hole_radius_max: float = 40.0
## 目標半径の刻み(0.5 なら 30.0, 30.5, 31.0 …)
@export var hole_radius_step: float = 0.5

@export_subgroup("Target shape")
## 形の出やすさ(円筒 / テーパー / なだらかな段 / 波 / 膨らみ・くびれ)。0 にするとその形は出ない。
## 垂直な段は無い: 刃に幅があるので段差 > 公差の段は腕に関係なく入らない(理不尽になる)
@export var shape_weights: PackedInt32Array = PackedInt32Array([1, 1, 1, 1, 1])
## 目標の傾き(長さ 1 あたりの半径の変化)の上限。全ての形はこれを超えない。
## 平らな刃で斜面をなぞると「刃の半幅 × 傾き」だけ低く仕上がるので、
## blade_half_width × この値 が最も厳しい公差より小さければ、狭い刃で丁寧になぞれば必ず入る
@export var max_target_slope: float = 0.4
## テーパー・なだらかな段・膨らみの高さ(半径の差)の下限
@export var feature_height_min: float = 2.0
## 同 上限
@export var feature_height_max: float = 6.0
## なだらかな段の遷移の長さの下限。傾きの上限を守るため、高さに応じて自動で伸びる
@export var smooth_step_transition_min: float = 20.0
## なだらかな段の遷移の長さの上限
@export var smooth_step_transition_max: float = 30.0
## 波の振幅(半径)の下限
@export var wave_amplitude_min: float = 1.0
## 波の振幅の上限。傾きの上限を守るため、周期数に応じて自動で縮む
@export var wave_amplitude_max: float = 3.0
## 波の周期数(全長あたり)の下限
@export var wave_periods_min: float = 1.0
## 波の周期数の上限
@export var wave_periods_max: float = 2.0
## 膨らみ・くびれの半幅の下限。傾きの上限を守るため、高さに応じて自動で広がる
@export var bulge_half_width_min: float = 15.0
## 膨らみ・くびれの半幅の上限
@export var bulge_half_width_max: float = 30.0
## 公差(緩い / 中 / 厳しい)。穴の半径からこの値だけ細くても合格
@export var tolerances: PackedFloat32Array = PackedFloat32Array([4.0, 3.5, 3.0])
## 得点(緩い / 中 / 厳しい)
@export var scores: PackedInt32Array = PackedInt32Array([100, 250, 600])
## 袋方式の 1 袋あたりの個数(緩い / 中 / 厳しい)
@export var bag_counts: PackedInt32Array = PackedInt32Array([2, 2, 1])

@export_group("Blade (front stage)")
## 刃がマウスに追従するばねの強さ。大きいほど機敏
@export var blade_stiffness: float = 60.0
## 刃の減衰。小さいほど行き過ぎる(=前工程の「粗さ」が増える)
@export var blade_damping: float = 6.0
## 刃の半幅の初期値(長さ単位)。刃が当たる範囲 = 刃の位置 ± この値。
## 0 だと掃引の隙間ができて「全長を削った」判定に届かないので、サンプル間隔より大きくする
@export var blade_half_width: float = 1.5
## 刃の半幅の下限(マウスホイールで狭めたときの限界)
@export var blade_half_width_min: float = 0.5
## 刃の半幅の上限(ホイールで広げたときの限界)。広い刃は速いが、慣性の行き過ぎがそのまま広く出る
@export var blade_half_width_max: float = 8.0
## ホイール 1 目盛りで変わる半幅の量
@export var blade_width_wheel_step: float = 0.5
## 物理更新の最大刻み(秒)。フレームが長くても安定させるための内部値
@export var blade_max_substep: float = 1.0 / 120.0

@export_group("Tool (back stage)")
## カーソル移動の速さ(長さ単位 / 秒)。キーを押し続けたときの速度
@export var cursor_speed: float = 40.0
## キーを 1 回押したときに動く量(長さ単位)。短く押して微調整するため
@export var cursor_tap_step: float = 1.0
## 削り工具の半幅(長さ単位)。カーソル ± この範囲を平らに削る
@export var cut_half_width: float = 2.5
## 削り工具 1 打あたりの削り量
@export var cut_step: float = 0.5
## 溶接の半幅(長さ単位)。中心から離れるほど盛り量が減り、この距離で 0 になる(熱の広がり)
@export var weld_half_width: float = 6.0
## 溶接 1 打の中心での盛り量。公差の最大帯幅(6)より大きくして、溶接後に必ず削り直しが要るようにする
@export var weld_amount: float = 8.0
## キーリピート(カーソル移動の連続移動、工具の連打)が始まるまでの遅延(秒)
@export var key_repeat_delay: float = 0.25
## 工具の連打の間隔(秒)
@export var key_repeat_interval: float = 0.06


## 公差クラス(0=緩い, 1=中, 2=厳しい)から公差を返す
func tolerance_of(tol_class: int) -> float:
	return tolerances[clampi(tol_class, 0, tolerances.size() - 1)]


## 公差クラスから得点を返す
func score_of(tol_class: int) -> int:
	return scores[clampi(tol_class, 0, scores.size() - 1)]
