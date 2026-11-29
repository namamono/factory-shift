class_name FrontStage
extends Control
## 前工程の画面(仮)。操作は全てマウス。
##   作業エリアで左ボタンを押している間だけ刃が棒に当たって削れる。ホイールで刃の幅を変える。
##   完成: 全長を一度は削ると押せる。部品が在庫に入り、次の素材が流れてくる。
##   パス: 素材を捨てて次へ。数秒の時間ロック。
##   SHIFT CHANGE: 後工程へ交代する。1 回だけで、戻れない。
##
## 赤青の判定色は出さない(公差の帯だけ見せる)。入っているかは目で測る。
## 進行は Game(scripts/game.gd)が持ち、ここは begin() / stop() / tick(delta) で動かされる。

## 完成した部品。Game が在庫に入れる
signal part_finished(part: Part)
## 素材をパスした
signal part_skipped
## 後工程へ交代する(確認済み)
signal shift_change_confirmed

@onready var part_label: Label = $Layout/TopRow/PartLabel
@onready var shift_button: Button = $Layout/TopRow/ShiftButton
@onready var work_area: Control = $Layout/WorkArea
@onready var view: PartView = $Layout/WorkArea/PartView
@onready var lock_label: Label = $Layout/WorkArea/LockLabel
@onready var next_view: PartView = $Layout/StatusRow/NextBox/NextView
@onready var next_label: Label = $Layout/StatusRow/NextLabel
@onready var blade_label: Label = $Layout/StatusRow/BladeLabel
@onready var cut_label: Label = $Layout/StatusRow/CutLabel
@onready var pass_button: Button = $Layout/ButtonRow/PassButton
@onready var done_button: Button = $Layout/ButtonRow/DoneButton
@onready var blade: Blade = $Blade
@onready var confirm_dialog: ConfirmationDialog = $ConfirmDialog

var params: GameParams
var generator: PartGenerator
## 今削っている部品
var part: Part
var active := false
## 時間ロックの残り(秒)。0 より大きい間は操作できない
var lock_left := 0.0
## この工程で完成させた個数(0 のまま交代しようとしたら確認を出す)
var stock_count := 0
## 残り時間。Game が毎フレーム入れる(SHIFT CHANGE の点滅に使う)
var time_left := 0.0


func _ready() -> void:
	view.show_state_colors = false
	view.blade_visible = true
	next_view.show_state_colors = false
	work_area.gui_input.connect(_on_work_area_input)
	done_button.pressed.connect(press_done)
	pass_button.pressed.connect(press_pass)
	shift_button.pressed.connect(request_shift_change)
	confirm_dialog.confirmed.connect(confirm_shift_change)
	lock_label.text = ""


## 工程を始める。最初の素材を流す
func begin(p_params: GameParams, p_generator: PartGenerator) -> void:
	params = p_params
	generator = p_generator
	lock_left = 0.0
	stock_count = 0
	active = true
	part = generator.take_next()
	blade.setup(params, part, Vector2(-10.0, params.material_radius + 10.0))
	view.set_part(part)
	next_view.set_part(generator.peek_next())
	_refresh()


func stop() -> void:
	active = false
	if blade != null:
		blade.set_cutting(false)
	confirm_dialog.hide()


func is_locked() -> bool:
	return lock_left > 0.0


## 今どれくらい強く削っているか(0〜1)。刃が金属に触れていなければ 0。切削音の強さに使う。
## 触れているだけで半分ほど、刃が速く動くほど、実際に削れているほど大きい
func cut_intensity() -> float:
	if not active or is_locked() or not blade.in_contact:
		return 0.0
	var speed := clampf(blade.velocity.length() / 80.0, 0.0, 1.0)
	var biting := 0.2 if blade.removed_in_last_step else 0.0
	return clampf(0.45 + 0.35 * speed + biting, 0.0, 1.0)


## 毎フレーム Game から呼ばれる
func tick(delta: float) -> void:
	_layout_view()
	if not active or part == null:
		return
	lock_left = maxf(lock_left - delta, 0.0)
	if is_locked():
		blade.set_cutting(false)
		blade.removed_in_last_step = false
		blade.in_contact = false
	else:
		blade.set_target(view.local_to_bar(view.get_local_mouse_position()))
		blade.step(delta)
	_refresh()


## 完成。全長を一度は削っていないと押せない
func press_done() -> void:
	if not active or is_locked() or not part.is_all_cut():
		return
	stock_count += 1
	part_finished.emit(part)
	_next_part()


