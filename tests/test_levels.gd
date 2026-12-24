extends "support/client_test.gd"
## What a level gives: every kind of it, for buildings, research and VIP, and that nobody can change
## it. Roles and perks give the same kinds of things.

const PackInMemory := preload("support/pack_in_memory.gd")

## One of everything that the engine lets a level give.
const EVERYTHING := {
	"grants": {"marches": 1, "rallySize": 50},
	"modifiers":
	[
		{"stat": "hp", "percent": 10, "class": "horse", "when": "rallying"},
		{"stat": "def", "percent": -2.5},
	],
	"effects":
	[
		{"type": "load", "percent": 15},
		{"type": "gatherSpeed", "percent": 20, "resource": "food"},
	],
	"buildHelpBonusSeconds": 5,
}

## The same from an engine that is newer than this version.
const NEWER := {
	"grants": {"buildQueues": 1, "banners": 3, "crests": {"red": 1}},
	"modifiers":
	[
		{"stat": "morale", "percent": 7, "when": "sieging"},
		{"stat": "luck", "percent": {"min": 1, "max": 3}, "class": ["horse", "foot"]},
		{"against": "walls", "percent": 5},
	],
	"effects": [{"type": "marketTax", "percent": -5}, {"type": "beacon", "radius": 3}, {"aura": 1}],
}


func test_says_how_far_buildings_and_research_go() -> void:
	assert_eq([client.last_level_of("hall"), client.last_level_of("sawmill")], [3, 1])
	assert_eq(client.last_level_of("castle"), 0)
	assert_eq([client.last_research_level_of("archery"), _last_of("counting")], [2, 1])
	assert_eq(_last_of("magic"), 0)


func test_has_nothing_for_a_level_that_is_not_there() -> void:
	for level: int in [-1, 0, 4, 99]:
		assert_null(client.what_building_gives("farm", level))
		assert_null(client.what_research_gives("archery", level))
	assert_null(client.what_building_gives("castle", 1))
	assert_null(client.what_research_gives("magic", 1))

	assert_null(client.vip.what_level_gives(-1))
	assert_not_null(client.vip.what_level_gives(0))
	assert_null(client.vip.what_level_gives(4))
	assert_null(_client_with({}).vip.what_level_gives(0), "a pack without VIP")


func test_answers_the_same_whoever_is_signed_in() -> void:
	var before := _all_answers()
	assert_eq(before.slice(0, 1), [{"food": 7200.0}])
	await client.sign_in()
	await client.upgrade("farm")
	clock.advance(60)
	assert_eq(_all_answers(), before)

	client.sign_out()
	assert_eq(_all_answers(), before)


func test_a_building_says_everything_that_it_gives() -> void:
	var amounts := {
		"productionPerHour": {"bread": 720},
		"consumptionPerHour": {"food": 1080.5},
		"storage": {"bread": 1000},
		"protected": {"bread": 200},
		"trainCapacity": 50,
		"hospital": {"capacity": 200, "woundedPercent": 37.5},
	}
	var baker := {"id": "baker", "trainSeconds": 1, "trainedIn": "mill"}
	var made := _client_with(
		{"units": [baker], "buildings": [_building("mill", [EVERYTHING.merged(amounts)])]}
	)
	var mill := made.what_building_gives("mill", 1)

	assert_eq(mill.production_per_hour, {"bread": 720.0})
	assert_eq(mill.consumption_per_hour, {"food": 1080.5})
	assert_eq(mill.storage, {"bread": 1000.0})
	assert_eq(mill.protected, {"bread": 200.0})
	assert_eq(mill.train_capacity, 50)
	assert_eq([mill.hospital_capacity, mill.wounded_percent], [200, 37.5])
	_assert_everything(mill)


func test_all_that_gives_something_says_it_the_same_way() -> void:
	var perk := EVERYTHING.merged({"type": "perk", "seconds": 5})
	var made := _client_with(
		{
			"research": [{"id": "drill", "levels": [EVERYTHING.merged({"researchSeconds": 1})]}],
			"vip": {"levels": [EVERYTHING.merged({"points": 0})]},
			"roles": [EVERYTHING.merged({"id": "mason"})],
			"items": [{"id": "horn", "effect": perk}],
		}
	)

	_assert_everything(made.what_research_gives("drill", 1))
	_assert_everything(made.vip.what_level_gives(0))
	_assert_everything(made.find_role("mason"))
	_assert_everything(made.find_item("horn"))


