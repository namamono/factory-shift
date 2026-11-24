class_name UiText
extends RefCounted
## 画面に出す文字列の組み立て。翻訳キー(i18n/strings.csv)を引いて、部品の説明や時間表示を作る。
## 画面のスクリプトから共通で使う。

const TOL_KEYS: Array[String] = ["UI_TOL_LOOSE", "UI_TOL_MEDIUM", "UI_TOL_TIGHT"]
const SHAPE_KEYS: Array[String] = [
	"UI_SHAPE_CYLINDER", "UI_SHAPE_TAPER", "UI_SHAPE_SMOOTH_STEP", "UI_SHAPE_WAVE", "UI_SHAPE_BULGE"]


## 翻訳キーから現在の言語の文字列を引く
static func t(key: String) -> String:
	return String(TranslationServer.translate(key))


## 公差クラスの名前(緩い / 中 / 厳しい)
static func tol_name(part: Part) -> String:
	return t(TOL_KEYS[clampi(part.tol_class, 0, TOL_KEYS.size() - 1)])


## 形の名前(円筒 / テーパー / …)
static func shape_name(part: Part) -> String:
	return t(SHAPE_KEYS[clampi(part.shape_kind, 0, SHAPE_KEYS.size() - 1)])


## 「波 · 中 ±3.0 · 250 点」の形式
static func part_summary(part: Part) -> String:
	return "%s · %s ±%.1f · %d %s" % [shape_name(part), tol_name(part), part.tolerance, part.score, t("UI_POINTS")]


## 在庫カード用の短い形式「中 ±3.0 · 250」
static func part_short(part: Part) -> String:
	return "%s ±%.1f · %d" % [tol_name(part), part.tolerance, part.score]


## 残り時間を「分:秒」にする(切り上げ。0 未満は 0:00)
static func time_text(sec: float) -> String:
	var s := int(ceil(maxf(sec, 0.0)))
	@warning_ignore("integer_division")
	return "%d:%02d" % [s / 60, s % 60]
