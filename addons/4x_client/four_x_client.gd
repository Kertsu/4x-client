class_name FourXClient
extends Node
## One player's base on a server that runs 4x-engine: ask about it, do something with it, and listen
## for what happens to it.
##
## Make one, add it to the tree and sign in:
## [codeblock]
## var client := FourXClient.new(
##     FourXHttpConnection.new("https://play.example.com"), FourXPackFolder.new("res://content")
## )
##
## func _ready() -> void:
##     add_child(client)
##     client.build_finished.connect(_on_build_finished)
##     var result := await client.sign_in()
## [/codeblock]
## Questions are answered at once, from what the client knows and what follows from that by the
## clock. Nothing counts by itself, so ask again whenever the screen should show something newer.
## Before [method sign_in] every answer about the base is 0 or empty.
##
## An order gives a [FourXResult] once the server has decided. The client sends it again when the
## connection fails and waits for a busy server, and the order runs only once.
##
## What isn't about the base itself has a [FourXPart] of its own, such as
## [member daily_reward], [member quests], [member map], [member store], [member marches],
## [member formations], [member events], [member prizes], [member reports], [member profile],
## [member alliance], [member chat], [member vip], [member drops] and [member account].

## There is news about the base: from an order, a job that ended, a march that moved, or a read. Ask
## again for what the screen shows.
signal base_changed
## The server has another content pack than before, and the client goes by it from now on. It only
## comes with a [FourXServerPack], once for each change, while the player is in. A pack that was new
## at [method sign_in] isn't told: that has given no result before.
##
## By now every question is answered from the new pack, also about the base. So make lists anew,
## such as that of [method building_ids], and ask again for all that came from the pack: costs, what
## is missing, items, roles and what levels give. What the game holds of these is of the old one.
## Ids, jobs, perks, marches and reports stay good.
##
## Parts whose answers have something of the pack in them, such as [member store] and
## [member quests], have forgotten these, and read them again when you ask, like after
## [method sign_in]. [signal FourXPart.changed] tells when they are there. [signal base_changed] and
## the news about what ended come right after this signal.
signal pack_changed
## A building reached its next level. It comes once for every build, after [signal base_changed],
## also when the build ended while the phone was asleep or offline. What ended while the game was
## closed isn't told.
signal build_finished(build: FourXBuild)
## Units joined the base. It comes like [signal build_finished].
signal training_finished(training: FourXTraining)
## Wounded units are well and back among [method units_of]. It comes like [signal build_finished].
signal healing_finished(healing: FourXHealing)
## A research reached its next level. It comes like [signal build_finished].
signal research_finished(research: FourXResearch)
## A perk doesn't work any more. It comes like [signal build_finished], also when something ended
## the perk before its time. It doesn't come when the player used it again or used another one of
## its group, because then the new one works in its place. So while the server decides about such an
## order, the end of the old one waits. It may come all the same when that order gave
## [constant FourXResult.NO_ANSWER] or [code]SERVER_BUSY[/code].
signal perk_ended(perk: FourXPerk)
## The server can't be reached. The client keeps trying for as long as it is signed in.
signal connection_lost
signal connection_restored
## The server doesn't let the player go on, so the client is signed out: [method is_signed_in] is
## false, and questions about the base give 0 or nothing. [param reason] is the engine's:
## [br]- [code]signed-in-elsewhere[/code]: the player continued on another phone. Call
## [method sign_in] only when the player asks for it, because it ends the session there. Two phones
## that do it by themselves take the base from each other forever.
## [br]- [code]deletion[/code]: the player asked on another phone for the account to be deleted, or
## an operator did. Until that day [method sign_in] still leads to the base, and [member account]
## can take it back. On the phone that asked, the result of [method FourXAccount.delete] says it
## instead.
## [br]- [constant FourXResult.ACCOUNT_DELETED]: the account was deleted while the player was in.
## [br]- [code]ACCOUNT_BANNED[/code]: an operator keeps the player out.
## [br]- Any other reason an engine has, such as [code]sign-out-everywhere[/code].
signal session_ended(reason: String)
## The server takes no app as old as this one any more, and only an update from the store helps. It
## comes once, at the first refusal, also during [method sign_in]. [param min_version] is the oldest
## version that the server takes on this platform, such as [code]1.4.0[/code]. So show a screen that
## leads to the store, instead of the game.
##
## That holds until the app is started again. Every order ends with
## [code]CLIENT_UPDATE_REQUIRED[/code], also those that were on their way: they come just before
## this signal. Nothing is read any more. It ends no session: after the update, [method sign_in]
## leads to the same base. Until then a player can still [method sign_out], and ask for their
## account to be deleted with [method FourXAccount.delete].
##
## Whoever was in their base still is: [method is_signed_in] is true, and questions are answered
## from what the client knew, by the clock. That gets further and further from the truth.
## [signal base_changed] and the news of jobs that end go on by the clock, too.
signal update_required(min_version: String)

signal _sign_in_ended(result: FourXResult)

