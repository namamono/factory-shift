class_name PartView
extends Node2D
## 棒の輪郭を描く最小の参照実装。公差の帯を重ね、帯より太い所は赤、細い所は青で塗る。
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
## 判定色(太すぎ=赤、細すぎ=青)を塗るか。
## 前工程では false にして帯だけ見せる(入っているかは目で測る)。
## 後工程では true。SHIFT CHANGE した瞬間に在庫が赤青で染まる演出に使う
@export var show_state_colors: bool = true
## 輪郭線を描くか
@export var show_outline: bool = true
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


## 長さ 1 単位あたりの px
func px_per_length() -> float:
	if part == null:
		return length_px / 100.0
	return length_px / part.bar_length


## 棒の座標(x=長さ方向, y=半径)をローカル座標(px)に変換する
func bar_to_local(bar: Vector2) -> Vector2:
	return Vector2(-length_px * 0.5 + bar.x * px_per_length(), -bar.y * px_per_unit)


## ローカル座標(px)を棒の座標に変換する。軸の下側も上側と同じ半径として扱う
func local_to_bar(local: Vector2) -> Vector2:
	return Vector2((local.x + length_px * 0.5) / px_per_length(), absf(local.y) / px_per_unit)


func _draw() -> void:
	if part == null:
		return
	var n := part.sample_count()
	var w := length_px / float(n)
	var left := -length_px * 0.5

	# サンプルごとの輪郭(細い矩形の並び。サンプルが細かいので無段階に見える)
	var top := PackedVector2Array()
	var bottom := PackedVector2Array()
	for i in n:
		var r := part.radii[i] * px_per_unit
		var col := color_ok
		if show_state_colors:
			match part.sample_state(i):
				1:
					col = color_thick
				-1:
					col = color_thin
		var x := left + i * w
		draw_rect(Rect2(x, -r, w + 0.5, r * 2.0), col)
		top.append(Vector2(x + w * 0.5, -r))
		bottom.append(Vector2(x + w * 0.5, r))

	if show_outline and n >= 2:
		draw_polyline(top, color_outline, 1.0)
		draw_polyline(bottom, color_outline, 1.0)

	# 公差帯(目標 〜 目標 - 公差)。目標は形(段・テーパー)を持つのでサンプルごとに描く。
	# 上下対称に、棒の上に半透明で重ねる(棒より後に描かないと、素材が太いうちは帯が隠れて目標が見えない)
	if show_band:
		# 帯はサンプルごとの矩形で塗る(多角形の三角形分割に頼らない)
		for i in n:
			var x := left + i * w
			var r_hi := part.target[i] * px_per_unit
			var r_lo := part.lower_limit(i) * px_per_unit
			# 半透明なので重ねると縞になる。幅はちょうど w にする
			draw_rect(Rect2(x, -r_hi, w, r_hi - r_lo), color_band)
			draw_rect(Rect2(x, r_lo, w, r_hi - r_lo), color_band)
		# 目標の線。同じ点が連続すると polyline が崩れるので、目標が変わる所だけ頂点にする
		var line := PackedVector2Array()
		var prev := part.target[0]
		line.append(Vector2(left, -prev * px_per_unit))
		for i in range(1, n):
			var t := part.target[i]
			if not is_equal_approx(t, prev):
				var x := left + i * w
				line.append(Vector2(x, -prev * px_per_unit))
				line.append(Vector2(x, -t * px_per_unit))
				prev = t
		line.append(Vector2(left + length_px, -prev * px_per_unit))
		draw_polyline(line, color_band, 1.0)
		var mirrored := PackedVector2Array()
		for p in line:
			mirrored.append(Vector2(p.x, -p.y))
		draw_polyline(mirrored, color_band, 1.0)

	# 軸線
	draw_line(Vector2(left - 10.0, 0.0), Vector2(left + length_px + 10.0, 0.0), color_axis, 1.0)
