@abstract
extends RefCounted
## What lets the player's requests in: a token that runs out, and the way to the next one.
##
## The courier uses it for whatever it sends, so nothing else has to know that tokens run out.
## Both functions that take an answer give null when it can go on, or else the refusal that only the
## player can do something about.

const Answer := preload("answer.gd")
const Request := preload("request.gd")

## Goes along with every request. Empty when the next one has to be asked for.
var token := ""

## Asks the server for a token. Sent again after a lost answer, it does no harm.
@abstract func request_token() -> Request

## Takes the answer to `request_token`. When it can go on without a token, it wants to ask once more
## in another way.
@abstract func take(answer: Answer) -> Answer

## Gives up the token, because the server answered a request with `refusal`.
@abstract func drop_token(refusal: Answer) -> Answer
