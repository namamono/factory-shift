class_name ResultScreen
extends Control
## リザルト画面(仮)。スコア、内訳、シード、ベスト、リトライ、結果のシェア。

## もう一度。same_seed が true なら同じシード(同じ部品の列)で始める
signal retry_requested(same_seed: bool)
signal title_requested

## シェア文に入れるゲームのページ
const GAME_URL := "https://tengan60.itch.io/factory-shift"
## X の投稿画面を開く URL。text に入れた文章が入力済みの状態で開く。
## 開くだけで、投稿するかどうかは本人が画面で決める
const SHARE_INTENT_URL := "https://x.com/intent/post?text="
const SHARE_HASHTAGS := "#GameOff #FactoryShift"

@onready var headline: Label = $Center/Box/Headline
@onready var score_label: Label = $Center/Box/ScoreLabel
@onready var detail_label: Label = $Center/Box/DetailLabel
@onready var best_label: Label = $Center/Box/BestLabel
@onready var seed_label: Label = $Center/Box/SeedLabel
@onready var retry_button: Button = $Center/Box/Buttons/RetryButton
@onready var same_seed_button: Button = $Center/Box/Buttons/SameSeedButton
@onready var title_button: Button = $Center/Box/Buttons/TitleButton
@onready var share_button: Button = $Center/Box/ShareRow/ShareButton

var _data: Dictionary = {}


func _ready() -> void:
	retry_button.pressed.connect(func() -> void: retry_requested.emit(false))
	same_seed_button.pressed.connect(func() -> void: retry_requested.emit(true))
	title_button.pressed.connect(func() -> void: title_requested.emit())
	# Web 版では新しいタブ、Windows 版では既定のブラウザで開く
	share_button.pressed.connect(func() -> void: OS.shell_open(share_url()))


## Game.finish() が渡す結果を表示する
func show_result(data: Dictionary) -> void:
	_data = data
	_refresh()


## SNS に貼る文章。今の表示言語で、スコアとシードを入れる。
## 同じシードなら同じ部品の列になるので、読んだ人が同じ条件で挑戦できる
func share_text() -> String:
	if _data.is_empty():
		return ""
	var line := UiText.t("UI_SHARE_TEXT") % [_data["score"], _data["seed"]]
	return "%s\n%s\n%s" % [line, GAME_URL, SHARE_HASHTAGS]


## share_text() を入力済みにした投稿画面の URL。改行や # は URL に置けないので符号化する
func share_url() -> String:
	return SHARE_INTENT_URL + share_text().uri_encode()


func _notification(what: int) -> void:
	# 言語を切り替えたときに、組み立てた文字列を作り直す
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh()


func _refresh() -> void:
	if _data.is_empty():
		return
	headline.text = "UI_TIME_UP" if _data["timed_out"] else "UI_RESULT"
	score_label.text = "%s  %d" % [UiText.t("UI_SCORE"), _data["score"]]
	detail_label.text = "%s %d    %s %d    %s %d    %s %d" % [
		UiText.t("UI_MADE"), _data["made"], UiText.t("UI_PASSED_COUNT"), _data["passed"],
		UiText.t("UI_SCRAPPED"), _data["scrapped"], UiText.t("UI_STOCK_LEFT"), _data["left"]]
	var best_text := "%s  %d" % [UiText.t("UI_BEST"), _data["best"]]
	if _data["new_best"]:
		best_text += "    " + UiText.t("UI_NEW_BEST")
	best_label.text = best_text
	seed_label.text = "%s  %d" % [UiText.t("UI_SEED"), _data["seed"]]
