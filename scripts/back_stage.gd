class_name BackStage
extends Control
## 後工程の画面(仮)。キーボード = 加工、マウス = 部品の出し入れ。
##   在庫の部品をクリック → 作業台へ(着手したら在庫には戻せない)
##   ← → / A D でカーソル、Space / Z で削る(ゲージに沿って均す)、Shift を押しながらで肉盛り溶接
##   作業台の部品をゲージへドラッグ → 検品(この間キーボードは無効)。作業台へドラッグで戻せる(ペナルティなし)
##   OK で確定。合格なら得点、不合格なら時間ロックして作業台へ戻る
##   破棄: 今の部品を捨てる。時間ロック
##
## モード切替ボタンは無く、部品の置き場所(作業台 / ゲージ)がそのままモードになる。
## 進行は Game(scripts/game.gd)が持ち、ここは begin() / stop() / tick(delta) で動かされる。

signal part_passed(part: Part)
signal part_failed(part: Part)
signal part_scrapped(part: Part)
## 在庫から部品を取って着手した
signal part_picked(part: Part)
## 工具を 1 打使った。weld が true なら溶接、false なら削り
signal tool_used(weld: bool)
## 部品を置き直した。to_gauge が true ならゲージへ、false なら作業台へ
signal part_moved(to_gauge: bool)
## 在庫も作業中の部品も無くなった
signal all_done

@onready var grid: GridContainer = $Layout/StockPanel/Scroll/Grid
@onready var bench_info: Label = $Layout/BenchPanel/BenchInfo
@onready var bench_area: Control = $Layout/BenchPanel/BenchArea
@onready var bench_view: PartView = $Layout/BenchPanel/BenchArea/PartView
@onready var lock_label: Label = $Layout/BenchPanel/BenchArea/LockLabel
@onready var readout: Label = $Layout/BenchPanel/Readout
@onready var mode_label: Label = $Layout/BenchPanel/ModeLabel
@onready var gauge_area: Control = $Layout/GaugePanel/GaugeArea
@onready var gauge_view: PartView = $Layout/GaugePanel/GaugeArea/PartView
@onready var gauge_hint: Label = $Layout/GaugePanel/GaugeArea/GaugeHint
@onready var fit_label: Label = $Layout/GaugePanel/FitLabel
@onready var ok_button: Button = $Layout/GaugePanel/OkButton
@onready var scrap_button: Button = $Layout/GaugePanel/ScrapButton
@onready var tool_input: ToolInput = $ToolInput
@onready var drag_ghost: Label = $DragGhost

var params: GameParams
## 在庫。Game の配列をそのまま共有する(取り出すと Game 側からも減って見える)
var stock: Array[Part] = []
## 着手中の部品(作業台かゲージのどちらかにある)。無ければ null
var current: Part
## true なら current はゲージの上(検品中)
var on_gauge := false
var active := false
## 時間ロックの残り(秒)
var lock_left := 0.0

var _dragging := false
## ドラッグ中にマウスへ付いてくる、部品の半透明の写し
var drag_view: PartView

## ドラッグ中の写しの不透明度と、元の場所に残る部品の不透明度
const DRAG_GHOST_ALPHA := 0.6
const DRAG_SOURCE_ALPHA := 0.25
## 落とせる場所にマウスが乗ったときの枠の明るさ
const DROP_HIGHLIGHT := Color(1.6, 1.6, 1.3)


func _ready() -> void:
	drag_view = PartView.new()
	drag_view.name = "DragView"
	drag_view.visible = false
	drag_view.show_outline = false
	drag_view.modulate = Color(1, 1, 1, DRAG_GHOST_ALPHA)
	add_child(drag_view)
	move_child(drag_ghost, -1)  # 写しの説明文は写しより手前に描く
	tool_input.enabled = false
	tool_input.tool_action.connect(apply_tool)
	bench_area.gui_input.connect(_on_bench_input)
	gauge_area.gui_input.connect(_on_gauge_input)
	ok_button.pressed.connect(confirm_ok)
	scrap_button.pressed.connect(scrap)
	drag_ghost.visible = false
	lock_label.text = ""
	bench_view.visible = false
	gauge_view.visible = false
	gauge_view.show_outline = false


## 工程を始める。在庫が空ならすぐ all_done を出す
func begin(p_params: GameParams, p_stock: Array[Part]) -> void:
	params = p_params
	stock = p_stock
	current = null
	on_gauge = false
	lock_left = 0.0
	_dragging = false
	active = true
	_rebuild_cards()
	_refresh()
	if stock.is_empty():
		active = false
		all_done.emit()


