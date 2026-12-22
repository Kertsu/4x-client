extends "session_store.gd"
## Keeps sessions for as long as the game runs, for a server that doesn't live longer itself.

var _sessions: Dictionary[String, Session] = {}


func find_session(address: String) -> Session:
	return _sessions[address].copy() if address in _sessions else null


func has_session(address: String) -> bool:
	return address in _sessions


## Keeps it as it is now, like a file does.
func save_session(address: String, session: Session) -> void:
	_sessions[address] = session.copy()


func forget_session(address: String) -> void:
	_sessions.erase(address)