## パス。素材を捨てて時間ロック
func press_pass() -> void:
	if not active or is_locked():
		return
	lock_left = params.pass_lock_sec
	part_skipped.emit()
	_next_part()


## SHIFT CHANGE ボタン。在庫が 0 のときだけ確認ダイアログを出す(戻れない操作なので)
func request_shift_change() -> void:
	if not active or is_locked():
		return
	if stock_count == 0:
		confirm_dialog.title = UiText.t("UI_SHIFT_CHANGE")
		confirm_dialog.dialog_text = UiText.t("UI_SHIFT_CHANGE_EMPTY")
		confirm_dialog.popup_centered()
	else:
		confirm_shift_change()


## 交代を確定する。削りかけの部品は捨てられる
func confirm_shift_change() -> void:
	if not active:
		return
	active = false
	blade.set_cutting(false)
	shift_change_confirmed.emit()


## デバッグ用: 今の素材を「雑に荒削りした」状態にして完成させる。
## 目標より 0.5 細い〜2.3 太い でこぼこを付け、1 か所だけ削りすぎ(溶接が要る)を作る。
## 後工程の調整を早く回すためのもので、Game がデバッグビルドの F9 キーから呼ぶ
func debug_rough_finish() -> void:
	if not active or is_locked():
		return
	for i in part.sample_count():
		part.cut_to(i, part.target[i] + 0.9 + 1.4 * sin(float(i) * 0.37))
	var gouge := part.index_range(58.0, 61.0)
	for i in range(gouge.x, gouge.y + 1):
		part.cut_to(i, part.target[i] - part.tolerance - 1.5)
	press_done()


func _next_part() -> void:
	part = generator.take_next()
	blade.set_part(part)  # 刃の位置と幅はそのまま引き継ぐ
	blade.set_cutting(false)
	view.set_part(part)
	next_view.set_part(generator.peek_next())


func _on_work_area_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not active:
		return
	match mb.button_index:
		MOUSE_BUTTON_LEFT:
			# 押している間だけ削れる。離すと刃が退避する
			blade.set_cutting(mb.pressed and not is_locked())
		MOUSE_BUTTON_WHEEL_UP:
			if mb.pressed:
				blade.adjust_width(params.blade_width_wheel_step)
		MOUSE_BUTTON_WHEEL_DOWN:
			if mb.pressed:
				blade.adjust_width(-params.blade_width_wheel_step)


## 作業エリアの大きさに合わせて棒の表示を置き直す
func _layout_view() -> void:
	var s := work_area.size
	view.position = s * 0.5
	view.length_px = clampf(s.x - 220.0, 200.0, 1000.0)
	if params != null:
		view.px_per_unit = clampf((s.y * 0.5 - 30.0) / (params.material_radius + 14.0), 0.5, 4.0)


func _refresh() -> void:
	var locked := is_locked()
	view.blade_pos = blade.position
	view.blade_target = blade.target
	view.blade_half_width = blade.half_width
	view.blade_cutting = blade.is_cutting
	view.queue_redraw()

	part_label.text = "%s:  %s" % [UiText.t("UI_THIS_PART"), UiText.part_summary(part)]
	next_label.text = "%s:  %s" % [UiText.t("UI_NEXT"), UiText.part_summary(generator.peek_next())]
	blade_label.text = "%s  %.1f" % [UiText.t("UI_BLADE_WIDTH"), blade.half_width * 2.0]
	cut_label.text = "%s  %d%%" % [UiText.t("UI_CUT_PROGRESS"), int(floor(part.cut_ratio() * 100.0))]

	var can_finish := part.is_all_cut()
	done_button.disabled = locked or not can_finish
	done_button.text = "UI_DONE" if can_finish else "%s\n(%s)" % [UiText.t("UI_DONE"), UiText.t("UI_DONE_HINT")]
	pass_button.disabled = locked
	shift_button.disabled = locked
	lock_label.text = "%s  %.1f" % [UiText.t("UI_LOCKED"), lock_left] if locked else ""

	# 黄色は SHIFT CHANGE の色。残り時間が少なくなったら点滅させて切り替え忘れを防ぐ
	var warn := time_left < params.shift_warn_sec and fmod(Time.get_ticks_msec() / 1000.0, 0.8) < 0.4
	shift_button.modulate = Color.WHITE if warn else Color("ffc233")
