extends RefCounted
## The game's content, as far as the client uses it.
##
## The engine checks a pack in full when it starts, so this only makes sure that everything it
## needs can be read. Fields and kinds it doesn't know are skipped, so a newer pack still loads.

const BuildingDefinition := preload("building_definition.gd")
const EncounterDefinition := preload("encounter_definition.gd")
const Grants := preload("grants.gd")
const JsonRecord := preload("../shared/json_record.gd")
const MapDefinition := preload("map_definition.gd")
const PackSource := preload("pack_source.gd")
const QuestDefinition := preload("quest_definition.gd")
const ResearchDefinition := preload("research_definition.gd")
const ResourceDefinition := preload("resource_definition.gd")
const RewardLadder := preload("reward_ladder.gd")
const UnitDefinition := preload("unit_definition.gd")

const DEFAULT_DAY_START := 0
const DEFAULT_WEEK_START := "monday"
const DEFAULT_AVATAR := {"id": "default", "default": true}
const DEFAULT_LONGEST_NAME := 16

## Why the pack can't be used. Empty for a good one.
var problems: Array[String] = []

## By id, in the pack's own order.
var resources: Dictionary[String, ResourceDefinition] = {}
var buildings: Dictionary[String, BuildingDefinition] = {}
var units: Dictionary[String, UnitDefinition] = {}
var items: Dictionary[String, FourXItem] = {}
var research: Dictionary[String, ResearchDefinition] = {}
var quests: Dictionary[String, QuestDefinition] = {}
var encounters: Dictionary[String, EncounterDefinition] = {}
var roles: Dictionary[String, FourXRole] = {}

## What every base may do before anything adds to it, by the engine's names.
var grants: Dictionary[String, int]

## The hour in UTC at which a new day starts for everybody.
var day_starts_at_hour: int
## The day on which a new week starts, in lower case, at that same hour.
var week_starts_on: String
## Null for a pack without daily rewards.
var daily_rewards: RewardLadder

## What everybody looks like who hasn't chosen anything else.
var default_avatar := ""
## In letters.
var longest_name: int

## What every world's map is like.
var map: MapDefinition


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
	for entry: JsonRecord in _read_entries(source, "encounters", []):
		var encounter := EncounterDefinition.new(entry)
		encounters[encounter.id] = encounter

	for entry: JsonRecord in _read_quests(source):
		var quest := QuestDefinition.new(entry)
		quests[quest.id] = quest
	for entry: JsonRecord in _read_entries(source, "roles", []):
		var role := FourXRole.new(entry)
		roles[role.id] = role

	grants = Grants.of(_read_settings(source, "base"))
	grants.merge(Grants.DEFAULTS)

	var time := _read_settings(source, "time")
	day_starts_at_hour = time.whole_number("dayStartsAtHourUtc", DEFAULT_DAY_START)
	week_starts_on = time.text("weekStartsOn", DEFAULT_WEEK_START)
	var ladder: Variant = source.read_kind("signIn", problems)
	if ladder != null:
		daily_rewards = RewardLadder.new(JsonRecord.of(ladder, "signIn", problems))
	var profile := _read_settings(source, "profile")
	longest_name = profile.whole_number("nameMaxLength", DEFAULT_LONGEST_NAME)
	for avatar: JsonRecord in profile.records("avatars", [DEFAULT_AVATAR]):
		if not default_avatar and avatar.flag("default", false):
			default_avatar = avatar.text("id")

	var layout: Variant = source.read_kind("map", problems)
	map = MapDefinition.new(
		JsonRecord.of(layout if layout else MapDefinition.DEFAULT, "map", problems)
	)


## Only one perk of a group runs at a time. One that the pack doesn't have is a group of its own.
func perk_group_of(item_id: String) -> String:
	return items[item_id].group if item_id in items and items[item_id].group else item_id


## A kind that is one object. Empty when the pack doesn't have it.
func _read_settings(source: PackSource, kind: String) -> JsonRecord:
	var settings: Variant = source.read_kind(kind, problems)
	return JsonRecord.of(settings if settings else {}, kind, problems)


func _read_entries(source: PackSource, kind: String, if_missing: Variant) -> Array[JsonRecord]:
	var kinds := {kind: source.read_kind(kind, problems)}
	return JsonRecord.of(kinds, "", problems).records(kind, if_missing)


## Quests are in an object of their own, `{"quests": [...]}`. In a folder, each file can be one like
## that too, or entries like those of any other kind.
func _read_quests(source: PackSource) -> Array[JsonRecord]:
	var content: Variant = source.read_kind("quests", problems)
	if content == null:
		return []
	if content is not Array:
		return JsonRecord.of(content, "quests", problems).records("quests")

	var entries: Array = []
	for part: Variant in content:
		if part is Dictionary and "quests" in part:
			entries.append_array(JsonRecord.of(part, "quests", problems).list("quests"))
		else:
			entries.append(part)
	return JsonRecord.of({"quests": entries}, "", problems).records("quests")
