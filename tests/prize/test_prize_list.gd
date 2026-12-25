extends GutTest

const BaseViews := preload("../support/base_views.gd")
const IsoTime := preload("res://addons/4x_client/shared/iso_time.gd")
const JsonRecord := preload("res://addons/4x_client/shared/json_record.gd")
const PrizeList := preload("res://addons/4x_client/prize/prize_list.gd")

const NOW_MS := BaseViews.AS_OF_MS
const NEVER := {"expiresAt": null}


## As the engine writes it for a member of an alliance that came first.
func test_reads_a_prize_for_the_place_of_an_alliance() -> void:
	var details := {
		"eventId": "e1",
		"templateId": "race",
		"rank": null,
		"points": 0,
		"allianceId": "a1",
		"allianceRank": 1,
		"alliancePoints": 70,
	}
	var prize := _list([{"details": details}]).prizes[0]
	assert_eq([prize.id, prize.kind], ["p1", FourXPrize.EVENT_PLACE])
	assert_eq(prize.details, details)
	assert_eq([prize.reward.resources, prize.reward.items], [{"food": 40}, {"trophy": 2}])
	assert_eq([prize.won_ms, prize.expires_ms], [NOW_MS - 1000, NOW_MS + 5000])


func test_reads_a_kind_it_does_not_know() -> void:
	var prize := _list([{"kind": "season.won", "details": {"league": "gold"}}]).prizes[0]
	assert_eq([prize.kind, prize.details], ["season.won", {"league": "gold"}])
	assert_eq(_list([{"kind": "season.won", "details": null}]).prizes[0].details, {})


func test_a_prize_can_wait_for_good() -> void:
	var list := _list([NEVER])
	assert_eq(list.prizes[0].expires_ms, FourXPrize.NEVER_MS)
	assert_eq(list.count_at(FourXPrize.NEVER_MS - 1), 1)


func test_a_prize_is_gone_at_its_moment() -> void:
	var list := _list([NEVER, {}])
	assert_eq([list.prizes_at(NOW_MS + 4999).size(), list.count_at(NOW_MS + 4999)], [2, 2])
	assert_eq(list.prizes_at(NOW_MS + 5000), [list.prizes[0]])
	assert_eq(list.count_at(NOW_MS + 5000), 1)


## They aren't on the page, so nobody here knows when they are gone.
func test_counts_those_that_the_server_did_not_show() -> void:
	var list := _list([NEVER, {}], 7)
	assert_eq([list.count_at(NOW_MS), list.count_at(NOW_MS + 5000)], [7, 6])


func test_is_old_after_half_a_minute() -> void:
	assert_eq(_list([]).old_from_ms, NOW_MS + 30_000)
	assert_eq(_list([{}]).old_from_ms, NOW_MS + 30_000)


## Then another one moves up.
func test_is_old_sooner_when_there_are_more() -> void:
	assert_eq(_list([NEVER, {}], 3).old_from_ms, NOW_MS + 5000)
	assert_eq(_list([NEVER], 3).old_from_ms, NOW_MS + 30_000)


func test_what_does_not_fit_follows_the_base() -> void:
	var prize := _list([{"preview": {"overflow": {"food": 1}}}]).prizes[0]
	var base := BaseViews.state({"resources": {"food": BaseViews.resource(70, 100, 36_000)}})

	assert_eq(prize.seen_by(base, NOW_MS).overflow, {"food": 10})
	assert_eq(prize.seen_by(base, NOW_MS + 1000).overflow, {"food": 20})
	assert_eq(prize.seen_by(base, NOW_MS + 60_000).overflow, {"food": 40}, "all of it")
	base = BaseViews.state({"resources": {"food": BaseViews.resource(60, 100, 0)}})
	assert_eq(prize.seen_by(base, NOW_MS).overflow, {})
	base = BaseViews.state({"resources": {"food": BaseViews.resource(5000, null, 0)}})
	assert_eq(prize.seen_by(base, NOW_MS).overflow, {})


## Part of a unit is lost as well, so it counts as one.
func test_what_does_not_fit_is_rounded_up() -> void:
	var prize := _list([{}]).prizes[0]
	var base := BaseViews.state({"resources": {"food": BaseViews.resource(70, 109.9, 0)}})
	assert_eq(prize.seen_by(base, NOW_MS).overflow, {"food": 1})


## The server's list came in after the base, so the store can be fuller than that says. It goes on
## from there as fast as the base says, up or down.
func test_what_the_server_said_after_the_base_counts() -> void:
	var prize := _list([{"preview": {"overflow": {"food": 15}}}]).prizes[0]
	var rising := BaseViews.state({"resources": {"food": BaseViews.resource(50, 100, 3600)}})
	var told_ms := NOW_MS + 5000
	assert_eq(prize.seen_by(rising, told_ms, told_ms).overflow, {"food": 15})
	assert_eq(prize.seen_by(rising, told_ms + 10_000, told_ms).overflow, {"food": 25})
	assert_eq(prize.seen_by(rising, told_ms + 60_000, told_ms).overflow, {"food": 40}, "all of it")
	assert_eq(prize.seen_by(rising, NOW_MS).overflow, {}, "the base is the newer one")

	var falling := BaseViews.state({"resources": {"food": BaseViews.resource(75, 100, -3600)}})
	assert_eq(prize.seen_by(falling, NOW_MS + 10_000, NOW_MS).overflow, {"food": 5})
	assert_eq(prize.seen_by(falling, NOW_MS + 15_000, NOW_MS).overflow, {})


## A base has no limit to go by for a resource that it never had.
func test_the_server_knows_the_limit_of_a_new_resource() -> void:
	var nothing := BaseViews.state({})
	var fits := _list([{}]).prizes[0]
	assert_eq(fits.seen_by(nothing, NOW_MS).overflow, {})
	var too_much := _list([{"preview": {"overflow": {"food": 15.5}}}]).prizes[0]
	assert_eq(too_much.seen_by(nothing, NOW_MS).overflow, {"food": 16})


func _list(prizes: Array[Dictionary], unclaimed: int = prizes.size()) -> PrizeList:
	var views := prizes.map(
		func(prize: Dictionary) -> Dictionary:
			return (
				prize
				. merged(
					{
						"id": "p1",
						"kind": "event.ranked",
						"sourceId": "e1",
						"details": {},
						"reward": {"resources": {"food": 40}, "items": {"trophy": 2}},
						"createdAt": IsoTime.from_unix_ms(NOW_MS - 1000),
						"expiresAt": IsoTime.from_unix_ms(NOW_MS + 5000),
						"preview": {"resources": {}, "debtPaid": {}, "items": {}, "overflow": {}},
					}
				)
			)
	)
	var problems: Array[String] = []
	var answer := {"prizes": views, "next": null, "unclaimed": unclaimed}
	var list := PrizeList.of(JsonRecord.of(answer, "", problems), NOW_MS)
	assert_eq(problems, [])
	return list
