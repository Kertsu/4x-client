class_name FourXFakeServer
extends FourXConnection
## A server inside the game, to build and try screens without running 4x-engine.
##
## It keeps every player's base by the engine's rules, with what the client can do so far. Put it in
## the state you want to see, before or while playing: the client hears about it and reads the base
## again. Nothing is stored, so every run starts with a new base.
##
## Every [FourXClient] on it is a player with a base of their own. Calls that change a base, an
## order or a session, such as [method set_amount], act on the player who signed in last. Going on
## with a session that is still there doesn't count. Before anybody has signed in, they act on the
## next new player. The time and the connection, such as [method skip] and [member is_reachable],
## are the same for everybody.
##
## All of them stand on one map. [method add_player] puts somebody else there without a client.

const Clock := preload("../time/clock.gd")
const FakeAllianceOrders := preload("fake_alliance_orders.gd")
const FakeAllianceViews := preload("fake_alliance_views.gd")
const FakeAlliances := preload("fake_alliances.gd")
const FakeBase := preload("fake_base.gd")
const FakeBuildHelp := preload("fake_build_help.gd")
const FakeClaims := preload("fake_claims.gd")
const FakeContent := preload("fake_content.gd")
const FakeDispatch := preload("fake_dispatch.gd")
const FakeDrops := preload("fake_drops.gd")
const FakeEvents := preload("fake_events.gd")
const FakeFloor := preload("fake_floor.gd")
const FakeHealing := preload("fake_healing.gd")
const FakeItems := preload("fake_items.gd")
const FakeJobs := preload("fake_jobs.gd")
const FakeMap := preload("fake_map.gd")
const FakeMapView := preload("fake_map_view.gd")
const FakeNodes := preload("fake_nodes.gd")
const FakePlayer := preload("fake_player.gd")
const FakePrizes := preload("fake_prizes.gd")
const FakeProfiles := preload("fake_profiles.gd")
const FakeRankings := preload("fake_rankings.gd")
const FakeRetirement := preload("fake_retirement.gd")
const FakeSessions := preload("fake_sessions.gd")
const FakeSpawns := preload("fake_spawns.gd")
const FakeStore := preload("fake_store.gd")
const FakeStreak := preload("fake_streak.gd")
const FakeVip := preload("fake_vip.gd")
const Formation := preload("../base/formation.gd")
const FormationRules := preload("../formation/formation_rules.gd")
const GameDay := preload("../time/game_day.gd")
const JsonText := preload("../shared/json_text.gd")
const Mistakes := preload("mistakes.gd")
const Pack := preload("../pack/pack.gd")
const PackSource := preload("../pack/pack_source.gd")
const RoleRules := preload("../role/role_rules.gd")
const SystemClock := preload("../time/system_clock.gd")
const Uuid := preload("../shared/uuid.gd")

const MS_PER_SECOND := 1000

const CREATED := 201
const FOUND := 200
const BAD_REQUEST := 400
const FORBIDDEN := 403
const NOT_FOUND := 404
const CONFLICT := 409

## For [method add_player]: any place that is free.
const ANYWHERE := FakeMap.NOWHERE

## What the engine asks a client to wait when it is busy.
const BUSY_RETRY_AFTER := "2"

## While false, nothing that is sent gets an answer.
var is_reachable := true:
	set(value):
		is_reachable = value
		doorbell_rang.emit()

## While true, every request is sent back with the question to try again later.
var is_busy := false:
	set(value):
		is_busy = value
		doorbell_rang.emit()

## How long every answer takes.
var answer_delay_seconds := 0.0

var _pack: Pack
## What clients get of the pack.
var _content: FakeContent
var _floor := FakeFloor.new()
var _store: FakeStore
var _events := FakeEvents.new()
var _drops: FakeDrops
var _items: FakeItems
var _clock: Clock
## How far the server's time is ahead of the ticks of the clock.
var _ahead_of_ticks_ms: int

var _map: FakeMap
var _profiles: FakeProfiles
var _alliances: FakeAlliances
var _alliance_orders: FakeAllianceOrders
var _alliance_views: FakeAllianceViews
var _map_view: FakeMapView
## The hostile armies and the places to gather from, which belong to nobody.
var _spawns: FakeSpawns
var _nodes: FakeNodes
var _sessions := FakeSessions.new()
## Everybody who has signed in, by their secret.
var _players: Dictionary[String, FakePlayer] = {}
## Whom the calls act on: the one who signed in last, or the next new one, when nobody has or when
## the account of the last one was deleted.
var _last_player: FakePlayer
var _prizes := FakePrizes.new()
var _rankings := FakeRankings.new(_events, _players, _prizes)

var _is_next_answer_lost := false


