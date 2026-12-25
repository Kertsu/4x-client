class_name FourXAlliances
extends FourXPart
## The alliance the player is in, founding, joining and leaving one, letting others in, leading it,
## its name and tag, its ranks and titles and what they pay, writing to everybody in it, and helping
## each other to build. It is [member FourXClient.alliance].
##
## The members of an alliance don't fight each other. Every player is in one at most.
##
## Other players come and go, and the server tells of that at once, see
## [member FourXHttpConnection.has_live_updates]. It doesn't tell when they change how they look,
## and not everybody can have live updates. So while somebody asks, the client also reads the
## alliance again every half a minute, and [signal FourXPart.changed] tells when it has. While the
## player waits to be let in, it is every ten seconds, and so it is for [method requests] and
## [method announcements].
##
## After every order here, this part and the base are up to date when the result comes, and the map
## is read again as soon as somebody asks for it. Only if the connection fails right after the order
## ran, its result comes half a minute later without that.

const AnnouncingRules := preload("announcing_rules.gd")
const Announcements := preload("announcements.gd")
const Answer := preload("../connection/answer.gd")
const BuildHelp := preload("build_help.gd")
const Clock := preload("../time/clock.gd")
const FoundingRules := preload("founding_rules.gd")
const HelpWatch := preload("help_watch.gd")
const Hierarchy := preload("hierarchy.gd")
const Identity := preload("identity.gd")
const IdentityRules := preload("identity_rules.gd")
const JoiningRules := preload("joining_rules.gd")
const JoinRequests := preload("join_requests.gd")
const JsonRecord := preload("../shared/json_record.gd")
const KeptAnswer := preload("../part/kept_answer.gd")
const LeadingRules := preload("leading_rules.gd")
const LiveUpdates := preload("../live/live_updates.gd")
const Membership := preload("membership.gd")
const Pack := preload("../pack/pack.gd")
const RankRules := preload("rank_rules.gd")
const Request := preload("../connection/request.gd")
const Rewards := preload("rewards.gd")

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
var _announcements: Announcements
var _rewards: Rewards
var _identity: Identity
var _help_watch: HelpWatch
var _build_help: BuildHelp
## What the server said before the last time. Null until then.
var _before: Membership
## To call when somebody has come or gone or the tag is another one, because the map shows both.
var _outdate_map: Callable
## To call with the id of the alliance whenever the server has said which one it is, or with an
## empty one for none: `func(alliance_id: String) -> void`.
var _tell_alliance: Callable
## When the player can be in another alliance, as far as the client knows.
var _wait_ends_ms := FoundingRules.NO_WAIT_MS


func _init(
	keeper: PartKeeper,
	pack: Pack,
	clock: Clock,
	outdate_map: Callable,
	tell_alliance: Callable,
	live: LiveUpdates
) -> void:
	super(keeper)
	_pack = pack
	_outdate_map = outdate_map
	_tell_alliance = tell_alliance
	_kept = keeper.keep(PATH, _to_membership)
	_kept.follows_pack = false
	_kept.taken.connect(_on_taken)
	_requests = JoinRequests.new(keeper, clock)
	_requests.found_nobody_in.connect(_kept.outdate)
	_announcements = Announcements.new(keeper, clock)
	_announcements.found_elsewhere.connect(_kept.outdate)
	_announcements.changed.connect(changed.emit)
	_rewards = Rewards.new(keeper)
	_identity = Identity.new(keeper, pack, _kept)
	_help_watch = HelpWatch.new(keeper, pack, clock)
	_help_watch.found_nobody_in.connect(_kept.outdate)
	_build_help = BuildHelp.new(keeper, pack, _help_watch)
	_build_help.found_stranger.connect(_kept.outdate)
	keeper.stopped.connect(_forget_player)
	live.members_changed.connect(_kept.outdate)
	live.members_changed.connect(_requests.outdate)
	live.announced.connect(_announcements.outdate)


