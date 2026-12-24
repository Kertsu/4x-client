extends RefCounted
## When a role can be chosen, as the engine's `chooseRole` decides it.

const BaseState := preload("../base/base_state.gd")
const Pack := preload("../pack/pack.gd")


## Everything that is missing. The first entry has the code the server would refuse it with.
static func missing(pack: Pack, base: BaseState, role_id: String) -> Array[FourXMissing]:
	var entries: Array[FourXMissing] = []
	if role_id not in pack.roles:
		entries.append(FourXMissing.new("UNKNOWN_ROLE", role_id))
	if pack.is_retired(Pack.ROLES, role_id):
		entries.append(FourXMissing.new("RETIRED", role_id))
	if base.role:
		entries.append(FourXMissing.new("ROLE_ALREADY_CHOSEN", role_id))
	return entries