## [param pack] is the pack to play with. A client with a [FourXPackFolder] needs the same one.
func _init(pack: PackSource, clock: Clock = null) -> void:
	_pack = Pack.new(pack)
	_profiles = FakeProfiles.new(_pack)
	_read(pack)

	_clock = clock if clock else SystemClock.new()
	_ahead_of_ticks_ms = _clock.wall_ms() - _clock.ticks_ms()
	FakeRetirement.note(_pack, null, _now_ms())
	_map = FakeMap.new(_pack.map)
	_spawns = FakeSpawns.new(_pack)
	_alliances = FakeAlliances.new(_pack, _profiles)
	_nodes = FakeNodes.new(_pack, _alliances.are_allied, _profiles.to_report)
	var build_help := FakeBuildHelp.new(_pack, _alliances, _find_player)
	_alliance_orders = FakeAllianceOrders.new(_pack, _alliances, build_help, _players)
	_alliance_views = FakeAllianceViews.new(_alliances, build_help)
	_map_view = FakeMapView.new(_pack, _map, _spawns, _nodes, _profiles)
	_last_player = FakePlayer.new(_pack, _events)


## It forgets everybody when the game is closed.
func address() -> String:
	return ""


func send(request: Request) -> Answer:
	if answer_delay_seconds > 0.0:
		var alarm := _clock.alarm_in(answer_delay_seconds)
		await alarm.rang
	if not is_reachable:
		return Answer.none()
	var too_old := _floor.find_refusal(request)
	if too_old:
		return _content.sign(too_old)
	if is_busy:
		var words := "the server is busy, try again"
		return _content.sign(_refuse(Answer.BUSY, "SERVER_BUSY", words, BUSY_RETRY_AFTER))

	var answer := _content.sign(_handle(request))
	if _is_next_answer_lost:
		_is_next_answer_lost = false
		return Answer.none()
	return answer


func set_amount(resource_id: String, amount: float) -> void:
	_change(func(base: FakeBase) -> void: base.amounts[resource_id] = amount)


## Fills every store to its limit.
func fill_storage() -> void:
	var resources := _base_now().to_state()
	for resource_id: String in _pack.resources:
		if not is_inf(resources.storage_of(resource_id)):
			set_amount(resource_id, resources.storage_of(resource_id))


## Of the first building of this kind, or of the one in [param slot]. It can also be a slot the pack
## doesn't have, as in a base from before the pack lost some.
func set_level(building_id: String, level: int, slot: int = 0) -> void:
	_change(func(base: FakeBase) -> void: base.set_level(building_id, slot, level))


func set_units(unit_id: String, count: int) -> void:
	_change(func(base: FakeBase) -> void: base.units[unit_id] = count)


## Saves [param army] as a formation, also when the player couldn't: with a unit that the pack has
## lost, or in a formation that the base has only while a perk lets another march leave.
func set_formation(slot: int, army: Dictionary[String, int]) -> void:
	_change(func(base: FakeBase) -> void: base.formations.set_army(slot, army))


## Lets a formation guard the base or not, also when the player couldn't, like
## [method set_formation].
func set_defending(slot: int, defends: bool) -> void:
	_change(func(base: FakeBase) -> void: base.formations.set_defending(slot, defends))


## Puts wounded units into the hospital, also more than it has room for. They aren't among those of
## [method set_units].
func set_wounded(unit_id: String, count: int) -> void:
	_change(func(base: FakeBase) -> void: base.wounded[unit_id] = count)


func set_items(item_id: String, count: int) -> void:
	_change(func(base: FakeBase) -> void: base.items[item_id] = count)


## Meets what an order needs, and adds the queues and marches this level gives, what it makes units
## stronger by and the room it makes in the hospital. What else the research improves isn't part of
## the fake server.
func set_research(research_id: String, level: int) -> void:
	_change(func(base: FakeBase) -> void: base.research[research_id] = level)


## Makes [param role_id] the player's role, also when they have one. Empty takes it away again.
func set_role(role_id: String) -> void:
	_change(func(base: FakeBase) -> void: base.role = role_id)


## Makes [param days] daily rewards in a row the player's streak, the last one claimed yesterday. So
## today's is waiting.
func set_streak(days: int) -> void:
	_change(
		func(base: FakeBase) -> void:
			base.streak = FakeStreak.new(days, _now_ms() - GameDay.MS_PER_DAY)
	)


## Puts the player on a VIP level, with [param more_points] beyond what it takes. Nothing counts it
## as a level that was reached here. Its daily reward waits, unless the player claimed one today.
func set_vip_level(level: int, more_points: int = 0) -> void:
	if level < 0 or level >= _pack.vip.levels.size():
		push_error("The fake server's pack has no VIP level %d." % level)
		return

	var points := _pack.vip.levels[level].points + more_points
	_change(func(base: FakeBase) -> void: base.vip_points = points)


## Puts a step of a quest that counts at [param points], until the quest starts over. What a step
## that asks for levels needs comes from [method set_level] and [method set_research].
func set_quest_points(quest_id: String, step: int, points: int) -> void:
	_change(func(base: FakeBase) -> void: base.quests.set_points(quest_id, step, points, _now_ms()))


