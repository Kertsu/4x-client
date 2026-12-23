extends RefCounted
## The drop tables of the fake server, and the rolls on them by the engine's rules.
##
## Only a server has these tables. So they are read here, and the pack that the client plays with
## knows nothing of them.

const FakeBase := preload("fake_base.gd")
const JsonRecord := preload("../shared/json_record.gd")
const PackSource := preload("../pack/pack_source.gd")

const SHARED := "shared"

## Without a guarantee.
const NEVER := 0

const BITS_OF_RANDI := 32
## Leaves the sign out, so that two random numbers make one that is never below 0.
const HIGH_BITS := 0x7fff_ffff

## The numbers that the next rolls get, for tests that give the engine the same. After them, and
## without any, it is chance.
var next_numbers: Array[int] = []

## By id.
var _tables: Dictionary[String, Table] = {}
## The table that an item rolls on, by the item's id.
var _table_ids: Dictionary[String, String] = {}


## What can come up, and for which share of the rolls.
class Table:
	extends RefCounted
	var id: String
	var entry_ids: Array[String] = []
	var rewards: Array[FourXReward] = []
	var picks: Picks
	## One of `guaranteed` comes up in so many rolls in a row, or `NEVER`.
	var within := NEVER
	var guaranteed: Picks
	## Whether everything that rolls on the table counts together.
	var is_shared: bool

	func _init(entry: JsonRecord) -> void:
		id = entry.text("id")
		var weights: Array[int] = []
		for each: JsonRecord in entry.records("entries"):
			entry_ids.append(each.text("id"))
			weights.append(each.whole_number("weight"))
			rewards.append(FourXReward.of(each.record("reward")))
		var all: Array[int] = []
		all.assign(range(entry_ids.size()))
		picks = Picks.new(all, weights)

		if entry.has("guarantee"):
			var guarantee := entry.record("guarantee")
			var named := guarantee.list("entries")
			within = guarantee.whole_number("within")
			is_shared = guarantee.text("count", "separate") == SHARED
			guaranteed = Picks.new(
				all.filter(func(index: int) -> bool: return entry_ids[index] in named), weights
			)


## Some entries of a table to pick one from, each for its share of their weights.
class Picks:
	extends RefCounted
	## Where they are in the table.
	var indexes: Array[int]
	## The sums of the weights up to each of them.
	var sums: PackedInt64Array = []

	func _init(of_indexes: Array[int], weights: Array[int]) -> void:
		indexes = of_indexes
		var sum := 0
		for index: int in indexes:
			sum += weights[index]
			sums.append(sum)

	func total() -> int:
		return sums[-1]

	## Every number from 0 up to the total stands for one entry.
	func at(number: int) -> int:
		return indexes[sums.bsearch(number, false)]


## What can't be read is added to `problems`.
func _init(source: PackSource, problems: Array[String]) -> void:
	for entry: JsonRecord in _read(source, "drops", problems):
		var table := Table.new(entry)
		_tables[table.id] = table
	# The pack has said what is wrong with the items.
	for entry: JsonRecord in _read(source, "items", []):
		var effect := entry.record("effect")
		if effect.text("type") == FourXItem.DROP:
			_table_ids[entry.text("id")] = effect.text("drop")


## Whether there is a table for this item. The engine doesn't start without one.
func has_table_for(item_id: String) -> bool:
	return _table_ids.get(item_id, "") in _tables


func can_give(item_id: String, entry_id: String) -> bool:
	return has_table_for(item_id) and entry_id in _table_of(item_id).entry_ids


## Rolls `count` times for an item, gives `base` what came up, and the engine's answer about that.
## The first rolls give `decided`, entries of the table, whatever the guarantee says.
func open(base: FakeBase, item_id: String, count: int, decided: Array[String]) -> Dictionary:
	var table := _table_of(item_id)
	var times := _roll(base, table, item_id, count, decided)

	var entries: Array[Dictionary] = []
	var reward := FourXReward.new()
	for index: int in times.size():
		if times[index] > 0:
			entries.append({"entryId": table.entry_ids[index], "times": times[index]})
			_add(reward.resources, table.rewards[index].resources, times[index])
			_add(reward.items, table.rewards[index].items, times[index])

	var credited := base.give(reward)
	var resources: Dictionary = credited.resources
	for resource_id: String in resources.keys():
		if resources[resource_id] <= 0.0:
			resources.erase(resource_id)
	# Nobody owes anything on this server.
	credited["debtPaid"] = {}
	return {"drop": table.id, "entries": entries, "reward": credited}


## How often each entry came up. The base counts the rolls in a row that missed the guarantee.
func _roll(
	base: FakeBase, table: Table, item_id: String, count: int, decided: Array[String]
) -> PackedInt32Array:
	var times: PackedInt32Array = []
	times.resize(table.entry_ids.size())
	var counter := "shared by %s" % table.id if table.is_shared else item_id
	var misses: int = base.drop_misses.get(counter, 0)

	for roll: int in count:
		var is_due := table.within != NEVER and misses >= table.within - 1
		var picks := table.guaranteed if is_due else table.picks
		var index := (
			table.entry_ids.find(decided[roll])
			if roll < decided.size()
			else picks.at(_below(picks.total()))
		)
		times[index] += 1
		if table.within != NEVER:
			misses = 0 if index in table.guaranteed.indexes else misses + 1

	base.drop_misses[counter] = misses
	return times


## A random number from 0 up to `limit`, without that. A table can have weights beyond 32 bits.
func _below(limit: int) -> int:
	if not next_numbers.is_empty():
		var number: int = next_numbers.pop_front()
		assert(number < limit, "The number %d has to be below %d." % [number, limit])
		return number

	return ((randi() & HIGH_BITS) << BITS_OF_RANDI | randi()) % limit


func _table_of(item_id: String) -> Table:
	return _tables[_table_ids[item_id]]


func _add(total: Dictionary[String, int], more: Dictionary[String, int], count: int) -> void:
	for id: String in more:
		total[id] = total.get(id, 0) + more[id] * count


func _read(source: PackSource, kind: String, problems: Array[String]) -> Array[JsonRecord]:
	return JsonRecord.of({kind: source.read_kind(kind, problems)}, "", problems).records(kind, [])