const Answer := preload("connection/answer.gd")
const BaseKeeper := preload("base/base_keeper.gd")
const BaseState := preload("base/base_state.gd")
const Catalog := preload("order/catalog.gd")
const ChatRoom := preload("chat/chat_room.gd")
const Clock := preload("time/clock.gd")
const Courier := preload("connection/courier.gd")
const Deletion := preload("account/deletion.gd")
const EventRankings := preload("event/event_rankings.gd")
const EventStanding := preload("event/event_standing.gd")
const Guarantees := preload("drop/guarantees.gd")
const HealingRules := preload("healing/healing_rules.gd")
const ItemRules := preload("item/item_rules.gd")
const LiveUpdates := preload("live/live_updates.gd")
const Pack := preload("pack/pack.gd")
const PackFollower := preload("content/pack_follower.gd")
const PackKeeper := preload("content/pack_keeper.gd")
const PackSource := preload("pack/pack_source.gd")
const PartKeeper := preload("part/part_keeper.gd")
const QuestResets := preload("quest/quest_resets.gd")
const ResearchRules := preload("research/research_rules.gd")
const RoleRules := preload("role/role_rules.gd")
const SessionFiles := preload("session/session_files.gd")
const SessionMemory := preload("session/session_memory.gd")
const SessionStore := preload("session/session_store.gd")
const SignIn := preload("session/sign_in.gd")
const StoppableClock := preload("time/stoppable_clock.gd")
const SystemClock := preload("time/system_clock.gd")
const TrainingRules := preload("training/training_rules.gd")
const UpgradeRules := preload("building/upgrade_rules.gd")
const VipStanding := preload("vip/vip_standing.gd")
const Wardrobe := preload("profile/wardrobe.gd")

const MS_PER_SECOND := 1000.0

## Which app the server takes this for. A game doesn't have to set it, see [FourXApp]. Whoever does,
## does it before [method sign_in].
var app: FourXApp:
	get:
		return _courier.app
	set(value):
		_courier.app = value
## The reward for coming back every day.
var daily_reward: FourXDailyReward
## What the player can do next, and the rewards for it.
var quests: FourXQuests
## The map around the base, with the other players.
var map: FourXMap
## What the player can buy for resources and items.
var store: FourXStore
## What the base has sent out: marches against the hostile armies on the map, and to gather there.
var marches: FourXMarches
## The line-ups that the player has saved for marches, and which of them guard the base.
var formations: FourXFormations
## The timed events: those that come, those that run, and those that are over but still pay.
var events: FourXEvents
## What the player has won and not collected yet, such as for a place in the ranking of an event.
var prizes: FourXPrizes
## The inbox: what happened to the base, also while the player was away.
var reports: FourXReports
## How other players see this one: a name, a picture, a frame and a motto.
var profile: FourXProfile
## The alliance the player is in, with its members, who asks to join and what was written to all of
## them, the way into one, leading it, what the player's rank and title pay, and helping each other
## to build.
var alliance: FourXAlliances
## What players write to everybody in their world, and to their alliance.
var chat: FourXChat
## The VIP ladder: the player's points and level, what the next one takes, and what the level gives
## every day.
var vip: FourXVip
## The chances of what items give by chance, and how long it is until something good comes for sure.
var drops: FourXDrops
## The player's account, and deleting it.
var account: FourXAccount

var _connection: FourXConnection
var _pack_keeper: PackKeeper
var _pack_follower: PackFollower
## Always the same object. It gets another content when the server has another pack.
var _pack: Pack
var _sessions: SessionStore
## Everything here has its time and its alarms from this one, so that they end with the client.
var _clock: StoppableClock
var _courier: Courier
var _entry: SignIn
## What the player has unlocked, for the profile and for the items that unlock something.
var _wardrobe: Wardrobe
## The player's VIP level, for the parts whose rules ask for it.
var _vip_standing: VipStanding
## The events, also for the base, because the server pays for them by itself.
var _event_standing: EventStanding
## How far the player is from what random rewards guarantee, for the items that are opened.
var _guarantees: Guarantees
var _deletion: Deletion
## Hears at once what is new in the alliance.
var _live: LiveUpdates

## Null until signed in.
var _keeper: BaseKeeper
var _is_signing_in := false
var _is_version_checked := false
## One for every part. They begin and end with `_keeper`.
var _part_keepers: Array[PartKeeper] = []


