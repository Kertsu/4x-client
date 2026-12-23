class_name FourXProfile
extends FourXPart
## How other players see this one: a name, a picture, a frame and a motto. It is
## [member FourXClient.profile].
##
## Pictures and frames are ids of the content pack, and which art belongs to them is the game's own.
## Some are free for everybody. An item unlocks another one for good, without putting it on.
##
## After every order here, this part and the base are up to date when the result comes, and the map
## is read again as soon as somebody asks for it. Only if the connection fails right after the order
## ran, its result comes half a minute later without that.

const Answer := preload("../connection/answer.gd")
const KeptAnswer := preload("../part/kept_answer.gd")
const Pack := preload("../pack/pack.gd")
const RenameRules := preload("../rename/rename_rules.gd")
const Request := preload("../connection/request.gd")
const ShownProfile := preload("shown_profile.gd")
const VipStanding := preload("../vip/vip_standing.gd")
const Wardrobe := preload("wardrobe.gd")

const PATH := "profile"

const MS_PER_SECOND := 1000

var _pack: Pack
var _wardrobe: Wardrobe
var _vip: VipStanding
var _kept: KeptAnswer
## When the player can have another name, as far as the client knows.
var _wait_ends_ms := RenameRules.NO_WAIT_MS


func _init(keeper: PartKeeper, pack: Pack, wardrobe: Wardrobe, vip: VipStanding) -> void:
	super(keeper)
	_pack = pack
	_wardrobe = wardrobe
	_vip = vip
	_kept = keeper.keep(PATH, ShownProfile.of)
	_kept.follows_pack = false
	keeper.stopped.connect(_forget_wait)


## The player's name. A new player has one from the server, such as [code]Base-1a2b3c4d[/code].
func name() -> String:
	return _shown().name


## The id of the picture.
func avatar() -> String:
	return _shown().avatar


## The id of the frame. Empty for none.
func frame() -> String:
	return _shown().frame


## Empty for none.
func motto() -> String:
	return _shown().motto


## Every picture of the pack, in the pack's order, also those that are still locked. It is there
## before signing in, too.
func avatar_ids() -> Array[String]:
	return _pack.profile.avatars.keys()


## Every frame of the pack, like [method avatar_ids]. Empty for a game without frames.
func frame_ids() -> Array[String]:
	return _pack.profile.frames.keys()


## Whether the player can put this picture on. For one that isn't free for everybody, it is false
## until [method FourXPart.is_known].
func is_avatar_unlocked(avatar_id: String) -> bool:
	return _wardrobe.has_avatar(avatar_id)


## Whether the player can put this frame on, like [method is_avatar_unlocked].
func is_frame_unlocked(frame_id: String) -> bool:
	return _wardrobe.has_frame(frame_id)


## The price of a new name.
func rename_cost() -> FourXCost:
	return RenameRules.cost(_pack)


## Everything the player still needs for this name. Empty when the client sees nothing in the way.
## The first entry has the reason the server would give. The name they have is free and always
## allowed, also with spaces at its ends. Until [method FourXPart.is_known], every name counts as
## another one.
##
## What only the server knows isn't here, see [method rename]: whether the name is taken or banned,
## and how long the next one has to wait after a rename that the client can't be sure of. That is
## one from before signing in, one without an answer, and one that was given before the name was
## known or while the profile was being read again. The same goes for the right to it, as long as
## only a VIP level could give that and [member FourXClient.vip] isn't known.
func missing_for_rename(new_name: String) -> Array[FourXMissing]:
	var base := _keeper.find_base()
	if not base:
		return [FourXMissing.new(FourXResult.NOT_SIGNED_IN)]

	return RenameRules.missing(
		_pack, base, new_name, name(), _wait_ends_ms, _keeper.now_ms(), _vip.grants()
	)


