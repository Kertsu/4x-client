extends "../support/client_test.gd"
## Other players in alliances on the fake server, where the scenarios can't get.

const FakeAlliances := preload("res://addons/4x_client/fake/fake_alliances.gd")
const FakeProfiles := preload("res://addons/4x_client/fake/fake_profiles.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")
const PackInMemory := preload("../support/pack_in_memory.gd")

const NOW_MS := 1_800_000_000_000

var alliances: FakeAlliances
var profiles: FakeProfiles


func test_the_one_who_has_been_in_longest_leads_next() -> void:
	_play_with({})
	var alliance := alliances.found("a", "The Hall", "", NOW_MS)
	alliances.join(alliance, "b", NOW_MS + 1)
	alliances.join(alliance, "c", NOW_MS + 2)
	alliances.leave("b", NOW_MS + 3)
	assert_eq(alliance.leader_id, "a")
	alliances.join(alliance, "b", NOW_MS + 4)
	alliances.leave("a", NOW_MS + 5)

	assert_eq(alliance.leader_id, "c")
	assert_eq(alliance.joined_ms.keys(), ["c", "b"])


func test_the_last_one_out_ends_it() -> void:
	_play_with({"allianceTag": {"minLength": 1, "maxLength": 4}})
	var alliance := alliances.found("a", "The Hall", "HALL", NOW_MS)
	alliances.join(alliance, "b", NOW_MS)
	alliances.leave("a", NOW_MS)
	assert_eq(alliances.problem_with("the hall", "X"), "NAME_TAKEN")
	assert_eq(alliances.problem_with("Other", "hall"), "TAG_TAKEN")
	alliances.leave("b", NOW_MS)

	assert_eq(alliances.problem_with("the hall", "hall"), "")
	assert_null(alliances.find(alliance.id))


## Its own wait counts from the last time, and nobody else has it.
func test_everybody_waits_for_themselves() -> void:
	_play_with({"allianceCooldownSeconds": 10})
	alliances.found("a", "The Hall", "", NOW_MS)
	alliances.leave("a", NOW_MS)
	assert_eq(alliances.problem("a", "Other", "", NOW_MS + 9_999), "ALLIANCE_COOLDOWN")
	assert_eq(alliances.problem("b", "Other", "", NOW_MS), "")
	assert_eq(alliances.problem("a", "Other", "", NOW_MS + 10_000), "")


## The pattern would find something in a tag that isn't there.
func test_no_tag_is_never_banned_or_taken() -> void:
	_play_with({}, ["^$"])
	alliances.found("a", "The Hall", "", NOW_MS)

	assert_eq(alliances.problem_with("Other", ""), "")


func test_the_tag_of_the_alliance_wins_over_one_set_by_hand() -> void:
	_play_with({"allianceTag": {"minLength": 1, "maxLength": 4}})
	profiles.dress("a", "default", "", "", "HAND")
	assert_eq(_tag_of("a"), "HAND")
	alliances.found("a", "The Hall", "HALL", NOW_MS)
	assert_eq(_tag_of("a"), "HALL")
	profiles.dress("a", "default", "", "", "HAND")
	assert_eq(_tag_of("a"), "HALL")

	alliances.leave("a", NOW_MS)
	assert_eq(_tag_of("a"), "")
	profiles.dress("a", "default", "", "", "HAND")
	assert_eq(_tag_of("a"), "HAND")


func test_an_alliance_without_a_tag_shows_none() -> void:
	_play_with({})
	profiles.dress("a", "default", "", "", "HAND")
	alliances.found("a", "The Hall", "", NOW_MS)

	assert_eq(_tag_of("a"), "")


func test_puts_players_into_an_alliance_and_out_again() -> void:
	var ada := server.add_player("Ada")
	var hall := server.add_alliance(ada, "The Hall", "HALL", "Come in")
	await client.sign_in()
	var own := sessions.find_session("line").base_id
	server.set_alliance(own, hall)
	client.alliance.is_known()
	clock.advance(0)

	var mine := client.alliance.mine()
	assert_eq([mine.id, mine.description, mine.leader_id], [hall, "Come in", ada])
	assert_eq([mine.members[0].name, mine.members[1].base_id], ["Ada", own])
	assert_true(client.alliance.is_ally(ada))

	server.set_alliance(ada, "")
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	client.alliance.is_known()
	clock.advance(0)
	assert_eq(client.alliance.mine().leader_id, own)
	assert_false(client.alliance.is_ally(ada))