func stop() -> void:
	active = false
	_dragging = false
	if tool_input != null:
		tool_input.enabled = false
	if drag_ghost != null:
		drag_ghost.visible = false
	if drag_view != null:
		drag_view.visible = false


func is_locked() -> bool:
	return lock_left > 0.0


## 在庫と着手中を合わせた残りの部品数
func parts_left() -> int:
	return stock.size() + (1 if current != null else 0)


## 毎フレーム Game から呼ばれる
func tick(delta: float) -> void:
	_layout_views()
	if not active:
		return
	lock_left = maxf(lock_left - delta, 0.0)
	# キーボードが効くのは「作業台に部品があり、ロック中でない」ときだけ
	tool_input.enabled = current != null and not on_gauge and not is_locked()
	_refresh()


## 在庫の index 番目の部品に着手する。着手中の部品があるときは選べない
func pick_from_stock(index: int) -> void:
	if not active or is_locked() or current != null:
		return
	if index < 0 or index >= stock.size():
		return
	current = stock[index]
	stock.remove_at(index)
	on_gauge = false
	bench_view.set_part(current)
	tool_input.setup(params, current.bar_length)
	_rebuild_cards()
	_refresh()
	part_picked.emit(current)


## 工具を使う。weld が true なら肉盛り溶接、false なら削り(ゲージに沿って均す)
func apply_tool(x: float, weld: bool) -> void:
	if not active or current == null or on_gauge or is_locked():
		return
	if weld:
		current.weld_at(x, params.weld_half_width, params.weld_amount)
	else:
		current.cut_at(x, params.cut_half_width, params.cut_step)
	bench_view.queue_redraw()
	tool_used.emit(weld)


## 作業台の部品をゲージへ置く(検品モード)
func send_to_gauge() -> void:
	if not active or current == null or on_gauge or is_locked():
		return
	on_gauge = true
	gauge_view.set_part(current)
	_refresh()
	part_moved.emit(true)


## ゲージの部品を作業台へ戻す(ペナルティなし)
func return_to_bench() -> void:
	if not active or current == null or not on_gauge:
		return
	on_gauge = false
	_refresh()
	part_moved.emit(false)


## 検品を確定する。合格なら得点、不合格なら時間ロックして作業台へ戻る
func confirm_ok() -> void:
	if not active or current == null or not on_gauge or is_locked():
		return
	if current.is_pass():
		var done := current
		current = null
		on_gauge = false
		part_passed.emit(done)
		_after_part_gone()
	else:
		lock_left = params.fail_lock_sec
		on_gauge = false
		part_failed.emit(current)
		_refresh()


## 今の部品を捨てる。時間ロック
func scrap() -> void:
	if not active or current == null or is_locked():
		return
	var gone := current
	current = null
	on_gauge = false
	lock_left = params.scrap_lock_sec
	part_scrapped.emit(gone)
	_after_part_gone()


func _after_part_gone() -> void:
	_rebuild_cards()
	_refresh()
	if stock.is_empty():
		active = false
		tool_input.enabled = false
		all_done.emit()


## 在庫カードを作り直す。カードは小さい輪郭(赤青付き)と公差・得点
func _rebuild_cards() -> void:
	for child in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	for i in stock.size():
		grid.add_child(_make_card(stock[i], i))


func _make_card(p: Part, index: int) -> Button:
	var card := Button.new()
	card.custom_minimum_size = Vector2(140, 100)
	card.focus_mode = Control.FOCUS_NONE  # フォーカスを持つと Space で押されてしまう
	card.clip_contents = true
	var mini := PartView.new()
	mini.position = Vector2(70, 38)
	mini.length_px = 120.0
	mini.px_per_unit = 0.6
	mini.show_band = false
	mini.show_outline = false
	mini.set_part(p)
	card.add_child(mini)
	var caption := Label.new()
	caption.text = UiText.part_short(p)
	caption.position = Vector2(8, 72)
	caption.add_theme_font_size_override("font_size", 14)
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(caption)
	card.pressed.connect(pick_from_stock.bind(index))
	return card


func _on_bench_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if mb.pressed:
		_dragging = active and current != null and not on_gauge and not is_locked()
	elif _dragging:
		_dragging = false
		if gauge_area.get_global_rect().has_point(get_global_mouse_position()):
			send_to_gauge()


func _on_gauge_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if mb.pressed:
		_dragging = active and current != null and on_gauge
	elif _dragging:
		_dragging = false
		if bench_area.get_global_rect().has_point(get_global_mouse_position()):
			return_to_bench()


