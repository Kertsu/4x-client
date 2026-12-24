@abstract
extends "../support/player_test.gd"
## What a game can do, played from the first start on, with nothing but orders and time. Every
## script that extends this one plays one subject.
##
## scripts/test.sh plays it on the fake server, and scripts/test_engine.sh on the real engine. Both
## have to answer the same down to the last number. `answers/` has what the engine answered. The
## fake is held to it, also where there is no engine to ask.

const EngineServer := preload("engine_server.gd")
const RequestScript := preload("res://addons/4x_client/connection/request.gd")
const Transcript := preload("transcript.gd")

const SECONDS_PER_HOUR := 3600
const SECONDS_PER_DAY := 24 * SECONDS_PER_HOUR

## In real time. Only a server that has crashed takes this long.
const LONGEST_ANSWER_MS := 20_000

var server: FourXConnection
## One of every player.
var transcripts: Array[Transcript]
## Everybody's lines, the first player's too.
var lines: Array[Line]
var results: Array[FourXResult]

## `server` is one of these two, and the other is null.
var _engine: EngineServer
var _fake: FourXFakeServer

## What the engine answered in every scenario of this script, as it is in `answers/`.
var _recorded := {}
var _is_recording := EngineServer.is_running() and OS.has_environment("FOUR_X_RECORD")


func before_all() -> void:
	if FileAccess.file_exists(_answers_file()):
		_recorded = JSON.parse_string(FileAccess.get_file_as_string(_answers_file()))


func before_each() -> void:
	transcripts = []
	super()
	lines = [line]
	results = []
	if _engine:
		# No scenario sees the players of another one.
		await _engine.open_world(pack_folder())


func after_each() -> void:
	await until_answered()
	var scenario: String = gut.get_current_test_object().name
	var answers := Transcript.lines_of(transcripts, pack_folder() == PACK_FOLDER)
	assert_false(answers.is_empty(), "a scenario asks the server something")
	if _is_recording:
		_recorded[scenario] = answers
		return

	var expected: Array = _recorded.get(scenario, [])
	var difference := Transcript.find_difference(answers, expected)
	assert_true(difference.is_empty(), difference)


func after_all() -> void:
	# A scenario that got lost, in a merge for example, leaves its answers behind.
	for scenario: String in _recorded.keys():
		if not has_method(scenario):
			assert_true(_is_recording, "%s is gone. If that is right, record again" % scenario)
			_recorded.erase(scenario)

	if _is_recording and not _recorded.is_empty():
		var file := FileAccess.open(_answers_file(), FileAccess.WRITE)
		file.store_line(JSON.stringify(_recorded, "    "))


func start_server() -> FourXConnection:
	if EngineServer.is_running():
		_engine = EngineServer.new(clock)
		server = _engine
	else:
		_fake = FourXFakeServer.new(FourXPackFolder.new(pack_folder()), clock)
		server = _fake
	return _new_transcript()


## The server's time goes on while the phone sleeps.
func skip(seconds: float) -> void:
	if _engine:
		_engine.skip(seconds)
	else:
		_fake.skip(seconds)


func set_busy(is_busy: bool) -> void:
	if _engine:
		_engine.is_busy = is_busy
	else:
		_fake.is_busy = is_busy


## An operator starts the server again with a newer version of the pack. The world stays.
func update_pack(folder: String) -> void:
	if _engine:
		await _engine.update_pack(folder)
	else:
		_fake.update_pack(FourXPackFolder.new(folder))


## An operator lets an event of the pack run. Without `ends_in` it takes as long as the pack says.
func add_event(template_id: String, begins_in: float, ends_in: float = INF) -> void:
	if _engine:
		await _engine.add_event(template_id, begins_in, ends_in)
	else:
		_fake.add_event(template_id, begins_in, ends_in)


## The next rolls of drops get these numbers, on both servers. A number says which entry comes up:
## the entries have as many each as their weight, in the order of the table, from 0 on.
func fix_rolls(numbers: Array[int]) -> void:
	if _engine:
		await _engine.fix_random(numbers)
	else:
		_fake._drops.next_numbers.append_array(numbers)