## Lets the player have bought an offer [param count] times, until its limit starts over.
func set_purchases(offer_id: String, count: int) -> void:
	_change(func(base: FakeBase) -> void: _store.set_purchases(base, offer_id, count, _now_ms()))


## Puts an offer on sale in [param begins_in] seconds and ends it in [param ends_in] seconds,
## whatever the pack says. It is one store, so this is for every player.
func set_offer_times(offer_id: String, begins_in: float, ends_in: float = INF) -> void:
	_store.set_times(
		offer_id, _ms_in(begins_in), FakeStore.NEVER_MS if is_inf(ends_in) else _ms_in(ends_in)
	)
	doorbell_rang.emit()


## Lets an event of the pack begin in [param begins_in] seconds and end in [param ends_in] seconds,
## and gives its id. Without an end it runs for as long as the pack says. Both can be below 0, to
## see one that is under way or over. It is for every player. If the pack has no such event, or
## it would end before it begins, nothing begins and the id is empty.
func add_event(template_id: String, begins_in: float = 0.0, ends_in: float = INF) -> String:
	var template := _events.find_template(template_id)
	if not template:
		push_error("The fake server's pack has no event %s." % template_id)
		return ""
	if ends_in <= begins_in:
		push_error("The event %s has to end after it begins." % template_id)
		return ""

	var begins_ms := _ms_in(begins_in)
	var ends_ms := begins_ms + template.duration_seconds * MS_PER_SECOND
	if not is_inf(ends_in):
		ends_ms = _ms_in(ends_in)
	var event_id := _events.add(template, begins_ms, ends_ms)
	doorbell_rang.emit()
	return event_id


## Gives the player this many points in an event, by the id from [method add_event] or
## [member FourXEvent.id]. With a [param base_id] from [method add_player] or
## [member FourXMapBase.id], they are for that player, to fill a ranking without a second client.
## With as many points, whoever got them first comes first, so call [method skip] in between to
## decide that. A ranking that is final stays as it is.
func set_event_points(event_id: String, points: int, base_id: String = "") -> void:
	if not base_id or base_id == _last_player.base.id:
		_change(func(base: FakeBase) -> void: base.set_event_points(event_id, points, _now_ms()))
	elif _profiles.has(base_id) and _rankings.set_points(event_id, base_id, points, _now_ms()):
		doorbell_rang.emit()
	else:
		push_error("The fake server has no base %s or no event %s." % [base_id, event_id])


## Puts a report into the player's inbox that is dated now, and gives its id. It can be of any kind,
## such as [code]base.attacked[/code] or one that no engine has. [param payload] is what the engine
## would write about it. Nothing else happens to the base. Several at one moment come in any order,
## so call [method skip] in between to put them in one.
func add_report(kind: String, payload: Dictionary = {}) -> String:
	var report_id := Uuid.random()
	_change(
		func(base: FakeBase) -> void:
			base.reports.file(report_id, kind, _now_ms(), payload.duplicate(true))
	)
	return report_id


## Lets the player win a prize that is dated now, and gives its id. [param resources] and
## [param items] are what it holds, by their ids. It is gone in [param expires_in] seconds, or
## never. It is for a place in an event, or of another [param kind], also one that no engine has.
## [param details] is what the engine would write about it, see [member FourXPrize.details]. What
## you leave out for a place in an event is that of a first place in the first event of the pack.
## Several at one moment come in any order, so call [method skip] in between to put them in one.
func add_prize(
	resources: Dictionary[String, int],
	items: Dictionary[String, int] = {},
	expires_in: float = INF,
	kind: String = "event.ranked",
	details: Dictionary = {}
) -> String:
	var prize := FakePrizes.Prize.new()
	prize.kind = kind
	prize.details = details.duplicate(true)
	if kind == "event.ranked":
		var event_id := Uuid.random()
		prize.details.merge(FakePrizes.details_of(event_id, _events.first_template_id(), 1, 1))
	prize.reward.resources = resources.duplicate()
	prize.reward.items = items.duplicate()
	prize.won_ms = _now_ms()
	if not is_inf(expires_in):
		prize.expires_ms = _ms_in(expires_in)
	_prizes.add(_last_player.base.id, prize)
	doorbell_rang.emit()
	return prize.id


## Lets an upgrade to the next level end in [param seconds], without asking what it costs or needs.
## It is for the first building of this kind, or for the one in [param slot].
func add_build(building_id: String, seconds: float, slot: int = 0) -> void:
	_change(
		func(base: FakeBase) -> void:
			var level := base.to_state().level_at(building_id, slot, _now_ms()) + 1
			base.builds.append(
				FourXBuild.new(Uuid.random(), _ms_in(seconds), building_id, slot, level)
			)
	)


## Lets [param count] units be ready in [param seconds], without asking what they cost or need.
func add_training(unit_id: String, count: int, seconds: float) -> void:
	_change(
		func(base: FakeBase) -> void:
			base.trainings.append(FourXTraining.new(Uuid.random(), _ms_in(seconds), unit_id, count))
	)


