class_name FourXOffer
extends RefCounted
## An offer of the store as it is at the moment you ask. It doesn't change: ask
## [member FourXClient.store] again for a newer one. The store answers from it too, so only read it.
##
## What it is called and how it looks is the game's own, by its [member id].

const DAILY := "daily"
const WEEKLY := "weekly"
const MONTHLY := "monthly"
const NEVER := "none"

## More than anybody buys. It is the [member limit] and the [member remaining] of an offer without a
## limit.
const UNLIMITED := 9_223_372_036_854_775_807

var id: String
## What one of it costs: so much of one resource or of one item. It takes no time.
var cost: FourXCost
## What one of it gives. When the storage is full, the base gets less.
var reward: FourXReward

## How many the player may buy until the limit starts over, or [constant UNLIMITED].
var limit: int
## How many of those are left. 0 when it is sold out for now.
var remaining: int
## When the limit starts over: [constant DAILY], [constant WEEKLY], [constant MONTHLY] or
## [constant NEVER].
var reset: String

## What still has to be reached before it can be bought: entries with the reason
## [code]OFFER_LOCKED[/code]. Empty when nothing is in the way. Until [member FourXClient.vip] is
## known, a VIP level can be listed although the player has it and only another level is missing:
## the server doesn't tell the two apart.
var locked_by: Array[FourXMissing] = []
## Whether now is between [member begins_ms] and [member ends_ms].
var is_on_sale: bool

## The moment the limit starts over, by the server's clock in Unix milliseconds, far away when it
## never does. [method FourXStore.time_until] says how long still.
var resets_ms: int
## The moment it comes on sale. 0 for an offer that has always been.
var begins_ms: int
## The moment from which it isn't on sale any more, far away when there is none.
var ends_ms: int
