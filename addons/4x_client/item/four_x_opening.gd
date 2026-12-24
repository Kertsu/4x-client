class_name FourXOpening
extends FourXResult
## How using an item went, and what came out when the item gives something by chance, such as an egg
## or a wheel. The server rolls. For every other item, and when it was refused, the rest is empty.
## What a crate of resources gives, for example, is in [member FourXItem.resources].

const JsonRecord := preload("../shared/json_record.gd")

## What the base really got, of all that came up together. Items are always there in full. Resources
## can be less than what came up: they first pay what the base owes, see [member debt_paid], and
## then stop at the storage limit. What found no room is lost, and nothing says how much that was. A
## resource isn't in here when the base got less than 1 of it.
var reward := FourXReward.new()
## What of the resources that came up paid a debt, by resource id. The base owes something after a
## purchase was refunded and it had spent what it bought. It is empty for nearly everybody. The base
## doesn't have these amounts, and they aren't in [member reward], so tell the player about them.
var debt_paid: Dictionary[String, int] = {}
## What came up, and how often: the ids of the entries in the server's table, in the order they have
## there. One that gives nothing is here too. The game's pack doesn't have the table, so the game
## needs its own words for the ids, and some for an id that it doesn't know.
var entries: Dictionary[String, int] = {}


## `answer` is what the server said to an order that ended with `result`.
static func of(result: FourXResult, answer: Dictionary) -> FourXOpening:
	var opening := FourXOpening.new()
	opening.ok = result.ok
	opening.reason = result.reason
	opening.message = result.message
	var problems: Array[String] = []
	var content := JsonRecord.of(answer, "", problems)
	if not result.ok or not content.has("opened"):
		return opening

	var opened := content.record("opened")
	var gains := opened.record("reward")
	opening.reward.resources = _whole(gains.numbers("resources", {}))
	opening.reward.items = gains.whole_numbers("items", {})
	opening.debt_paid = _whole(gains.numbers("debtPaid", {}))
	for entry: JsonRecord in opened.records("entries"):
		opening.entries[entry.text("entryId")] = entry.whole_number("times")
	if problems.is_empty():
		return opening

	return of(FourXResult.refusal(FourXResult.ANSWER_UNREADABLE, problems[0]), {})


## Rounded down, and without what is nothing then.
static func _whole(amounts: Dictionary[String, float]) -> Dictionary[String, int]:
	var whole: Dictionary[String, int] = {}
	for resource_id: String in amounts:
		if amounts[resource_id] >= 1.0:
			whole[resource_id] = floori(amounts[resource_id])
	return whole
