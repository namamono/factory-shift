# Factory Shift / 工場勤務

Game Off 2026（テーマ: SHIFT）向けの 3 分スコアアタック。
「責任のシフト」= 前工程の手抜きが後工程に押し付けられる、を一人二役で体験する工場ゲーム。

*A 3-minute score-attack factory game for Game Off 2026 (theme: SHIFT). You play both the rough lathe operator and the finishing worker, and the time you save in the front stage is the time you pay in the back stage. Built with Godot 4.7.*

- エンジン: Godot 4.7.2（Compatibility レンダラー。Web 配布前提）
- 配布: Web（itch.io ブラウザ版）+ Windows
- 設計書: [docs/DESIGN.md](docs/DESIGN.md)
- ジャム: https://itch.io/jam/game-off-2026（提出締切 2026-12-01 13:37 PST、公開 GitHub リポジトリが必須）

---

## 現在の状態

**仮の UI で、タイトル → 前工程 → 後工程 → リザルト → リトライまで通しで遊べる。音と演出は未実装。**

F5 でメインシーン `scenes/main.tscn` が起動する。

| 画面 | 操作 |
|---|---|
| タイトル | シードを入れて（空欄はランダム、言葉でも可）Start。言語切替ボタンで英語 / 日本語 |
| 前工程 | 作業エリアで左ボタンを押している間だけ削れる。ホイールで刃の幅。全長を削ると Done、Pass は 3 秒ロック、SHIFT CHANGE で後工程へ（戻れない。在庫 0 のときだけ確認） |
| 後工程 | 在庫カードをクリックで作業台へ。← → / A D でカーソル、Space / Z で削る、Shift + Space で肉盛り溶接。作業台の部品をゲージへドラッグして検品、OK で確定（不合格は 5 秒ロックして作業台へ戻る）。Scrap で破棄（5 秒ロック） |
| リザルト | スコア、内訳、シード、ベスト。Retry / 同じシードで Retry / Title / Share on X |

- 制限時間 180 秒は両工程で共有。時間切れ、または後工程で部品が無くなるとリザルトへ進む
- ベストスコアと言語設定は `user://save.cfg` に保存される
- **シードの貼り付け（Web 版）**: タイトル画面で Ctrl+V（Mac は Cmd+V）を押すと、クリップボードの文字列がシード欄に入る。Godot の Web 版はキー入力のたびにブラウザの既定動作を止めるので、そのままでは貼り付けが起きない。`scripts/title.gd` の `_setup_web_paste()` が、タイトル画面の Ctrl+V だけ Godot より先に受け取ってブラウザの貼り付けを通している。Windows 版は LineEdit の標準の貼り付けがそのまま効く
- **結果のシェア**: リザルトの Share on X を押すと、スコアとシードを入れた文章が入力済みの X の投稿画面が開く（Web 版は新しいタブ、Windows 版は既定のブラウザ）。開くだけで、投稿は本人が画面で行う。文章は `i18n/strings.csv` の `UI_SHARE_TEXT`、ページの URL とタグは `scripts/result.gd` の `GAME_URL` / `SHARE_HASHTAGS`
- **デバッグビルド限定**: 前工程で F9 を押すと、今の素材を「雑に荒削りした」状態で完成にする。後工程の調整を早く回すためのもので、エクスポートしたリリース版では効かない
- **フォント**: `assets/fonts/main.ttf` に IBM Plex Sans JP Regular を同梱している（全体の既定フォント。英数字も同じファイル）。Web 版は端末のフォントを使えないので、日本語表示にはこの同梱が必要。別の書体にするときはこのファイルを差し替える（`.otf` / `.woff2` も可）。起動時の言語は端末の言語に従い、タイトルのボタンで切り替えられる
- 見た目は画面モックの配色だけ借りた仮のもの。各シーンのノード配置は自由に変えてよい（スクリプトが参照しているノード名とパスは変えない）

### 効果音

`assets/sfx/` に決まった名前でファイルを置くだけで鳴る（`.ogg` / `.wav` / `.mp3` の順で探す）。ファイルが無い音は黙って飛ばす。再生は `scripts/sfx.gd`、どの場面で鳴らすかは `scripts/game.gd` の `_connect_sounds` にまとめてある。

