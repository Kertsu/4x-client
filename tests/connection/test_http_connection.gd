extends GutTest

const Answer := preload("res://addons/4x_client/connection/answer.gd")
const Request := preload("res://addons/4x_client/connection/request.gd")
const TinyHttpServer := preload("res://tests/support/tiny_http_server.gd")

## Below every time limit here, so that no request runs out of time before it is sent.
const LONGEST_FRAME_MS := 100

var server: TinyHttpServer
var connection: FourXHttpConnection


func before_each() -> void:
	server = TinyHttpServer.new()
	add_child_autofree(server)
	server.start()
	connection = FourXHttpConnection.new(server.url())

	await _wait_for_fresh_frame()


func test_sends_an_action_the_way_the_engine_wants_it() -> void:
	server.set_answer("201 Created", '{"id": "b"}')
	var request := Request.action("/bases/b/builds", {"buildingId": "hall"})
	request.token = "secret"
	var answer := await connection.send(request)

	assert_eq(answer.status, 201)
	assert_eq(answer.body, {"id": "b"})
	assert_string_starts_with(server.received[0], "POST /bases/b/builds HTTP/1.1\r\n")
	assert_string_contains(server.received[0], "\r\nAuthorization: Bearer secret\r\n")
	assert_string_contains(server.received[0], "\r\nIdempotency-Key: %s\r\n" % request.key)
	assert_string_contains(server.received[0], "\r\nContent-Type: application/json\r\n")
	assert_string_ends_with(server.received[0], '\r\n\r\n{"buildingId":"hall"}')


func test_says_which_app_it_is() -> void:
	server.set_answer("200 OK", "{}")
	var request := Request.read("/a")
	await connection.send(request)
	assert_eq(server.received[0].findn("x-client"), -1)

	request.app = FourXApp.new(FourXApp.ANDROID, "1.4.0+321")
	await connection.send(request)
	assert_string_contains(server.received[1], "\r\nX-Client-Platform: android\r\n")
	assert_string_contains(server.received[1], "\r\nX-Client-Version: 1.4.0+321\r\n")


## It counts as none for the server, and can have anything in it.
func test_leaves_out_a_version_that_no_server_can_read() -> void:
	server.set_answer("200 OK", "{}")
	for version: String in ["", "v1", "1.0\r\nX-Other: a"]:
		var request := Request.read("/a")
		request.app = FourXApp.new(FourXApp.IOS, version)
		await connection.send(request)
		assert_string_contains(server.received[-1], "\r\nX-Client-Platform: ios\r\n")
		assert_eq(server.received[-1].findn("x-client-version"), -1)
		assert_eq(server.received[-1].findn("x-other"), -1)


func test_sends_a_change_the_way_the_engine_wants_it() -> void:
	server.set_answer("200 OK", "{}")
	var body := {"name": "Žoë\v漢"}
	var request := Request.action("/bases/b/profile", body, "a key", Request.PATCH)
	assert_true(request.is_action())
	await connection.send(request)

	assert_string_starts_with(server.received[0], "PATCH /bases/b/profile HTTP/1.1\r\n")
	assert_string_contains(server.received[0], "\r\nIdempotency-Key: a key\r\n")
	assert_string_ends_with(server.received[0], '\r\n\r\n{"name":"Žoë\\u000b漢"}')


func test_puts_a_text_with_several_lines_in_the_place_of_another() -> void:
	server.set_answer("200 OK", "{}")
	var body := {"description": 'We meet\r\n\tat "eight" 😀'}
	await connection.send(Request.action("/bases/b/thing", body, "a key", Request.PUT))

	assert_string_starts_with(server.received[0], "PUT /bases/b/thing HTTP/1.1\r\n")
	assert_string_contains(server.received[0], "\r\nIdempotency-Key: a key\r\n")
	assert_string_ends_with(
		server.received[0], '\r\n\r\n{"description":"We meet\\r\\n\\tat \\"eight\\" 😀"}'
	)


