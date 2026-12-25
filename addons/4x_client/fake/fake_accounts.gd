extends RefCounted
## Who has an account on the fake server: signing in for the first time or again, and what is left
## of an account whose day has come.

const Answer := preload("../connection/answer.gd")
const FakeAlliances := preload("fake_alliances.gd")
const FakeChat := preload("fake_chat.gd")
const FakeEvents := preload("fake_events.gd")
const FakeNodes := preload("fake_nodes.gd")
const FakePlayer := preload("fake_player.gd")
const FakeProfiles := preload("fake_profiles.gd")
const FakeSessions := preload("fake_sessions.gd")
const Pack := preload("../pack/pack.gd")
const Request := preload("../connection/request.gd")

const FOUND := 200

## Whom the calls of `FourXFakeServer` act on: the one who signed in last, or the next new one, when
## nobody has or when the account of the last one was deleted.
var last_player: FakePlayer

var _pack: Pack
var _events: FakeEvents
## Everybody who has signed in, by their secret.
var _players: Dictionary[String, FakePlayer]
var _sessions: FakeSessions
var _alliances: FakeAlliances
var _profiles: FakeProfiles
var _nodes: FakeNodes
var _chat: FakeChat


func _init(
	pack: Pack,
	events: FakeEvents,
	players: Dictionary[String, FakePlayer],
	sessions: FakeSessions,
	alliances: FakeAlliances,
	profiles: FakeProfiles,
	nodes: FakeNodes,
	chat: FakeChat
) -> void:
	_pack = pack
	_events = events
	_players = players
	_sessions = sessions
	_alliances = alliances
	_profiles = profiles
	_nodes = nodes
	_chat = chat
	last_player = FakePlayer.new(pack, events)


## The first player gets what was prepared before anybody signed in.
func sign_in(request: Request, now_ms: int) -> Answer:
	var guest_secret: String = request.body.credential
	var is_new := guest_secret not in _players
	if is_new:
		var is_prepared := last_player not in _players.values()
		_players[guest_secret] = last_player if is_prepared else FakePlayer.new(_pack, _events)

	last_player = _players[guest_secret]
	return _sessions.sign_in(last_player, is_new, now_ms)


func list_bases(player: FakePlayer) -> Answer:
	var bases := [{"baseId": player.base.id}] if player.is_founded else []
	return Answer.of(FOUND, JSON.stringify({"bases": bases}))


## The engine does this in its maintenance. Here it is done when somebody asks for something. The
## base stays on the map, and nobody plays it any more. Until then it was in its alliance, so what
## happened at the nodes comes first.
func delete_due(now_ms: int) -> void:
	_nodes.settle_to(now_ms)
	for guest_secret: String in _players.keys():
		var player := _players[guest_secret]
		if not _sessions.is_deletion_due(player, now_ms):
			continue

		if player.is_founded:
			player.base = player.base.settled_to(now_ms)
			if _alliances.find_of(player.base.id):
				_alliances.leave(player.base.id, now_ms)
			_alliances.take_back(player.base.id)
			_profiles.reset(player.base.id)
			_chat.rename_author(player.base.id)
		_sessions.forget(player)
		_players.erase(guest_secret)
		if player == last_player:
			last_player = FakePlayer.new(_pack, _events)
