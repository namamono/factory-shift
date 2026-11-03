class_name SectionKeyInput
extends Node
## 後工程の数字キー入力。数字キー 1〜0 を区間 0〜9 に対応させ、
## Shift を押しながらなら「盛る」、そうでなければ「削る」として section_action を出す。
##
## キーリピートは OS の設定に依存させず、ここで実装する
## (開始までの遅延と間隔は GameParams の key_repeat_delay / key_repeat_interval)。
## 物理キーコードで判定するので、キーボード配列やブラウザの違いに影響されない。
##
## 使い方: シーンに置いて params を渡し、section_action を Part.cut_step / Part.weld につなぐ。
## 検品中など入力を無効にしたいときは enabled = false にする(押しっぱなしも解除される)。

## 区間 index に対する操作。weld が true なら盛る、false なら削る
signal section_action(index: int, weld: bool)

## 数字キーの物理キーコード。配列の添字がそのまま区間番号
const KEYS: Array[Key] = [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0]

var params: GameParams
## 対象の区間数(これ以上の番号のキーは無視する)
var section_count: int = 10
var enabled: bool = true:
	set(value):
		enabled = value
		if not enabled:
			release()

var _held_key: Key = KEY_NONE
var _held_index: int = -1
var _timer: float = 0.0
## 直近のキーイベントが持っていた Shift 修飾の状態。
## ブラウザの合成入力など、Shift 単体の keydown が来ない環境では Input.is_key_pressed が
## 拾えないので、イベントの shift_pressed も併せて見る
var _shift_from_event: bool = false


func setup(p_params: GameParams, p_section_count: int) -> void:
	params = p_params
	section_count = p_section_count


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
	var index := KEYS.find(key.physical_keycode)
	if index < 0 or index >= section_count:
		return
	if key.pressed:
		_held_key = key.physical_keycode
		_held_index = index
		_timer = params.key_repeat_delay
		_fire()
		get_viewport().set_input_as_handled()
	elif key.physical_keycode == _held_key:
		release()


func _process(delta: float) -> void:
	if not enabled or _held_index < 0 or params == null:
		return
	_timer -= delta
	# フレームが長かった場合も、間隔ぶんだけ複数回発火させる
	var guard := 0
	while _timer <= 0.0 and guard < 32:
		_fire()
		_timer += maxf(params.key_repeat_interval, 0.001)
		guard += 1


## 押しっぱなしを解除する(ウィンドウのフォーカスが外れたときなども呼ぶ)
func release() -> void:
	_held_key = KEY_NONE
	_held_index = -1
	_timer = 0.0


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		release()


func _fire() -> void:
	# Shift は発火のたびに見る。押しっぱなしの途中で Shift を押すと削る→盛るに切り替わる
	var weld := Input.is_key_pressed(KEY_SHIFT) or _shift_from_event
	section_action.emit(_held_index, weld)
