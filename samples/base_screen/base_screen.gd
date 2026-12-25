extends Control
## A plain base screen: everything a game can ask, do and listen for, with Godot's own controls.
##
## It uses only the add-on's public classes, so a game could start from a copy. The panel at the top
## isn't part of the screen. It is there to try the screen on different servers.

const AccountRow := preload("account_row.gd")
const BuildingRow := preload("building_row.gd")
const ChatBox := preload("chat_box.gd")
const DailyRewardRow := preload("daily_reward_row.gd")
const EventRanking := preload("event_ranking.gd")
const EventRewards := preload("event_rewards.gd")
const HealingRow := preload("healing_row.gd")
const Inbox := preload("inbox.gd")
const ItemRow := preload("item_row.gd")
const OrderRow := preload("order_row.gd")
const PrizeList := preload("prize_list.gd")
const QuestList := preload("quest_list.gd")
const ResearchRow := preload("research_row.gd")
const RoleRow := preload("role_row.gd")
const ServerPanel := preload("server_panel.gd")
const StoreList := preload("store_list.gd")
const UnitRow := preload("unit_row.gd")
const VipRow := preload("vip_row.gd")
const Wording := preload("wording.gd")

## The client works amounts and countdowns out when asked, so a screen decides how often it asks.
const SECONDS_BETWEEN_REDRAWS := 0.25

const NEWS_LINES := 5

var _client: FourXClient
var _resource_labels: Dictionary[String, Label] = {}
var _rows: Array[OrderRow] = []
## What the rows are for.
var _listed: Array = []
var _vip_row: VipRow
var _daily_reward_row: DailyRewardRow
var _quest_list: QuestList
var _store_list: StoreList
var _event_rewards: EventRewards
var _event_ranking: EventRanking
var _prize_list: PrizeList
var _chat_boxes: Array[ChatBox] = []
var _inbox: Inbox
var _account_row: AccountRow
var _news: PackedStringArray = []
## Whether the game came with another pack than the server has.
var _is_pack_old := false
## Whether the player has to leave their old base behind to go on.
var _is_account_gone := false

@onready var _server_panel: ServerPanel = %ServerPanel
@onready var _status: Label = %Status
@onready var _try_again: Button = %TryAgain
@onready var _too_old: Container = %TooOld
@onready var _news_label: Label = %News
@onready var _base: Control = %Base
@onready var _resources: Container = %Resources
@onready var _vip: Container = %Vip
@onready var _daily_reward: Container = %DailyReward
@onready var _quests: Container = %Quests
@onready var _role: Container = %Role
@onready var _store: Container = %Store
@onready var _events: Label = %Events
@onready var _event_claims: Container = %EventClaims
@onready var _event_places: Container = %EventPlaces
@onready var _prizes: Container = %Prizes
@onready var _jobs: Label = %Jobs
@onready var _items: Container = %Items
@onready var _buildings: Container = %Buildings
@onready var _hospital: Label = %Hospital
@onready var _healing: Container = %Healing
@onready var _units: Container = %Units
@onready var _research: Container = %Research
@onready var _chats: Container = %Chats
@onready var _reports: Container = %Reports
@onready var _account: Container = %Account


func _ready() -> void:
	var redraw := Timer.new()
	redraw.wait_time = SECONDS_BETWEEN_REDRAWS
	redraw.autostart = true
	redraw.timeout.connect(_redraw)
	add_child(redraw)

	_try_again.pressed.connect(_on_try_again_pressed)
	_server_panel.server_chosen.connect(_play_on)
	_server_panel.new_player_pressed.connect(_play_as_new_player)
	_server_panel.alliance_pressed.connect(_on_alliance_pressed)
	_server_panel.choose_fake_server()


## Signs in on the server behind `connection` and leaves the one before it. `pack` is what the game
## comes with, and `is_old` says that the server has another one.
func _play_on(connection: FourXConnection, pack: FourXServerPack, is_old: bool) -> void:
	if _client:
		_client.queue_free()
	_client = FourXClient.new(connection, pack)
	add_child(_client)

	var app := _server_panel.find_app()
	if app:
		_client.app = app
	_client.pack_changed.connect(_on_pack_changed)
	_client.base_changed.connect(_redraw)
	_client.build_finished.connect(_on_build_finished)
	_client.training_finished.connect(_on_training_finished)
	_client.healing_finished.connect(_on_healing_finished)
	_client.research_finished.connect(_on_research_finished)
	_client.perk_ended.connect(_on_perk_ended)
	_client.vip.changed.connect(_redraw)
	_client.vip.level_reached.connect(_on_level_reached)
	_client.daily_reward.changed.connect(_redraw)
	_client.quests.changed.connect(_redraw)
	_client.store.changed.connect(_redraw)
	_client.events.changed.connect(_redraw)
	_client.prizes.changed.connect(_redraw)
	_client.chat.changed.connect(_redraw)
	_client.reports.changed.connect(_redraw)
	_client.reports.arrived.connect(_on_report_arrived)
	_client.drops.changed.connect(_redraw)
	_client.account.changed.connect(_redraw)
	_client.connection_lost.connect(_tell.bind("The connection is gone."))
	_client.connection_restored.connect(_tell.bind("The connection is back."))
	_client.session_ended.connect(_on_session_ended)
	_client.update_required.connect(_on_update_required)

	_is_pack_old = is_old
	if _is_pack_old:
		_tell_price("Before signing in")

	@warning_ignore("missing_await")
	_sign_in()


