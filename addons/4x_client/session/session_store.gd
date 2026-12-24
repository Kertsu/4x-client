@abstract
extends RefCounted
## Where sessions are kept, one for every server.

const Session := preload("session.gd")

## Null when there is none for this server, or when it can't be read.
@abstract func find_session(address: String) -> Session

## Whether there is one, also when it can't be read.
@abstract func has_session(address: String) -> bool

@abstract func save_session(address: String, session: Session) -> void

@abstract func forget_session(address: String) -> void


## Forgets the player of `session`, and nobody else: another client may have signed another one in
## since then. Null is nobody. A stored session that can't be read is always forgotten, because
## nobody can tell whose it is.
func forget_player(address: String, session: Session) -> void:
	var stored := find_session(address)
	if stored and (not session or stored.guest_secret != session.guest_secret):
		return

	forget_session(address)


## Saves what is new about a session, unless another client has signed the player out since then, or
## another one in. When it was never stored, such as on a full phone, nothing there means nothing.
func update_session(address: String, session: Session) -> void:
	if session.was_stored and not has_session(address):
		return
	var stored := find_session(address)
	if stored and stored.guest_secret != session.guest_secret:
		return

	save_session(address, session)
	session.was_stored = has_session(address)
