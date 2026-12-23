extends RefCounted
## The formations of a base on the fake server.

const FakeFormations := preload("fake_formations.gd")
const Formation := preload("../base/formation.gd")

## Those that were ever saved, and every one before them. Never changed, only replaced.
var _saved: Array[Formation] = []


func copy() -> FakeFormations:
	var made := FakeFormations.new()
	made._saved = _saved.duplicate()
	return made


## Puts an army into one of them, whether the base may use it or not.
func set_army(slot: int, army: Dictionary[String, int]) -> void:
	while _saved.size() <= slot:
		_saved.append(Formation.new())
	_saved[slot] = Formation.new(army.duplicate(), _saved[slot].defends)


## Lets one of them guard the base or not, whether the base may use it or not.
func set_defending(slot: int, defends: bool) -> void:
	var army: Dictionary[String, int] = {}
	if slot < _saved.size():
		army = _saved[slot].army
	set_army(slot, army)
	_saved[slot].defends = defends


## Saves one for a base that may use the first `count`. Those after them are lost, like on the
## engine.
func save(slot: int, formation: Formation, count: int) -> void:
	_saved = _first(count)
	_saved[slot] = formation


func to_view(count: int) -> Array[Dictionary]:
	var view: Array[Dictionary] = []
	for formation: Formation in _first(count):
		view.append({"army": formation.army, "defends": formation.defends})
	return view


func _first(count: int) -> Array[Formation]:
	var first := _saved.slice(0, count)
	while first.size() < count:
		first.append(Formation.new())
	return first
