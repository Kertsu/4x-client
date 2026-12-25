extends RefCounted
## What players read on the fake server beside their base, with the engine's answers.

const Answer := preload("../connection/answer.gd")
const FakeAllianceViews := preload("fake_alliance_views.gd")
const FakeChat := preload("fake_chat.gd")
const FakeDrops := preload("fake_drops.gd")
const FakeEvents := preload("fake_events.gd")
const FakeMapView := preload("fake_map_view.gd")
const FakePlayer := preload("fake_player.gd")
const FakePrizes := preload("fake_prizes.gd")
const FakeProfiles := preload("fake_profiles.gd")
const FakeStore := preload("fake_store.gd")
const FakeStreak := preload("fake_streak.gd")
const FakeVip := preload("fake_vip.gd")
const JsonText := preload("../shared/json_text.gd")
const Pack := preload("../pack/pack.gd")
const Request := preload("../connection/request.gd")

const FOUND := 200
const NOT_FOUND := 404

var _pack: Pack
var _profiles: FakeProfiles
var _alliance_views: FakeAllianceViews
var _map_view: FakeMapView
var _events: FakeEvents
var _prizes: FakePrizes
var _store: FakeStore
var _drops: FakeDrops
var _chat: FakeChat


func _init(
	pack: Pack,
	profiles: FakeProfiles,
	alliance_views: FakeAllianceViews,
	map_view: FakeMapView,
	events: FakeEvents,
	prizes: FakePrizes,
	store: FakeStore,
	drops: FakeDrops,
	chat: FakeChat
) -> void:
	_pack = pack
	_profiles = profiles
	_alliance_views = alliance_views
	_map_view = map_view
	_events = events
	_prizes = prizes
	_store = store
	_drops = drops
	_chat = chat


## What every player gets the same answer about. Null when the request is for something else.
func show_to_everybody(request: Request, now_ms: int) -> Answer:
	if request.method != Request.GET:
		return null
	if request.path.begins_with("/map?"):
		return _map_view.answer(request.path.get_slice("?", 1), now_ms)
	if request.path.begins_with("/drops/"):
		return _drops.answer(request.path.trim_prefix("/drops/").uri_decode())
	if request.path.begins_with("/alliances/"):
		return _alliance_views.look_up(request.path.trim_prefix("/alliances/").uri_decode())
	if request.path.begins_with("/bases/") and request.path.ends_with("/profile"):
		return _show_profile(request.path.get_slice("/", 2))
	return null


## `steps` is the path under the base, empty for the base itself. Null for what is answered
## with the base.
func show_part(player: FakePlayer, steps: PackedStringArray, now_ms: int) -> Answer:
	var base := player.base.settled_to(now_ms)
	var where := "/".join(steps)
	var about_alliance := _alliance_views.answer(base.id, where, now_ms)
	if about_alliance:
		return about_alliance
	var about_chat := _chat.answer(base.id, where)
	if about_chat:
		return about_chat

	var part: Dictionary
	match where:
		"sign-in":
			part = FakeStreak.to_view(_pack, base, now_ms)
		"profile/unlocks":
			part = _profiles.unlocks_to_view(base.id)
		"vip":
			part = FakeVip.to_view(_pack, base, now_ms)
		"quests":
			# After this question the engine saves the base. Amounts are added up in other pieces
			# from there on, which can show in the last digit.
			player.base = base
			part = base.quests.to_view(base, now_ms)
		"reports":
			part = player.open_inbox(base)
		"events":
			part = _events.to_view(base, now_ms)
		"prizes":
			part = _prizes.to_view(base, now_ms)
		"store":
			part = _store.to_view(base, now_ms)
		"drops":
			return _give(_drops.counts_to_view(base))
		_:
			return null

	return _give(part)


func _show_profile(base_id: String) -> Answer:
	if not _profiles.has(base_id):
		var refusal := {"error": "NOT_FOUND", "message": "base not found"}
		return Answer.of(NOT_FOUND, JSON.stringify(refusal))

	return _give(_profiles.to_view(base_id))


## With every digit, like the engine.
func _give(content: Variant) -> Answer:
	return Answer.of(FOUND, JsonText.of(content, true))