| 名前 | 鳴る場面 |
|---|---|
| `cut_loop` | 前工程で刃が金属を削っている間（鳴らし続ける。刃が速いほど大きく高い） |
| `motor_loop` | 前工程で旋盤が回っている間（鳴らし続ける） |
| `done` / `pass` | 前工程で部品を完成させた / 素材をパスした |
| `shift_change` | 後工程へ交代した |
| `pick` | 後工程で在庫から部品を取った |
| `shave` / `weld` | 後工程の削り 1 打 / 溶接 1 打 |
| `gauge` | 部品をゲージに置いた、作業台に戻した |
| `ok_pass` / `ok_fail` | 検品に合格 / 不合格 |
| `scrap` | 部品を破棄した |
| `warning` | 残り時間が 30 秒、10 秒を切った |
| `time_up` / `result` | 時間切れ / それ以外でリザルトへ進んだ |
| `click` | タイトルとリザルトのボタン |

- **今入っている音は全て仮のもの**で、`tools/make_placeholder_sfx.py` が波形を計算して作った合成音（外部素材は不使用）。見つけた音を同じ名前で置けば差し替わる。拡張子を変えるときは、古い方のファイルを消す（`.ogg` が `.wav` より優先される）
- 鳴らし続ける 2 つは、継ぎ目なく繰り返せる素材を置く。ループ設定はコード側で付けるので、インポート設定は触らなくてよい
- 音量の釣り合いは `scripts/sfx.gd` の `VOLUME_DB`（音ごと）と、Main シーンの Sfx ノードの Master Db（全体）で直す
- CC BY など表示が必要な素材を使ったら、下の「クレジット」に作者名と入手元を足す

### 検証用サンドボックス

`scenes/sandbox.tscn` を F6 で実行すると、1 本の棒を前工程操作（マウス）と後工程操作（キーボード）の両方で加工できる。時間や在庫が無いので、刃や工具の手触りの調整に使う。

| 操作 | 効果 |
|---|---|
| マウス移動 | 刃を動かす（X = 長さ方向、Y = 切り込みの深さ。軸に近いほど深い） |
| 左ボタン押しっぱなし | 刃が棒に当たって削れる |
| マウスホイール | 刃の幅を変える（上で広く、下で狭く。0.5〜8.0） |
| ← → / A D | 後工程のカーソルを動かす（短く押すと 1、長押しで連続移動） |
| Space / Z | カーソル位置を 0.5 削る（長押しで連打） |
| Shift + Space | カーソル位置に肉盛り溶接（山なりに広がる） |
| Tab | 赤青の判定色の表示を切り替える（オフが前工程の見え方 = 帯だけ） |
| Enter / N | 次の素材を流す |
| R | 同じシードで最初から |

---

## フォルダ構成

```
project.godot          4.7 / Compatibility / 1280x720 / 翻訳 CSV 登録
data/game_params.gd    全パラメータ(@export)。設計書「パラメータ初期値」
data/game_params.tres  上のインスタンス。インスペクタで値を変えて調整する
scripts/part.gd        棒のモデル(無段階の輪郭)と合否判定、削り・溶接
scripts/part_generator.gd  袋方式 + シード付き乱数
scripts/blade.gd       前工程の刃(ばね・ダンパ慣性、刃幅つき掃引切削)
scripts/tool_input.gd  後工程のキーボード入力(カーソル移動、工具、Shift で溶接、自前キーリピート)
scripts/part_view.gd   輪郭 + 公差帯 + 赤青の描画。刃とカーソルの重ね描きもここ
scripts/game.gd        進行(タイトル→前工程→後工程→リザルト)、制限時間、スコア、仮テーマ
scripts/title.gd       タイトル画面(遊び方、シード入力、言語切替)
scripts/front_stage.gd 前工程の画面(刃、完成 / パス / SHIFT CHANGE、時間ロック)
scripts/back_stage.gd  後工程の画面(在庫、作業台、ゲージ、OK / 破棄、時間ロック)
scripts/result.gd      リザルト画面
scripts/ui_text.gd     表示文字列の組み立て(翻訳キーを引く)
scripts/save_data.gd   ベストスコアと言語設定の保存
scripts/sfx.gd         効果音の再生(assets/sfx/ のファイルを名前で鳴らす)
tools/make_placeholder_sfx.py  仮の効果音を合成するスクリプト(Python 標準ライブラリのみ)
assets/sfx/            効果音。assets/fonts/ はフォント
scripts/sandbox.gd     検証用サンドボックス
scenes/                main.tscn(メイン), title / front_stage / back_stage / result, sandbox, part_view
tests/test_core.gd     コアロジックのヘッドレス自動テスト
tests/test_game.gd     通しプレイのヘッドレス自動テスト(メインシーンを読み込んで一周させる)
i18n/strings.csv       en / ja の文言(キーのみ用意)
export_presets.cfg     Web / Windows のエクスポート設定(出力先 build/)
docs/DESIGN.md         設計書
```

