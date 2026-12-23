class_name FourXEvent
extends RefCounted
## A timed event as it is at the moment you ask. It doesn't change: ask [member FourXClient.events]
## again for a newer one.
##
## What it is called and how a player scores in it is the game's own to write, by its
## [member template_id].

## It is still to come.
const UPCOMING := "upcoming"
## It is running, so what the player does can score.
const ACTIVE := "active"
## It is over, but its rewards can still be claimed.
const ENDED := "ended"

## This one run of the event, for telling it from others of the same template. It can be any text,
## so don't take it apart.
var id: String
## The event in the server's pack that it is a run of.
var template_id: String

## [constant UPCOMING], [constant ACTIVE] or [constant ENDED].
var state: String
## The moment that state is over, by the server's clock in Unix milliseconds. From then on it is in
## the next one, or gone after [constant ENDED]. An event that leaves no time to claim is gone right
## after [constant ACTIVE]. [method FourXEvents.time_left] says how long still.
var changes_ms: int
## The moment it is gone, by the same clock. Until then its rewards can be claimed, and then the
## server pays the rest by itself. [method FourXEvents.time_to_claim] says how long still.
var closes_ms: int

## What the player has scored, as the server last counted it.
var points: int
## What the player still has to reach before anything they do scores: entries with the reason
## [code]PREREQUISITE_NOT_MET[/code]. Empty when nothing is in the way, and once the event has
## ended.
var missing: Array[FourXMissing] = []
## The one that takes the fewest points comes first. Empty for an event without any. The client
## answers from the same tiers again, so only read them.
var tiers: Array[FourXEventTier] = []
