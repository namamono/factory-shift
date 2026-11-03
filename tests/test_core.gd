extends SceneTree
## コアロジックの自動テスト。エディタ不要でヘッドレス実行する:
##   godot --headless --path . -s tests/test_core.gd
## 1 つでも失敗すると終了コード 1 になる。

const GameParamsScript := preload("res://data/game_params.gd")
const PartScript := preload("res://scripts/part.gd")
const PartGeneratorScript := preload("res://scripts/part_generator.gd")
const BladeScript := preload("res://scripts/blade.gd")

var _failed := 0
var _passed := 0


func _init() -> void:
	test_part_judgement()
	test_part_cut_only_reduces()
	test_part_all_sections_cut()
	test_part_weld_edges()
	test_generator_bag_and_seed()
	test_blade_sweep()
	test_blade_overshoot()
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


func test_part_judgement() -> void:
	var p := _part(1, 35.0)  # 中: 公差 3 → 合格範囲は 32.0〜35.0
	check(not p.is_pass(), "素材のままでは太すぎて不合格")
	check(p.section_state(0) == 1, "素材のままの区間は太すぎ(+1)")
	for i in p.section_count():
		p.cut_to(i, 35.0)
	check(p.is_pass(), "全区間を穴の半径ちょうどにすると合格")
	p.cut_to(3, 32.0)
	check(p.section_state(3) == 0 and p.is_pass(), "下限ちょうど(穴-公差)は合格")
	p.cut_to(3, 31.9)
	check(p.section_state(3) == -1 and not p.is_pass(), "下限を下回ると細すぎ(-1)で不合格")
	var q := _part(2, 30.0)  # 厳しい: 公差 1
	for i in q.section_count():
		q.cut_to(i, 30.5)
	check(q.section_state(0) == 1 and not q.is_pass(), "1 区間でも穴より太ければ不合格")
	check(is_equal_approx(q.lower_limit(), 29.0), "厳しい公差の下限は 29.0")
	check(q.score == 600 and p.score == 250, "得点は公差クラスから決まる")


func test_part_cut_only_reduces() -> void:
	var p := _part()
	check(p.cut_to(0, 40.0), "削ると変化する")
	check(not p.cut_to(0, 45.0), "太い値を指定しても戻らない")
	check(is_equal_approx(p.radii[0], 40.0), "半径は 40 のまま")
	check(p.cut_step(0, 0.5) and is_equal_approx(p.radii[0], 39.5), "cut_step で 0.5 減る")
	p.cut_to(0, -5.0)
	check(is_equal_approx(p.radii[0], 0.0), "0 未満にはならない")
	check(not p.cut_to(99, 1.0), "範囲外の区間は無視")


func test_part_all_sections_cut() -> void:
	var p := _part()
	check(not p.is_all_sections_cut(), "素材のままでは未切削")
	for i in p.section_count() - 1:
		p.cut_step(i, 0.5)
	check(not p.is_all_sections_cut(), "1 区間でも残っていれば未完成")
	p.cut_step(p.section_count() - 1, 0.5)
	check(p.is_all_sections_cut(), "全区間を少しでも削れば完成可能")


func test_part_weld_edges() -> void:
	var p := _part()
	for i in p.section_count():
		p.cut_to(i, 30.0)
	p.weld(0, 8.0, 2.0)
	check(is_equal_approx(p.radii[0], 38.0) and is_equal_approx(p.radii[1], 32.0), "端(区間 0)の溶接は右隣だけに広がる")
	var last := p.section_count() - 1
	p.weld(last, 8.0, 2.0)
	check(is_equal_approx(p.radii[last], 38.0) and is_equal_approx(p.radii[last - 1], 32.0), "端(最後の区間)の溶接は左隣だけに広がる")
	p.weld(5, 8.0, 2.0)
	check(is_equal_approx(p.radii[5], 38.0) and is_equal_approx(p.radii[4], 32.0) and is_equal_approx(p.radii[6], 32.0), "中央の溶接は両隣に広がる")
	check(p.section_state(5) == 1, "溶接後は太すぎになり、削り直しが必要")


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
	# 水平に全区間を横切る
	blade.cut_segment(Vector2(-0.5, 40.0), Vector2(10.5, 40.0))
	var all40 := true
	for r in p.radii:
		if not is_equal_approx(r, 40.0):
			all40 = false
	check(all40, "1 回の掃引で全区間が 40 まで削れる(区間飛ばしなし)")
	check(p.is_all_sections_cut(), "掃引後は全区間が切削済み")
	# 斜めの線分: x=0 で 40、x=10 で 20。区間 i の最小は右端 x=i+1 → 40 - 2(i+1)
	blade.cut_segment(Vector2(0.0, 40.0), Vector2(10.0, 20.0))
	var ok := true
	for i in p.section_count():
		if not is_equal_approx(p.radii[i], 40.0 - 2.0 * float(i + 1)):
			ok = false
	check(ok, "斜めの掃引は各区間内の最小高さで削る (実際: %s)" % str(p.radii))
	# 棒の外側だけを動いても何も起きない
	var before := p.radii.duplicate()
	blade.cut_segment(Vector2(-3.0, 10.0), Vector2(-1.0, 10.0))
	blade.cut_segment(Vector2(11.0, 10.0), Vector2(12.0, 10.0))
	check(p.radii == before, "棒の外側では削れない")
	# 刃が退避中(is_cutting=false)は step しても削れない
	var q := _part(0, 35.0)
	blade.setup(params, q, Vector2(5.0, 60.0))
	blade.set_target(Vector2(5.0, 10.0))
	for i in 120:
		blade.step(1.0 / 60.0)
	check(not q.is_section_cut(5), "左ボタンを離している間は削れない")
	blade.set_cutting(true)
	for i in 120:
		blade.step(1.0 / 60.0)
	check(q.is_section_cut(5) and q.radii[5] <= 10.0 + 0.01, "左ボタンを押していると目標の高さまで削れる")
	blade.free()


func test_blade_overshoot() -> void:
	var params := _params()
	var blade := BladeScript.new()
	blade.setup(params, null, Vector2(5.0, 50.0))
	blade.set_target(Vector2(5.0, 30.0))
	var min_y := 50.0
	for i in 240:
		blade.step(1.0 / 60.0)
		min_y = minf(min_y, blade.position.y)
	check(min_y < 30.0 - 0.5, "既定の減衰では目標を行き過ぎる(粗さの源)。最小 y=%.2f" % min_y)
	check(absf(blade.position.y - 30.0) < 0.1, "4 秒後には目標に収束する")
	# 減衰を強くすると行き過ぎが減る
	params.blade_damping = 40.0
	blade.setup(params, null, Vector2(5.0, 50.0))
	blade.set_target(Vector2(5.0, 30.0))
	var min_y2 := 50.0
	for i in 240:
		blade.step(1.0 / 60.0)
		min_y2 = minf(min_y2, blade.position.y)
	check(min_y2 > min_y, "減衰を上げると行き過ぎが減る (%.2f → %.2f)" % [min_y, min_y2])
	blade.free()
