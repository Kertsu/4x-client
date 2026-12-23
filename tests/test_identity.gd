extends "support/client_test.gd"
## Another name and tag for the player's alliance, and what the client makes of them.

const ChangedPack := preload("support/changed_pack.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")
const RequestScript := preload("res://addons/4x_client/connection/request.gd")

const WAIT_SECONDS := 60
const SECONDS_UNTIL_OLD := 30

var alliance: FourXAlliances
var own_id: String
var ada: String
var results: Array[FourXResult]


func pack_folder() -> String:
	return "res://tests/content_with_identity"


func before_each() -> void:
	super()
	results = []
	alliance = client.alliance
	await client.sign_in()
	own_id = sessions.find_session("line").base_id
	ada = server.add_player("Ada")
	server.set_items("seal", 4)
	await alliance.found("The Hall", "HALL")
	line.sent.clear()


func test_says_the_price() -> void:
	var cost := alliance.identity_cost()
	assert_eq(cost.resources, {"food": 30})
	assert_eq(cost.items, {"seal": 1})


func test_everything_shows_it_when_the_result_comes() -> void:
	var home := client.map.home()
	client.map.bases_in(home)
	client.reports.all()
	client.quests.all()
	clock.advance(0)
	assert_eq(client.map.bases_in(home)[0].alliance_tag, "HALL")
	server.answer_delay_seconds = 0.1
	_start(alliance.change_identity.bind("New Hall", "NEW"))
	clock.advance(1)

	assert_true(results[0].ok)
	assert_eq([alliance.mine().name, alliance.mine().tag], ["New Hall", "NEW"])
	assert_eq([client.amount_of("food"), client.items_of("seal")], [70, 3])
	client.map.bases_in(home)
	client.reports.all()
	client.quests.all()
	clock.advance(1)
	assert_eq(client.map.bases_in(home)[0].alliance_tag, "NEW")
	assert_eq(client.reports.all()[0].kind, "alliance.tagChanged")
	assert_eq(client.quests.all()[0].steps[0].progress, 1)


func test_sends_only_what_is_new() -> void:
	await alliance.change_identity("The Hall", "NEW")
	clock.advance(WAIT_SECONDS)
	await alliance.change_identity(" New Hall ", "NEW")
	await alliance.change_identity("New Hall", "")

	assert_eq(_bodies(), [{"tag": "NEW"}, {"name": " New Hall "}, {}])


func test_counts_down_to_the_next_change() -> void:
	server.answer_delay_seconds = 1
	_start(alliance.change_identity.bind("", "NEW"))
	clock.advance(10)
	assert_eq(_seconds_to_wait(), WAIT_SECONDS - 9, "from the answer on")
	assert_eq(alliance.missing_for_identity("The Hall", "NEW"), [], "nothing is new")
	clock.advance(WAIT_SECONDS - 9)
	assert_eq(alliance.missing_for_identity("", "TWO"), [])


func test_counts_down_after_every_change() -> void:
	server.answer_delay_seconds = 1
	for tag: String in ["ONE", "TOW", "TRE"]:
		_start(alliance.change_identity.bind("", tag))
		clock.advance(10)
		assert_true(results[-1].ok)
		assert_eq(_seconds_to_wait(), WAIT_SECONDS - 9, tag)
		clock.advance(WAIT_SECONDS)
		_hear_now()
		clock.advance(5)


func test_tells_that_there_is_a_wait() -> void:
	var told: Array[int] = []
	alliance.changed.connect(func() -> void: told.append(_seconds_to_wait()))
	await alliance.change_identity("", "NEW")

	assert_eq(told[-1], WAIT_SECONDS)


func test_what_changes_nothing_starts_no_wait() -> void:
	assert_true((await alliance.change_identity("The Hall", "HALL")).ok)
	assert_eq((await alliance.change_identity("", "!")).reason, "INVALID_TAG")

	assert_eq(alliance.missing_for_identity("", "NEW"), [])


