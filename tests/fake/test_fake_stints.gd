extends GutTest
## What ranks and titles pay on the fake server, where the scenarios can't get.

const FakeAlliances := preload("res://addons/4x_client/fake/fake_alliances.gd")
const FakeProfiles := preload("res://addons/4x_client/fake/fake_profiles.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")
const PackInMemory := preload("../support/pack_in_memory.gd")

const NOW_MS := 1_800_000_000_000
const INTERVAL_MS := 10_000

var alliances: FakeAlliances


## Even the lowest rank pays here.
func before_each() -> void:
	var pay := {"intervalSeconds": 10, "resources": {"food": 1}}
	var settings := {
		"allianceRanks": [{"id": "novice", "reward": pay}, {"id": "elder"}],
		"allianceTitles":
		[{"id": "herald", "seats": 1, "reward": pay}, {"id": "novice", "seats": 1}],
		"allianceRewardExpirySeconds": 10_000,
	}
	var pack := Pack.new(PackInMemory.new({"base": settings, "resources": [{"id": "food"}]}))
	var profiles := FakeProfiles.new(pack)
	for base_id: String in ["ada", "bob", "cleo", "dan"]:
		profiles.add(base_id)
	alliances = FakeAlliances.new(pack, profiles)
	alliances.join(alliances.found("ada", "The Hall", "", NOW_MS), "bob", NOW_MS)


func test_a_new_member_is_paid_from_the_start() -> void:
	assert_eq(_paid(NOW_MS + INTERVAL_MS - 1).size(), 0)
	assert_eq(_paid(NOW_MS + INTERVAL_MS).size(), 1)
	assert_eq(_paid(NOW_MS + INTERVAL_MS, "ada"), [], "she leads")


func test_a_change_in_one_alliance_leaves_the_others_alone() -> void:
	var other := alliances.found("cleo", "Other", "", NOW_MS)
	alliances.join(other, "dan", NOW_MS + 1)
	alliances.leave("dan", NOW_MS + 2)

	assert_eq(_paid(NOW_MS + INTERVAL_MS).size(), 1)


## A pack may have a rank and a title with the same id.
func test_a_title_is_told_from_a_rank_of_the_same_name() -> void:
	alliances.set_title("bob", "novice", NOW_MS)
	alliances.set_rank("bob", "elder", NOW_MS + 1)
	alliances.set_rank("bob", "novice", NOW_MS + 2)

	assert_eq(_paid(NOW_MS + INTERVAL_MS).size(), 0)
	assert_eq(_paid(NOW_MS + INTERVAL_MS + 2).size(), 1)


## The engine sorts them by an id that nobody sees.
func test_payouts_of_one_moment_are_sorted_by_their_seat() -> void:
	alliances.set_title("bob", "herald", NOW_MS)
	for pair: Array[String] in [["a", "b"], ["b", "a"]] as Array[Array]:
		for index: int in 2:
			alliances._stints._stints[index].id = pair[index]
		assert_eq(
			_paid(NOW_MS + 2 * INTERVAL_MS).map(
				func(payout: Dictionary) -> String: return payout.stintId
			),
			["a", "b", "a", "b"]
		)


func test_only_what_does_not_fit_makes_another_page() -> void:
	assert_eq(_paid(NOW_MS + 50 * INTERVAL_MS).size(), 50)
	assert_eq([alliances.rewards_to_view("bob", NOW_MS + 50 * INTERVAL_MS).next], [null])
	var now_ms := NOW_MS + 51 * INTERVAL_MS
	assert_eq(_paid(now_ms).size(), 50)
	var last: Dictionary = _paid(now_ms)[-1]
	var next: String = alliances.rewards_to_view("bob", now_ms).next
	assert_eq(next, "%s/%s" % [last.earnedAt, last.stintId])


func _paid(now_ms: int, base_id: String = "bob") -> Array:
	return alliances.rewards_to_view(base_id, now_ms).rewards
