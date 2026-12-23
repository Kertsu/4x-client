extends RefCounted
## Starts the jobs of a base on the fake server, by the engine's rules.

const FakeBase := preload("fake_base.gd")
const FakeHealing := preload("fake_healing.gd")
const Pack := preload("../pack/pack.gd")
const ResearchRules := preload("../research/research_rules.gd")
const TrainingRules := preload("../training/training_rules.gd")
const UpgradeRules := preload("../building/upgrade_rules.gd")
const Uuid := preload("../shared/uuid.gd")

const MS_PER_SECOND := 1000


## `order` is what stands in the path of the order, and `body` what the player sent. Null when the
## job has started, or else the first thing that is missing.
static func start(
	order: String, pack: Pack, base: FakeBase, body: Dictionary, now_ms: int
) -> FourXMissing:
	match order:
		"builds":
			var building_id: String = body.buildingId
			var slot: int = body.slot
			return _upgrade(pack, base, building_id, slot, now_ms)
		"training":
			var unit_id: String = body.unitId
			var count: int = body.count
			return _train(pack, base, unit_id, count, now_ms)
		"research":
			var research_id: String = body.researchId
			return _research(pack, base, research_id, now_ms)

	return FakeHealing.start(pack, base, body, now_ms)


static func _upgrade(
	pack: Pack, base: FakeBase, building_id: String, slot: int, now_ms: int
) -> FourXMissing:
	var state := base.to_state()
	var missing := UpgradeRules.missing(pack, state, building_id, slot, now_ms)
	if not missing.is_empty():
		return missing[0]

	var level := state.level_at(building_id, slot, now_ms) + 1
	var next := pack.buildings[building_id].find_level(level)
	base.pay(next.cost, next.item_cost, 1)
	var ends_ms := _ms_after(now_ms, next.build_seconds)
	base.builds.append(FourXBuild.new(Uuid.random(), ends_ms, building_id, slot, level))
	return null


static func _train(
	pack: Pack, base: FakeBase, unit_id: String, count: int, now_ms: int
) -> FourXMissing:
	var missing := TrainingRules.missing(pack, base.to_state(), unit_id, count, now_ms)
	if not missing.is_empty():
		return missing[0]

	var unit := pack.units[unit_id]
	base.pay(unit.cost, unit.item_cost, count)
	var ends_ms := _ms_after(now_ms, unit.train_seconds * count)
	base.trainings.append(FourXTraining.new(Uuid.random(), ends_ms, unit_id, count))
	return null


static func _research(pack: Pack, base: FakeBase, research_id: String, now_ms: int) -> FourXMissing:
	var missing := ResearchRules.missing(pack, base.to_state(), research_id, now_ms)
	if not missing.is_empty():
		return missing[0]

	var level: int = base.research.get(research_id, 0) + 1
	var next := pack.research[research_id].find_level(level)
	base.pay(next.cost, next.item_cost, 1)
	var ends_ms := _ms_after(now_ms, next.research_seconds)
	base.researches.append(FourXResearch.new(Uuid.random(), ends_ms, research_id, level))
	return null


static func _ms_after(now_ms: int, seconds: float) -> int:
	return now_ms + int(seconds * MS_PER_SECOND)
