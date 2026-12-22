# The fake server

`FourXFakeServer` is a server inside the game. With it you can build and try a screen without running 4x-engine, in states that are hard to wait for. Give it to the [client](client.md#set-it-up) in place of the connection:

```gdscript
# client.gd, the autoload "Client", without a backend
extends FourXClient

var server := FourXFakeServer.new(FourXPackFolder.new("res://content"))


func _init() -> void:
	super(server, FourXPackFolder.new("res://content"))
```

Set it up before signing in, or change it while playing, with calls such as `Client.server.fill_storage()`. The client notices by itself.

| To see                                         | Use                                                                           |
| ---------------------------------------------- | ----------------------------------------------------------------------------- |
| Full stores                                    | `fill_storage()`                                                              |
| Any amount, level, number of units or of items | `set_amount()`, `set_level()`, `set_units()`, `set_items()`                   |
| Finished research                              | `set_research("archery", 1)`                                                  |
| Days in a row, with today's reward waiting     | `set_streak(6)`                                                               |
| A job about to end                             | `add_build("hall", 5)`, `add_training("guard", 10, 5)`: they end in 5 seconds |
| Research about to end                          | `add_research("archery", 5)`                                                  |
| No connection                                  | `is_reachable = false`                                                        |
| A busy server                                  | `is_busy = true`                                                              |
| A slow connection                              | `answer_delay_seconds = 2`                                                    |
| An order whose answer gets lost                | `lose_next_answer()`                                                          |
| Any refusal, also with a code you make up      | `refuse_next_order("QUEUE_BUSY")`                                             |
| What happened while the phone was asleep       | `skip(3600)`, or `skip(24 * 3600)` for the next day                           |
| The player continuing on another phone         | `end_session()`, or with another of the engine's reasons                      |

It forgets everything when the game closes, so every run starts with a new base.

## How far it goes

It decides by the engine's rules and answers with the engine's codes, for everything the client can do so far: signing in as a guest, production, storage, upgrades, training, research, the daily reward, and the items the client can use. [Tests](development.md#the-fake-server-and-the-real-engine) hold its answers to those of the real engine.

It doesn't have what the client can't show or change yet, such as VIP levels and points, or what research improves besides the number of queues. A pack that has them still loads.
