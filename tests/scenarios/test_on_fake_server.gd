extends "building_slot_scenarios.gd"

var _fake: FourXFakeServer


func start_server() -> FourXConnection:
	_fake = FourXFakeServer.new(FourXPackFolder.new(PACK_FOLDER), clock)
	return _fake


func skip(seconds: float) -> void:
	_fake.skip(seconds)


func set_busy(is_busy: bool) -> void:
	_fake.is_busy = is_busy
