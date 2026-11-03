extends Node2D
## コア機能の検証用サンドボックス。本番の画面ではない。
## 1 本の棒を、前工程の操作(マウス)と後工程の操作(数字キー / Shift+数字キー)の両方で加工できる。
## コア API(Part / PartGenerator / Blade / SectionKeyInput / PartView)の使い方の実例を兼ねる。
##
## 操作:
##   マウス移動         刃を動かす(X=長さ方向、Y=切り込みの深さ。軸に近いほど深い)
##   左ボタン押しっぱなし 刃が棒に当たって削れる
##   1〜0 キー           対応する区間を cut_step だけ削る(長押しでリピート)
##   Shift + 1〜0        対応する区間に肉盛り溶接(隣にも広がる)
##   Enter / N           次の素材を流す
##   R                   同じシードで最初からやり直す

@export var params: GameParams
## 負の値なら毎回ランダム
@export var seed_value: int = -1

@onready var view: PartView = $PartView
@onready var blade: Blade = $Blade
@onready var key_input: SectionKeyInput = $KeyInput
@onready var info: Label = $Info

var generator: PartGenerator
var part: Part
var cut_count := 0


func _ready() -> void:
	if params == null:
		params = GameParams.new()
	_restart(seed_value)
	key_input.section_action.connect(_on_section_action)
	blade.section_cut.connect(func(_i: int, _r: float) -> void: cut_count += 1)


func _restart(p_seed: int) -> void:
	generator = PartGenerator.new(params, p_seed)
	_next_part()


func _next_part() -> void:
	part = generator.take_next()
	cut_count = 0
	view.set_part(part)
	key_input.setup(params, part.section_count())
	blade.setup(params, part, Vector2(-1.0, params.material_radius + 10.0))


func _process(delta: float) -> void:
	var local := view.to_local(get_global_mouse_position())
	blade.set_target(view.local_to_section(local))
	blade.step(delta)
	view.queue_redraw()
	queue_redraw()
	_update_info()


func _unhandled_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		blade.set_cutting(mb.pressed)
		return
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo:
		match key.keycode:
			KEY_ENTER, KEY_KP_ENTER, KEY_N:
				_next_part()
			KEY_R:
				_restart(generator.seed_value)


func _on_section_action(index: int, weld: bool) -> void:
	if weld:
		part.weld(index, params.weld_amount, params.weld_spread)
	else:
		part.cut_step(index, params.cut_step)
	view.queue_redraw()


func _draw() -> void:
	# 刃(三角)と目標(マウス位置、小さい丸)を PartView の座標で描く
	if part == null:
		return
	var p := view.position + view.section_to_local(blade.position)
	var col := Color(1.0, 0.85, 0.2) if blade.is_cutting else Color(1.0, 1.0, 1.0, 0.5)
	draw_colored_polygon(PackedVector2Array([p, p + Vector2(-8, -16), p + Vector2(8, -16)]), col)
	var t := view.position + view.section_to_local(blade.target)
	draw_arc(t, 4.0, 0.0, TAU, 12, Color(1, 1, 1, 0.4), 1.0)


func _update_info() -> void:
	var next := generator.peek_next()
	var lines := PackedStringArray()
	lines.append("seed %d   part #%d   tol class %d (±%.1f)   hole r %.1f   score %d" % [
		generator.seed_value, part.id, part.tol_class, part.tolerance, part.hole_radius, part.score])
	lines.append("next: tol class %d  hole r %.1f" % [next.tol_class, next.hole_radius])
	lines.append("all sections cut: %s   PASS: %s   cut events: %d" % [
		str(part.is_all_sections_cut()), str(part.is_pass()), cut_count])
	lines.append("blade x %.2f  y %.1f   target x %.2f  y %.1f   cutting %s" % [
		blade.position.x, blade.position.y, blade.target.x, blade.target.y, str(blade.is_cutting)])
	var radii := PackedStringArray()
	for r in part.radii:
		radii.append("%.1f" % r)
	lines.append("radii: " + "  ".join(radii))
	lines.append("")
	lines.append("LMB hold: cut   1-0: cut step   Shift+1-0: weld   Enter/N: next part   R: restart same seed")
	info.text = "\n".join(lines)
