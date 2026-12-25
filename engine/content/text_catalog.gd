extends RefCounted
## Pure data-backed message formatting shared by views and gameplay state.

static var defaults: Dictionary = {}
static var placeholders: RegEx
var strings: Dictionary = {}
var locale := "en"
var content: Dictionary = {}

func _init(config: Dictionary = {}) -> void:
	if defaults.is_empty():
		var file := FileAccess.open("res://engine/content/strings.json", FileAccess.READ)
		if file != null:
			defaults = JSON.parse_string(file.get_as_text())
	locale = config.get("locale", "en")
	strings = defaults.duplicate()
	strings.merge(config.get("locales", {}).get(locale, {}), true)
	content = config.get("content_locales", {}).get(locale, {})

func content_label(key: String, fallback: String) -> String:
	return content.get(key, fallback)

func text(key: String, arguments: Array = []) -> String:
	var template: String = strings.get(key, key)
	if placeholders == null:
		placeholders = RegEx.create_from_string("[{]([0-9]+)[}]")
	var result := ""
	var cursor := 0
	for token in placeholders.search_all(template):
		result += template.substr(cursor, token.get_start() - cursor)
		var index := token.get_string(1).to_int()
		result += str(arguments[index]) if index >= 0 and index < arguments.size() else token.get_string()
		cursor = token.get_end()
	return result + template.substr(cursor)

static func validate(config: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	var locale: String = config.get("locale", "en")
	var locales: Dictionary = config.get("locales", {})
	if locale != "en" and not locales.has(locale):
		errors.append("Presentation: unknown locale '%s'" % locale)
	var catalog = new()
	var pattern := RegEx.new()
	pattern.compile("[{][0-9]+[}]")
	for language: String in locales:
		for key: String in locales[language]:
			if not catalog.strings.has(key):
				errors.append("Presentation: unknown text key '%s'" % key)
				continue
			var expected: Array = []
			var actual: Array = []
			for token in pattern.search_all(catalog.strings[key]):
				expected.append(token.get_string())
			for token in pattern.search_all(locales[language][key]):
				actual.append(token.get_string())
			expected.sort()
			actual.sort()
			if expected != actual:
				errors.append("Presentation: placeholder mismatch for '%s' in '%s'" % [key, language])
	return errors
