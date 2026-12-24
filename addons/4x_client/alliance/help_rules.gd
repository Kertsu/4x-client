extends RefCounted
## When a member can ask for help with an upgrade, and help with one, as the engine's
## `requestBuildHelp` and `helpBuildUpgrade` decide it.

const BaseState := preload("../base/base_state.gd")
const Pack := preload("../pack/pack.gd")


static func is_enabled(pack: Pack) -> bool:
	return pack.alliance.most_helps > 0


## What keeps a player from asking for help with `build` of `base`. `is_asked` is whether they have
## asked for it since they are in the alliance. The entry has the code the server would refuse it
## with, and there is one at most.
static func missing_for_asking(
	pack: Pack, base: BaseState, build: FourXBuild, is_asked: bool, now_ms: int
) -> Array[FourXMissing]:
	var building_id := build.building_id
	if building_id not in pack.buildings:
		return [FourXMissing.new("UNKNOWN_ACTIVE_UPGRADE", building_id)]
	# A pack can have lost the slot since.
	var slots := pack.buildings[building_id].slots.size()
	if build.slot >= slots:
		return [FourXMissing.new("UNKNOWN_SLOT", building_id, build.slot, slots)]
	if not find_running(base, build, now_ms):
		return [FourXMissing.new("UNKNOWN_ACTIVE_UPGRADE", building_id)]
	if is_asked:
		return [FourXMissing.new("BUILD_HELP_ALREADY_REQUESTED", building_id)]
	return []


## Everything that keeps a player from helping with an upgrade that still runs. The first entry has
## the code the server would refuse it with.
static func missing_for_helping(
	is_own: bool, is_helped: bool, help_count: int, most_helps: int
) -> Array[FourXMissing]:
	var entries: Array[FourXMissing] = []
	if is_own:
		entries.append(FourXMissing.new("BUILD_HELP_SELF"))
	if is_helped:
		entries.append(FourXMissing.new("BUILD_HELP_ALREADY_GIVEN"))
	if help_count >= most_helps:
		entries.append(FourXMissing.new("BUILD_HELP_LIMIT_REACHED", "", help_count, most_helps))
	return entries


## The upgrade of `base` that does the same as `build`, or null when it doesn't run any more.
static func find_running(base: BaseState, build: FourXBuild, now_ms: int) -> FourXBuild:
	for running: FourXBuild in base.builds_at(now_ms):
		if running.is_like(build) and running.level == build.level:
			return running
	return null