func _play_as_new_player() -> void:
	_client.sign_out()
	_server_panel.alliance_id = ""

	@warning_ignore("missing_await")
	_sign_in()


func _sign_in() -> void:
	_clear_rows()
	_try_again.hide()
	_status.text = "Signing in…"

	var client := _client
	var result := await client.sign_in()
	if client != _client:
		return
	if client.is_update_required():
		_try_again.hide()
		_status.text = Wording.TOO_OLD
		return
	if not result.ok:
		_offer_to_go_on(result.reason, "Can't sign in: %s" % result.reason)
		return

	_server_panel.slow_down()
	# The pack can be another one than before.
	_show_rows()
	if _is_pack_old:
		_tell_price("After signing in")


## The rows are for what the pack has, so there can be others now.
func _on_pack_changed() -> void:
	_show_rows()
	_tell_price("The server has a new pack")


## Signing in again is up to the player. Else two phones could take the base from each other
## forever.
func _on_session_ended(reason: String) -> void:
	_clear_rows()
	_offer_to_go_on(reason, Wording.end_of_session(reason))


## A game would show its own screen here, with a button that opens the store. What the player had is
## still there after the update.
func _on_update_required(min_version: String) -> void:
	_clear_rows()
	_status.text = Wording.TOO_OLD
	_account_row = AccountRow.new(_client)
	_account_row.told.connect(_tell)
	_account_row.deleted.connect(_on_account_deleted)
	_too_old.add_child(_account_row)
	_account_row.redraw()
	_tell("The server takes this app from version %s on." % min_version)


func _on_account_deleted() -> void:
	_clear_rows()
	_offer_to_go_on("deletion", Wording.end_of_session("deletion"))


## Nobody gets a new base in the place of the old one without knowing.
func _offer_to_go_on(reason: String, why: String) -> void:
	_is_account_gone = reason == FourXResult.ACCOUNT_DELETED
	_status.text = Wording.end_of_session(reason) if _is_account_gone else why
	_try_again.text = "Start over" if _is_account_gone else "Try again"
	_try_again.show()


func _on_try_again_pressed() -> void:
	if _is_account_gone:
		_client.sign_out()

	@warning_ignore("missing_await")
	_sign_in()


## Only for the chat of an alliance. The sample of the profiles shows all that an alliance has.
func _on_alliance_pressed() -> void:
	var alliance := _client.alliance
	var is_member := alliance.mine() != null
	var result := await alliance.leave() if is_member else await alliance.found("The Hall")
	if not result.ok:
		_tell("Alliance: %s" % result.reason)
	var mine := alliance.mine()
	_server_panel.alliance_id = mine.id if mine else ""


func _on_build_finished(build: FourXBuild) -> void:
	_tell(
		"The %s is now level %d." % [Wording.building(build.building_id, build.slot), build.level]
	)


func _on_training_finished(training: FourXTraining) -> void:
	_tell("%d × %s trained." % [training.count, training.unit_id])


func _on_healing_finished(healing: FourXHealing) -> void:
	_tell("%d × %s healed." % [healing.count, healing.unit_id])


func _on_research_finished(job: FourXResearch) -> void:
	_tell("Research of %s reached level %d." % [job.research_id, job.level])


func _on_perk_ended(perk: FourXPerk) -> void:
	_tell("The %s doesn't work any more." % perk.item_id)


func _on_level_reached(level: int) -> void:
	_tell("You reached VIP level %d." % level)


func _on_report_arrived(report: FourXReport) -> void:
	_tell("New report: %s" % Wording.report(report))


## What there is to show. It gets shorter when the last of something is gone that the pack has taken
## out.
func _list() -> Array:
	return [
		_client.resource_ids(),
		_client.role_ids(),
		_client.item_ids(),
		_client.building_ids(),
		_client.unit_ids(),
		_client.research_ids(),
	]


