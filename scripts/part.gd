class_name Part
extends RefCounted
## 棒(部品)のモデル。長さ方向に N 区間に分け、区間ごとに半径を持つ。
## 表示やノードに依存しない純粋なデータ。前工程・後工程・検品で共通に使う。
##
## 単位は全て「半径」。合否判定は設計書どおり両側に公差を持つ:
##   - 全区間の半径 <= 穴の半径          (1 区間でも太いと入らない)
##   - 全区間の半径 >= 穴の半径 - 公差   (1 区間でも細すぎるとガタつく)

## 公差クラス
enum Tol { LOOSE = 0, MEDIUM = 1, TIGHT = 2 }

## 浮動小数の比較に使う許容誤差
const EPS := 0.0001

## 区間ごとの半径
var radii := PackedFloat32Array()
## 素材の初期半径(「一度は削った」判定に使う)
var initial_radius: float
## 公差クラス(Tol)
var tol_class: int
## 公差(半径単位)
var tolerance: float
## 穴の半径
var hole_radius: float
## 合格したときの得点
var score: int
## 識別用の通し番号(在庫一覧などで使う)
var id: int


func _init(params: GameParams, p_tol_class: int, p_hole_radius: float, p_id: int = 0) -> void:
	initial_radius = params.material_radius
	tol_class = p_tol_class
	tolerance = params.tolerance_of(p_tol_class)
	hole_radius = p_hole_radius
	score = params.score_of(p_tol_class)
	id = p_id
	radii.resize(params.section_count)
	radii.fill(initial_radius)


## 区間数
func section_count() -> int:
	return radii.size()


## 区間 i を半径 r まで削る。今より太くはならない(削るだけで戻せない)。
## 実際に変化したら true
func cut_to(i: int, r: float) -> bool:
	if i < 0 or i >= radii.size():
		return false
	var target := maxf(r, 0.0)
	if target < radii[i] - EPS:
		radii[i] = target
		return true
	return false


## 区間 i を amount だけ削る(後工程の 1 打)
func cut_step(i: int, amount: float) -> bool:
	if i < 0 or i >= radii.size():
		return false
	return cut_to(i, radii[i] - amount)


## 区間 i に肉盛り溶接する。隣の区間にも spread だけ広がる(熱の広がり)。
## 端の区間では存在しない側の広がりは捨てる
func weld(i: int, amount: float, spread: float) -> void:
	if i < 0 or i >= radii.size():
		return
	radii[i] += amount
	if i - 1 >= 0:
		radii[i - 1] += spread
	if i + 1 < radii.size():
		radii[i + 1] += spread


## 区間 i が素材から一度でも削られているか
func is_section_cut(i: int) -> bool:
	return radii[i] < initial_radius - EPS


## 全区間が一度は削られているか(前工程の完成ボタンの条件)
func is_all_sections_cut() -> bool:
	for i in radii.size():
		if not is_section_cut(i):
			return false
	return true


## 区間 i の状態。+1 = 太すぎ(赤), -1 = 細すぎ(青), 0 = 公差内
func section_state(i: int) -> int:
	var r := radii[i]
	if r > hole_radius + EPS:
		return 1
	if r < hole_radius - tolerance - EPS:
		return -1
	return 0


## 全区間が公差内なら合格
func is_pass() -> bool:
	for i in radii.size():
		if section_state(i) != 0:
			return false
	return true


## 公差帯の下限(これより細いとガタつく)
func lower_limit() -> float:
	return hole_radius - tolerance


## 複製(「やり直し」や表示用のコピーに使う)
func duplicate_part() -> Part:
	var p := Part.new(_dummy_params(), tol_class, hole_radius, id)
	p.initial_radius = initial_radius
	p.tolerance = tolerance
	p.score = score
	p.radii = radii.duplicate()
	return p


## duplicate_part 用。_init が GameParams を要求するので、同じ値を持つ一時リソースを作る
func _dummy_params() -> GameParams:
	var params := GameParams.new()
	params.material_radius = initial_radius
	params.section_count = radii.size()
	params.tolerances = PackedFloat32Array([tolerance, tolerance, tolerance])
	params.scores = PackedInt32Array([score, score, score])
	return params


## デバッグ表示用
func _to_string() -> String:
	var parts := PackedStringArray()
	for r in radii:
		parts.append("%.1f" % r)
	return "Part#%d tol=%d hole=%.1f±%.1f [%s]" % [id, tol_class, hole_radius, tolerance, ", ".join(parts)]