## A file is known by the hash of its bytes, however they were sent.
func test_gives_the_bytes_of_an_answer_as_they_were_before_it_was_compressed() -> void:
	var bytes := '[1.50, "Žoë"]\n'.to_utf8_buffer()
	server.set_answer_in_bytes("200 OK", bytes, [])
	var plain := await connection.send(Request.read("/content/files/a"))
	assert_eq(plain.bytes, bytes)

	var smaller := bytes.compress(FileAccess.COMPRESSION_GZIP)
	server.set_answer_in_bytes("200 OK", smaller, ["Content-Encoding: gzip"])
	var unpacked := await connection.send(Request.read("/content/files/a"))
	assert_string_contains(server.received[-1].to_lower(), "accept-encoding: gzip")
	assert_eq(unpacked.bytes, bytes)
	assert_eq(unpacked.body, {"list": [1.5, "Žoë"]})


## A cache can hand out an old answer with an old name in it. Only what no cache keeps counts.
func test_says_which_pack_the_server_has() -> void:
	var cases := {
		"no-store": "a hash",
		"private, no-store": "a hash",
		"public, max-age=31536000, immutable": "",
		"": "",
	}
	for cache_control: String in cases:
		server.set_answer(
			"404 Not Found",
			'{"error": "NOT_FOUND"}',
			["X-Pack-Hash: a hash", "Cache-Control: " + cache_control]
		)
		var answer := await connection.send(Request.read("/bases/b"))
		assert_eq(answer.pack_hash, str(cases[cache_control]), cache_control)
	server.set_answer("200 OK", "a page of a hotel", ["Cache-Control: no-store"])
	assert_eq((await connection.send(Request.read("/bases/b"))).pack_hash, "")


## The answer has no body at all, and still decides.
func test_takes_something_back_and_hears_that_it_is_done() -> void:
	server.set_answer("204 No Content", "")
	var request := Request.action("/accounts/me/deletion", null, "", Request.DELETE)
	assert_true(request.is_action())
	var answer := await connection.send(request)

	assert_string_starts_with(server.received[0], "DELETE /accounts/me/deletion HTTP/1.1\r\n")
	assert_false(server.received[0].contains("Idempotency-Key"))
	assert_false(server.received[0].contains("Content-Type"))
	assert_eq(answer.status, 204)
	assert_true(answer.is_ok())
	assert_true(answer.is_final())


func test_takes_something_back_only_once() -> void:
	server.set_answer("200 OK", "{}")
	await connection.send(Request.action("/bases/b/thing", null, "a key", Request.DELETE))

	assert_string_starts_with(server.received[0], "DELETE /bases/b/thing HTTP/1.1\r\n")
	assert_string_contains(server.received[0], "\r\nIdempotency-Key: a key\r\n")
	assert_false(server.received[0].contains("Content-Type"))
	assert_string_ends_with(server.received[0], "\r\n\r\n")


func test_sends_a_read_without_key_or_body() -> void:
	server.set_answer("200 OK", "{}")
	await connection.send(Request.read("/bases/b"))

	assert_string_starts_with(server.received[0], "GET /bases/b HTTP/1.1\r\n")
	assert_false(server.received[0].contains("Authorization"))
	assert_false(server.received[0].contains("Idempotency-Key"))
	assert_false(server.received[0].contains("Content-Type"))


## The engine listens on IPv4 only, like this server. Godot on its own gives up at the IPv6 address.
func test_finds_a_server_on_localhost() -> void:
	server.set_answer("200 OK", "{}")
	connection = FourXHttpConnection.new(server.url().replace("127.0.0.1", "localhost"))
	var answer := await connection.send(Request.read("/bases/b"))

	assert_eq(answer.status, 200)


func test_leaves_every_other_address_as_it_is() -> void:
	for url: String in ["https://play.example.com", "http://localhost.example.com:8080/eu"]:
		assert_eq(FourXHttpConnection.new(url).address(), url)


func test_reads_a_refusal() -> void:
	server.set_answer("409 Conflict", '{"error": "QUEUE_BUSY", "message": "é ü 漢"}')
	var answer := await connection.send(Request.action("/bases/b/builds"))

	assert_eq(answer.status, 409)
	assert_eq(answer.code(), "QUEUE_BUSY")
	assert_eq(answer.message(), "é ü 漢")


