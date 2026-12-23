class_name FourXAlliances
extends FourXPart
## The alliance the player is in, founding, joining and leaving one, letting others in, and leading
## it. It is [member FourXClient.alliance].
##
## The members of an alliance don't fight each other. Every player is in one at most.
##
## Other players come, go and change how they look, and nobody tells the client. So while somebody
## asks, it reads the alliance again every half a minute, and [signal FourXPart.changed] tells when
## it has. So a player who was sent away sees it within that time. While the player waits to be let
## in, it is every ten seconds, and so it is for [method requests].
##
## After every order here, this part and the base are up to date when the result comes, and the map
## is read again as soon as somebody asks for it. Only if the connection fails right after the order
## ran, its result comes half a minute later without that.

const Answer := preload("../connection/answer.gd")
const Clock := preload("../time/clock.gd")
const FoundingRules := preload("founding_rules.gd")
const JoiningRules := preload("joining_rules.gd")
const JoinRequests := preload("join_requests.gd")
const JsonRecord := preload("../shared/json_record.gd")
const KeptAnswer := preload("../part/kept_answer.gd")
const LeadingRules := preload("leading_rules.gd")
const Membership := preload("membership.gd")
const Pack := preload("../pack/pack.gd")
const Request := preload("../connection/request.gd")

const PATH := "alliance"
## Under no base, because every player can see it.
const LOOKUP_PATH := "/alliances/%s"
## The most characters that the engine takes in place of an id in an address. For more it has
## another refusal than for everything else that is no id.
const LONGEST_ID_IN_PATH := 100

const MS_PER_SECOND := 1000

var _pack: Pack
var _kept: KeptAnswer
var _requests: JoinRequests
## What the server said before the last time. Null until then.
var _before: Membership
## To call when somebody has come or gone, because the map shows who is in which alliance.
var _outdate_map: Callable
## When the player can be in another alliance, as far as the client knows.
var _wait_ends_ms := FoundingRules.NO_WAIT_MS


func _init(keeper: PartKeeper, pack: Pack, clock: Clock, outdate_map: Callable) -> void:
	super(keeper)
	_pack = pack
	_outdate_map = outdate_map
	_kept = keeper.keep(PATH, _to_membership)
	_kept.taken.connect(_on_taken)
	_requests = JoinRequests.new(keeper, clock)
	_requests.found_nobody_in.connect(_kept.outdate)
	keeper.stopped.connect(_forget_player)


## False until the server has answered once since [method FourXClient.sign_in]. It isn't about
## [method requests], which are read only when somebody asks for them.
func is_known() -> bool:
	return _kept.ask() != null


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
	return await _get_out(PATH + "/leave")


## Shows any alliance of the server, by its id. A player gets that from somebody who is in it, from
## [member FourXAlliance.id]. The answer is from this moment and isn't kept, so call this once and
## not for every frame.
##
## Refusals, besides [constant FourXResult.NO_ANSWER], [constant FourXResult.NOT_SIGNED_IN] and
## [code]SERVER_BUSY[/code]:
## [br]- [code]UNKNOWN_ALLIANCE[/code]: there is none with this id, or not any more.
## [br]- [code]BAD_REQUEST[/code]: this isn't an id, for example because a part is missing or there
## is a space at an end.
func look_up(alliance_id: String) -> FourXAllianceLookup:
	var base := _keeper.find_base()
	var id := alliance_id.uri_encode()
	var answer := Answer.refusal("BAD_REQUEST")
	if not base or id.length() <= LONGEST_ID_IN_PATH:
		answer = await _keeper.look_up(LOOKUP_PATH % id)
	var lookup := FourXAllianceLookup.new()
	if not answer.is_ok():
		lookup.reason = answer.code()
		lookup.message = answer.message()
		return lookup

	var problems: Array[String] = []
	var alliance := FourXAlliance.of(JsonRecord.of(answer.body, "", problems), base.id)
	if not problems.is_empty():
		lookup.reason = FourXResult.ANSWER_UNREADABLE
		lookup.message = problems[0]
		return lookup

	lookup.ok = true
	lookup.alliance = alliance
	return lookup


## The id of the alliance that the player has asked to join and that hasn't decided yet. Empty for
## none, and until [method FourXPart.is_known].
##
## When it is empty all of a sudden, [method mine] says why: it is there for a player who was let
## in. Otherwise they were turned away, or the alliance is gone, which [method look_up] can tell.
func asked() -> String:
	return _membership().asked_id


