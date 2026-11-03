extends SceneTree
## コアロジックの自動テスト。エディタ不要でヘッドレス実行する:
##   godot --headless --path . -s tests/test_core.gd
## 1 つでも失敗すると終了コード 1 になる。

const GameParamsScript := preload("res://data/game_params.gd")
const PartScript := preload("res://scripts/part.gd")
const PartGeneratorScript := preload("res://scripts/part_generator.gd")
const BladeScript := preload("res://scripts/blade.gd")
const ToolInputScript := preload("res://scripts/tool_input.gd")

var _failed := 0
var _passed := 0


func _init() -> void:
	test_part_judgement()
	test_part_cut_only_reduces()
	test_part_all_cut()
	test_part_cut_at()
	test_part_weld_at()
	test_generator_bag_and_seed()
	test_blade_sweep()
	test_blade_overshoot()
	test_blade_width()
	test_tool_input_cursor()
	test_target_shapes()
	test_shapes_are_fair()
	test_part_with_shaped_target()
	print("")
	print("passed: %d  failed: %d" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("FAIL: " + msg)
		print("FAIL: " + msg)


func _params() -> GameParams:
	return GameParamsScript.new()


func _part(tol_class: int = 1, hole: float = 35.0) -> Part:
	return PartScript.new(_params(), tol_class, hole)


## 半径 base の棒に weld_at(中心, 6, 8) した後の、中心から dx の位置の理論値(サンプル中心のずれは無視)
func _weld_value(base: float, dx: float) -> float:
	# サンプル中心は 0.25 ずれるので、テスト側で同じずれを使う
	var d := absf(dx + 0.25) / 6.0
	return base + 8.0 * 0.5 * (1.0 + cos(PI * minf(d, 1.0)))


func _all_equal(p: Part, value: float) -> bool:
	for r in p.radii:
		if not is_equal_approx(r, value):
			return false
	return true


func test_part_judgement() -> void:
	var p := _part(1, 35.0)  # 中: 公差 3 → 合格範囲は 32.0〜35.0
	check(p.sample_count() == 200 and is_equal_approx(p.sample_spacing(), 0.5), "既定は 200 サンプル、間隔 0.5")
	check(not p.is_pass(), "素材のままでは太すぎて不合格")
	check(p.sample_state(0) == 1, "素材のままのサンプルは太すぎ(+1)")
	p.cut_range(0.0, p.bar_length, 35.0)
	check(p.is_pass() and _all_equal(p, 35.0), "全長を穴の半径ちょうどにすると合格")
	p.cut_to(30, 32.0)
	check(p.sample_state(30) == 0 and p.is_pass(), "下限ちょうど(穴-公差)は合格")
	p.cut_to(30, 31.9)
	check(p.sample_state(30) == -1 and not p.is_pass(), "下限を下回ると細すぎ(-1)で不合格")
	var q := _part(2, 30.0)  # 厳しい: 公差 1
	q.cut_range(0.0, q.bar_length, 30.5)
	check(q.sample_state(0) == 1 and not q.is_pass(), "1 か所でも穴より太ければ不合格")
	check(is_equal_approx(q.lower_limit(0), 29.0), "厳しい公差の下限は 29.0")
	check(is_equal_approx(q.target_at(50.0), 30.0) and is_equal_approx(q.hole_radius, 30.0), "float で作ると円筒の目標になる")
	check(q.score == 600 and p.score == 250, "得点は公差クラスから決まる")
	check(is_equal_approx(p.index_to_x(0), 0.25) and p.x_to_index(99.9) == 199 and p.x_to_index(-5.0) == 0, "サンプル番号と x の変換")


func test_part_cut_only_reduces() -> void:
	var p := _part()
	check(p.cut_to(0, 40.0), "削ると変化する")
	check(not p.cut_to(0, 45.0), "太い値を指定しても戻らない")
	check(is_equal_approx(p.radii[0], 40.0), "半径は 40 のまま")
	p.cut_to(0, -5.0)
	check(is_equal_approx(p.radii[0], 0.0), "0 未満にはならない")
	check(not p.cut_to(9999, 1.0), "範囲外のサンプルは無視")
	check(p.cut_range(10.0, 20.0, 45.0), "cut_range で範囲が削れる")
	check(is_equal_approx(p.radius_at(15.0), 45.0) and is_equal_approx(p.radius_at(25.0), 50.0), "範囲の内側だけ削れて外側は残る")


func test_part_all_cut() -> void:
	var p := _part()
	check(not p.is_all_cut(), "素材のままでは未切削")
	p.cut_range(0.0, p.bar_length - 1.0, 49.5)
	check(not p.is_all_cut(), "端が残っていれば未完成")
	p.cut_range(p.bar_length - 1.0, p.bar_length, 49.5)
	check(p.is_all_cut(), "全長を少しでも削れば完成可能")


func test_part_cut_at() -> void:
	var p := _part()
	p.cut_range(0.0, p.bar_length, 40.0)
	check(p.cut_at(50.0, 2.5, 0.5), "cut_at で削れる")
	check(is_equal_approx(p.radius_at(50.0), 39.5) and is_equal_approx(p.radius_at(48.0), 39.5), "工具の幅の中は 0.5 削れる")
	check(is_equal_approx(p.radius_at(47.0), 40.0) and is_equal_approx(p.radius_at(53.0), 40.0), "工具の幅の外は変わらない")
	check(p.cut_at(0.0, 2.5, 0.5) and is_equal_approx(p.radii[0], 39.5), "端でも削れる")
	check(p.cut_at(20.0, 0.0, 0.5) and is_equal_approx(p.radius_at(20.0), 39.5), "幅 0 でも最寄りの 1 サンプルは削れる")


func test_part_weld_at() -> void:
	var p := _part()
	p.cut_range(0.0, p.bar_length, 30.0)
	p.weld_at(50.0, 6.0, 8.0)
	var center := p.radius_at(50.0)
	check(center > 37.5 and center <= 38.0 + 0.01, "中心はほぼ 8 盛られる(実際 %.2f)" % center)
	var mid := p.radius_at(53.0)
	check(mid > 32.0 and mid < 36.0, "半幅の半分の位置は中間の量(実際 %.2f)" % mid)
	check(is_equal_approx(p.radius_at(57.0), 30.0) and is_equal_approx(p.radius_at(43.0), 30.0), "半幅の外は変わらない")
	# サンプル中心が 50 から等距離になる番号で比べる(94 → 47.25, 105 → 52.75)
	check(is_equal_approx(p.radii[94], p.radii[105]), "盛りは左右対称")
	check(p.sample_state(p.x_to_index(50.0)) == 1, "溶接後は太すぎになり、削り直しが必要")
	var before := p.radii.size()
	p.weld_at(0.0, 6.0, 8.0)
	p.weld_at(p.bar_length, 6.0, 8.0)
	check(p.radii.size() == before and p.radii[0] > 36.0, "端の溶接ははみ出す分を捨てるだけでエラーにならない")


func test_generator_bag_and_seed() -> void:
	var params := _params()
	var g := PartGeneratorScript.new(params, 42)
	var counts := [0, 0, 0]
	for i in 5:
		var p: Part = g.take_next()
		counts[p.tol_class] += 1
		check(p.hole_radius >= params.hole_radius_min and p.hole_radius <= params.hole_radius_max, "穴の半径は範囲内")
		check(p.id == i, "id は通し番号")
	check(counts == [2, 2, 1], "1 袋は 緩2・中2・厳1 (実際: %s)" % str(counts))
	for i in 5:
		counts[g.take_next().tol_class] += 1
	check(counts == [4, 4, 2], "2 袋目も同じ内訳")

	var a := PartGeneratorScript.new(params, 12345)
	var b := PartGeneratorScript.new(params, 12345)
	var same := true
	for i in 20:
		var pa: Part = a.take_next()
		var pb: Part = b.take_next()
		if pa.tol_class != pb.tol_class or not is_equal_approx(pa.hole_radius, pb.hole_radius):
			same = false
	check(same, "同じシードなら同じ順番・同じ穴の半径")

	var c := PartGeneratorScript.new(params, 1)
	var d := PartGeneratorScript.new(params, 2)
	var differ := false
	for i in 20:
		var pc: Part = c.take_next()
		var pd: Part = d.take_next()
		if pc.tol_class != pd.tol_class or not is_equal_approx(pc.hole_radius, pd.hole_radius):
			differ = true
	check(differ, "違うシードなら列が変わる")

	var peek := PartGeneratorScript.new(params, 7)
	var first: Part = peek.peek_next()
	check(peek.peek_next() == first and peek.take_next() == first, "peek_next は同じ部品を返し、take_next で取り出せる")
	var auto := PartGeneratorScript.new(params, -1)
	check(auto.seed_value >= 0, "負のシードを渡すとランダムな非負シードになる")


func test_blade_sweep() -> void:
	var params := _params()
	var p := _part(0, 35.0)
	var blade := BladeScript.new()
	blade.setup(params, p, Vector2(0, 60))
	# 水平に全長を横切る(刃の幅ぶん外側から)
	blade.cut_segment(Vector2(-2.0, 40.0), Vector2(102.0, 40.0))
	check(_all_equal(p, 40.0), "1 回の掃引で全長が 40 まで削れる(取りこぼしなし)")
	check(p.is_all_cut(), "掃引後は全長が切削済み")
	# 斜めの線分: x=0 で 40、x=100 で 20。サンプル x では刃の幅ぶん先(x+hw)の高さが最小
	blade.cut_segment(Vector2(0.0, 40.0), Vector2(100.0, 20.0))
	var ok := true
	for i in p.sample_count():
		var xs := p.index_to_x(i)
		var expected := 40.0 - 0.2 * minf(xs + params.blade_half_width, 100.0)
		if absf(p.radii[i] - expected) > 0.001:
			ok = false
	check(ok, "斜めの掃引は刃の幅を含めた範囲の最小高さで削る")
	# 棒の外側だけを動いても何も起きない
	var before := p.radii.duplicate()
	blade.cut_segment(Vector2(-30.0, 10.0), Vector2(-10.0, 10.0))
	blade.cut_segment(Vector2(110.0, 10.0), Vector2(120.0, 10.0))
	check(p.radii == before, "棒の外側では削れない")
	# 静止した刃を下ろすと、刃の幅ぶんだけ削れる
	var q := _part(0, 35.0)
	blade.setup(params, q, Vector2(50.0, 60.0))
	blade.cut_segment(Vector2(50.0, 60.0), Vector2(50.0, 45.0))
	check(is_equal_approx(q.radius_at(50.0), 45.0) and is_equal_approx(q.radius_at(49.0), 45.0), "刃の幅の中は削れる")
	check(is_equal_approx(q.radius_at(47.0), 50.0) and is_equal_approx(q.radius_at(53.0), 50.0), "刃の幅の外は削れない")
	# 刃が退避中(is_cutting=false)は step しても削れない
	var s := _part(0, 35.0)
	blade.setup(params, s, Vector2(50.0, 60.0))
	blade.set_target(Vector2(50.0, 10.0))
	for i in 120:
		blade.step(1.0 / 60.0)
	check(not s.is_sample_cut(s.x_to_index(50.0)), "左ボタンを離している間は削れない")
	# ラムダはローカル変数を値で捕捉するので、配列に入れて中身を書き換える
	var events := [0]
	blade.cut.connect(func(_x: float, _r: float) -> void: events[0] += 1)
	blade.set_cutting(true)
	for i in 120:
		blade.step(1.0 / 60.0)
	check(s.is_sample_cut(s.x_to_index(50.0)) and s.radius_at(50.0) <= 10.0 + 0.01, "左ボタンを押していると目標の高さまで削れる")
	check(events[0] > 0, "削れたときに cut シグナルが出る")
	blade.free()


func test_blade_overshoot() -> void:
	var params := _params()
	var blade := BladeScript.new()
	blade.setup(params, null, Vector2(50.0, 50.0))
	blade.set_target(Vector2(50.0, 30.0))
	var min_y := 50.0
	for i in 240:
		blade.step(1.0 / 60.0)
		min_y = minf(min_y, blade.position.y)
	check(min_y < 30.0 - 0.5, "既定の減衰では目標を行き過ぎる(粗さの源)。最小 y=%.2f" % min_y)
	check(absf(blade.position.y - 30.0) < 0.1, "4 秒後には目標に収束する")
	# 減衰を強くすると行き過ぎが減る
	params.blade_damping = 40.0
	blade.setup(params, null, Vector2(50.0, 50.0))
	blade.set_target(Vector2(50.0, 30.0))
	var min_y2 := 50.0
	for i in 240:
		blade.step(1.0 / 60.0)
		min_y2 = minf(min_y2, blade.position.y)
	check(min_y2 > min_y, "減衰を上げると行き過ぎが減る (%.2f → %.2f)" % [min_y, min_y2])
	blade.free()


func test_blade_width() -> void:
	var params := _params()
	var blade := BladeScript.new()
	var p := _part(0, 35.0)
	blade.setup(params, p, Vector2(50.0, 60.0))
	check(is_equal_approx(blade.half_width, params.blade_half_width), "刃の幅は GameParams の初期値から始まる")
	var changes := [0]
	blade.width_changed.connect(func(_w: float) -> void: changes[0] += 1)
	check(blade.adjust_width(params.blade_width_wheel_step) and is_equal_approx(blade.half_width, 2.0), "ホイール 1 目盛りで 0.5 広がる")
	check(changes[0] == 1, "幅が変わると width_changed が出る")
	for i in 100:
		blade.adjust_width(params.blade_width_wheel_step)
	check(is_equal_approx(blade.half_width, params.blade_half_width_max), "上限で止まる")
	check(not blade.adjust_width(1.0), "上限では変わらず false")
	for i in 100:
		blade.adjust_width(-params.blade_width_wheel_step)
	check(is_equal_approx(blade.half_width, params.blade_half_width_min), "下限で止まる")
	# 広い刃は広く削れる
	blade.half_width = 5.0
	blade.cut_segment(Vector2(50.0, 60.0), Vector2(50.0, 45.0))
	check(is_equal_approx(p.radius_at(46.0), 45.0) and is_equal_approx(p.radius_at(54.0), 45.0), "半幅 5 なら ±5 の範囲が削れる")
	check(is_equal_approx(p.radius_at(44.0), 50.0) and is_equal_approx(p.radius_at(56.0), 50.0), "半幅 5 の外は削れない")
	blade.free()


func test_tool_input_cursor() -> void:
	var params := _params()
	var tool := ToolInputScript.new()
	tool.setup(params, 100.0)
	check(is_equal_approx(tool.cursor_x, 50.0), "カーソルは中央から始まる")
	# 短く押す: tap_step だけ動く
	tool.set_direction(1)
	check(is_equal_approx(tool.cursor_x, 50.0 + params.cursor_tap_step), "押した瞬間に tap_step 動く")
	tool.set_direction(0)
	tool._process(0.5)
	check(is_equal_approx(tool.cursor_x, 50.0 + params.cursor_tap_step), "離した後は動かない")
	# 長押し: 遅延のあと cursor_speed で動く
	tool.set_direction(-1)
	var start := tool.cursor_x
	for i in 60:
		tool._process(1.0 / 60.0)
	var moved := start - tool.cursor_x
	var expected := params.cursor_tap_step + params.cursor_speed * (1.0 - params.key_repeat_delay)
	check(absf(moved - expected) < params.cursor_speed * 0.05, "1 秒の長押しで tap_step + speed×(1-遅延) 動く(実際 %.2f, 期待 %.2f)" % [moved, expected])
	tool.set_direction(0)
	# 端で止まる
	tool.set_direction(-1)
	for i in 600:
		tool._process(1.0 / 60.0)
	check(is_equal_approx(tool.cursor_x, 0.0), "左端で止まる")
	tool.set_direction(0)
	# 工具の発火
	var hits: Array = []
	tool.tool_action.connect(func(x: float, weld: bool) -> void: hits.append([x, weld]))
	tool.fire_tool(false)
	tool.fire_tool(true)
	check(hits.size() == 2 and is_equal_approx(hits[0][0], 0.0) and hits[0][1] == false and hits[1][1] == true, "fire_tool はカーソル位置と削る/盛るを通知する")
	# enabled=false で押しっぱなしが解除される
	tool.set_direction(1)
	tool.enabled = false
	var x_before := tool.cursor_x
	tool._process(1.0)
	check(is_equal_approx(tool.cursor_x, x_before), "enabled=false にすると移動が止まる")
	tool.free()


## 配列の中の異なる値(0.01 刻みで丸めて数える)を昇順で返す
func _distinct_levels(arr: PackedFloat32Array) -> Array:
	var seen := {}
	for v in arr:
		seen[snappedf(v, 0.01)] = true
	var keys := seen.keys()
	keys.sort()
	return keys


func _is_monotonic(arr: PackedFloat32Array) -> bool:
	var sgn := signf(arr[arr.size() - 1] - arr[0])
	for i in range(1, arr.size()):
		if signf(arr[i] - arr[i - 1]) * sgn < 0.0:
			return false
	return true


func _in_range(arr: PackedFloat32Array, lo: float, hi: float) -> bool:
	for v in arr:
		if v < lo - 0.01 or v > hi + 0.01:
			return false
	return true


func _max_slope(arr: PackedFloat32Array, spacing: float) -> float:
	var worst := 0.0
	for i in range(1, arr.size()):
		worst = maxf(worst, absf(arr[i] - arr[i - 1]) / spacing)
	return worst


func test_target_shapes() -> void:
	var params := _params()
	var g := PartGeneratorScript.new(params, 99)
	var spacing := params.bar_length / float(params.sample_count)
	var hmin: float = params.feature_height_min
	var hmax: float = params.feature_height_max
	var lo: float = params.hole_radius_min
	var hi: float = params.hole_radius_max
	var cap: float = params.max_target_slope
	var n := params.sample_count

	for trial in 30:
		# 円筒
		var cyl: PackedFloat32Array = g.build_target(Part.Shape.CYLINDER)
		check(cyl.size() == n and _distinct_levels(cyl).size() == 1, "円筒は全長で同じ目標")
		check(_in_range(cyl, lo, hi), "円筒の目標半径は範囲内")

		# テーパー
		var taper: PackedFloat32Array = g.build_target(Part.Shape.TAPER)
		var drop := absf(taper[n - 1] - taper[0])
		check(_is_monotonic(taper), "テーパーは単調")
		check(drop >= hmin * 0.9 and drop <= hmax, "テーパーの高さは範囲内 (実際 %.2f)" % drop)
		check(_in_range(taper, lo, hi) and _max_slope(taper, spacing) <= cap + 0.01, "テーパーは範囲内で傾きも上限以下")

		# なだらかな段
		var sstep: PackedFloat32Array = g.build_target(Part.Shape.SMOOTH_STEP)
		var h := absf(sstep[n - 1] - sstep[0])
		check(_is_monotonic(sstep), "なだらかな段は単調")
		check(h >= hmin - 0.01 and h <= hmax + 0.01, "なだらかな段の高さは範囲内 (実際 %.2f)" % h)
		check(is_equal_approx(sstep[0], sstep[1]) and is_equal_approx(sstep[n - 1], sstep[n - 2]), "なだらかな段の両端は平ら")
		check(_in_range(sstep, lo, hi) and _max_slope(sstep, spacing) <= cap + 0.01, "なだらかな段は範囲内で傾きも上限以下 (傾き %.3f)" % _max_slope(sstep, spacing))

		# 波
		var wave: PackedFloat32Array = g.build_target(Part.Shape.WAVE)
		var lv := _distinct_levels(wave)
		var swing: float = lv[lv.size() - 1] - lv[0]
		check(not _is_monotonic(wave), "波は単調でない")
		check(swing >= params.wave_amplitude_min * 2.0 * 0.9 and swing <= params.wave_amplitude_max * 2.0 + 0.01, "波の振れ幅は振幅の 2 倍 (実際 %.2f)" % swing)
		check(_in_range(wave, lo, hi) and _max_slope(wave, spacing) <= cap + 0.01, "波は範囲内で傾きも上限以下 (傾き %.3f)" % _max_slope(wave, spacing))

		# 膨らみ・くびれ
		var bulge: PackedFloat32Array = g.build_target(Part.Shape.BULGE)
		var blv := _distinct_levels(bulge)
		var bh: float = blv[blv.size() - 1] - blv[0]
		check(is_equal_approx(bulge[0], bulge[n - 1]), "膨らみの両端は同じ高さ")
		check(bh >= hmin - 0.01 and bh <= hmax + 0.01, "膨らみの高さは範囲内 (実際 %.2f)" % bh)
		check(_in_range(bulge, lo, hi) and _max_slope(bulge, spacing) <= cap + 0.01, "膨らみは範囲内で傾きも上限以下 (傾き %.3f)" % _max_slope(bulge, spacing))

	# 重みで形を絞れる
	params.shape_weights = PackedInt32Array([0, 0, 0, 1, 0])
	var g2 := PartGeneratorScript.new(params, 5)
	var all_wave := true
	for i in 10:
		if g2.take_next().shape_kind != Part.Shape.WAVE:
			all_wave = false
	check(all_wave, "重み [0,0,0,1,0] なら全て波")
	params.shape_weights = PackedInt32Array([0, 0, 0, 0, 0])
	var g3 := PartGeneratorScript.new(params, 5)
	check(g3.take_next().shape_kind == Part.Shape.CYLINDER, "重みが全て 0 なら円筒")

	# 同じシードなら同じ形
	var p4 := _params()
	var a := PartGeneratorScript.new(p4, 777)
	var b := PartGeneratorScript.new(p4, 777)
	var same := true
	for i in 10:
		var pa: Part = a.take_next()
		var pb: Part = b.take_next()
		if pa.shape_kind != pb.shape_kind or pa.target != pb.target:
			same = false
	check(same, "同じシードなら同じ形・同じ目標")


## 刃の中心が目標の線をそのままなぞったときの仕上がりを作る(0.25 刻みの折れ線で掃引)
func _follow_target(p: Part, blade: Blade, half_width: float) -> void:
	blade.set_part(p)
	blade.half_width = half_width
	var start_x := -half_width - 1.0
	var end_x := p.bar_length + half_width + 1.0
	var prev := Vector2(start_x, p.target_at(0.0))
	var x := start_x + 0.25
	while x <= end_x:
		var cur := Vector2(x, p.target_at(clampf(x, 0.0, p.bar_length)))
		blade.cut_segment(prev, cur)
		prev = cur
		x += 0.25


func test_shapes_are_fair() -> void:
	# 公平性: 狭い刃(既定 1.5)で目標の線をなぞれば、最も厳しい公差でも必ず入る。
	# 広い刃(最大 8)でなぞると「刃の半幅 × 傾き」ぶん低く仕上がり、緩い公差にしか入らない形がある
	var params := _params()
	var blade := BladeScript.new()
	blade.setup(params, null, Vector2.ZERO)
	var g := PartGeneratorScript.new(params, 2024)
	var narrow_ok := 0
	var wide_loose_ok := 0
	var wide_tight_fail := 0
	var total := 0
	for shape in [Part.Shape.CYLINDER, Part.Shape.TAPER, Part.Shape.SMOOTH_STEP, Part.Shape.WAVE, Part.Shape.BULGE]:
		for trial in 10:
			var target: PackedFloat32Array = g.build_target(shape)
			total += 1
			var tight := PartScript.new(params, Part.Tol.TIGHT, target)
			_follow_target(tight, blade, params.blade_half_width)
			if tight.is_pass():
				narrow_ok += 1
			else:
				check(false, "狭い刃でなぞっても厳しい公差に入らない形がある (shape %d, 傾き %.3f)" % [shape, tight.max_target_slope()])
			var loose := PartScript.new(params, Part.Tol.LOOSE, target)
			_follow_target(loose, blade, params.blade_half_width_max)
			if loose.is_pass():
				wide_loose_ok += 1
			var tight_wide := PartScript.new(params, Part.Tol.TIGHT, target)
			_follow_target(tight_wide, blade, params.blade_half_width_max)
			if not tight_wide.is_pass():
				wide_tight_fail += 1
	check(narrow_ok == total, "狭い刃でなぞれば全ての形が厳しい公差に入る (%d/%d)" % [narrow_ok, total])
	check(wide_loose_ok == total, "広い刃でなぞっても緩い公差には入る (%d/%d)" % [wide_loose_ok, total])
	check(wide_tight_fail > 0, "広い刃では厳しい公差に入らない形がある(粗さの選択が意味を持つ) (%d/%d)" % [wide_tight_fail, total])
	blade.free()


func test_part_with_shaped_target() -> void:
	var params := _params()
	var n := params.sample_count
	var target := PackedFloat32Array()
	target.resize(n)
	for i in n:
		target[i] = 38.0 if i < n / 2 else 34.0  # 左半分 38、右半分 34(Part 自体は任意の形を受け付ける)
	var p := PartScript.new(params, 1, target)  # 中: 公差 3
	p.shape_kind = Part.Shape.SMOOTH_STEP
	check(is_equal_approx(p.hole_radius, 38.0), "hole_radius は目標の最大値")
	check(is_equal_approx(p.target_at(10.0), 38.0) and is_equal_approx(p.target_at(90.0), 34.0), "target_at は位置ごとの目標")
	check(is_equal_approx(p.lower_limit(0), 35.0) and is_equal_approx(p.lower_limit(n - 1), 31.0), "下限は目標 - 公差")
	p.cut_to_target()
	check(p.is_pass(), "目標の形ちょうどなら合格")
	# 左半分を 34 まで削ると、左は細すぎ(目標 38 - 3 = 35 を下回る)
	p.cut_range(0.0, 50.0, 34.0)
	check(p.sample_state(0) == -1 and p.sample_state(n - 1) == 0 and not p.is_pass(), "高い側だけ細すぎになる")
	# 右半分が 36 のままだと太すぎ
	var q := PartScript.new(params, 1, target)
	q.cut_range(0.0, q.bar_length, 36.0)
	check(q.sample_state(0) == 0 and q.sample_state(n - 1) == 1 and not q.is_pass(), "低い側だけ太すぎになる")
	# 複製は目標と形を引き継ぐ
	var d := p.duplicate_part()
	check(d.target == p.target and d.shape_kind == p.shape_kind and d.radii == p.radii, "duplicate_part は目標と形を引き継ぐ")
	check(p.shape_name() == "smooth step", "形の名前")