---

## コア API の使い方

### 単位
- 太さは全て**半径**。設計書の「直径 100 / 穴 60〜80」は半径 50 / 30〜40 として扱う
- 長さ方向は `bar_length`（既定 100）を全長とする長さ単位。刃や工具の幅、カーソル速度もこの単位
- 棒は `sample_count`（既定 200）個のサンプルに分けて半径を持つ。設計書の「N 区間」は廃止し、無段階の輪郭にした

### GameParams（`data/game_params.gd`）
全ての調整値。`data/game_params.tres` をインスペクタで編集する。
`tolerance_of(tol_class)` / `score_of(tol_class)` で公差クラス（0 緩 / 1 中 / 2 厳）から値を引く。

### Part（`scripts/part.gd`）
```gdscript
var part := generator.take_next()       # PartGenerator から受け取る
part.radii                              # サンプルごとの半径(PackedFloat32Array)
part.target                             # サンプルごとの目標半径(ゲージの形)。円筒 / 段 / テーパー
part.shape_kind, part.shape_name()      # Part.Shape の種類と英語名(翻訳キー UI_SHAPE_*)
part.radius_at(x), part.target_at(x)    # x の位置の半径と目標
part.lower_limit(i)                     # サンプル i の帯の下限(目標 - 公差)
part.cut_to(i, r)                       # サンプル i を半径 r まで削る(太くはならない)
part.cut_range(x0, x1, r)               # 範囲を r まで削る
part.cut_at(x, params.cut_half_width, params.cut_step)        # 後工程の削り 1 打(ゲージに沿って均す)
part.max_excess(x0, x1)                 # 範囲内で目標から一番はみ出している量(正なら太すぎ)
part.find_first_thin()                  # 細すぎる最初のサンプル番号(無ければ -1)
part.weld_at(x, params.weld_half_width, params.weld_amount)   # 肉盛り溶接 1 打(山なり)
part.is_all_cut()                       # 前工程「完成」ボタンの有効条件(全長を一度は削った)
part.sample_state(i)                    # +1 太すぎ(赤) / -1 細すぎ(青) / 0 公差内
part.is_pass()                          # 検品の合否
part.score, part.tol_class, part.hole_radius, part.tolerance, part.id, part.bar_length
```
`hole_radius` は目標の最大値（ゲージの一番広い所）で、判定には使わない。判定は `target` とサンプルごとに比べる。

### PartGenerator（`scripts/part_generator.gd`）
```gdscript
var generator := PartGenerator.new(params, seed)  # seed < 0 でランダム
generator.seed_value          # 結果画面に表示するシード
generator.peek_next()         # 次に流れてくる部品(公差が事前に見える)
generator.take_next()         # 取り出す
```
袋方式（緩 2・中 2・厳 1 をシャッフルして使い切る）、目標の形（`shape_weights` で円筒 / テーパー / なだらかな段 / 波 / 膨らみ・くびれの出やすさ）、半径はシードから決まる。同じシードなら同じ列になる。全ての形は目標の傾きが `max_target_slope`（0.4）を超えないよう、遷移長・振幅・半幅が自動で調整される。`build_target(shape)` で形だけ作ることもできる。

