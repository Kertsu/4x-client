@abstract
extends RefCounted
## One line on which a server tells news by itself, from `listen` of a connection until it ends.
##
## Nothing comes on it before `listen` has given it, so that whoever wants the news can connect
## first, and nothing after `close`.

## A message of the engine, as it is in its `docs/live-updates.md`. The first one is the hello.
@warning_ignore("unused_signal")
signal told(message: Dictionary)
## The line is gone, for a reason of the engine's or for `NO_CODE`. It comes once.
@warning_ignore("unused_signal")
signal ended(code: int)

## Nobody said why: the line broke, or it never came about. A server that refuses one says why, but
## not every connection hears it.
const NO_CODE := 1006

## Gives it up. `ended` doesn't come any more.
@abstract func close() -> void