## [param pack] is the content pack that the server runs: a [FourXServerPack] to follow the server
## when it changes there, or a [FourXPackFolder] with the same one. [param sessions] and
## [param clock] are for tests.
func _init(
	connection: FourXConnection,
	pack: PackSource,
	sessions: SessionStore = null,
	clock: Clock = null
) -> void:
	_connection = connection
	_clock = StoppableClock.new(clock if clock else SystemClock.new())
	if sessions:
		_sessions = sessions
	elif connection.address():
		_sessions = SessionFiles.new()
	else:
		_sessions = SessionMemory.new()

	_courier = Courier.new(connection, _clock)
	_courier.connection_lost.connect(connection_lost.emit)
	_courier.connection_restored.connect(connection_restored.emit)
	_courier.access_lost.connect(_end_session)
	_courier.update_required.connect(_on_update_required)
	_courier.app = FourXApp.of_this_game()
	_connection.doorbell_rang.connect(_bring_up_to_date)
	_entry = SignIn.new(_courier, _sessions, connection.address())
	_pack_keeper = PackKeeper.new(_courier, _clock, pack, connection.address())
	_pack = _pack_keeper.pack
	_pack_follower = PackFollower.new(_pack_keeper, _clock)
	_pack_follower.base_wanted.connect(_read_base)
	_courier.pack_named.connect(_pack_follower.notice)
	_courier.is_replaced = _pack_follower.is_replaced

	_live = LiveUpdates.new(connection, _courier, _clock)
	_live.missed.connect(_read_base)

	var vip_keeper := _new_part_keeper()
	_vip_standing = VipStanding.new(vip_keeper, _pack)
	vip = FourXVip.new(vip_keeper, _pack, _vip_standing)
	var daily_reward_keeper := _new_part_keeper()
	daily_reward = FourXDailyReward.new(daily_reward_keeper, _pack)
	quests = FourXQuests.new(_new_part_keeper(), _pack)
	var map_keeper := _new_part_keeper()
	map = FourXMap.new(map_keeper, _pack, _clock)
	var profile_keeper := _new_part_keeper()
	_wardrobe = Wardrobe.new(profile_keeper, _pack)
	profile = FourXProfile.new(profile_keeper, _pack, _wardrobe, _vip_standing)
	# The map shows the player's own name and picture too.
	profile_keeper.ordered.connect(map_keeper.outdate)
	var store_keeper := _new_part_keeper()
	store = FourXStore.new(store_keeper, _pack, _vip_standing)
	# These orders can give VIP points, and an item does in `use_item`. No other one does.
	daily_reward_keeper.ordered.connect(_vip_standing.read_again)
	store_keeper.ordered.connect(_vip_standing.read_again)
	marches = FourXMarches.new(_new_part_keeper(), _pack, _vip_standing)
	formations = FourXFormations.new(_new_part_keeper(), _pack)
	var events_keeper := _new_part_keeper()
	_event_standing = EventStanding.new(events_keeper)
	var rankings := EventRankings.new(_new_part_keeper(), _clock)
	events = FourXEvents.new(events_keeper, _pack, _event_standing, rankings)
	profile_keeper.ordered.connect(rankings.outdate_own_profile)
	prizes = FourXPrizes.new(_new_part_keeper())
	var reports_keeper := _new_part_keeper()
	reports = FourXReports.new(reports_keeper, _next_payment_ms)
	_live.missed.connect(reports_keeper.outdate)
	var alliance_keeper := _new_part_keeper()
	var chat_keeper := _new_part_keeper()
	var alliance_chat := ChatRoom.new(chat_keeper, _pack, FourXChat.ALLIANCE)
	chat = FourXChat.new(chat_keeper, _pack, _vip_standing, alliance_chat)
	_live.missed.connect(alliance_chat.outdate)
	_live.alliance_changed.connect(alliance_chat.outdate)
	alliance = FourXAlliances.new(
		alliance_keeper, _pack, _clock, map_keeper.outdate, alliance_chat.follow_alliance, _live
	)
	# The map shows its tag, and the alliance shows the name and the picture of every member.
	alliance_keeper.ordered.connect(map_keeper.outdate)
	profile_keeper.ordered.connect(alliance_keeper.outdate_for_order)
	_live.missed.connect(alliance_keeper.outdate)
	_live.alliance_changed.connect(alliance_keeper.outdate)
	alliance_keeper.ordered.connect(rankings.outdate_own_profile)
	var drops_keeper := _new_part_keeper()
	_guarantees = Guarantees.new(drops_keeper)
	drops = FourXDrops.new(drops_keeper, _pack, _guarantees)
	_deletion = Deletion.new(_courier)
	_deletion.worked.connect(_leave_base)
	account = FourXAccount.new(_new_part_keeper(), _deletion)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED:
		_bring_up_to_date()
		_live.wake()
	elif what == NOTIFICATION_APPLICATION_PAUSED:
		_live.sleep()
	elif what == NOTIFICATION_PREDELETE:
		# A game can still hold a part, and an order that waits holds all it needs. Those would go on.
		_stop_keeping(_keeper)
		_live.stop()
		_courier.forget_everything()
		_clock.stop()


## Brings the player into their base: the one from last time, or a new one. Call it once the client
## is in the tree. When it is refused you can call it again. If the player is playing on another
## phone, this ends the session there.
##
## With a [FourXServerPack] this also reads what is new in the server's pack, and then every answer
## goes by that. So make lists, such as that of [method building_ids], after this has given its
## result. Reading takes about ten seconds at most, and up to twenty when the connection breaks off.
## After that, or when something is wrong with the server's pack, the player is in with the one from
## before. That is no refusal, and the client tries again while the game runs, see [signal
## pack_changed]. Only a player without any pack that can be read waits for the server's, and is
## refused when it doesn't come.
##
## Refusals:
## [br]- [constant FourXResult.PACK_UNREADABLE]: the game's content pack can't be read. With a
## [FourXServerPack], the server's can't be used either.
## [br]- [constant FourXResult.NO_ANSWER]: there is no connection.
## [br]- [code]SERVER_BUSY[/code]: the server was busy for half a minute.
## [br]- [code]CLIENT_UPDATE_REQUIRED[/code]: the app is too old. [signal update_required] says so,
## too. After that every call gives this at once, until the app is started again.
## [br]- [code]RATE_LIMITED[/code]: too many sign-ins from this network. Try again later.
## [br]- [code]ACCOUNT_BANNED[/code]: an operator keeps the player out.
## [br]- [constant FourXResult.ACCOUNT_DELETED]: the account from last time was deleted, or the
## server has lost it. Tell the player. After [method sign_out] this starts a new base.
## [br]- [code]NOT_FOUND[/code]: the server doesn't know the base from last time any more. After
## [method sign_out] this starts a new base.
## [br]- [constant FourXResult.SESSION_UNREADABLE]: what this phone stored about the player is
## damaged. After [method sign_out] this starts a new base.
## [br]- [code]SESSION_REVOKED[/code]: the player went on on another phone while this was under way.
## [br]- [code]MAP_FULL[/code]: the server has no room for another base.
func sign_in() -> FourXResult:
	if is_update_required():
		var refusal := _courier.update_refusal
		return FourXResult.refusal(refusal.code(), refusal.message())
	if is_signed_in():
		return FourXResult.success()
	if _is_signing_in:
		return await _sign_in_ended

	_check_version()
	_is_signing_in = true
	var result := await _enter_base()
	_is_signing_in = false
	_sign_in_ended.emit(result)
	return result


