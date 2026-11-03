class_name PartGenerator
extends RefCounted
## 素材の供給。シード付き乱数で、袋方式(緩 2・中 2・厳 1 をシャッフルして使い切る)で
## 公差クラスを決め、目標の形(円筒 / テーパー / なだらかな段 / 波 / 膨らみ・くびれ)と半径もシードから決める。
##
## 同じシードなら同じ順番で同じ部品が出る(友人とのスコア比較用)。
## Array.shuffle() はグローバル乱数を使ってしまうので、ここでは自前でシャッフルする。
##
## 形の制約:
##   - 目標半径は hole_radius_min 〜 hole_radius_max の中に収める
##   - 目標の傾きは max_target_slope を超えない(遷移長・振幅・半幅を自動で調整する)。
##     刃に幅があるので、傾きが急だと腕に関係なく公差帯を外れてしまうため
##   - 垂直な段は作らない

var params: GameParams
## 実際に使っているシード。結果画面に表示する
var seed_value: int
var _rng := RandomNumberGenerator.new()
var _bag: Array[int] = []
var _next_id := 0
## 「流れてくる前から見える」用に 1 個先読みして保持する
var _peeked: Part = null


## p_seed に負の値を渡すと毎回ランダムなシードになる
func _init(p_params: GameParams, p_seed: int = -1) -> void:
	params = p_params
	if p_seed < 0:
		var seeder := RandomNumberGenerator.new()
		seeder.randomize()
		p_seed = seeder.randi() & 0x7FFFFFFF
	seed_value = p_seed
	_rng.seed = seed_value


## 次に流れてくる部品を見る(まだ取り出さない)
func peek_next() -> Part:
	if _peeked == null:
		_peeked = _make_part()
	return _peeked


## 次の部品を取り出す
func take_next() -> Part:
	var p := peek_next()
	_peeked = null
	return p


