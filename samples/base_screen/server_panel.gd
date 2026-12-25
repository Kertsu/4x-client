extends VBoxContainer
## Picks the server behind the screen, and puts the fake one in the states a player can run into.

## `pack` has the one that the game comes with. `is_old` says that the server has another one.
signal server_chosen(connection: FourXConnection, pack: FourXServerPack, is_old: bool)
signal new_player_pressed
## The player wants to be in an alliance, or out of it.
signal alliance_pressed

const PACK_FOLDER := "res://samples/base_screen/pack"
## Of a game that wasn't updated for a while. It has less in it, and a guard costs more.
const OLD_PACK_FOLDER := "res://samples/base_screen/old_pack"

const FAKE_SERVER := 0
const REAL_ENGINE := 1

const PricierPack := preload("pricier_pack.gd")
const SeasonPack := preload("season_pack.gd")

## Enough on the fake server to see that an order is under way.
const ANSWER_DELAY_SECONDS := 0.3

## Signing in reads every file of the pack, one after the other.
const SIGN_IN_DELAY_SECONDS := 0.05
const MORE_FOOD := 5

const ITEMS := 5
const WOUNDED := 3
## Its last level, so that the player never loses one.
const BEST_HOSPITAL := 2
const SECONDS_UNTIL_JOB_ENDS := 5
const SECONDS_UNTIL_OFFER_BEGINS := 5
const SECONDS_UNTIL_OFFER_ENDS := 15
const SECONDS_UNTIL_EVENT_BEGINS := 5
const SECONDS_UNTIL_EVENT_ENDS := 35
## Neighbours who have points in it, by their names.
const RIVALS: Dictionary[String, int] = {"Ada": 12, "Bob": 3}
const SECONDS_UNTIL_PRIZE_ENDS := 60
const PRIZE: Dictionary[String, int] = {"wood": 300, "gems": 5}
const PRIZE_ITEMS: Dictionary[String, int] = {"speed-up": 1}
## The neighbour who writes in the chats.
const WRITER := "Ada"
const SECONDS_UNTIL_QUEST_STARTS := 10
const SLEEP_SECONDS := 3600
const DAY_SECONDS := 24 * 3600
## After that, an account that was to be deleted is gone.
const DAYS_UNTIL_DELETED := 15
## A computer is never too old, so on the fake server the sample says that it is a phone.
const APP_VERSION := "1.0.0"
const NEXT_APP_VERSION := "2.0.0"
const NEW_CODE := "A_CODE_FROM_A_NEWER_ENGINE"

## The id of the player's alliance, for the neighbour who writes there. Empty for none.
var alliance_id := ""

var _fake: FourXFakeServer
## How much more a guard costs on the fake server than in the pack of the sample.
var _more_food := 0
## The ids of the neighbours, by their names.
var _neighbour_ids: Dictionary[String, String] = {}
## How many messages the neighbour has written.
var _written := 0
## When the quest of the new season starts there, in Unix seconds. 0 until that has begun.
var _quest_starts_at := 0
## How far the fake server's time is ahead.
var _slept_seconds := 0

@onready var _server: OptionButton = %Server
@onready var _new_player: Button = %NewPlayer
@onready var _old_pack: CheckBox = %OldPack
@onready var _engine: Control = %Engine
@onready var _address: LineEdit = %Address
@onready var _connect: Button = %Connect
@onready var _states: Control = %States
@onready var _no_connection: CheckBox = %NoConnection
@onready var _busy: CheckBox = %Busy
@onready var _fill_storage: Button = %FillStorage
@onready var _add_items: Button = %AddItems
@onready var _decide_egg: Button = %DecideEgg
@onready var _add_job: Button = %AddJob
@onready var _add_wounded: Button = %AddWounded
@onready var _short_offer: Button = %ShortOffer
@onready var _short_event: Button = %ShortEvent
@onready var _short_prize: Button = %ShortPrize
@onready var _somebody_writes: Button = %SomebodyWrites
@onready var _join_alliance: Button = %JoinAlliance
@onready var _raise_price: Button = %RaisePrice
@onready var _need_update: Button = %NeedUpdate
@onready var _season: Button = %Season
@onready var _sleep: Button = %Sleep
@onready var _sleep_a_day: Button = %SleepADay
@onready var _sleep_until_deleted: Button = %SleepUntilDeleted
@onready var _lose_answer: Button = %LoseAnswer
@onready var _refuse_order: Button = %RefuseOrder
@onready var _play_elsewhere: Button = %PlayElsewhere


