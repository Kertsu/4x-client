extends "support/client_test.gd"
## What the player's ranks and titles pay, and what is read for it.

const ChangedPack := preload("support/changed_pack.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")
const PackInMemory := preload("support/pack_in_memory.gd")
const RequestScript := preload("res://addons/4x_client/connection/request.gd")

const SECONDS_UNTIL_OLD := 30
## Between two payouts of the herald and of the officer, and how long each waits.
const HERALD_SECONDS := 60
const OFFICER_SECONDS := 3600
const LIFE_SECONDS := 86_400

const LIST := "/alliance/rewards"

var alliance: FourXAlliances
var claims: Array[FourXClaim]
## The leader, by the id of their base.
var ada: String


func pack_folder() -> String:
	return "res://tests/content_with_ranks"


## The player is a herald in Ada's alliance from now on.
func before_each() -> void:
	super()
	claims = []
	alliance = client.alliance
	await client.sign_in()
	ada = server.add_player("Ada")
	server.set_alliance(_own_id(), server.add_alliance(ada, "The Hall", "HALL"))
	server.set_alliance_rank(_own_id(), "elder", "herald")
	line.sent.clear()


func test_the_pack_says_what_they_pay_and_how_often() -> void:
	var officer := alliance.find_rank("officer")
	assert_eq(officer.reward.resources, {"food": 10})
	assert_eq(officer.reward_interval_seconds, OFFICER_SECONDS)
	var quartermaster := alliance.find_title("quartermaster")
	assert_eq(quartermaster.reward.items, {"permit": 1})
	assert_eq(quartermaster.reward_interval_seconds, 90)
	var novice := alliance.find_rank("novice")
	assert_eq([novice.reward, novice.reward_interval_seconds], [null, 0])

	officer.reward.resources["food"] = 1000
	quartermaster.reward.items.clear()
	assert_eq(officer.reward.resources, {"food": 10}, "nobody can change it")
	assert_eq(quartermaster.reward.items, {"permit": 1})


func test_a_title_without_a_reward_pays_nothing() -> void:
	var kinds := {"base": {"allianceTitles": [{"id": "fool", "seats": 1}]}, "resources": []}
	var pack := Pack.new(PackInMemory.new(kinds))
	var fool := pack.alliance.titles["fool"]
	assert_eq([fool.reward, fool.reward_interval_seconds], [null, 0])


## Every number in it is one higher. What was there before is paid by the new one, too.
func test_goes_by_a_newer_pack() -> void:
	var newer := ChangedPack.new(pack_folder())
	newer.raise_all_numbers()
	server.update_pack(newer)
	client._pack.replace_with(Pack.new(newer))
	var herald := alliance.find_title("herald")
	assert_eq([herald.reward.resources, herald.reward_interval_seconds], [{"food": 2}, 61])

	clock.advance(HERALD_SECONDS)
	_look()
	assert_eq(alliance.rewards(), [])
	clock.advance(SECONDS_UNTIL_OLD)
	_look()
	assert_eq(alliance.rewards()[0].reward.resources, {"food": 2})
	assert_eq((await alliance.claim_rewards()).reward.resources, {"food": 2})


func test_reads_nothing_for_a_game_that_never_asks() -> void:
	_play(120, func() -> void: alliance.mine())

	assert_eq(line.sent_to(LIST), [])


func test_shows_what_waits_and_for_how_long() -> void:
	clock.advance(HERALD_SECONDS)
	assert_eq(alliance.rewards(), [])
	assert_false(alliance.are_rewards_known())
	assert_eq(line.sent, [], "a question sends nothing right away")
	clock.advance(0)

	assert_true(alliance.are_rewards_known())
	var paid := alliance.rewards()[0]
	assert_eq([paid.title_id, paid.rank_id, paid.reward.resources], ["herald", "", {"food": 1}])
	assert_eq(paid.earned_ms, server._now_ms())
	assert_eq(alliance.time_to_claim(paid), float(LIFE_SECONDS))
	clock.advance(10)
	assert_eq(alliance.time_to_claim(paid), LIFE_SECONDS - 10.0)
	clock.advance(LIFE_SECONDS)
	assert_eq(alliance.time_to_claim(paid), 0.0)


func test_what_a_game_gets_is_its_own() -> void:
	clock.advance(HERALD_SECONDS)
	_look()
	var list := alliance.rewards()
	list[0].reward.resources["food"] = 1000
	list[0].expires_ms = 0
	list.clear()

	assert_eq(alliance.rewards()[0].reward.resources, {"food": 1})
	assert_gt(alliance.rewards()[0].expires_ms, 0)


func test_a_new_one_shows_while_somebody_looks() -> void:
	_look()
	var told: Array[int] = []
	alliance.changed.connect(func() -> void: told.append(alliance.rewards().size()))
	_play(HERALD_SECONDS + SECONDS_UNTIL_OLD, alliance.rewards)

	assert_eq(told[-1], 1)
	assert_between(line.sent_to(LIST).size(), 3, 4)
	line.sent.clear()
	clock.advance(1000)
	assert_eq(line.sent, [], "nobody asks any more")


