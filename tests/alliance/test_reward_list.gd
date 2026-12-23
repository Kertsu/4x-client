extends GutTest

const IsoTime := preload("res://addons/4x_client/shared/iso_time.gd")
const JsonRecord := preload("res://addons/4x_client/shared/json_record.gd")
const RewardList := preload("res://addons/4x_client/alliance/reward_list.gd")

const NOW_MS := 1_800_000_000_000


func test_reads_what_a_rank_and_a_title_paid() -> void:
	var list := _list([_payout("rank", "officer", 5000), _payout("title", "herald", 6000)])
	var by_rank := list.rewards[0]
	assert_eq([by_rank.rank_id, by_rank.title_id], ["officer", ""])
	assert_eq([by_rank.earned_ms, by_rank.expires_ms], [NOW_MS - 1000, NOW_MS + 5000])
	assert_eq([by_rank.reward.resources, by_rank.reward.items], [{"food": 10}, {"permit": 1}])
	var by_title := list.rewards[1]
	assert_eq([by_title.rank_id, by_title.title_id], ["", "herald"])


func test_what_runs_out_is_gone_at_its_moment() -> void:
	var list := _list([_payout("rank", "officer", 5000), _payout("title", "herald", 6000)])
	assert_eq(list.rewards_at(NOW_MS + 4999).size(), 2)
	assert_eq(list.rewards_at(NOW_MS + 5000), [list.rewards[1]])
	assert_eq(list.rewards_at(NOW_MS + 6000), [])


func test_is_old_after_half_a_minute() -> void:
	assert_eq(_list([]).old_from_ms, NOW_MS + 30_000)
	assert_eq(_list([_payout("rank", "officer", 5000)]).old_from_ms, NOW_MS + 30_000)


## Then one that didn't fit on the page takes its place.
func test_is_old_sooner_when_there_are_more() -> void:
	assert_eq(_list([_payout("rank", "officer", 5000)], "more").old_from_ms, NOW_MS + 5000)
	assert_eq(_list([_payout("rank", "officer", 50_000)], "more").old_from_ms, NOW_MS + 30_000)


func _list(rewards: Array, next: Variant = null) -> RewardList:
	var problems: Array[String] = []
	var answer := JsonRecord.of({"rewards": rewards, "next": next}, "", problems)
	var list := RewardList.of(answer, NOW_MS)
	assert_eq(problems, [])
	return list


func _payout(kind: String, role_id: String, left_ms: int) -> Dictionary:
	return {
		"stintId": "any",
		"interval": 1,
		"kind": kind,
		"roleId": role_id,
		"earnedAt": IsoTime.from_unix_ms(NOW_MS - 1000),
		"expiresAt": IsoTime.from_unix_ms(NOW_MS + left_ms),
		"resources": {"food": 10},
		"items": {"permit": 1},
	}