## False until the server has answered once since [method FourXClient.sign_in]. It isn't about
## [method requests], [method announcements], [method rewards] and [method build_help], which are
## read when somebody asks for them.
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
## in. Otherwise they were turned away, the alliance is gone, which [method look_up] can tell, or it
## takes no requests any more. Then a report of the kind
## [code]alliance.requestDropped[/code] comes within a minute, see [FourXReports].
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
## [br]- [code]ALLIANCE_CLOSED[/code]: the alliance takes no requests. This client can't close one,
## but the server can have some that are.
## [br]- [code]ALLIANCE_COOLDOWN[/code]: the player was in one too short a time ago.
## [br]- [code]REQUIREMENTS_NOT_MET[/code]: the alliance wants more power than the base has. This
## client shows neither.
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
## nothing. It is [code]NOT_IN_ALLIANCE[/code], [code]NOT_PERMITTED[/code] for a player who may not
## decide it, [code]ALLIANCE_FULL[/code] or [code]RANK_FULL[/code]. To turn somebody away, the
## player only needs [code]can("approveRequests")[/code], see [method can].
func missing_for_approving() -> Array[FourXMissing]:
	var missing := _missing_alliance()
	if not missing.is_empty():
		return missing

	if not can(RankRules.APPROVE_REQUESTS):
		missing.append(FourXMissing.new("NOT_PERMITTED"))
	missing.append_array(RankRules.missing_for_newcomer(_pack, _hierarchy()))
	return missing


## Lets somebody in who has asked, by [member FourXJoinRequest.base_id]. They get the lowest rank
## and no title. The player needs [code]can("approveRequests")[/code] for it, see [method can].
##
## Every member gets a report of the kind [code]alliance.memberJoined[/code] about it, the new one
## too, see [FourXReport].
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
## [method hand_over_to] and [method disband] have no such question. What they need is in
## [method mine]: who leads the alliance and who is in it.
func missing_for_describing(description: String) -> Array[FourXMissing]:
	var missing := _missing_alliance()
	if not missing.is_empty():
		return missing

	var is_leader := mine().leader_id == _own_id()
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


## The price of [method change_identity]. The player who makes the change pays it, once for a name
## and a tag together. Without tags in the content pack it is free.
func identity_cost() -> FourXCost:
	return IdentityRules.cost(_pack)


## Everything the player still needs to give their alliance this name and this tag. Empty when the
## client sees nothing in the way. The first entry has the reason the server would give. Until
## [method FourXPart.is_known], that is [code]NOT_IN_ALLIANCE[/code]. One that is empty or the same
## as now stays as it is, needs no wait and costs nothing.
##
## What only the server knows isn't here, see [method change_identity]: whether the name or the tag
## is taken or banned, and how long the alliance has to wait after a change that the client can't be
## sure of. That is one of another member, one from before signing in, one without an answer, and
## one that was made while the client knew the alliance only from more than half a minute ago or was
## reading it. When another member has made the same change within that half minute, the client can
## count up to that much too long.
func missing_for_identity(new_name: String, tag: String = "") -> Array[FourXMissing]:
	var missing := _missing_alliance()
	if not missing.is_empty():
		return missing

	return _identity.missing(can(RankRules.EDIT_IDENTITY), new_name, tag)


## Gives the player's alliance another name, another tag or both. Leave one empty to keep it. An
## alliance can't lose its tag. Spaces at the ends of the name don't count, but those of the tag do.
## Other capital letters are a change. The player needs [code]can("editIdentity")[/code] for it, see
## [method can].
##
## With tags in the content pack, a change can cost something, see [method identity_cost], and the
## whole alliance can have to wait before the next one. What the client knows as the name or the
## tag of now isn't sent. So keep a field that the player doesn't touch up to date with
## [method mine], or leave it empty here. An older name in it is a change, and takes back what
## another member did.
##
## The other members see it within half a minute, and everybody sees the tag on the map within ten
## seconds, while they look. Every member gets a report of the kind
## [code]alliance.tagChanged[/code] about another tag, see [FourXReport]. Nobody is told of another
## name.
##
## Refusals, besides those of every order (see [method FourXClient.upgrade]). Nothing is spent for
## these:
## [br]- [code]BAD_REQUEST[/code]: one of the two is longer than 64 characters.
## [br]- [code]NOT_IN_ALLIANCE[/code]: the player is in none any more.
## [br]- [code]NOT_PERMITTED[/code]: the player may not do this.
## [br]- [code]INVALID_NAME[/code], [code]NAME_NOT_ALLOWED[/code], [code]INVALID_TAG[/code],
## [code]TAG_NOT_ALLOWED[/code]: as in [method found].
## [br]- [code]IDENTITY_COOLDOWN[/code]: a member has changed one of them too short a time ago.
## [br]- [code]NAME_TAKEN[/code], [code]TAG_TAKEN[/code]: another alliance of this world has it.
## Capital letters make no difference.
## [br]- [code]INSUFFICIENT_RESOURCES[/code], [code]INSUFFICIENT_ITEMS[/code]: the base can't pay.
func change_identity(new_name: String, tag: String = "") -> FourXResult:
	return _result_of(await _identity.change(new_name, tag))


