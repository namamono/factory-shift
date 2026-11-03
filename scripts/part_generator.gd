class_name PartGenerator
extends RefCounted
## 素材の供給。シード付き乱数で、袋方式(緩 2・中 2・厳 1 をシャッフルして使い切る)で
## 公差クラスを決め、穴の半径もシードから決める。
##
## 同じシードなら同じ順番で同じ部品が出る(友人とのスコア比較用)。
## Array.shuffle() はグローバル乱数を使ってしまうので、ここでは自前でシャッフルする。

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
	var hole := _rng.randf_range(params.hole_radius_min, params.hole_radius_max)
	if params.hole_radius_step > 0.0:
		hole = snappedf(hole, params.hole_radius_step)
	hole = clampf(hole, params.hole_radius_min, params.hole_radius_max)
	var part := Part.new(params, tol_class, hole, _next_id)
	_next_id += 1
	return part
