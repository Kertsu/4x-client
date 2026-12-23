extends RefCounted
## Writes JSON that every reader takes. Godot's own has two faults with what a player can type or
## paste: it writes a vertical tab as `\v`, which JSON doesn't know, and leaves other control
## characters as they are.

const FIRST_PRINTABLE := 0x20

## A `\v` whose backslash isn't one of an escaped pair.
const VERTICAL_TAB := "(?<!\\\\)(?:\\\\\\\\)*\\K\\\\v"


## With every digit of a number when `is_exact`.
static func of(value: Variant, is_exact: bool = false) -> String:
	var text := JSON.stringify(value, "", true, is_exact)
	if text.contains("\\v"):
		text = RegEx.create_from_string(VERTICAL_TAB).sub(text, "\v", true)
	for code: int in range(1, FIRST_PRINTABLE):
		text = text.replace(String.chr(code), "\\u%04x" % code)
	return text
