extends GutTest

const MapDefinition := preload("res://addons/4x_client/pack/map_definition.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")
const PackInMemory := preload("res://tests/support/pack_in_memory.gd")

const GOOD := {
	"resources": [{"id": "food", "defaultStorage": 100}, {"id": "gems", "premium": true}],
	"buildings":
	[{"id": "hall", "levels": [{"buildSeconds": 1, "cost": {"food": 5}}, {"buildSeconds": 2}]}],
}


func test_a_premium_resource_has_no_limit() -> void:
	var pack := Pack.new(PackInMemory.new(GOOD))

	assert_eq(pack.problems, [])
	assert_eq(pack.resources["food"].default_storage, 100.0)
	assert_eq(pack.resources["gems"].default_storage, INF)


func test_finds_levels_by_their_number() -> void:
	var hall := Pack.new(PackInMemory.new(GOOD)).buildings["hall"]

	assert_null(hall.find_level(0))
	assert_eq(hall.find_level(1).cost, {"food": 5.0})
	assert_eq(hall.find_level(2).build_seconds, 2)
	assert_null(hall.find_level(3))


func test_a_building_has_one_slot_unless_it_says_otherwise() -> void:
	var kinds := GOOD.duplicate(true)
	var needed := {"buildingId": "hall", "level": 2, "count": 3}
	var levels := [{"buildSeconds": 1}]
	var slots := [{}, {"requires": [needed]}]
	kinds["buildings"] += [{"id": "farm", "levels": levels, "slots": slots}]
	var pack := Pack.new(PackInMemory.new(kinds))

	assert_eq(pack.problems, [])
	assert_eq(pack.buildings["hall"].slots.size(), 1)
	assert_eq(pack.buildings["hall"].slots[0].requires, [])
	assert_eq(pack.buildings["farm"].slots.size(), 2)
	assert_eq(pack.buildings["farm"].slots[0].requires, [])
	assert_eq(pack.buildings["farm"].slots[1].requires[0].any_of[0].level, 2)


func test_a_requirement_asks_for_one_building_unless_it_says_otherwise() -> void:
	var one := {"buildingId": "hall", "level": 2}
	var several := {"buildingId": "hall", "level": 2, "count": 3}
	var levels := [{"buildSeconds": 1, "requires": [one, {"anyOf": [several, one]}]}]
	var kinds := GOOD.duplicate(true)
	kinds["buildings"] += [{"id": "farm", "levels": levels}]
	var requires := Pack.new(PackInMemory.new(kinds)).buildings["farm"].find_level(1).requires

	assert_eq(requires[0].any_of[0].count, 1)
	assert_eq(requires[1].any_of[0].count, 3)
	assert_eq(requires[1].any_of[1].count, 1)


func test_a_week_starts_on_monday_unless_the_pack_says_so() -> void:
	var other := GOOD.merged({"time": {"weekStartsOn": "thursday"}})

	assert_eq(Pack.new(PackInMemory.new(GOOD)).week_starts_on, "monday")
	assert_eq(Pack.new(PackInMemory.new(other)).week_starts_on, "thursday")


func test_reads_quests_that_count_and_quests_that_ask_for_levels() -> void:
	var rule := {
		"on": "unit.trained",
		"where": {"unitId": "guard"},
		"points": {"per": "count", "each": 5, "points": 2},
	}
	var drill := {
		"id": "drill",
		"reset": "daily",
		"after": "start",
		"requires": [{"buildingId": "hall", "level": 1}],
		"steps":
		[{"count": rule, "target": 3, "reward": {"resources": {"food": 5}}, "activity": 4}],
	}
	var pack := Pack.new(PackInMemory.new(GOOD.merged({"quests": {"quests": [_start(), drill]}})))
	assert_eq(pack.problems, [])
	assert_eq(pack.quests.keys(), ["start", "drill"])

	var start := pack.quests["start"]
	assert_eq([start.reset, start.after, start.requires.size()], ["none", "", 0])
	assert_null(start.steps[0].rule)
	assert_eq(start.steps[0].reach[0].any_of[0].id, "hall")
	assert_eq([start.steps[1].rule.points, start.steps[1].rule.per], [7, ""])
	assert_eq(start.steps[1].rule.where, {})
	assert_eq(start.steps[1].activity, 0)

	var daily := pack.quests["drill"]
	assert_eq([daily.reset, daily.after, daily.requires.size()], ["daily", "start", 1])
	var step := daily.steps[0]
	assert_eq([step.target, step.activity, step.reward.resources], [3, 4, {"food": 5}])
	assert_eq([step.rule.points, step.rule.per, step.rule.each], [2, "count", 5.0])


