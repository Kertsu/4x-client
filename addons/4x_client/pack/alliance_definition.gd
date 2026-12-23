extends RefCounted
## What the content pack says about alliances. It is part of the settings of every base.

const JsonRecord := preload("../shared/json_record.gd")

## The longest tag of a pack without tags.
const NO_TAGS := 0
## Where the pack doesn't say how many members an alliance may have.
const NO_LIMIT := 0

## In letters and digits. A pack with tags wants one for every alliance.
var shortest_tag: int
var longest_tag: int
var most_members: int
## From leaving one alliance to the next.
var wait_seconds: int
## By id, the lowest first. Empty for a pack without ranks.
var ranks: Dictionary[String, FourXAllianceRank] = {}
## By id, in the pack's own order.
var titles: Dictionary[String, FourXAllianceTitle] = {}
## How long the player can claim what one of these has paid.
var reward_life_seconds: int


func _init(settings: JsonRecord) -> void:
	if settings.has("allianceTag"):
		var tag := settings.record("allianceTag")
		shortest_tag = tag.whole_number("minLength")
		longest_tag = tag.whole_number("maxLength")
	else:
		shortest_tag = NO_TAGS
		longest_tag = NO_TAGS
	most_members = settings.whole_number("allianceSize", NO_LIMIT)
	wait_seconds = settings.whole_number("allianceCooldownSeconds", 0)
	reward_life_seconds = settings.whole_number("allianceRewardExpirySeconds", 0)
	for entry: JsonRecord in settings.records("allianceRanks", []):
		var rank := FourXAllianceRank.new(entry)
		ranks[rank.id] = rank
	for entry: JsonRecord in settings.records("allianceTitles", []):
		var title := FourXAllianceTitle.new(entry)
		titles[title.id] = title


## The one that new members get. Empty for a pack without ranks.
func lowest_rank_id() -> String:
	return "" if ranks.is_empty() else ranks.keys()[0]
