class_name Blade
extends Node
## 前工程の刃。マウス(目標位置)にばね・ダンパで慣性付きに追従し、
## 左ボタンを押している間だけ棒に当たって削る。
##
## 座標系は画面ピクセルではなく「区間座標」で扱う:
##   x = 長さ方向の位置(区間 i の範囲は [i, i+1))
##   y = 半径(刃の高さ。小さいほど深く削る)
## 画面座標との変換は PartView(section_to_local / local_to_section)が担当する。
##
## 粗さの源は慣性だけ(手ブレなどの乱数は入れない)。
## blade_damping を下げると行き過ぎが増え、blade_stiffness を上げると機敏になる。

## 区間が削られたときに出る(火花や音の演出に使う)
signal section_cut(index: int, radius: float)

var params: GameParams
## 削る対象。null なら動くだけで削らない
var part: Part
## 刃の現在位置(区間座標)
var position := Vector2.ZERO
var velocity := Vector2.ZERO
## 追従先(通常はマウス位置を区間座標に変換したもの)
var target := Vector2.ZERO
## 左ボタンを押している間 true。false の間は刃が退避していて削れない
var is_cutting := false


func setup(p_params: GameParams, p_part: Part, start: Vector2) -> void:
	params = p_params
	part = p_part
	position = start
	target = start
	velocity = Vector2.ZERO


## 削る対象を差し替える(次の素材が流れてきたとき)
func set_part(p_part: Part) -> void:
	part = p_part


func set_target(t: Vector2) -> void:
	target = t


func set_cutting(on: bool) -> void:
	is_cutting = on


## 毎フレーム呼ぶ。慣性で追従し、is_cutting なら移動した軌跡で削る
func step(delta: float) -> void:
	if params == null:
		return
	# フレームが長くても安定するよう小刻みに積分する
	var remaining := delta
	var max_sub: float = maxf(params.blade_max_substep, 0.0005)
	while remaining > 0.0:
		var h := minf(remaining, max_sub)
		_integrate(h)
		remaining -= h


func _integrate(h: float) -> void:
	var accel := (target - position) * params.blade_stiffness - velocity * params.blade_damping
	velocity += accel * h
	var prev := position
	position += velocity * h
	if position.y < 0.0:
		position.y = 0.0
		velocity.y = 0.0
	if is_cutting and part != null:
		cut_segment(prev, position)


## 線分 a→b が通過した各区間を、その区間内で刃が取った最小の高さまで削る。
## 1 フレームで複数区間を跨いでも中間の区間を飛ばさない(掃引処理)。
func cut_segment(a: Vector2, b: Vector2) -> void:
	if part == null:
		return
	var n := part.section_count()
	var x0 := minf(a.x, b.x)
	var x1 := maxf(a.x, b.x)
	if x1 < 0.0 or x0 >= float(n):
		return
	var i0 := clampi(int(floorf(x0)), 0, n - 1)
	var i1 := clampi(int(floorf(x1)), 0, n - 1)
	for i in range(i0, i1 + 1):
		# 区間 [i, i+1) と線分が重なる x の範囲
		var lo := maxf(x0, float(i))
		var hi := minf(x1, float(i + 1))
		var y_min: float
		if absf(b.x - a.x) < 0.000001:
			y_min = minf(a.y, b.y)
		else:
			var t_lo := (lo - a.x) / (b.x - a.x)
			var t_hi := (hi - a.x) / (b.x - a.x)
			y_min = minf(lerpf(a.y, b.y, t_lo), lerpf(a.y, b.y, t_hi))
		if part.cut_to(i, y_min):
			section_cut.emit(i, part.radii[i])
