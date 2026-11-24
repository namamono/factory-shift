class_name Part
extends RefCounted
## 棒(部品)のモデル。長さ方向を sample_count 個のサンプルに分け、サンプルごとに半径を持つ。
## サンプルを十分細かくすることで無段階の輪郭として扱う。
## 表示やノードに依存しない純粋なデータ。前工程・後工程・検品で共通に使う。
##
## 目標の形(ゲージ)もサンプルごとに持つ(target)。円筒のほかテーパー・なだらかな段・波・膨らみがある。
## 垂直な段は無い(刃に幅があるので、段差 > 公差の段は入らない)。
## 検品は「ゲージ(型)に当てる」: 型に入らなければ太すぎ、型との隙間が公差を超えればガタつく。
##
## 座標: x は棒の長さ方向(0 〜 bar_length)。サンプル i の中心は index_to_x(i)。
## 単位は半径(太さ)と長さ(x)の 2 種類。GameParams を参照。
##
## 合否判定は設計書どおり両側に公差を持つ(サンプルごとに目標と比べる):
##   - 全サンプルの半径 <= 目標          (1 か所でも太いと入らない)
##   - 全サンプルの半径 >= 目標 - 公差   (1 か所でも細すぎるとガタつく)

## 公差クラス
enum Tol { LOOSE = 0, MEDIUM = 1, TIGHT = 2 }

## 目標の形の種類(全て傾きに上限のある曲線)
enum Shape { CYLINDER = 0, TAPER = 1, SMOOTH_STEP = 2, WAVE = 3, BULGE = 4 }

## 浮動小数の比較に使う許容誤差
const EPS := 0.0001

## サンプルごとの半径
var radii := PackedFloat32Array()
## サンプルごとの目標半径(ゲージの形)
var target := PackedFloat32Array()
## 目標の形の種類(Shape)
var shape_kind: int = Shape.CYLINDER
## 棒の全長(長さ単位)
var bar_length: float
## 素材の初期半径(「一度は削った」判定に使う)
var initial_radius: float
## 公差クラス(Tol)
var tol_class: int
## 公差(半径単位)
var tolerance: float
## 目標の最大半径(ゲージの一番広い所)。表示や互換用。判定には target を使う
var hole_radius: float
## 合格したときの得点
var score: int
## 識別用の通し番号(在庫一覧などで使う)
var id: int


## p_target は float(全長で同じ目標 = 円筒)か、sample_count 個の PackedFloat32Array
func _init(params: GameParams, p_tol_class: int, p_target: Variant, p_id: int = 0) -> void:
	bar_length = params.bar_length
	initial_radius = params.material_radius
	tol_class = p_tol_class
	tolerance = params.tolerance_of(p_tol_class)
	score = params.score_of(p_tol_class)
	id = p_id
	radii.resize(params.sample_count)
	radii.fill(initial_radius)
	set_target(p_target)


## 目標の形を設定する。float なら円筒、配列ならサンプルごとの目標
func set_target(p_target: Variant) -> void:
	target.resize(radii.size())
	if p_target is PackedFloat32Array:
		var arr: PackedFloat32Array = p_target
		assert(arr.size() == radii.size(), "target のサイズは sample_count と同じにする")
		for i in radii.size():
			target[i] = arr[i]
	else:
		target.fill(float(p_target))
		shape_kind = Shape.CYLINDER
	hole_radius = 0.0
	for t in target:
		hole_radius = maxf(hole_radius, t)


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


## x の位置の目標半径(最寄りのサンプル)
func target_at(x: float) -> float:
	return target[x_to_index(x)]


## サンプル i の公差帯の下限(これより細いとガタつく)
func lower_limit(i: int) -> float:
	return target[i] - tolerance


## サンプル i を半径 r まで削る。今より太くはならない(削るだけで戻せない)。
## 実際に変化したら true
func cut_to(i: int, r: float) -> bool:
	if i < 0 or i >= radii.size():
		return false
	var t := maxf(r, 0.0)
	if t < radii[i] - EPS:
		radii[i] = t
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


## 全サンプルを目標の形ちょうどまで削る(テストや演出用)
func cut_to_target() -> void:
	for i in radii.size():
		cut_to(i, target[i])


