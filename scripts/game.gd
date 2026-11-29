extends Control
## ゲーム全体の進行(メインシーンのルート)。
## タイトル → 前工程 → 後工程 → リザルト の状態を持ち、180 秒の制限時間を両工程で共有する。
##
## 各画面は子シーン(title / front_stage / back_stage / result)で、ここからは
## begin() / stop() / tick(delta) を呼び、結果はシグナルで受け取る。
## 画面の見た目を作り直すときは、各シーンのノード配置を変えるだけでよい(スクリプトが見ているノード名は変えない)。

enum State { TITLE, FRONT, BACK, RESULT }

## 日本語を含むフォントの置き場所。どれかがあれば全体の既定フォントにする。
## Web 版は端末のフォントを使えないので、これが無いと日本語は表示できない
const FONT_PATHS: Array[String] = [
	"res://assets/fonts/main.ttf", "res://assets/fonts/main.otf", "res://assets/fonts/main.woff2"]

@export var params: GameParams

@onready var hud: Control = $Margin/Layout/Hud
@onready var stage_label: Label = $Margin/Layout/Hud/StageLabel
@onready var time_label: Label = $Margin/Layout/Hud/TimeBox/TimeLabel
@onready var time_bar: ProgressBar = $Margin/Layout/Hud/TimeBox/TimeBar
@onready var counter_label: Label = $Margin/Layout/Hud/CounterLabel
@onready var title_screen: TitleScreen = $Margin/Layout/Screens/Title
@onready var front: FrontStage = $Margin/Layout/Screens/FrontStage
@onready var back: BackStage = $Margin/Layout/Screens/BackStage
@onready var result_screen: ResultScreen = $Margin/Layout/Screens/Result
@onready var sfx: Sfx = $Sfx

## 残り時間がこの秒数を切った瞬間に警告音を鳴らす
const WARNING_TIMES: Array[float] = [30.0, 10.0]

var state: State = State.TITLE
var generator: PartGenerator
## 残り時間(秒)。前工程と後工程で共有する
var time_left := 0.0
var score := 0
## 前工程で完成させた個数
var made := 0
## 検品に合格した個数
var passed := 0
## 後工程で破棄した個数
var scrapped := 0
## 前工程で作った在庫。後工程はこの配列から部品を取り出す
var stock: Array[Part] = []

var _has_custom_font := false


func _ready() -> void:
	if params == null:
		params = GameParams.new()
	_apply_theme()
	_apply_saved_locale()
	title_screen.start_requested.connect(start_game)
	title_screen.language_toggle_requested.connect(toggle_language)
	title_screen.set_language_available(_can_show_japanese())
	front.part_finished.connect(_on_part_finished)
	front.shift_change_confirmed.connect(_on_shift_change)
	back.part_passed.connect(_on_part_passed)
	back.part_scrapped.connect(_on_part_scrapped)
	back.all_done.connect(finish)
	result_screen.retry_requested.connect(_on_retry_requested)
	result_screen.title_requested.connect(go_to_title)
	_connect_sounds()
	_set_state(State.TITLE)


func _process(delta: float) -> void:
	match state:
		State.FRONT:
			advance_time(delta)
			if state == State.FRONT:
				front.time_left = time_left
				front.tick(delta)
		State.BACK:
			advance_time(delta)
			if state == State.BACK:
				back.tick(delta)
	_update_loop_sounds()
	_update_hud()


func _unhandled_input(event: InputEvent) -> void:
	# デバッグビルドのみ: 前工程で F9 を押すと、今の素材を荒削り済みにして完成させる(後工程の調整用)。
	# エクスポートしたリリース版では効かない
	if not OS.is_debug_build():
		return
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode == KEY_F9 and state == State.FRONT:
		front.debug_rough_finish()


## 新しいゲームを始める。p_seed が負なら毎回ランダム
func start_game(p_seed: int = -1) -> void:
	generator = PartGenerator.new(params, p_seed)
	time_left = params.time_limit_sec
	score = 0
	made = 0
	passed = 0
	scrapped = 0
	stock.clear()
	back.stop()
	_set_state(State.FRONT)
	front.begin(params, generator)


## 時間を進める。0 になったら終了する(テストからも呼ぶ)
func advance_time(delta: float) -> void:
	if state != State.FRONT and state != State.BACK:
		return
	var before := time_left
	time_left = maxf(time_left - delta, 0.0)
	if time_left <= 0.0:
		finish()
		return
	for threshold in WARNING_TIMES:
		if before > threshold and time_left <= threshold:
			sfx.play("warning")


## ゲームを終えてリザルトへ。時間切れのほか、後工程で部品が無くなったときにも呼ばれる。
## 加工中・未処理の部品は 0 点
func finish() -> void:
	if state != State.FRONT and state != State.BACK:
		return
	var timed_out := time_left <= 0.0
	var left_in_stock := stock.size() + (1 if back.current != null else 0)
	if state == State.FRONT:
		left_in_stock = stock.size()
	front.stop()
	back.stop()
	var best := SaveData.load_best()
	var new_best := score > best
	if new_best:
		SaveData.save_best(score)
		best = score
	result_screen.show_result({
		"score": score, "made": made, "passed": passed, "scrapped": scrapped,
		"left": left_in_stock, "seed": generator.seed_value,
		"best": best, "new_best": new_best, "timed_out": timed_out,
	})
	sfx.stop_loops()
	sfx.play("time_up" if timed_out else "result")
	_set_state(State.RESULT)