func test_reads_quests_from_a_folder_of_every_form() -> void:
	var single := _start()
	var listed := _start().merged({"id": "listed"}, true)
	var wrapped := _start().merged({"id": "wrapped"}, true)
	var files := [single, listed, {"quests": [wrapped]}]
	var pack := Pack.new(PackInMemory.new(GOOD.merged({"quests": files})))

	assert_eq(pack.problems, [])
	assert_eq(pack.quests.keys(), ["start", "listed", "wrapped"])


func test_says_where_a_quest_can_not_be_read() -> void:
	var broken := {"quests": {"quests": [{"id": "start", "steps": []}]}}
	var pack := Pack.new(PackInMemory.new(GOOD.merged(broken)))

	assert_eq(pack.problems, ["quests.quests[0].reset should be a text"])


func test_finds_the_levels_of_research() -> void:
	var levels := [
		{"researchSeconds": 1, "cost": {"food": 5}},
		{"researchSeconds": 2, "grants": {"researchQueues": 1}},
	]
	var kinds := GOOD.merged({"research": [{"id": "archery", "tab": "army", "levels": levels}]})
	var pack := Pack.new(PackInMemory.new(kinds))
	var archery := pack.research["archery"]

	assert_eq(pack.problems, [])
	assert_null(archery.find_level(0))
	assert_eq(archery.find_level(1).cost, {"food": 5.0})
	assert_eq(archery.find_level(1).gives.grants, {})
	assert_eq(archery.find_level(2).research_seconds, 2)
	assert_eq(archery.find_level(2).gives.grants, {"researchQueues": 1})
	assert_null(archery.find_level(3))


func test_has_one_queue_of_each_kind_unless_it_says_otherwise() -> void:
	var pack := Pack.new(PackInMemory.new(GOOD))
	var defaults := {"marches": 1, "buildQueues": 1, "trainingQueues": 1, "researchQueues": 1}
	assert_eq(pack.grants, defaults)

	var kinds := GOOD.merged({"base": {"grants": {"buildQueues": 3, "researchQueues": 2}}})
	pack = Pack.new(PackInMemory.new(kinds))
	assert_eq(pack.grants, {"buildQueues": 3, "trainingQueues": 1, "researchQueues": 2})


func test_has_roles_with_what_they_grant() -> void:
	assert_eq(Pack.new(PackInMemory.new(GOOD)).roles.size(), 0)

	var roles := [{"id": "raider"}, {"id": "mason", "grants": {"buildQueues": 1, "marches": 2}}]
	var pack := Pack.new(PackInMemory.new(GOOD.merged({"roles": roles})))
	assert_eq(pack.problems, [])
	assert_eq(pack.roles.keys(), ["raider", "mason"])
	assert_eq(pack.roles["raider"].grants, {})
	assert_eq(pack.roles["mason"].grants, {"buildQueues": 1, "marches": 2})


func test_reads_every_grant_that_is_a_number() -> void:
	var grants := {"marches": 2, "buildQueues": 1, "banners": {"red": 1}}
	var level := {"buildSeconds": 1, "grants": grants}
	var kinds := GOOD.merged({"buildings": [{"id": "hall", "levels": [level]}]}, true)
	var pack := Pack.new(PackInMemory.new(kinds))
	assert_eq(pack.problems, [])
	assert_eq(pack.buildings["hall"].find_level(1).gives.grants, {"marches": 2, "buildQueues": 1})

	grants["buildQueues"] = "two"
	assert_eq(Pack.new(PackInMemory.new(kinds)).problems.size(), 1)


func test_a_new_day_starts_at_midnight_unless_it_says_otherwise() -> void:
	assert_eq(Pack.new(PackInMemory.new(GOOD)).day_starts_at_hour, 0)

	var kinds := GOOD.merged({"time": {"dayStartsAtHourUtc": 4, "weekStartsOn": "sunday"}})
	assert_eq(Pack.new(PackInMemory.new(kinds)).day_starts_at_hour, 4)


