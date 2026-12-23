extends RefCounted
## One player of the fake server, with everything the server keeps for them. What belongs to a
## player goes here, so that nobody gets at what is another's.
##
## It is one account. After that was deleted, the same phone is another player.

const FakeBase := preload("fake_base.gd")
const FakeEvents := preload("fake_events.gd")
const Pack := preload("../pack/pack.gd")
const Uuid := preload("../shared/uuid.gd")

const NEVER_MS := 9_223_372_036_854_775_807

var account_id := Uuid.random()
## When the account may be deleted, or `NEVER_MS` while nobody has asked for it.
var deletes_ms := NEVER_MS
var base: FakeBase
## Whether the player has founded `base`. Until then only the calls of `FourXFakeServer` get at it.
var is_founded := false
## The keys of everything of theirs that has run. Like on the engine, the same key from another
## player is another order.
var done_keys: Array[String] = []
## What was answered to those that don't show the base, by their key.
var results: Dictionary[String, Dictionary] = {}
## The code their next order is refused with, or empty.
var next_refusal := ""


func _init(pack: Pack, events: FakeEvents) -> void:
	base = FakeBase.prepared(pack, events)