## Lets [param count] more wounded units be well in [param seconds], without asking what it costs.
## Only one such job runs at a time, so while there is one, nothing happens.
func add_healing(unit_id: String, count: int, seconds: float) -> void:
	_change(FakeHealing.add.bind(unit_id, count, _ms_in(seconds), _now_ms()))


## Lets a research reach its next level in [param seconds], without asking what it costs or needs.
func add_research(research_id: String, seconds: float) -> void:
	_change(
		func(base: FakeBase) -> void:
			var level: int = base.research.get(research_id, 0) + 1
			base.researches.append(
				FourXResearch.new(Uuid.random(), _ms_in(seconds), research_id, level)
			)
	)


## Lets a perk work for [param seconds] from now on, without spending one. Like using it, this ends
## the one of its group.
func add_perk(item_id: String, seconds: float) -> void:
	_change(func(base: FakeBase) -> void: base.start_perk(item_id, _now_ms(), _ms_in(seconds)))


## Puts another player's base on the map, to see what a game shows of others, and gives its id. It
## only stands there. For a player who does something, connect a second [FourXClient].
##
## Without a [param base_name] it has the one the engine gives a new base. [param tile] is any tile
## of the place where it should stand. If that is taken or no place for a base, or the map is full,
## nobody comes and the id is empty.
func add_player(base_name: String = "", tile: Vector2i = ANYWHERE) -> String:
	var place := FakeMap.NOWHERE
	if tile != ANYWHERE:
		place = _map.take_at(tile)
	elif not _map.is_full():
		place = _map.take_any()
	if place == FakeMap.NOWHERE:
		push_error("The fake server has no place for %s." % (base_name if base_name else "a base"))
		return ""

	var base_id := Uuid.random()
	_profiles.add(base_id, base_name)
	_map_view.add_base(base_id, place)
	doorbell_rang.emit()
	return base_id


## Changes what a player shows of themselves, by the id from [method add_player] or
## [member FourXMapBase.id]. What is left out, they don't have. A picture or a frame that was locked
## for them is unlocked by it. [param alliance_tag] is for a base that is in no alliance. A member
## always has the tag of theirs, see [method add_alliance].
func set_profile(
	base_id: String,
	avatar: String,
	frame: String = "",
	motto: String = "",
	alliance_tag: String = ""
) -> void:
	if not _profiles.has(base_id):
		push_error("The fake server has no base %s." % base_id)
		return

	_nodes.settle_to(_now_ms())
	_profiles.dress(base_id, avatar, frame, motto, alliance_tag)
	doorbell_rang.emit()


## Lets the player with the base [param leader_id] found an alliance, and gives its id. The ids of
## bases are those from [method add_player] or [member FourXMapBase.id]. It asks for no wait, and
## whoever is in another alliance leaves that first. If the name or the tag is none that the server
## takes, nothing happens and the id is empty.
func add_alliance(
	leader_id: String, alliance_name: String, tag: String = "", description: String = ""
) -> String:
	if not _profiles.has(leader_id):
		push_error("The fake server has no base %s." % leader_id)
		return ""
	var problem := _alliances.problem_with(alliance_name, tag)
	if problem:
		push_error("The fake server refuses the alliance %s: %s." % [alliance_name, problem])
		return ""

	_nodes.settle_to(_now_ms())
	if _alliances.find_of(leader_id):
		_alliances.leave(leader_id, _now_ms())
	var alliance := _alliances.found(leader_id, alliance_name, tag, _now_ms())
	alliance.description = description
	doorbell_rang.emit()
	return alliance.id


## Puts a player into an alliance, by the id from [method add_alliance] or
## [member FourXAlliance.id], without asking anybody. Whoever is in another one leaves that first.
## With an empty [param alliance_id] they only leave theirs, as if somebody had put them out. A new
## member gets the lowest rank, see [method set_alliance_rank].
func set_alliance(base_id: String, alliance_id: String) -> void:
	_nodes.settle_to(_now_ms())
	var problem := _alliances.put(base_id, alliance_id, _now_ms())
	if problem:
		push_error(problem)
		return

	doorbell_rang.emit()


## Gives a member of an alliance a rank and a title, by the ids in the pack, without its leader.
## What is left out, they don't have, and an empty [param rank_id] is for a member from before the
## game had ranks. If the server would refuse the leader, nothing happens.
func set_alliance_rank(base_id: String, rank_id: String, title_id: String = "") -> void:
	var problem := _alliances.put_at_rank(base_id, rank_id, title_id, _now_ms())
	if problem:
		push_error("The fake server refuses %s the rank %s: %s." % [base_id, rank_id, problem])
		return

	doorbell_rang.emit()


## Lets a member write to everybody in their alliance, also one whose rank doesn't let them, by the
## ids that [method set_alliance] takes. If the server would refuse the text, or somebody in the
## alliance has written less than a minute ago, nothing happens. Call [method skip] in between to
## have several.
func add_announcement(base_id: String, text: String) -> void:
	var problem := _alliances.put_announcement(base_id, text, _now_ms())
	if problem:
		push_error("The fake server refuses the announcement of %s: %s." % [base_id, problem])
		return

	doorbell_rang.emit()