func test_has_no_daily_rewards_without_a_ladder() -> void:
	assert_null(Pack.new(PackInMemory.new(GOOD)).daily_rewards)


func test_the_last_daily_reward_stays_unless_the_ladder_starts_over() -> void:
	var days := [{"reward": {"resources": {"food": 5}}}, {"reward": {"items": {"key": 1}}}]
	var ladder := Pack.new(PackInMemory.new(GOOD.merged({"signIn": {"days": days}}))).daily_rewards
	assert_eq(ladder.grace_days, 0)
	assert_eq(ladder.after(0).resources, {"food": 5})
	assert_eq(ladder.after(1).items, {"key": 1})
	assert_eq(ladder.after(2).items, {"key": 1})

	var kinds := GOOD.merged({"signIn": {"days": days, "afterLast": "cycle", "graceDays": 2}})
	ladder = Pack.new(PackInMemory.new(kinds)).daily_rewards
	assert_eq(ladder.grace_days, 2)
	assert_eq(ladder.after(2).resources, {"food": 5})


func test_a_ladder_can_have_what_the_client_does_not_know() -> void:
	var kinds := GOOD.merged({"signIn": {"days": [{"vipPoints": 5}]}})
	var pack := Pack.new(PackInMemory.new(kinds))

	assert_eq(pack.problems, [])
	assert_eq(pack.daily_rewards.after(0).resources, {})


func test_says_what_is_wrong_with_a_ladder() -> void:
	var problems := Pack.new(PackInMemory.new(GOOD.merged({"signIn": {}}))).problems
	assert_eq(problems, ["signIn.days should be a list"])


func test_has_the_map_of_the_engine_unless_it_brings_one() -> void:
	var map := Pack.new(PackInMemory.new(GOOD)).map

	assert_eq(map.size, Vector2i(100, 100))
	assert_eq(map.base_size, 2)
	assert_eq(map.most_tiles_at_once, MapDefinition.NO_LIMIT)
	assert_eq(map.spawns.size() + map.nodes.size(), 0)


func test_knows_what_is_on_the_map() -> void:
	var spawn := {"id": "den", "encounterId": "wolves", "level": 2, "x": 3, "y": 4}
	spawn["respawnSeconds"] = 90
	var node := {"id": "meadow", "resource": "food", "amount": 7.5, "x": 5, "y": 6}
	node.merge({"ratePerHour": 12.5, "respawnSeconds": 45})
	var layout := {
		"width": 20,
		"height": 30,
		"baseSize": 3,
		"secondsPerTile": 2.5,
		"maxViewportArea": 400,
		"spawns": [spawn],
		"nodes": [node, node.merged({"id": "field", "level": 4}, true)],
	}
	var levels := [
		{"army": {"guard": 1}},
		{"army": {"guard": 5}, "reward": {"food": 2.5}, "items": {"key": 1}, "rallyOnly": true},
	]
	var kinds := GOOD.merged({"map": layout, "encounters": [{"id": "wolves", "levels": levels}]})
	var pack := Pack.new(PackInMemory.new(kinds))

	assert_eq(pack.problems, [])
	assert_eq(pack.map.size, Vector2i(20, 30))
	assert_eq(pack.map.base_size, 3)
	assert_eq(pack.map.seconds_per_tile, 2.5)
	assert_eq(pack.map.most_tiles_at_once, 400)
	assert_eq(pack.map.spawns["den"].tile, Vector2i(3, 4))
	assert_eq(pack.map.spawns["den"].respawn_seconds, 90)
	assert_eq(pack.map.nodes["meadow"].tile, Vector2i(5, 6))
	assert_eq(pack.map.nodes["meadow"].amount, 7.5)
	assert_eq(pack.map.nodes["meadow"].rate_per_hour, 12.5)
	assert_eq(pack.map.nodes["meadow"].respawn_seconds, 45)
	assert_eq(pack.map.nodes["meadow"].level, 1)
	assert_eq(pack.map.nodes["field"].level, 4)

	var wolves := pack.encounters[pack.map.spawns["den"].encounter_id]
	assert_eq(wolves.find_level(1).reward.resources, {})
	assert_eq(wolves.find_level(2).army, {"guard": 5})
	assert_eq(wolves.find_level(2).reward.resources, {"food": 2})
	assert_eq(wolves.find_level(2).reward.items, {"key": 1})
	assert_eq(wolves.find_level(2).exact_amounts, {"food": 2.5})
	assert_false(wolves.find_level(1).is_rally_only)
	assert_true(wolves.find_level(2).is_rally_only)
	assert_eq(pack.find_army_at("den"), wolves.find_level(2))
	assert_null(pack.find_army_at("nowhere"))
	assert_null(wolves.find_level(0))
	assert_null(wolves.find_level(3))