## Everything that keeps the player from sending this member away with [method kick], by
## [member FourXAllianceMember.base_id]. Empty when the client sees nothing. The first entry has the
## reason the server would give. Until [method FourXPart.is_known], that is
## [code]NOT_IN_ALLIANCE[/code]. Ask it for every member, to show the button or not.
func missing_for_kicking(base_id: String) -> Array[FourXMissing]:
	var missing := _missing_alliance()
	if not missing.is_empty():
		return missing

	return RankRules.missing_for_kicking(_pack, _hierarchy(), _own_id(), base_id)


## Sends a member away, by [member FourXAllianceMember.base_id]. The leader can do that with
## everybody else, and a member whose rank has [code]kick[/code] with those of a lower rank. They
## wait before the next alliance like somebody who left, and can ask to join this one again after
## that. They come back with the lowest rank and no title.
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
## alliance as a member, and only the new leader can give the lead back. The player gets the rank
## that the new leader had, and the title of the new leader is free. Only the leader can do this.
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


## Every rank of the pack, the lowest first. New members get that one. Empty for a game without
## ranks. The leader is above them all and has none.
func rank_ids() -> Array[String]:
	return _pack.alliance.ranks.keys()


## Every title of the pack, in the pack's order. Empty for a game without titles.
func title_ids() -> Array[String]:
	return _pack.alliance.titles.keys()


## What the pack says about a rank. Null for one it doesn't have.
func find_rank(rank_id: String) -> FourXAllianceRank:
	return _pack.alliance.ranks.get(rank_id)


## What the pack says about a title. Null for one it doesn't have.
func find_title(title_id: String) -> FourXAllianceTitle:
	return _pack.alliance.titles.get(title_id)


## Whether the player may do something in their alliance, by the engine's names:
## [br]- [code]approveRequests[/code]: letting others in and turning them away.
## [br]- [code]kick[/code]: sending members of a lower rank away. For one of them, there is
## [method missing_for_kicking].
## [br]- [code]postAnnouncements[/code]: writing to all members with [method announce]. There is
## [method missing_for_announcing] to ask about the text and the wait, too.
## [br]- [code]editIdentity[/code]: changing the name or the tag with [method change_identity].
## There is [method missing_for_identity] to ask about the rest, too.
##
## The leader can do everything, and a member what the pack says of their rank. In a game without
## ranks, only the leader can do any of it. It is false for a player in no alliance, and until
## [method FourXPart.is_known].
func can(permission: String) -> bool:
	return mine() != null and RankRules.can(_pack, _hierarchy(), _own_id(), permission)


## Everything that keeps the player from giving this member the rank with [method set_rank]. Empty
## when the client sees nothing, also for the rank that they have. The first entry has the reason
## the server would give. Until [method FourXPart.is_known], that is [code]NOT_IN_ALLIANCE[/code].
func missing_for_rank(base_id: String, rank_id: String) -> Array[FourXMissing]:
	var missing := _missing_alliance()
	if not missing.is_empty():
		return missing

	return RankRules.missing_for_rank(_pack, _hierarchy(), _own_id(), base_id, rank_id)


## Gives another member a rank, by [member FourXAllianceMember.base_id] and one of
## [method rank_ids]. If it is too low for the title they have, they lose that. Only the leader can
## do this.
##
## Refusals, besides those of [method kick]:
## [br]- [code]UNKNOWN_RANK[/code]: the server's pack doesn't have it.
## [br]- [code]RANK_FULL[/code]: as many members as the game allows have it.
func set_rank(base_id: String, rank_id: String) -> FourXResult:
	var body := {"baseId": base_id, "rankId": rank_id}
	return _result_of(await _keeper.give_order(PATH + "/rank", body))


## The same as [method missing_for_rank], for [method set_title]. An empty [param title_id] is for
## taking the title away.
func missing_for_title(base_id: String, title_id: String) -> Array[FourXMissing]:
	var missing := _missing_alliance()
	if not missing.is_empty():
		return missing

	return RankRules.missing_for_title(_pack, _hierarchy(), _own_id(), base_id, title_id)