func test_what_a_level_does_not_have_is_0_or_empty() -> void:
	var made := _client_with(
		{
			"buildings": [_building("shed", [{}])],
			"research": [{"id": "drill", "levels": [{"researchSeconds": 1}]}],
			"items": [{"id": "crate", "effect": {"type": "resources", "amounts": {"food": 5}}}],
		}
	)
	var shed := made.what_building_gives("shed", 1)
	assert_eq([shed.production_per_hour, shed.consumption_per_hour], [{}, {}])
	assert_eq([shed.storage, shed.protected], [{}, {}])
	assert_eq([shed.train_capacity, shed.hospital_capacity, shed.wounded_percent], [0, 0, 0.0])

	for bonus: FourXBonus in [shed, made.what_research_gives("drill", 1), made.find_item("crate")]:
		assert_eq([bonus.grants, bonus.modifiers, bonus.effects], [{}, [], []])
		assert_eq(bonus.build_help_bonus_seconds, 0)


## Units are trained in the camp, and the pack says nothing about how many. Nobody is trained in the
## hall, whatever the pack says there.
func test_no_limit_does_not_look_like_nobody() -> void:
	var guard := {"id": "guard", "trainSeconds": 1, "trainedIn": "camp"}
	var camp := _building("camp", [{"trainCapacity": 10}, {}])
	var hall := _building("hall", [{}, {"trainCapacity": 5}])
	var made := _client_with({"units": [guard], "buildings": [camp, hall]})

	assert_eq(made.what_building_gives("camp", 1).train_capacity, 10)
	assert_eq(made.what_building_gives("camp", 2).train_capacity, FourXBuildingBonus.UNLIMITED)
	assert_eq(made.what_building_gives("camp", 2).hospital_capacity, 0)
	assert_eq(made.what_building_gives("hall", 1).train_capacity, 0)
	assert_eq(made.what_building_gives("hall", 2).train_capacity, 0)
	assert_gt(FourXBuildingBonus.UNLIMITED, 10_000, "more than one order can have")

	var both := 0
	for level: int in [1, 2, 2]:
		both += made.what_building_gives("camp", level).train_capacity
	assert_gte(both, FourXBuildingBonus.UNLIMITED, "a game can add them up")


## There is no wood for the sawmill, so it stands still.
func test_a_level_says_what_it_makes_when_the_building_stands_still() -> void:
	server.set_level("sawmill", 1)
	server.set_amount("wood", 0)
	await client.sign_in()

	assert_eq(client.rate_of("planks"), 0.0)
	assert_eq(client.what_building_gives("sawmill", 1).production_per_hour, {"planks": 1800.0})
	assert_eq(client.what_building_gives("sawmill", 1).consumption_per_hour, {"wood": 3600.0})


func test_a_vip_level_has_its_reward_for_every_day() -> void:
	var first := client.vip.what_level_gives(1)
	assert_eq(first.grants, {"trainingQueues": 1})
	assert_eq(
		[first.daily_reward.resources, first.daily_reward.items], [{"food": 600}, {"permit": 1}]
	)

	var second := client.vip.what_level_gives(2)
	assert_eq([second.modifiers[0].stat, second.modifiers[0].percent], ["hp", 10.0])
	assert_null(second.daily_reward)
	assert_eq(client.vip.what_level_gives(3).effects[0].type, "load")


## The server has two levels, and the game's pack four.
func test_vip_levels_go_by_the_pack_of_the_game() -> void:
	var others := {"levels": [{"points": 0}, {"points": 1, "grants": {"marches": 9}}]}
	var other_pack := PackInMemory.new({"resources": [], "buildings": [], "vip": others})
	var other_server := FourXFakeServer.new(other_pack, clock)
	other_server.set_vip_level(1)
	var pack := FourXPackFolder.new(PACK_FOLDER)
	var made := FourXClient.new(other_server, pack, SessionMemory.new(), clock)
	add_child_autofree(made)
	await made.sign_in()

	assert_eq(made.vip.level(), 1)
	assert_eq(made.vip.what_level_gives(1).grants, {"trainingQueues": 1})
	assert_eq(made.vip.what_level_gives(3).daily_reward.resources, {"gems": 2})


