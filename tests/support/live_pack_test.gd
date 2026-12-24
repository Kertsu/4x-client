extends "client_test.gd"
## A player is in, and the server can get another pack.

const ChangedPack := preload("changed_pack.gd")
const FakeContent := preload("res://addons/4x_client/fake/fake_content.gd")
const Folders := preload("folders.gd")
const Meddler := preload("meddler.gd")

const KEPT := "user://test_live_pack"
const MANIFEST := "/content/manifest"
const HALL := "buildings/10-hall.json"
const UNITS := "units.json"

## The hall costs 50 and a guard 10 in the pack that the game came with, which the server has too.
var old_pack := ChangedPack.new(PACK_FOLDER)
var meddler: Meddler
## What each `pack_changed` found: the price of the hall and that of a guard.
var prices: Array[Array]


func before_each() -> void:
	Folders.remove(KEPT)
	prices = []
	super()
	await client.sign_in()
	line.sent.clear()
	news.clear()


func after_each() -> void:
	Folders.remove(KEPT)


func start_server() -> FourXConnection:
	super()
	meddler = Meddler.new(server)
	return meddler


func pack_of_the_game() -> FourXPackFolder:
	return FourXServerPack.new(PACK_FOLDER, KEPT)


func make_client() -> FourXClient:
	var made := super()
	made.pack_changed.connect(_note_change)
	return made


func _note_change() -> void:
	prices.append(_prices())
	news.append("pack %d" % _prices()[0])


## Each is from another file of the pack.
func _prices() -> Array[float]:
	var found: Array[float] = [
		client._pack.buildings["hall"].find_level(2).cost["wood"],
		client.cost_of_training("guard", 1).resources["food"],
	]
	return found


## A pack in which the hall costs this much, and a guard 40 less.
func _pack(cost: int) -> ChangedPack:
	var hall: Dictionary = old_pack.content_of(HALL)
	hall.levels[1].cost.wood = cost
	return ChangedPack.new(PACK_FOLDER, {HALL: hall, UNITS: _units(cost)})


## The manifest names it, and the client finds something missing in it.
func _unusable_pack() -> ChangedPack:
	var info := {"id": "4x-client-tests", "version": "2", "serverOnly": ["resources.json"]}
	return ChangedPack.new(PACK_FOLDER, {"pack.json": info})


func _units(cost: int) -> Array:
	var units: Array = old_pack.content_of(UNITS)
	units[0].trainCost.food = cost - 40
	return units


func _order(order: Callable, results: Array[FourXResult]) -> void:
	@warning_ignore("missing_await")
	_keep_result(order, results)


func _keep_result(order: Callable, results: Array[FourXResult]) -> void:
	results.append(await order.call())


func _hash_of(pack: ChangedPack) -> String:
	return FakeContent.new(pack).pack_hash


func _is_for_a_file(request: FourXConnection.Request) -> bool:
	return request.path.begins_with("/content/files/")


func _files_read() -> int:
	return line.sent.filter(_is_for_a_file).size()
