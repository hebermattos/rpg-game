extends RefCounted
## Runtime validator for the deliberately small JSON Schema subset used in P0.
## Only trusted, shipped schemas are accepted by the manifest loader.

const SUPPORTED := ["$schema", "title", "type", "required", "additionalProperties",
	"properties", "enum", "pattern", "minLength", "maxLength", "default",
	"items", "minItems", "maxItems", "minimum", "maximum"]

static func validate(value: Variant, schema: Dictionary, path: String = "$") -> Array[String]:
	var errors: Array[String] = []
	for keyword: Variant in schema:
		if not SUPPORTED.has(keyword):
			errors.append("%s: unsupported schema keyword '%s'" % [path, keyword])
	if not errors.is_empty():
		return errors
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
		"boolean":
			valid_type = value is bool
		_:
			errors.append("%s: unsupported or missing schema type" % path)
			return errors
	if not valid_type:
		errors.append("%s: expected %s" % [path, schema["type"]])
		return errors
	if schema.has("enum") and not schema["enum"].has(value):
		errors.append("%s: value is not one of the allowed values" % path)
	if value is int or value is float:
		if schema.has("minimum") and value < schema["minimum"]:
			errors.append("%s: value below minimum" % path)
		if schema.has("maximum") and value > schema["maximum"]:
			errors.append("%s: value above maximum" % path)
	if value is Dictionary:
		var properties: Dictionary = schema.get("properties", {})
		for key: String in schema.get("required", []):
			if not value.has(key):
				errors.append("%s.%s: required property is missing" % [path, key])
		for key: Variant in value:
			if properties.has(key):
				errors.append_array(validate(value[key], properties[key], "%s.%s" % [path, key]))
			elif schema.get("additionalProperties", true) is Dictionary:
				errors.append_array(validate(value[key], schema["additionalProperties"], "%s.%s" % [path, key]))
			elif schema.get("additionalProperties", true) == false:
				errors.append("%s.%s: unknown property" % [path, key])
	if value is Array:
		if schema.has("minItems") and value.size() < schema["minItems"]:
			errors.append("%s: too few items" % path)
		if schema.has("maxItems") and value.size() > schema["maxItems"]:
			errors.append("%s: too many items" % path)
		if schema.has("items"):
			for index in value.size():
				errors.append_array(validate(value[index], schema["items"], "%s[%d]" % [path, index]))
	if value is String:
		if schema.has("minLength") and value.length() < schema["minLength"]:
			errors.append("%s: string is too short" % path)
		if schema.has("maxLength") and value.length() > schema["maxLength"]:
			errors.append("%s: string is too long" % path)
		if schema.has("pattern"):
			var regex := RegEx.new()
			if regex.compile(schema["pattern"]) != OK:
				errors.append("%s: invalid schema pattern" % path)
			elif regex.search(value) == null:
				errors.append("%s: string does not match required pattern" % path)
	return errors