## Gives another member a title, by [member FourXAllianceMember.base_id] and one of
## [method title_ids], in the place of the one they have. An empty [param title_id] takes it away.
## Only the leader can do this.
##
## Refusals, besides those of [method kick]:
## [br]- [code]UNKNOWN_TITLE[/code]: the server's pack doesn't have it.
## [br]- [code]RANK_TOO_LOW[/code]: they need a higher rank first, see
## [member FourXAllianceTitle.min_rank_id].
## [br]- [code]TITLE_FULL[/code]: all its seats are taken.
func set_title(base_id: String, title_id: String) -> FourXResult:
	var body := {"baseId": base_id, "titleId": null}
	if title_id:
		body["titleId"] = title_id
	return _result_of(await _keeper.give_order(PATH + "/title", body))


## What the player's ranks and titles have paid and nobody has claimed yet. What runs out first
## comes first. Empty when nothing waits, and until [method are_rewards_known].
##
## A rank or a title pays once for every whole [member FourXAllianceRank.reward_interval_seconds]
## that the player has it. With another one, that time starts anew. [b]What was earned stays when
## the player leaves the alliance,[/b] is sent away or the alliance ends. So unlike the members, the
## requests and the announcements, this isn't empty for a player in no alliance.
##
## The server keeps each one for a time that the content pack sets, and then it is lost. It is gone
## from here at that moment, also without a connection. [signal FourXPart.changed] doesn't tell of
## that, so ask again while the player looks at them.
##
## They are read only while somebody asks for them here, and then every half a minute. So a new one
## can take that long to show. The server doesn't say when the next one comes. There are 50 here at
## most, so with 50 there can be more. When one of them runs out, there are fewer until the client
## has read the next. [method claim_rewards] takes them all.
func rewards() -> Array[FourXAllianceReward]:
	return _rewards.ask()


## Whether the server has told what waits. While it is false, an empty [method rewards] doesn't mean
## that nothing does. Asking this also makes the client read them. It has nothing to do with being
## in an alliance.
func are_rewards_known() -> bool:
	return _rewards.is_known()


## Seconds until one of [method rewards] is gone. 0 once it is.
func time_to_claim(payout: FourXAllianceReward) -> float:
	return _keeper.seconds_until(payout.expires_ms)


## Claims all that the player's ranks and titles have paid, also what isn't in [method rewards] yet.
## The player doesn't have to be in an alliance. When nothing waits, it is ok and the reward is
## empty.
##
## [member FourXClaim.reward] is what the base really got. A full store takes less, and the rest is
## lost, so show the player what there is room for before they claim.
##
## There are no refusals besides those of every order (see [method FourXClient.upgrade]).
func claim_rewards() -> FourXClaim:
	return await _rewards.claim()


## What members have written to everybody in the player's alliance, newest first. Every member can
## see them, also those from before they came. The first 20 come by themselves, and the older ones
## with [method older_announcements]. The server keeps the newest 50. Empty for a player in no
## alliance, and until [method are_announcements_known].
##
## They are read only while somebody asks for them here, so ask while the player looks at them. New
## ones are there at once then, or within ten seconds without
## [member FourXHttpConnection.has_live_updates].
func announcements() -> Array[FourXAnnouncement]:
	var alliance := mine()
	return _announcements.ask(alliance) if alliance else ([] as Array[FourXAnnouncement])


## Whether the server has told what is written there. While it is false, an empty
## [method announcements] doesn't mean that there is nothing. It is false for a player in no
## alliance. Asking this also makes the client read them.
func are_announcements_known() -> bool:
	var alliance := mine()
	return alliance != null and _announcements.is_known(alliance)


## Whether the server has older ones than those in [method announcements]. Show the button for
## [method older_announcements] while it is true.
func has_older_announcements() -> bool:
	var alliance := mine()
	return alliance != null and _announcements.has_older(alliance)