## Forgets the player on this phone. The base stays on the server, but a guest has no way back to
## it. Orders that are still on their way end with [constant FourXResult.NO_ANSWER].
##
## If another client has signed another player in since this one was made or last tried to sign in,
## that player stays on the phone, and [method sign_in] leads to them.
func sign_out() -> void:
	_entry.forget_player()
	_leave_base(Answer.none())


func is_signed_in() -> bool:
	return _keeper != null


## Whether the server answered the last time it was asked something.
func is_online() -> bool:
	return _courier.is_online


## Whether the server has refused this app because it is too old, see [signal update_required]. Once
## it is true, it stays true for as long as this client lives.
func is_update_required() -> bool:
	return _courier.update_refusal != null


## Every resource of the pack, in the pack's order. This list and the ones below leave out what the
## pack has [code]retired[/code], unless the base has some of it. A resource also counts while some
## of it is coming in or the base owes some. So ask again at every [signal base_changed].
func resource_ids() -> Array[String]:
	return Catalog.resource_ids(_pack, _base(), _now_ms())


## Every building of the pack, in the pack's order, built or not. One that was taken out is here for
## as long as one of them is built or being built.
func building_ids() -> Array[String]:
	return Catalog.building_ids(_pack, _base(), _now_ms())


## Every unit of the pack, in the pack's order. One that was taken out is here for as long as the
## base has some of it, also wounded, on a march or in training.
func unit_ids() -> Array[String]:
	return Catalog.unit_ids(_pack, _base(), _now_ms())


## Every research of the pack, in the pack's order. Empty for a game without research. One that was
## taken out is here once a level of it is finished or runs.
func research_ids() -> Array[String]:
	return Catalog.research_ids(_pack, _base(), _now_ms())


## Every item of the pack, in the pack's order, also one the base has none of. A pack without items
## gives none. One that was taken out is here while the base has some or its perk works.
func item_ids() -> Array[String]:
	return Catalog.item_ids(_pack, _base(), _now_ms())


## Every role of the pack, in the pack's order. Empty for a game without roles. One that was taken
## out is here only for a player who has it.
func role_ids() -> Array[String]:
	return Catalog.role_ids(_pack, _base())


## What an item does, to show it and to say what of it would be lost. Null for one the pack doesn't
## have.
func find_item(item_id: String) -> FourXItem:
	return _pack.items.get(item_id)


## What a role gives, to show it before the player picks one. Null for one the pack doesn't have.
func find_role(role_id: String) -> FourXRole:
	return _pack.roles.get(role_id)


## How far a building goes. 0 for one the pack doesn't have.
func last_level_of(building_id: String) -> int:
	return _pack.buildings[building_id].last_level() if building_id in _pack.buildings else 0


## What one building of this kind gives at a level, to show it before the player pays for it. It is
## all that the level gives, not what it adds to the one before. Null for a level the pack doesn't
## have, and for level 0, which is nothing yet.
func what_building_gives(building_id: String, level: int) -> FourXBuildingBonus:
	if building_id not in _pack.buildings:
		return null

	var found := _pack.buildings[building_id].find_level(level)
	return found.gives if found else null


## How far a research goes. 0 for one the pack doesn't have.
func last_research_level_of(research_id: String) -> int:
	return _pack.research[research_id].last_level() if research_id in _pack.research else 0


## What a research gives at a level. It is like [method what_building_gives].
func what_research_gives(research_id: String, level: int) -> FourXBonus:
	if research_id not in _pack.research:
		return null

	var found := _pack.research[research_id].find_level(level)
	return found.gives if found else null


## What the base has now. It goes up to the storage limit and down to zero. The server rounds its
## amounts down, so this can be one less than the server counts with, but not more. When a job ends
## without a connection, the rates from before it count on until the base can be read again.
func amount_of(resource_id: String) -> int:
	return floori(_base().amount_at(resource_id, _now_ms()))


## The most that production fills up to, or [constant @GDScript.INF] for a resource without a limit.
func storage_of(resource_id: String) -> float:
	return _base().storage_of(resource_id)


## What comes in per hour, less what the buildings use. Below zero when they use more.
func rate_of(resource_id: String) -> float:
	return _base().rate_of(resource_id)