func test_says_what_is_wrong_with_a_map() -> void:
	var problems := (
		Pack.new(PackInMemory.new(GOOD.merged({"map": {"width": 9, "secondsPerTile": 1}}))).problems
	)
	assert_eq(problems, ["map.height should be a number"])


func test_knows_how_everybody_starts_to_look() -> void:
	var pack := Pack.new(PackInMemory.new(GOOD))
	assert_eq([pack.profile.default_avatar, pack.profile.longest_name], ["default", 16])
	assert_eq([pack.profile.shortest_name, pack.profile.longest_motto], [3, 0])
	assert_eq([pack.profile.avatars, pack.profile.frames], [{"default": true}, {}])
	assert_eq([pack.profile.rename_cost, pack.profile.rename_item_cost], [{}, {}])
	assert_eq([pack.profile.rename_wait_seconds, pack.profile.banned_patterns.size()], [0, 0])

	var avatars := [{"id": "a"}, {"id": "b", "default": true}, {"id": "c", "default": true}]
	var kinds := GOOD.merged({"profile": {"avatars": avatars, "nameMaxLength": 12}})
	pack = Pack.new(PackInMemory.new(kinds))
	assert_eq([pack.profile.default_avatar, pack.profile.longest_name], ["b", 12])
	assert_eq(pack.profile.avatars, {"a": false, "b": true, "c": true})


func test_knows_what_a_new_name_takes() -> void:
	var profile := Pack.new(FourXPackFolder.new("res://tests/content")).profile

	assert_eq([profile.rename_cost, profile.rename_item_cost], [{"wood": 25.0}, {"name-tag": 1}])
	assert_eq(profile.rename_wait_seconds, 90)
	assert_eq(profile.banned_patterns[0], "^admin")
	assert_eq(profile.frames, {"border": true, "laurel": false})
	assert_eq(profile.longest_motto, 40)


func test_knows_what_alliances_are_like() -> void:
	var rules := Pack.new(FourXPackFolder.new("res://tests/content")).alliance
	assert_eq([rules.shortest_tag, rules.longest_tag], [2, 4])
	assert_eq([rules.most_members, rules.wait_seconds], [3, 20])
	assert_eq([rules.identity_cost, rules.identity_item_cost], [{}, {}])
	assert_eq(rules.identity_wait_seconds, 0)

	rules = Pack.new(FourXPackFolder.new("res://tests/content_with_identity")).alliance
	assert_eq([rules.identity_cost, rules.identity_item_cost], [{"food": 30.0}, {"seal": 1}])
	assert_eq(rules.identity_wait_seconds, 60)

	rules = Pack.new(PackInMemory.new(GOOD)).alliance
	assert_eq([rules.shortest_tag, rules.longest_tag], [rules.NO_TAGS, rules.NO_TAGS])
	assert_eq([rules.most_members, rules.wait_seconds], [rules.NO_LIMIT, 0])
	assert_eq([rules.ranks.size(), rules.titles.size(), rules.lowest_rank_id()], [0, 0, ""])


## What they pay is for later, and a pack that has it loads all the same.
func test_knows_the_ranks_and_titles_of_alliances() -> void:
	var pack := Pack.new(FourXPackFolder.new("res://tests/content_with_ranks"))
	assert_eq(pack.problems, [])
	assert_eq(pack.alliance.ranks.keys(), ["novice", "elder", "officer"])
	assert_eq(pack.alliance.lowest_rank_id(), "novice")
	assert_eq(pack.alliance.ranks["officer"].cap, 1)
	assert_eq(pack.alliance.titles.keys(), ["herald", "quartermaster"])
	assert_eq(pack.alliance.titles["quartermaster"].seats, 1)


