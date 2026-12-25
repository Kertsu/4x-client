extends RefCounted
## The game's content, as far as the client uses it.
##
## The engine checks a pack in full when it starts, so this only makes sure that everything it
## needs can be read. Fields and kinds it doesn't know are skipped, so a newer pack still loads.
##
## The client has one of these for as long as it lives. When the server has another pack, that one's
## content takes the place of all that is here. So hold on to the pack and ask it every time, and
## make what has to be made from it again when it says `replaced`.

## All of the content is another pack's now.
signal replaced

const AllianceDefinition := preload("alliance_definition.gd")
const BuildingDefinition := preload("building_definition.gd")
const ChatDefinition := preload("chat_definition.gd")
const EncounterDefinition := preload("encounter_definition.gd")
const EncounterLevel := preload("encounter_level.gd")
const Grants := preload("grants.gd")
const HealingDefinition := preload("healing_definition.gd")
const JsonRecord := preload("../shared/json_record.gd")
const MapDefinition := preload("map_definition.gd")
const Pack := preload("pack.gd")
const PackSource := preload("pack_source.gd")
const ProfileDefinition := preload("profile_definition.gd")
const QuestDefinition := preload("quest_definition.gd")
const ResearchDefinition := preload("research_definition.gd")
const ResourceDefinition := preload("resource_definition.gd")
const RewardLadder := preload("reward_ladder.gd")
const UnitDefinition := preload("unit_definition.gd")
const VipLadder := preload("vip_ladder.gd")

## The kinds of entries that can be taken out, by the pack's own names.
const RESOURCES := "resources"
const BUILDINGS := "buildings"
const UNITS := "units"
const ITEMS := "items"
const RESEARCH := "research"
const QUESTS := "quests"
const ROLES := "roles"

const DEFAULT_DAY_START := 0
const DEFAULT_WEEK_START := "monday"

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
## How much more or less damage units of one class do to those of another, where it isn't the same:
## first by the class that strikes, then by the other one.
var class_damage: Dictionary[String, Dictionary] = {}

## What every base may do before anything adds to it, by the engine's names.
var grants: Dictionary[String, int]

## The hour in UTC at which a new day starts for everybody.
var day_starts_at_hour: int
## The day on which a new week starts, in lower case, at that same hour.
var week_starts_on: String
## Null for a pack without daily rewards.
var daily_rewards: RewardLadder

## The VIP levels. It has none for a pack without VIP.
var vip: VipLadder

## What players can show of themselves.
var profile: ProfileDefinition

## What alliances are like.
var alliance: AllianceDefinition

## Which chats there are.
var chat: ChatDefinition

## What healing costs and takes.
var healing: HealingDefinition

## What every world's map is like.
var map: MapDefinition

## Ids by kind, see `is_retired`.
var _retired: Dictionary[String, Array] = {}


func _init(source: PackSource) -> void:
	for entry: JsonRecord in _read_entries(source, RESOURCES, null):
		var resource := ResourceDefinition.new(entry)
		resources[resource.id] = resource
	var trained_in := []
	for entry: JsonRecord in _read_entries(source, UNITS, []):
		var unit := UnitDefinition.new(entry)
		units[unit.id] = unit
		trained_in.append(unit.trained_in)
	for entry: JsonRecord in _read_entries(source, BUILDINGS, null):
		var trains: bool = entry.raw("id") in trained_in
		var building := BuildingDefinition.new(entry, trains)
		buildings[building.id] = building
	for entry: JsonRecord in _read_entries(source, ITEMS, []):
		var item := FourXItem.new(entry)
		items[item.id] = item
	for entry: JsonRecord in _read_entries(source, RESEARCH, []):
		var definition := ResearchDefinition.new(entry)
		research[definition.id] = definition
	for entry: JsonRecord in _read_entries(source, "encounters", []):
		var encounter := EncounterDefinition.new(entry)
		encounters[encounter.id] = encounter
	var damage := _read_settings(source, "classDamage")
	for striker: String in damage.names():
		class_damage[striker] = damage.numbers(striker)

	var quest_entries := _read_quests(source)
	_note_retired(QUESTS, quest_entries)
	for entry: JsonRecord in quest_entries:
		var quest := QuestDefinition.new(entry)
		quests[quest.id] = quest
	for entry: JsonRecord in _read_entries(source, ROLES, []):
		var role := FourXRole.new(entry)
		roles[role.id] = role

	var settings := _read_settings(source, "base")
	alliance = AllianceDefinition.new(settings)
	healing = HealingDefinition.new(settings)
	grants = Grants.of(settings)
	if not settings.has("grants"):
		grants[Grants.MARCHES] = Grants.DEFAULT_MARCHES
	grants.merge(Grants.DEFAULTS)
	vip = VipLadder.new(_read_settings(source, "vip"))

	chat = ChatDefinition.new(_read_settings(source, "chat"))

	var time := _read_settings(source, "time")
	day_starts_at_hour = time.whole_number("dayStartsAtHourUtc", DEFAULT_DAY_START)
	week_starts_on = time.text("weekStartsOn", DEFAULT_WEEK_START)
	var ladder: Variant = source.read_kind("signIn", problems)
	if ladder != null:
		daily_rewards = RewardLadder.new(JsonRecord.of(ladder, "signIn", problems))
	profile = ProfileDefinition.new(_read_settings(source, "profile"))

	var layout: Variant = source.read_kind("map", problems)
	map = MapDefinition.new(
		JsonRecord.of(layout if layout else MapDefinition.DEFAULT, "map", problems)
	)


## Puts everything that `newer` has in the place of what is here.
func replace_with(newer: Pack) -> void:
	for property: Dictionary in get_property_list():
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var name: String = property.name
			set(name, newer.get(name))
	replaced.emit()


## Whether the pack has taken out an entry of one of the kinds above. Nothing new starts with it,
## and what a base has of it goes on.
func is_retired(kind: String, id: String) -> bool:
	return id in _retired.get(kind, [])


## Only one perk of a group runs at a time. One that the pack doesn't have is a group of its own.
func perk_group_of(item_id: String) -> String:
	return items[item_id].group if item_id in items and items[item_id].group else item_id


## The hostile army that stands at a spawn. Null for a spawn the pack doesn't have.
func find_army_at(spawn_id: String) -> EncounterLevel:
	if spawn_id not in map.spawns:
		return null

	var spawn := map.spawns[spawn_id]
	var encounter: EncounterDefinition = encounters.get(spawn.encounter_id)
	return encounter.find_level(spawn.level) if encounter else null


## A kind that is one object. Empty when the pack doesn't have it.
func _read_settings(source: PackSource, kind: String) -> JsonRecord:
	var settings: Variant = source.read_kind(kind, problems)
	return JsonRecord.of(settings if settings else {}, kind, problems)


func _read_entries(source: PackSource, kind: String, if_missing: Variant) -> Array[JsonRecord]:
	var kinds := {kind: source.read_kind(kind, problems)}
	var entries := JsonRecord.of(kinds, "", problems).records(kind, if_missing)
	_note_retired(kind, entries)
	return entries


## Quests are in an object of their own, `{"quests": [...]}`. In a folder, each file can be one like
## that too, or entries like those of any other kind.
func _read_quests(source: PackSource) -> Array[JsonRecord]:
	var content: Variant = source.read_kind(QUESTS, problems)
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


func _note_retired(kind: String, entries: Array[JsonRecord]) -> void:
	_retired[kind] = []
	for entry: JsonRecord in entries:
		if entry.flag("retired", false):
			_retired[kind].append(entry.raw("id"))