## How many buildings of this kind a base may have. 1 when the pack names no slots, and 0 for a
## building it doesn't have. Whatever takes a slot counts them from 0, and means the first one when
## you leave it out.
func slots_of(building_id: String) -> int:
	return _pack.buildings[building_id].slots.size() if building_id in _pack.buildings else 0


## 0 for a building that isn't built yet.
func level_of(building_id: String, slot: int = 0) -> int:
	return _base().level_at(building_id, slot, _now_ms())


## The units that are in the base, without the wounded.
func units_of(unit_id: String) -> int:
	return _base().units_at(unit_id, _now_ms())


## How many of a unit lie wounded in the hospital. They aren't among [method units_of], and can't
## march. A fight on the map brings them when the march is home, see [member FourXMarch.losses].
## Those of the running [method healing] aren't counted here any more.
func wounded_of(unit_id: String) -> int:
	return _base().wounded_of(unit_id)


## The most wounded units that the hospital holds, all kinds together. 0 for a base without one:
## whoever falls there is dead. Those of the running [method healing] take up room until they are
## well, so it can be full with fewer in [method wounded_of]. When it shrinks, nobody has to leave,
## so there can also be more.
##
## It is the server's number, with all that buildings, research, the role and the VIP level change
## about it. So right after [signal build_finished] or [signal research_finished] it can still be
## the old one. Ask again at every [signal base_changed].
func hospital_capacity() -> int:
	return _base().hospital_capacity


## The finished level of a research. 0 for one that was never finished.
func research_level_of(research_id: String) -> int:
	return _base().research_level_at(research_id, _now_ms())


## How many of an item the base has.
func items_of(item_id: String) -> int:
	return _base().items_of(item_id)


## The player's role. Empty before they chose one.
func role() -> String:
	return _base().role


## The running builds, oldest first.
func builds() -> Array[FourXBuild]:
	return _base().builds_at(_now_ms())


## The running training jobs, oldest first.
func trainings() -> Array[FourXTraining]:
	return _base().trainings_at(_now_ms())


## The wounded who are being healed, or null. The whole base heals one kind of unit at a time.
func healing() -> FourXHealing:
	var running := _base().healings_at(_now_ms())
	return null if running.is_empty() else running[0]


## The running research, oldest first.
func researches() -> Array[FourXResearch]:
	return _base().researches_at(_now_ms())


## The running perks, oldest first.
func perks() -> Array[FourXPerk]:
	return _base().perks_at(_now_ms())


## The running perk that using this item would end, or null. That can also be the same perk, which
## then starts over. What it still had left is lost, because perks don't add up: show it before the
## player taps.
func perk_replaced_by(item_id: String) -> FourXPerk:
	return ItemRules.perk_replaced_by(_pack, _base(), item_id, _now_ms())


## Seconds until a job or a perk ends, or 0 when it has. It doesn't depend on the phone's clock. It
## follows a speed-up also for a job that you asked for before it, and the same for a perk that was
## used again.
func time_left(timed: FourXTimed) -> float:
	var current := _base().find_current(timed)
	if not current:
		return 0.0

	return maxi(0, current.ends_ms - _now_ms()) / MS_PER_SECOND


## The price of the building's next level. Empty at its last one.
func cost_of_upgrade(building_id: String, slot: int = 0) -> FourXCost:
	return UpgradeRules.cost(_pack, _base(), building_id, slot, _now_ms())


## Everything the next level still needs, so that a screen can show it at once. Empty when the
## upgrade can start. The first entry has the reason the server would give. For a slot that is still
## empty, what the slot itself requires is in it too.
func missing_for_upgrade(building_id: String, slot: int = 0) -> Array[FourXMissing]:
	if not is_signed_in():
		return [FourXMissing.new(FourXResult.NOT_SIGNED_IN)]

	return UpgradeRules.missing(_pack, _base(), building_id, slot, _now_ms())


## The price of [param count] units, trained in one order.
func cost_of_training(unit_id: String, count: int) -> FourXCost:
	return TrainingRules.cost(_pack, unit_id, count)


## Everything that training [param count] units still needs. Empty when it can start. The first
## entry has the reason the server would give. The server takes 1 to 10,000 units in one order.
func missing_for_training(unit_id: String, count: int) -> Array[FourXMissing]:
	if not is_signed_in():
		return [FourXMissing.new(FourXResult.NOT_SIGNED_IN)]

	return TrainingRules.missing(_pack, _base(), unit_id, count, _now_ms())


## The price of healing [param count] units, in one order. It is a share of what training them costs
## and takes, and never items. The pack says how much, so it can also be nothing at all.
func cost_of_healing(unit_id: String, count: int) -> FourXCost:
	return HealingRules.cost(_pack, unit_id, count)


## Everything that healing [param count] units still needs. Empty when it can start. The first entry
## has the reason the server would give. The server takes 1 to 10,000 units in one order, and asks
## for no hospital.
func missing_for_healing(unit_id: String, count: int) -> Array[FourXMissing]:
	if not is_signed_in():
		return [FourXMissing.new(FourXResult.NOT_SIGNED_IN)]

	return HealingRules.missing(_pack, _base(), unit_id, count, _now_ms())


