extends "../part/part_state.gd"
## How far the base is from what the tables guarantee, as one answer of the server describes it.

const Answer := preload("../connection/answer.gd")
const JsonRecord := preload("../shared/json_record.gd")
const RollCounts := preload("roll_counts.gd")

## The rolls themselves are known at once. This is for an update of the server's pack, like the life
## of a table.
const LIFE_MS := 300_000

## For everything that rolls on a table together.
const SHARED := ""

const NO_GUARANTEE := 0

## Which roll from now is the guaranteed one, by the table and the item that counts there.
var _guaranteed_in: Dictionary[String, int] = {}


static func of(answer: JsonRecord, at_ms: int) -> RollCounts:
	var counts := RollCounts.new()
	counts.old_from_ms = at_ms + LIFE_MS
	for entry: JsonRecord in answer.records(Answer.LIST):
		var counter := _counter(entry.text("drop"), entry.text("itemId", SHARED))
		counts._guaranteed_in[counter] = entry.whole_number("guaranteedIn")
	return counts


## 1 when the next roll is the guaranteed one, and `NO_GUARANTEE` when none is.
func guaranteed_in(table_id: String, item_id: String) -> int:
	var shared: int = _guaranteed_in.get(_counter(table_id, SHARED), NO_GUARANTEE)
	return _guaranteed_in.get(_counter(table_id, item_id), shared)


static func _counter(table_id: String, item_id: String) -> String:
	return "%s/%s" % [table_id, item_id]