func test_whoever_is_put_into_another_one_leaves_theirs() -> void:
	_play_on_a_big_map()
	var ada := server.add_player("Ada")
	var bob := server.add_player("Bob")
	var hall := server.add_alliance(ada, "The Hall")
	var other := server.add_alliance(bob, "Other")
	server.set_alliance(ada, other)
	assert_null(server._alliances.find(hall), "nobody is left in it")
	assert_eq(server._alliances.find(other).joined_ms.keys(), [bob, ada])

	var third := server.add_alliance(bob, "Third")
	assert_eq(server._alliances.find(other).leader_id, ada)
	assert_eq(server._alliances.find_of(bob).id, third)


func test_says_what_it_can_not_do() -> void:
	_play_on_a_big_map({"allianceSize": 1})
	var ada := server.add_player("Ada")
	var bob := server.add_player("Bob")
	var hall := server.add_alliance(ada, "The Hall")
	assert_eq(server.add_alliance(bob, "the hall"), "")
	assert_push_error("The fake server refuses the alliance the hall: NAME_TAKEN.")
	assert_eq(server.add_alliance("nobody", "Other"), "")
	assert_push_error("The fake server has no base nobody.")
	server.set_alliance("somebody", hall)
	assert_push_error("The fake server has no base somebody.")
	server.set_alliance(bob, "nowhere")
	assert_push_error("The fake server has no alliance nowhere.")
	server.set_alliance(bob, hall)
	assert_push_error("The alliance The Hall is full.")

	assert_null(server._alliances.find_of(bob))


func test_gives_members_a_rank_by_hand() -> void:
	server = FourXFakeServer.new(FourXPackFolder.new("res://tests/content_with_ranks"), clock)
	var ids: Array[String] = []
	for each: String in ["Ada", "Bob", "Cleo"]:
		ids.append(server.add_player(each))
	var hall := server.add_alliance(ids[0], "The Hall", "HALL")
	server.set_alliance(ids[1], hall)
	var hierarchy := server._alliances.find(hall).hierarchy
	assert_eq([hierarchy.rank_ids[ids[0]], hierarchy.rank_ids[ids[1]]], ["", "novice"])
	server.set_alliance(ids[2], hall)
	assert_push_error("The lowest rank of the alliance The Hall is full.")

	server.set_alliance_rank(ids[1], "elder", "quartermaster")
	assert_eq([hierarchy.rank_ids[ids[1]], hierarchy.title_ids[ids[1]]], ["elder", "quartermaster"])
	server.set_alliance_rank(ids[1], "novice", "quartermaster")
	assert_push_error("the rank novice: RANK_TOO_LOW.")
	server.set_alliance_rank(ids[1], "fool")
	assert_push_error("the rank fool: UNKNOWN_RANK.")
	assert_eq([hierarchy.rank_ids[ids[1]], hierarchy.title_ids[ids[1]]], ["elder", "quartermaster"])
	server.set_alliance_rank(ids[1], "elder")
	assert_eq(hierarchy.title_ids[ids[1]], "")

	server.set_alliance_rank(ids[1], "")
	assert_eq(hierarchy.rank_ids[ids[1]], "", "like somebody from before the pack had ranks")
	server.set_alliance_rank(ids[1], "elder")

	for rank_id: String in ["elder", ""]:
		server.set_alliance_rank(ids[0], rank_id)
		assert_push_error("the rank %s: UNKNOWN_MEMBER." % rank_id)
	server.set_alliance_rank(ids[2], "elder")
	assert_push_error("the rank elder: NOT_IN_ALLIANCE.")
	server.set_alliance(ids[2], hall)
	server.set_alliance(ids[0], "")
	assert_eq(server._alliances.find(hall).leader_id, ids[1])
	assert_eq(hierarchy.rank_ids, {ids[1]: "", ids[2]: "novice"})


func test_whoever_finds_no_room_stays_where_they_are() -> void:
	server = FourXFakeServer.new(FourXPackFolder.new("res://tests/content_with_ranks"), clock)
	var ids: Array[String] = []
	for each: String in ["Ada", "Bob", "Cleo"]:
		ids.append(server.add_player(each))
	var hall := server.add_alliance(ids[0], "The Hall", "HALL")
	var other := server.add_alliance(ids[2], "Other", "OTH")
	server.set_alliance(ids[1], hall)
	server.set_alliance(ids[2], hall)

	assert_push_error("The lowest rank of the alliance The Hall is full.")
	assert_eq(server._alliances.find_of(ids[2]).id, other)


func test_gives_a_title_in_a_pack_without_ranks() -> void:
	_play_on_a_big_map({"allianceTitles": [{"id": "herald", "seats": 1}]})
	var bob := server.add_player("Bob")
	var hall := server.add_alliance(server.add_player("Ada"), "The Hall")
	server.set_alliance(bob, hall)
	var hierarchy := server._alliances.find(hall).hierarchy
	server.set_alliance_rank(bob, "", "herald")
	assert_eq([hierarchy.rank_ids[bob], hierarchy.title_ids[bob]], ["", "herald"])
	server.set_alliance_rank(bob, "")
	assert_eq(hierarchy.title_ids[bob], "")