func test_a_second_tap_changes_no_wait() -> void:
	server.answer_delay_seconds = 1
	_start(alliance.change_identity.bind("", "NEW"))
	_start(alliance.change_identity.bind("", "NEW"))
	clock.advance(20)

	assert_eq([results[0].ok, results[1].ok], [true, true])
	assert_eq(client.items_of("seal"), 3)
	assert_eq(_seconds_to_wait(), WAIT_SECONDS - 19)


## The refusal names the end only in words for people.
func test_the_wait_is_not_known_after_the_change_of_another() -> void:
	_let_ada_change("", "NEW")
	_look_later()
	assert_eq(alliance.mine().tag, "NEW")
	assert_eq(alliance.missing_for_identity("", "TWO"), [])

	assert_eq((await alliance.change_identity("", "TWO")).reason, "IDENTITY_COOLDOWN")
	assert_eq(alliance.missing_for_identity("", "TWO"), [])


## An answer that took long lets the client count too long.
func test_a_wait_ends_when_another_member_changes_it_again() -> void:
	for round_number: int in 2:
		_hear_now()
		line.lost_answers = 3
		_start(alliance.change_identity.bind("", "OWN%d" % round_number))
		clock.advance(20)
		assert_true(results[-1].ok)
		clock.advance(WAIT_SECONDS - 20)
		assert_gt(_seconds_to_wait(), 0)

		if round_number == 0:
			_let_ada_change("New Hall", "")
		else:
			_let_ada_change("", "ADA")
		_hear_now()
		assert_eq(alliance.missing_for_identity("", "TWO"), [])
		clock.advance(WAIT_SECONDS)


## Ada has given it the same tag long ago, and nobody has asked the client since.
func test_the_wait_is_not_known_when_the_alliance_was_old() -> void:
	_let_ada_change("", "NEW")
	clock.advance(WAIT_SECONDS / 2.0 + 1)
	assert_true((await alliance.change_identity("", "NEW")).ok)
	assert_eq(client.items_of("seal"), 4)

	assert_eq(alliance.missing_for_identity("", "TWO"), [])


func test_the_wait_is_not_known_without_an_answer() -> void:
	line.lost_answers = 1000
	_start(alliance.change_identity.bind("", "NEW"))
	clock.advance(31)
	assert_eq(results[0].reason, FourXResult.NO_ANSWER)
	line.lost_answers = 0
	clock.advance(20)
	_look_later()

	assert_eq([alliance.mine().tag, client.items_of("seal")], ["NEW", 3])
	assert_eq(alliance.missing_for_identity("", "TWO"), [])


## The first order did it half a minute ago, and the player gives it again while the client is still
## finding that out.
func test_the_wait_is_not_known_when_the_order_is_given_again() -> void:
	line.lost_answers = 1000
	_start(alliance.change_identity.bind("", "NEW"))
	clock.advance(30)
	assert_eq(results[0].reason, FourXResult.NO_ANSWER)
	line.lost_answers = 0
	assert_eq(alliance.mine().tag, "HALL")
	_start(alliance.change_identity.bind("", "NEW"))
	clock.advance(40)

	assert_true(results[1].ok)
	assert_eq([alliance.mine().tag, client.items_of("seal")], ["NEW", 3])
	assert_eq(alliance.missing_for_identity("", "TWO"), [])


## The engine goes by its pack of now, too.
func test_a_newer_pack_has_another_price_and_another_wait() -> void:
	await alliance.change_identity("", "NEW")
	var tags := {"minLength": 2, "maxLength": 4, "changeCooldownSeconds": 90}
	var newer := ChangedPack.new(pack_folder(), {"base.json": {"allianceTag": tags}})
	server.update_pack(newer)
	client._pack.replace_with(Pack.new(newer))

	assert_eq([alliance.identity_cost().resources, alliance.identity_cost().items], [{}, {}])
	assert_eq(_seconds_to_wait(), 90)
	clock.advance(WAIT_SECONDS)
	assert_eq((await alliance.change_identity("", "TWO")).reason, "IDENTITY_COOLDOWN")
	clock.advance(30)
	assert_true((await alliance.change_identity("", "TWO")).ok)
	assert_eq(client.items_of("seal"), 3)


