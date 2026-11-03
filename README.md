# Shift Change（仮題）

Game Off 2026（テーマ: SHIFT）向けの 3 分スコアアタック。
「責任のシフト」= 前工程の手抜きが後工程に押し付けられる、を一人二役で体験する工場ゲーム。

*A 3-minute score-attack factory game for Game Off 2026 (theme: SHIFT). You play both the rough lathe operator and the finishing worker, and the time you save in the front stage is the time you pay in the back stage. Built with Godot 4.7.*

- エンジン: Godot 4.7.2（Compatibility レンダラー。Web 配布前提）
- 配布: Web（itch.io ブラウザ版）+ Windows
- 設計書: [docs/DESIGN.md](docs/DESIGN.md)
- ジャム: https://itch.io/jam/game-off-2026（提出締切 2026-12-01 13:37 PST、公開 GitHub リポジトリが必須）

---

## 現在の状態

**コア（ロジック）だけ実装済み。画面・演出・音は未実装。**

`scenes/sandbox.tscn` を実行すると、1 本の棒を前工程操作（マウス）と後工程操作（数字キー）で加工できる検証用画面が開く。本番の画面ではなく、コア API の使い方の実例。

| 操作 | 効果 |
|---|---|
| マウス移動 | 刃を動かす（X = 長さ方向、Y = 切り込みの深さ。軸に近いほど深い） |
| 左ボタン押しっぱなし | 刃が棒に当たって削れる |
| 1〜0 キー | 対応する区間を 0.5 削る（長押しでリピート） |
| Shift + 1〜0 | 対応する区間に肉盛り溶接（隣にも広がる） |
| Enter / N | 次の素材を流す |
| R | 同じシードで最初から |

---

## フォルダ構成

```
project.godot          4.7 / Compatibility / 1280x720 / 翻訳 CSV 登録
data/game_params.gd    全パラメータ(@export)。設計書「パラメータ初期値」
data/game_params.tres  上のインスタンス。インスペクタで値を変えて調整する
scripts/part.gd        棒のモデルと合否判定
scripts/part_generator.gd  袋方式 + シード付き乱数
scripts/blade.gd       前工程の刃(ばね・ダンパ慣性、掃引切削)
scripts/key_repeat.gd  後工程の数字キー入力(自前キーリピート、Shift で溶接)
scripts/part_view.gd   輪郭 + 公差帯 + 赤青の最小描画
scripts/sandbox.gd     検証用サンドボックス
scenes/                sandbox.tscn, part_view.tscn
tests/test_core.gd     ヘッドレス自動テスト
i18n/strings.csv       en / ja の文言(キーのみ用意)
export_presets.cfg     Web / Windows のエクスポート設定(出力先 build/)
docs/DESIGN.md         設計書
```

---

## コア API の使い方

### 単位
内部は全て**半径**で統一している。設計書の「直径 100 / 穴 60〜80」は半径 50 / 30〜40 として扱う。

### GameParams（`data/game_params.gd`）
全ての調整値。`data/game_params.tres` をインスペクタで編集する。
`tolerance_of(tol_class)` / `score_of(tol_class)` で公差クラス（0 緩 / 1 中 / 2 厳）から値を引く。

### Part（`scripts/part.gd`）
```gdscript
var part := generator.take_next()       # PartGenerator から受け取る
part.radii                              # 区間ごとの半径(PackedFloat32Array)
part.cut_to(i, r)                       # 区間 i を半径 r まで削る(太くはならない)
part.cut_step(i, params.cut_step)       # 後工程の 1 打
part.weld(i, params.weld_amount, params.weld_spread)  # 肉盛り溶接(隣にも広がる)
part.is_all_sections_cut()              # 前工程「完成」ボタンの有効条件
part.section_state(i)                   # +1 太すぎ(赤) / -1 細すぎ(青) / 0 公差内
part.is_pass()                          # 検品の合否
part.score, part.tol_class, part.hole_radius, part.tolerance, part.id
```

### PartGenerator（`scripts/part_generator.gd`）
```gdscript
var generator := PartGenerator.new(params, seed)  # seed < 0 でランダム
generator.seed_value          # 結果画面に表示するシード
generator.peek_next()         # 次に流れてくる部品(公差が事前に見える)
generator.take_next()         # 取り出す
```
袋方式（緩 2・中 2・厳 1 をシャッフルして使い切る）と穴の半径はシードから決まる。同じシードなら同じ列になる。