func test_reads_how_long_a_busy_server_asks_to_wait() -> void:
	server.set_answer("503 Service Unavailable", '{"error": "SERVER_BUSY"}', ["retry-after: 2"])
	var answer := await connection.send(Request.read("/bases/b"))

	assert_eq(answer.status, 503)
	assert_eq(answer.retry_after_seconds, 2.0)
	assert_false(answer.is_final())


func test_gives_no_answer_when_nobody_listens() -> void:
	var nobody := FourXHttpConnection.new("http://127.0.0.1:9")
	assert_eq((await nobody.send(Request.read("/"))).status, Answer.NO_STATUS)


func test_gives_no_answer_at_once_for_an_address_that_is_none() -> void:
	connection = FourXHttpConnection.new("not an address")
	var answers: Array[Answer] = []
	@warning_ignore("missing_await")
	_send(Request.read("/bases/b"), answers)
	await wait_until(func() -> bool: return not answers.is_empty(), 1.0)

	assert_eq(answers.size(), 1)
	assert_engine_error("ERR_INVALID_PARAMETER")


func test_gives_no_answer_when_the_server_stays_silent() -> void:
	connection.timeout_seconds = 0.2
	var answers: Array[Answer] = []
	@warning_ignore("missing_await")
	_send(Request.read("/bases/b"), answers)
	await wait_until(func() -> bool: return not answers.is_empty(), 3.0)

	assert_eq(server.received.size(), 1)
	assert_eq(answers.size(), 1)
	assert_eq(answers[0].status, Answer.NO_STATUS)


func test_does_not_take_the_token_to_another_address() -> void:
	server.set_answer("302 Found", "", ["Location: %s/elsewhere" % server.url()])
	var request := Request.read("/bases/b")
	request.token = "secret"
	var answer := await connection.send(request)

	assert_eq(server.received.size(), 1)
	assert_eq(answer.status, Answer.NO_STATUS)


func test_works_while_the_game_is_paused() -> void:
	server.process_mode = Node.PROCESS_MODE_ALWAYS
	server.set_answer("200 OK", "{}")
	var answers: Array[Answer] = []
	get_tree().paused = true
	@warning_ignore("missing_await")
	_send(Request.read("/bases/b"), answers)

	# The waits of the test framework stand still in a paused game.
	var limit := get_tree().create_timer(2.0)
	while answers.is_empty() and limit.time_left > 0.0:
		await get_tree().process_frame
	get_tree().paused = false

	assert_eq(answers.size(), 1)
	assert_eq(answers[0].status, 200)


func test_leaves_nothing_behind() -> void:
	await get_tree().process_frame
	var before := get_tree().root.get_child_count()
	server.set_answer("200 OK", "{}")
	await connection.send(Request.read("/bases/b"))
	await get_tree().process_frame

	assert_eq(get_tree().root.get_child_count(), before)


func test_leaves_nothing_behind_when_the_game_let_go_of_it() -> void:
	await get_tree().process_frame
	var root := get_tree().root
	var before := root.get_child_count()
	server.set_answer("200 OK", "{}")
	@warning_ignore("missing_await")
	_send(Request.read("/bases/b"), [])
	connection = null

	await wait_process_frames(2)
	await wait_until(func() -> bool: return root.get_child_count() == before, 2.0)
	assert_eq(root.get_child_count(), before)


func test_names_the_server_the_same_with_and_without_a_slash() -> void:
	assert_eq(
		FourXHttpConnection.new("https://play.example.com/").address(), "https://play.example.com"
	)


## A frame counts the time since the one before it, also for a timer that has only just begun. So if
## the computer stands still, the next frame takes that from the time limit of a new request.
func _wait_for_fresh_frame() -> void:
	await get_tree().process_frame
	var frame_ms := INF
	while frame_ms > LONGEST_FRAME_MS:
		var began_ms := Time.get_ticks_msec()
		await get_tree().process_frame
		frame_ms = Time.get_ticks_msec() - began_ms


func _send(request: Request, answers: Array[Answer]) -> void:
	answers.append(await connection.send(request))
