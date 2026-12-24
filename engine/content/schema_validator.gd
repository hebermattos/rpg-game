extends RefCounted
## Runtime validator for the deliberately small JSON Schema subset used in P0.
## Only trusted, shipped schemas are accepted by the manifest loader.

const SUPPORTED := ["$schema", "title", "type", "required", "additionalProperties",
	"properties", "enum", "pattern", "minLength", "maxLength", "default",
	"items", "minItems", "maxItems", "minimum", "maximum", "maxProperties", "propertyNames", "uniqueItems"]
const MAX_ERRORS := 64

static func validate(value: Variant, schema: Dictionary, path: String = "$") -> Array[String]:
	var errors: Array[String] = []
	_validate(value, schema, path, {}, errors)
	return errors

static func _validate(value: Variant, schema: Dictionary, path: String, patterns: Dictionary, errors: Array[String]) -> void:
	if errors.size() >= MAX_ERRORS:
		return
	for keyword: Variant in schema:
		if not SUPPORTED.has(keyword):
			_append(errors, "%s: unsupported schema keyword '%s'" % [path, keyword])
			return
	var valid_type := true
	match schema.get("type", ""):
		"object":
			valid_type = value is Dictionary
		"array":
			valid_type = value is Array
		"string":
			valid_type = value is String
		"integer":
			valid_type = value is int or (value is float and is_finite(value) and floor(value) == value)
		"number":
			valid_type = value is int or (value is float and is_finite(value))
		"boolean":
			valid_type = value is bool
		_:
			_append(errors, "%s: unsupported or missing schema type" % path)
			return
	if not valid_type:
		_append(errors, "%s: expected %s" % [path, schema["type"]])
		return
	if schema.has("enum") and not schema["enum"].has(value):
		_append(errors, "%s: value is not one of the allowed values" % path)
	if value is int or value is float:
		if schema.has("minimum") and value < schema["minimum"]:
			_append(errors, "%s: value below minimum" % path)
		if schema.has("maximum") and value > schema["maximum"]:
			_append(errors, "%s: value above maximum" % path)
	if value is Dictionary:
		if schema.has("maxProperties") and value.size() > schema.maxProperties:
			_append(errors, "%s: too many properties" % path)
			return
		var properties: Dictionary = schema.get("properties", {})
		for key: String in schema.get("required", []):
			if not value.has(key):
				_append(errors, "%s.%s: required property is missing" % [path, key])
		for key: Variant in value:
			if errors.size() >= MAX_ERRORS:
				return
			if schema.has("propertyNames"):
				_validate(key, schema.propertyNames, "%s (property name)" % path, patterns, errors)
			if properties.has(key):
				_validate(value[key], properties[key], "%s.%s" % [path, key], patterns, errors)
			elif schema.get("additionalProperties", true) is Dictionary:
				_validate(value[key], schema["additionalProperties"], "%s.%s" % [path, key], patterns, errors)
			elif schema.get("additionalProperties", true) == false:
				_append(errors, "%s.%s: unknown property" % [path, key])
	if value is Array:
		if schema.get("uniqueItems", false):
			var seen: Array = []
			for item: Variant in value:
				if seen.has(item):
					_append(errors, "%s: duplicate array item" % path)
					break
				seen.append(item)
		if schema.has("minItems") and value.size() < schema["minItems"]:
			_append(errors, "%s: too few items" % path)
		if schema.has("maxItems") and value.size() > schema["maxItems"]:
			_append(errors, "%s: too many items" % path)
			return
		if schema.has("items"):
			for index in value.size():
				if errors.size() >= MAX_ERRORS:
					return
				_validate(value[index], schema["items"], "%s[%d]" % [path, index], patterns, errors)
	if value is String:
		if schema.has("minLength") and value.length() < schema["minLength"]:
			_append(errors, "%s: string is too short" % path)
		if schema.has("maxLength") and value.length() > schema["maxLength"]:
			_append(errors, "%s: string is too long" % path)
		if schema.has("pattern"):
			var pattern: String = schema.pattern
			if not patterns.has(pattern):
				var compiled := RegEx.new()
				patterns[pattern] = compiled if compiled.compile(pattern) == OK else null
			var regex: RegEx = patterns[pattern]
			if regex == null:
				_append(errors, "%s: invalid schema pattern" % path)
			elif regex.search(value) == null:
				_append(errors, "%s: string does not match required pattern" % path)

static func _append(errors: Array[String], message: String) -> void:
	if errors.size() < MAX_ERRORS:
		errors.append(message)
