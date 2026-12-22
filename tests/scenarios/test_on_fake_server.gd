extends "scenarios.gd"

var _fake: FourXFakeServer


func start_server() -> FourXConnection:
	_fake = FourXFakeServer.new(FourXPackFolder.new(PACK_FOLDER), clock)
	return _fake


func skip(seconds: float) -> void:
	_fake.skip(seconds)


func set_busy(is_busy: bool) -> void:
	_fake.is_busy = is_busy


func claim_daily_reward() -> void:
	var problems: Array[String] = []
	var ladder: Variant = FourXPackFolder.new(PACK_FOLDER).read_kind("signIn", problems)
	var items: Dictionary = ladder["days"][0]["reward"]["items"]
	for item_id: String in items:
		var count: int = items[item_id]
		_fake.set_items(item_id, count)
