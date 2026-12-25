extends "support/client_test.gd"
## Everything in the client goes by the one pack, also when that gets another content. A part that
## keeps something of the first pack is found here, whatever it is called.

const ChangedPack := preload("support/changed_pack.gd")
const Pack := preload("res://addons/4x_client/pack/pack.gd")

## What isn't about the pack, or is different in every client. A name of a variable counts anywhere.
const LEFT_OUT: Array[String] = ["_clock", "_connection", "_courier", "_sessions", "_store"]


## The other pack has every number of the first one plus one, so a number that somebody kept shows.
func test_nothing_keeps_what_it_got_from_the_first_pack() -> void:
	var other := ChangedPack.new(PACK_FOLDER)
	other.raise_all_numbers()
	_ask_everything(client)
	client._pack.replace_with(Pack.new(other))
	_ask_everything(client)

	var made_with_it := FourXClient.new(line, other, sessions, clock)
	_ask_everything(made_with_it)
	var expected := _picture_of(made_with_it)
	var picture := _picture_of(client)
	made_with_it.free()
	assert_gt(expected.size(), 1000, "it looks at everything")
	assert_eq(_difference(picture, expected), "")


## A definition that somebody kept would still be there.
func test_nothing_holds_a_definition_of_the_first_pack() -> void:
	await client.sign_in()
	_ask_everything(client)
	clock.advance(1)
	client.sign_out()

	var definitions: Array[WeakRef] = []
	_collect(client._pack, definitions)
	assert_gt(definitions.size(), 100, "it finds them")
	var other := ChangedPack.new(PACK_FOLDER)
	other.raise_all_numbers()
	client._pack.replace_with(Pack.new(other))
	await client.sign_in()
	_ask_everything(client)
	clock.advance(1)

	for definition: WeakRef in definitions:
		var held: Object = definition.get_ref()
		if held:
			var script: Script = held.get_script()
			fail_test("somebody holds a %s" % script.resource_path.get_file())


## The same while the player is in: also what the server said under the first pack is gone.
func test_nothing_holds_a_definition_while_the_player_is_in() -> void:
	var player := FourXClient.new(server, FourXServerPack.new(PACK_FOLDER), null, clock)
	add_child_autofree(player)
	await player.sign_in()
	server.add_event("busy-hands")
	server.set_units("guard", 5)
	await player.marches.send_to_node("meadow", {"guard": 1})
	for step: int in 5:
		_ask_everything(player)
		clock.advance(1)
	var definitions: Array[WeakRef] = []
	_collect(player._pack, definitions)
	for part_keeper: Object in player._part_keepers:
		for kept: Object in part_keeper.get("_answers"):
			if kept.get("follows_pack") and kept.get("_state"):
				definitions.append(weakref(kept.get("_state")))
	assert_gt(definitions.size(), 100, "it finds them")

	watch_signals(player)
	var other := ChangedPack.new(PACK_FOLDER)
	other.raise_all_numbers()
	server.update_pack(other)
	clock.advance(1)
	assert_signal_emit_count(player, "pack_changed", 1)
	for step: int in 2:
		_ask_everything(player)
		clock.advance(5)
	for definition: WeakRef in definitions:
		var held: Object = definition.get_ref()
		if held:
			var script: Script = held.get_script()
			fail_test("somebody holds a %s" % script.resource_path.get_file())


## `serverOnly` can name any file, and the client has to do without it.
func test_every_file_but_two_can_be_missing() -> void:
	var files: Array = ChangedPack.new(PACK_FOLDER).read_files().keys().map(
		func(path: String) -> Array: return [path]
	)
	files.append(
		(
			files
			. filter(func(paths: Array) -> bool: return "/" in paths[0])
			. map(func(paths: Array) -> String: return paths[0])
		)
	)
	for paths: Array in files:
		var gone := {}
		for path: String in paths:
			gone[path] = null
		server = FourXFakeServer.new(FourXPackFolder.new(PACK_FOLDER), clock)
		var player := FourXClient.new(server, ChangedPack.new(PACK_FOLDER, gone), null, clock)
		add_child_autofree(player)
		server.set_units("guard", 5)
		var result := await player.sign_in()
		var is_needed: bool = paths.size() > 1 or paths[0] == "resources.json"
		assert_eq(result.ok, not is_needed, str(paths))
		_ask_everything(player)
		clock.advance(1)
		_ask_everything(player)