## The name that stays has a word that the pack bans now, and then so has the tag.
func test_what_stays_can_be_banned_by_a_newer_pack() -> void:
	var profile := {"avatars": [{"id": "first", "default": true}]}
	profile["bannedNamePatterns"] = ["^the hall$", "^new$"]
	server.update_pack(ChangedPack.new(pack_folder(), {"profile.json": profile}))
	assert_true((await alliance.change_identity("", "NOW")).ok)
	clock.advance(WAIT_SECONDS)
	profile["bannedNamePatterns"] = ["^now$"]
	server.update_pack(ChangedPack.new(pack_folder(), {"profile.json": profile}))
	assert_true((await alliance.change_identity("New Hall")).ok)

	clock.advance(WAIT_SECONDS)
	assert_eq((await alliance.change_identity("", "now")).reason, "TAG_NOT_ALLOWED")


## The engine doesn't remember such a change.
func test_a_change_from_before_there_were_tags_starts_no_wait() -> void:
	var plain := ChangedPack.new(pack_folder(), {"base.json": {}})
	var with_tags := ChangedPack.new(pack_folder())
	server.update_pack(plain)
	client._pack.replace_with(Pack.new(plain))
	assert_true((await alliance.change_identity("New Hall")).ok)
	server.update_pack(with_tags)
	client._pack.replace_with(Pack.new(with_tags))

	assert_eq(alliance.missing_for_identity("The Hall"), [])
	assert_true((await alliance.change_identity("The Hall")).ok)


func test_another_alliance_has_no_wait() -> void:
	await alliance.change_identity("", "NEW")
	await alliance.leave()
	clock.advance(20)
	# It looks the same, and is a new one.
	assert_true((await alliance.found("The Hall", "NEW")).ok)

	assert_eq(alliance.missing_for_identity("", "TWO"), [])
	assert_true((await alliance.change_identity("", "TWO")).ok)


## The client hears of neither the end of the first one nor the time between them.
func test_a_new_alliance_that_looks_the_same_has_no_wait() -> void:
	await alliance.change_identity("", "NEW")
	server.set_alliance(own_id, "")
	server.add_alliance(own_id, "The Hall", "NEW")
	_hear_now()

	assert_eq(alliance.missing_for_identity("", "TWO"), [])


func test_leaving_forgets_the_wait() -> void:
	var hall := alliance.mine().id
	server.set_alliance(ada, hall)
	await alliance.change_identity("", "NEW")
	await alliance.leave()
	server.set_alliance(own_id, hall)
	server.set_alliance_rank(own_id, "elder")
	_hear_now()

	assert_eq(alliance.mine().id, hall)
	assert_eq(alliance.missing_for_identity("", "TWO"), [])


## One from before the pack had tags.
func test_counts_down_without_a_tag() -> void:
	server._alliances.find_of(own_id).tag = ""
	_look_later()
	assert_eq(alliance.mine().tag, "")
	assert_true((await alliance.change_identity("New Hall")).ok)
	assert_eq(_seconds_to_wait(), WAIT_SECONDS)
	_look_later()
	assert_eq(_seconds_to_wait(), WAIT_SECONDS - 31)

	clock.advance(WAIT_SECONDS)
	assert_true((await alliance.change_identity("", "NEW")).ok)
	assert_eq(alliance.mine().tag, "NEW")
	client.reports.all()
	clock.advance(0)
	var told := client.reports.all()[0].payload
	assert_eq([told.oldTag, told.newTag, told.byBaseId], [null, "NEW", own_id])


## The player is put into another alliance while the order is on its way back.
func test_a_wait_is_not_left_to_the_next_alliance() -> void:
	var other := server.add_alliance(ada, "Other", "OTH")
	line.seconds_back = 1
	_start(alliance.change_identity.bind("", "NEW"))
	clock.advance(0.5)
	server.set_alliance(own_id, other)
	clock.advance(10)

	assert_true(results[0].ok)
	assert_eq(alliance.mine().name, "Other")
	assert_eq(reasons(alliance.missing_for_identity("", "TWO")), ["NOT_PERMITTED"])
	server.set_alliance_rank(own_id, "elder")
	_look_later()
	assert_eq(alliance.missing_for_identity("", "TWO"), [])