## Lets a player ask to join an alliance, by the ids that [method set_alliance] takes. They don't
## have to wait after leaving another. If they are in one, nothing happens.
func add_join_request(base_id: String, alliance_id: String) -> void:
	if not _profiles.has(base_id):
		push_error("The fake server has no base %s." % base_id)
		return
	if not _alliances.find(alliance_id):
		push_error("The fake server has no alliance %s." % alliance_id)
		return
	if _alliances.find_of(base_id):
		push_error("The base %s is in an alliance." % base_id)
		return

	_alliances.ask(base_id, alliance_id, _now_ms())
	doorbell_rang.emit()


## Lets a hostile army on the map be beaten, and be back in [param seconds].
func beat_spawn(spawn_id: String, seconds: float) -> void:
	_map_view.beat_spawn(spawn_id, _ms_in(seconds), _now_ms())
	doorbell_rang.emit()


## Leaves [param left] in a place to gather from. [param occupied_by] is the id of another base that
## is gathering there, or empty. It never leaves by itself, but it has no units there: a march of an
## ally finds the place taken, and anybody else's gets it for good, without a loss. For a march that
## fights, use [method add_march]. A march that is gathering there goes on, but leaves with what it
## has, as if it was called back, when another base gets the place. For a place that is empty and
## fills up again, use [method empty_node].
func set_node(node_id: String, left: float, occupied_by: String = "") -> void:
	_map_view.set_node(node_id, left, occupied_by, _now_ms())
	doorbell_rang.emit()


## Lets a march of another player get to a place to gather from in [param seconds], by the id from
## [method add_player]. It fights whoever is there, unless they are allies, and the winner gathers
## and leaves by the server's rules. So with many units it drives the player's march off, and with
## few it is beaten. Put it there first to let the player's march fight for the place. These units
## belong to no base, and nothing makes them stronger.
func add_march(
	base_id: String, node_id: String, army: Dictionary[String, int], seconds: float = 0.0
) -> void:
	_map_view.add_march(base_id, node_id, army, _ms_in(seconds), _now_ms())
	doorbell_rang.emit()


## Empties a place to gather from. It is full again in [param seconds]. A march that is gathering
## there leaves with what it has.
func empty_node(node_id: String, seconds: float) -> void:
	_map_view.empty_node(node_id, _ms_in(seconds), _now_ms())
	doorbell_rang.emit()


## Moves the server's time on, as if the phone had been asleep for that long. After 15 days, an
## account that was waiting to be deleted is gone.
func skip(seconds: float) -> void:
	var since_ms := _now_ms()
	_ahead_of_ticks_ms += int(seconds * MS_PER_SECOND)
	_rankings.finish_due(_now_ms(), since_ms)
	_delete_due_accounts()
	doorbell_rang.emit()


## Goes on with a newer pack, like an engine that is started again. A client with a
## [FourXServerPack] changes to it soon, see [signal FourXClient.pack_changed]. Every base stays as
## it is, and has nothing of what is new. The engine only takes a pack that has every id, level and
## slot of the one before, so give this no other one either. Offers begin and end when the new pack
## says so, also after [method set_offer_times]. A quest that it takes out counts nothing from now
## on.
func update_pack(pack: PackSource) -> void:
	var newer := Pack.new(pack)
	FakeRetirement.note(newer, _pack, _now_ms())
	_pack.replace_with(newer)
	_read(pack)
	_map.open(_pack.map)
	for player: FakePlayer in [_last_player] + _players.values():
		player.base.add_new(player.is_founded)
	doorbell_rang.emit()


## Refuses every app on [param platform] that is older than [param version] from now on. The
## platforms are those of [FourXApp] but [constant FourXApp.OTHER], and an empty [param version]
## lets every app in again. A game on a computer has to say that it is another one, see [member
## FourXClient.app]. The pack's [code]minClientVersion[/code] says the same, and [method
## update_pack] goes back to that.
func set_min_version(platform: String, version: String) -> void:
	var problem := _floor.put(platform, version)
	if problem:
		push_error("The fake server can't ask for this app: %s." % problem)
		return

	doorbell_rang.emit()


## The next request still runs, whoever sends it, but its answer gets lost on the way back.
func lose_next_answer() -> void:
	_is_next_answer_lost = true


## Refuses the player's next order with [param code], to see what a screen makes of it.
func refuse_next_order(code: String) -> void:
	_last_player.next_refusal = code


## Lets the player's next roll with this item give [param entry_id] of its table in the pack's
## [code]drops.json[/code], and not chance. Called again, it decides the roll after that. It goes
## before a guarantee, which counts the roll like any other.
func decide_next_roll(item_id: String, entry_id: String) -> void:
	if not _drops.can_give(item_id, entry_id):
		push_error("The fake server's pack has no %s to come out of %s." % [entry_id, item_id])
		return

	_last_player.decide_next_roll(item_id, entry_id)


