extends SceneTree
## ゲーム進行の通しテスト。メインシーンを実際に読み込み、画面のスクリプトを直接呼んで
## タイトル → 前工程 → 後工程 → リザルト を一周させる。エディタ不要でヘッドレス実行する:
##   godot --headless --path . -s tests/test_game.gd
## 1 つでも失敗すると終了コード 1 になる。
##
## ノードの _ready はシーンツリーが動き出してから呼ばれるので、最初のフレームで実行する。

const State := preload("res://scripts/game.gd").State

var _failed := 0
var _passed := 0
var _started := false
## テスト後に待つフレーム数。鳴らした音の後片付けをオーディオ側に済ませてから終了する
var _frames_left := 30


func _process(_delta: float) -> bool:
	if _started:
		_frames_left -= 1
		if _frames_left == 0:
			quit(1 if _failed > 0 else 0)
		return false
	_started = true
	# 本物のベストスコアや言語設定を書き換えないよう、保存先を差し替える
	SaveData.path = "user://test_save.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveData.path))
	_run()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveData.path))
	print("")
	print("passed: %d  failed: %d" % [_passed, _failed])
	return false


func check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("FAIL: " + msg)
		print("FAIL: " + msg)


func _run() -> void:
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	var front: FrontStage = game.front
	var back: BackStage = game.back
	var params: GameParams = game.params

	check(game.state == State.TITLE and game.title_screen.visible and not game.hud.visible, "起動直後はタイトル")
	check(TitleScreen.parse_seed("") == -1 and TitleScreen.parse_seed(" 42 ") == 42, "シード入力: 空欄はランダム、数字はそのまま")
	check(TitleScreen.parse_seed("factory") == TitleScreen.parse_seed("factory") and TitleScreen.parse_seed("factory") >= 0, "シード入力: 文字列は同じ値になる")

	# ---- シード欄への貼り付け(Web 版でブラウザから受け取った文字列を入れる処理)----
	var title: TitleScreen = game.title_screen
	check(TitleScreen.clean_pasted("  683625771\r\n2 行目\n") == "683625771", "貼り付けは最初の 1 行だけ使い、前後の空白を落とす")
	title.paste_into_seed(" 683625771\n")
	check(title.seed_edit.text == "683625771" and TitleScreen.parse_seed(title.seed_edit.text) == 683625771,
		"入力中でなければ、貼り付けた値がシード欄に入る: " + title.seed_edit.text)
	title.paste_into_seed("42")
	check(title.seed_edit.text == "42", "入力中でなければ、貼り付けで全体を置き換える")
	title.paste_into_seed("x".repeat(100))
	check(title.seed_edit.text.length() == title.seed_edit.max_length, "長すぎる文字列は欄の上限で切る")
	title.seed_edit.text = "12"
	title.seed_edit.edit()
	title.seed_edit.caret_column = 2
	title.paste_into_seed("34")
	check(title.seed_edit.text == "1234", "入力中はカーソル位置に挿入する: " + title.seed_edit.text)
	title.seed_edit.select_all()
	title.paste_into_seed("factory")
	check(title.seed_edit.text == "factory", "選択範囲があれば置き換える: " + title.seed_edit.text)
	title.paste_into_seed("   \n")
	check(title.seed_edit.text == "factory", "空の貼り付けは何もしない")
	title.seed_edit.unedit()
	title.seed_edit.text = ""

	# ---- 前工程 ----
	game.start_game(123)
	check(game.state == State.FRONT and front.visible and game.hud.visible, "開始すると前工程")
	check(is_equal_approx(game.time_left, params.time_limit_sec), "残り時間は制限時間から始まる")
	var first: Part = front.part
	check(first != null and not front.view.show_state_colors, "素材が流れてきて、前工程は赤青を出さない")

	front.press_done()
	check(game.made == 0, "削っていない素材は完成にできない")
	first.cut_to_target()
	front.press_done()
	check(game.made == 1 and game.stock.size() == 1 and game.stock[0] == first, "全長を削ると完成でき、在庫に入る")
	check(front.part != first, "完成すると次の素材が流れてくる")

	var skipped: Part = front.part
	front.press_pass()
	check(front.is_locked() and front.part != skipped and game.made == 1, "パスすると素材が消えて時間ロック")
	# 2 個目は太めに残す(後工程で直す)
	var thick: Part = front.part
	for i in thick.sample_count():
		thick.cut_to(i, thick.target[i] + 1.5)
	front.press_done()
	check(game.made == 1, "ロック中は完成を押せない")
	front.tick(params.pass_lock_sec + 0.1)
	check(not front.is_locked(), "ロックは時間で解ける")
	front.press_done()
	check(game.made == 2 and game.stock.size() == 2, "太めでも全長を削っていれば完成にできる")

	game.advance_time(30.0)
	check(is_equal_approx(game.time_left, params.time_limit_sec - 30.0), "時間が進む")

	# ---- 交代 ----
	front.request_shift_change()
	check(game.state == State.BACK and back.visible and not front.visible, "在庫があれば確認なしで後工程へ")
	check(back.parts_left() == 2 and back.grid.get_child_count() == 2, "在庫が一覧に並ぶ")
	check(is_equal_approx(game.time_left, params.time_limit_sec - 30.0), "残り時間は工程をまたいで共有される")

	# ---- 後工程: 1 個目はそのまま合格 ----
	back.confirm_ok()
	check(game.score == 0, "部品を選ぶ前の OK は何もしない")
	back.pick_from_stock(0)
	check(back.current == first and back.grid.get_child_count() == 1, "クリックで作業台へ。在庫から減る")
	back.pick_from_stock(0)
	check(back.current == first and game.stock.size() == 1, "着手中は別の部品を選べない")
	back.send_to_gauge()
	check(back.on_gauge, "ゲージへ置ける")
	var before := first.radii.duplicate()
	back.apply_tool(50.0, false)
	check(first.radii == before, "検品中は工具が効かない")
	back.return_to_bench()
	check(not back.on_gauge and not back.is_locked(), "作業台へ戻せる(ペナルティなし)")
	back.send_to_gauge()
	back.confirm_ok()
	check(game.score == first.score and game.passed == 1 and back.current == null, "合格で得点が入る")

	# ---- 効果音のきっかけ(ファイルの有無に関係なく、再生要求の回数で確かめる)----
	var sfx: Sfx = game.sfx
	var count := func(sound: String) -> int: return int(sfx.request_counts.get(sound, 0))
	check(count.call("done") == 2 and count.call("pass") == 1 and count.call("shift_change") == 1, "前工程の音: 完成 2 回、パス 1 回、交代 1 回")
	check(count.call("pick") == 1 and count.call("gauge") == 3 and count.call("ok_pass") == 1, "後工程の音: 着手 1 回、置き直し 3 回、合格 1 回")
	check(count.call("shave") == 0 and count.call("ok_fail") == 0, "検品中に効かなかった工具や、起きていない不合格は鳴らない")
	check(not sfx.play("no_such_sound"), "置いていない音は黙って飛ばす")
	check(is_zero_approx(front.cut_intensity()), "削っていないときの切削音の強さは 0")
	sfx.set_loop("cut_loop", 1.0, 1.1)
	sfx._process(0.1)
	sfx.stop_loops()
	sfx._process(1.0)
	check(sfx.get_node_or_null("cut_loop") == null or not (sfx.get_node("cut_loop") as AudioStreamPlayer).playing, "ループ音は強さ 0 で止まる")

	# ---- 後工程: 2 個目は太いので不合格 → ロック → 直して合格 ----
	back.pick_from_stock(0)
	check(back.current == thick, "次の部品に着手")
	back.send_to_gauge()
	back.confirm_ok()
	check(game.score == first.score and back.is_locked() and not back.on_gauge and back.current == thick,
		"不合格を確定すると時間ロックして作業台へ戻る")
	back.apply_tool(50.0, false)
	check(is_equal_approx(thick.radius_at(50.0), thick.target_at(50.0) + 1.5), "ロック中は工具が効かない")
	back.tick(params.fail_lock_sec + 0.1)
	check(not back.is_locked(), "ロックが解ける")
	# カーソルを動かしながら出っ張りが無くなるまで削る
	var x := 0.0
	while x <= thick.bar_length:
		var guard := 0
		while thick.max_excess(x - params.cut_half_width, x + params.cut_half_width) > 0.0001 and guard < 100:
			back.apply_tool(x, false)
			guard += 1
		x += params.cursor_tap_step
	check(thick.is_pass(), "均し削りで帯に入る")
	back.send_to_gauge()
	back.confirm_ok()
	check(game.score == first.score + thick.score and game.passed == 2, "直した部品も合格")
	check(game.state == State.RESULT and game.result_screen.visible and not game.hud.visible, "部品が無くなるとリザルトへ")
	check(SaveData.load_best() == game.score, "ベストスコアが保存される")
	var first_score: int = game.score

	# ---- 結果のシェア(投稿画面の URL を作るところまで。実際にブラウザは開かない)----
	var result: ResultScreen = game.result_screen
	var locale_before := TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	var text_en := result.share_text()
	check(text_en.contains("I scored %d" % first_score) and text_en.contains("seed 123"), "シェア文にスコアとシードが入る: " + text_en)
	check(text_en.contains(ResultScreen.GAME_URL) and text_en.contains("#GameOff"), "シェア文にページの URL とタグが入る")
	var share_url := result.share_url()
	var query := share_url.trim_prefix(ResultScreen.SHARE_INTENT_URL)
	check(share_url.begins_with("https://x.com/intent/post?text=") and query.uri_decode() == text_en,
		"投稿画面の URL を復号するとシェア文に戻る")
	check(not query.contains(" ") and not query.contains("\n") and not query.contains("#") and not query.contains("&"),
		"URL に置けない文字は符号化されている: " + query)
	TranslationServer.set_locale("ja")
	check(result.share_text().contains("%d 点" % first_score) and result.share_text().contains("シード 123"), "日本語表示ならシェア文も日本語")
	TranslationServer.set_locale(locale_before)
	check(result.share_button.text == "UI_SHARE", "シェアボタンがリザルト画面にある")

	# ---- 同じシードでやり直し ----
	game._on_retry_requested(true)
	check(game.state == State.FRONT and game.score == 0 and game.stock.is_empty(), "やり直すと前工程から。スコアと在庫は空")
	check(game.generator.seed_value == 123 and front.part.target == first.target, "同じシードなら同じ素材が流れてくる")

	# ---- 在庫 0 で交代(確認ダイアログを通った後の処理)----
	front.confirm_shift_change()
	check(game.state == State.RESULT and game.score == 0, "在庫 0 で交代するとすぐリザルト")
	check(SaveData.load_best() == first_score, "低いスコアではベストは変わらない")

	# ---- 時間切れ ----
	game.start_game(7)
	front.part.cut_to_target()
	front.press_done()
	game.advance_time(params.time_limit_sec + 1.0)
	check(game.state == State.RESULT and game.score == 0, "前工程のまま時間切れになると 0 点")
	front.press_done()
	check(game.made == 1, "終了後は前工程の操作が効かない")

	# ---- 破棄 ----
	game.start_game(9)
	for k in 2:
		front.part.cut_to_target()
		front.press_done()
	front.request_shift_change()
	back.pick_from_stock(0)
	back.scrap()
	check(game.scrapped == 1 and back.current == null and back.is_locked() and game.state == State.BACK, "破棄すると部品が消えて時間ロック")
	back.pick_from_stock(0)
	check(back.current == null, "ロック中は部品を選べない")
	back.tick(params.scrap_lock_sec + 0.1)
	back.pick_from_stock(0)
	check(back.current != null, "ロックが解けると選べる")

	# ---- ドラッグ中の見た目: 半透明の写しが出て、元の部品は薄くなる ----
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	back._on_bench_input(press)
	back.tick(0.016)
	check(back.drag_view.visible and back.drag_view.part == back.current, "作業台の部品を掴むと、部品の写しがマウスに付いてくる")
	check(back.drag_view.modulate.a < 1.0 and back.bench_view.modulate.a < 0.5, "写しは半透明で、元の場所の部品は薄くなる")
	# 写しは毎フレーム、マウスの位置に置かれる(ヘッドレス実行ではマウスを動かせないので、位置が一致することだけ確かめる)
	check(back.drag_view.global_position.distance_to(back.get_global_mouse_position()) < 1.0,
		"写しはマウスの位置に置かれる (マウス %s, 写し %s)" % [str(back.get_global_mouse_position()), str(back.drag_view.global_position)])
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	back._on_bench_input(release)
	if back.on_gauge:
		back.return_to_bench()  # マウスがたまたまゲージの上だった場合は戻しておく
	back.tick(0.016)
	check(not back.drag_view.visible and is_equal_approx(back.bench_view.modulate.a, 1.0), "離すと写しが消えて元の濃さに戻る")
	game.advance_time(game.time_left - 29.0)
	check(count.call("warning") == 1, "残り 30 秒を切ると警告が鳴る")
	game.advance_time(20.0)
	check(count.call("warning") == 2, "残り 10 秒を切るともう一度鳴る")
	game.advance_time(params.time_limit_sec + 1.0)
	check(game.state == State.RESULT and game.score == 0, "加工中に時間切れになると 0 点")
	check(count.call("ok_fail") == 1 and count.call("shave") > 0 and count.call("scrap") == 1, "不合格、削り、破棄の音が鳴る")
	check(count.call("time_up") == 2 and count.call("result") == 2 and count.call("warning") == 2,
		"時間切れ 2 回、部品切れでの終了 2 回。一気に 0 秒まで進んだときは警告を鳴らさない")

	# ---- タイトルへ ----
	game.go_to_title()
	check(game.state == State.TITLE and game.title_screen.visible, "タイトルへ戻れる")
	root.remove_child(game)
	game.free()