## Adds the next older ones to [method announcements], up to 20. They are there when the result
## comes. Before [method are_announcements_known], these are the newest. Without any, it is ok and
## nothing is sent. A second call in the meantime waits for the same ones.
##
## They stay in the list until the player is in another alliance or signs out. Only when 20 or
## more new ones came while nobody asked or without a connection, the list begins anew with the
## newest.
##
## Refusals, besides [constant FourXResult.NO_ANSWER], [constant FourXResult.NOT_SIGNED_IN],
## [constant FourXResult.ANSWER_UNREADABLE] and [code]SERVER_BUSY[/code]. The list stays as it was
## after these, so call it again:
## [br]- [code]NOT_IN_ALLIANCE[/code]: the player is in none, or has left this one in the meantime.
func older_announcements() -> FourXResult:
	var missing := _missing_alliance()
	if not missing.is_empty():
		return FourXResult.refusal(missing[0].reason)

	return await _announcements.read_older(mine())


## Everything that keeps the player from writing this to everybody with [method announce]. Empty
## when the client sees nothing. The first entry has the reason the server would give. Until
## [method FourXPart.is_known], that is [code]NOT_IN_ALLIANCE[/code]. Ask it while the player
## writes: [code]ANNOUNCEMENT_TOO_LONG[/code] says how long the text is and may be, and
## [code]ANNOUNCEMENT_RATE_LIMITED[/code] how many seconds the alliance still has to wait.
##
## The wait counts from the newest one in [method announcements], which this reads, too. Somebody
## can have written since, and then only the server knows.
func missing_for_announcing(text: String) -> Array[FourXMissing]:
	var missing := _missing_alliance()
	if not missing.is_empty():
		return missing

	var is_permitted := can(RankRules.POST_ANNOUNCEMENTS)
	var newest_ms := _announcements.newest_ms(mine())
	return AnnouncingRules.missing(is_permitted, text, newest_ms, _keeper.now_ms())


## Writes to everybody in the player's alliance. It is the first of [method announcements] when the
## result comes, or a moment later when the order was given before [method FourXPart.is_known]. It
## is plain text and can have several lines. Spaces at its ends don't count. Nobody can change it
## or take it back. The player needs [code]can("postAnnouncements")[/code] for it, see
## [method can].
##
## Refusals, besides those of every order (see [method FourXClient.upgrade]):
## [br]- [code]NOT_IN_ALLIANCE[/code]: the player is in none any more.
## [br]- [code]NOT_PERMITTED[/code]: the player may not do this.
## [br]- [code]INVALID_ANNOUNCEMENT_TEXT[/code]: it has nothing but spaces.
## [br]- [code]ANNOUNCEMENT_TOO_LONG[/code]: it has more than 500 characters. Most emojis count as
## one, and those that are put together from several as that many.
## [br]- [code]ANNOUNCEMENT_RATE_LIMITED[/code]: somebody in the alliance has written less than a
## minute ago.
func announce(text: String) -> FourXResult:
	return _result_of(await _announcements.write(mine(), text))


## The running upgrades that members of the player's alliance want help with, the player's own too.
## What ends first comes first. Each is gone when it ends, also without a connection. Empty for a
## player in no alliance, in a game without build help, and until [method is_build_help_known].
##
## While somebody asks for them here, they are read every ten seconds. The client also reads them
## every half a minute while one of the player's own upgrades is among them and can still get help,
## and once after signing in while the player builds. That is how it knows that an upgrade ends
## sooner. [method FourXClient.time_left] follows by itself then, and
## [signal FourXClient.build_finished] comes at the new end.
func build_help() -> Array[FourXHelpRequest]:
	var alliance := mine()
	return _build_help.ask(alliance) if alliance else ([] as Array[FourXHelpRequest])


## Whether the server has told who wants help. While it is false, an empty [method build_help]
## doesn't mean that nobody does. It is false for a player in no alliance and in a game without
## build help. Asking this also makes the client read them.
func is_build_help_known() -> bool:
	return mine() != null and _build_help.is_known()


## Seconds until the upgrade of a request ends, by the newest end that the client knows. 0 once it
## has.
func time_to_help(request: FourXHelpRequest) -> float:
	return _build_help.time_to_help(request)


## How many members can help with one upgrade. 0 in a game without build help.
func most_helps() -> int:
	return _build_help.most_helps()


## How many seconds sooner an upgrade ends with each help, by the content pack. It can be more: the
## buildings, researches and perks of the player who builds can add to it, see
## [member FourXBonus.build_help_bonus_seconds]. No help lets an upgrade end before the moment it
## is given. 0 in a game without build help.
func seconds_per_help() -> int:
	return _pack.alliance.seconds_per_help