func go_to_title() -> void:
	front.stop()
	back.stop()
	_set_state(State.TITLE)


## 英語と日本語を切り替えて保存する
func toggle_language() -> void:
	if not _can_show_japanese():
		return
	var next := "en" if TranslationServer.get_locale().begins_with("ja") else "ja"
	TranslationServer.set_locale(next)
	SaveData.save_locale(next)


func _on_part_finished(part: Part) -> void:
	stock.append(part)
	made += 1


func _on_shift_change() -> void:
	front.stop()
	_set_state(State.BACK)
	back.begin(params, stock)  # 在庫が 0 ならここで all_done が出てリザルトへ進む


func _on_part_passed(part: Part) -> void:
	score += part.score
	passed += 1


func _on_part_scrapped(_part: Part) -> void:
	scrapped += 1


func _on_retry_requested(same_seed: bool) -> void:
	start_game(generator.seed_value if same_seed and generator != null else -1)


## 効果音のきっかけをまとめてつなぐ。音の名前と置き場所は scripts/sfx.gd を参照
func _connect_sounds() -> void:
	front.part_finished.connect(func(_part: Part) -> void: sfx.play("done"))
	front.part_skipped.connect(func() -> void: sfx.play("pass"))
	front.shift_change_confirmed.connect(func() -> void: sfx.play("shift_change"))
	back.part_picked.connect(func(_part: Part) -> void: sfx.play("pick"))
	# 連打したときに機械的に聞こえないよう、1 打ごとに高さを少しだけ変える(音だけの変化で、判定には影響しない)
	back.tool_used.connect(func(weld: bool) -> void:
		sfx.play("weld" if weld else "shave", randf_range(0.94, 1.06)))
	back.part_moved.connect(func(_to_gauge: bool) -> void: sfx.play("gauge"))
	back.part_passed.connect(func(_part: Part) -> void: sfx.play("ok_pass"))
	back.part_failed.connect(func(_part: Part) -> void: sfx.play("ok_fail"))
	back.part_scrapped.connect(func(_part: Part) -> void: sfx.play("scrap"))
	for screen: Node in [title_screen, result_screen]:
		for button in screen.find_children("*", "BaseButton", true, false):
			(button as BaseButton).pressed.connect(func() -> void: sfx.play("click"))


## 鳴らし続ける音の強さを毎フレーム決める。
## 切削音は刃が金属に触れている間ずっと鳴り、刃が速いほど、削れているほど大きくなる。
## 高さはほとんど変えない(大きく動かすと鳴き声のように聞こえる)
func _update_loop_sounds() -> void:
	if state == State.FRONT:
		var intensity := front.cut_intensity()
		sfx.set_loop("cut_loop", intensity, 0.97 + 0.08 * intensity)
		sfx.set_loop("motor_loop", 0.0 if front.is_locked() else 1.0)
	else:
		sfx.stop_loops()


func _set_state(next: State) -> void:
	state = next
	title_screen.visible = state == State.TITLE
	front.visible = state == State.FRONT
	back.visible = state == State.BACK
	result_screen.visible = state == State.RESULT
	hud.visible = state == State.FRONT or state == State.BACK


func _update_hud() -> void:
	if not hud.visible:
		return
	time_label.text = UiText.time_text(time_left)
	time_bar.max_value = params.time_limit_sec
	time_bar.value = time_left
	if state == State.FRONT:
		stage_label.text = "1/2  " + UiText.t("UI_FRONT_STAGE")
		counter_label.text = "%s  %d" % [UiText.t("UI_MADE"), made]
	else:
		stage_label.text = "2/2  " + UiText.t("UI_BACK_STAGE")
		counter_label.text = "%s  %d      %s  %d" % [
			UiText.t("UI_PARTS_LEFT"), back.parts_left(), UiText.t("UI_SCORE"), score]


## 全体の既定フォントと文字サイズ。assets/fonts/main.* があればそれを使う
func _apply_theme() -> void:
	var th := Theme.new()
	th.default_font_size = 18
	for font_path in FONT_PATHS:
		if ResourceLoader.exists(font_path):
			th.default_font = load(font_path)
			_has_custom_font = true
			break
	# 仮の見た目: 画面モックの配色で、角丸なしの枠だけ付ける(ボタンやカードの境目が分かるように)。
	# 本番の見た目は Theme リソースを作ってこのノードの theme に差し替える
	th.set_stylebox("normal", "Button", _flat_box(Color("1d2126"), Color("59636f")))
	th.set_stylebox("hover", "Button", _flat_box(Color("2a3038"), Color("9ba7b4")))
	th.set_stylebox("pressed", "Button", _flat_box(Color("343b44"), Color("e8ecef")))
	th.set_stylebox("disabled", "Button", _flat_box(Color("181b1f"), Color("2a3038")))
	th.set_stylebox("panel", "Panel", _flat_box(Color("1d2126"), Color("343b44")))
	th.set_color("font_disabled_color", "Button", Color("76828f"))
	theme = th


func _flat_box(bg: Color, border: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(1)
	box.set_content_margin_all(8.0)
	return box


## 日本語を表示できるか。デスクトップは端末のフォントで補えるが、Web は同梱フォントが必要
func _can_show_japanese() -> bool:
	return _has_custom_font or not OS.has_feature("web")


func _apply_saved_locale() -> void:
	if not _can_show_japanese():
		TranslationServer.set_locale("en")
		return
	var saved := SaveData.load_locale()
	if saved != "":
		TranslationServer.set_locale(saved)
