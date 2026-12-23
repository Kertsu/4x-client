extends RefCounted
## What the client has to remember to bring the player back to the same base.

const Secret := preload("../shared/secret.gd")
const Session := preload("session.gd")
const Uuid := preload("../shared/uuid.gd")

## Made on this phone, and all there is to know the player by. Whoever has it is the player, and
## without it nobody gets back to the base.
var guest_secret := Secret.random()
## Gets the next token. Empty when the player has to sign in with the secret.
var refresh_token := ""
## The account the secret led to the first time. Empty until the server has said it.
var account_id := ""
## Empty until the base is founded.
var base_id := ""
## The key the base is founded with. It is kept from before the first try, so when the game is
## closed halfway, the next try finds the base it founded.
var founding_key := Uuid.random()

## Whether the phone has had it, as far as this client knows. It isn't stored itself.
var was_stored := false


func copy() -> Session:
	var session := Session.new()
	session.guest_secret = guest_secret
	session.refresh_token = refresh_token
	session.account_id = account_id
	session.base_id = base_id
	session.founding_key = founding_key
	return session
