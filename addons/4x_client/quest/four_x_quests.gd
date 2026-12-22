class_name FourXQuests
extends FourXPart
## What the player can do next, and the rewards for it. It is [member FourXClient.quests].
##
## The server counts what the player does, and this part never works out progress by itself. It
## reads the quests again when somebody asks after an order, after the end of a job, or once a new
## day or week of the game has started.

const KeptAnswer := preload("../part/kept_answer.gd")
const QuestBoard := preload("quest_board.gd")

const PATH := "quests"

var _kept: KeptAnswer


func _init(keeper: PartKeeper) -> void:
	super(keeper)
	keeper.follows_base = true
	_kept = keeper.keep(PATH, QuestBoard.of)


## Every quest in the pack's order, locked ones too. Empty for a pack without quests. The server's
## pack counts, so after an update there can be one that the game has no words for yet.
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
## [br]- [code]QUEST_LOCKED[/code]: something else comes first. The quest says what.
## [br]- [code]STEP_NOT_REACHED[/code]: there is still something to do. A quest that has just
## started over gives this too, and what it had waiting, the server has paid.
## [br]- [code]ALREADY_CLAIMED[/code]: the reward was claimed before.
func claim(quest_id: String, step: int) -> FourXClaim:
	return await _keeper.claim("%s/%s/claim" % [PATH, quest_id.uri_encode()], {"step": step})


func _board() -> QuestBoard:
	var known: QuestBoard = _kept.ask()
	return known if known else QuestBoard.new()