## Gives the player another name. Spaces at its ends don't count.
##
## Refusals, besides those of every order (see [method FourXClient.upgrade]). Nothing is spent for
## these:
## [br]- [code]RENAME_NOT_ALLOWED[/code]: nothing the base has gives the right to it.
## [br]- [code]INVALID_NAME[/code]: it is too short or too long, or has something else in it than
## letters, digits, spaces, [code]_[/code] and [code]-[/code].
## [br]- [code]NAME_NOT_ALLOWED[/code]: the game doesn't want such a name.
## [br]- [code]RENAME_COOLDOWN[/code]: the last new name was too short a time ago.
## [br]- [code]INSUFFICIENT_RESOURCES[/code], [code]INSUFFICIENT_ITEMS[/code]: the base can't pay.
## [br]- [code]NAME_TAKEN[/code]: another player of this world has it. Capital letters make no
## difference.
func rename(new_name: String) -> FourXResult:
	var base := _keeper.find_base()
	var known: ShownProfile = _kept.find_state()
	# An unchanged name starts no wait. While a read is under way, an order without an answer may have
	# changed the name already.
	var is_sure := known != null and not _kept.reader.is_reading()
	var is_new := is_sure and not RenameRules.is_unchanged(new_name, known.name)
	var wait_before_ms := _wait_ends_ms
	var answer := await _change({"name": new_name})
	# A game that hears of the change can have signed another player in by now. And a wait that began
	# in the meantime is from a first tap on the same button.
	var base_now := _keeper.find_base()
	var is_same_player := base_now != null and base_now.id == base.id
	var is_waiting := _wait_ends_ms != wait_before_ms
	if answer.is_ok() and is_new and is_same_player and not is_waiting:
		# The server did it before it answered, so this is late rather than early.
		var wait_ms := _pack.profile.rename_wait_seconds * MS_PER_SECOND
		_wait_ends_ms = _keeper.ms_at(answer.received_ticks_ms) + wait_ms
		changed.emit()

	return _result_of(answer)


## Puts a picture on. It is free.
##
## Refusals, besides those of every order (see [method FourXClient.upgrade]):
## [br]- [code]UNKNOWN_COSMETIC[/code]: the server's pack has no such picture.
## [br]- [code]COSMETIC_LOCKED[/code]: the player hasn't unlocked it.
## [br]- [code]BAD_REQUEST[/code]: the id is empty. There is always a picture.
func set_avatar(avatar_id: String) -> FourXResult:
	return _result_of(await _change({"avatar": avatar_id}))


## Puts a frame on, or takes it off when the id is empty. It is free. The refusals are those of
## [method set_avatar], but an empty id is fine.
func set_frame(frame_id: String) -> FourXResult:
	return _result_of(await _change({"frame": _or_null(frame_id)}))


## Shows a few words, or none when they are empty. It is free. They stay as they are, with spaces at
## the ends too.
##
## Refusals, besides those of every order (see [method FourXClient.upgrade]):
## [br]- [code]MOTTO_NOT_ALLOWED[/code]: this game has no mottos.
## [br]- [code]INVALID_MOTTO[/code]: it is too long.
## [br]- [code]NAME_NOT_ALLOWED[/code]: the game doesn't want such words, like in a name.
func set_motto(words: String) -> FourXResult:
	return _result_of(await _change({"motto": _or_null(words)}))


func _forget_wait() -> void:
	_wait_ends_ms = RenameRules.NO_WAIT_MS


func _shown() -> ShownProfile:
	var known: ShownProfile = _kept.ask()
	return known if known else ShownProfile.new()


func _change(changes: Dictionary) -> Answer:
	return await _keeper.give_order(PATH, changes, Request.PATCH)


func _result_of(answer: Answer) -> FourXResult:
	if answer.is_ok():
		return FourXResult.success()

	return FourXResult.refusal(answer.code(), answer.message())


## The engine has null for what isn't there.
func _or_null(text: String) -> Variant:
	if text:
		return text
	return null
