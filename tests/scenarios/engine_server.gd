extends FourXConnection
## The real engine as `run_on_engine.mjs` starts it. It lives in the time of a test.

const HandClock := preload("../support/hand_clock.gd")
const LiveRelay := preload("../support/live_relay.gd")
const IsoTime := preload("res://addons/4x_client/shared/iso_time.gd")
const RequestScript := preload("res://addons/4x_client/connection/request.gd")

const MS_PER_SECOND := 1000

## How long Godot sleeps in every frame. A request takes some frames, and with the 7 ms that Godot
## sleeps without a window, most of the run would be sleep.
const FRAME_USEC := 1000

const MOST_TRIES := 5

const URL_VARIABLE := "FOUR_X_ENGINE_URL"

var is_busy := false

var _engine := FourXHttpConnection.new(OS.get_environment(URL_VARIABLE))
var _control := FourXHttpConnection.new(OS.get_environment("FOUR_X_ENGINE_CONTROL_URL"))
var _clock: HandClock
var _ahead_of_ticks_ms: int


func _init(clock: HandClock) -> void:
	_clock = clock
	_ahead_of_ticks_ms = clock.wall_ms() - clock.ticks_ms()
	OS.low_processor_usage_mode_sleep_usec = FRAME_USEC


## Whether scripts/test_engine.sh has started an engine for this run.
static func is_running() -> bool:
	return OS.has_environment(URL_VARIABLE)


## Moves the engine's time on, and not the phone's.
func skip(seconds: float) -> void:
	_ahead_of_ticks_ms += roundi(seconds * MS_PER_SECOND)


## Opens a new world that plays with the pack in this folder. Every base that is founded from now on
## is in it.
func open_world(pack_folder: String) -> void:
	await _set_state()
	await _control_with("/world", {"packFolder": ProjectSettings.globalize_path(pack_folder)})


## Starts the engine again with a newer version of the pack that it plays with, for the same world.
func update_pack(pack_folder: String) -> void:
	await _set_state()
	await _control_with("/pack", {"packFolder": ProjectSettings.globalize_path(pack_folder)})


## A server runs it every few minutes when it is set to.
func run_maintenance() -> void:
	await _set_state()
	await _control_with("/maintenance", null)


## Lets an event of the pack run from `begins_in` seconds on, until `ends_in` or for as long as the
## pack says.
func add_event(template_id: String, begins_in: float, ends_in: float) -> void:
	await _set_state()
	var event := {"templateId": template_id, "startsAt": _moment_in(begins_in)}
	if not is_inf(ends_in):
		event["endsAt"] = _moment_in(ends_in)
	await _control_with("/event", event)


## The engine's next random numbers, before it goes on by chance.
func fix_random(numbers: Array[int]) -> void:
	await _control_with("/random", {"numbers": numbers})


func address() -> String:
	return _engine.address()


func listen(request: Request) -> LiveLine:
	var relay := LiveRelay.new()
	relay.follow(_engine.listen(request), func() -> bool: return false)
	# Like in `_reach`.
	relay.try_again = _engine.listen.bind(request)
	relay.tries_left = MOST_TRIES
	return relay


func send(request: Request) -> Answer:
	await _set_state()
	return await _reach(_engine, request)


func _set_state() -> void:
	await _control_with("/state", {"nowMs": _now_ms(), "isBusy": is_busy})


func _now_ms() -> int:
	return _clock.ticks_ms() + _ahead_of_ticks_ms


func _moment_in(seconds: float) -> String:
	return IsoTime.from_unix_ms(_now_ms() + int(seconds * MS_PER_SECOND))


func _control_with(path: String, body: Variant) -> void:
	var answer := await _reach(_control, RequestScript.action(path, body))
	assert(answer.is_ok(), "The engine can't be set.")


## Godot fails to open a connection now and then, a few times in a thousand, and more often the
## shorter its frames are. That says nothing about the engine.
func _reach(connection: FourXConnection, request: Request) -> Answer:
	var answer := Answer.none()
	for attempt: int in MOST_TRIES:
		answer = await connection.send(request)
		if answer.status != Answer.NO_STATUS:
			break

	return answer