func test_a_title_without_seats_is_a_problem() -> void:
	var kinds := GOOD.duplicate(true)
	kinds["base"] = {"allianceTitles": [{"id": "herald"}]}
	assert_eq(
		Pack.new(PackInMemory.new(kinds)).problems,
		["base.allianceTitles[0].seats should be a number"]
	)


func test_knows_the_vip_levels() -> void:
	var modifier := {"stat": "atk", "percent": 5}
	var levels := [
		{"points": 0},
		{"points": 5, "grants": {"rename": 1}},
		{"points": 9, "modifiers": [modifier], "dailyReward": {"items": {"key": 2}}},
	]
	var ladder := {"levels": levels, "pointsPerPremiumSpent": {"gems": 3}}
	var pack := Pack.new(PackInMemory.new(GOOD.merged({"vip": ladder})))

	assert_eq(pack.problems, [])
	assert_eq(pack.vip.last_level(), 2)
	assert_eq(pack.vip.grants(), [{}, {"rename": 1}, {}])
	assert_eq([pack.vip.levels[2].points, pack.vip.levels[2].gives.modifiers[0].percent], [9, 5.0])
	assert_eq(
		[0, 4, 5, 8, 9, 99].map(func(points: int) -> int: return pack.vip.level_at(points)),
		[0, 0, 1, 1, 2, 2]
	)
	assert_eq(pack.vip.daily_reward_at(2).items, {"key": 2})
	assert_eq([pack.vip.daily_reward_at(1), pack.vip.daily_reward_at(3)], [null, null])
	assert_eq(pack.vip.points_for_purchase("gems", 4), 12)
	assert_eq(pack.vip.points_for_purchase("food", 4), 0)


func test_has_no_vip_levels_unless_it_says_so() -> void:
	var ladder := Pack.new(PackInMemory.new(GOOD)).vip

	assert_eq([ladder.levels.size(), ladder.last_level(), ladder.level_at(9)], [0, 0, 0])
	assert_null(ladder.daily_reward_at(0))


func test_skips_what_it_does_not_know() -> void:
	var kinds := GOOD.duplicate(true)
	kinds["commanders"] = [{"id": "first"}]
	kinds["buildings"][0]["hologram"] = {"colour": "blue"}

	assert_eq(Pack.new(PackInMemory.new(kinds)).problems, [])


func test_says_what_is_missing() -> void:
	var problems := Pack.new(PackInMemory.new({})).problems
	assert_eq(problems, ["resources should be a list", "buildings should be a list"])


func test_says_where_a_definition_is_wrong() -> void:
	var kinds := GOOD.duplicate(true)
	kinds["buildings"][0]["levels"][1] = {"cost": {"food": "a lot"}}
	var problems := Pack.new(PackInMemory.new(kinds)).problems

	assert_eq(
		problems,
		[
			"buildings[0].levels[1].cost.food should be a number",
			"buildings[0].levels[1].buildSeconds should be a number",
		]
	)


func test_knows_what_an_item_does() -> void:
	var items := _items_with(
		{
			"crate": {"type": "resources", "amounts": {"food": 5, "gems": 0.5}},
			"hurry": {"type": "speedup", "seconds": 60, "queue": "any"},
			"build-hurry": {"type": "speedup", "seconds": 60, "queue": "build"},
		}
	)

	assert_eq(items.keys(), ["crate", "hurry", "build-hurry"])
	assert_eq(items["crate"].effect, FourXItem.RESOURCES)
	assert_eq(items["crate"].resources, {"food": 5.0, "gems": 0.5})
	assert_false(items["crate"].works_on("build"))
	assert_eq(items["hurry"].effect, FourXItem.SPEED_UP)
	assert_eq(items["hurry"].seconds, 60)
	assert_true(items["hurry"].works_on("research"))
	assert_true(items["build-hurry"].works_on("build"))
	assert_false(items["build-hurry"].works_on("training"))


## Something from a newer engine.
func test_has_items_it_can_not_use() -> void:
	var effects := {
		"wand": {"type": "magic", "seconds": "forever", "amounts": 3, "queue": null},
		"throne": {"type": "leader", "modifiers": {"atk": 5}},
	}
	var items := _items_with(effects)

	for item_id: String in effects:
		var effect: String = effects[item_id]["type"]
		assert_eq(items[item_id].effect, effect)
		assert_false(items[item_id].is_supported())
		assert_false(items[item_id].works_on("build"))


