extends RefCounted
## Strict, bounded lexical/structural checks before Godot's permissive JSON parser.
## Rejects duplicate decoded object keys and numbers outside exact integer range.

const MAX_DEPTH := 64
const MAX_NUMBER := 9007199254740991 # Integer literal avoids float-literal rounding.
var source := ""
var cursor := 0
var error := ""

func check(text: String) -> String:
	source = text
	cursor = 0
	error = ""
	_value(0)
	_space()
	if error.is_empty() and cursor != source.length():
		_fail("Unexpected trailing content")
	return error

func _fail(message: String) -> void:
	if error.is_empty():
		error = "%s at character %d" % [message, cursor + 1]

func _peek() -> String:
	return source[cursor] if cursor < source.length() else ""

func _space() -> void:
	while cursor < source.length() and source[cursor] in [" ", "\t", "\r", "\n"]:
		cursor += 1

func _accept(token: String) -> bool:
	if _peek() == token:
		cursor += 1
		return true
	return false

func _value(depth: int) -> void:
	if not error.is_empty():
		return
	if depth > MAX_DEPTH:
		_fail("JSON nesting limit exceeded")
		return
	_space()
	match _peek():
		"{": _object(depth)
		"[": _array(depth)
		'"': _string()
		"t": _literal("true")
		"f": _literal("false")
		"n": _literal("null")
		_:
			if _peek() == "-" or _digit(_peek()):
				_number()
			else:
				_fail("Expected JSON value")

func _literal(token: String) -> void:
	if source.substr(cursor, token.length()) == token:
		cursor += token.length()
	else:
		_fail("Invalid literal")

func _object(depth: int) -> void:
	cursor += 1
	_space()
	if _accept("}"):
		return
	var keys: Dictionary = {}
	while error.is_empty():
		_space()
		if _peek() != '"':
			_fail("Expected object key")
			return
		var start := cursor
		_string()
		if not error.is_empty():
			return
		var parser := JSON.new()
		if parser.parse(source.substr(start, cursor - start)) != OK or not parser.data is String:
			_fail("Invalid object key")
			return
		if keys.has(parser.data):
			_fail("Duplicate JSON object key")
			return
		keys[parser.data] = true
		_space()
		if not _accept(":"):
			_fail("Expected colon")
			return
		_value(depth + 1)
		_space()
		if _accept("}"):
			return
		if not _accept(","):
			_fail("Expected comma or object end")

func _array(depth: int) -> void:
	cursor += 1
	_space()
	if _accept("]"):
		return
	while error.is_empty():
		_value(depth + 1)
		_space()
		if _accept("]"):
			return
		if not _accept(","):
			_fail("Expected comma or array end")

func _string() -> void:
	cursor += 1
	while cursor < source.length() and error.is_empty():
		var character := source[cursor]
		if source.unicode_at(cursor) < 32:
			_fail("Unescaped control character")
			return
		cursor += 1
		if character == '"':
			return
		if character != "\\":
			continue
		var escape := _peek()
		cursor += 1
		if escape == "u":
			var code := _hex_escape()
			if code == 0:
				_fail("NUL code points are not supported")
			elif code >= 0xD800 and code <= 0xDBFF:
				if source.substr(cursor, 2) != "\\u":
					_fail("Unpaired Unicode surrogate")
					return
				cursor += 2
				var low := _hex_escape()
				if low < 0xDC00 or low > 0xDFFF:
					_fail("Unpaired Unicode surrogate")
			elif code >= 0xDC00 and code <= 0xDFFF:
				_fail("Unpaired Unicode surrogate")
		elif escape not in ['"', "\\", "/", "b", "f", "n", "r", "t"]:
			_fail("Invalid string escape")
	_fail("Unterminated JSON string")

func _hex_escape() -> int:
	var digits := source.substr(cursor, 4)
	if digits.length() != 4:
		_fail("Invalid Unicode escape")
		return -1
	for digit: String in digits:
		if digit not in "0123456789abcdefABCDEF":
			_fail("Invalid Unicode escape")
			return -1
	if not digits.is_valid_hex_number(false):
		_fail("Invalid Unicode escape")
		return -1
	cursor += 4
	return digits.hex_to_int()

func _digit(character: String) -> bool:
	return character.length() == 1 and character >= "0" and character <= "9"

func _number() -> void:
	var start := cursor
	_accept("-")
	if _accept("0"):
		if _digit(_peek()):
			_fail("Leading zero in JSON number")
			return
	elif _digit(_peek()):
		while _digit(_peek()):
			cursor += 1
	else:
		_fail("Invalid JSON number")
		return
	if _accept("."):
		if not _digit(_peek()):
			_fail("Missing fraction digits")
			return
		while _digit(_peek()):
			cursor += 1
	if _accept("e") or _accept("E"):
		if not _accept("+"):
			_accept("-")
		if not _digit(_peek()):
			_fail("Missing exponent digits")
			return
		while _digit(_peek()):
			cursor += 1
	var value := source.substr(start, cursor - start).to_float()
	if not is_finite(value) or absf(value) > MAX_NUMBER:
		_fail("JSON number outside supported finite range")