## The price of the research's next level. Empty at its last one.
func cost_of_research(research_id: String) -> FourXCost:
	return ResearchRules.cost(_pack, _base(), research_id, _now_ms())


## Everything the next level of a research still needs. Empty when it can start. The first entry has
## the reason the server would give.
func missing_for_research(research_id: String) -> Array[FourXMissing]:
	if not is_signed_in():
		return [FourXMissing.new(FourXResult.NOT_SIGNED_IN)]

	return ResearchRules.missing(_pack, _base(), research_id, _now_ms())


## Everything that using [param count] of an item still needs. Empty when it can be used. The first
## entry has the reason the server would give. The server takes 1 to 10,000 items at once.
## Only one perk at a time, and only one item that unlocks something. [param job] is the running job
## that a speed-up is for, and no other item needs one.
##
## That a player has unlocked something already isn't known until the server has said it. This
## question makes the client read it, and [signal FourXPart.changed] of [member profile] tells when
## it has. The same signal comes after an item has unlocked something.
func missing_for_item(item_id: String, count: int = 1, job: FourXJob = null) -> Array[FourXMissing]:
	if not is_signed_in():
		return [FourXMissing.new(FourXResult.NOT_SIGNED_IN)]

	var item := find_item(item_id)
	var is_unlocked := item != null and _wardrobe.has_all_of(item)
	return ItemRules.missing(_pack, _base(), item_id, count, job, _now_ms(), is_unlocked)


## Everything that stands in the way of choosing a role. Empty when it can be chosen. The first
## entry has the reason the server would give.
func missing_for_role(role_id: String) -> Array[FourXMissing]:
	if not is_signed_in():
		return [FourXMissing.new(FourXResult.NOT_SIGNED_IN)]

	return RoleRules.missing(_pack, _base(), role_id)


## Starts the next level of a building. For a [param slot] that is still empty, that is building it.
##
## Refusals, besides those of every order:
## [br]- [code]BAD_REQUEST[/code]: [param slot] is below 0.
## [br]- [code]UNKNOWN_BUILDING[/code]: the server's pack has no such building.
## [br]- [code]RETIRED[/code]: the server's pack has taken it out. What is built stays.
## [br]- [code]UNKNOWN_SLOT[/code]: the server's pack has fewer slots for it.
## [br]- [code]QUEUE_BUSY[/code]: as many builds are running as may run at once.
## [br]- [code]ALREADY_QUEUED[/code]: the building in this slot is being upgraded.
## [br]- [code]MAX_LEVEL_REACHED[/code]: there is no next level.
## [br]- [code]PREREQUISITE_NOT_MET[/code]: other buildings or a research come first.
## [br]- [code]INSUFFICIENT_RESOURCES[/code], [code]INSUFFICIENT_ITEMS[/code]: the base can't pay.
##
## Refusals of every order:
## [br]- [constant FourXResult.NOT_SIGNED_IN]: call [method sign_in] first.
## [br]- [constant FourXResult.NO_ANSWER]: no connection for half a minute. It may have run.
## [br]- [code]SERVER_BUSY[/code]: the server was busy for half a minute. It may have run, when an
## answer got lost before that.
## [br]- [code]SESSION_REVOKED[/code], [code]ACCOUNT_BANNED[/code]: the server lets the player in no
## more. [signal session_ended] says why.
## [br]- [constant FourXResult.ACCOUNT_DELETED]: the account is gone. It comes with the same signal.
## [br]- [code]CLIENT_UPDATE_REQUIRED[/code]: the app is too old, see [signal update_required]. It
## may have run, when an answer got lost before that.
## [br]- [code]NOT_FOUND[/code]: the server doesn't know the base any more.
## [br]- Any other code a newer engine has.
func upgrade(building_id: String, slot: int = 0) -> FourXResult:
	var build := FourXBuild.new("", 0, building_id, slot, level_of(building_id, slot) + 1)
	return await _give_order("builds", {"buildingId": building_id, "slot": slot}, build)


## Starts training [param count] units.
##
## Refusals, besides those of every order (see [method upgrade]):
## [br]- [code]BAD_REQUEST[/code]: the server takes 1 to 10,000 units in one order.
## [br]- [code]UNKNOWN_UNIT[/code]: the server's pack has no such unit.
## [br]- [code]RETIRED[/code]: the server's pack has taken it out. Those the base has stay.
## [br]- [code]TRAINING_BUSY[/code]: the building that trains it has no free queue.
## [br]- [code]TRAINING_BUILDING_NOT_BUILT[/code]: no building that trains it is there yet.
## [br]- [code]TRAINING_CAPACITY_EXCEEDED[/code]: more than all buildings of this kind train in one
## order together.
## [br]- [code]PREREQUISITE_NOT_MET[/code]: other buildings or a research come first.
## [br]- [code]INSUFFICIENT_RESOURCES[/code], [code]INSUFFICIENT_ITEMS[/code]: the base can't pay.
func train(unit_id: String, count: int) -> FourXResult:
	var training := FourXTraining.new("", 0, unit_id, count)
	return await _give_order("training", {"unitId": unit_id, "count": count}, training)


