class_name ToolInput
extends Node
## 後工程の工具入力(キーボードのみ)。
##   ← / →(または A / D) : カーソルを棒の長さ方向に動かす
##   Space(または Z)     : カーソル位置を削る。Shift を押しながらなら肉盛り溶接
##
## カーソルは「押した瞬間に cursor_tap_step 動き、押し続けると key_repeat_delay 後から
## cursor_speed で連続移動」する。短く押して微調整、長押しで大きく移動。
## 工具キーも同じ考えで、押した瞬間に 1 打、押し続けると連打になる。
## 難しさの源は「カーソルを狙った位置に止める」「Shift の切り替え」「連打の行き過ぎ」。運の要素はない。
##
## キーリピートは OS の設定に依存させず、ここで実装する。
## 物理キーコードで判定するので、キーボード配列やブラウザの違いに影響されない。
##
## 使い方: シーンに置いて setup() し、tool_action を Part.cut_at / Part.weld_at につなぐ。
## 検品中など入力を無効にしたいときは enabled = false にする(押しっぱなしも解除される)。

## カーソル位置 x に対する操作。weld が true なら盛る、false なら削る
signal tool_action(x: float, weld: bool)
## カーソルが動いた
signal cursor_moved(x: float)

const LEFT_KEYS: Array[Key] = [KEY_LEFT, KEY_A]
const RIGHT_KEYS: Array[Key] = [KEY_RIGHT, KEY_D]
const TOOL_KEYS: Array[Key] = [KEY_SPACE, KEY_Z]

var params: GameParams
## 棒の全長(カーソルの可動範囲 0 〜 bar_length)
var bar_length: float = 100.0
## カーソル位置(長さ単位)
var cursor_x: float = 0.0
var enabled: bool = true:
	set(value):
		enabled = value
		if not enabled:
			release()

var _dir: int = 0
var _dir_key: Key = KEY_NONE
var _dir_timer: float = 0.0
var _tool_key: Key = KEY_NONE
var _tool_timer: float = 0.0
## 直近のキーイベントが持っていた Shift 修飾の状態。
## ブラウザの合成入力など、Shift 単体の keydown が来ない環境では Input.is_key_pressed が
## 拾えないので、イベントの shift_pressed も併せて見る
var _shift_from_event: bool = false


func setup(p_params: GameParams, p_bar_length: float, start_x: float = -1.0) -> void:
	params = p_params
	bar_length = p_bar_length
	cursor_x = bar_length * 0.5 if start_x < 0.0 else clampf(start_x, 0.0, bar_length)
	release()


## 移動方向を外から与える(-1 / 0 / +1)。別の入力やテストから使う
func set_direction(dir: int) -> void:
	if dir == 0:
		_dir = 0
		_dir_key = KEY_NONE
		return
	_start_move(signi(dir), KEY_NONE)


## 工具を 1 打だけ使う(外部入力やテスト用)
func fire_tool(weld: bool) -> void:
	tool_action.emit(cursor_x, weld)


func _input(event: InputEvent) -> void:
	# UI に消費されるイベントも含めて、Shift 修飾の最新状態を追いかける
	var key := event as InputEventKey
	if key != null:
		_shift_from_event = key.shift_pressed


func _unhandled_input(event: InputEvent) -> void:
	if not enabled or params == null:
		return
	var key := event as InputEventKey
	if key == null or key.echo:
		return
	var pk := key.physical_keycode
	var handled := false
	if LEFT_KEYS.has(pk):
		handled = true
		if key.pressed:
			_start_move(-1, pk)
		elif pk == _dir_key:
			set_direction(0)
	elif RIGHT_KEYS.has(pk):
		handled = true
		if key.pressed:
			_start_move(1, pk)
		elif pk == _dir_key:
			set_direction(0)
	elif TOOL_KEYS.has(pk):
		handled = true
		if key.pressed:
			_tool_key = pk
			_tool_timer = params.key_repeat_delay
			_fire()
		elif pk == _tool_key:
			_tool_key = KEY_NONE
	if handled and key.pressed:
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not enabled or params == null:
		return
	# カーソルの連続移動(遅延のあとは毎フレーム速度ぶん動く)
	if _dir != 0:
		_dir_timer -= delta
		if _dir_timer <= 0.0:
			_move_cursor(float(_dir) * params.cursor_speed * delta)
	# 工具の連打
	if _tool_key != KEY_NONE:
		_tool_timer -= delta
		var guard := 0
		while _tool_timer <= 0.0 and guard < 32:
			_fire()
			_tool_timer += maxf(params.key_repeat_interval, 0.001)
			guard += 1


## 押しっぱなしを解除する(ウィンドウのフォーカスが外れたときなども呼ぶ)
func release() -> void:
	_dir = 0
	_dir_key = KEY_NONE
	_dir_timer = 0.0
	_tool_key = KEY_NONE
	_tool_timer = 0.0


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		release()


func _start_move(dir: int, key: Key) -> void:
	_dir = dir
	_dir_key = key
	_dir_timer = params.key_repeat_delay if params != null else 0.25
	_move_cursor(float(dir) * (params.cursor_tap_step if params != null else 1.0))


func _move_cursor(dx: float) -> void:
	var nx := clampf(cursor_x + dx, 0.0, bar_length)
	if not is_equal_approx(nx, cursor_x):
		cursor_x = nx
		cursor_moved.emit(cursor_x)


func _fire() -> void:
	# Shift は発火のたびに見る。押しっぱなしの途中で Shift を押すと削る→盛るに切り替わる
	var weld := Input.is_key_pressed(KEY_SHIFT) or _shift_from_event
	tool_action.emit(cursor_x, weld)
