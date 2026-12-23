extends Control
## A map to drag around: the player's base, other players, hostile armies and places to gather from.
## Tap an army to send guards against it, or a place to gather from, and watch them walk. Let
## somebody else come and fight for that place. Save how many go as a formation, send that with one
## tap, and let it guard the base.
##
## Like the base screen it uses only the add-on's public classes. The rows of buttons at the top
## aren't part of a game. They put the fake server in the states a map can be in.

const MapView := preload("map_view.gd")
const FormationRow := preload("formation_row.gd")
const MarchRow := preload("march_row.gd")

const PACK_FOLDER := "res://samples/map_screen/pack"

const FAKE_SERVER := 0

## Enough on the fake server to see the map come in.
const ANSWER_DELAY_SECONDS := 0.2
const NEIGHBOURS := 60
const SECONDS_UNTIL_BACK := 15.0
const GUARDS_AT_FIRST := 30

const UNIT := "guard"

const REPORT_LINES := 3

## What the clock changes, such as an army that comes back, shows by asking again.
const SECONDS_BETWEEN_REDRAWS := 0.25

var _client: FourXClient
## Null on the real engine.
var _fake: FourXFakeServer
## The base of the neighbour on it who comes to fight.
var _rival := ""
## What the player looks at more closely.
var _chosen_tile := Vector2i.ZERO
## The army or the node there. Both are empty when it is something else.
var _chosen_spawn := ""
var _chosen_node := ""

@onready var _server: OptionButton = %Server
@onready var _new_player: Button = %NewPlayer
@onready var _engine: Control = %Engine
@onready var _address: LineEdit = %Address
@onready var _connect: Button = %Connect
@onready var _states: Control = %States
@onready var _no_connection: CheckBox = %NoConnection
@onready var _add_player: Button = %AddPlayer
@onready var _beat_army: Button = %BeatArmy
@onready var _gather: Button = %Gather
@onready var _fight: Button = %Fight
@onready var _empty_place: Button = %EmptyPlace
@onready var _status: Label = %Status
@onready var _home: Button = %Home
@onready var _map: MapView = %Map
@onready var _details: Label = %Details
@onready var _guards: SpinBox = %Guards
@onready var _send: Button = %Send
@onready var _train: Button = %Train
@onready var _missing: Label = %Missing
@onready var _formations: Control = %Formations
@onready var _garrison: Label = %Garrison
@onready var _marches: Control = %Marches
@onready var _news: Label = %News
@onready var _reports: Label = %Reports


func _ready() -> void:
	var redraw := Timer.new()
	redraw.wait_time = SECONDS_BETWEEN_REDRAWS
	redraw.autostart = true
	redraw.timeout.connect(_redraw)
	add_child(redraw)

	_server.item_selected.connect(_choose)
	_new_player.pressed.connect(_play_as_new_player)
	_address.text_submitted.connect(_choose_engine.unbind(1))
	_connect.pressed.connect(_choose_engine)
	_home.pressed.connect(func() -> void: _map.go_to(_client.map.home()))
	_map.tapped.connect(_look_closer)
	_guards.value_changed.connect(_redraw.unbind(1))
	_send.pressed.connect(_send_guards)
	_train.pressed.connect(_train_guards)

	_no_connection.toggled.connect(func(is_on: bool) -> void: _fake.is_reachable = not is_on)
	_add_player.pressed.connect(func() -> void: _fake.add_player("Newcomer"))
	_beat_army.pressed.connect(_beat_an_army)
	_gather.pressed.connect(_let_somebody_gather)
	_fight.pressed.connect(_let_somebody_fight)
	_empty_place.pressed.connect(_empty_a_place)
	_server.select(FAKE_SERVER)
	_choose(FAKE_SERVER)


