extends RefCounted
## An offer of the content pack's store. Only the fake server goes by it: a client shows what the
## server says about its offers.

const JsonRecord := preload("../shared/json_record.gd")
const OfferDefinition := preload("offer_definition.gd")
const PackSource := preload("pack_source.gd")
const Requirement := preload("requirement.gd")

const NEVER_MS := 9_223_372_036_854_775_807
const NO_LIMIT := 0
## Not the engine's word, which leaves it out.
const FOR_GOOD := ""

var id: String
## The resource or item it costs.
var currency: String
var price: int
var reward: FourXReward

## Most times a base may buy it, or `NO_LIMIT`.
var limit: int
## When the limit starts over: `daily`, `weekly`, `monthly` or `FOR_GOOD`.
var limit_resets: String

var requires: Array[Requirement]
var vip_level: int

## It is on sale from `begins_ms` on, and not any more at `ends_ms`.
var begins_ms: int
var ends_ms: int
## Nobody can buy it any more, whatever these say.
var is_retired: bool


func _init(entry: JsonRecord) -> void:
	id = entry.text("id")
	currency = entry.text("currency")
	price = entry.whole_number("price")
	reward = FourXReward.of(entry.record("reward"))
	limit = entry.whole_number("limit", NO_LIMIT)
	limit_resets = entry.text("limitResets", FOR_GOOD)

	var asked := entry.record("requires", {})
	requires = Requirement.all_of(asked.records("levels", []))
	vip_level = asked.whole_number("vipLevel", 0)

	begins_ms = entry.pack_moment_ms("availableFrom", 0)
	ends_ms = entry.pack_moment_ms("availableUntil", NEVER_MS)
	is_retired = entry.flag("retired", false)


## Every offer of a pack, in its order. A pack without a store has none.
static func all_in(source: PackSource, problems: Array[String]) -> Array[OfferDefinition]:
	var kinds := {"store": source.read_kind("store", problems)}
	var offers: Array[OfferDefinition] = []
	for entry: JsonRecord in JsonRecord.of(kinds, "", problems).records("store", []):
		offers.append(OfferDefinition.new(entry))
	return offers
