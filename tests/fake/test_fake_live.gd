extends "../support/client_test.gd"
## The lines of the fake server, by the engine's rules. What the client makes of them is in
## tests/live/.

const Request := preload("res://addons/4x_client/connection/request.gd")

const NO_CODE := 1006
const REPLACED := 4000
const TOKEN_EXPIRED := 4001
const SESSION_ENDED := 4002

var token: String
var base_id: String
## What came on each of the lines that were opened, and in the end its code.
var heard: Array[Array]
## A line is held by whoever opened it.
var opened_lines: Array[FourXConnection.LiveLine]


func before_each() -> void:
	super()
	heard = []
	opened_lines = []
	await client.sign_in()
	token = line.sent[-1].token
	base_id = sessions.find_session("line").base_id


func test_says_hello_first() -> void:
	_open()
	assert_eq(heard, [[]], "but not before anybody can listen")
	clock.advance(0)
	assert_eq(heard, [["hello"]])
	assert_eq(server._live.count(), 1)


func test_takes_the_id_of_the_base_in_capitals() -> void:
	var request := _request()
	request.path = "/live?baseId=" + base_id.to_upper()
	_open(request)
	clock.advance(0)
	server.add_alliance(base_id, "The Hall", "HALL")
	assert_eq(heard, [["hello", "alliance"]])


func test_lets_nobody_in_whom_it_would_refuse() -> void:
	var foreign := _request()
	foreign.path = "/live?baseId=" + server.add_player("Rex")
	var unknown := _request()
	unknown.token = "no token"
	var old := _request()
	old.app = FourXApp.new(FourXApp.IOS, "1.0.0")
	server.set_min_version(FourXApp.IOS, "2.0.0")
	for request: Request in [foreign, unknown, old]:
		_open(request)
	clock.advance(0)
	assert_eq(heard, [[NO_CODE], [NO_CODE], [NO_CODE]])


func test_lets_nobody_in_while_it_is_busy_or_gone() -> void:
	server.is_busy = true
	_open()
	clock.advance(0)
	server.is_busy = false
	server.is_reachable = false
	_open()
	clock.advance(0)
	assert_eq(heard, [[NO_CODE], [NO_CODE]])


func test_breaks_every_line_when_it_can_not_be_reached() -> void:
	_open()
	clock.advance(0)
	server.is_reachable = false
	clock.advance(0)
	assert_eq(heard, [["hello", NO_CODE]])
	assert_eq(server._live.count(), 0)


## Like an engine that is started again.
func test_breaks_every_line_when_it_gets_another_pack() -> void:
	_open()
	clock.advance(0)
	server.update_pack(FourXPackFolder.new(pack_folder()))
	clock.advance(0)
	assert_eq(heard, [["hello", NO_CODE]])


func test_can_be_without_live_updates() -> void:
	server.has_live_updates = false
	assert_null(server.listen(_request()))


func test_a_line_lasts_as_long_as_its_token() -> void:
	_open()
	clock.advance(899)
	assert_eq(heard, [["hello"]])
	clock.advance(1)
	assert_eq(heard, [["hello", TOKEN_EXPIRED]])


func test_a_line_does_not_outlast_its_token_when_time_is_skipped() -> void:
	_open()
	clock.advance(0)
	server.skip(900)
	clock.advance(0)
	assert_eq(heard, [["hello", TOKEN_EXPIRED]])


func test_a_line_ends_with_its_session() -> void:
	_open()
	clock.advance(0)
	server.end_session("ban")
	clock.advance(0)
	assert_eq(heard, [["hello", SESSION_ENDED]])


func test_a_session_has_room_for_two() -> void:
	for number: int in 3:
		_open()
		clock.advance(1)
	assert_eq(heard, [["hello", REPLACED], ["hello"], ["hello"]])
	assert_eq(server._live.count(), 2)


func test_tells_those_whom_it_is_about() -> void:
	_open()
	clock.advance(0)
	var rex := server.add_player("Rex")
	var others := server.add_alliance(rex, "Others", "OTH")
	server.add_announcement(rex, "Not for you")
	assert_eq(heard, [["hello"]])

	server.set_alliance(base_id, others)
	server.skip(60)
	server.add_announcement(rex, "For you")
	server.set_alliance(rex, "")
	server.set_alliance(base_id, "")
	assert_eq(heard, [["hello", "alliance", "announcement.posted", "member.left", "alliance"]])


func _open(request: Request = _request()) -> void:
	var messages: Array = []
	heard.append(messages)
	var opened := server.listen(request)
	opened_lines.append(opened)
	opened.told.connect(func(message: Dictionary) -> void: messages.append(message.type))
	opened.ended.connect(func(code: int) -> void: messages.append(code))


func _request() -> Request:
	var request := Request.read("/live?baseId=" + base_id)
	request.token = token
	return request
