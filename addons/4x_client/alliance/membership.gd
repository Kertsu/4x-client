extends "../part/part_state.gd"
## Which alliance the player is in, as one answer of the server describes it.

const Hierarchy := preload("hierarchy.gd")
const JsonRecord := preload("../shared/json_record.gd")
const Membership := preload("membership.gd")

## Other players join, leave and change how they look, and not everybody is told. The answer has a
## profile of every member, so it isn't read as often as the map.
const LIFE_MS := 30_000

## The same while the player waits to be let in. They look out for that, and the answer is short.
const LIFE_WHILE_WAITING_MS := 10_000

## Null for a player in none.
var alliance: FourXAlliance
## The bases of the other members, to find one at once.
var ally_ids: Dictionary[String, bool] = {}
## Who stands where in the alliance, to answer for every member at once. Null for a player in none.
var hierarchy: Hierarchy
## The alliance the player has asked to join. Empty for none.
var asked_id := ""


## `at_ms` is when the server said so. `own_id` is the player's base.
static func of(answer: JsonRecord, at_ms: int, own_id: String) -> Membership:
	var membership := Membership.new()
	membership.old_from_ms = at_ms + LIFE_MS
	if answer.has("alliance"):
		membership.alliance = FourXAlliance.of(answer.record("alliance"), own_id)
		membership.hierarchy = Hierarchy.of(membership.alliance)
		for member: FourXAllianceMember in membership.alliance.members:
			if not member.is_own:
				membership.ally_ids[member.base_id] = true
	elif answer.has("request"):
		membership.asked_id = answer.record("request").text("allianceId")
		membership.old_from_ms = at_ms + LIFE_WHILE_WAITING_MS
	return membership


## Empty for a player in none.
func alliance_id() -> String:
	return alliance.id if alliance else ""


## Whether the map shows the same of both: who is in the alliance, and its tag.
func is_same_on_map(other: Membership) -> bool:
	if alliance_id() != other.alliance_id() or ally_ids != other.ally_ids:
		return false

	return not alliance or alliance.tag == other.alliance.tag
