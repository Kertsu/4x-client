extends "../part/part_state.gd"
## What the player's ranks and titles have paid and nobody has claimed, as one answer of the server
## lists it.

const JsonRecord := preload("../shared/json_record.gd")
const RewardList := preload("reward_list.gd")

## The server doesn't say when the next one comes. They are hours apart in most games, so this is
## as long as for the alliance itself.
const LIFE_MS := 30_000

## What runs out first comes first, like the server's. It gives 50 at most.
var rewards: Array[FourXAllianceReward] = []


static func of(answer: JsonRecord, at_ms: int) -> RewardList:
	var list := RewardList.new()
	list.old_from_ms = at_ms + LIFE_MS
	for entry: JsonRecord in answer.records("rewards"):
		list.rewards.append(FourXAllianceReward.of(entry))
	if answer.has("next") and not list.rewards.is_empty():
		# One of the others takes the place of the first that runs out.
		list.old_from_ms = mini(list.old_from_ms, list.rewards[0].expires_ms)
	return list


## Without those that have run out by then.
func rewards_at(now_ms: int) -> Array[FourXAllianceReward]:
	return rewards.filter(
		func(payout: FourXAllianceReward) -> bool: return payout.expires_ms > now_ms
	)