func _choose(server: int) -> void:
	_states.visible = server == FAKE_SERVER
	_engine.visible = server != FAKE_SERVER
	if server != FAKE_SERVER:
		_choose_engine()
		return

	_fake = FourXFakeServer.new(FourXPackFolder.new(PACK_FOLDER))
	_fake.answer_delay_seconds = ANSWER_DELAY_SECONDS
	for index: int in NEIGHBOURS:
		_rival = _fake.add_player()
	_fake.set_units(UNIT, GUARDS_AT_FIRST)
	_no_connection.set_pressed_no_signal(false)
	_play_on(_fake)


func _choose_engine() -> void:
	_fake = null
	_play_on(FourXHttpConnection.new(_address.text))


func _play_on(connection: FourXConnection) -> void:
	_map.client = null
	if _client:
		_client.queue_free()
	_client = FourXClient.new(connection, FourXPackFolder.new(PACK_FOLDER))
	add_child(_client)
	_client.map.changed.connect(_redraw)
	_client.marches.changed.connect(_redraw)
	_client.formations.changed.connect(_redraw)
	_client.reports.changed.connect(_redraw)
	_client.marches.arrived.connect(_tell_arrived)
	_client.marches.gathered.connect(_tell_gathered)
	_client.marches.returned.connect(_tell_returned)
	_client.session_ended.connect(_on_session_ended)

	@warning_ignore("missing_await")
	_sign_in()


func _play_as_new_player() -> void:
	_client.sign_out()

	@warning_ignore("missing_await")
	_sign_in()


func _sign_in() -> void:
	_map.client = null
	_map.queue_redraw()
	_details.text = ""
	_missing.text = ""
	_news.text = ""
	_reports.text = ""
	_garrison.text = ""
	_show_marches([])
	_show_formations(0)
	_status.text = "Signing in…"

	var client := _client
	var result := await client.sign_in()
	if client != _client:
		return
	if not result.ok:
		_status.text = "Can't sign in: %s" % result.reason
		return

	_map.client = client
	_look_closer(client.map.home().position)
	_map.go_to(client.map.home())


func _on_session_ended(reason: String) -> void:
	_map.client = null
	_map.queue_redraw()
	_show_marches([])
	_show_formations(0)
	_garrison.text = ""
	_status.text = "You were signed out: %s" % reason


func _redraw() -> void:
	if not _map.client:
		return

	_map.queue_redraw()
	if not _client.is_online():
		_status.text = "No connection. Trying again…"
	elif _client.map.is_known(_map.area()):
		_status.text = "Bases here: %d" % _client.map.bases_in(_map.area()).size()
	else:
		_status.text = "Reading the map…"
	_details.text = _describe(Rect2i(_chosen_tile, Vector2i.ONE))
	_show_marches(_client.marches.all())
	_show_reports()
	_show_what_is_missing()
	_show_formations(_client.formations.all().size())
	_garrison.text = _describe_garrison()


func _look_closer(tile: Vector2i) -> void:
	_chosen_tile = tile
	_redraw()


## What stands on a tile, or that nothing does.
func _describe(tile: Rect2i) -> String:
	for base: FourXMapBase in _client.map.bases_in(tile):
		return "%s%s, avatar %s" % [base.name, " (you)" if base.is_own else "", base.avatar]
	for spawn: FourXMapSpawn in _client.map.spawns_in(tile):
		var state := (
			"Here now" if spawn.is_there else "Back in %d s" % ceili(spawn.seconds_until_back)
		)
		var promise := "The winner gets %s." % spawn.reward.resources
		if spawn.is_rally_only:
			promise = "Only a rally can fight it."
		return (
			"%s level %d: %s. %s. %s"
			% [spawn.encounter_id, spawn.level, spawn.army, state, promise]
		)
	for node: FourXMapNode in _client.map.nodes_in(tile):
		var state := "Nobody is there"
		if node.occupied_by:
			state = "Your guards are gathering" if _gathers_at(node.id) else "Somebody is gathering"
		elif node.left == 0:
			state = "Full again in %d s" % ceili(node.seconds_until_full)
		return (
			"%s level %d: %d of %d. %s."
			% [node.resource_id, node.level, node.left, node.amount, state]
		)
	return "Nothing at %s" % tile.position


