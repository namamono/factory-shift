extends SceneTree
## itch.io のカバー画像を書き出す。ゲーム自身の描画(PartView)とフォントを使う。
##   godot --path . -s tools/make_cover.gd
## 描画が要るのでヘッドレスでは動かない(ウィンドウが一瞬開く)。
## 出力: docs/itch/cover_1260x1000.png(高解像度)と docs/itch/cover_630x500.png(itch.io の推奨サイズ)
##
## 構図: 左半分が前工程(鋼色の棒と刃)、右半分が後工程(赤青の判定色とカーソル)。
## 中央の黄色い線がシフト交代。下にタイトル。

const W := 1260
const H := 1000
const OUT_DIR := "res://docs/itch/"

const BG := Color("14171a")
const ACCENT := Color("ffc233")
const TEXT := Color("e8ecef")
const MUTED := Color("c9d1d9")

var _frame := 0
var _viewport: SubViewport


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 1:
		_build()
	elif _frame == 6:
		_save()
		quit(0)
	return false


func _build() -> void:
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(W, H)
	_viewport.transparent_bg = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)

	var bg := ColorRect.new()
	bg.color = BG
	bg.size = Vector2(W, H)
	_viewport.add_child(bg)

	var params := GameParams.new()
	params.tolerances = PackedFloat32Array([6.0, 3.0, 1.0])
	var n := params.sample_count
	# 目標の形: 波(1.5 周期)
	var target := PackedFloat32Array()
	target.resize(n)
	for i in n:
		var x := (float(i) + 0.5) * params.bar_length / float(n)
		target[i] = 36.0 + 2.6 * sin(TAU * 1.5 * x / params.bar_length + 0.6)

	# 前工程の棒: 左から 1/3 まで削ってあり、残りは素材のまま
	var front := Part.new(params, Part.Tol.MEDIUM, target)
	var blade_x := 30.0
	for i in n:
		if front.index_to_x(i) < blade_x:
			front.cut_to(i, target[i] + 0.7 + 1.1 * sin(float(i) * 0.25))
	# 後工程の棒: 全長を雑に削ってある。太い所、ちょうどの所、削りすぎた所が混ざる
	var back := Part.new(params, Part.Tol.MEDIUM, target)
	for i in n:
		back.cut_to(i, target[i] + 0.6 + 2.2 * sin(float(i) * 0.19 + 0.4))
	var gouge := back.index_range(64.0, 69.0)
	for i in range(gouge.x, gouge.y + 1):
		back.cut_to(i, target[i] - 5.0)

	var bar_center := Vector2(W * 0.5, 335.0)
	var left_clip := _clip(Rect2(0, 0, W * 0.5, 640))
	var front_view := _part_view(front, bar_center - left_clip.position)
	front_view.show_state_colors = false
	front_view.blade_visible = true
	front_view.blade_half_width = 2.6
	front_view.blade_cutting = true
	var blade_pos := Vector2(blade_x - 2.6, front.radius_at(blade_x - 1.0))
	front_view.blade_pos = blade_pos
	front_view.blade_target = Vector2(-200.0, 0.0)  # マウス位置の丸印は絵の外に出しておく
	left_clip.add_child(front_view)
	# 火花: 刃が素材に当たっている角から右上へ飛ぶ(PartView の中の座標で置く)
	var contact := front_view.bar_to_local(Vector2(blade_x, blade_pos.y))
	var sparks := [
		[Vector2(4, -4), Vector2(46, -40)], [Vector2(6, -2), Vector2(64, -18)], [Vector2(4, -8), Vector2(30, -62)],
		[Vector2(40, -52), Vector2(58, -70)], [Vector2(70, -30), Vector2(92, -38)], [Vector2(22, -30), Vector2(34, -44)],
	]
	for pair in sparks:
		var spark := Line2D.new()
		spark.points = PackedVector2Array([contact + pair[0], contact + pair[1]])
		spark.width = 2.5
		spark.default_color = ACCENT
		spark.begin_cap_mode = Line2D.LINE_CAP_ROUND
		spark.end_cap_mode = Line2D.LINE_CAP_ROUND
		front_view.add_child(spark)

	var right_clip := _clip(Rect2(W * 0.5, 0, W * 0.5, 640))
	var back_view := _part_view(back, bar_center - right_clip.position)
	back_view.show_state_colors = true
	back_view.cursor_x = 66.5
	back_view.cursor_cut_half_width = params.cut_half_width
	back_view.cursor_weld_half_width = params.weld_half_width
	back_view.cursor_weld_mode = true
	right_clip.add_child(back_view)

	# 中央の線とラベル: シフト交代
	var divider := ColorRect.new()
	divider.color = ACCENT
	divider.position = Vector2(W * 0.5 - 4.0, 0.0)
	divider.size = Vector2(8.0, 640.0)
	_viewport.add_child(divider)
	var tag := ColorRect.new()
	tag.color = ACCENT
	tag.size = Vector2(300.0, 64.0)
	tag.position = Vector2(W * 0.5 - 150.0, 576.0)
	_viewport.add_child(tag)
	_label("SHIFT CHANGE", 36, BG, Rect2(tag.position, tag.size), 2)

	# 下の帯: タイトル
	var band := ColorRect.new()
	band.color = BG
	band.position = Vector2(0.0, 640.0)
	band.size = Vector2(W, H - 640.0)
	_viewport.add_child(band)
	_label("FACTORY SHIFT", 132, TEXT, Rect2(0, 660, W, 170), 6)
	_label("工場勤務", 60, ACCENT, Rect2(0, 822, W, 80), 1)
	_label("You cut the corners. You fix them too.", 40, MUTED, Rect2(0, 908, W, 60), 0)


func _clip(rect: Rect2) -> Control:
	var clip := Control.new()
	clip.clip_contents = true
	clip.position = rect.position
	clip.size = rect.size
	_viewport.add_child(clip)
	return clip


func _part_view(part: Part, pos: Vector2) -> PartView:
	var view := PartView.new()
	view.position = pos
	view.scale = Vector2(2.0, 2.0)  # 線や刃の大きさも一緒に 2 倍にする
	view.length_px = 760.0
	view.px_per_unit = 1.95
	view.show_outline = false  # 段差の所に細い影が出るので、カバーでは輪郭線を消す
	view.set_part(part)
	return view


## 中央揃えのラベル。outline を文字と同じ色で付けて太字のように見せる(同梱フォントは Regular のみ)
func _label(text: String, font_size: int, color: Color, rect: Rect2, outline: int) -> void:
	var settings := LabelSettings.new()
	settings.font = load("res://assets/fonts/main.ttf")
	settings.font_size = font_size
	settings.font_color = color
	settings.outline_size = outline
	settings.outline_color = color
	var label := Label.new()
	label.text = text
	label.label_settings = settings
	label.position = rect.position
	label.size = rect.size
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_viewport.add_child(label)


func _save() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var image := _viewport.get_texture().get_image()
	image.save_png(ProjectSettings.globalize_path(OUT_DIR + "cover_1260x1000.png"))
	var small := image.duplicate() as Image
	small.resize(630, 500, Image.INTERPOLATE_LANCZOS)
	small.save_png(ProjectSettings.globalize_path(OUT_DIR + "cover_630x500.png"))
	print("saved cover images to ", ProjectSettings.globalize_path(OUT_DIR))
