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