func test_knows_what_a_perk_gives_and_for_how_long() -> void:
	var grants := {"buildQueues": 1, "marches": 2}
	var kinds := {
		"banner": {"type": "perk", "seconds": 60, "modifiers": [{"stat": "attack", "percent": 5}]},
		"builder": {"type": "perk", "seconds": 5, "group": "builders", "grants": grants},
		"crate": {"type": "resources", "amounts": {"food": 5}},
	}
	var pack := _pack_with(kinds)

	assert_true(pack.items["banner"].is_supported())
	assert_false(pack.items["banner"].works_on("build"))
	assert_eq(pack.items["banner"].seconds, 60)
	assert_eq(pack.items["banner"].grants, {})
	assert_eq(pack.items["builder"].grants, grants)
	assert_eq(pack.items["banner"].group, "banner")
	assert_eq(pack.items["crate"].grants, {})
	assert_eq(pack.items["crate"].group, "")
	assert_eq(pack.perk_group_of("builder"), "builders")
	assert_eq(pack.perk_group_of("banner"), "banner", "a group of its own")
	assert_eq(pack.perk_group_of("gone from the pack"), "gone from the pack")


func test_knows_what_an_item_unlocks() -> void:
	var items := _items_with(
		{"face": {"type": "unlock", "avatar": "a"}, "edge": {"type": "unlock", "frame": "f"}}
	)

	assert_true(items["face"].is_supported())
	assert_eq([items["face"].avatar, items["face"].frame], ["a", ""])
	assert_eq([items["edge"].avatar, items["edge"].frame], ["", "f"])


func test_knows_the_table_that_an_item_rolls_on() -> void:
	var items := _items_with(
		{"egg": {"type": "drop", "drop": "nest"}, "medal": {"type": "vipPoints", "amount": 5}}
	)

	assert_eq([items["egg"].effect, items["egg"].drop], [FourXItem.DROP, "nest"])
	assert_eq(items["medal"].drop, "")


func test_knows_the_vip_points_of_an_item() -> void:
	var items := _items_with(
		{"medal": {"type": "vipPoints", "amount": 5}, "chest": {"type": "drop", "amount": 5}}
	)

	assert_true(items["medal"].is_supported())
	assert_eq([items["medal"].effect, items["medal"].vip_points], [FourXItem.VIP_POINTS, 5])
	assert_eq(items["chest"].vip_points, 0)


## The tables are for servers only. A game that has them all the same doesn't notice, whatever they
## are like.
func test_leaves_the_tables_of_drops_to_the_server() -> void:
	var egg := {"id": "egg", "effect": {"type": "drop", "drop": "gone"}}
	for tables: Variant in [null, [], "nonsense", [{"id": 5}]]:
		var kinds := GOOD.merged({"items": [egg], "drops": tables})
		var pack := Pack.new(PackInMemory.new(kinds))
		assert_eq(pack.problems, [])
		assert_eq(pack.items["egg"].effect, FourXItem.DROP)
		assert_true(pack.items["egg"].is_supported())


func test_has_no_items_unless_it_says_so() -> void:
	assert_eq(Pack.new(PackInMemory.new(GOOD)).items.size(), 0)


## A good pack with items that have these effects, by id.
func _items_with(effects: Dictionary) -> Dictionary[String, FourXItem]:
	return _pack_with(effects).items


func _pack_with(effects: Dictionary) -> Pack:
	var items: Array[Dictionary] = []
	for item_id: String in effects:
		items.append({"id": item_id, "effect": effects[item_id]})
	var pack := Pack.new(PackInMemory.new(GOOD.merged({"items": items})))

	assert_eq(pack.problems, [])
	return pack


## A permanent quest with a step of each kind.
func _start() -> Dictionary:
	var hall := {"reach": [{"buildingId": "hall", "level": 2}], "reward": {"items": {"key": 1}}}
	var claims := {"count": {"on": "quest.claimed", "points": 7}, "target": 7, "reward": {}}
	return {"id": "start", "reset": "none", "steps": [hall, claims]}