## 袋が空なら補充してシャッフルする
func _refill_bag() -> void:
	_bag.clear()
	for tol_class in params.bag_counts.size():
		for n in params.bag_counts[tol_class]:
			_bag.append(tol_class)
	# Fisher-Yates。シード付き _rng を使う
	for i in range(_bag.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp := _bag[i]
		_bag[i] = _bag[j]
		_bag[j] = tmp


func _make_part() -> Part:
	if _bag.is_empty():
		_refill_bag()
	var tol_class: int = _bag.pop_back()
	var shape := _pick_shape()
	var target := build_target(shape)
	var part := Part.new(params, tol_class, target, _next_id)
	part.shape_kind = shape
	_next_id += 1
	return part


## shape_weights に従って形の種類を選ぶ。全部 0 なら円筒
func _pick_shape() -> int:
	var total := 0
	for w in params.shape_weights:
		total += maxi(w, 0)
	if total <= 0:
		return Part.Shape.CYLINDER
	var r := _rng.randi_range(1, total)
	for k in params.shape_weights.size():
		r -= maxi(params.shape_weights[k], 0)
		if r <= 0:
			return k
	return Part.Shape.CYLINDER


## 形の種類から、サンプルごとの目標半径の配列を作る
func build_target(shape: int) -> PackedFloat32Array:
	var n := params.sample_count
	var out := PackedFloat32Array()
	out.resize(n)
	var length: float = params.bar_length
	var spacing := length / float(n)
	var slope_cap: float = maxf(params.max_target_slope, 0.01)
	match shape:
		Part.Shape.TAPER:
			# 直線。傾き = 高さ / 全長 で、既定値なら 0.06 程度
			var levels := _make_levels(2)
			for i in n:
				var t := (float(i) + 0.5) / float(n)
				out[i] = lerpf(levels[0], levels[1], t)
		Part.Shape.SMOOTH_STEP:
			# S 字(smoothstep)で高さが変わる。最大傾きは 1.5 × 高さ / 遷移長
			var levels := _make_levels(2)
			var h := absf(levels[1] - levels[0])
			var trans := _rng.randf_range(params.smooth_step_transition_min, params.smooth_step_transition_max)
			trans = maxf(trans, 1.5 * h / slope_cap)
			# 両端に平らな部分を残す(端から 2 の余白)。形が読みやすく、端のサンプルが遷移にかからない
			var margin := 2.0
			trans = minf(trans, length - margin * 2.0)
			var center := _rng.randf_range(margin + trans * 0.5, length - margin - trans * 0.5)
			var start := center - trans * 0.5
			for i in n:
				var x := (float(i) + 0.5) * spacing
				var u := clampf((x - start) / trans, 0.0, 1.0)
				var s := u * u * (3.0 - 2.0 * u)
				out[i] = lerpf(levels[0], levels[1], s)
		Part.Shape.WAVE:
			# 正弦波。最大傾きは 2π × 振幅 × 周期数 / 全長
			var periods := _rng.randf_range(params.wave_periods_min, params.wave_periods_max)
			var amp := _rng.randf_range(params.wave_amplitude_min, params.wave_amplitude_max)
			amp = minf(amp, slope_cap * length / (TAU * periods))
			var base := _random_level_between(params.hole_radius_min + amp, params.hole_radius_max - amp)
			var phase := _rng.randf_range(0.0, TAU)
			for i in n:
				var x := (float(i) + 0.5) * spacing
				out[i] = base + amp * sin(TAU * periods * x / length + phase)
		Part.Shape.BULGE:
			# 中央付近に余弦の山(膨らみ)か谷(くびれ)が 1 つ。最大傾きは π × 高さ / (2 × 半幅)
			var h := _rng.randf_range(params.feature_height_min, params.feature_height_max)
			var dir := 1.0 if _rng.randi_range(0, 1) == 1 else -1.0
			var hw := _rng.randf_range(params.bulge_half_width_min, params.bulge_half_width_max)
			hw = maxf(hw, PI * h / (2.0 * slope_cap))
			hw = minf(hw, length * 0.5)
			var base: float
			if dir > 0.0:
				base = _random_level_between(params.hole_radius_min, params.hole_radius_max - h)
			else:
				base = _random_level_between(params.hole_radius_min + h, params.hole_radius_max)
			var center := _rng.randf_range(hw, length - hw) if length - hw > hw else length * 0.5
			for i in n:
				var x := (float(i) + 0.5) * spacing
				var d := absf(x - center) / hw
				var w := 0.5 * (1.0 + cos(PI * minf(d, 1.0)))
				out[i] = base + dir * h * w
		_:
			out.fill(_random_level())
	return out


## 目標半径を 1 つ、範囲内から刻みに合わせて選ぶ
func _random_level() -> float:
	return _snap(_rng.randf_range(params.hole_radius_min, params.hole_radius_max))


## [lo, hi] の範囲から刻みに合わせて 1 つ選ぶ(刻みで範囲を出たら範囲に戻す)
func _random_level_between(lo: float, hi: float) -> float:
	if hi < lo:
		return clampf((lo + hi) * 0.5, params.hole_radius_min, params.hole_radius_max)
	return clampf(_snap(_rng.randf_range(lo, hi)), lo, hi)


func _snap(r: float) -> float:
	if params.hole_radius_step > 0.0:
		r = snappedf(r, params.hole_radius_step)
	return clampf(r, params.hole_radius_min, params.hole_radius_max)


## 隣り合う高さの差が feature_height_min 〜 max になる高さの列を作る。
## 範囲の端で足りなくなったら方向を反転する
func _make_levels(count: int) -> PackedFloat32Array:
	var levels := PackedFloat32Array()
	var cur := _random_level()
	levels.append(cur)
	for k in count - 1:
		var h := _rng.randf_range(params.feature_height_min, params.feature_height_max)
		var dir := 1.0 if _rng.randi_range(0, 1) == 1 else -1.0
		var next := _snap(cur + dir * h)
		if absf(next - cur) < params.feature_height_min - 0.001:
			next = _snap(cur - dir * h)
		levels.append(next)
		cur = next
	return levels
