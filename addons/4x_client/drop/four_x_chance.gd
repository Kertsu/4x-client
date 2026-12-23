class_name FourXChance
extends RefCounted
## One thing that can come out of an item that gives something by chance, and how likely it is. See
## [member FourXClient.drops].

## The id in the server's table, as in [member FourXOpening.entries]. The game needs its own words
## for it, and some for an id that it doesn't know.
var entry_id: String
## How many of a hundred ordinary rolls give it, with up to 4 decimals. The server has rounded it,
## so show it as it is: with fewer decimals, something rare would seem impossible. A guarantee isn't
## counted in, so with one it comes up more often than this.
var percent: float
## What it gives, before a debt or a full store takes something of it. Both are empty for a miss.
var reward: FourXReward
## Whether it is one of those that the guarantee is about: one of them comes up within
## [method FourXDrops.guaranteed_in] more.
var is_guaranteed: bool