## Ends the player's session for one of the engine's reasons. By default they continued on another
## phone.
func end_session(reason: String = "signed-in-elsewhere") -> void:
	_sessions.end(_last_player, reason)
	doorbell_rang.emit()


## Takes from the pack what isn't in `_pack`.
func _read(pack: PackSource) -> void:
	var problems := _pack.problems.duplicate()
	_store = FakeStore.new(_pack, pack, problems)
	_events.read(pack, problems)
	_drops = FakeDrops.new(pack, problems)
	_items = FakeItems.new(_pack, _profiles, _drops)
	_content = FakeContent.new(pack)
	_floor.read(_content.min_versions, problems)
	for problem: String in problems:
		push_error("The fake server can't read the pack: %s" % problem)


func _now_ms() -> int:
	return _clock.ticks_ms() + _ahead_of_ticks_ms


func _ms_in(seconds: float) -> int:
	return _now_ms() + int(seconds * MS_PER_SECOND)


## The base of the player whom the calls act on. Time stands still for one that isn't founded yet.
func _base_now() -> FakeBase:
	var base := _last_player.base
	return base.settled_to(_now_ms()) if _last_player.is_founded else base


func _change(change: Callable) -> void:
	var base := _base_now()
	change.call(base)
	_last_player.base = base
	doorbell_rang.emit()


func _handle(request: Request) -> Answer:
	_rankings.finish_due(_now_ms())
	_delete_due_accounts()
	if request.path == "/auth/sign-in":
		return _sign_in(request)
	if request.path == "/auth/refresh":
		var refresh_token: String = request.body.refreshToken
		return _sessions.refresh(refresh_token, _now_ms())

	var refusal := _sessions.find_refusal(request.token, _now_ms())
	var content := _content.find_answer(request.path, refusal)
	if content:
		return content
	if refusal:
		return refusal
	var player := _sessions.get_player(request.token)
	var shown := _show_to_everybody(request)
	if not shown:
		shown = _rankings.answer(player, request, _now_ms())

	return shown if shown else _handle_player(player, request)


## What every player gets the same answer about. Null when the request is for something else.
func _show_to_everybody(request: Request) -> Answer:
	if request.method != Request.GET:
		return null
	if request.path.begins_with("/map?"):
		return _map_view.answer(request.path.get_slice("?", 1), _now_ms())
	if request.path.begins_with("/drops/"):
		return _drops.answer(request.path.trim_prefix("/drops/").uri_decode())
	if request.path.begins_with("/alliances/"):
		return _alliance_views.look_up(request.path.trim_prefix("/alliances/").uri_decode())
	if request.path.begins_with("/bases/") and request.path.ends_with("/profile"):
		return _show_profile(request.path.get_slice("/", 2))
	return null


func _handle_player(player: FakePlayer, request: Request) -> Answer:
	var steps := request.path.split("/", false)
	if request.method == Request.POST and request.path == "/bases":
		return _found_base(player, request)
	if request.path == "/accounts/me/bases":
		return _list_bases(player)
	if request.path in ["/accounts/me", "/accounts/me/deletion"]:
		var refusal := _refuse_on_request(player) if request.is_action() else null
		return refusal if refusal else _sessions.answer_about_account(player, request, _now_ms())
	if (
		steps.size() < 2
		or steps[0] != "bases"
		or steps[1] != player.base.id
		or not player.is_founded
	):
		return _refuse(NOT_FOUND, "NOT_FOUND", "base not found")
	if request.method == Request.GET:
		return _show_part(player, steps.slice(2))

	return _take_order(player, request, steps.slice(2))


func _show_profile(base_id: String) -> Answer:
	if not _profiles.has(base_id):
		return _refuse(NOT_FOUND, "NOT_FOUND", "base not found")

	return _give(_profiles.to_view(base_id))


## `steps` is the path under the base, empty for the base itself.
func _show_part(player: FakePlayer, steps: PackedStringArray) -> Answer:
	var base := player.base.settled_to(_now_ms())
	var where := "/".join(steps)
	var about_alliance := _alliance_views.answer(base.id, where, _now_ms())
	if about_alliance:
		return about_alliance

	var part: Dictionary
	match where:
		"sign-in":
			part = FakeStreak.to_view(_pack, base, _now_ms())
		"profile/unlocks":
			part = _profiles.unlocks_to_view(base.id)
		"vip":
			part = FakeVip.to_view(_pack, base, _now_ms())
		"quests":
			# After this question the engine saves the base. Amounts are added up in other pieces
			# from there on, which can show in the last digit.
			player.base = base
			part = base.quests.to_view(base, _now_ms())
		"reports":
			part = player.open_inbox(base)
		"events":
			part = _events.to_view(base, _now_ms())
		"prizes":
			part = _prizes.to_view(base, _now_ms())
		"store":
			part = _store.to_view(base, _now_ms())
		"drops":
			return _give(_drops.counts_to_view(base))
		_:
			return _show(FOUND, base)

	return _give(part)


