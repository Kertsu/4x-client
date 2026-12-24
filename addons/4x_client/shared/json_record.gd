extends RefCounted
## One object of parsed JSON, read with the types its fields should have.
##
## Reading never stops halfway. A field that is missing or has another type reads as empty and is
## noted in `problems`, so you read a whole document and judge it once at the end. A field that may
## be missing is read with the value it then has: `level.numbers("cost", {})`.

const IsoTime := preload("iso_time.gd")
const JsonRecord := preload("json_record.gd")

## What is wrong, each entry with its place. Every record of one document adds to the same list.
var problems: Array[String]

var _fields: Dictionary
var _path: String


## `path` says where in the document `value` is. It is empty for the document itself.
static func of(value: Variant, path: String, noted: Array[String]) -> JsonRecord:
	var made := JsonRecord.new()
	made.problems = noted
	made._path = path

	if value is Dictionary:
		made._fields = value
	else:
		noted.append("%s should be an object" % (path if path else "it"))

	return made


func names() -> Array:
	return _fields.keys()


## False for null too.
func has(field: String) -> bool:
	return _fields.get(field) != null


## The same object, for something of a kind that this version doesn't know: whatever is missing or
## has another type reads as empty, and isn't a problem.
func without_complaints() -> JsonRecord:
	return JsonRecord.of(_fields, _path, [])


## The value as it is, for a field that can have more than one type.
func raw(field: String, if_missing: Variant = null) -> Variant:
	return _read(field, if_missing)


func text(field: String, if_missing: Variant = null) -> String:
	var value: Variant = _read(field, if_missing)
	if value is String:
		return value

	_note(field, "a text")
	return ""


func flag(field: String, if_missing: Variant = null) -> bool:
	var value: Variant = _read(field, if_missing)
	if value is bool:
		return value

	_note(field, "true or false")
	return false


func number(field: String, if_missing: Variant = null) -> float:
	var value: Variant = _read(field, if_missing)
	if value is float or value is int:
		return type_convert(value, TYPE_FLOAT)

	_note(field, "a number")
	return 0.0


func whole_number(field: String, if_missing: Variant = null) -> int:
	return int(number(field, if_missing))


## A moment such as `2026-01-31T12:00:00.000Z`, in Unix milliseconds.
func moment_ms(field: String) -> int:
	var value := text(field)
	if IsoTime.is_valid(value):
		return IsoTime.to_unix_ms(value)

	_note(field, "a moment in UTC")
	return 0


## A moment as a content pack writes it, such as `2026-01-31T14:00:00+02:00`.
func pack_moment_ms(field: String, if_missing: int) -> int:
	if not has(field):
		return if_missing

	var value := text(field)
	if IsoTime.is_valid_in_pack(value):
		return IsoTime.pack_to_unix_ms(value)

	_note(field, "a moment")
	return if_missing


func list(field: String, if_missing: Variant = null) -> Array:
	var value: Variant = _read(field, if_missing)
	if value is Array:
		return value

	_note(field, "a list")
	return []


func record(field: String, if_missing: Variant = null) -> JsonRecord:
	return JsonRecord.of(_read(field, if_missing), _path_to(field), problems)


func records(field: String, if_missing: Variant = null) -> Array[JsonRecord]:
	var found: Array[JsonRecord] = []
	for entry: Variant in list(field, if_missing):
		found.append(JsonRecord.of(entry, "%s[%d]" % [_path_to(field), found.size()], problems))
	return found


## An object of numbers by id, such as a cost.
func numbers(field: String, if_missing: Variant = null) -> Dictionary[String, float]:
	var found: Dictionary[String, float] = {}
	var entries := record(field, if_missing)
	for id: String in entries.names():
		found[id] = entries.number(id)
	return found


## An object of whole numbers by id, such as units.
func whole_numbers(field: String, if_missing: Variant = null) -> Dictionary[String, int]:
	var found: Dictionary[String, int] = {}
	var entries := record(field, if_missing)
	for id: String in entries.names():
		found[id] = entries.whole_number(id)
	return found


func _read(field: String, if_missing: Variant) -> Variant:
	return _fields[field] if has(field) else if_missing


func _note(field: String, expected: String) -> void:
	problems.append("%s should be %s" % [_path_to(field), expected])


func _path_to(field: String) -> String:
	return "%s.%s" % [_path, field] if _path else field
