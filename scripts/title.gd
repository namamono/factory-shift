class_name TitleScreen
extends Control
## タイトル画面(仮)。遊び方の説明、シード入力、開始、言語切替。

## 開始が押された。seed_value が負なら毎回ランダム
signal start_requested(seed_value: int)
signal language_toggle_requested

@onready var seed_edit: LineEdit = $Center/Box/SeedRow/SeedEdit
@onready var start_button: Button = $Center/Box/StartButton
@onready var lang_button: Button = $Center/Box/LangButton


func _ready() -> void:
	start_button.pressed.connect(_on_start)
	seed_edit.text_submitted.connect(func(_text: String) -> void: _on_start())
	lang_button.pressed.connect(func() -> void: language_toggle_requested.emit())


## 言語切替ボタンを出すか(Web で日本語フォントが無いときは隠す)
func set_language_available(available: bool) -> void:
	lang_button.visible = available


func _on_start() -> void:
	start_requested.emit(parse_seed(seed_edit.text))


## 入力欄の文字列をシードにする。空欄は -1(ランダム)、数字はそのまま、それ以外は文字列のハッシュ。
## 友人と同じ言葉を入れれば同じ部品の列で遊べる
static func parse_seed(text: String) -> int:
	var s := text.strip_edges()
	if s == "":
		return -1
	if s.is_valid_int():
		return absi(s.to_int()) & 0x7FFFFFFF
	return s.hash() & 0x7FFFFFFF