func test_a_wait_is_not_left_to_the_next_player() -> void:
	await alliance.change_identity("", "NEW")
	client.sign_out()
	assert_eq(reasons(alliance.missing_for_identity("", "TWO")), [FourXResult.NOT_SIGNED_IN])
	assert_eq((await alliance.change_identity("", "TWO")).reason, FourXResult.NOT_SIGNED_IN)
	await client.sign_in()
	server.add_alliance(sessions.find_session("line").base_id, "Other", "OTH")
	_look_later()

	assert_eq(reasons(alliance.missing_for_identity("", "TWO")), ["INSUFFICIENT_ITEMS"])


func test_a_rank_lets_a_member_change_it() -> void:
	var other := server.add_alliance(ada, "Other", "OTH")
	server.set_alliance(own_id, other)
	_look_later()
	assert_false(alliance.can("editIdentity"))
	assert_eq(reasons(alliance.missing_for_identity("New")), ["NOT_PERMITTED"])
	assert_eq(reasons(alliance.missing_for_identity("")), ["NOT_PERMITTED"])
	assert_eq((await alliance.change_identity("New")).reason, "NOT_PERMITTED")

	server.set_alliance_rank(own_id, "elder")
	_look_later()
	assert_true(alliance.can("editIdentity"))
	assert_eq(alliance.missing_for_identity("New"), [])
	assert_true((await alliance.change_identity("New")).ok)


func test_needs_an_alliance() -> void:
	await alliance.leave()
	assert_eq(reasons(alliance.missing_for_identity("New", "NEW")), ["NOT_IN_ALLIANCE"])
	assert_eq((await alliance.change_identity("New", "NEW")).reason, "NOT_IN_ALLIANCE")


## The map is good for ten seconds, but the alliance knows better.
func test_the_map_is_old_when_another_member_changed_the_tag() -> void:
	var home := client.map.home()
	alliance.mine()
	clock.advance(SECONDS_UNTIL_OLD - 1)
	client.map.bases_in(home)
	clock.advance(0)
	_let_ada_change("", "NEW")
	clock.advance(1)
	alliance.mine()
	clock.advance(0)
	client.map.bases_in(home)
	clock.advance(1)

	assert_eq(alliance.mine().tag, "NEW")
	assert_eq(client.map.bases_in(home)[0].alliance_tag, "NEW")


func test_passes_on_any_refusal() -> void:
	server.refuse_next_order("A_CODE_FROM_A_NEWER_ENGINE")
	assert_eq((await alliance.change_identity("New")).reason, "A_CODE_FROM_A_NEWER_ENGINE")


## What another member does, whom nobody plays here.
func _let_ada_change(new_name: String, tag: String) -> void:
	var hall := server._alliances.find_of(own_id)
	var new: Dictionary[String, String] = {}
	if new_name:
		new["name"] = new_name
	if tag:
		new["tag"] = tag
	server._alliances.set_identity(hall, new, server._now_ms())


func _seconds_to_wait() -> int:
	for entry: FourXMissing in alliance.missing_for_identity("", "TWO"):
		if entry.reason == "IDENTITY_COOLDOWN":
			return entry.needed
	return 0


func _hear_now() -> void:
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	alliance.mine()
	clock.advance(0)


func _look_later() -> void:
	clock.advance(SECONDS_UNTIL_OLD)
	alliance.mine()
	clock.advance(1)


func _bodies() -> Array:
	return line.sent_to("/identity").map(
		func(request: RequestScript) -> Dictionary: return request.body
	)


## Doesn't wait, so that the test can go on.
func _start(order: Callable) -> void:
	@warning_ignore("missing_await")
	_keep_result(order)


func _keep_result(order: Callable) -> void:
	results.append(await order.call())
