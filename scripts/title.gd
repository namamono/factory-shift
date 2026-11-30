class_name TitleScreen
extends Control
## タイトル画面(仮)。遊び方の説明、シード入力、開始、言語切替。

## 開始が押された。seed_value が負なら毎回ランダム
signal start_requested(seed_value: int)
signal language_toggle_requested

@onready var seed_edit: LineEdit = $Center/Box/SeedRow/SeedEdit
@onready var start_button: Button = $Center/Box/StartButton
@onready var lang_button: Button = $Center/Box/LangButton

## Web 版でブラウザのイベントを受け取るコールバック。変数に持ち続けないと解放されて呼ばれなくなる
var _web_keydown_cb: JavaScriptObject
var _web_paste_cb: JavaScriptObject


func _ready() -> void:
	start_button.pressed.connect(_on_start)
	seed_edit.text_submitted.connect(func(_text: String) -> void: _on_start())
	lang_button.pressed.connect(func() -> void: language_toggle_requested.emit())
	if OS.has_feature("web"):
		_setup_web_paste()


## 貼り付けられた文字列をシード欄に入れる。
## 入力中ならカーソル位置に挿入(選択範囲は置き換え)、入力中でなければ全体を置き換える
func paste_into_seed(text: String) -> void:
	var clean := clean_pasted(text)
	if clean == "":
		return
	if seed_edit.is_editing():
		if seed_edit.has_selection():
			seed_edit.delete_text(seed_edit.get_selection_from_column(), seed_edit.get_selection_to_column())
		seed_edit.insert_text_at_caret(clean)
	else:
		seed_edit.text = clean.left(seed_edit.max_length) if seed_edit.max_length > 0 else clean
		seed_edit.caret_column = seed_edit.text.length()


## 貼り付けられた文字列から、最初の 1 行だけを取り出して前後の空白を落とす
static func clean_pasted(text: String) -> String:
	var first_line := text.replace("\r", "\n").strip_edges().split("\n")[0]
	return first_line.replace("\t", " ").strip_edges()


## Web 版の貼り付け対応。
## Godot の Web 版はキー入力のたびにブラウザの既定動作を止めるので、Ctrl+V を押しても
## ブラウザの貼り付け(paste イベント)が起きない。代わりに使うクリップボード読み取り API は
## itch.io のような埋め込み枠の中では拒否される。
## そこで、タイトル画面で Ctrl+V(Mac は Cmd+V)が押されたときだけ Godot より先に受け取って
## Godot へ渡さず、ブラウザに貼り付けを起こさせて、その中身をシード欄へ入れる
func _setup_web_paste() -> void:
	var window := JavaScriptBridge.get_interface("window")
	if window == null:
		return
	_web_keydown_cb = JavaScriptBridge.create_callback(_on_web_keydown)
	_web_paste_cb = JavaScriptBridge.create_callback(_on_web_paste)
	# 第 3 引数 true: 画面側(canvas)の処理より先に呼ばれる
	window.addEventListener("keydown", _web_keydown_cb, true)
	window.addEventListener("paste", _web_paste_cb, true)


func _on_web_keydown(args: Array) -> void:
	if not is_visible_in_tree():
		return
	var event: JavaScriptObject = args[0]
	if (event.ctrlKey or event.metaKey) and str(event.key).to_lower() == "v":
		event.stopPropagation()  # Godot には渡さない。既定動作(貼り付け)は止めない


func _on_web_paste(args: Array) -> void:
	if not is_visible_in_tree():
		return
	var event: JavaScriptObject = args[0]
	if event.clipboardData == null:
		return
	var text := str(event.clipboardData.getData("text"))
	event.preventDefault()  # ブラウザ側の隠し入力欄に文字が入らないようにする
	paste_into_seed(text)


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
