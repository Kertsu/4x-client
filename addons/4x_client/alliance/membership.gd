extends "../part/part_state.gd"
## Which alliance the player is in, as one answer of the server describes it.

const JsonRecord := preload("../shared/json_record.gd")
const Membership := preload("membership.gd")

## Other players join, leave and change how they look, and nobody tells. The answer has a profile of
## every member, so it isn't read as often as the map.
const LIFE_MS := 30_000

## Null for a player in none.
var alliance: FourXAlliance
## The bases of the other members, to find one at once.
var ally_ids: Dictionary[String, bool] = {}


## `at_ms` is when the server said so. `own_id` is the player's base.
static func of(answer: JsonRecord, at_ms: int, own_id: String) -> Membership:
	var membership := Membership.new()
	membership.old_from_ms = at_ms + LIFE_MS
	if answer.has("alliance"):
		membership.alliance = FourXAlliance.of(answer.record("alliance"), own_id)
		for member: FourXAllianceMember in membership.alliance.members:
			if not member.is_own:
				membership.ally_ids[member.base_id] = true
	return membership
