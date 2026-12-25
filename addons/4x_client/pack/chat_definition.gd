extends RefCounted
## The kinds of chat that the pack's `chat.json` opens. A kind that isn't in it is closed, and
## so are all without the file.

const ChatSettings := preload("chat_settings.gd")
const JsonRecord := preload("../shared/json_record.gd")

## The engine's names, and how many messages it keeps when the pack doesn't say.
const WORLD := "world"
const ALLIANCE := "alliance"
const DEFAULT_KEEP: Dictionary[String, int] = {WORLD: 200, ALLIANCE: 500}

## By kind. Kinds that this version can't show are left out.
var kinds: Dictionary[String, ChatSettings] = {}


func _init(entry: JsonRecord) -> void:
	for kind: String in DEFAULT_KEEP:
		if entry.has(kind):
			kinds[kind] = ChatSettings.new(entry.record(kind), DEFAULT_KEEP[kind])


## Null for a kind that is closed.
func find(kind: String) -> ChatSettings:
	return kinds.get(kind)
