extends RefCounted
## The rewards for days in a row, from the pack's `signIn.json`.

const JsonRecord := preload("../shared/json_record.gd")

const CYCLE := "cycle"
const REPEAT_LAST := "repeatLast"

## Days that can be missed without losing the streak.
var grace_days: int

var _days: Array[FourXReward] = []
var _starts_over: bool


func _init(entry: JsonRecord) -> void:
	for day: JsonRecord in entry.records("days"):
		_days.append(FourXReward.of(day.record("reward", {})))
	_starts_over = entry.text("afterLast", REPEAT_LAST) == CYCLE
	grace_days = entry.whole_number("graceDays", 0)


## The reward for the day after `streak` days in a row.
func after(streak: int) -> FourXReward:
	return _days[streak % _days.size() if _starts_over else mini(streak, _days.size() - 1)]
