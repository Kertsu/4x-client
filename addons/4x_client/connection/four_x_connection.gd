@abstract class_name FourXConnection
extends RefCounted
## The way to one server. [FourXHttpConnection] goes to a real one, and [FourXFakeServer] is one
## itself.

## Something about the base changed that the client didn't do, so it has to be read again.
@warning_ignore("unused_signal")
signal doorbell_rang

const Answer := preload("answer.gd")
const Request := preload("request.gd")

## Tells servers apart, so that each keeps its own session. Empty for a server that has forgotten
## everybody after a restart.
@abstract func address() -> String

## Sends [param request] once and gives the answer, or [code]Answer.none()[/code] when it doesn't
## come in time.
@abstract func send(request: Request) -> Answer