func _ready() -> void:
	_server.item_selected.connect(_choose)
	_new_player.pressed.connect(new_player_pressed.emit)
	_address.text_submitted.connect(_choose_engine.unbind(1))
	_old_pack.toggled.connect(func(_is_on: bool) -> void: _choose(_server.selected))
	_connect.pressed.connect(_choose_engine)

	_no_connection.toggled.connect(func(is_on: bool) -> void: _fake.is_reachable = not is_on)
	_busy.toggled.connect(func(is_on: bool) -> void: _fake.is_busy = is_on)
	_fill_storage.pressed.connect(func() -> void: _fake.fill_storage())
	_add_items.pressed.connect(_put_items_in)
	_decide_egg.pressed.connect(func() -> void: _fake.decide_next_roll("lucky-egg", "helping-hand"))
	_add_job.pressed.connect(func() -> void: _fake.add_training("guard", 5, SECONDS_UNTIL_JOB_ENDS))
	_add_wounded.pressed.connect(_put_wounded_in)
	_short_offer.pressed.connect(_put_offer_on_sale)
	_short_event.pressed.connect(_start_event)
	_short_prize.pressed.connect(_add_prize)
	_somebody_writes.pressed.connect(_write)
	_join_alliance.pressed.connect(alliance_pressed.emit)
	_raise_price.pressed.connect(_raise_the_price)
	_need_update.pressed.connect(
		func() -> void: _fake.set_min_version(FourXApp.ANDROID, NEXT_APP_VERSION)
	)
	_season.pressed.connect(_begin_season)
	_sleep.pressed.connect(_skip.bind(SLEEP_SECONDS))
	_sleep_a_day.pressed.connect(_skip.bind(DAY_SECONDS))
	_sleep_until_deleted.pressed.connect(_skip.bind(DAYS_UNTIL_DELETED * DAY_SECONDS))
	_lose_answer.pressed.connect(func() -> void: _fake.lose_next_answer())
	_refuse_order.pressed.connect(func() -> void: _fake.refuse_next_order(NEW_CODE))
	_play_elsewhere.pressed.connect(func() -> void: _fake.end_session())


## What the screen says it is. Null for what it really is.
func find_app() -> FourXApp:
	if _server.selected == REAL_ENGINE:
		return null
	return FourXApp.new(FourXApp.ANDROID, APP_VERSION)


## From here on it takes a moment until the server has decided something.
func slow_down() -> void:
	_fake.answer_delay_seconds = ANSWER_DELAY_SECONDS


func choose_fake_server() -> void:
	_server.select(FAKE_SERVER)
	_choose(FAKE_SERVER)


func _choose(server: int) -> void:
	_states.visible = server == FAKE_SERVER
	_engine.visible = server == REAL_ENGINE
	if server == REAL_ENGINE:
		_choose_engine()
		return

	_fake = FourXFakeServer.new(FourXPackFolder.new(PACK_FOLDER))
	_fake.answer_delay_seconds = SIGN_IN_DELAY_SECONDS
	_more_food = 0
	_neighbour_ids.clear()
	alliance_id = ""
	_written = 0
	_quest_starts_at = 0
	_slept_seconds = 0
	_no_connection.set_pressed_no_signal(false)
	_busy.set_pressed_no_signal(false)
	server_chosen.emit(_fake, _choose_pack(), _old_pack.button_pressed)


func _put_items_in() -> void:
	for item_id: String in [
		"food-crate", "speed-up", "second-builder", "foreman", "vip-points-50", "lucky-egg"
	]:
		_fake.set_items(item_id, ITEMS)


func _put_wounded_in() -> void:
	_fake.set_level("hospital", BEST_HOSPITAL)
	_fake.set_wounded("guard", WOUNDED)


func _put_offer_on_sale() -> void:
	_fake.set_offer_times("harvest-deal", SECONDS_UNTIL_OFFER_BEGINS, SECONDS_UNTIL_OFFER_ENDS)


func _skip(seconds: int) -> void:
	_slept_seconds += seconds
	_fake.skip(seconds)


func _raise_the_price() -> void:
	_more_food += MORE_FOOD
	_change_pack()


## The hospital and a quest are taken out, and another quest starts a little later.
func _begin_season() -> void:
	var now := int(Time.get_unix_time_from_system()) + _slept_seconds
	_quest_starts_at = now + SECONDS_UNTIL_QUEST_STARTS
	_change_pack()


## An operator puts a new pack on the server.
func _change_pack() -> void:
	if _quest_starts_at:
		_fake.update_pack(SeasonPack.new(PACK_FOLDER, _more_food, _quest_starts_at))
	else:
		_fake.update_pack(PricierPack.new(PACK_FOLDER, _more_food))


func _start_event() -> void:
	var event_id := _fake.add_event(
		"building-spree", SECONDS_UNTIL_EVENT_BEGINS, SECONDS_UNTIL_EVENT_ENDS
	)
	for rival: String in RIVALS:
		_fake.set_event_points(event_id, RIVALS[rival], _id_of(rival))


func _add_prize() -> void:
	_fake.add_prize(
		PRIZE,
		PRIZE_ITEMS,
		SECONDS_UNTIL_PRIZE_ENDS,
		FourXPrize.EVENT_PLACE,
		{"templateId": "building-spree", "rank": 1}
	)


func _id_of(neighbour: String) -> String:
	if neighbour not in _neighbour_ids:
		_neighbour_ids[neighbour] = _fake.add_player(neighbour)
	return _neighbour_ids[neighbour]


func _write() -> void:
	_written += 1
	var writer := _id_of(WRITER)
	_fake.add_chat_message(writer, FourXChat.WORLD, "Hello world, no. %d" % _written)
	if alliance_id:
		_fake.set_alliance(writer, alliance_id)
		_fake.add_chat_message(writer, FourXChat.ALLIANCE, "Hello friends, no. %d" % _written)


func _choose_engine() -> void:
	var connection := FourXHttpConnection.new(_address.text)
	server_chosen.emit(connection, _choose_pack(), _old_pack.button_pressed)


func _choose_pack() -> FourXServerPack:
	return FourXServerPack.new(OLD_PACK_FOLDER if _old_pack.button_pressed else PACK_FOLDER)
