extends RefCounted
## The name and the tag of the player's alliance: what another one still needs, the order for it,
## and the wait after it.
##
## The server says nowhere when the last change was. So the wait is only known after one that the
## player made, and never after one of another member.

const Answer := preload("../connection/answer.gd")
const IdentityRules := preload("identity_rules.gd")
const JsonRecord := preload("../shared/json_record.gd")
const KeptAnswer := preload("../part/kept_answer.gd")
const Membership := preload("membership.gd")
const Pack := preload("../pack/pack.gd")
const PartKeeper := preload("../part/part_keeper.gd")
const Request := preload("../connection/request.gd")

const PATH := "alliance/identity"

var _keeper: PartKeeper
var _pack: Pack
## The alliance itself.
var _kept: KeptAnswer
## When the player changed it, by the server's clock.
var _changed_ms := IdentityRules.NEVER_MS
## What the alliance was after that, by its id, name and tag. Once it is another one, or somebody
## else has changed it since, the client knows nothing about a wait.
var _changed_to: Array[String] = []


func _init(keeper: PartKeeper, pack: Pack, kept: KeptAnswer) -> void:
	_keeper = keeper
	_pack = pack
	_kept = kept
	kept.taken.connect(_on_taken)


## Only for a player in an alliance. `is_permitted` is whether they may change it.
func missing(is_permitted: bool, new_name: String, tag: String) -> Array[FourXMissing]:
	return IdentityRules.missing(
		_pack,
		_keeper.find_base(),
		is_permitted,
		_changes(new_name, tag),
		_changed_ms,
		_keeper.now_ms()
	)


## Sends only what is new, so that it doesn't take back what another member has just changed.
func change(new_name: String, tag: String) -> Answer:
	var changes := _changes(new_name, tag)
	var alliance := _find_alliance()
	# When nothing changes, no wait begins. What may be old, or is being read, can have changed
	# already, by another member or by an order without an answer. In the half minute before it is
	# old, another member can do the same, and then the client counts that much too long.
	var is_sure := alliance != null and not _kept.reader.is_reading() and not _kept.is_due()
	var is_new := is_sure and not changes.is_empty() and IdentityRules.is_remembered(_pack)
	var given_ms := _keeper.now_ms()
	var answer := await _keeper.give_order(PATH, changes, Request.PATCH)
	# By now the player can be in another alliance, and somebody else can be signed in. And a change
	# in the meantime is from a first tap on the same button.
	var alliance_now := _find_alliance()
	var is_same_alliance := is_new and alliance_now != null and alliance_now.id == alliance.id
	if answer.is_ok() and is_same_alliance and _changed_ms < given_ms:
		_changed_to = _describe(
			FourXAlliance.of(JsonRecord.of(answer.body, "", []), _keeper.find_base().id)
		)
		# The server did it before it answered, so this is late rather than early.
		_changed_ms = _keeper.ms_at(answer.received_ticks_ms)
		_keeper.changed.emit()
	return answer


func _changes(new_name: String, tag: String) -> Dictionary[String, String]:
	var alliance := _find_alliance()
	if not alliance:
		return IdentityRules.changes(new_name, tag, "", "")
	return IdentityRules.changes(new_name, tag, alliance.name, alliance.tag)


## As far as the client knows. Null for a player in none.
func _find_alliance() -> FourXAlliance:
	var known: Membership = _kept.find_state()
	return known.alliance if known else null


func _on_taken(membership: Membership) -> void:
	if not membership.alliance or _describe(membership.alliance) != _changed_to:
		_changed_to = []
		_changed_ms = IdentityRules.NEVER_MS


func _describe(alliance: FourXAlliance) -> Array[String]:
	return [alliance.id, alliance.name, alliance.tag]
