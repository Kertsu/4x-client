# The fake server

`FourXFakeServer` is a server inside the game. With it you can build and try a screen without running 4x-engine, in states that are hard to wait for. Give it to the [client](client.md#set-it-up) in place of the connection:

```gdscript
# client.gd, the autoload "Client", without a backend
extends FourXClient

var server := FourXFakeServer.new(FourXPackFolder.new("res://content"))


func _init() -> void:
	super(server, FourXPackFolder.new("res://content"))
```

Set it up before signing in, or change it while playing, with calls such as `Client.server.fill_storage()`. The client notices by itself. A base stands still until its player has signed in: only jobs you prepared go on.

| To see                                         | Use                                                                           |
| ---------------------------------------------- | ----------------------------------------------------------------------------- |
| Full stores                                    | `fill_storage()`                                                              |
| Any amount, level, number of units or of items | `set_amount()`, `set_level()`, `set_units()`, `set_items()`                   |
| Wounded units, also with no room for them      | `set_wounded("guard", 5)`. A building makes room: `set_level("hospital", 1)`  |
| Units that are being healed                    | `add_healing("guard", 3, 60)`: they are well in 60 seconds                    |
| What comes out of an egg next                  | `decide_next_roll("golden-egg", "rare-hero")`, once for every roll            |
| Several buildings of one kind                  | `set_level("farm", 2, 1)`, `add_build("farm", 5, 1)`: 1 is the second farm    |
| A building in a slot the pack has lost         | `set_level("farm", 1, 3)`, when the pack has three slots                      |
| A formation with a unit that the pack has lost | `set_formation(0, {"catapult": 5})`                                           |
| A formation that guards the base               | `set_defending(0, true)`, also with a unit that the pack has lost              |
| Finished research                              | `set_research("archery", 1)`                                                  |
| The player's role                              | `set_role("mason")`, or `set_role("")` for none                               |
| Days in a row, with today's reward waiting     | `set_streak(6)`                                                               |
| A VIP level, with its daily reward waiting     | `set_vip_level(2)`, or `set_vip_level(2, 30)` with 30 points more             |
| A quest with something to claim                | `set_quest_points("daily-work", 0, 3)`, or `set_level()` for one about levels |
| An offer that is sold out                      | `set_purchases("crate-deal", 3)`, until its limit starts over                 |
| An offer that begins or ends soon              | `set_offer_times("weekend-deal", 5, 60)`: from in 5 seconds to in a minute    |
| An event that begins or ends soon              | `add_event("building-spree", 5, 60)`: from in 5 seconds to in a minute        |
| An event that is over and still pays           | `add_event("building-spree", -60, -1)`, and points in it to have a reward     |
| Points in an event, and rewards to claim       | `set_event_points(id, 20)`, with the id from `add_event()`                    |
| Others in the ranking of an event              | the same with a base from `add_player()`: `set_event_points(id, 30, base_id)` |
| A prize to collect                             | `add_prize({"wood": 200})`, or in a final ranking, see below                  |
| A prize that is gone soon, or of any kind      | `add_prize({}, {"speed-up": 1}, 60, "season.won")`                            |
| A new report of any kind                       | `add_report("base.attacked", payload)`, with what the engine writes about it  |
| A job about to end                             | `add_build("hall", 5)`, `add_training("guard", 10, 5)`: they end in 5 seconds |
| A perk about to end                            | `add_perk("second-builder", 5)`                                               |
| Research about to end                          | `add_research("archery", 5)`                                                  |
| Other players on the map                       | `add_player("Ada")`, or at a tile: `add_player("Ada", Vector2i(4, 0))`        |
| What a player shows of themselves              | `set_profile(id, "avatar", "frame", "motto", "TAG")`                          |
| Somebody else's alliance                       | `add_alliance(id, "The Hall", "HALL", "Come in")`, which gives its id         |
| The player or a neighbour in an alliance       | `set_alliance(id, alliance_id)`, or `set_alliance(id, "")` to put them out    |
| A member with a rank and a title               | `set_alliance_rank(id, "officer", "quartermaster")`                           |
| What a rank or a title has paid                | `set_alliance_rank(id, "officer", "herald")`, and `skip()` its interval       |
| What a member wrote to their alliance          | `add_announcement(id, "Rally at eight")`, and `skip(60)` before the next      |
| What somebody wrote in a chat                  | `add_chat_message(id, FourXChat.WORLD, "Hello")`, as many as you like         |
| Somebody who asks to join an alliance          | `add_join_request(id, alliance_id)`                                           |
| A name that is taken                           | `add_player("Rex")`                                                           |
| A beaten army on the map, back in 60 seconds   | `beat_spawn("spawn-1", 60)`                                                   |
| How a march goes, without waiting for it       | `set_units("guard", 20)`, send it, and `skip(60)`                             |
| A node that somebody is gathering from         | `set_node("node-1", 200, id)`, with 200 left                                  |
| Another player's march that takes a node       | `add_march(id, "node-1", {"guard": 100})`, or in 5 seconds with a `, 5`       |
| One that is beaten off                         | the same with fewer units than the player has there                           |
| A node to fight for                            | the same, before the player's march gets there                                |
| An ally at a node, so nobody fights            | `set_alliance()` for both, and then the same or `set_node()`                  |
| An empty node, full again in 60 seconds        | `empty_node("node-1", 60)`                                                    |
| Something the pack has taken out               | Give it `"retired": true` in the pack, or in the one for `update_pack()`      |
| A newer pack on the server                     | `update_pack(FourXPackFolder.new("res://newer_content"))`, also while playing |
| An app that is too old                         | `set_min_version(FourXApp.ANDROID, "2.0.0")`, see below                       |
| No connection                                  | `is_reachable = false`                                                        |
| A busy server                                  | `is_busy = true`                                                              |
| A slow connection                              | `answer_delay_seconds = 2`                                                    |
| An order whose answer gets lost                | `lose_next_answer()`                                                          |
| Any refusal, also with a code you make up      | `refuse_next_order("QUEUE_BUSY")`                                             |
| What happened while the phone was asleep       | `skip(3600)`, or `skip(24 * 3600)` for the next day                           |
| An account that waits to be deleted            | `await Client.account.delete()`, and sign in again                            |
| An account that was deleted                    | the same, and then `skip(15 * 24 * 3600)`                                     |
| The player continuing on another phone         | `end_session()`, or with another of the engine's reasons                      |

It forgets everything when the game closes, so every run starts with a new base.

## Several players

Every client that signs in is a player with a base, a session and orders of their own, as on the engine. Two clients on one `FourXFakeServer` play side by side, and see each other on the map.

A map with one base on it looks empty. `add_player()` fills it without a second client: it puts a base on the map that only stands there, and gives its id. Use it to see a map with neighbours, a name, a tag. For a player who builds and trains, connect a second client. Without a tile, the base gets a free place like any new one: at the edge of the map first, and inside when that is full. Without a name, it is called `Base-` and the start of its id. When there is no free place, or no base can stand at the tile, you get an error in the log and an empty id. A new player who signs in then gets `MAP_FULL`.

The calls that change a base, an order or a session, such as `set_amount()`, `add_research()`, `set_streak()` and `end_session()`, act on **the player who signed in last**. Before anybody has signed in, they act on the next new player. A client that goes on with a session it still has, such as after a restart in a test, doesn't sign in anew, so it changes nothing about that. The rest is the same for everybody, because it is one server: the map, the offers and their times, the events, `is_reachable`, `is_busy`, `answer_delay_seconds`, `lose_next_answer()` and `skip()`.

After `sign_out()` and `sign_in()` a client is a new player, and the calls act on that one.

## A newer pack

The fake server hands out its pack like the engine, without what is for servers only: `drops`, `shops` and what `serverOnly` in `pack.json` names. A client with a [`FourXServerPack`](client.md#the-servers-pack) takes it when it signs in. So to see an app that is older than the server, give the two different folders:

```gdscript
var server := FourXFakeServer.new(FourXPackFolder.new("res://newer_content"))
var client := FourXClient.new(server, FourXServerPack.new("res://content"))
```

`update_pack()` changes it while somebody plays. The client hears of it with its next request, reads the new pack and [changes to it](client.md#a-new-pack-while-the-game-runs). The server plays by the new one at once: bases keep what they have, and get nothing of what is new. Like on the engine, that also holds for a new resource. A base makes none of it until it was given some.

What a pack marks as `retired` is taken out from the moment the fake server plays with it, and for the pack that it starts with, that is the start. A quest counts what happened before. An event that was taken out goes on like any other here, and `add_event()` still starts one.

The engine doesn't start with a pack that has lost an id, a level or a slot, whose days start at another hour, or in which something still names what was taken out. The fake server doesn't check that. Nothing is stored on the phone here, because this server forgets everybody too.

## An app that is too old

The fake server refuses an old app like the engine, by the pack's `minClientVersion` or from the moment you call `set_min_version()`. A computer is never too old, so the client has to say that it is a phone:

```gdscript
client.app = FourXApp.new(FourXApp.ANDROID, "1.0.0")
await client.sign_in()
server.set_min_version(FourXApp.ANDROID, "2.0.0")   # update_required comes
```

With `""` as the version, it lets every app in again. This client doesn't ask any more, but a new one does. `update_pack()` goes back to what the pack says.

## How far it goes

It decides by the engine's rules and answers with the engine's codes, for everything the client can do so far: signing in as a guest, production, storage, upgrades, training, healing, research, roles, VIP points, levels and their reward for every day, the daily reward, quests, the map, marches against hostile armies and to nodes, formations, the store, timed events, the prizes for a place in their rankings, the profile, random rewards, founding, joining, leading and leaving an alliance, its name and tag, its ranks and titles and what they pay, helping each other to build, writing to all its members, the chats of the world and of the alliance, reports, the items the client can use, and deleting the account. [Tests](development.md#the-fake-server-and-the-real-engine) hold its answers to those of the real engine.

Quests and events count what the client can do: builds, training, research, items, purchases, new names, daily rewards, VIP levels that were reached and rewards claimed for one, claims of quests, beaten armies, what marches gathered, and another tag of an alliance. A step or a rule that counts anything else, such as winning against another player, stays where it is.

Random rewards roll by the tables in `drops.json`, or in a folder `drops/`, of the pack that the fake server gets. They belong on servers only, so keep them out of the game you export. The client doesn't look at them, so both can have the same folder while you build. Without the table, using the item gives `UNKNOWN_DROP`, spends nothing, and leaves an error in the log. The client gets [the chances](client.md#the-chances) from there, and `ODDS_HIDDEN` for a table with `"showOdds": false`. The rolls follow the same chances, and a guarantee counts for each player and item, or for all items of the table together, as the table says.

`decide_next_roll()` says what the player's next roll with an item gives, by the ids of the item and of the entry. Called several times, it decides as many rolls, one after the other, also within one order. Everything after those is chance again. It goes before a guarantee: if one is due, the decided entry comes up all the same. The roll counts like any other, so a guarantee that was passed over is due again right after it.

An event only runs when you say so with `add_event()`. There are no schedules. When the time to claim is over, the base gets every reward that was reached and not claimed, with the report about it. To see that, call `add_event(id, 0, 10)` with the event's id in the pack, give points with `set_event_points()`, and `skip()` its time to claim and 10 seconds more. It pays nothing for what an alliance reached, and that report never names one.

Every event has a ranking of all players, by the engine's rules. There is one world, so nobody is in another ranking. It counts what was saved, and is final 35 seconds after the end and what `settleSeconds` of the event adds to that. `set_event_points()` with a base from `add_player()` puts a neighbour into it, and with 0 points takes them out. With as many points, whoever got them first comes first, so call `skip()` in between to decide that. To see a final ranking, `skip()` the event and 35 seconds more. After that `set_event_points()` doesn't change it. After 30 days more it is `UNKNOWN_EVENT`. It has no rankings of alliances or worlds.

When a ranking becomes final, its best places win what `rankRewards.personal` of the event says, by the rules from when somebody first had points in it. So `update_pack()` changes no prize of an event that has begun to count. What a place of an alliance would win is left out. `add_prize()` gives the player any prize without an event.

The inbox has a report for everything that the fake server can do and the engine writes one for: marches that came home, purchases, daily rewards, VIP levels that were reached, rewards claimed for one, what was paid for quests and events, another tag of the alliance, and who joined it. Of what other players do, it has the fights for a node, a tag that another member changed, who else joined, and what you put in with `add_report()`. Each is new until the player marks it as read. Like on the engine, the reports about another tag and about who joined [take the place of older ones](client.md#reports). What you put in with `add_report()` takes nobody's place.

Marches fight by the engine's rules down to the last unit, with what buildings, research, roles, perks and VIP levels add to them. When one is home, the hospital takes in some of the fallen by the same rules. They stay until the player heals them, or until you say otherwise with `set_wounded()`. The armies on the map belong to everybody: the marches of all players are settled in the order in which they arrive, whoever looks first. `beat_spawn()` is about the same armies.

Marches gather by the engine's rules too, and fight for a node when they find another player's there who is no ally. A node belongs to everybody like an army, so who won and what each one carries away is the same for both, whoever looks first. Both get the engine's reports about it.

`add_march()` sends a march of a neighbour, by the id from `add_player()`. It gathers, fights and leaves like any other, but nothing makes its units stronger, no base misses them, and they bring nothing home. A client hears of it as from the real server: when it looks at the base or the map, see [client.md](client.md#two-players-at-one-node). Only the call itself makes it read at once, so give the march some seconds to see how long that takes.

`set_node()` and `empty_node()` are about the same nodes, for a state that should just be there. A march that gathers there goes on with what `set_node()` leaves in the node. When you give the node to another base or empty it, the march leaves with what it has, as if it was called back, and loses nobody. The base from `set_node()` has no units there and never leaves by itself. An ally's march finds the place `occupied`, and anybody else's takes it without a loss.

One thing differs from the engine: when a march is called back in the very millisecond in which another one arrives, the two have fought here. There, the second one finds the node free.

An account waits 14 days to be deleted, and 5 seconds more like on the engine. Then the next thing that anybody asks for finds it gone, without waiting for a maintenance. Its base stays on the map under its first name, in no alliance, and takes up its place there. So on a small map, a player who starts over can get `MAP_FULL`.

It doesn't have what the client can't show or change yet, such as attacks on other bases. What buildings, research, roles, perks and VIP levels give is only there for the number of queues, for marches and what they gather, for fights, for the hospital and for the right to rename. The daily reward of a VIP level is there, too. A pack that has more still loads.

An alliance has the ranks and titles of the pack. There is one world, so nobody asks in the wrong one, and everybody has to ask: no alliance here is open to all or closed, and none wants any power. `refuse_next_order("REQUIREMENTS_NOT_MET")` shows what a player gets from one that does. `add_join_request()` lets a neighbour ask, to fill a leader's list without a second client. `add_alliance()` and `set_alliance()` put any base in or out without asking, by the id from `add_player()` or `FourXMapBase.id`, and it can be the player's own. Whoever is in another alliance leaves that first, by the engine's rules for the next leader, the end of an alliance and the wait. With `set_alliance(id, "")` you see what a player sees who was sent away. Whoever is put in gets the lowest rank, like everybody who is let in, there has to be room in it, and every member who plays gets the report about it. `set_alliance_rank()` gives a member any rank and title of the pack without the leader, also the player, to see what a high rank can do. Without a title they have none after it. With `""` for the rank you see a member from before the game had ranks. The caps, the seats and the rank that a title needs hold there, and the leader can't have either. From that moment on it counts what a rank or a title pays, and `skip()` lets several intervals pass at once. `add_announcement()` lets any member write to all of theirs, also one whose rank doesn't let them. The text and the minute between two have to be as the server wants them. The size in the pack holds, and so do its rules for names and tags: what the server would refuse gives an error in the log. Everybody in an alliance has its tag. The one from `set_profile()` is for a neighbour who is in none. Only a base that somebody plays can build, so to see [build help](client.md#build-help), connect a second client.

Every client on it has [live updates](client.md#live-updates), by the engine's rules. What another client changes in an alliance shows at once, and so does a call such as `set_alliance()`. With `is_reachable = false` they break off, and after that the client opens them again by itself. A message here only says what is new and doesn't have it inside, because the client reads it anyway. To see the game on a server without them, set `has_live_updates = false` before signing in.

The chats go by `chat.json` of the pack: how long a text may be, how long a player waits, what they need and how many messages are kept. `add_chat_message()` lets any base write, by the id from `add_player()` or `FourXMapBase.id`, without a wait and whatever the pack asks for. So a loop fills a chat with enough for several pages. The text still has to be one that the server takes, and for the chat of an alliance the base has to be in one. There is one world, so everybody is in the same chat of it. When an account is deleted, its messages get the first name of its base.

The pack's `bannedNamePatterns` are written for JavaScript, and here Godot reads them. Most mean the same in both. These don't:

- `\u0041`, `\u{41}`, `[^]` and `\p{...}` with a `=` or an emoji property in it: Godot may not read the pattern. Then you get an error in the log, and the pattern bans nothing here.
- `\s` leaves out spaces that aren't in ASCII, such as a no-break space.

For a name that is taken, 55 rare capital letters differ too: Godot knows their small letters, and the engine's database doesn't yet.
