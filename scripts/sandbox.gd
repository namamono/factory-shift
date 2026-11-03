extends Node2D
## コア機能の検証用サンドボックス。本番の画面ではない。
## 1 本の棒を、前工程の操作(マウス)と後工程の操作(キーボードのカーソルと工具)の両方で加工できる。
## コア API(Part / PartGenerator / Blade / ToolInput / PartView)の使い方の実例を兼ねる。
##
## 操作:
##   マウス移動          刃を動かす(X=長さ方向、Y=切り込みの深さ。軸に近いほど深い)
##   左ボタン押しっぱなし  刃が棒に当たって削れる
##   マウスホイール       刃の幅を変える(上で広く、下で狭く)
##   ← → / A D           後工程のカーソルを動かす(短く押すと少し、長押しで連続移動)
##   Space / Z           カーソル位置を削る(長押しで連打)
##   Shift + Space       カーソル位置に肉盛り溶接(山なりに広がる)
##   Tab                 赤青の判定色の表示を切り替える(前工程の見え方 = 帯だけ)
##   Enter / N           次の素材を流す
##   R                   同じシードで最初からやり直す

@export var params: GameParams
## 負の値なら毎回ランダム
@export var seed_value: int = -1

@onready var view: PartView = $PartView
@onready var blade: Blade = $Blade
@onready var tool_input: ToolInput = $ToolInput
@onready var info: Label = $Info

var generator: PartGenerator
var part: Part
var cut_count := 0
var tool_count := 0


func _ready() -> void:
	if params == null:
		params = GameParams.new()
	_restart(seed_value)
	tool_input.tool_action.connect(_on_tool_action)
	blade.cut.connect(func(_x: float, _r: float) -> void: cut_count += 1)


func _restart(p_seed: int) -> void:
	generator = PartGenerator.new(params, p_seed)
	_next_part()


func _next_part() -> void:
	part = generator.take_next()
	cut_count = 0
	tool_count = 0
	view.set_part(part)
	tool_input.setup(params, part.bar_length)
	blade.setup(params, part, Vector2(-10.0, params.material_radius + 10.0))


func _process(delta: float) -> void:
	var local := view.to_local(get_global_mouse_position())
	blade.set_target(view.local_to_bar(local))
	blade.step(delta)
	view.queue_redraw()
	queue_redraw()
	_update_info()


func _unhandled_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null:
		match mb.button_index:
			MOUSE_BUTTON_LEFT:
				blade.set_cutting(mb.pressed)
			MOUSE_BUTTON_WHEEL_UP:
				if mb.pressed:
					blade.adjust_width(params.blade_width_wheel_step)
			MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					blade.adjust_width(-params.blade_width_wheel_step)
		return
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo:
		match key.keycode:
			KEY_ENTER, KEY_KP_ENTER, KEY_N:
				_next_part()
			KEY_R:
				_restart(generator.seed_value)
			KEY_TAB:
				view.show_state_colors = not view.show_state_colors
				view.queue_redraw()


func _on_tool_action(x: float, weld: bool) -> void:
	tool_count += 1
	if weld:
		part.weld_at(x, params.weld_half_width, params.weld_amount)
	else:
		part.cut_at(x, params.cut_half_width, params.cut_step)
	view.queue_redraw()


func _draw() -> void:
	if part == null:
		return
	# 前工程の刃(三角)と目標(マウス位置、小さい丸)
	var p := view.position + view.bar_to_local(blade.position)
	var col := Color(1.0, 0.85, 0.2) if blade.is_cutting else Color(1.0, 1.0, 1.0, 0.5)
	var hw_px := blade.half_width * view.px_per_length()
	draw_colored_polygon(PackedVector2Array([
		p + Vector2(-hw_px, 0), p + Vector2(hw_px, 0), p + Vector2(hw_px + 6, -18), p + Vector2(-hw_px - 6, -18)]), col)
	var t := view.position + view.bar_to_local(blade.target)
	draw_arc(t, 4.0, 0.0, TAU, 12, Color(1, 1, 1, 0.4), 1.0)

	# 後工程のカーソル(縦線)と工具の幅(削り=白のかっこ、溶接=橙の薄い帯)
	var r_px := (params.material_radius + 12.0) * view.px_per_unit
	var cx := view.position + view.bar_to_local(Vector2(tool_input.cursor_x, 0.0))
	var cut_hw := params.cut_half_width * view.px_per_length()
	var weld_hw := params.weld_half_width * view.px_per_length()
	draw_rect(Rect2(cx.x - weld_hw, cx.y - r_px, weld_hw * 2.0, r_px * 2.0), Color(1.0, 0.6, 0.2, 0.08))
	draw_rect(Rect2(cx.x - cut_hw, cx.y - r_px, cut_hw * 2.0, r_px * 2.0), Color(1, 1, 1, 0.15))
	draw_line(cx + Vector2(0, -r_px), cx + Vector2(0, r_px), Color(1, 1, 1, 0.8), 1.0)


func _update_info() -> void:
	var next := generator.peek_next()
	var lines := PackedStringArray()
	lines.append("seed %d   part #%d   shape %s   tol class %d (±%.1f)   max target r %.1f   score %d" % [
		generator.seed_value, part.id, part.shape_name(), part.tol_class, part.tolerance, part.hole_radius, part.score])
	lines.append("next: shape %s  tol class %d  max target r %.1f" % [next.shape_name(), next.tol_class, next.hole_radius])
	lines.append("all cut: %s   PASS: %s   blade cut events: %d   tool hits: %d   state colors: %s" % [
		str(part.is_all_cut()), str(part.is_pass()), cut_count, tool_count, "on" if view.show_state_colors else "off (front stage view)"])
	lines.append("blade x %.1f  y %.1f  half width %.1f   target x %.1f  y %.1f   cutting %s   |   cursor x %.1f  r here %.1f" % [
		blade.position.x, blade.position.y, blade.half_width, blade.target.x, blade.target.y, str(blade.is_cutting),
		tool_input.cursor_x, part.radius_at(tool_input.cursor_x)])
	lines[lines.size() - 1] += "  target here %.1f" % part.target_at(tool_input.cursor_x)
	lines.append(str(part))
	lines.append("")
	lines.append("LMB hold: cut   Wheel: blade width   Left/Right or A/D: cursor   Space/Z: cut here   Shift+Space: weld here   Tab: toggle colors   Enter/N: next part   R: restart same seed")
	info.text = "\n".join(lines)
