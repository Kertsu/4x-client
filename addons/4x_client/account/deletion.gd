extends RefCounted
## Asks the server to delete the account, and knows whether that is why the session ends.
##
## The server ends the session with it. So when the answer gets lost, the same request sent again is
## refused, and the reason says that the first one worked.

## The server will delete the account, and the session still goes on here. The player has to leave
## now, and what still waits ends with `refusal`.
signal worked(refusal: Answer)

const Answer := preload("../connection/answer.gd")
const Courier := preload("../connection/courier.gd")
const Request := preload("../connection/request.gd")

const PATH := "/accounts/me/deletion"
## The engine takes none here, because asking twice does no harm.
const NO_KEY := ""

const SESSION_REVOKED := "SESSION_REVOKED"
const REASON := "deletion"

var _courier: Courier
var _under_way := 0


func _init(courier: Courier) -> void:
	_courier = courier


## Whether the player can ask although they aren't in their base: the server doesn't let them in
## because the app is too old, and it takes this from any app.
func is_open_to_old_app() -> bool:
	return _courier.update_refusal != null and _courier.access != null


func ask_for() -> FourXResult:
	var access := _courier.access
	var request := Request.action(PATH, null, NO_KEY)
	request.is_for_any_app = true
	_under_way += 1
	var answer := await _courier.deliver(request)
	_under_way -= 1

	if not answer.is_ok() and not _says_it_worked(answer):
		return FourXResult.refusal(answer.code(), answer.message())

	# A refusal has mostly ended the session by now, and the game can have started another one.
	if _courier.access == access:
		var refusal := {"error": SESSION_REVOKED, "reason": REASON}
		worked.emit(Answer.of(Answer.UNAUTHORIZED, JSON.stringify(refusal)))
	return FourXResult.success()


## Whether the session ends with `refusal` because this phone has just asked for the deletion. Then
## the result of that tells the player.
func explains(refusal: Answer) -> bool:
	return _under_way > 0 and _says_it_worked(refusal)


## On a server without days to wait, the account can be gone before the request is sent again.
func _says_it_worked(refusal: Answer) -> bool:
	return (
		refusal.code() == FourXResult.ACCOUNT_DELETED
		or (refusal.code() == SESSION_REVOKED and refusal.body.get("reason") == REASON)
	)
