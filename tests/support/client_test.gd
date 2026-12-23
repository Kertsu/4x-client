extends "player_test.gd"
## A client on a fake server, which a test can put in any state.

var server: FourXFakeServer


func start_server() -> FourXConnection:
	server = FourXFakeServer.new(FourXPackFolder.new(pack_folder()), clock)
	return server


## The phone sleeps, and the server goes on without it.
func let_phone_sleep(seconds: float) -> void:
	clock.sleep(seconds)
	server.skip(seconds)
