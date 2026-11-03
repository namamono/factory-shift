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
	check(is_equal_approx(q.lower_limit(), 29.0), "厳しい公差の下限は 29.0")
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
