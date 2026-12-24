extends RefCounted
## When a player can ask to join an alliance and let others in, as the engine decides it.

const Pack := preload("../pack/pack.gd")

const MS_PER_SECOND := 1000.0


## What keeps the player from being in another alliance than now. Until `wait_ends_ms` they can't be
## in one. Whether the alliance they ask is there, only the server knows.
static func missing(is_member: bool, wait_ends_ms: int, now_ms: int) -> Array[FourXMissing]:
	if is_member:
		return [FourXMissing.new("ALREADY_IN_ALLIANCE")]
	if wait_ends_ms > now_ms:
		var seconds := ceili((wait_ends_ms - now_ms) / MS_PER_SECOND)
		return [FourXMissing.new("ALLIANCE_COOLDOWN", "", seconds)]
	return []


## What keeps an alliance with so many members from taking in one more.
static func missing_for_approving(pack: Pack, member_count: int) -> Array[FourXMissing]:
	var most := pack.alliance.most_members
	if most != pack.alliance.NO_LIMIT and member_count >= most:
		return [FourXMissing.new("ALLIANCE_FULL", "", member_count, most)]
	return []
