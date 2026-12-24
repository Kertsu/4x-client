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
## What a new name or tag costs, for both together too. Free in a pack without tags.
var identity_cost: Dictionary[String, float] = {}
var identity_item_cost: Dictionary[String, int] = {}
## From one such change to the next, for the whole alliance.
var identity_wait_seconds := 0
var most_members: int
## From leaving one alliance to the next.
var wait_seconds: int
## By id, the lowest first. Empty for a pack without ranks.
var ranks: Dictionary[String, FourXAllianceRank] = {}
## By id, in the pack's own order.
var titles: Dictionary[String, FourXAllianceTitle] = {}
## How many members can help with one upgrade, and how much sooner it ends with each of them, before
## what the one who builds has for it. Both are 0 for a pack without this kind of help.
var most_helps: int
var seconds_per_help: int
## How long the player can claim what one of these has paid.
var reward_life_seconds: int


func _init(settings: JsonRecord) -> void:
	if settings.has("allianceTag"):
		var tag := settings.record("allianceTag")
		shortest_tag = tag.whole_number("minLength")
		longest_tag = tag.whole_number("maxLength")
		var cost := tag.record("changeCost", {})
		identity_cost = cost.numbers("resources", {})
		identity_item_cost = cost.whole_numbers("items", {})
		identity_wait_seconds = tag.whole_number("changeCooldownSeconds", 0)
	else:
		shortest_tag = NO_TAGS
		longest_tag = NO_TAGS
	most_members = settings.whole_number("allianceSize", NO_LIMIT)
	wait_seconds = settings.whole_number("allianceCooldownSeconds", 0)
	var help := settings.record("allianceBuildHelp", {})
	most_helps = help.whole_number("maxHelpers", 0)
	seconds_per_help = help.whole_number("secondsPerHelp", 0)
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