func test_keeps_what_this_version_does_not_know() -> void:
	var made := _client_with(
		{
			"buildings": [_building("mill", [NEWER])],
			"research": [{"id": "drill", "levels": [NEWER.merged({"researchSeconds": 1})]}],
			"vip": {"levels": [NEWER.merged({"points": 0})]},
			"roles": [NEWER.merged({"id": "mason"})],
			"items": [{"id": "horn", "effect": NEWER.merged({"type": "perk", "seconds": 5})}],
		}
	)
	assert_true((await made.sign_in()).ok, "the pack loads")

	for bonus: FourXBonus in [
		made.what_building_gives("mill", 1),
		made.what_research_gives("drill", 1),
		made.vip.what_level_gives(0),
		made.find_role("mason"),
		made.find_item("horn"),
	]:
		assert_eq(bonus.grants, {"buildQueues": 1, "banners": 3})
		assert_eq(
			_modifiers_of(bonus), [["morale", 7.0, "", "sieging"], ["luck", 0.0, "", "always"]]
		)
		assert_eq(_effects_of(bonus), [["marketTax", -5.0, ""], ["beacon", 0.0, ""]])


## Only the rules of a fight need a modifier, and only of a stat that they know.
func test_says_where_a_modifier_is_wrong() -> void:
	var broken := {"modifiers": [{"stat": "atk", "percent": "a lot"}]}
	var made := _client_with({"buildings": [_building("mill", [broken])]})
	var result := await made.sign_in()

	assert_eq(result.reason, FourXResult.PACK_UNREADABLE)
	assert_string_contains(result.message, "buildings[0].levels[0].modifiers[0].percent")
	assert_push_error("modifiers[0].percent", "the fake server says it too")


func test_nobody_can_change_what_the_pack_says() -> void:
	var before := _all_answers()
	var sawmill := client.what_building_gives("sawmill", 1)
	var storehouse := client.what_building_gives("storehouse", 1)
	var vip := client.vip.what_level_gives(1)
	for shared: Dictionary in [
		sawmill.production_per_hour,
		sawmill.consumption_per_hour,
		storehouse.storage,
		storehouse.protected,
		storehouse.grants,
		vip.grants,
		client.what_research_gives("logistics", 1).grants,
		client.find_role("mason").grants,
		client.find_item("builder").grants,
		client.find_item("food-crate").resources,
	]:
		assert_true(shared.is_read_only())
		shared.clear()
	for shared: Array in [
		client.what_building_gives("barracks", 1).modifiers,
		client.what_research_gives("archery", 1).modifiers,
		client.find_role("raider").modifiers,
		client.find_role("raider").effects,
		client.vip.what_level_gives(3).effects,
	]:
		assert_true(shared.is_read_only())
		shared.clear()
	assert_engine_error_count(15, "each was refused")

	assert_eq(_all_answers(), before)


## A property has no way in, and what a reward has is a copy.
func test_nobody_can_put_something_else_in_its_place() -> void:
	var before := _all_answers()
	var farm := client.what_building_gives("farm", 2)
	farm.production_per_hour = {}
	farm.consumption_per_hour = {"food": 1.0}
	farm.storage = {"food": 1.0}
	farm.protected = {"food": 1.0}
	farm.train_capacity = 3
	farm.hospital_capacity = 3
	farm.wounded_percent = 3
	farm.grants = {"marches": 9}
	farm.modifiers = client.what_research_gives("archery", 1).modifiers
	farm.effects = client.find_role("raider").effects
	farm.build_help_bonus_seconds = 3
	var modifier := client.what_research_gives("archery", 1).modifiers[0]
	modifier.stat = "atk"
	modifier.percent = 99
	modifier.unit_class = "horse"
	modifier.when = "defending"
	var effect := client.find_role("raider").effects[0]
	effect.type = "gatherSpeed"
	effect.percent = 99
	effect.resource_id = "food"
	client.find_role("mason").id = "raider"
	var crate := client.find_item("food-crate")
	crate.effect = FourXItem.PERK
	crate.resources = {"food": 9.0}
	crate.seconds = 9
	crate.vip_points = 9
	var builder := client.find_item("builder")
	builder.id = "foreman"
	builder.group = ""
	client.find_item("plain-picture").avatar = "veteran"
	client.find_item("laurel-frame").frame = "border"
	client.vip.what_level_gives(1).daily_reward.resources.clear()
	client.vip.what_level_gives(1).daily_reward.items.clear()
	client.vip.what_level_gives(1).daily_reward.items = {"permit": 9}
	client.vip.what_level_gives(2).daily_reward = FourXReward.new()

	assert_eq(_all_answers(), before)