func _gathers_at(node_id: String) -> bool:
	return _client.marches.all().any(
		func(march: FourXMarch) -> bool:
			return march.node_id == node_id and march.phase == FourXMarch.GATHERING
	)


func _show_what_is_missing() -> void:
	_chosen_spawn = ""
	for spawn: FourXMapSpawn in _client.map.spawns_in(Rect2i(_chosen_tile, Vector2i.ONE)):
		_chosen_spawn = spawn.id
	_chosen_node = ""
	for node: FourXMapNode in _client.map.nodes_in(Rect2i(_chosen_tile, Vector2i.ONE)):
		_chosen_node = node.id
	_send.disabled = not _has_target()

	var at_home := "%d guards at home." % _client.units_of(UNIT)
	if not _has_target():
		_missing.text = "%s Tap an army or a place to gather from to send some there." % at_home
		return

	var entries := (
		_client.marches.missing_for_node(_chosen_node, _army())
		if _chosen_node
		else _client.marches.missing_for_spawn(_chosen_spawn, _army())
	)
	var lacks := PackedStringArray()
	for missing: FourXMissing in entries:
		lacks.append(missing.reason)
	if _chosen_node:
		at_home += " Those you send can carry %d." % _client.marches.capacity_of(_army())
	var way := _client.marches.travel_seconds(_chosen_tile)
	_missing.text = (
		"%s %d s to get there. Missing: %s"
		% [at_home, way, ", ".join(lacks) if lacks else "nothing"]
	)


func _has_target() -> bool:
	return not _chosen_spawn.is_empty() or not _chosen_node.is_empty()


## One row for each. A perk or a building can change how many there are.
func _show_formations(count: int) -> void:
	while _formations.get_child_count() > count:
		var spare := _formations.get_child(-1)
		_formations.remove_child(spare)
		spare.queue_free()
	while _formations.get_child_count() < count:
		var slot := _formations.get_child_count()
		var added := FormationRow.new(_client, slot)
		added.save_pressed.connect(_save_formation.bind(slot))
		added.send_pressed.connect(_send_formation.bind(slot))
		added.guard_toggled.connect(_let_guard.bind(slot))
		_formations.add_child(added)

	for row: FormationRow in _formations.get_children():
		row.redraw(_has_target())


## Who would defend the base, or why nobody would.
func _describe_garrison() -> String:
	var garrison := _client.formations.garrison()
	if garrison:
		return "Garrison: %s" % garrison
	for slot: int in _client.formations.all().size():
		if _client.formations.is_defending(slot):
			return "Garrison: nobody of those who guard the base is at home"
	return "Garrison: nobody, because no formation guards the base"


## One row for every march that isn't home, oldest first.
func _show_marches(marches: Array[FourXMarch]) -> void:
	var out: Array[FourXMarch] = marches.filter(
		func(march: FourXMarch) -> bool: return march.phase != FourXMarch.HOME
	)
	while _marches.get_child_count() > out.size():
		var spare := _marches.get_child(-1)
		_marches.remove_child(spare)
		spare.queue_free()
	while _marches.get_child_count() < out.size():
		var added := MarchRow.new(_client)
		added.refused.connect(_tell)
		_marches.add_child(added)

	for index: int in out.size():
		var row: MarchRow = _marches.get_child(index)
		row.redraw(out[index])


## What the last marches really brought home, the newest first.
func _show_reports() -> void:
	var lines := PackedStringArray()
	for report: FourXReport in _client.reports.all():
		if report is FourXMarchReport:
			var march: FourXMarchReport = report
			lines.append(_describe_report(march))
	_reports.text = "\n".join(lines.slice(0, REPORT_LINES))


func _describe_report(report: FourXMarchReport) -> String:
	var fallen := "lost %s, beat %s" % [report.losses, report.enemy_losses]
	if not report.wounded.is_empty():
		fallen = (
			"lost %s (only wounded: %s), beat %s"
			% [report.losses, report.wounded, report.enemy_losses]
		)
	return (
		"Report: %s %s, %s, brought %s"
		% [report.spawn_id, report.outcome, fallen, report.reward.resources]
	)


