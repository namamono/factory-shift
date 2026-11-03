class_name PartView
extends Node2D
## 棒の輪郭を描く最小の参照実装。公差の帯を重ね、帯より太い区間は赤、細い区間は青で塗る。
## 在庫一覧のミニ表示と作業台の両方で使い回せるよう、大きさは length_px と px_per_unit で変える。
##
## ローカル座標系: 棒の軸が原点を通る水平線。x は左端 -length_px/2 〜 右端 +length_px/2。
## 半径 r は上下に r * px_per_unit だけ広がる(画面では上が負の y)。
##
## 見た目の装飾(回転の縞、火花、金属の質感など)は意図的に入れていない。
## 演出は _draw を拡張するか、このノードの上に別ノードを重ねて足す。

## 棒の描画長(px)
@export var length_px: float = 600.0
## 半径 1 あたりの px
@export var px_per_unit: float = 3.0
## 公差帯を描くか(在庫ミニ表示では消してもよい)
@export var show_band: bool = true
## 色
@export var color_ok: Color = Color(0.75, 0.75, 0.78)
@export var color_thick: Color = Color(0.9, 0.25, 0.2)
@export var color_thin: Color = Color(0.25, 0.5, 0.95)
@export var color_band: Color = Color(0.2, 0.9, 0.4, 0.35)
@export var color_axis: Color = Color(1, 1, 1, 0.25)
@export var color_outline: Color = Color(0.1, 0.1, 0.1)

var part: Part


func set_part(p: Part) -> void:
	part = p
	queue_redraw()


## 区間 1 つぶんの幅(px)
func section_px() -> float:
	if part == null:
		return length_px
	return length_px / float(part.section_count())


## 区間座標(x=区間位置, y=半径)をローカル座標(px)に変換する
func section_to_local(sec: Vector2) -> Vector2:
	return Vector2(-length_px * 0.5 + sec.x * section_px(), -sec.y * px_per_unit)


## ローカル座標(px)を区間座標に変換する。軸の下側も上側と同じ半径として扱う
func local_to_section(local: Vector2) -> Vector2:
	return Vector2((local.x + length_px * 0.5) / section_px(), absf(local.y) / px_per_unit)


func _draw() -> void:
	if part == null:
		return
	var n := part.section_count()
	var w := section_px()
	var left := -length_px * 0.5

	# 区間ごとの輪郭
	for i in n:
		var r := part.radii[i] * px_per_unit
		var col := color_ok
		match part.section_state(i):
			1:
				col = color_thick
			-1:
				col = color_thin
		var rect := Rect2(left + i * w, -r, w, r * 2.0)
		draw_rect(rect, col)
		draw_rect(rect, color_outline, false, 1.0)

	# 公差帯(穴の半径 〜 穴の半径 - 公差)。上下対称に、棒の上に半透明で重ねる
	# (棒より後に描かないと、素材が太いうちは帯が隠れて目標が見えない)
	if show_band:
		var r_hi := part.hole_radius * px_per_unit
		var r_lo := part.lower_limit() * px_per_unit
		draw_rect(Rect2(left, -r_hi, length_px, r_hi - r_lo), color_band)
		draw_rect(Rect2(left, r_lo, length_px, r_hi - r_lo), color_band)
		draw_line(Vector2(left, -r_hi), Vector2(left + length_px, -r_hi), color_band, 1.0)
		draw_line(Vector2(left, r_hi), Vector2(left + length_px, r_hi), color_band, 1.0)

	# 軸線
	draw_line(Vector2(left - 10.0, 0.0), Vector2(left + length_px + 10.0, 0.0), color_axis, 1.0)
