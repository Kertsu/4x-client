class_name FourXQuest
extends RefCounted
## A quest as the server last described it. It doesn't change: ask [member FourXClient.quests]
## again for a newer one.
##
## What it is called and how it reads to a player is the game's own, by its [member id].

const DAILY := "daily"
const WEEKLY := "weekly"
const NEVER := "none"

var id: String
## When it starts over: [constant DAILY], [constant WEEKLY] or [constant NEVER]. Its progress and
## its claims are gone then, and what was reached and not claimed, the server pays by itself.
var reset: String
## The moment it starts over, by the server's clock in Unix milliseconds, far away for one that
## never does. [method FourXQuests.time_left] says how long still.
var resets_ms: int

## Whether nothing counts for it yet and nothing of it can be claimed.
var is_locked: bool
## The levels that are missing to open it: entries with the reason
## [code]PREREQUISITE_NOT_MET[/code].
var missing: Array[FourXMissing] = []
## The quest whose rewards all have to be claimed first to open this one. Empty when that is done,
## or when it waits for none.
var waits_for := ""

## In the order of the pack.
var steps: Array[FourXQuestStep] = []