## 後工程の削り 1 打(ゲージに沿って均す)。x ± half_width の窓の中で、目標から一番はみ出している量
## (半径 - 目標 の最大値)を amount だけ下げ、それより上にはみ出している所を全てその量に揃える。
## 目標との「差」で均すので、波や膨らみのような曲線の目標でもゲージの形に沿って仕上がる。
##
## 以前の「窓の中を一律に amount 下げる」方式は形が平行移動するだけで、でこぼこや溶接の山を
## 直せず、厳しい公差では微調整が不可能だった。この方式は何回か叩けば窓の中のはみ出しが必ず
## 揃うので、細すぎる所さえ無ければどんな形からでも帯に入れられる(公差 >= amount のとき)。
## 叩きすぎると帯の下に抜けて細すぎになるので、「どこで止めるか」が腕になる。
## 幅が狭くてサンプルに届かない場合も、最寄りの 1 サンプルは必ず削る
func cut_at(x: float, half_width: float, amount: float) -> bool:
	var rng := index_range(x - half_width, x + half_width)
	if rng.y < rng.x:
		var k := x_to_index(x)
		rng = Vector2i(k, k)
	# 窓の中で一番はみ出している量(負なら全体が目標より細い)
	var worst := -INF
	for i in range(rng.x, rng.y + 1):
		worst = maxf(worst, radii[i] - target[i])
	var level := worst - amount
	var changed := false
	for i in range(rng.x, rng.y + 1):
		if cut_to(i, target[i] + level):
			changed = true
	return changed


## [x0, x1] の範囲で、目標から一番はみ出している量(半径 - 目標 の最大値)。
## 正なら太すぎる所がある。表示(あと何打で入るか)やテストに使う
func max_excess(x0: float, x1: float) -> float:
	var rng := index_range(minf(x0, x1), maxf(x0, x1))
	if rng.y < rng.x:
		var k := x_to_index((x0 + x1) * 0.5)
		rng = Vector2i(k, k)
	var worst := -INF
	for i in range(rng.x, rng.y + 1):
		worst = maxf(worst, radii[i] - target[i])
	return worst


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


## 一度でも削られた長さの割合(0〜1)。前工程の進捗表示に使う
func cut_ratio() -> float:
	var count := 0
	for i in radii.size():
		if is_sample_cut(i):
			count += 1
	return float(count) / float(radii.size())


## 全長が一度は削られているか(前工程の完成ボタンの条件)
func is_all_cut() -> bool:
	for i in radii.size():
		if not is_sample_cut(i):
			return false
	return true


## サンプル i の状態。+1 = 太すぎ(赤), -1 = 細すぎ(青), 0 = 公差内
func sample_state(i: int) -> int:
	var r := radii[i]
	if r > target[i] + EPS:
		return 1
	if r < target[i] - tolerance - EPS:
		return -1
	return 0


## 最初に見つかった細すぎるサンプルの番号。無ければ -1(溶接が要るかの判定に使う)
func find_first_thin() -> int:
	for i in radii.size():
		if sample_state(i) == -1:
			return i
	return -1


## 全サンプルが公差内なら合格
func is_pass() -> bool:
	for i in radii.size():
		if sample_state(i) != 0:
			return false
	return true


## 形の種類の名前(翻訳キー UI_SHAPE_* に合わせた英語名)
func shape_name() -> String:
	match shape_kind:
		Shape.TAPER:
			return "taper"
		Shape.SMOOTH_STEP:
			return "smooth step"
		Shape.WAVE:
			return "wave"
		Shape.BULGE:
			return "bulge"
	return "cylinder"


## 目標の傾きの最大値(長さ 1 あたりの半径の変化の絶対値)。調整やテストの確認用
func max_target_slope() -> float:
	var s := sample_spacing()
	var worst := 0.0
	for i in range(1, target.size()):
		worst = maxf(worst, absf(target[i] - target[i - 1]) / s)
	return worst


## 複製(「やり直し」や表示用のコピーに使う)
func duplicate_part() -> Part:
	var p := Part.new(_dummy_params(), tol_class, target.duplicate(), id)
	p.shape_kind = shape_kind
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


## デバッグ表示用(全サンプルは多いので、10 等分した位置の半径と目標だけ出す)
func _to_string() -> String:
	var parts := PackedStringArray()
	for k in 10:
		var x := (float(k) + 0.5) * bar_length / 10.0
		parts.append("%.1f/%.1f" % [radius_at(x), target_at(x)])
	return "Part#%d %s tol=%d ±%.1f [r/target: %s]" % [id, shape_name(), tol_class, tolerance, ", ".join(parts)]
