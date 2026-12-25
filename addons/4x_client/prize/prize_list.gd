extends "../part/part_state.gd"
## The prizes that wait for the player, as one answer of the server lists them.

const JsonRecord := preload("../shared/json_record.gd")
const PrizeList := preload("prize_list.gd")

## Nothing tells when a ranking becomes final. While somebody asks, that is looked for as often as
## in the ranking itself.
const LIFE_MS := 30_000

## The newest first. The server gives 50 at most, and the next ones move up when one is claimed
## or gone.
var prizes: Array[FourXPrize] = []
## How many wait in all, also beyond those 50.
var unclaimed: int


## `at_ms` is when the server said so.
static func of(answer: JsonRecord, at_ms: int) -> PrizeList:
	var list := PrizeList.new()
	list.old_from_ms = at_ms + LIFE_MS
	list.unclaimed = answer.whole_number("unclaimed")
	for entry: JsonRecord in answer.records("prizes"):
		list.prizes.append(FourXPrize.of(entry))
	if list.unclaimed > list.prizes.size():
		# One of the others takes the place of the first that is gone.
		for prize: FourXPrize in list.prizes:
			list.old_from_ms = mini(list.old_from_ms, prize.expires_ms)
	return list


## Without those that are gone by then.
func prizes_at(now_ms: int) -> Array[FourXPrize]:
	return prizes.filter(func(prize: FourXPrize) -> bool: return prize.expires_ms > now_ms)


## How many of all can be claimed at `now_ms`.
func count_at(now_ms: int) -> int:
	return unclaimed - prizes.size() + prizes_at(now_ms).size()