## The engine does this in its maintenance. Here it is done when somebody asks for something. The
## base stays on the map, and nobody plays it any more. Until then it was in its alliance, so what
## happened at the nodes comes first.
func _delete_due_accounts() -> void:
	_nodes.settle_to(_now_ms())
	for guest_secret: String in _players.keys():
		var player := _players[guest_secret]
		if not _sessions.is_deletion_due(player, _now_ms()):
			continue

		if player.is_founded:
			player.base = player.base.settled_to(_now_ms())
			if _alliances.find_of(player.base.id):
				_alliances.leave(player.base.id, _now_ms())
			_alliances.take_back(player.base.id)
			_profiles.reset(player.base.id)
		_sessions.forget(player)
		_players.erase(guest_secret)
		if player == _last_player:
			_last_player = FakePlayer.new(_pack, _events)


## The first player gets what was prepared before anybody signed in.
func _sign_in(request: Request) -> Answer:
	var guest_secret: String = request.body.credential
	var is_new := guest_secret not in _players
	if is_new:
		var is_prepared := _last_player not in _players.values()
		_players[guest_secret] = _last_player if is_prepared else FakePlayer.new(_pack, _events)

	_last_player = _players[guest_secret]
	return _sessions.sign_in(_last_player, is_new, _now_ms())


func _found_base(player: FakePlayer, request: Request) -> Answer:
	if request.key in player.done_keys:
		return _show_base(CREATED, player.base)
	# In this order, like the engine.
	if _map.is_full():
		return _refuse(CONFLICT, "MAP_FULL", "no room for another base")
	if player.is_founded:
		return _refuse(CONFLICT, "BASE_LIMIT_REACHED", "this account already has a base")

	player.is_founded = true
	player.base = player.base.founded_at(_now_ms(), _map.world_id, _map.take_any(), _spawns, _nodes)
	_profiles.add(player.base.id)
	_map_view.add_base(player.base.id, player.base.tile)
	player.done_keys.append(request.key)
	return _show_base(CREATED, player.base)


func _list_bases(player: FakePlayer) -> Answer:
	var bases := [{"baseId": player.base.id}] if player.is_founded else []
	return Answer.of(FOUND, JSON.stringify({"bases": bases}))


## Null for a base that nobody plays.
func _find_player(base_id: String) -> FakePlayer:
	for player: FakePlayer in _players.values():
		if player.base.id == base_id:
			return player
	return null


## `steps` is the path under the base.
func _take_order(player: FakePlayer, request: Request, steps: PackedStringArray) -> Answer:
	var order := steps[0]
	var is_recall := order == "marches" and steps.size() > 1
	var is_change := is_recall or order in ["formations", "items", "role", "store", "vip"]
	var done := FOUND if is_change else CREATED
	if request.key in player.results:
		return _give(player.results[request.key], _status_after(steps))
	if request.key in player.done_keys:
		return _show(done, player.base.settled_to(_now_ms()), player.opened_with(request.key))
	var refusal := _refuse_on_request(player)
	if refusal:
		return refusal

	var settled := player.base.settled_to(_now_ms())
	var body: Dictionary = request.body if request.body else {}
	match order:
		"builds", "training", "heal", "research":
			var missing := FakeJobs.start(order, _pack, settled, body, _now_ms())
			refusal = _refuse_for(missing) if missing else null
		"marches":
			if is_recall:
				refusal = _recall(settled, steps[1])
			else:
				refusal = _send(settled, body)
		"formations" when request.method == Request.PUT and steps.size() == 2:
			refusal = _save_formation(settled, steps[1], body)
		"items":
			refusal = _items.use(player, settled, steps[1], request, _now_ms())
		"role":
			var role_id: String = body.roleId
			refusal = _choose_role(settled, role_id)
		"profile":
			refusal = _change_profile(player, settled, body, request.key)
		"alliance" when _alliance_orders.has(request, steps):
			refusal = _alliance_orders.take(player, request, steps, _now_ms())
		"sign-in":
			refusal = FakeClaims.claim_daily_reward(_pack, player, settled, request.key, _now_ms())
		"vip" when steps.slice(1) == PackedStringArray(["daily"]):
			refusal = FakeClaims.claim_vip_reward(_pack, settled, _now_ms())
		"quests":
			refusal = FakeClaims.claim_quest(player, settled, request, _now_ms())
		"events":
			refusal = player.claim_event(_events, settled, request, _now_ms())
		"prizes":
			refusal = _prizes.claim(player, settled, request, _now_ms())
		"store":
			refusal = _sell(settled, steps[1].uri_decode())
		"reports" when steps.size() == 2 and steps[1] == "read":
			if not player.mark_reports_read(settled, request):
				refusal = _refuse(BAD_REQUEST, "BAD_REQUEST", "refused for the reports")
		_:
			refusal = _refuse(
				NOT_FOUND, "Not Found", "Route %s:%s not found" % [request.method, request.path]
			)
	if refusal:
		return refusal

	# These are no part of the base, so the engine doesn't save the base with them.
	if order not in ["alliance", "reports"]:
		player.base = settled
	player.done_keys.append(request.key)
	if request.key in player.results:
		return _give(player.results[request.key], _status_after(steps))
	# Like the engine, it shows a job that takes no time as one that ends right now.
	return _show(done, settled, player.opened_with(request.key))


