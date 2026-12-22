# Architecture

`FourXClient` is the only class a game has to know. Behind it, every folder has one subject and only uses the folders named here:

| Folder                                | What is in it                                           | Uses                                         |
| ------------------------------------- | ------------------------------------------------------- | -------------------------------------------- |
| `shared/`                             | Results, rewards, reading JSON, ids                     |                                              |
| `time/`                               | The clock, the server's time and days, how long to wait |                                              |
| `pack/`                               | The game's content                                      | `shared`                                     |
| `connection/`                         | Requests, sending until it is decided, reading again    | `shared`, `time`                             |
| `base/`                               | What the base is like, and keeping that true            | `shared`, `time`, `connection`               |
| `order/`                              | What every order costs and requires                     | `base`, `pack`                               |
| `building/`, `training/`, `research/` | The rules of one order each                             | `base`, `order`, `pack`                      |
| `item/`                               | The rules for using an item                             | `shared`, `base`, `order`, `pack`            |
| `part/`                               | What all parts beside the base share                    | `shared`, `time`, `connection`, `base`       |
| `session/`                            | Signing in, and remembering the player                  | `shared`, `connection`                       |
| `fake/`                               | The fake server                                         | all of the above but `session` and the parts |
| `four_x_client.gd`                    | What a game can ask, do and listen to                   | all of the above but `fake`                  |

## How it works

- **A question** is worked out when it is asked: from the last base the server sent, and the time on the server now. Nothing runs in between, which saves battery. `base_state.gd` never changes; a newer answer makes a new one.
- **An order** goes from the client to `base_keeper.gd`, which hands it to `courier.gd`. That sends it until it is decided. The answer is the new base.
- **News** starts with an alarm. `base_keeper.gd` sets one for the next moment something happens by itself: a job ends, a store fills up, a resource runs out. Then it tells the game and reads the base again.
- **A part** is a subject of its own beside the base, such as the daily reward. It answers from what the server last said about it, and `part/kept_answer.gd` keeps that true: a question makes it read again when it may be old. Nothing runs while nobody asks.

These choices carry the rest, and each is easy to undo by accident:

- **The server's time comes from its answers only.** `server_clock.gd` counts on from them with the ticks of the phone, which nobody can change. It starts from the earliest time an answer allows, so a job that has ended here has also ended on the server.
- **One request is on its way at a time.** So every answer is newer than the one before it, and a late one can't bring back an old base. The base has no version number to sort answers by, and its `asOf` isn't one: a read that overlaps an order can have a later `asOf` and still lack the order.
- **What a player waits for goes first.** An action leaves before every read that waits, and a read that an order needs for its result before those in the background. So an order never waits for more than the one request that is under way, also when that one fails. A read that the server fails to answer lets the others go first.
- **A question never tells news.** The read it leads to leaves a moment later, because a server inside the game answers at once, and a screen would change while it is being drawn.
- **An order keeps its key** for as long as it is sent. The engine runs a key once, so sending again is always safe.
- **A token that runs out is the courier's business.** It works for some minutes. The courier then gets the next one in the same line and sends the request again, so nobody else notices. Only one refresh can be on its way like this, which matters: the engine takes a refresh token that is used twice for a stolen one.
- **The new refresh token is stored before anything else is sent,** and the secret before the server hears of it. So the player comes back to the same base, whenever the game is closed.
- **A sleep shows when the phone's clock runs ahead of its ticks,** because ticks stop while it sleeps. Long waits are cut into pieces of 5 seconds to notice it. A changed clock looks the same; then the base is read once too often, and that is all.
- **Amounts arrive rounded down.** So a store counts as full, or empty, up to one unit late rather than early, when the server surely agrees.

## What can be replaced

| Behind                            | Today                                                      | Later                                                                                                                    |
| --------------------------------- | ---------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------ |
| `connection/four_x_connection.gd` | `FourXHttpConnection`, `FourXFakeServer`                   | Live updates ([#186](https://github.com/Kertsu/4x-engine/issues/186)): emit `doorbell_rang`, and what may be old is read |
| `pack/pack_source.gd`             | `FourXPackFolder`                                          | The pack from the server ([#226](https://github.com/Kertsu/4x-engine/issues/226)), with the folder as a start            |
| `session/session_store.gd`        | Files, only for development, or memory for the fake server | The phone's own store for secrets, before a game is released                                                             |
| `time/clock.gd`                   | The phone's clock, or a test's                             |                                                                                                                          |
| `connection/access.gd`            | `session/guest_access.gd`                                  | Signing in with an account of a store, so that a player can continue on a new phone                                      |

None of these changes a game's code.

## The check

GDScript lets any script use any other. `tests/architecture/` holds the table above, and a test fails when a script uses a folder it may not, also through a global class name.

The same test keeps rules and state free of nodes, HTTP and files. A script may only use `RefCounted`, `JSON` and `RegEx` of Godot's classes, unless it is listed as one that touches the outside, with the classes it needs. Samples may only use the add-on's global classes, like a game.

## Adding an order

Sending again, waiting, refusals and the new base come for free. Research is a good one to follow. It took:

1. The order in `four_x_client.gd`: a path under the base, its body, and the job it starts. An order that starts none, such as using an item, leaves the job out.

    ```gdscript
    func research(research_id: String) -> FourXResult:
    	var job := FourXResearch.new("", 0, research_id, research_level_of(research_id) + 1)
    	return await _give_order("research", {"researchId": research_id}, job)
    ```

2. The job in `base/four_x_research.gd`, with what makes two of them the same and the engine's name for its queue, which lets speed-ups work on it. `base_state.gd` reads the running ones from the base, and counts one that has ended as done. The client has a list of them and a signal for a finished one.
3. A `research/` folder with the rules: its cost and everything that is missing, in the order in which the engine checks it. `order/order_rules.gd` has the parts all orders share, and `pack/` reads what the rules need.
4. The same in the fake server, and scenarios recorded on the real engine.