## Starts healing [param count] of the wounded units of one kind. They leave [method wounded_of] at
## once and join [method units_of] when all of them are well.
##
## Refusals, besides those of every order (see [method upgrade]):
## [br]- [code]BAD_REQUEST[/code]: the server takes 1 to 10,000 units in one order.
## [br]- [code]UNKNOWN_UNIT[/code]: the server's pack has no such unit.
## [br]- [code]HEAL_BUSY[/code]: units are being healed, of this kind or another.
## [br]- [code]INSUFFICIENT_WOUNDED[/code]: fewer of them are wounded.
## [br]- [code]INSUFFICIENT_RESOURCES[/code]: the base can't pay.
func heal(unit_id: String, count: int) -> FourXResult:
	var job := FourXHealing.new("", 0, unit_id, count)
	return await _give_order("heal", {"unitId": unit_id, "count": count}, job)


## Starts the next level of a research.
##
## Refusals, besides those of every order (see [method upgrade]):
## [br]- [code]UNKNOWN_RESEARCH[/code]: the server's pack has no such research.
## [br]- [code]RETIRED[/code]: the server's pack has taken it out. Finished levels stay.
## [br]- [code]RESEARCH_BUSY[/code]: as much research is running as may run at once.
## [br]- [code]ALREADY_QUEUED[/code]: this research is running.
## [br]- [code]MAX_LEVEL_REACHED[/code]: there is no next level.
## [br]- [code]PREREQUISITE_NOT_MET[/code]: buildings or another research come first.
## [br]- [code]INSUFFICIENT_RESOURCES[/code], [code]INSUFFICIENT_ITEMS[/code]: the base can't pay.
func research(research_id: String) -> FourXResult:
	var job := FourXResearch.new("", 0, research_id, research_level_of(research_id) + 1)
	return await _give_order("research", {"researchId": research_id}, job)


## Uses [param count] of an item: opens crates of resources, ends [param job] sooner with
## speed-ups, lets a perk work for its time, unlocks a picture or a frame of [member profile] for
## good, gives points for [member vip], which has them a moment later, or opens something that gives
## by chance. All of them are spent, also when a store has no room for what they give or fewer would
## have ended the job. A job that ends by it is told like any other, before this gives its result. A
## perk ends the one of its group, see [method perk_replaced_by].
##
## What came out by chance is in the [FourXOpening], and the base has it by then. The server rolls
## once, so it is the same when the answer got lost and the client had to ask again. What comes out
## can be an item to open, too, and that one stays in the base until the player uses it. Its chances
## are in [member drops].
##
## Refusals, besides those of every order (see [method upgrade]). After
## [constant FourXResult.NO_ANSWER], [code]SERVER_BUSY[/code],
## [code]CLIENT_UPDATE_REQUIRED[/code] or [constant FourXResult.ANSWER_UNREADABLE] the
## items may be gone, and nothing says any more what came out of them, but the base has it. Nothing
## is spent for these:
## [br]- [code]BAD_REQUEST[/code]: the server takes 1 to 10,000 items at once.
## [br]- [code]UNKNOWN_ITEM[/code]: the server's pack has no such item.
## [br]- [constant FourXResult.ITEM_NOT_SUPPORTED]: the add-on can't use this kind of item yet.
## [br]- [code]INVALID_COUNT[/code]: a perk, or what unlocks something, is used one at a time.
## [br]- [code]ALREADY_UNLOCKED[/code]: the player has what it unlocks.
## [br]- [code]INSUFFICIENT_ITEMS[/code]: the base has fewer.
## [br]- [code]INVALID_TARGET[/code]: a speed-up needs a running job of the kind it is for. This one
## may just have ended.
func use_item(item_id: String, count: int = 1, job: FourXJob = null) -> FourXOpening:
	var item := find_item(item_id)
	if is_signed_in() and item and not item.is_supported():
		var details := "its effect is %s" % item.effect
		return FourXOpening.of(FourXResult.refusal(FourXResult.ITEM_NOT_SUPPORTED, details), {})

	var body := {"count": count}
	# A job without an id was over before the server could say anything about it.
	if job and job.id:
		body["target"] = {"queue": job.queue(), "jobId": job.id}
	var is_perk := item != null and item.effect == FourXItem.PERK
	var perk := FourXPerk.new(item_id, 0, 0) if is_perk else null
	var base_id := _base().id
	var content := {}
	var result := await _give_order("items/%s/use" % item_id.uri_encode(), body, perk, content)
	# A game that hears of the change can have signed the player out by now.
	if item and item.effect == FourXItem.UNLOCK and _base().id == base_id:
		_wardrobe.note_use(item, result)
	# Only the server knows what an item does that isn't in the game's pack.
	if not item or item.effect == FourXItem.VIP_POINTS:
		_vip_standing.read_again()
	if content.has("opened"):
		await _guarantees.catch_up()
	elif not result.ok:
		# It may have run without an answer. After a clear refusal this is one read too many, and only
		# when somebody asks.
		_guarantees.outdate()
	return FourXOpening.of(result, content)


## Makes a role the player's. It is for good: the server has no way to change it later. So let the
## player confirm it.
##
## Refusals, besides those of every order (see [method upgrade]):
## [br]- [code]UNKNOWN_ROLE[/code]: the server's pack has no such role.
## [br]- [code]RETIRED[/code]: the server's pack has taken it out. Whoever has it keeps it.
## [br]- [code]ROLE_ALREADY_CHOSEN[/code]: the player has one, also when it is this one.
func choose_role(role_id: String) -> FourXResult:
	return await _give_order("role", {"roleId": role_id})


