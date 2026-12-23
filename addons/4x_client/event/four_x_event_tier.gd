class_name FourXEventTier
extends RefCounted
## One goal of a [FourXEvent], with a reward of its own.

## The points it takes.
var points: int
## What the server's pack promises. A full store takes less.
var reward: FourXReward
var is_reached: bool