## What stands in the way of asking to join an alliance, as far as the client can tell. Empty when
## it sees nothing. It is [code]ALREADY_IN_ALLIANCE[/code] or [code]ALLIANCE_COOLDOWN[/code], and
## the client knows about the wait what it knows in [method missing_for_founding].
func missing_for_asking() -> Array[FourXMissing]:
	if not _keeper.find_base():
		return [FourXMissing.new(FourXResult.NOT_SIGNED_IN)]

	return JoiningRules.missing(mine() != null, _wait_ends_ms, _keeper.now_ms())


## Asks to join an alliance. The player is in as soon as somebody there approves. A player waits for
## one alliance at most, so this takes back what they asked before. Asking the same one again puts
## them at the end of its list.
##
## Refusals, besides those of every order (see [method FourXClient.upgrade]). What the player asked
## before stays then:
## [br]- [code]BAD_REQUEST[/code], [code]UNKNOWN_ALLIANCE[/code]: as in [method look_up].
## [br]- [code]ALREADY_IN_ALLIANCE[/code]: the player has to leave theirs first.
## [br]- [code]WRONG_WORLD[/code]: the alliance is in another world.
## [br]- [code]ALLIANCE_COOLDOWN[/code]: the player was in one too short a time ago.
func ask_to_join(alliance_id: String) -> FourXResult:
	return _result_of(await _keeper.give_order(PATH + "/request", {"allianceId": alliance_id}))


## Takes back what the player asked with [method ask_to_join].
##
## Refusals, besides those of every order (see [method FourXClient.upgrade]):
## [br]- [code]UNKNOWN_REQUEST[/code]: there is nothing to take back. The player can have been let
## in or turned away a moment before.
func cancel_request() -> FourXResult:
	return _result_of(await _keeper.give_order(PATH + "/request", null, Request.DELETE))


## Everybody who asks to join the player's alliance, oldest first. Every member can see them. Empty
## for a player in none, and until [method are_requests_known]. The names come a moment later, see
## [member FourXJoinRequest.name].
##
## They are read only while somebody asks for them here, so ask while the player looks at them.
func requests() -> Array[FourXJoinRequest]:
	return _requests.ask() if mine() else ([] as Array[FourXJoinRequest])


## Whether the server has told who asks to join. While it is false, an empty [method requests]
## doesn't mean that nobody does. It is false for a player in no alliance. Asking this also makes
## the client read them.
func are_requests_known() -> bool:
	return mine() != null and _requests.is_known()


## What stands in the way of letting somebody in, as far as the client can tell. Empty when it sees
## nothing. It is [code]NOT_IN_ALLIANCE[/code] or [code]ALLIANCE_FULL[/code]. Whether the player may
## decide it, only the server knows, unless they lead the alliance.
func missing_for_approving() -> Array[FourXMissing]:
	if not _keeper.find_base():
		return [FourXMissing.new(FourXResult.NOT_SIGNED_IN)]
	var alliance := mine()
	if not alliance:
		return [FourXMissing.new("NOT_IN_ALLIANCE")]

	return JoiningRules.missing_for_approving(_pack, alliance.members.size())


## Lets somebody in who has asked, by [member FourXJoinRequest.base_id]. The leader can do that, and
## in some games members of a high rank.
##
## Refusals, besides those of every order (see [method FourXClient.upgrade]). None of them ends a
## request:
## [br]- [code]NOT_IN_ALLIANCE[/code]: the player is in none any more.
## [br]- [code]NOT_PERMITTED[/code]: the player may not decide this.
## [br]- [code]UNKNOWN_REQUEST[/code]: it is gone. They took it back, asked another alliance or are
## in one, or somebody else has decided.
## [br]- [code]ALLIANCE_FULL[/code]: it has as many members as the game allows.
## [br]- [code]RANK_FULL[/code]: the rank that new members get has no room.
func approve(base_id: String) -> FourXResult:
	return _result_of(await _keeper.give_order(PATH + "/approve", {"baseId": base_id}))


## Turns somebody away who has asked. They can ask again. The refusals are those of
## [method approve], but it doesn't matter whether there is room.
func reject(base_id: String) -> FourXResult:
	return _result_of(await _keeper.give_order(PATH + "/reject", {"baseId": base_id}))