## 作業台とゲージの大きさに合わせて棒の表示を置き直す
func _layout_views() -> void:
	if params == null:
		return
	var s := bench_area.size
	bench_view.position = s * 0.5
	bench_view.length_px = clampf(s.x - 60.0, 200.0, 900.0)
	bench_view.px_per_unit = clampf((s.y * 0.5 - 24.0) / (params.material_radius + 12.0), 0.5, 4.0)
	var g := gauge_area.size
	gauge_view.position = g * 0.5
	gauge_view.length_px = maxf(g.x - 30.0, 100.0)
	gauge_view.px_per_unit = clampf((g.y * 0.5 - 16.0) / (params.material_radius + 12.0), 0.3, 1.6)


func _refresh() -> void:
	var locked := is_locked()
	var on_bench := current != null and not on_gauge
	var weld_mode := Input.is_key_pressed(KEY_SHIFT)

	bench_view.visible = on_bench
	gauge_view.visible = current != null and on_gauge
	gauge_hint.visible = not gauge_view.visible
	gauge_hint.text = "UI_GAUGE_HINT" if on_bench else ""

	if on_bench:
		bench_view.cursor_x = tool_input.cursor_x
		bench_view.cursor_cut_half_width = params.cut_half_width
		bench_view.cursor_weld_half_width = params.weld_half_width
		bench_view.cursor_weld_mode = weld_mode
		bench_view.queue_redraw()
	if gauge_view.visible:
		gauge_view.queue_redraw()

	if current == null:
		bench_info.text = "UI_PICK_HINT"
		readout.text = ""
		mode_label.text = ""
	else:
		bench_info.text = UiText.part_summary(current)
		if on_bench:
			readout.text = _readout_text()
			mode_label.text = "UI_MODE_WELD" if weld_mode else "UI_MODE_CUT"
		else:
			readout.text = "UI_GAUGE_BACK_HINT"
			mode_label.text = ""

	if current != null and on_gauge:
		if current.is_pass():
			fit_label.text = "UI_FITS"
			fit_label.modulate = Color("5cf2b0")
		else:
			fit_label.text = "UI_NOT_FIT"
			fit_label.modulate = Color("ff5a3c")
	else:
		fit_label.text = ""

	ok_button.disabled = locked or current == null or not on_gauge
	scrap_button.disabled = locked or current == null
	for card in grid.get_children():
		(card as Button).disabled = locked or current != null
	lock_label.text = "%s  %.1f" % [UiText.t("UI_LOCKED"), lock_left] if locked else ""

	_refresh_drag()


## ドラッグ中の見た目: 部品の半透明の写しがマウスに付いてきて、元の場所の部品は薄くなる。
## 落とせる場所(作業台から掴んだならゲージ、ゲージから掴んだなら作業台)に乗ると枠が明るくなる
func _refresh_drag() -> void:
	var dragging := _dragging and current != null
	var mouse := get_local_mouse_position()
	drag_view.visible = dragging
	drag_ghost.visible = dragging
	bench_view.modulate.a = DRAG_SOURCE_ALPHA if dragging and not on_gauge else 1.0
	gauge_view.modulate.a = DRAG_SOURCE_ALPHA if dragging and on_gauge else 1.0
	gauge_area.self_modulate = Color.WHITE
	bench_area.self_modulate = Color.WHITE
	if not dragging:
		return
	if drag_view.part != current:
		drag_view.set_part(current)
	# 作業台の半分の大きさで描く(画面を覆いすぎないように)
	drag_view.length_px = bench_view.length_px * 0.5
	drag_view.px_per_unit = bench_view.px_per_unit * 0.5
	drag_view.position = mouse
	drag_view.queue_redraw()
	drag_ghost.text = UiText.part_short(current)
	drag_ghost.position = mouse + Vector2(-drag_view.length_px * 0.5, (current.initial_radius + 6.0) * drag_view.px_per_unit)
	var drop_area := bench_area if on_gauge else gauge_area
	if drop_area.get_global_rect().has_point(get_global_mouse_position()):
		drop_area.self_modulate = DROP_HIGHLIGHT


## カーソル位置の読み出し「X 68.8   R 30.8   33.7 - 36.7   2.9 細すぎ」
func _readout_text() -> String:
	var x := tool_input.cursor_x
	var r := current.radius_at(x)
	var hi := current.target_at(x)
	var lo := hi - current.tolerance
	var verdict := UiText.t("UI_OK")
	if r > hi + Part.EPS:
		verdict = "%.1f %s" % [r - hi, UiText.t("UI_TOO_THICK")]
	elif r < lo - Part.EPS:
		verdict = "%.1f %s" % [lo - r, UiText.t("UI_TOO_THIN")]
	return "X %.1f      R %.1f      %s %.1f - %.1f      %s" % [x, r, UiText.t("UI_GAUGE"), lo, hi, verdict]
