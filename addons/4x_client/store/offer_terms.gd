extends RefCounted
## What the server said about one offer. It never changes, so what depends on time is worked out for
## the moment you ask about, on the server's clock.

const GamePeriod := preload("../time/game_period.gd")
const JsonRecord := preload("../shared/json_record.gd")
const Requirement := preload("../pack/requirement.gd")

const NEVER_MS := 9_223_372_036_854_775_807

var id: String
## The resource or item it costs.
var currency: String
var price: int
var reward: FourXReward

var limit: int
## How many were bought before `resets_ms`.
var purchased: int
var reset: String
var resets_ms: int

var requires: Array[Requirement]
## 0 when it asks for none.
var vip_level: int
## Whether something it requires was missing.
var was_locked: bool

var begins_ms: int
var ends_ms: int


func _init(entry: JsonRecord) -> void:
	id = entry.text("id")
	currency = entry.text("currency")
	price = entry.whole_number("price")
	reward = FourXReward.of(entry.record("reward"))

	limit = entry.whole_number("limit") if entry.has("limit") else FourXOffer.UNLIMITED
	purchased = entry.whole_number("purchased")
	reset = entry.text("limitResets", FourXOffer.NEVER)
	resets_ms = entry.moment_ms("limitResetsAt") if entry.has("limitResetsAt") else NEVER_MS

	var asked := entry.record("requires", {})
	requires = Requirement.all_of(asked.records("levels", []))
	vip_level = asked.whole_number("vipLevel", 0)
	was_locked = entry.flag("locked")

	begins_ms = entry.moment_ms("availableFrom") if entry.has("availableFrom") else 0
	ends_ms = entry.moment_ms("availableUntil") if entry.has("availableUntil") else NEVER_MS


## The count starts over by itself.
func purchased_at(now_ms: int) -> int:
	return purchased if now_ms < resets_ms else 0


func resets_ms_at(now_ms: int) -> int:
	return resets_ms if now_ms < resets_ms else GamePeriod.next_end_ms(reset, resets_ms, now_ms)
