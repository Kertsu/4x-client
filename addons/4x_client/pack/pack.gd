extends RefCounted
## The game's content, as far as the client uses it.
##
## The engine checks a pack in full when it starts, so this only makes sure that everything it
## needs can be read. Fields and kinds it doesn't know are skipped, so a newer pack still loads.

const BuildingDefinition := preload("building_definition.gd")
const JsonRecord := preload("../shared/json_record.gd")
const PackSource := preload("pack_source.gd")
const ResearchDefinition := preload("research_definition.gd")
const ResourceDefinition := preload("resource_definition.gd")
const RewardLadder := preload("reward_ladder.gd")
const UnitDefinition := preload("unit_definition.gd")

const DEFAULT_QUEUES := 1
const DEFAULT_DAY_START := 0

## Why the pack can't be used. Empty for a good one.
var problems: Array[String] = []

## By id, in the pack's own order.
var resources: Dictionary[String, ResourceDefinition] = {}
var buildings: Dictionary[String, BuildingDefinition] = {}
var units: Dictionary[String, UnitDefinition] = {}
var items: Dictionary[String, FourXItem] = {}
var research: Dictionary[String, ResearchDefinition] = {}

## Jobs that may run at once before any building or research adds to it.
var build_queues: int
var training_queues: int
var research_queues: int

## The hour in UTC at which a new day starts for everybody.
var day_starts_at_hour: int
## Null for a pack without daily rewards.
var daily_rewards: RewardLadder


func _init(source: PackSource) -> void:
	for entry: JsonRecord in _read_entries(source, "resources", null):
		var resource := ResourceDefinition.new(entry)
		resources[resource.id] = resource
	for entry: JsonRecord in _read_entries(source, "buildings", null):
		var building := BuildingDefinition.new(entry)
		buildings[building.id] = building
	for entry: JsonRecord in _read_entries(source, "units", []):
		var unit := UnitDefinition.new(entry)
		units[unit.id] = unit
	for entry: JsonRecord in _read_entries(source, "items", []):
		var item := FourXItem.new(entry)
		items[item.id] = item
	for entry: JsonRecord in _read_entries(source, "research", []):
		var definition := ResearchDefinition.new(entry)
		research[definition.id] = definition

	var grants := _read_settings(source, "base").record("grants", {})
	build_queues = grants.whole_number("buildQueues", DEFAULT_QUEUES)
	training_queues = grants.whole_number("trainingQueues", DEFAULT_QUEUES)
	research_queues = grants.whole_number("researchQueues", DEFAULT_QUEUES)

	var time := _read_settings(source, "time")
	day_starts_at_hour = time.whole_number("dayStartsAtHourUtc", DEFAULT_DAY_START)
	var ladder: Variant = source.read_kind("signIn", problems)
	if ladder != null:
		daily_rewards = RewardLadder.new(JsonRecord.of(ladder, "signIn", problems))


## A kind that is one object. Empty when the pack doesn't have it.
func _read_settings(source: PackSource, kind: String) -> JsonRecord:
	var settings: Variant = source.read_kind(kind, problems)
	return JsonRecord.of(settings if settings else {}, kind, problems)


func _read_entries(source: PackSource, kind: String, if_missing: Variant) -> Array[JsonRecord]:
	var kinds := {kind: source.read_kind(kind, problems)}
	return JsonRecord.of(kinds, "", problems).records(kind, if_missing)
