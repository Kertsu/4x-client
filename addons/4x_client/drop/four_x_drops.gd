class_name FourXDrops
extends FourXPart
## What can come out of an item that gives something by chance, how likely each of it is, and how
## long it is until something good comes for sure. It is [member FourXClient.drops], and
## [method FourXClient.use_item] opens such an item.
##
## Only the server has the tables with the chances, so all of this comes from there, for the items
## that a game asks about. Which table an item rolls on is in the game's pack.
##
## The answers are right when the result of [method FourXClient.use_item] comes. Only if the
## connection fails right after the item was opened, its result comes half a minute later without
## that.

const Answer := preload("../connection/answer.gd")
const DropTable := preload("drop_table.gd")
const Guarantees := preload("guarantees.gd")
const KeptAnswer := preload("../part/kept_answer.gd")
const Pack := preload("../pack/pack.gd")
const RollCounts := preload("roll_counts.gd")

const PATH := "/drops/%s"

## How long a table is tried before [method refusal_of] says that it can't be read, like an order.
const PATIENCE_SECONDS := 30.0

var _pack: Pack
var _guarantees: Guarantees
## By id, for every table that somebody has asked about.
var _tables: Dictionary[String, KeptAnswer] = {}
## Why the last read of a table gave nothing, by its id.
var _failures: Dictionary[String, String] = {}


func _init(keeper: PartKeeper, pack: Pack, guarantees: Guarantees) -> void:
	super(keeper)
	_pack = pack
	_guarantees = guarantees
	keeper.stopped.connect(_forget)
	pack.replaced.connect(_forget_failures)


## Whether the server has said all there is to know about this item, also when that is that it hides
## the chances. While it is false, a [method guaranteed_in] of 0 means nothing yet. True for an item
## that gives nothing by chance. Without an item it is about every item that was asked about.
##
## The chances come first. So while it is false they can be there already, and only the guarantee
## isn't known yet.
func is_known(item_id: String = "") -> bool:
	if not _keeper.find_base():
		return false
	if not item_id:
		return super() and (not _is_any_guaranteed() or _guarantees.ask() != null)

	var table_id := _table_id_of(item_id)
	if not table_id:
		return true

	var table := _ask_table(table_id)
	return table != null and (not table.has_guarantee or _guarantees.ask() != null)


## Everything that can come out of one of this item, in the order of the server's table. These are
## the chances of an ordinary roll: a guarantee isn't counted in, so show [method guaranteed_in]
## beside them.
##
## When it is empty, [method refusal_of] says why.
func chances_of(item_id: String) -> Array[FourXChance]:
	var table := _find_table(item_id)
	return table.chances.duplicate() if table else ([] as Array[FourXChance])


## Why [method chances_of] is empty. Never sell an item for money while there is a reason here:
## [br]- [code]ODDS_HIDDEN[/code]: the server's pack hides the chances of this item.
## [br]- [code]UNKNOWN_DROP[/code]: the server has no such table. Its pack isn't the game's.
## [br]- [constant FourXResult.NO_ANSWER]: no answer for half a minute, because there is no
## connection, or because very many tables wait on a slow one.
## [br]- [code]SERVER_BUSY[/code], or [code]HTTP_500[/code] and the like: the server couldn't say.
## [br]- [constant FourXResult.ANSWER_UNREADABLE]: this version of the add-on can't read the answer.
## [br]- Any other code a newer engine has.
##
## The client goes on trying while somebody asks, except for a while after the first two.
##
## Empty when the chances are there, while the first answer is still on its way, and for an item
## that gives nothing by chance. When there are no chances and no reason either, [method is_known]
## tells the last two apart: it is false while the answer is on its way.
func refusal_of(item_id: String) -> String:
	var table := _find_table(item_id)
	return table.refusal if table else str(_failures.get(_table_id_of(item_id), ""))


## Within how many more of this item one of those with [member FourXChance.is_guaranteed] comes up
## for sure. 1 means the next one. 0 without a guarantee, for a table that hides its chances, and
## until [method is_known].
##
## Some items count together, because the server's table says so. Then opening one brings the others
## closer, too.
func guaranteed_in(item_id: String) -> int:
	var table := _find_table(item_id)
	if not table or not table.has_guarantee:
		return RollCounts.NO_GUARANTEE

	var counts := _guarantees.ask()
	return (
		counts.guaranteed_in(_table_id_of(item_id), item_id) if counts else RollCounts.NO_GUARANTEE
	)


## Empty for an item that gives nothing by chance.
func _table_id_of(item_id: String) -> String:
	return _pack.items[item_id].drop if item_id in _pack.items else ""


## Null when nothing is known about it.
func _find_table(item_id: String) -> DropTable:
	var table_id := _table_id_of(item_id)
	return _ask_table(table_id) if table_id and _keeper.find_base() else null


func _ask_table(table_id: String) -> DropTable:
	if table_id not in _tables:
		var kept := _keeper.keep(PATH % table_id.uri_encode(), DropTable.of)
		kept.to_refused_state = DropTable.refused
		kept.reader.patience_seconds = PATIENCE_SECONDS
		kept.reader.answered.connect(_on_answered.bind(table_id))
		_tables[table_id] = kept
	return _tables[table_id].ask()


## Whether one of the tables that are known has a guarantee.
func _is_any_guaranteed() -> bool:
	return _tables.values().any(
		func(kept: KeptAnswer) -> bool:
			var table: DropTable = kept.find_state()
			return table != null and table.has_guarantee
	)


## It comes after the state that was made of `answer`.
func _on_answered(answer: Answer, table_id: String) -> void:
	# A game that hears of the state can have signed the player out by now.
	if table_id not in _tables or _tables[table_id].find_state():
		_failures.erase(table_id)
		return

	var failure := FourXResult.ANSWER_UNREADABLE if answer.is_ok() else answer.code()
	if failure != _failures.get(table_id, ""):
		_failures[table_id] = failure
		changed.emit()


## They were about the tables of another pack.
func _forget_failures() -> void:
	_failures.clear()


func _forget() -> void:
	for kept: KeptAnswer in _tables.values():
		_keeper.let_go(kept)
	_tables.clear()
	_failures.clear()