## A screen asks in every frame.
func test_a_question_builds_nothing() -> void:
	assert_same(client.what_building_gives("farm", 1), client.what_building_gives("farm", 1))
	assert_same(client.what_research_gives("archery", 1), client.what_research_gives("archery", 1))
	assert_same(client.vip.what_level_gives(1), client.vip.what_level_gives(1))
	var farm := client.what_building_gives("farm", 1)
	assert_same(farm.production_per_hour, farm.production_per_hour)


## Something of everything that a test tries to change.
func _all_answers() -> Array:
	var farm := client.what_building_gives("farm", 2)
	var storehouse := client.what_building_gives("storehouse", 1)
	var crate := client.find_item("food-crate")
	var daily := client.vip.what_level_gives(1).daily_reward
	return [
		farm.production_per_hour.duplicate(),
		farm.consumption_per_hour.duplicate(),
		farm.storage.duplicate(),
		farm.protected.duplicate(),
		[farm.train_capacity, farm.hospital_capacity, farm.wounded_percent],
		farm.grants.duplicate(),
		_modifiers_of(farm),
		_effects_of(farm),
		farm.build_help_bonus_seconds,
		client.what_building_gives("sawmill", 1).consumption_per_hour.duplicate(),
		[storehouse.storage.duplicate(), storehouse.grants.duplicate()],
		_modifiers_of(client.what_building_gives("barracks", 1)),
		_modifiers_of(client.what_research_gives("archery", 1)),
		client.what_research_gives("logistics", 1).grants.duplicate(),
		[client.find_role("mason").id, client.find_role("mason").grants.duplicate()],
		[_modifiers_of(client.find_role("raider")), _effects_of(client.find_role("raider"))],
		client.find_item("builder").grants.duplicate(),
		client.find_item("food-crate").resources.duplicate(),
		[crate.effect, crate.seconds, crate.vip_points],
		[client.find_item("builder").id, client.find_item("builder").group],
		[client.find_item("plain-picture").avatar, client.find_item("laurel-frame").frame],
		[daily.resources.duplicate(), daily.items.duplicate()],
		client.vip.what_level_gives(2).daily_reward,
		_effects_of(client.vip.what_level_gives(3)),
	]


func _assert_everything(bonus: FourXBonus) -> void:
	assert_eq(bonus.grants, {"marches": 1, "rallySize": 50})
	assert_eq(
		_modifiers_of(bonus), [["hp", 10.0, "horse", "rallying"], ["def", -2.5, "", "always"]]
	)
	assert_eq(_effects_of(bonus), [["load", 15.0, ""], ["gatherSpeed", 20.0, "food"]])
	assert_eq(bonus.build_help_bonus_seconds, 5)


func _modifiers_of(bonus: FourXBonus) -> Array:
	return bonus.modifiers.map(
		func(modifier: FourXModifier) -> Array:
			return [modifier.stat, modifier.percent, modifier.unit_class, modifier.when]
	)


func _effects_of(bonus: FourXBonus) -> Array:
	return bonus.effects.map(
		func(effect: FourXEffect) -> Array: return [effect.type, effect.percent, effect.resource_id]
	)


func _last_of(research_id: String) -> int:
	return client.last_research_level_of(research_id)


func _building(id: String, levels: Array) -> Dictionary:
	var timed := levels.map(
		func(level: Dictionary) -> Dictionary: return level.merged({"buildSeconds": 1})
	)
	return {"id": id, "levels": timed}


## A client whose pack has nothing but `kinds`, and a server with the same one.
func _client_with(kinds: Dictionary) -> FourXClient:
	var pack := PackInMemory.new(kinds.merged({"resources": [], "buildings": []}))
	var made := FourXClient.new(FourXFakeServer.new(pack, clock), pack, SessionMemory.new(), clock)
	add_child_autofree(made)
	return made