## The engine deletes the accounts whose day has come. The fake server does so by itself.
func run_maintenance() -> void:
	if _engine:
		await _engine.run_maintenance()


## Lets `joining` into the alliance that `leader` leads.
func let_into_alliance(joining: OtherPlayer, leader: FourXClient) -> void:
	var base_id := joining.sessions.find_session("line").base_id
	assert_true((await joining.client.alliance.ask_to_join(leader.alliance.mine().id)).ok)
	assert_true((await leader.alliance.approve(base_id)).ok)


## Another player on the same server. Every player has a transcript of their own.
func join() -> OtherPlayer:
	var other := add_player(_new_transcript())
	lines.append(other.line)
	return other


## A phone that knows the player's secret, and nothing else of them.
func make_other_phone() -> FourXClient:
	var session := sessions.find_session("line")
	session.refresh_token = ""

	var on_this_phone := sessions
	sessions = SessionMemory.new()
	sessions.save_session("line", session)
	var other := make_client()
	sessions = on_this_phone
	return other


## Starts an order without waiting for its result, which will be in `results`.
func start(order: Callable) -> void:
	@warning_ignore("missing_await")
	_keep_result(order)


## Lets time pass. What an alarm on the way asks the server is answered before time goes on.
func pass_time(seconds: float) -> void:
	var end_ms := clock.ticks_ms() + roundi(seconds * HandClock.MS_PER_SECOND)
	await until_answered()
	while clock.ring_next_alarm(end_ms):
		if is_anybody_waiting():
			await until_answered()
	clock.advance(float(end_ms - clock.ticks_ms()) / HandClock.MS_PER_SECOND)


## The player comes back after `count` days.
func sleep_days(count: int) -> void:
	clock.sleep(count * SECONDS_PER_DAY)
	skip(count * SECONDS_PER_DAY)
	client.notification(NOTIFICATION_APPLICATION_RESUMED)
	await until_answered()


func until_answered() -> void:
	# A result comes while the client is still at work, so let it go on first.
	await get_tree().process_frame
	var give_up_ms := Time.get_ticks_msec() + LONGEST_ANSWER_MS
	while is_anybody_waiting() and Time.get_ticks_msec() < give_up_ms:
		await get_tree().process_frame
	assert_false(is_anybody_waiting(), "the server answers")


## Whether the server still has something to answer to anybody.
func is_anybody_waiting() -> bool:
	return lines.any(func(each: Line) -> bool: return each.is_waiting())


## Signs `player` in to a base with `count` guards in it.
func _start_with_guards(player: FourXClient, count: int) -> void:
	await player.sign_in()
	await player.upgrade("barracks")
	await pass_time(15)
	assert_true((await player.train("guard", count)).ok)
	await pass_time(5 * count)


## Signs in to a base with items in it, from the first daily reward.
func _start_with_items() -> void:
	await client.sign_in()
	assert_true((await client.daily_reward.claim()).ok)
	await pass_time(0)


## The server refuses for the first thing that the client said was missing.
func _expect_refusal(order: String, arguments: Array, reason: String) -> void:
	var missing: Array[FourXMissing] = client.callv("missing_for_" + _noun_of(order), arguments)
	var result: FourXResult = await client.callv(order, arguments)

	assert_eq(result.reason, reason)
	assert_eq(reasons(missing)[0], reason)
	await until_answered()


func _noun_of(order: String) -> String:
	var nouns := {"train": "training", "heal": "healing", "use_item": "item", "choose_role": "role"}
	return nouns.get(order, order)


func _keep_result(order: Callable) -> void:
	results.append(await order.call())


func _new_transcript() -> Transcript:
	var transcript := Transcript.new(server)
	transcripts.append(transcript)
	return transcript


## `answers/items.json` for the scenarios in `test_items.gd`.
func _answers_file() -> String:
	var script: Script = get_script()
	var subject := script.resource_path.get_file().get_basename().trim_prefix("test_")
	return "res://tests/scenarios/answers/%s.json" % subject
