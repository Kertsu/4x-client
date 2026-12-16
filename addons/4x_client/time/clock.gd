@abstract
extends RefCounted
## Where time comes from. A phone's is SystemClock; a test has one it moves by hand.

const Alarm := preload("alarm.gd")

## Milliseconds that only go forward, whatever the phone's clock is set to. They can stand still
## while the phone sleeps.
@abstract func ticks_ms() -> int

## What the phone's clock says, in Unix milliseconds. It goes on while the phone sleeps, but it can
## be wrong and the player can change it.
@abstract func wall_ms() -> int

## An alarm that rings once, `seconds` from now. It can be late, such as after a sleep.
@abstract func alarm_in(seconds: float) -> Alarm
