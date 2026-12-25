extends RefCounted
## The rankings of the fake server's events: what players read of them, and when they are final.
## Like on the engine, a ranking has what was saved.

const Answer := preload("../connection/answer.gd")
const FakeEvents := preload("fake_events.gd")
const FakeJoinRequests := preload("fake_join_requests.gd")
const FakePlayer := preload("fake_player.gd")
const FakePrizes := preload("fake_prizes.gd")
const FakeRanking := preload("fake_ranking.gd")
const JsonText := preload("../shared/json_text.gd")
const Request := preload("../connection/request.gd")

const FOUND := 200
const BAD_REQUEST := 400
const NOT_FOUND := 404

const MS_PER_SECOND := 1000
const MS_PER_DAY := 24 * 3600 * MS_PER_SECOND

## How long the engine waits after a ranking is due, until nothing can be on its way any more.
const FREEZE_DELAY_MS := 35 * MS_PER_SECOND
## For how long it tells of a ranking after that is due.
const HISTORY_MS := 30 * MS_PER_DAY

const PATH_START := "/events/"
const PATH_END := "/leaderboard"

var _events: FakeEvents
## Everybody who has signed in, by their secret.
var _players: Dictionary[String, FakePlayer]
var _prizes: FakePrizes


func _init(events: FakeEvents, players: Dictionary[String, FakePlayer], prizes: FakePrizes) -> void:
	_events = events
	_players = players
	_prizes = prizes


## Gives a base points that were reached now. False when there is no such event.
func set_points(event_id: String, base_id: String, points: int, now_ms: int) -> bool:
	var run := _events.find(event_id)
	if not run:
		return false

	for player: FakePlayer in _players.values():
		if player.base.id == base_id:
			player.base.set_event_points(run.id, points, now_ms)
			_events.save(player.base)
			return true

	run.save_points(base_id, points, now_ms)
	return true


## Makes every ranking final that is due. The engine looks for them every few seconds. Here it is
## done when somebody asks for something. What everybody did until the end of the event counts, so
## it is saved first. The best places win their prizes then. After a jump in time, `since_ms` is
## when that began: the engine has gone on meanwhile, so what was due on the way became final then.
func finish_due(now_ms: int, since_ms: int = now_ms) -> void:
	for run: FakeEvents.Run in _events.runs():
		if run.ranking.final_ms != FakeRanking.NOT_FINAL or now_ms < _due_ms(run) + FREEZE_DELAY_MS:
			continue

		for player: FakePlayer in _players.values():
			if player.is_founded and player.base.has_work_before(run.ends_ms):
				player.base = player.base.settled_to(now_ms)
		var finished_ms := maxi(since_ms, _due_ms(run) + FREEZE_DELAY_MS)
		run.ranking.finish(finished_ms)
		_prizes.award(run, finished_ms)


## Null when `request` isn't about a ranking.
func answer(player: FakePlayer, request: Request, now_ms: int) -> Answer:
	var path := request.path.get_slice("?", 0)
	if request.method != Request.GET or not path.begins_with(PATH_START):
		return null
	if not path.ends_with(PATH_END):
		return null

	var event_id := path.trim_prefix(PATH_START).trim_suffix(PATH_END).uri_decode()
	var query := _read_query(request.path.get_slice("?", 1))
	var problem := _problem(player, event_id, query, now_ms)
	if problem:
		return _refuse(BAD_REQUEST if problem == "BAD_REQUEST" else NOT_FOUND, problem)

	var run := _events.find(event_id)
	var cursor: String = query.get("after", "")
	var view := run.ranking.to_view(cursor, _id_in(query, "baseId"))
	view["eventId"] = run.id
	return Answer.of(FOUND, JsonText.of(view, true))


## The engine's code for why a ranking can't be read, or an empty text.
func _problem(
	player: FakePlayer, event_id: String, query: Dictionary[String, String], now_ms: int
) -> String:
	var cursor: String = query.get("after", "")
	if not FakeEvents.is_id(event_id) or ("after" in query and not FakeRanking.is_cursor(cursor)):
		return "BAD_REQUEST"
	var world_id := _id_in(query, "worldId")
	var base_id := _id_in(query, "baseId")
	var is_base_id := "baseId" not in query or FakeJoinRequests.is_id(base_id)
	if not FakeJoinRequests.is_id(world_id) or not is_base_id:
		return "BAD_REQUEST"
	var run := _events.find(event_id)
	if not run or now_ms >= _due_ms(run) + HISTORY_MS:
		return "UNKNOWN_EVENT"
	# There is one world, and every base is in it.
	if world_id != player.base.world_id:
		return "UNKNOWN_WORLD"
	if base_id and (base_id != player.base.id or not player.is_founded):
		return "NOT_FOUND"
	return ""


## Capital letters make no difference in an id. Empty for one that isn't there.
func _id_in(query: Dictionary[String, String], field: String) -> String:
	var id: String = query.get(field, "")
	return id.to_lower()


func _due_ms(run: FakeEvents.Run) -> int:
	return run.ends_ms + run.template.settle_seconds * MS_PER_SECOND


func _read_query(text: String) -> Dictionary[String, String]:
	var query: Dictionary[String, String] = {}
	for field: String in text.split("&", false):
		query[field.get_slice("=", 0)] = field.get_slice("=", 1).uri_decode()
	return query


func _refuse(status: int, code: String) -> Answer:
	return Answer.of(status, JSON.stringify({"error": code, "message": "refused for a ranking"}))
