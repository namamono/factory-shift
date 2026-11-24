class_name SaveData
extends RefCounted
## ベストスコアと言語設定の保存。user:// に ConfigFile で書く(Web ではブラウザの保存領域)。

## 保存先。テストでは別のパスに差し替えて、本物のベストスコアを汚さないようにする
static var path := "user://save.cfg"


static func load_best() -> int:
	return int(_load().get_value("score", "best", 0))


static func save_best(score: int) -> void:
	var cfg := _load()
	cfg.set_value("score", "best", score)
	cfg.save(path)


## 保存された言語("en" / "ja")。未保存なら空文字
static func load_locale() -> String:
	return String(_load().get_value("settings", "locale", ""))


static func save_locale(locale: String) -> void:
	var cfg := _load()
	cfg.set_value("settings", "locale", locale)
	cfg.save(path)


static func _load() -> ConfigFile:
	var cfg := ConfigFile.new()
	cfg.load(path)  # 無ければ空のまま使う
	return cfg
