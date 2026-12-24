extends RefCounted
## The version of an app, as the engine reads and compares it: numbers with dots between them. What
## comes after a `+` counts for nothing.

const AppVersion := preload("app_version.gd")

const LONGEST := 32
const PATTERN := "\\A([0-9]+(?:\\.[0-9]+)*)(?:\\+[0-9A-Za-z.-]+)?\\z"

const MISSING := "0"

## As digits and without zeros in front, so that a long one loses none of them.
var _numbers: PackedStringArray = []


## Null for anything that the engine can't read, such as `v1.4`, `1.4.0-beta` or an empty text.
static func read(text: String) -> AppVersion:
	var found := RegEx.create_from_string(PATTERN).search(text)
	if text.length() > LONGEST or not found:
		return null

	var version := AppVersion.new()
	for number: String in found.get_string(1).split("."):
		var digits := number.lstrip("0")
		version._numbers.append(digits if digits else MISSING)
	return version


## Number by number, and one that is missing is 0: `1.9.9` is older than `1.10`, and `1.4` isn't
## older than `1.4.0`.
func is_older_than(other: AppVersion) -> bool:
	for index: int in maxi(_numbers.size(), other._numbers.size()):
		var mine := _number_at(index)
		var theirs := other._number_at(index)
		if mine != theirs:
			var is_as_long := mine.length() == theirs.length()
			return mine < theirs if is_as_long else mine.length() < theirs.length()
	return false


func _number_at(index: int) -> String:
	return _numbers[index] if index < _numbers.size() else MISSING
