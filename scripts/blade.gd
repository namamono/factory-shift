class_name Blade
extends Node
## 前工程の刃。マウス(目標位置)にばね・ダンパで慣性付きに追従し、
## 左ボタンを押している間だけ棒に当たって削る。
##
## 座標系は画面ピクセルではなく「棒の座標」で扱う:
##   x = 長さ方向の位置(0 〜 bar_length)
##   y = 半径(刃の高さ。小さいほど深く削る)
## 画面座標との変換は PartView(bar_to_local / local_to_bar)が担当する。
##
## 刃には幅がある(half_width。初期値は GameParams.blade_half_width)。刃の位置 ± 半幅の範囲が削れる。
## 幅はプレイ中にマウスホイールで変えられる(adjust_width)。広い刃は速いが粗さも広く出る。
## 粗さの源は慣性だけ(手ブレなどの乱数は入れない)。
## blade_damping を下げると行き過ぎが増え、blade_stiffness を上げると機敏になる。

## 削れたときに出る(火花や音の演出に使う)。1 回の更新につき最大 1 回
signal cut(x: float, radius: float)
## 刃の幅が変わったときに出る(表示や音に使う)
signal width_changed(half_width: float)

var params: GameParams
## 削る対象。null なら動くだけで削らない
var part: Part
## 刃の半幅(長さ単位)。setup で GameParams の初期値が入り、adjust_width で変わる
var half_width: float = 1.5
## 刃の現在位置(棒の座標)
var position := Vector2.ZERO
var velocity := Vector2.ZERO
## 追従先(通常はマウス位置を棒の座標に変換したもの)
var target := Vector2.ZERO
## 左ボタンを押している間 true。false の間は刃が退避していて削れない
var is_cutting := false
## 直前の step() で実際に金属が削れたか
var removed_in_last_step := false
## 刃が金属に触れているか(押していて、刃先が表面に届いている)。切削音を鳴らすかどうかに使う。
## 「削れた瞬間」だけで判定すると、刃がばねで小刻みに上下するたびに音が途切れてしまう
var in_contact := false

## 刃先が表面からこの距離(半径の単位)以内なら「触れている」とみなす
const CONTACT_MARGIN := 0.6


func setup(p_params: GameParams, p_part: Part, start: Vector2) -> void:
	params = p_params
	part = p_part
	position = start
	target = start
	velocity = Vector2.ZERO
	half_width = clampf(params.blade_half_width, params.blade_half_width_min, params.blade_half_width_max)


## 刃の半幅を delta だけ変える(ホイール 1 目盛りなら ±blade_width_wheel_step)。
## 上限・下限で止まる。実際に変わったら true
func adjust_width(delta: float) -> bool:
	if params == null:
		return false
	var nw := clampf(half_width + delta, params.blade_half_width_min, params.blade_half_width_max)
	if is_equal_approx(nw, half_width):
		return false
	half_width = nw
	width_changed.emit(half_width)
	return true


## 削る対象を差し替える(次の素材が流れてきたとき)
func set_part(p_part: Part) -> void:
	part = p_part


func set_target(t: Vector2) -> void:
	target = t


func set_cutting(on: bool) -> void:
	is_cutting = on


## 毎フレーム呼ぶ。慣性で追従し、is_cutting なら移動した軌跡で削る
func step(delta: float) -> void:
	removed_in_last_step = false
	in_contact = false
	if params == null:
		return
	# フレームが長くても安定するよう小刻みに積分する
	var remaining := delta
	var max_sub: float = maxf(params.blade_max_substep, 0.0005)
	while remaining > 0.0:
		var h := minf(remaining, max_sub)
		_integrate(h)
		remaining -= h
	in_contact = is_cutting and (removed_in_last_step or _is_touching())


## 刃の幅の中に、刃先の高さまで届いている金属があるか
func _is_touching() -> bool:
	if part == null:
		return false
	var rng := part.index_range(position.x - half_width, position.x + half_width)
	for i in range(rng.x, rng.y + 1):
		if part.radii[i] >= position.y - CONTACT_MARGIN:
			return true
	return false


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


## 刃の中心が線分 a→b を通過したとき、刃の幅ぶんを含めて触れた各サンプルを、
## そのサンプルに刃が重なっていた間の最小の高さまで削る。
## 1 フレームで大きく動いても途中を飛ばさない(掃引処理)。
func cut_segment(a: Vector2, b: Vector2) -> void:
	if part == null:
		return
	var hw: float = maxf(half_width, 0.0)
	var x0 := minf(a.x, b.x) - hw
	var x1 := maxf(a.x, b.x) + hw
	var rng := part.index_range(x0, x1)
	if rng.y < rng.x:
		return
	var dx := b.x - a.x
	var changed := false
	for i in range(rng.x, rng.y + 1):
		var xs := part.index_to_x(i)
		var y_min: float
		if absf(dx) < 0.000001:
			# 横に動いていない。刃の幅の中なら線分全体が当たる
			y_min = minf(a.y, b.y)
		else:
			# 刃の範囲 [xs-hw, xs+hw] に中心がある区間を線分のパラメータ t で求める
			var t1 := (xs - hw - a.x) / dx
			var t2 := (xs + hw - a.x) / dx
			var t_lo := clampf(minf(t1, t2), 0.0, 1.0)
			var t_hi := clampf(maxf(t1, t2), 0.0, 1.0)
			if t_hi < t_lo:
				continue
			y_min = minf(lerpf(a.y, b.y, t_lo), lerpf(a.y, b.y, t_hi))
		if part.cut_to(i, y_min):
			changed = true
	if changed:
		removed_in_last_step = true
		cut.emit(b.x, b.y)
