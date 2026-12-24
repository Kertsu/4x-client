extends RefCounted
## What another name or tag of an alliance takes, as the engine's `changeAllianceIdentity` and
## `chargeIdentityChange` decide it.

const BaseState := preload("../base/base_state.gd")
const FoundingRules := preload("founding_rules.gd")
const OrderRules := preload("../order/order_rules.gd")
const Pack := preload("../pack/pack.gd")
const RenameRules := preload("../rename/rename_rules.gd")

const MS_PER_SECOND := 1000.0

const NO_WAIT_MS := FoundingRules.NO_WAIT_MS
## When an alliance changed last that never did.
const NEVER_MS := -1

## What the order calls the two.
const NAME := "name"
const TAG := "tag"


static func cost(pack: Pack) -> FourXCost:
	return FourXCost.new(pack.alliance.identity_cost, pack.alliance.identity_item_cost, 0)


## Whether the engine remembers a change. Without tags it doesn't, and so no wait comes from it when
## a newer pack has them.
static func is_remembered(pack: Pack) -> bool:
	return pack.alliance.longest_tag != pack.alliance.NO_TAGS


## Until when an alliance has to wait that changed last at `changed_ms`. It goes by the pack of now.
static func wait_ends_ms(pack: Pack, changed_ms: int) -> int:
	if changed_ms == NEVER_MS:
		return NO_WAIT_MS
	return changed_ms + pack.alliance.identity_wait_seconds * int(MS_PER_SECOND)


## What of a name and a tag is new, by `NAME` and `TAG`. An empty one stays as it is, and so does
## the one that the alliance has. `name_before` is empty as long as nobody knows it.
static func changes(
	name: String, tag: String, name_before: String, tag_before: String
) -> Dictionary[String, String]:
	var new: Dictionary[String, String] = {}
	if name and not RenameRules.is_unchanged(name, name_before):
		new[NAME] = name
	if tag and tag != tag_before:
		new[TAG] = tag
	return new


## Everything that is missing for `new`, which has only what changes. The first entry has the code
## the server would refuse it with. `changed_ms` is when the alliance changed last, whoever did it.
## Whether a name or a tag is banned or taken, only the server knows.
static func missing(
	pack: Pack,
	base: BaseState,
	is_permitted: bool,
	new: Dictionary[String, String],
	changed_ms: int,
	now_ms: int
) -> Array[FourXMissing]:
	var entries := FoundingRules.too_long(new.values())
	if not is_permitted:
		entries.append(FourXMissing.new("NOT_PERMITTED"))
	if NAME in new:
		entries.append_array(FoundingRules.faults_of_name(new[NAME]))
	if TAG in new:
		entries.append_array(FoundingRules.faults_of_tag(pack, new[TAG]))
	if new.is_empty():
		return entries

	var wait_ms := wait_ends_ms(pack, changed_ms) - now_ms
	if wait_ms > 0:
		var seconds := ceili(wait_ms / MS_PER_SECOND)
		entries.append(FourXMissing.new("IDENTITY_COOLDOWN", "", seconds))
	entries.append_array(
		OrderRules.unpaid(
			base, pack.alliance.identity_cost, pack.alliance.identity_item_cost, 1, now_ms
		)
	)
	return entries
