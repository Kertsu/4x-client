extends RefCounted
## What the client has to remember to bring the player back to the same base.

const Session := preload("session.gd")
const Uuid := preload("../shared/uuid.gd")

## Says to the server who is asking.
var token: String
## Empty until the base is founded.
var base_id := ""
## The key the base is founded with. It is kept from before the first try, so when the game is
## closed halfway, the next try finds the base it founded.
var founding_key := Uuid.random()


func _init(account_token: String) -> void:
	token = account_token


func copy() -> Session:
	var session := Session.new(token)
	session.base_id = base_id
	session.founding_key = founding_key
	return session
