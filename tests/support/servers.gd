extends FourXConnection
## Several servers with one database behind one address, as while an engine is being replaced. They
## differ in their pack.

const ChangedPack := preload("changed_pack.gd")
const FakeContent := preload("res://addons/4x_client/fake/fake_content.gd")

## `func(request: Request) -> ChangedPack`: whose turn it is. Not set, nothing is changed.
var choose: Callable
## Servers with these have noticed that there is a newer pack, and refuse everything.
var outdated: Array[ChangedPack] = []

var _database: FourXConnection
## `func(pack: FourXPackFolder) -> void`: puts a pack on the server that is behind all of them.
var _use_pack: Callable


func _init(database: FourXConnection, use_pack: Callable) -> void:
	_database = database
	_use_pack = use_pack
	database.doorbell_rang.connect(doorbell_rang.emit)


## They get one request each, and then it is the first one's turn again.
func answer_in_turn(packs: Array[ChangedPack]) -> void:
	var turns := [0]
	choose = func(_request: Request) -> ChangedPack:
		turns[0] += 1
		return packs[(turns[0] - 1) % packs.size()]


func address() -> String:
	return _database.address()


func listen(request: Request) -> LiveLine:
	return _database.listen(request)


func send(request: Request) -> Answer:
	if choose.is_valid():
		var pack: ChangedPack = choose.call(request)
		if pack in outdated:
			var refusal := Answer.of(503, '{"error": "PACK_OUTDATED"}', "1")
			refusal.pack_hash = FakeContent.new(pack).pack_hash
			return refusal
		_use_pack.call(pack)
	return await _database.send(request)
