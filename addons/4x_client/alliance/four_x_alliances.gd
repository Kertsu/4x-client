class_name FourXAlliances
extends FourXPart
## The alliance the player is in, founding one and leaving it. It is [member FourXClient.alliance].
##
## The members of an alliance don't fight each other. Every player is in one at most.
##
## Other players come, go and change how they look, and nobody tells the client. So while somebody
## asks, it reads the alliance again every half a minute, and [signal FourXPart.changed] tells when
## it has.
##
## After every order here, this part and the base are up to date when the result comes, and the map
## is read again as soon as somebody asks for it. Only if the connection fails right after the order
## ran, its result comes half a minute later without that.

const Answer := preload("../connection/answer.gd")
const FoundingRules := preload("founding_rules.gd")
const JsonRecord := preload("../shared/json_record.gd")
const KeptAnswer := preload("../part/kept_answer.gd")
const Membership := preload("membership.gd")
const Pack := preload("../pack/pack.gd")

const PATH := "alliance"

const MS_PER_SECOND := 1000

var _pack: Pack
var _kept: KeptAnswer
## When the player can be in another alliance, as far as the client knows.
var _wait_ends_ms := FoundingRules.NO_WAIT_MS


func _init(keeper: PartKeeper, pack: Pack) -> void:
	super(keeper)
	_pack = pack
	_kept = keeper.keep(PATH, _to_membership)
	keeper.stopped.connect(_forget_wait)


## The player's alliance. Null for a player in none, and until [method FourXPart.is_known].
func mine() -> FourXAlliance:
	return _membership().alliance


## Whether the base with this id, such as [member FourXMapBase.id], is of another member of the
## player's alliance. It is false for the player's own base, which the map knows by
## [member FourXMapBase.is_own], and false until [method FourXPart.is_known]. Ask it for every base
## on the screen, as often as you draw.
func is_ally(base_id: String) -> bool:
	return base_id in _membership().ally_ids


## Everything that stands in the way of founding an alliance with this name and tag. Empty when the
## client sees nothing. The first entry has the reason the server would give. Leave the tag out in a
## game without tags. Until [method FourXPart.is_known], the client doesn't know whether the player
## is in an alliance.
##
## What only the server knows isn't here, see [method found]: whether the name or the tag is taken
## or banned, and how long the player has to wait after they left an alliance in a way that the
## client can't be sure of. That is before signing in, without an answer, or because somebody else
## ended it.
func missing_for_founding(alliance_name: String, tag: String = "") -> Array[FourXMissing]:
	if not _keeper.find_base():
		return [FourXMissing.new(FourXResult.NOT_SIGNED_IN)]

	var is_member := mine() != null
	return FoundingRules.missing(
		_pack, is_member, _wait_ends_ms, alliance_name, tag, _keeper.now_ms()
	)


## Founds an alliance, with the player as its leader and only member. It is free. Spaces at the
## ends of the name don't count, but those of the tag do. Either every alliance of a game has a tag
## or none has, by its content pack. Leave it out for none.
##
## Refusals, besides those of every order (see [method FourXClient.upgrade]):
## [br]- [code]BAD_REQUEST[/code]: the name is empty, or one of the two is longer than 64
## characters.
## [br]- [code]ALREADY_IN_ALLIANCE[/code]: the player has to leave the other one first.
## [br]- [code]ALLIANCE_COOLDOWN[/code]: the player was in one too short a time ago.
## [br]- [code]INVALID_NAME[/code]: it has nothing but spaces.
## [br]- [code]NAME_NOT_ALLOWED[/code]: the game doesn't want such a name.
## [br]- [code]INVALID_TAG[/code]: it is too short or too long, has something else in it than
## letters and digits, is missing, or is there in a game without tags.
## [br]- [code]TAG_NOT_ALLOWED[/code]: the game doesn't want such a tag.
## [br]- [code]NAME_TAKEN[/code], [code]TAG_TAKEN[/code]: another alliance of this world has it.
## Capital letters make no difference.
func found(alliance_name: String, tag: String = "") -> FourXResult:
	var body := {"name": alliance_name}
	# Without tags in the pack, the engine refuses an empty one too.
	if tag:
		body["tag"] = tag
	return _result_of(await _keeper.give_order(PATH, body))


## Leaves the alliance. When its leader leaves, the member with the highest rank leads it from then
## on, and of several the one who has been in longest. When nobody is left, the alliance is gone,
## and its name and tag are free at once.
##
## A game can make players wait before they are in another one. The client counts that from here,
## see [method missing_for_founding]. It is known once this has given its result, which can be a
## moment after [method mine] is null.
##
## Refusals, besides those of every order (see [method FourXClient.upgrade]):
## [br]- [code]NOT_IN_ALLIANCE[/code]: the player is in none.
func leave() -> FourXResult:
	var base := _keeper.find_base()
	var answer := await _keeper.give_order(PATH + "/leave")
	# A game that hears of the change can have signed another player in by now.
	var base_now := _keeper.find_base()
	if answer.is_ok() and base_now != null and base_now.id == base.id:
		# The server did it before it answered, so this is late rather than early.
		var wait_ms := _pack.alliance.wait_seconds * MS_PER_SECOND
		_wait_ends_ms = _keeper.ms_at(answer.received_ticks_ms) + wait_ms
		changed.emit()

	return _result_of(answer)


func _forget_wait() -> void:
	_wait_ends_ms = FoundingRules.NO_WAIT_MS


func _to_membership(answer: JsonRecord, at_ms: int) -> Membership:
	return Membership.of(answer, at_ms, _keeper.find_base().id)


func _membership() -> Membership:
	var known: Membership = _kept.ask()
	return known if known else Membership.new()


func _result_of(answer: Answer) -> FourXResult:
	if answer.is_ok():
		return FourXResult.success()

	return FourXResult.refusal(answer.code(), answer.message())
