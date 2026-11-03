class_name Part
extends RefCounted
## 棒(部品)のモデル。長さ方向を sample_count 個のサンプルに分け、サンプルごとに半径を持つ。
## サンプルを十分細かくすることで無段階の輪郭として扱う。
## 表示やノードに依存しない純粋なデータ。前工程・後工程・検品で共通に使う。
##
## 座標: x は棒の長さ方向(0 〜 bar_length)。サンプル i の中心は index_to_x(i)。
## 単位は半径(太さ)と長さ(x)の 2 種類。GameParams を参照。
##
## 合否判定は設計書どおり両側に公差を持つ:
##   - 全サンプルの半径 <= 穴の半径          (1 か所でも太いと入らない)
##   - 全サンプルの半径 >= 穴の半径 - 公差   (1 か所でも細すぎるとガタつく)

## 公差クラス
enum Tol { LOOSE = 0, MEDIUM = 1, TIGHT = 2 }

## 浮動小数の比較に使う許容誤差
const EPS := 0.0001

## サンプルごとの半径
var radii := PackedFloat32Array()
## 棒の全長(長さ単位)
var bar_length: float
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
	bar_length = params.bar_length
	initial_radius = params.material_radius
	tol_class = p_tol_class
	tolerance = params.tolerance_of(p_tol_class)
	hole_radius = p_hole_radius
	score = params.score_of(p_tol_class)
	id = p_id
	radii.resize(params.sample_count)
	radii.fill(initial_radius)


## サンプル数
func sample_count() -> int:
	return radii.size()


## サンプル 1 つぶんの長さ
func sample_spacing() -> float:
	return bar_length / float(radii.size())


## サンプル i の中心の x
func index_to_x(i: int) -> float:
	return (float(i) + 0.5) * sample_spacing()


## x に最も近いサンプルの番号(範囲外は端に丸める)
func x_to_index(x: float) -> int:
	return clampi(int(floorf(x / sample_spacing())), 0, radii.size() - 1)


## 中心が [x0, x1] に入るサンプルの範囲(両端含む)。該当なしなら y < x になる
func index_range(x0: float, x1: float) -> Vector2i:
	var s := sample_spacing()
	var lo := maxi(int(ceilf(x0 / s - 0.5)), 0)
	var hi := mini(int(floorf(x1 / s - 0.5)), radii.size() - 1)
	return Vector2i(lo, hi)


## x の位置の半径(最寄りのサンプル)
func radius_at(x: float) -> float:
	return radii[x_to_index(x)]


## サンプル i を半径 r まで削る。今より太くはならない(削るだけで戻せない)。
## 実際に変化したら true
func cut_to(i: int, r: float) -> bool:
	if i < 0 or i >= radii.size():
		return false
	var target := maxf(r, 0.0)
	if target < radii[i] - EPS:
		radii[i] = target
		return true
	return false


## [x0, x1] の範囲のサンプルを半径 r まで削る。1 つでも変化したら true
func cut_range(x0: float, x1: float, r: float) -> bool:
	var rng := index_range(minf(x0, x1), maxf(x0, x1))
	var changed := false
	for i in range(rng.x, rng.y + 1):
		if cut_to(i, r):
			changed = true
	return changed


## 後工程の削り 1 打。x ± half_width のサンプルを amount だけ平らに削る。
## 幅が狭くてサンプルに届かない場合も、最寄りの 1 サンプルは必ず削る
func cut_at(x: float, half_width: float, amount: float) -> bool:
	var rng := index_range(x - half_width, x + half_width)
	if rng.y < rng.x:
		var k := x_to_index(x)
		rng = Vector2i(k, k)
	var changed := false
	for i in range(rng.x, rng.y + 1):
		if cut_to(i, radii[i] - amount):
			changed = true
	return changed


## 後工程の肉盛り溶接 1 打。中心で amount、|dx| = half_width で 0 になる山なりに盛る(熱の広がり)。
## 棒の端からはみ出す分は捨てる
func weld_at(x: float, half_width: float, amount: float) -> void:
	if half_width <= 0.0:
		radii[x_to_index(x)] += amount
		return
	var rng := index_range(x - half_width, x + half_width)
	for i in range(rng.x, rng.y + 1):
		var d := absf(index_to_x(i) - x) / half_width
		var w := 0.5 * (1.0 + cos(PI * minf(d, 1.0)))
		radii[i] += amount * w


## サンプル i が素材から一度でも削られているか
func is_sample_cut(i: int) -> bool:
	return radii[i] < initial_radius - EPS


## 全長が一度は削られているか(前工程の完成ボタンの条件)
func is_all_cut() -> bool:
	for i in radii.size():
		if not is_sample_cut(i):
			return false
	return true


## サンプル i の状態。+1 = 太すぎ(赤), -1 = 細すぎ(青), 0 = 公差内
func sample_state(i: int) -> int:
	var r := radii[i]
	if r > hole_radius + EPS:
		return 1
	if r < hole_radius - tolerance - EPS:
		return -1
	return 0


## 全サンプルが公差内なら合格
func is_pass() -> bool:
	for i in radii.size():
		if sample_state(i) != 0:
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
	params.bar_length = bar_length
	params.material_radius = initial_radius
	params.sample_count = radii.size()
	params.tolerances = PackedFloat32Array([tolerance, tolerance, tolerance])
	params.scores = PackedInt32Array([score, score, score])
	return params


## デバッグ表示用(全サンプルは多いので、10 等分した位置の半径だけ出す)
func _to_string() -> String:
	var parts := PackedStringArray()
	for k in 10:
		parts.append("%.1f" % radius_at((float(k) + 0.5) * bar_length / 10.0))
	return "Part#%d tol=%d hole=%.1f±%.1f [%s]" % [id, tol_class, hole_radius, tolerance, ", ".join(parts)]