## What keeps the player from asking the alliance for help with a running upgrade of their own, one
## of [method FourXClient.builds]. Empty when the client sees nothing. The entry has the reason the
## server would give. Until [method FourXPart.is_known], that is [code]NOT_IN_ALLIANCE[/code].
##
## This reads [method build_help], too. Until [method is_build_help_known], the client doesn't know
## whether the player has asked already.
func missing_for_build_help(build: FourXBuild) -> Array[FourXMissing]:
	var missing := _missing_for_help()
	return missing if not missing.is_empty() else _build_help.missing_for_asking(build)


## Asks the alliance for help with a running upgrade of the player's own, one of
## [method FourXClient.builds]. Everybody else in it can help once then. That holds until the
## upgrade ends or the player leaves the alliance. In another one, they can ask for the same upgrade
## again, and the helps it has got still count.
##
## Refusals, besides those of every order (see [method FourXClient.upgrade]):
## [br]- [code]ALLIANCE_BUILD_HELP_DISABLED[/code]: the server's pack has no build help.
## [br]- [code]NOT_IN_ALLIANCE[/code]: the player is in none any more.
## [br]- [code]UNKNOWN_SLOT[/code]: the server's pack has lost the building's slot.
## [br]- [code]UNKNOWN_ACTIVE_UPGRADE[/code]: it has ended.
## [br]- [code]BUILD_HELP_ALREADY_REQUESTED[/code]: the player has asked for it.
func ask_for_help(build: FourXBuild) -> FourXResult:
	return _result_of(await _build_help.ask_for(build))


## Everything that keeps the player from helping with [method help]. Empty when the client sees
## nothing. The first entry has the reason the server would give. It goes by the newest list and not
## by what [param request] says, and reads that, too. Until [method FourXPart.is_known], it is
## [code]NOT_IN_ALLIANCE[/code].
func missing_for_helping(request: FourXHelpRequest) -> Array[FourXMissing]:
	var missing := _missing_for_help()
	return missing if not missing.is_empty() else _build_help.missing_for_helping(request)


## Helps with an upgrade of another member, one of [method build_help]. It ends sooner by
## [method seconds_per_help] or more. The player gets nothing for it, and spends nothing.
##
## Refusals, besides those of every order (see [method FourXClient.upgrade]). [method build_help]
## is up to date after them, too:
## [br]- [code]ALLIANCE_BUILD_HELP_DISABLED[/code]: the server's pack has no build help.
## [br]- [code]NOT_IN_ALLIANCE[/code]: the player is in none any more.
## [br]- [code]UNKNOWN_BUILD_HELP_REQUEST[/code]: the upgrade has ended, or its owner has left.
## [br]- [code]BUILD_HELP_SELF[/code]: it is the player's own.
## [br]- [code]BUILD_HELP_ALREADY_GIVEN[/code]: the player has helped with it.
## [br]- [code]BUILD_HELP_LIMIT_REACHED[/code]: as many have helped as may.
func help(request: FourXHelpRequest) -> FourXResult:
	return _result_of(await _build_help.help(request))


## What keeps the player from asking for help or giving any at all.
func _missing_for_help() -> Array[FourXMissing]:
	if _keeper.find_base() and not _build_help.is_enabled():
		return [FourXMissing.new("ALLIANCE_BUILD_HELP_DISABLED")]
	return _missing_alliance()


## What keeps the player from doing anything in an alliance at all.
func _missing_alliance() -> Array[FourXMissing]:
	if not _keeper.find_base():
		return [FourXMissing.new(FourXResult.NOT_SIGNED_IN)]
	if not mine():
		return [FourXMissing.new("NOT_IN_ALLIANCE")]
	return []


## Only for a player in an alliance.
func _hierarchy() -> Hierarchy:
	return _membership().hierarchy


func _own_id() -> String:
	return _keeper.find_base().id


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
		_announcements.forget()
		_help_watch.forget(membership.alliance_id() != "")
	if _before and not _before.is_same_on_map(membership):
		_outdate_map.call()
	_before = membership
	_tell_alliance.call(membership.alliance_id())


func _to_membership(answer: JsonRecord, at_ms: int) -> Membership:
	return Membership.of(answer, at_ms, _keeper.find_base().id)


func _membership() -> Membership:
	var known: Membership = _kept.ask()
	return known if known else Membership.new()


func _result_of(answer: Answer) -> FourXResult:
	if answer.is_ok():
		return FourXResult.success()

	return FourXResult.refusal(answer.code(), answer.message())