## The button also works while something is missing, so you can see how the server refuses it.
func _send_guards() -> void:
	await _send_army(_army())


func _send_formation(slot: int) -> void:
	await _send_army(_client.formations.units_at_home_for(slot))


func _save_formation(slot: int) -> void:
	var result := await _client.formations.set_army(slot, _army())
	_tell("Saved" if result.ok else "Can't save it: %s" % result.reason)


func _let_guard(is_on: bool, slot: int) -> void:
	var result := await _client.formations.set_defending(slot, is_on)
	_tell("Saved" if result.ok else "Can't change it: %s" % result.reason)


func _send_army(army: Dictionary[String, int]) -> void:
	var result: FourXResult
	if _chosen_node:
		result = await _client.marches.send_to_node(_chosen_node, army)
	else:
		result = await _client.marches.send_to_spawn(_chosen_spawn, army)
	if not result.ok:
		_tell("The guards can't leave: %s" % result.reason)


func _train_guards() -> void:
	var result := await _client.train(UNIT, int(_guards.value))
	_tell("Training" if result.ok else "Can't train: %s" % result.reason)


func _army() -> Dictionary[String, int]:
	return {UNIT: int(_guards.value)}


func _tell_arrived(march: FourXMarch) -> void:
	_tell(_how_it_went(march))


func _tell_gathered(march: FourXMarch) -> void:
	if march.losses == march.army:
		_tell("%s: somebody else has beaten all your guards" % march.node_id)
		return
	var lost: int = march.losses.get(UNIT, 0)
	var fallen := ", %d lost in a fight" % lost if lost else ""
	_tell("%s: on the way home with %s%s" % [march.node_id, march.reward.resources, fallen])


## After a sleep it comes right after the others, so it says everything.
func _tell_returned(march: FourXMarch) -> void:
	var gains := "back home with %s" % march.reward.resources
	if march.losses == march.army:
		gains = "nobody came home"
	_tell("%s, %s" % [_how_it_went(march), gains])


func _how_it_went(march: FourXMarch) -> String:
	var target := march.node_id if march.node_id else march.spawn_id
	var how := march.outcome if march.outcome else march.phase
	var lost: int = march.losses.get(UNIT, 0)
	if march.node_id and not lost:
		return "%s: %s" % [target, how]
	return "%s: %s, %d guards lost" % [target, how, lost]


func _tell(text: String) -> void:
	_news.text = text


func _beat_an_army() -> void:
	for spawn: FourXMapSpawn in _client.map.spawns_in(_map.area()):
		if spawn.is_there:
			_fake.beat_spawn(spawn.id, SECONDS_UNTIL_BACK)
			_look_closer(spawn.tile)
			return


func _let_somebody_gather() -> void:
	var others := _client.map.bases_in(_map.area()).filter(
		func(base: FourXMapBase) -> bool: return not base.is_own
	)
	for node: FourXMapNode in _client.map.nodes_in(_map.area()):
		if node.left > 0 and not node.occupied_by and not others.is_empty():
			var other: FourXMapBase = others[0]
			_fake.set_node(node.id, node.left / 2.0, other.id)
			_look_closer(node.tile)
			return


## They come to the place the player looks at, or else to where guards of the player gather. When
## nobody is there, they gather, and the player can send some against them.
func _let_somebody_fight() -> void:
	var node_id := _chosen_node
	for march: FourXMarch in _client.marches.all():
		if not node_id and march.phase == FourXMarch.GATHERING:
			node_id = march.node_id
	if node_id:
		_fake.add_march(_rival, node_id, _army())
	else:
		_tell("Tap a place to gather from first")


func _empty_a_place() -> void:
	for node: FourXMapNode in _client.map.nodes_in(_map.area()):
		if node.left > 0:
			_fake.empty_node(node.id, SECONDS_UNTIL_BACK)
			_look_closer(node.tile)
			return
