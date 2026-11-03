class_name PartGenerator
extends RefCounted
## 素材の供給。シード付き乱数で、袋方式(緩 2・中 2・厳 1 をシャッフルして使い切る)で
## 公差クラスを決め、目標の形(円筒 / 1 段 / 2 段 / テーパー)と半径もシードから決める。
##
## 同じシードなら同じ順番で同じ部品が出る(友人とのスコア比較用)。
## Array.shuffle() はグローバル乱数を使ってしまうので、ここでは自前でシャッフルする。
##
## 形の制約:
##   - 目標半径は hole_radius_min 〜 hole_radius_max の中に収める
##   - 段差・テーパーの高さは feature_height_min 〜 max
##   - 段と段の間は min_segment_length 以上(後工程の削り窓より狭い段は直せないため)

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
	var spacing := params.bar_length / float(n)
	match shape:
		Part.Shape.STEP:
			var levels := _make_levels(2)
			var b := _make_boundaries(1)
			for i in n:
				var x := (float(i) + 0.5) * spacing
				out[i] = levels[0] if x < b[0] else levels[1]
		Part.Shape.DOUBLE_STEP:
			var levels := _make_levels(3)
			var b := _make_boundaries(2)
			for i in n:
				var x := (float(i) + 0.5) * spacing
				if x < b[0]:
					out[i] = levels[0]
				elif x < b[1]:
					out[i] = levels[1]
				else:
					out[i] = levels[2]
		Part.Shape.TAPER:
			var levels := _make_levels(2)
			for i in n:
				var t := (float(i) + 0.5) / float(n)
				out[i] = lerpf(levels[0], levels[1], t)
		_:
			out.fill(_random_level())
	return out


## 目標半径を 1 つ、範囲内から刻みに合わせて選ぶ
func _random_level() -> float:
	var r := _rng.randf_range(params.hole_radius_min, params.hole_radius_max)
	return _snap(r)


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


## 段の境界の x を count 個、各区間が min_segment_length 以上になるように選ぶ(昇順)
func _make_boundaries(count: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var min_len: float = params.min_segment_length
	var prev := 0.0
	for k in count:
		# 残りの区間数 (count - k) ぶんの最小長を右端に確保する
		var lo := prev + min_len
		var hi := params.bar_length - min_len * float(count - k)
		var b := _rng.randf_range(lo, maxf(lo, hi))
		out.append(b)
		prev = b
	return out
