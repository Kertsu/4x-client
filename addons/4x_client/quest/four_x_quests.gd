class_name FourXQuests
extends FourXPart
## What the player can do next, and the rewards for it. It is [member FourXClient.quests].
##
## The server counts what the player does, and this part never works out progress by itself. It
## reads the quests again when somebody asks after an order, after the end of a job, or once a new
## day or week of the game has started, or a quest that the pack gives a moment to start.

const JsonRecord := preload("../shared/json_record.gd")
const KeptAnswer := preload("../part/kept_answer.gd")
const OrderRules := preload("../order/order_rules.gd")
const Pack := preload("../pack/pack.gd")
const QuestBoard := preload("quest_board.gd")
const QuestStarts := preload("quest_starts.gd")

const PATH := "quests"

var _kept: KeptAnswer
var _pack: Pack
## When the server gave what is known.
var _read_ms := 0


func _init(keeper: PartKeeper, pack: Pack) -> void:
	super(keeper)
	_pack = pack
	keeper.follows_base = true
	_kept = keeper.keep(PATH, _to_board)


## Every quest in the pack's order, locked ones too. Empty for a pack without quests. The server's
## pack counts, so after an update there can be one that the game has no words for yet.
##
## One that starts later is here from that moment on, for whoever asks. When the pack hides its
## quests from clients, only the server knows the moment, and it is here after the next read. One
## that was taken out is here for as long as it has a step to claim.
func all() -> Array[FourXQuest]:
	return _board().quests.duplicate()


## How many rewards can be claimed now, for a badge.
func waiting() -> int:
	return _board().waiting()


## Seconds until [param quest] starts over, or [constant @GDScript.INF] for one that never does. It
## doesn't depend on the phone's clock.
func time_left(quest: FourXQuest) -> float:
	return _keeper.seconds_until(quest.resets_ms)


## Claims the reward of the step with this [member FourXQuestStep.index].
## [member FourXClaim.reward] is what the base got. When the result comes, the quests and the base
## are up to date, also a quest that this claim opens. Only if the connection fails right after the
## claim ran, its result comes half a minute later without that.
##
## Refusals, besides those of every order (see [method FourXClient.upgrade]):
## [br]- [code]UNKNOWN_QUEST[/code]: the server's pack has no such quest.
## [br]- [code]UNKNOWN_STEP[/code]: the quest has no such step.
## [br]- [code]BAD_REQUEST[/code]: the step is below 0.
## [br]- [code]QUEST_UNAVAILABLE[/code]: the quest starts later.
## [br]- [code]QUEST_LOCKED[/code]: something else comes first. The quest says what.
## [br]- [code]STEP_NOT_REACHED[/code]: there is still something to do. A quest that has just
## started over gives this too, and what it had waiting, the server has paid.
## [br]- [code]ALREADY_CLAIMED[/code]: the reward was claimed before.
func claim(quest_id: String, step: int) -> FourXClaim:
	return await _keeper.claim("%s/%s/claim" % [PATH, quest_id.uri_encode()], {"step": step})


func _board() -> QuestBoard:
	var known: QuestBoard = _kept.find_state()
	if known:
		_kept.ask_until(QuestStarts.next_look_ms(known, _read_ms, _pack))
	else:
		_kept.ask()
	return known if known else QuestBoard.new()


func _to_board(answer: JsonRecord, at_ms: int) -> QuestBoard:
	_read_ms = at_ms
	var board := QuestBoard.of(answer, at_ms)
	for quest: FourXQuest in board.quests:
		_leave_out_retired(quest.missing)
		for step: FourXQuestStep in quest.steps:
			_leave_out_retired(step.missing)
	return board


func _leave_out_retired(missing: Array[FourXMissing]) -> void:
	OrderRules.leave_out_retired(_pack, _keeper.find_base(), missing, _keeper.now_ms())