## One row for each resource, role, item, unit and research in the game's pack, and for each
## building the base may have.
func _add_rows() -> void:
	_listed = _list()
	for resource_id: String in _client.resource_ids():
		var label := Label.new()
		_resources.add_child(label)
		_resource_labels[resource_id] = label

	_vip_row = VipRow.new(_client)
	_vip_row.told.connect(_tell)
	_vip.add_child(_vip_row)
	_daily_reward_row = DailyRewardRow.new(_client)
	_daily_reward_row.told.connect(_tell)
	_daily_reward.add_child(_daily_reward_row)
	_quest_list = QuestList.new(_client)
	_quest_list.told.connect(_tell)
	_quests.add_child(_quest_list)
	_store_list = StoreList.new(_client)
	_store_list.told.connect(_tell)
	_store.add_child(_store_list)
	_event_rewards = EventRewards.new(_client)
	_event_rewards.told.connect(_tell)
	_event_claims.add_child(_event_rewards)
	_event_ranking = EventRanking.new(_client)
	_event_ranking.told.connect(_tell)
	_event_places.add_child(_event_ranking)
	_prize_list = PrizeList.new(_client)
	_prize_list.told.connect(_tell)
	_prizes.add_child(_prize_list)

	for kind: String in [FourXChat.WORLD, FourXChat.ALLIANCE]:
		var box := ChatBox.new(_client, kind)
		box.told.connect(_tell)
		_chats.add_child(box)
		_chat_boxes.append(box)
	_inbox = Inbox.new(_client)
	_inbox.told.connect(_tell)
	_reports.add_child(_inbox)
	_account_row = AccountRow.new(_client)
	_account_row.told.connect(_tell)
	_account_row.deleted.connect(_on_account_deleted)
	_account.add_child(_account_row)

	for role_id: String in _client.role_ids():
		_add_row(RoleRow.new(_client, role_id), _role)
	for item_id: String in _client.item_ids():
		var row := ItemRow.new(_client, item_id)
		row.told.connect(_tell)
		_add_row(row, _items)
	for building_id: String in _client.building_ids():
		for slot: int in _client.slots_of(building_id):
			_add_row(BuildingRow.new(_client, building_id, slot), _buildings)
	for unit_id: String in _client.unit_ids():
		_add_row(HealingRow.new(_client, unit_id), _healing)
		_add_row(UnitRow.new(_client, unit_id), _units)
	for research_id: String in _client.research_ids():
		_add_row(ResearchRow.new(_client, research_id), _research)

	_base.show()


func _show_rows() -> void:
	var ranked_event := _event_ranking.event if _event_ranking else null
	_clear_rows()
	_add_rows()
	_event_ranking.event = ranked_event
	_redraw()


func _add_row(row: OrderRow, container: Container) -> void:
	row.refused.connect(_tell)
	container.add_child(row)
	_rows.append(row)


func _clear_rows() -> void:
	_base.hide()
	for label: Label in _resource_labels.values():
		label.queue_free()
	for row: OrderRow in _rows:
		row.queue_free()
	for box: ChatBox in _chat_boxes:
		box.queue_free()
	if _daily_reward_row:
		_vip_row.queue_free()
		_daily_reward_row.queue_free()
		_quest_list.queue_free()
		_store_list.queue_free()
		_event_rewards.queue_free()
		_event_ranking.queue_free()
		_prize_list.queue_free()
		_inbox.queue_free()
	if _account_row:
		_account_row.queue_free()
	_resource_labels.clear()
	_rows.clear()
	_chat_boxes.clear()
	_vip_row = null
	_daily_reward_row = null
	_quest_list = null
	_store_list = null
	_event_rewards = null
	_event_ranking = null
	_prize_list = null
	_inbox = null
	_account_row = null


func _redraw() -> void:
	if not _client.is_signed_in() or _client.is_update_required():
		return
	if _base.visible and _list() != _listed:
		_show_rows()
		return

	_status.text = "Online" if _client.is_online() else "No connection. Trying again…"
	_jobs.text = Wording.all_running(_client)
	_events.text = Wording.all_events(_client)
	_hospital.text = Wording.hospital(_client)
	for resource_id: String in _resource_labels:
		_resource_labels[resource_id].text = Wording.resource(_client, resource_id)
	if _daily_reward_row:
		_vip_row.redraw()
		_daily_reward_row.redraw()
		_quest_list.redraw()
		_store_list.redraw()
		_event_rewards.redraw()
		_event_ranking.redraw()
		_prize_list.redraw()
		_inbox.redraw()
		_account_row.redraw()
	for box: ChatBox in _chat_boxes:
		box.redraw()
	for row: OrderRow in _rows:
		row.redraw()


## One price of the pack that the client goes by now.
func _tell_price(when: String) -> void:
	_tell("%s: a guard %s." % [when, Wording.cost(_client.cost_of_training("guard", 1)).to_lower()])


func _tell(text: String) -> void:
	_news.insert(0, "%s  %s" % [Time.get_time_string_from_system(), text])
	_news = _news.slice(0, NEWS_LINES)
	_news_label.text = "\n".join(_news)
