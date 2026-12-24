class_name FourXEventTier
extends RefCounted
## One goal of a [FourXEvent], with a reward of its own.

## Which tier of its event it is, for [method FourXEvents.claim]. The first one is 0.
var index: int

## The points it takes.
var points: int
## What the server's pack promises. A full store takes less.
var reward: FourXReward

var is_reached: bool
var is_claimed: bool
## Whether the reward can be claimed now.
var is_waiting: bool
