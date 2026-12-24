class_name FourXAccount
extends FourXPart
## The player's account, and deleting it. It is [member FourXClient.account].
##
## The server doesn't delete an account at once. It waits for some days, 14 unless its operator has
## set another number, and until then the player can take it back.

const AccountStatus := preload("account_status.gd")
const Deletion := preload("deletion.gd")
const KeptAnswer := preload("../part/kept_answer.gd")
const Request := preload("../connection/request.gd")

const PATH := "/accounts/me"

var _deletion: Deletion
var _kept: KeptAnswer


func _init(keeper: PartKeeper, deletion: Deletion) -> void:
	super(keeper)
	_deletion = deletion
	_kept = keeper.keep(PATH, AccountStatus.of)
	_kept.follows_pack = false


## What a player tells the game's support, so that they find the account. Empty until
## [method FourXPart.is_known].
func id() -> String:
	return _status().id


## Whether the account will be deleted, and [method keep] can still take that back. False until
## [method FourXPart.is_known], so also look when [signal FourXPart.changed] comes.
func is_to_be_deleted() -> bool:
	return _status().deletes_ms != AccountStatus.NEVER_MS


## Seconds until the account may be deleted, by the server's clock. The server does it a little
## after that, so this can be 0 while [method is_to_be_deleted] is still true. It is also 0 when the
## account isn't to be deleted.
func time_until_deletion() -> float:
	return _keeper.seconds_until(_status().deletes_ms) if is_to_be_deleted() else 0.0


## Asks the server to delete the account with everything in it, and signs the player out on every
## phone. So let them confirm it. When it was asked for before, the first date stays.
##
## The phone keeps what brings the player back. Whoever calls [method FourXClient.sign_in] before
## the day has come is in their base as before, and can call [method keep]. After that day it is
## refused with [constant FourXResult.ACCOUNT_DELETED].
##
## When this worked, [signal FourXClient.session_ended] doesn't come on this phone, because the
## result says it. Like every part, this one knows nothing while nobody is signed in, so the date
## shows after signing in again. Other orders that are still on their way end with
## [code]SESSION_REVOKED[/code].
##
## This also works in an app that is too old, see [signal FourXClient.update_required]. When that
## was found out while signing in, the player isn't in their base, and can ask all the same. Such an
## app reads nothing, so after [constant FourXResult.NO_ANSWER] no signal tells whether it worked.
## Asking again does.
##
## Refusals:
## [br]- [constant FourXResult.NOT_SIGNED_IN]: call [method FourXClient.sign_in] first.
## [br]- [constant FourXResult.NO_ANSWER], [code]SERVER_BUSY[/code]: not decided for half a minute.
## It may have worked. Then [signal FourXClient.session_ended] comes with the reason
## [code]deletion[/code] once the client reaches the server.
## [br]- [code]SESSION_REVOKED[/code], [code]ACCOUNT_BANNED[/code]: the server lets the player in no
## more, for another reason. [signal FourXClient.session_ended] says why.
## [br]- [code]CLIENT_UPDATE_REQUIRED[/code]: the app is too old, and the player's session is over.
## Only an app that is new enough can start another one.
## [br]- Any other code a newer engine has.
func delete() -> FourXResult:
	if not _keeper.find_base() and not _deletion.is_open_to_old_app():
		return FourXResult.refusal(FourXResult.NOT_SIGNED_IN)

	var result := await _deletion.ask_for()
	if not result.ok:
		_keeper.catch_up()
	return result


## Takes the deletion back, so the account stays. It also succeeds when there is none to take back.
## When the result comes, this part is up to date. Only if the connection fails right after it
## worked, the result comes half a minute later without that.
##
## Refusals, besides those of every order (see [method FourXClient.upgrade]):
## [br]- [constant FourXResult.ACCOUNT_DELETED]: it is too late.
func keep() -> FourXResult:
	var answer := await _keeper.give_order(Deletion.PATH, null, Request.DELETE, Deletion.NO_KEY)
	if answer.is_ok():
		return FourXResult.success()

	return FourXResult.refusal(answer.code(), answer.message())


func _status() -> AccountStatus:
	var known: AccountStatus = _kept.ask()
	return known if known else AccountStatus.new()