## What stands in the way of giving the player's alliance this description. Empty when the client
## sees nothing. The first entry has the reason the server would give. Until
## [method FourXPart.is_known], the client knows of no alliance, so that is
## [code]NOT_IN_ALLIANCE[/code]. Ask it while the player writes: [code]DESCRIPTION_TOO_LONG[/code]
## says how long the text is and may be.
##
## The other three orders of a leader have no such question. What they need is in [method mine]: who
## leads the alliance and who is in it.
func missing_for_describing(description: String) -> Array[FourXMissing]:
	if not _keeper.find_base():
		return [FourXMissing.new(FourXResult.NOT_SIGNED_IN)]
	var alliance := mine()
	if not alliance:
		return [FourXMissing.new("NOT_IN_ALLIANCE")]

	var is_leader := alliance.leader_id == _keeper.find_base().id
	return LeadingRules.missing_for_describing(is_leader, description)


## Gives the player's alliance another [member FourXAlliance.description], which every player can
## read. It can have several lines and is kept as it is, with the spaces at its ends. An empty one
## takes it away. Only the leader can do this.
##
## Refusals, besides those of every order (see [method FourXClient.upgrade]):
## [br]- [code]NOT_IN_ALLIANCE[/code]: the player is in none any more.
## [br]- [code]NOT_PERMITTED[/code]: the player doesn't lead it.
## [br]- [code]DESCRIPTION_TOO_LONG[/code]: it has more than 500 characters. Most emojis count as
## two or more.
func set_description(description: String) -> FourXResult:
	var body := {"description": description}
	return _result_of(await _keeper.give_order(PATH + "/description", body, Request.PUT))


## Sends a member away, by [member FourXAllianceMember.base_id]. The leader can do that with
## everybody else, and in some games members of a high rank with those below them. The client
## doesn't know ranks, so only the server can tell. They wait before the next alliance like somebody
## who left, and can ask to join this one again after that.
##
## Refusals, besides those of every order (see [method FourXClient.upgrade]):
## [br]- [code]NOT_IN_ALLIANCE[/code]: the player is in none any more.
## [br]- [code]NOT_PERMITTED[/code]: the player may not do this, or not with this member.
## [br]- [code]UNKNOWN_MEMBER[/code]: they aren't in the alliance any more, or it is the player. To
## go, there is [method leave].
## [br]- [code]BAD_REQUEST[/code]: this isn't an id.
func kick(base_id: String) -> FourXResult:
	return _result_of(await _keeper.give_order(PATH + "/kick", {"baseId": base_id}))


## Makes another member the leader, by [member FourXAllianceMember.base_id]. The player stays in the
## alliance as a member, and only the new leader can give the lead back. Only the leader can do
## this.
##
## The refusals are those of [method kick].
func hand_over_to(base_id: String) -> FourXResult:
	return _result_of(await _keeper.give_order(PATH + "/leader", {"baseId": base_id}))


## Ends the player's alliance for everybody in it, at once and for good. Its name and tag are free,
## and whoever asked to join it doesn't any more. The server doesn't ask whether they are sure, so
## let the player confirm it first. Only the leader can do this.
##
## Every member has to wait before the next alliance, as after [method leave].
##
## Refusals, besides those of every order (see [method FourXClient.upgrade]):
## [br]- [code]NOT_IN_ALLIANCE[/code]: the player is in none any more.
## [br]- [code]NOT_PERMITTED[/code]: the player doesn't lead it.
func disband() -> FourXResult:
	return await _get_out(PATH + "/disband")


## Gives an order after which the player is in no alliance and has to wait for the next.
func _get_out(path: String) -> FourXResult:
	var base := _keeper.find_base()
	var answer := await _keeper.give_order(path)
	# A game that hears of the change can have signed another player in by now.
	var base_now := _keeper.find_base()
	if answer.is_ok() and base_now != null and base_now.id == base.id:
		# The server did it before it answered, so this is late rather than early.
		var wait_ms := _pack.alliance.wait_seconds * MS_PER_SECOND
		_wait_ends_ms = _keeper.ms_at(answer.received_ticks_ms) + wait_ms
		changed.emit()

	return _result_of(answer)


func _forget_player() -> void:
	_wait_ends_ms = FoundingRules.NO_WAIT_MS
	_before = null


## The player can have been let in or put out without an order of their own.
func _on_taken(membership: Membership) -> void:
	if _before and _before.alliance_id() != membership.alliance_id():
		_requests.forget()
	if _before and not _before.has_same_people_as(membership):
		_outdate_map.call()
	_before = membership


func _to_membership(answer: JsonRecord, at_ms: int) -> Membership:
	return Membership.of(answer, at_ms, _keeper.find_base().id)


func _membership() -> Membership:
	var known: Membership = _kept.ask()
	return known if known else Membership.new()


func _result_of(answer: Answer) -> FourXResult:
	if answer.is_ok():
		return FourXResult.success()

	return FourXResult.refusal(answer.code(), answer.message())