## An order is a path under the base, its body, and the job or perk it starts, if any. Resending,
## refusals and the new state of the base are the same for all of them. `content` gets the answer.
func _give_order(
	path: String, body: Dictionary, started: FourXTimed = null, content: Dictionary = {}
) -> FourXResult:
	if not is_signed_in():
		return FourXResult.refusal(FourXResult.NOT_SIGNED_IN)

	return await _keeper.give_order(path, body, started, BaseKeeper.Request.POST, content)


func _enter_base() -> FourXResult:
	if not _pack_keeper.can_start():
		return FourXResult.refusal(FourXResult.PACK_UNREADABLE, "\n".join(_pack.problems))

	# Made first, so that it notices when the phone sleeps while the base is on its way.
	var keeper := BaseKeeper.new(_courier, _clock, _next_payment_ms, _pack.perk_group_of)
	var result := await _entry.run()
	if not result.ok:
		return result
	# The base waits for this, so that it is read with the right pack.
	result = await _pack_keeper.catch_up()
	if not result.ok:
		return result

	var problem := keeper.begin(_entry.base)
	if problem:
		return FourXResult.refusal(FourXResult.ANSWER_UNREADABLE, problem)

	_keeper = keeper
	keeper.changes_pack = _change_pack
	_pack_follower.start(_entry.base.pack_hash)
	keeper.pack_changed.connect(pack_changed.emit)
	keeper.changed.connect(base_changed.emit)
	keeper.job_finished.connect(_tell_finished)
	keeper.perk_ended.connect(perk_ended.emit)
	keeper.slept.connect(_live.notice_sleep)
	for part_keeper: PartKeeper in _part_keepers:
		part_keeper.start(keeper)
	_vip_standing.read_first()
	_live.start(keeper.state.id)
	keeper.tell_first()
	return result


## Orders that are still on their way end with `answer`.
func _leave_base(answer: Answer) -> void:
	# Held until the end, because its orders still have to give their results.
	var keeper := _keeper
	_keeper = null
	_stop_keeping(keeper)
	_live.stop()
	_pack_follower.stop()
	_courier.access = null
	_courier.drop_everything(answer)
	_pack_keeper.wait_no_more()


## Changes to the server's new pack when it is ready and `answer`, with a base, is from there.
func _change_pack(answer: Answer) -> bool:
	if _pack_follower.is_replaced(answer.pack_hash):
		# An order ran there. What it did is in this base, and the rates are those of the old pack.
		_pack_follower.want_base()
	if not _pack_follower.change_with(answer):
		return false

	for part_keeper: PartKeeper in _part_keepers:
		part_keeper.change_pack()
	_vip_standing.read_again()
	return true


func _read_base() -> void:
	if _keeper:
		_keeper.read_again()


## `keeper` is null before anybody has signed in.
func _stop_keeping(keeper: BaseKeeper) -> void:
	if keeper:
		keeper.stop()
	for part_keeper: PartKeeper in _part_keepers:
		part_keeper.stop()


## The stored session stays, so that the player can come back.
func _end_session(refusal: Answer) -> void:
	var was_signed_in := is_signed_in()
	# Asked first, because leaving gives the player that result.
	var is_asked_for := _deletion.explains(refusal)
	_leave_base(refusal)
	if was_signed_in and not is_asked_for:
		var reason := str(refusal.body.get("reason", refusal.code()))
		session_ended.emit(reason)


func _on_update_required(refusal: Answer) -> void:
	_live.stop()
	update_required.emit(str(refusal.body.get("minVersion", "")))


## Nobody would notice otherwise, because the server lets such an app in.
func _check_version() -> void:
	if _is_version_checked:
		return

	_is_version_checked = true
	if not app.has_readable_version():
		push_warning(
			(
				(
					'4x-client: no server can tell how old this app is by its version "%s". Set %s to'
					+ " numbers with dots between them, such as 1.4.0."
				)
				% [app.version, FourXApp.VERSION_SETTING]
			)
		)


## The first moment after another at which the server pays into the base by itself.
func _next_payment_ms(after_ms: int) -> int:
	return mini(QuestResets.next_ms(after_ms, _pack), _event_standing.next_payment_ms(after_ms))


func _new_part_keeper() -> PartKeeper:
	var part_keeper := PartKeeper.new(_courier, _clock)
	_part_keepers.append(part_keeper)
	return part_keeper


func _bring_up_to_date() -> void:
	for part_keeper: PartKeeper in _part_keepers:
		part_keeper.outdate()
	if _keeper:
		_keeper.read_again()
	else:
		_courier.hurry()


func _tell_finished(job: FourXJob) -> void:
	if job is FourXBuild:
		build_finished.emit(job)
	elif job is FourXTraining:
		training_finished.emit(job)
	elif job is FourXHealing:
		healing_finished.emit(job)
	elif job is FourXResearch:
		research_finished.emit(job)


func _base() -> BaseState:
	return _keeper.state if _keeper else BaseState.new()


func _now_ms() -> int:
	return _keeper.now_ms() if _keeper else 0
