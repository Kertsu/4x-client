extends RefCounted
## Another player on the server of a test, with a phone and a line of their own. It has the same as
## `player_test.gd` has of the first one.

const Line := preload("line.gd")
const SessionMemory := preload("res://addons/4x_client/session/session_memory.gd")

var line: Line
var sessions := SessionMemory.new()
var client: FourXClient
var news: Array[String] = []
var ended: Array[String] = []


func _init(own_line: Line) -> void:
	line = own_line