### Blade（`scripts/blade.gd`、Node）
座標は画面 px ではなく「区間座標」（x = 区間位置 0〜N、y = 半径）。変換は PartView が持つ。
```gdscript
blade.setup(params, part, start_pos)
blade.set_target(view.local_to_section(view.to_local(get_global_mouse_position())))
blade.set_cutting(左ボタンが押されているか)
blade.step(delta)             # _process で毎フレーム
blade.section_cut.connect(...)  # 削れた瞬間(火花・音)
```
1 フレームで複数区間を跨いでも中間を飛ばさない（掃引処理）。粗さの源は慣性だけで乱数は無い。

### SectionKeyInput（`scripts/key_repeat.gd`、Node）
```gdscript
key_input.setup(params, part.section_count())
key_input.section_action.connect(func(i, weld): ...)  # weld=true なら盛る
key_input.enabled = false     # 検品中など入力を止める(押しっぱなしも解除)
```
物理キーコードで判定し、キーリピートは `key_repeat_delay` / `key_repeat_interval` で自前実装。

### PartView（`scripts/part_view.gd`、Node2D）
`set_part(part)` して `queue_redraw()`。`length_px` と `px_per_unit` で大きさを変えられるので、在庫のミニ表示にも作業台にも使える。`section_to_local` / `local_to_section` で区間座標と px を相互変換する。

---

## 残り作業（画面・演出・音）

1. **Main の状態機械**: Title → Front → Back → Result。180 秒タイマーは両工程で共有
2. **前工程画面**: 素材の流入、次素材の公差プレビュー（`peek_next`）、完成（`is_all_sections_cut` が条件）/ パス（3 秒ロック）/ SHIFT CHANGE ボタン。残り時間が少ないときはボタンを点滅、在庫 0 なら確認ダイアログ
3. **後工程画面**: 在庫グリッド（公差クラス・得点・赤青ミニ輪郭）、作業台、穴へのドラッグで検品（この間 `key_input.enabled = false`）、OK で確定、不合格は 5 秒ロック、作業台へ戻すのはペナルティ無し
4. **時間切れ**: 入力を即時無効化し、加工中・未処理の部品は 0 点でリザルトへ
5. **タイトル**: 操作説明 2 枚（前工程 / 後工程）、シード入力、言語切替（`TranslationServer.set_locale("ja")`）
6. **リザルト**: スコア、シード表示、ベスト更新（`user://` に保存）、同じシードで再挑戦
7. **音**: 旋盤回転ループ、切削、溶接、合格、不合格、残り 30 秒警告、ボタン音（投票カテゴリに Audio がある）
8. **演出**: 棒の回転を示す縞、切削の火花（`Blade.section_cut`）、穴を通過するアニメ
9. **提出**: GitHub 公開リポジトリへ push、itch.io に Web zip と Windows zip をアップロード

---

## 設計書への指摘（実装時に決めたこと）

- **単位の混在**: 設計書は直径と半径が混ざっていたので内部は半径で統一した
- **刃の慣性**: ばね・ダンパの 2 次系。`blade_damping` を下げると行き過ぎが増える。既定値（剛性 60 / 減衰 6）は減衰比 0.39 で、目標の約 25% 行き過ぎる
- **区間飛ばし**: 速く動かしても線分で掃引するので、中間の区間も削れる
- **溶接の端**: 区間 1 / 10 の外側への広がりは捨てる
- **テーマ表現**: 1 回きりの切り替えは「SHIFT CHANGE（シフト交代）」と呼ぶ

### 調整の順序（設計書より）
1. 刃の慣性（`blade_stiffness` / `blade_damping`）で前工程の誤差幅を決める
2. 公差 3 段階（`tolerances`）を「入る / ぎりぎり / 入らない」になるよう合わせる
3. 後工程の操作速度（`cut_step` / `key_repeat_*`）
4. 得点（`scores`）を実測の所要時間から計算し直す

---

## ビルドとテスト

Godot の実行ファイルを `GODOT` とする（Steam 版なら `C:\Program Files (x86)\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe`）。

```bash
# 自動テスト(エディタ不要)
GODOT --headless --path . -s tests/test_core.gd
```

```bash
# Web ビルド(build/web/ に出力。itch.io には build/web をまとめて zip にして上げる)
GODOT --headless --path . --export-release Web build/web/index.html
```

```bash
# Windows ビルド
GODOT --headless --path . --export-release Windows build/windows/ShiftChange.exe
```

itch.io 側の設定: 「Kind of project = HTML」「This file will be played in the browser」にチェック。Web プリセットはスレッド無効なので SharedArrayBuffer の設定は不要。

---

## ライセンス
MIT（[LICENSE](LICENSE)）。著作権者名は要記入。
