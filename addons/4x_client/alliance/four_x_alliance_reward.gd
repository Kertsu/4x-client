class_name FourXAllianceReward
extends RefCounted
## One payout of a rank or a title that the player had for a whole interval, as it was when the
## server last told. It waits until somebody claims it or its time is over. It doesn't change: ask
## [method FourXAlliances.rewards] again for what waits now.

const AllianceReward := preload("four_x_alliance_reward.gd")
const JsonRecord := preload("../shared/json_record.gd")

## The rank that paid it, by its id in the content pack. Empty when it was a title.
var rank_id := ""
## The title that paid it, by its id in the content pack. Empty when it was a rank.
var title_id := ""
## What the server promises. A full store takes less.
var reward := FourXReward.new()
## When it was earned, by the server's clock in Unix milliseconds.
var earned_ms: int
## The moment it is gone, by the same clock. [method FourXAlliances.time_to_claim] says how long
## still.
var expires_ms: int


static func of(entry: JsonRecord) -> AllianceReward:
	var payout := AllianceReward.new()
	match entry.text("kind"):
		"rank":
			payout.rank_id = entry.text("roleId")
		"title":
			payout.title_id = entry.text("roleId")
	payout.reward = FourXReward.of(entry)
	payout.earned_ms = entry.moment_ms("earnedAt")
	payout.expires_ms = entry.moment_ms("expiresAt")
	return payout


## Another one that says the same, for somebody who may change it.
func copy() -> AllianceReward:
	var other := AllianceReward.new()
	other.rank_id = rank_id
	other.title_id = title_id
	other.reward = reward.copy()
	other.earned_ms = earned_ms
	other.expires_ms = expires_ms
	return other