### Blade（`scripts/blade.gd`、Node）
座標は画面 px ではなく「棒の座標」（x = 0〜bar_length、y = 半径）。変換は PartView が持つ。
```gdscript
blade.setup(params, part, start_pos)
blade.set_target(view.local_to_bar(view.to_local(get_global_mouse_position())))
blade.set_cutting(左ボタンが押されているか)
blade.step(delta)             # _process で毎フレーム
blade.cut.connect(...)        # 削れた瞬間(火花・音)。1 更新につき最大 1 回
blade.half_width              # 刃の半幅(描画に使う)
blade.adjust_width(±params.blade_width_wheel_step)  # ホイールで幅を変える。上限・下限で止まる
blade.width_changed.connect(...)
```
刃には幅がある（初期値 `blade_half_width`、範囲 `blade_half_width_min`〜`max`）。広い刃は速いが慣性の行き過ぎが広く出る。1 フレームで大きく動いても線分で掃引するので途中を飛ばさない。粗さの源は慣性だけで乱数は無い。

### ToolInput（`scripts/tool_input.gd`、Node）
```gdscript
tool_input.setup(params, part.bar_length)
tool_input.cursor_x                     # カーソル位置(描画に使う)
tool_input.tool_action.connect(func(x, weld): ...)  # weld=true なら盛る
tool_input.cursor_moved.connect(...)
tool_input.enabled = false              # 検品中など入力を止める(押しっぱなしも解除)
```
← → / A D でカーソル、Space / Z で工具、Shift で削る→盛るが切り替わる。物理キーコードで判定し、キーリピートは `key_repeat_delay` / `key_repeat_interval` で自前実装。
`set_direction(dir)` と `fire_tool(weld)` で外部入力（ボタンなど）からも操作できる。

### PartView（`scripts/part_view.gd`、Node2D）
`set_part(part)` して `queue_redraw()`。`length_px` と `px_per_unit` で大きさを変えられるので、在庫のミニ表示にも作業台にも使える。`bar_to_local` / `local_to_bar` で棒の座標と px を相互変換する。
`show_state_colors = false` にすると赤青の判定色を塗らず、公差帯だけを見せる。**前工程の画面では false、後工程では true** にする（SHIFT CHANGE した瞬間に在庫が赤青で染まる演出）。

---

## 残り作業

進行と仮の画面は実装済み。残りは次のとおり。

1. **調整**: 実際に通しで遊び、調整の順序（下記）に沿って刃の慣性 → 公差 → 後工程の速さ → 得点を決める。今の公差は 4 / 3.5 / 3 で 3 段階の差がほぼ無い
2. **音**: 再生の仕組みと仮の合成音は入っている。本番の音を探して `assets/sfx/` に同じ名前で置く（上の「効果音」の表）。優先は切削ループ、合格と不合格、溶接、SHIFT CHANGE の順。BGM は未対応
3. **見た目**: 画面モックに合わせた Theme とレイアウト、タイトルの操作説明の図解、日本語フォントの同梱
4. **演出**: 棒の回転を示す縞、切削の火花、交代した瞬間に在庫が赤青に染まる見せ方、検品の合否の動き
5. **提出**: GitHub 公開リポジトリへ push、itch.io に Web zip と Windows zip をアップロード（締切 2026-12-01 13:37 PST）

---

## 設計書への指摘（実装時に決めたこと）

