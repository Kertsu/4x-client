# Using the client in a game

`FourXClient` is the one class a game talks to. This page shows how its parts fit together. Every method, signal and reason is described in Godot's own help: press F1 and search for `FourXClient`.

[samples/base_screen](../samples/base_screen) is a whole screen made this way.

## Set it up

Make the client an autoload, so that it lives as long as the game:

```gdscript
# client.gd, added as the autoload "Client"
extends FourXClient


func _init() -> void:
	super(FourXHttpConnection.new("https://play.example.com"), FourXPackFolder.new("res://content"))
```

`res://content` is the content pack the server runs. The client needs it for costs and requirements.

Sign in once when the game starts. A new player gets a new base, and a returning one gets theirs back:

```gdscript
func _ready() -> void:
	var result := await Client.sign_in()
	if result.ok:
		show_base()
	else:
		show_try_again(result.reason)
```

Without a connection, let the player try again: call `sign_in()` again. `sign_out()` forgets the player on this phone, so only use it for starting over.

`SESSION_UNREADABLE`, `UNAUTHORIZED` and `NOT_FOUND` mean that the player from last time can't come back. The client never starts a new base in their place by itself. Ask the player, then call `sign_out()` and `sign_in()`.

## Ask

Every question is answered at once, without asking the server:

```gdscript
Client.amount_of("food")        # counts up, and stops when the store is full
Client.level_of("barracks")     # 0 while it isn't built
Client.time_left(build)         # right even if the phone's clock is wrong

var cost := Client.cost_of_upgrade("barracks")
for missing in Client.missing_for_upgrade("barracks"):
	show_missing(missing)         # everything at once, not only the first thing
```

Nothing counts by itself. A screen asks again when it wants to show something newer, for example four times a second with a `Timer`. Don't do it in every frame: that costs battery and shows nothing new.

## Do

One call gives one order. It comes back when the server has decided:

```gdscript
var result := await Client.upgrade("barracks")
if not result.ok:
	show_message(result.reason)
```

- `reason` is the engine's code, such as `QUEUE_BUSY`. A newer engine can have codes the game doesn't know, so have a message for any other code too.
- The client sends an order again when its answer gets lost, and waits when the server is busy. It still runs once.
- After half a minute without an answer the reason is `NO_ANSWER`. The order may have run. The base shows it as soon as the connection is back.
- Free the client only when nothing waits for an order any more, because an `await` on a freed client never ends. An autoload is never freed while the game runs.
- Every call is a new order. Disable the button while one is under way, or a double tap gives two.

## Listen

```gdscript
Client.build_finished.connect(func(build: FourXBuild) -> void: play_sparkles(build.building_id))
Client.training_finished.connect(_on_training_finished)
Client.base_changed.connect(redraw)
Client.connection_lost.connect(show_offline_sign)
Client.connection_restored.connect(hide_offline_sign)
```

Each finished job is told once, also when it ended while the phone was asleep or offline. What ended while the game was closed isn't told. The base simply has it when the player comes back.

## What it doesn't do yet

- Everything else the engine has: research, items, marches, the map and so on. An order the client doesn't know can't be given through it.
- Several buildings of one kind. The engine plans them; today a base has one of each.
- Debt after a refunded purchase. The server pays it from what comes in, so until it is paid the client counts up too early. The next read of the base puts that right.
- A job whose order ended with `NO_ANSWER` and that was over before the connection came back isn't told. The base has its result.