## Every property of the pack is another one's, also one that is added later.
func test_a_replaced_pack_is_all_of_the_other_one() -> void:
	var other := ChangedPack.new(PACK_FOLDER)
	other.raise_all_numbers()
	var replaced := Pack.new(ChangedPack.new(PACK_FOLDER))
	assert_ne(_difference(_picture_of(replaced), _picture_of(Pack.new(other))), "")
	watch_signals(replaced)
	replaced.replace_with(Pack.new(other))

	assert_eq(_difference(_picture_of(replaced), _picture_of(Pack.new(other))), "")
	assert_signal_emit_count(replaced, "replaced", 1)


## What a screen asks when it is drawn, so that whatever is made only then is there.
func _ask_everything(player: FourXClient) -> void:
	player.map.is_known(Rect2i(0, 0, 4, 4))
	player.map.spawns_in(Rect2i(0, 0, 4, 4))
	player.store.offers()
	player.vip.is_waiting()
	player.vip.daily_reward()
	player.daily_reward.is_waiting()
	player.quests.all()
	player.events.all()
	player.prizes.all()
	player.profile.name()
	player.profile.missing_for_rename("Rex")
	player.alliance.missing_for_founding("The Hall", "HALL")
	player.alliance.rewards()
	for kind: String in [FourXChat.WORLD, FourXChat.ALLIANCE]:
		player.chat.messages(kind)
		player.chat.missing_for_posting(kind, "Hello")
		player.chat.time_to_post(kind)
	player.marches.capacity_of({"guard": 1})
	player.marches.missing_for_spawn("den", {"guard": 1})
	player.marches.missing_for_node("meadow", {"guard": 1})
	player.formations.all()
	player.formations.garrison()
	player.missing_for_upgrade("farm")
	player.missing_for_training("archer", 1)
	player.missing_for_healing("guard", 1)
	player.missing_for_research("archery")
	player.missing_for_role("mason")
	for item_id: String in player.item_ids():
		player.missing_for_item(item_id)
		player.drops.chances_of(item_id)


## Everything that can be reached from `object`, one line for each value, with the way to it.
func _picture_of(object: Object) -> PackedStringArray:
	var lines: PackedStringArray = []
	_draw_value(object, "", lines, {})
	return lines


func _draw_value(value: Variant, path: String, lines: PackedStringArray, seen: Dictionary) -> void:
	if value is Callable:
		var callable: Callable = value
		if callable.is_custom() and callable.get_bound_arguments_count() == 0:
			return
		_draw_value(callable.get_bound_arguments(), path + ".bound", lines, seen)
	elif value is Array:
		var list: Array = value
		lines.append("%s has %d" % [path, list.size()])
		for index: int in list.size():
			_draw_value(list[index], "%s[%d]" % [path, index], lines, seen)
	elif value is Dictionary:
		var fields: Dictionary = value
		lines.append("%s has %s" % [path, fields.keys()])
		for key: Variant in fields:
			_draw_value(fields[key], "%s[%s]" % [path, key], lines, seen)
	elif value is Object:
		var object: Object = value
		if object in seen:
			lines.append("%s is %s" % [path, seen[object]])
			return
		seen[object] = path
		for variable: String in _variables_of(object):
			_draw_value(object.get(variable), "%s.%s" % [path, variable], lines, seen)
	elif value is not Signal:
		lines.append("%s = %s" % [path, value])


func _variables_of(object: Object) -> Array[String]:
	var names: Array[String] = []
	for property: Dictionary in object.get_property_list():
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and property.name not in LEFT_OUT:
			names.append(property.name)
	return names


func _difference(lines: PackedStringArray, expected: PackedStringArray) -> String:
	for index: int in mini(lines.size(), expected.size()):
		if lines[index] != expected[index]:
			return "%s, and not %s" % [lines[index], expected[index]]
	return "" if lines.size() == expected.size() else "not as much"


func _collect(value: Variant, found: Array[WeakRef]) -> void:
	if value is Array:
		for entry: Variant in value:
			_collect(entry, found)
	elif value is Dictionary:
		var fields: Dictionary = value
		_collect(fields.values(), found)
	elif value is RefCounted:
		var object: RefCounted = value
		if object is not Pack:
			found.append(weakref(object))
		for variable: String in _variables_of(object):
			_collect(object.get(variable), found)