- **区間 → 無段階**: 設計書の「N 区間 + 数字キー」はやめ、棒を 200 サンプルの無段階の輪郭にした。後工程はカーソル式（← → で位置、Space で削る、Shift+Space で盛る）。難しさの源は「狙った位置に止める」「Shift の切り替え」「連打の行き過ぎ」
- **穴 → ゲージ**: 目標は「穴の半径 1 つ」ではなく「サンプルごとの目標半径」。円筒のほかテーパー・なだらかな段・波・膨らみ・くびれが出る。題材は「穴に通す」から「ゲージ（型）に当てる」に変える。型に入らなければ太すぎ、型との隙間が公差を超えればガタつき
- **垂直な段は出さない**: 刃に幅があるので、段差 > 公差の段は境界をまたいだ瞬間に高い側を削ってしまい、腕に関係なく入らない（理不尽になる）。代わりに全ての形の傾きに上限 `max_target_slope`（0.4）を置く。平らな刃で斜面をなぞると「刃の半幅 × 傾き」だけ低く仕上がるので、狭い刃（半幅 1.5 → 誤差 0.6）なら公差 1 にも入り、広い刃（半幅 8 → 誤差 3.2）だと緩い公差にしか入らない。これは tests/test_core.gd の「公平性」テストで保証している
- **単位の混在**: 設計書は直径と半径が混ざっていたので内部は半径で統一した
- **刃の慣性**: ばね・ダンパの 2 次系。`blade_damping` を下げると行き過ぎが増える。既定値（剛性 60 / 減衰 6）は減衰比 0.39 で、目標の約 25% 行き過ぎる
- **刃の幅**: 無段階なので刃に幅（`blade_half_width`）が無いと掃引に隙間ができて「全長を削った」判定に届かない。幅はマウスホイールで 0.5〜8.0 の間で変えられる（前工程内の「速いが粗い / 遅いが丁寧」の選択肢）
- **溶接の形**: 中心で `weld_amount`、`weld_half_width` で 0 になる山なり（余弦）。端からはみ出す分は捨てる
- **公差**: 無段階だと曲線のどこか 1 点でも外れると不合格になるので、「厳しい = 1」はかなり厳しい。調整順序の 2 番目で合わせ直す
- **前工程のガイド**: 公差帯は見せるが、赤青の判定色は前工程では出さない（`PartView.show_state_colors = false`）。目標は分かるが入っているかは目で測るしかなく、丁寧な人ほど時間を使う。後工程に交代した瞬間に在庫が赤青で染まる
- **後工程の削りはゲージに沿って均す**: `cut_at` は窓の中で「目標から一番はみ出している量」を 1 打ぶん下げ、それより上の出っ張りをその量に揃える。目標との差で均すので曲線の目標にも沿う。以前の「窓内を一律に下げる」方式は形が平行移動するだけで、でこぼこや溶接の山を直せず、厳しい公差では微調整が不可能だった（公差の 3 段階が成立しなかった）。今は細すぎる所を溶接してから均せば、どんな形からでも公差 1 に入れられる（tests/test_core.gd の `test_back_stage_is_solvable` で保証）。叩きすぎると帯の下に抜けるので「どこで止めるか」が腕になる。公差は `cut_step`（0.5）以上にすること
- **破棄ボタン**: 仕上げは必ず可能になったが、残り時間に対して割に合わない部品を捨てる手段として、時間ロック付きの破棄ボタン（モックでは SCRAP）は残す
- **テーマ表現**: 1 回きりの切り替えは「SHIFT CHANGE（シフト交代）」と呼ぶ

### 調整の順序（設計書より）
1. 刃の慣性（`blade_stiffness` / `blade_damping`）で前工程の誤差幅を決める
2. 公差 3 段階（`tolerances`）を「入る / ぎりぎり / 入らない」になるよう合わせる
3. 後工程の操作速度（`cursor_speed` / `cursor_tap_step` / `cut_step` / `cut_half_width` / `key_repeat_*`）
4. 得点（`scores`）を実測の所要時間から計算し直す

---

## ビルドとテスト

Godot の実行ファイルを `GODOT` とする（Steam 版なら `C:\Program Files (x86)\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe`）。

```bash
# コアロジックの自動テスト(エディタ不要)
GODOT --headless --path . -s tests/test_core.gd
```

```bash
# 通しプレイの自動テスト(タイトル → 前工程 → 後工程 → リザルト)
GODOT --headless --path . -s tests/test_game.gd
```

```bash
# Web ビルド(build/web/ に出力。itch.io には build/web をまとめて zip にして上げる)
GODOT --headless --path . --export-release Web build/web/index.html
```

```bash
# Windows ビルド
GODOT --headless --path . --export-release Windows build/windows/FactoryShift.exe
```

itch.io 側の設定: 「Kind of project = HTML」「This file will be played in the browser」にチェック。Web プリセットはスレッド無効なので SharedArrayBuffer の設定は不要。

---

## ライセンス
MIT（[LICENSE](LICENSE)）。Copyright (c) 2026 tengan

## クレジット
- フォント: IBM Plex Sans JP（Copyright © 2017 IBM Corp.）。SIL Open Font License 1.1 で配布。ライセンス全文は [assets/fonts/OFL.txt](assets/fonts/OFL.txt)。入手元は Google Fonts（https://github.com/google/fonts/tree/main/ofl/ibmplexsansjp）
- 効果音: 現在は全て自作の合成音（`tools/make_placeholder_sfx.py` で生成）。外部の素材に差し替えたら、ここに作者名・入手元・ライセンスを書く
- エンジン: Godot Engine 4.7（MIT License）
