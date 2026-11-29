class_name Sfx
extends Node
## 効果音の再生。assets/sfx/ に決まった名前でファイルを置くだけで鳴る。
##
##   res://assets/sfx/<名前>.ogg / .wav / .mp3  (この順で最初に見つかったものを使う)
##
## ファイルが無い音は黙って飛ばすので、揃っていなくても動く。
## 音を差し替えるときは同じ名前で上書きする(コードの変更は不要)。
##
## 1 回鳴らす音は play(名前)、鳴らし続ける音は set_loop(名前, 強さ) を毎フレーム呼ぶ。
## どの場面でどれを鳴らすかは Game(scripts/game.gd)がまとめてつないでいる。

const DIR := "res://assets/sfx/"
const EXTENSIONS: Array[String] = ["ogg", "wav", "mp3"]

## 1 回鳴らす音
##   click         タイトルやリザルトのボタン
##   done          前工程: 部品を完成させた
##   pass          前工程: 素材をパスした
##   shift_change  後工程へ交代した
##   pick          後工程: 在庫から部品を取った
##   shave         後工程: 削りの 1 打
##   weld          後工程: 溶接の 1 打
##   gauge         後工程: 部品をゲージに置いた / 作業台に戻した
##   ok_pass       検品に合格
##   ok_fail       検品に不合格
##   scrap         部品を破棄した
##   warning       残り時間が 30 秒 / 10 秒を切った
##   time_up       時間切れ
##   result        時間切れ以外でリザルトに進んだ
const ONE_SHOTS: Array[String] = [
	"click", "done", "pass", "shift_change", "pick", "shave", "weld", "gauge",
	"ok_pass", "ok_fail", "scrap", "warning", "time_up", "result"]

## 鳴らし続ける音(継ぎ目なく繰り返せる素材を置く)
##   cut_loop      前工程: 刃が金属を削っている間
##   motor_loop    前工程: 旋盤が回っている間
const LOOPS: Array[String] = ["cut_loop", "motor_loop"]

## 音ごとの音量の補正(dB)。素材を差し替えて大きすぎる / 小さすぎるときはここを変える
const VOLUME_DB := {
	"cut_loop": -3.0, "motor_loop": -16.0, "shave": -6.0, "weld": -4.0, "click": -8.0,
	"pick": -6.0, "gauge": -6.0, "warning": -6.0,
}

## 全体の音量(dB)
@export_range(-40.0, 6.0) var master_db: float = 0.0
## ループ音が大きくなる速さ(1 秒あたり)。鳴り始めは速く
@export var attack_speed: float = 16.0
## ループ音が小さくなる速さ(1 秒あたり)。止まり際はゆっくり。
## 速すぎると、強さが一瞬 0 になるたびに音が途切れて「キュッキュッ」と聞こえる
@export var release_speed: float = 4.0
## ループ音の高さが変わる速さ(1 秒あたり)。急に変えると鳴き声のように聞こえるので、ゆっくり追従させる
@export var pitch_speed: float = 0.5

## 名前ごとの再生要求の回数(ファイルが無くても数える。テストと調整用)
var request_counts := {}

var _players := {}
var _loop_level := {}
var _loop_target := {}
var _loop_pitch := {}
var _loop_pitch_target := {}


func _ready() -> void:
	for sound in ONE_SHOTS:
		_add_player(sound, false)
	for sound in LOOPS:
		_add_player(sound, true)
		_loop_level[sound] = 0.0
		_loop_target[sound] = 0.0
		_loop_pitch[sound] = 1.0
		_loop_pitch_target[sound] = 1.0


## その名前の音のファイルが置かれているか
func has(sound: String) -> bool:
	return _players.has(sound)


## 1 回鳴らす。pitch で高さを変えられる(1.0 が元の高さ)。ファイルが無ければ false
func play(sound: String, pitch: float = 1.0) -> bool:
	request_counts[sound] = int(request_counts.get(sound, 0)) + 1
	var player: AudioStreamPlayer = _players.get(sound)
	if player == null:
		return false
	player.pitch_scale = maxf(pitch, 0.05)
	player.volume_db = master_db + float(VOLUME_DB.get(sound, 0.0))
	player.play()
	return true


## 鳴らし続ける音の強さを決める(0 で止まる、1 で最大)。毎フレーム呼んでよい
func set_loop(sound: String, level: float, pitch: float = 1.0) -> void:
	if not _loop_target.has(sound):
		return
	_loop_target[sound] = clampf(level, 0.0, 1.0)
	_loop_pitch_target[sound] = maxf(pitch, 0.05)


## 鳴らし続ける音を全て止める(フェードして消える)
func stop_loops() -> void:
	for sound in _loop_target:
		_loop_target[sound] = 0.0


func _process(delta: float) -> void:
	for sound in LOOPS:
		var player: AudioStreamPlayer = _players.get(sound)
		if player == null:
			continue
		var current: float = _loop_level[sound]
		var target: float = _loop_target[sound]
		var speed := attack_speed if target > current else release_speed
		var level: float = move_toward(current, target, speed * delta)
		_loop_level[sound] = level
		if level > 0.001:
			var pitch: float = move_toward(_loop_pitch[sound], _loop_pitch_target[sound], pitch_speed * delta)
			_loop_pitch[sound] = pitch
			player.pitch_scale = pitch
			player.volume_db = master_db + float(VOLUME_DB.get(sound, 0.0)) + linear_to_db(level)
			if not player.playing:
				# 毎回同じ出だしだと鳴り始めが耳に付くので、素材の途中から始める
				player.play(randf() * maxf(player.stream.get_length() - 0.1, 0.0))
		elif player.playing:
			player.stop()
			_loop_pitch[sound] = _loop_pitch_target[sound]


func _add_player(sound: String, looping: bool) -> void:
	var stream := _find_stream(sound)
	if stream == null:
		return
	if looping:
		_make_looping(stream)
	var player := AudioStreamPlayer.new()
	player.name = sound
	player.stream = stream
	if looping:
		# インポート設定でループになっていない素材でも途切れないよう、終わったら鳴らし直す
		player.finished.connect(func() -> void:
			if float(_loop_level.get(sound, 0.0)) > 0.001:
				player.play())
	else:
		player.max_polyphony = 4  # 連打で前の音が切れないように
	add_child(player)
	_players[sound] = player


func _find_stream(sound: String) -> AudioStream:
	for ext in EXTENSIONS:
		var path := "%s%s.%s" % [DIR, sound, ext]
		if ResourceLoader.exists(path):
			return load(path) as AudioStream
	return null


## 素材をループ再生にする(インポート設定に頼らない)
func _make_looping(stream: AudioStream) -> void:
	if stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(round(wav.get_length() * wav.mix_rate))
	elif stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	elif stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