## Also without a connection.
func test_one_that_runs_out_is_gone_at_its_moment() -> void:
	clock.advance(HERALD_SECONDS)
	server.set_alliance_rank(_own_id(), "elder")
	clock.advance(LIFE_SECONDS - 10)
	_look()
	line.is_cut = true
	clock.advance(9.75)
	assert_eq(alliance.rewards().size(), 1)
	clock.advance(0.25)
	assert_eq(alliance.rewards(), [])
	assert_true(alliance.are_rewards_known())


## 50 at a time, and what is behind them moves up when the first one is gone.
func test_shows_the_first_fifty() -> void:
	clock.advance(HERALD_SECONDS * 60)
	# No more are earned.
	server.set_alliance_rank(_own_id(), "elder")
	var first_ms: int = server._now_ms() - HERALD_SECONDS * 59 * 1000
	_look()
	assert_eq(alliance.rewards().size(), 50)
	assert_eq(alliance.rewards()[0].earned_ms, first_ms)

	clock.advance(LIFE_SECONDS - HERALD_SECONDS * 59 - 1)
	_look()
	assert_eq(alliance.rewards()[0].earned_ms, first_ms)
	clock.advance(1)
	_look()
	assert_eq(alliance.rewards().size(), 50)
	assert_eq(alliance.rewards()[0].earned_ms, first_ms + HERALD_SECONDS * 1000)


func test_claims_all_at_once() -> void:
	server.set_alliance_rank(_own_id(), "elder", "quartermaster")
	clock.advance(180)
	_look()
	assert_eq(alliance.rewards().size(), 2)
	var claim := await alliance.claim_rewards()

	assert_true(claim.ok, claim.reason)
	assert_eq([claim.reward.resources, claim.reward.items], [{"food": 4}, {"permit": 2}])
	assert_eq([client.amount_of("food"), client.items_of("permit")], [104, 2])
	assert_eq(alliance.rewards(), [], "it is up to date with the result")
	line.sent.clear()
	_look()
	assert_eq(line.sent, [])


func test_claims_more_than_it_shows() -> void:
	clock.advance(HERALD_SECONDS * 60)
	_look()
	assert_eq((await alliance.claim_rewards()).reward.resources, {"food": 60})
	assert_eq(alliance.rewards(), [])


## The game has a button and never a list.
func test_claims_without_a_look_before() -> void:
	clock.advance(HERALD_SECONDS)
	assert_eq((await alliance.claim_rewards()).reward.resources, {"food": 1})
	assert_eq([alliance.are_rewards_known(), alliance.rewards()], [true, []])


func test_nothing_to_claim_is_no_refusal() -> void:
	var claim := await alliance.claim_rewards()

	assert_true(claim.ok)
	assert_eq([claim.reward.resources, claim.reward.items], [{}, {}])


func test_a_full_store_takes_less() -> void:
	server.set_amount("food", 498)
	clock.advance(HERALD_SECONDS * 5)
	assert_eq((await alliance.claim_rewards()).reward.resources, {"food": 2})
	assert_eq(client.amount_of("food"), 500)
	clock.advance(HERALD_SECONDS)
	assert_eq((await alliance.claim_rewards()).reward.resources, {"food": 0})
	_look()
	assert_eq(alliance.rewards(), [], "the rest is lost")


## What a farm has made since the base was read last takes up room, too.
func test_a_store_that_fills_up_takes_less() -> void:
	await _play_with_a_farm()
	clock.advance(398)
	var claim := await alliance.claim_rewards()

	assert_eq(claim.reward.resources, {"food": 2})
	assert_eq(client.amount_of("food"), 500)


func test_a_lost_answer_claims_once() -> void:
	clock.advance(HERALD_SECONDS * 3)
	line.lost_answers = 2
	_start_claim()
	clock.advance(5)

	var sent := line.sent_to(LIST + "/claim")
	assert_eq([sent.size(), sent[1].key, sent[2].key], [3, sent[0].key, sent[0].key])
	assert_eq([sent[0].method, sent[0].body], [RequestScript.POST, {"all": true}] as Array)
	assert_eq(claims[0].reward.resources, {"food": 3})
	assert_eq(client.amount_of("food"), 103)


## It has run all the same.
func test_a_claim_without_an_answer_shows_later() -> void:
	clock.advance(HERALD_SECONDS)
	_look()
	line.lost_answers = 100
	_start_claim()
	clock.advance(31)
	assert_eq([claims[0].reason, claims[0].reward.resources], [FourXResult.NO_ANSWER, {}])
	line.lost_answers = 0
	_play(20, alliance.are_rewards_known)

	assert_eq(alliance.rewards(), [])
	assert_eq(client.amount_of("food"), 101)