## How the engine says that an order has worked whose answer isn't the base.
func _status_after(steps: PackedStringArray) -> int:
	if "/".join(steps) in ["alliance", "alliance/announcements", "alliance/build-help"]:
		return CREATED
	return Answer.NO_CONTENT if steps[-1] == "help" else FOUND


## Null unless `refuse_next_order` was called.
func _refuse_on_request(player: FakePlayer) -> Answer:
	if not player.next_refusal:
		return null

	var code := player.next_refusal
	player.next_refusal = ""
	return _refuse(CONFLICT, code, "refused on request")


## Null when it has left.
func _send(base: FakeBase, body: Dictionary) -> Answer:
	var missing := FakeDispatch.send(_pack, base, body, _now_ms())
	return null if missing.is_empty() else _refuse_for(missing[0])


## Null when it has turned around.
func _recall(base: FakeBase, march_id: String) -> Answer:
	var march := base.find_march(march_id)
	if not march:
		return _refuse(NOT_FOUND, "NOT_FOUND", "march not found")
	if march.outcome:
		return _refuse(CONFLICT, "MARCH_NOT_RECALLABLE", "the march has arrived")

	base.recall(march)
	return null


## Null when it is saved.
func _save_formation(base: FakeBase, slot_text: String, body: Dictionary) -> Answer:
	var is_whole: bool = body.get("army") is Dictionary and body.get("defends") is bool
	if not slot_text.is_valid_int() or not is_whole:
		return _refuse(BAD_REQUEST, "BAD_REQUEST", "refused for the formation")

	var slot := slot_text.to_int()
	var units: Dictionary = body.army
	var defends: bool = body.defends
	var army: Dictionary[String, int] = {}
	army.assign(units)
	var missing := FormationRules.missing(_pack, base.to_state(), slot, army, _now_ms())
	if not missing.is_empty():
		return _refuse_for(missing[0])

	base.formations.save(slot, Formation.new(army, defends), base.march_limit())
	return null


## Null when it is the player's.
func _choose_role(base: FakeBase, role_id: String) -> Answer:
	var missing := RoleRules.missing(_pack, base.to_state(), role_id)
	if not missing.is_empty():
		return _refuse_for(missing[0])

	base.role = role_id
	return null


## Null when it was changed.
func _change_profile(
	player: FakePlayer, base: FakeBase, changes: Dictionary, key: String
) -> Answer:
	var problem := _profiles.change(base, changes, _now_ms())
	if problem:
		var status := BAD_REQUEST
		if problem in ["RENAME_NOT_ALLOWED", "COSMETIC_LOCKED"]:
			status = FORBIDDEN
		elif (
			problem
			in ["RENAME_COOLDOWN", "INSUFFICIENT_RESOURCES", "INSUFFICIENT_ITEMS", "NAME_TAKEN"]
		):
			status = CONFLICT
		return _refuse(status, problem, "refused for the profile")

	player.results[key] = _profiles.to_view(base.id)
	return null


## Null when it was bought.
func _sell(base: FakeBase, offer_id: String) -> Answer:
	var problem := _store.problem(base, offer_id, _now_ms())
	if problem:
		var statuses := {"UNKNOWN_OFFER": BAD_REQUEST, "OFFER_LOCKED": FORBIDDEN}
		var status: int = statuses.get(problem, CONFLICT)
		return _refuse(status, problem, "refused for %s" % offer_id)

	_store.sell(base, offer_id, _now_ms())
	return null


## With every digit, like the engine. What a store took can be a hair less than a whole number.
func _give(content: Variant, status: int = FOUND) -> Answer:
	return Answer.of(status, JsonText.of(content, true))


func _show_base(status: int, base: FakeBase) -> Answer:
	return _show(status, base.settled_to(_now_ms()))


## `opened` is what came out of an item, which the engine shows beside the base.
func _show(status: int, base: FakeBase, opened: Dictionary = {}) -> Answer:
	var prizes := {"unclaimedPrizes": _prizes.count(base.id, _now_ms())}
	return _give(base.to_view().merged(prizes).merged(opened), status)


func _refuse_for(missing: FourXMissing) -> Answer:
	var status := BAD_REQUEST if missing.reason in Mistakes.REASONS else CONFLICT
	return _refuse(status, missing.reason, "refused for %s" % missing.id)


func _refuse(status: int, code: String, message: String, retry_after: String = "") -> Answer:
	return Answer.of(status, JSON.stringify({"error": code, "message": message}), retry_after)
