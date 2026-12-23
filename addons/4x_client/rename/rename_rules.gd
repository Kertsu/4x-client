extends RefCounted
## What a new name costs and when the player can have it, as the engine's `updateBaseProfile`
## decides it.

const BaseState := preload("../base/base_state.gd")
const Grants := preload("../pack/grants.gd")
const OrderRules := preload("../order/order_rules.gd")
const Pack := preload("../pack/pack.gd")

const MS_PER_SECOND := 1000.0

## For a player who doesn't have to wait.
const NO_WAIT_MS := 0

## What the engine takes off the ends of a name. Godot's `strip_edges()` leaves some of it there.
const SPACES := (
	"\t\n\v\f\r \u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a"
	+ "\u2028\u2029\u202f\u205f\u3000\ufeff"
)
## Letters and digits of every script, without accents that are a character of their own. `\p{Cn}`
## is what Godot has never heard of. It can be a letter of a newer Unicode, so that is for the
## server to say.
const CHARACTERS := "^[\\p{L}\\p{Nd}\\p{Cn} _-]*$"


static func cost(pack: Pack) -> FourXCost:
	return FourXCost.new(pack.profile.rename_cost, pack.profile.rename_item_cost, 0)


## Whether the server would take `new_name` for the name the player has. That is free and always
## allowed. `name` is empty as long as nobody knows it, and then every other one counts as new.
static func is_unchanged(new_name: String, name: String) -> bool:
	return name != "" and trimmed(new_name) == name


## Everything that is missing. The first entry has the code the server would refuse it with. `name`
## is the one the player has, and until `wait_ends_ms` they can't have another. Whether a name is
## banned or taken, only the server knows. `vip_grants` is what the player's VIP level gives, or as
## long as nobody knows that one, what each of them could.
static func missing(
	pack: Pack,
	base: BaseState,
	new_name: String,
	name: String,
	wait_ends_ms: int,
	now_ms: int,
	vip_grants: Array[Dictionary] = []
) -> Array[FourXMissing]:
	var entries: Array[FourXMissing] = []
	if is_unchanged(new_name, name):
		return entries

	if not _may_rename(pack, base, now_ms, vip_grants):
		entries.append(FourXMissing.new("RENAME_NOT_ALLOWED"))
	entries.append_array(_faults_of(pack, trimmed(new_name)))
	if wait_ends_ms > now_ms:
		var seconds := ceili((wait_ends_ms - now_ms) / MS_PER_SECOND)
		entries.append(FourXMissing.new("RENAME_COOLDOWN", "", seconds))
	entries.append_array(
		OrderRules.unpaid(base, pack.profile.rename_cost, pack.profile.rename_item_cost, 1, now_ms)
	)
	return entries


static func trimmed(name: String) -> String:
	return name.lstrip(SPACES).rstrip(SPACES)


## Whether anything gives the right to it now.
static func _may_rename(
	pack: Pack, base: BaseState, now_ms: int, vip_grants: Array[Dictionary]
) -> bool:
	var sources: Array[Dictionary] = [pack.grants]
	for building_id: String in pack.buildings:
		for number: int in base.levels_at(building_id, now_ms):
			var level := pack.buildings[building_id].find_level(number)
			if level:
				sources.append(level.gives.grants)
	for research_id: String in pack.research:
		var number := base.research_level_at(research_id, now_ms)
		var level := pack.research[research_id].find_level(number)
		if level:
			sources.append(level.gives.grants)
	if base.role in pack.roles:
		sources.append(pack.roles[base.role].grants)
	for perk: FourXPerk in base.perks_at(now_ms):
		if perk.item_id in pack.items:
			sources.append(pack.items[perk.item_id].grants)

	return Grants.total(sources + vip_grants, Grants.RENAME) > 0


static func _faults_of(pack: Pack, name: String) -> Array[FourXMissing]:
	var faults: Array[FourXMissing] = []
	var length := name.length()
	if length < pack.profile.shortest_name:
		faults.append(FourXMissing.new("INVALID_NAME", name, length, pack.profile.shortest_name))
	if length > pack.profile.longest_name:
		faults.append(FourXMissing.new("INVALID_NAME", name, length, pack.profile.longest_name))
	if not RegEx.create_from_string(CHARACTERS).search(name):
		faults.append(FourXMissing.new("INVALID_NAME", name))
	return faults