## The end of the first claim must not keep the list from being read after the second.
func test_two_claims_at_once() -> void:
	clock.advance(HERALD_SECONDS - 0.1)
	_look()
	line.seconds_back = 0.2
	_start_claim()
	# The first one got nothing. The payout came right after it, and is on the list that it read.
	clock.advance(0.7)
	assert_eq([claims.size(), alliance.rewards().size()], [0, 1])
	_start_claim()
	while claims.size() < 2:
		clock.advance(0.05)

	assert_eq([claims[0].reward.resources, claims[1].reward.resources], [{}, {"food": 1}])
	assert_eq([alliance.are_rewards_known(), alliance.rewards()], [true, []])
	assert_false(alliance._rewards._list.follows_orders)


func test_other_orders_do_not_read_them() -> void:
	_look()
	line.sent.clear()
	await client.profile.set_avatar("default")
	await alliance.leave()

	assert_eq(line.sent_to(LIST), [])


func test_a_title_that_is_put_there_again_goes_on() -> void:
	clock.advance(HERALD_SECONDS - 10)
	server.set_alliance_rank(_own_id(), "officer", "herald")
	clock.advance(10)
	_look()

	assert_eq(alliance.rewards().size(), 1)


func test_what_was_earned_stays_without_an_alliance() -> void:
	clock.advance(HERALD_SECONDS)
	_look()
	assert_true((await alliance.leave()).ok)
	assert_null(alliance.mine())
	assert_eq(alliance.rewards().size(), 1)
	clock.advance(HERALD_SECONDS)
	_look()
	assert_eq(alliance.rewards().size(), 1, "but there are no more")

	assert_eq((await alliance.claim_rewards()).reward.resources, {"food": 1})


func test_what_was_earned_stays_for_somebody_who_was_sent_away() -> void:
	clock.advance(HERALD_SECONDS)
	_look()
	server.set_alliance(_own_id(), "")
	clock.advance(SECONDS_UNTIL_OLD)
	alliance.mine()
	_look()

	assert_null(alliance.mine())
	assert_eq(alliance.rewards().size(), 1)


func test_needs_a_player() -> void:
	clock.advance(HERALD_SECONDS)
	_look()
	client.sign_out()
	line.sent.clear()
	assert_eq([alliance.rewards(), alliance.are_rewards_known()], [[], false])
	assert_eq((await alliance.claim_rewards()).reason, FourXResult.NOT_SIGNED_IN)
	assert_eq(line.sent, [])

	await client.sign_in()
	assert_eq(alliance.rewards(), [], "nothing is left to the next player")
	clock.advance(0)
	assert_eq([alliance.rewards(), alliance.are_rewards_known()], [[], true])


func test_passes_on_any_refusal() -> void:
	server.refuse_next_order("A_CODE_FROM_A_NEWER_ENGINE")
	var claim := await alliance.claim_rewards()

	assert_eq([claim.ok, claim.reason], [false, "A_CODE_FROM_A_NEWER_ENGINE"])


func test_a_freed_client_leaves_nothing_behind() -> void:
	_look()
	var held := _hold_weakly()
	alliance = null
	client.free()

	for each: WeakRef in held:
		assert_true(each.get_ref() == null)


## In a function of its own, because a local variable would hold them until the test ends.
func _hold_weakly() -> Array[WeakRef]:
	return [weakref(alliance), weakref(alliance._rewards), weakref(alliance._rewards._list)]


## Starts over with a farm that makes one food a second, and a title that pays 10 every minute.
func _play_with_a_farm() -> void:
	var pay := {"intervalSeconds": HERALD_SECONDS, "resources": {"food": 10}}
	var level := {"cost": {}, "buildSeconds": 1, "productionPerHour": {"food": 3600}}
	var pack := (
		PackInMemory
		. new(
			{
				"base":
				{
					"allianceTitles": [{"id": "herald", "seats": 1, "reward": pay}],
					"allianceRewardExpirySeconds": LIFE_SECONDS,
				},
				"buildings": [{"id": "farm", "startingLevel": 1, "levels": [level]}],
				"resources": [{"id": "food", "starting": 100, "defaultStorage": 500}],
			}
		)
	)
	client.free()
	server = FourXFakeServer.new(pack, clock)
	line = Line.new(server, clock)
	sessions = SessionMemory.new()
	client = FourXClient.new(line, pack, sessions, clock)
	add_child_autofree(client)
	alliance = client.alliance
	assert_true((await client.sign_in()).ok)
	server.set_alliance(_own_id(), server.add_alliance(server.add_player("Ada"), "The Hall"))
	server.set_alliance_rank(_own_id(), "", "herald")


## Asks four times a second, like a screen.
func _play(seconds: float, question: Callable) -> void:
	for step: int in int(seconds * 4):
		question.call()
		clock.advance(0.25)


func _look() -> void:
	alliance.rewards()
	clock.advance(0)


func _own_id() -> String:
	return sessions.find_session("line").base_id


func _start_claim() -> void:
	@warning_ignore("missing_await")
	_keep_claim()


func _keep_claim() -> void:
	claims.append(await alliance.claim_rewards())
