class_name FourXResult
extends RefCounted
## How something a game asked for went. A refusal is as normal as a success.

## The server couldn't be reached in time. The order may still have run: the base shows it as soon
## as the connection is back, and [signal FourXClient.connection_restored] says when that is.
const NO_ANSWER := "NO_ANSWER"
## There is no base yet. Call [method FourXClient.sign_in] first.
const NOT_SIGNED_IN := "NOT_SIGNED_IN"
## There is no content pack that can be read. [member message] says what is wrong.
const PACK_UNREADABLE := "PACK_UNREADABLE"
## The player from last time is stored on this phone and can't be read any more. Only
## [method FourXClient.sign_out] and signing in again go on from here, with a new base.
const SESSION_UNREADABLE := "SESSION_UNREADABLE"
## The player's account was deleted, or the server has lost it. The client never puts a new base in
## the place of the old one by itself. Only [method FourXClient.sign_out] and signing in again start
## one.
const ACCOUNT_DELETED := "ACCOUNT_DELETED"
## The server said something this version of the add-on can't read. [member message] says what.
const ANSWER_UNREADABLE := "ANSWER_UNREADABLE"
## This version of the add-on can't do what the item does, so it wasn't sent and nothing is spent.
## See [method FourXItem.is_supported].
const ITEM_NOT_SUPPORTED := "ITEM_NOT_SUPPORTED"

var ok: bool
## Why not: the engine's code, such as [code]QUEUE_BUSY[/code], or one of the constants here. Empty
## when [member ok].
var reason: String
## More about it for a log, in English. It isn't meant for players.
var message: String


static func success() -> FourXResult:
	var result := FourXResult.new()
	result.ok = true
	return result


static func refusal(code: String, details: String = "") -> FourXResult:
	var result := FourXResult.new()
	result.reason = code
	result.message = details
	return result