func test_a_request_goes_with_joining_and_with_the_alliance() -> void:
	_play_with({})
	var hall := alliances.found("a", "The Hall", "", NOW_MS)
	var other := alliances.found("b", "Other", "", NOW_MS)
	alliances.ask("c", hall.id, NOW_MS)
	alliances.join(other, "c", NOW_MS)
	assert_eq(alliances.requests_to_view(hall), {"requests": []})

	alliances.leave("c", NOW_MS)
	alliances.ask("c", hall.id, NOW_MS)
	alliances.leave("a", NOW_MS)
	assert_eq(alliances.to_view("c"), {"alliance": null, "request": null})


func test_ending_an_alliance_takes_everybody_out() -> void:
	_play_with({"allianceCooldownSeconds": 10})
	var hall := alliances.found("a", "The Hall", "", NOW_MS)
	alliances.join(hall, "b", NOW_MS)
	alliances.ask("c", hall.id, NOW_MS)
	alliances.end(hall, NOW_MS + 1)

	for base_id: String in ["a", "b"]:
		assert_eq(alliances.problem(base_id, "The Hall", "", NOW_MS + 10_000), "ALLIANCE_COOLDOWN")
		assert_eq(alliances.problem(base_id, "The Hall", "", NOW_MS + 10_001), "")
	assert_eq(alliances.to_view("c"), {"alliance": null, "request": null})
	assert_null(alliances.find(hall.id))


## The engine keeps ids as ids and not as texts, but it looks for a member by the text.
func test_capital_letters_make_no_difference_in_an_id() -> void:
	var ada := server.add_player("Ada")
	await client.sign_in()
	await client.alliance.found("The Hall", "HALL")
	var hall := client.alliance.mine().id
	assert_true((await client.alliance.look_up(hall.to_upper())).ok)
	server._alliances.ask(ada, hall.to_upper(), 0)
	assert_true((await client.alliance.approve(ada.to_upper())).ok)

	assert_eq([client.alliance.mine().id, client.alliance.is_ally(ada)], [hall, true])
	assert_eq((await client.alliance.kick(ada.to_upper())).reason, "UNKNOWN_MEMBER")
	assert_true((await client.alliance.kick(ada)).ok)


func test_lists_requests_of_one_moment_by_their_id() -> void:
	_play_with({})
	var hall := alliances.found("a", "The Hall", "", NOW_MS)
	alliances.ask("c", hall.id, NOW_MS)
	alliances.ask("b", hall.id, NOW_MS)
	var entries: Array = alliances.requests_to_view(hall)["requests"]

	assert_eq(entries.map(func(entry: Dictionary) -> String: return entry["baseId"]), ["b", "c"])


func test_lets_somebody_ask() -> void:
	var ada := server.add_player("Ada")
	await client.sign_in()
	await client.alliance.found("The Hall", "HALL")
	client.alliance.requests()
	clock.advance(0)
	line.has_doorbell = true
	server.add_join_request(ada, client.alliance.mine().id)
	client.alliance.requests()
	clock.advance(0)
	assert_eq(client.alliance.requests().size(), 1, "it hears at once")

	server.add_join_request("nobody", client.alliance.mine().id)
	assert_push_error("The fake server has no base nobody.")
	server.add_join_request(ada, "nowhere")
	assert_push_error("The fake server has no alliance nowhere.")
	server.set_alliance(ada, client.alliance.mine().id)
	server.add_join_request(ada, client.alliance.mine().id)
	assert_push_error("The base %s is in an alliance." % ada)


func _play_with(settings: Dictionary, banned: Array[String] = []) -> void:
	var pack := Pack.new(_pack_with(settings, banned))
	assert_eq(pack.problems, [])
	profiles = FakeProfiles.new(pack)
	alliances = FakeAlliances.new(pack, profiles)
	for base_id: String in ["a", "b", "c"]:
		profiles.add(base_id)


func _play_on_a_big_map(settings: Dictionary = {}) -> void:
	server = FourXFakeServer.new(_pack_with(settings, []), clock)


func _pack_with(settings: Dictionary, banned: Array[String]) -> PackInMemory:
	var profile := {"bannedNamePatterns": banned}
	return PackInMemory.new(
		{"resources": [], "buildings": [], "base": settings, "profile": profile}
	)


## Empty for the engine's null.
func _tag_of(base_id: String) -> String:
	var view := profiles.to_view(base_id)
	return "" if view["allianceTag"] == null else str(view["allianceTag"])
