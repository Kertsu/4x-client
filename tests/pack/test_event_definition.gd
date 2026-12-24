extends GutTest
## Events as a content pack writes them.

const EventDefinition := preload("res://addons/4x_client/pack/event_definition.gd")
const PackInMemory := preload("res://tests/support/pack_in_memory.gd")

const TRAINING := {"on": "unit.trained", "points": 2}


func test_reads_an_event() -> void:
	var requires := [{"buildingId": "hall", "level": 2}]
	var tier := {"points": 10, "reward": {"items": {"key": 1}}}
	var event := _event({"claimSeconds": 60, "requires": requires, "tiers": [tier]})

	assert_eq([event.id, event.duration_seconds, event.claim_seconds], ["sprint", 3600, 60])
	assert_eq(event.requires[0].any_of[0].id, "hall")
	assert_eq([event.tiers[0].points, event.tiers[0].reward.items], [10, {"key": 1}])
	assert_eq([event.scores[0].rule.on, event.scores[0].rule.points], ["unit.trained", 2])


func test_most_can_be_left_out() -> void:
	var event := _event({})
	assert_eq([event.claim_seconds, event.requires, event.tiers], [0, [], []])
	assert_eq(event.scores[0].weight, 1.0)


func test_the_weight_of_a_rule_goes_before_that_of_the_event() -> void:
	var own := TRAINING.merged({"scopes": {"personal": 0, "alliance": 3}})
	var other := TRAINING.merged({"scopes": {"alliance": 3}})
	var event := _event({"scopes": {"personal": 1.5}, "rules": [own, other, TRAINING]})

	var weights := event.scores.map(
		func(score: EventDefinition.Score) -> float: return score.weight
	)
	assert_eq(weights, [0.0, 1.5, 1.5])


func test_a_place_wins_what_its_range_says() -> void:
	var first := {"from": 1, "to": 1, "reward": {"items": {"medal": 1}}}
	var next := {"from": 3, "to": 4, "reward": {"resources": {"wood": 5}}}
	var event := _event({"rankRewards": {"personal": [first, next], "alliance": [first]}})

	assert_eq(event.reward_for(1).items, {"medal": 1})
	assert_eq([event.reward_for(2), event.reward_for(5)], [null, null])
	assert_eq(
		[event.reward_for(3).resources, event.reward_for(4).resources], [{"wood": 5}, {"wood": 5}]
	)
	assert_eq(event.prize_days, 0)
	assert_eq(_event({"prizeExpiresDays": 3}).prize_days, 3)
	assert_null(_event({}).reward_for(1))


func test_a_pack_without_events_has_none() -> void:
	var problems: Array[String] = []
	assert_eq(EventDefinition.all_in(PackInMemory.new({}), problems), [])
	assert_eq(problems, [])


func test_says_what_is_wrong() -> void:
	var problems: Array[String] = []
	var pack := PackInMemory.new({"events": [{"id": "sprint", "rules": []}]})
	EventDefinition.all_in(pack, problems)

	assert_eq(problems, ["events[0].durationSeconds should be a number"])


func _event(more: Dictionary) -> EventDefinition:
	var problems: Array[String] = []
	var plain := {"id": "sprint", "durationSeconds": 3600, "rules": [TRAINING]}
	var pack := PackInMemory.new({"events": [plain.merged(more, true)]})
	var events := EventDefinition.all_in(pack, problems)
	assert_eq(problems, [])
	return events[0]
