@abstract class_name FourXConnection
extends RefCounted
## The way to one server. [FourXHttpConnection] goes to a real one, and [FourXFakeServer] is one
## itself.

## Something changed that the client didn't do, and it can be anything: the base and all parts are
## old now. [method listen] is for a server that says what is new, so that only that is read.
@warning_ignore("unused_signal")
signal doorbell_rang

const Answer := preload("answer.gd")
const LiveLine := preload("live_line.gd")
const Request := preload("request.gd")

## Tells servers apart, so that each keeps its own session. Empty for a server that has forgotten
## everybody after a restart.
@abstract func address() -> String

## Sends [param request] once and gives the answer, or [code]Answer.none()[/code] when it doesn't
## come in time.
@abstract func send(request: Request) -> Answer


## Opens a line on which the server tells at once what is new, and gives it. The request says
## for whom, and is refused for the same reasons as any other. A line that doesn't come about ends
## like one that breaks, and the client asks for the next one after a pause.
##
## A connection doesn't need this. Without a line, the client finds everything out by asking, only
## later.
func listen(_request: Request) -> LiveLine:
	return null
