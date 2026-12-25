# Running the samples and the tests

| To                                    | Run                                        |
| ------------------------------------- | ------------------------------------------ |
| Open the base screen                  | `scripts/sample.sh`                        |
| Open the map                          | `scripts/sample.sh map_screen`             |
| Open two players' profiles, alliances | `scripts/sample.sh profile_screen`         |
| Run every test, without a window      | `scripts/test.sh`                          |
| Run one file of tests                 | `scripts/test.sh -gselect=test_courier.gd` |
| Check format and lint                 | `scripts/check.sh`                         |
| Put the format right                  | `scripts/check.sh --fix`                   |
| Get the real engine                   | `scripts/get_engine.sh ../pinned-engine`   |
| Run the real engine for the sample    | `scripts/run_engine.sh ../pinned-engine`   |
| Play the scenarios on the real engine | `scripts/test_engine.sh ../pinned-engine`  |

You need Godot 4.7.2 as `godot`, or its path in `GODOT`, and [uv](https://docs.astral.sh/uv/) for the checks. The last three also need Node 24.16 or newer, pnpm and Docker.

`scripts/get_engine.sh` gets the engine at the one commit that this version of the add-on is made for, and builds it. The other two also take a folder of your own with another version, after `pnpm install && pnpm build` in it. They change nothing in it, and their database is gone when they end.

The tests use [GUT](https://github.com/bitwes/Gut). `scripts/test.sh` gets it the first time. To run tests from the editor, run that once and turn GUT on under Project Settings > Plugins.

## The samples

There are three: the base screen, a map to drag around, and two players who can change their profile, found an alliance, join the other's and lead it. All start on the fake server. The buttons at the top put that in the states a player can run into. In the first two, choose "Real engine" to play on the one from `scripts/run_engine.sh`. That one starts empty every time, so a player from before is refused with `ACCOUNT_DELETED`, and "New player" starts again.

Tick "Start with an old pack" to see [the server's pack](client.md#the-servers-pack) replace the one that the game came with. The news say what a guard costs before and after signing in. On the real engine, untick it and tick it again: the second time, the new price is there before signing in, because the pack was kept.

"Raise a price" puts a new pack on the fake server, in which a guard costs 5 food more. The screen makes its rows again when it hears of that. "New season" does the same with a pack in which the hospital and the daily quest are taken out and a quest starts 10 seconds later. Whoever has a hospital by then keeps it, and "3 wounded" gives you one. "New player" gets none.

"Event for 30 s" also shows a ranking. Train some guards while it runs to be among the first three, and 35 seconds after its end a prize is there. "Prize for 1 min" gives one right away, with more in it than the stores have room for. Spend some wood, and the warning goes.

Open a chat at the end of the screen to read it and write in it. Only an open one is read. "Somebody writes" lets a neighbour write in that of the world. Press "Alliance" to found one for its chat, and the neighbour comes along and writes there, too. Writing there needs the second level of the hall. Press it again to leave.

"Need a newer app" lets the fake server refuse the sample, which says there that it is version 1.0.0 on Android. The screen then shows what a player would see. Choose the server again to start over.

The map has a content pack of its own, so its engine is `scripts/run_engine.sh ../pinned-engine samples/map_screen/pack`. Press "New player" a few times to see others on it: those from before still stand there. Tap an army to send guards against it, or a place to gather from to let them fetch something. "Call back" brings them home early. "Let somebody fight for it" sends a neighbour there, with as many guards as the box says: more than yours drive them off, and fewer are beaten. "Save guards" keeps how many go as a formation, and "Send formation" sends it with one tap. Tick "Guards the base" to see who would defend it.

The profiles are only on the fake server, because both players are on it at once. Give one of them the name of the other to see it refused. Once one has an alliance, "Tell the other player the alliance's id" fills it in for the other one, who can look it up and ask to join. "Let somebody ask to join" makes a neighbour do that. The buttons of a leader are there for both, so you can see the server refuse them. Hold the mouse over one to read what is missing. Make the other player an officer, and they can let somebody in, write to everybody, and change the name and the tag, too. Who joins or leaves and what is written shows at the other one at once, like with the [live updates](client.md#live-updates) of the real server. Make them the herald and press "Skip 20 seconds" twice, and they have something to claim, also after they have left. Let one of them build a tower and ask for help with it, and the other one can help.

## The tests

`tests/` has the same folders as the add-on. What a game sees is tested through `FourXClient`, right in `tests/`.

- A test owns the time. `hand_clock.gd` moves only when the test says so, and can also put the phone to sleep or change its clock.
- A test owns the line. `line.gd` sits between the client and its server, writes down every request, and can cut the connection, lose answers or bring them late. The server only gets to tell something by itself when the test turns on `has_doorbell` or `has_live_updates` there.

`tests/architecture/` checks what GDScript can't: which folder may use which, and that rules and state stay free of nodes, HTTP and files. See [architecture](architecture.md#the-check).

## The fake server and the real engine

The scenarios in `tests/scenarios/` play what a game can do, from the first start on, with nothing but orders and time. `scripts/test.sh` plays them on the fake server and `scripts/test_engine.sh` on the real engine.

Every subject has a script and everything the engine answered in it, such as `test_items.gd` and `answers/items.json`. The fake has to answer the same, down to the last number, so a difference also shows without an engine to ask. A new subject starts with a script that extends `scenario_test.gd`, and gets its answers with the first recording. What a new part of the client needs besides is in [architecture](architecture.md#adding-a-part).

Every scenario has a world to itself, so nobody in it meets the players of another one. The runner opens it on the engine before the first request, and the fake server is a new one each time. The runner lets every timed event run for all worlds, so it deletes them before it opens one. Nothing on the engine happens by itself either: a scenario calls `run_maintenance()` when the day of a deletion has come. Let no two events of a scenario begin at the same moment, and no two marches of a player leave at the same one: the engine sorts those by ids that are random.

Every world has a ranking of its own, so one on the engine has only the players of its scenario. It becomes final when a scenario calls `run_maintenance()` 35 seconds after it is due, and before that the engine finishes every job that began before the end of the event. `tests/content_with_rankings/` is the pack for that, with a map for more players than fit on one page.

`tests/content_with_prizes/` is for what the places of such a ranking win, and `tests/content_with_prizes_next/` is its next version, with other prizes. Two that are won at the same moment come in any order, so only prizes that look the same may be.

Luck is the same on both when a scenario says so: `fix_rolls()` gives the numbers for the next rolls of [random rewards](client.md#random-rewards), such as `[0, 9]`. Without it, or after the last of them, both roll by chance. Items that roll are in the pack `tests/content_with_drops/`, and so is a table with weights as great as the engine takes.

[Live updates](client.md#live-updates) are off in the scenarios, because nobody can say whether they come before or after the next answer. `test_live.gd` turns them on with `line.has_live_updates` and waits for every message before time goes on. The engine's sockets, their timers and its messages between players live in real time. What a token has left when a socket is opened is by the clock of the test, so a scenario can let one run out in two seconds.

`join()` brings a second player. The recorded answers have everything of the first player and then everything of the second, because two servers can answer two players in a different order. So a scenario in which one player waits for what the other did has to await that first.

The engine gives a new base any free place at the edge of the map, so the map in `tests/content/` has room for only two, and is the same when seen in a mirror along its diagonal. `transcript.gd` uses that mirror, so the recorded answers don't depend on who got which place. Keep it that way: put new things on the diagonal. The way there is then as long from both places, too. A third player in a scenario is refused with `MAP_FULL`.

`tests/content/` has a chat for the world that keeps only 60 messages, so that a scenario gets to see how the server drops the oldest. That of the alliance asks for a level and for VIP. The other packs have no chat.

A scenario for three or more players has a script with a pack of its own: `pack_folder()` says which, and `tests/content_with_room/` is one with a bigger map. In `tests/content_for_three/`, all three can be in one alliance, and in `tests/content_with_ranks/` that has ranks and titles. In `tests/content_with_identity/`, another name or tag of an alliance costs something and starts a wait, and in `tests/content_with_help/` its members can help each other to build. Nobody can say who gets which place there, so the recorded answers leave the places out. Don't look at the map in such a scenario. The runner starts the engine again for another pack, on a database of its own.

In `tests/content_retired/`, half of everything that `tests/content_retiring/` has is taken out. The engine keeps that moment by the clock of its database, so the runner sets that one, too.

`tests/content_with_nodes/` is for what makes marches carry more and gather faster, with percents that aren't whole numbers. The nodes stand on the diagonal here too.

`tests/content_with_fights/` is for two players who want the same node, with a hospital, and roles that make one side or the other stronger. The map is read in such small pieces that no base is on the one with the nodes, so the answers don't depend on who got which place.

`tests/content_served/` is for the scenarios about the server's pack, and `tests/content_served_next/` is its next version. `update_pack()` starts the engine again with that one, on the same database. The engine checks a new version against the one before, so it still has to have every id of it. The keys of the files are left out of the recorded answers, because the fake server doesn't write the files like the engine.

`tests/content_with_floor/` takes Android apps from version 1.4 on, and its next version `tests/content_with_higher_floor/` from 1.10.0 on. A scenario says which app it is with `client.app`. The recorded answers don't have that in them.

`tests/content_with_hospital/` is for the scenarios about the wounded and healing them. The pack of the others has no hospital, so there everybody who falls dies. The armies stand on the diagonal here too.

When a scenario changes, or the add-on moves on to a newer engine:

1. For a newer engine, put its commit in `scripts/get_engine.sh` and in the add-on's [changelog](../addons/4x_client/CHANGELOG.md), and get it.
2. `scripts/test_engine.sh ../pinned-engine --record` writes down what that engine answers. With `-gselect=test_items.gd` at the end, it plays and records only that subject.
3. `scripts/test.sh` shows where the fake differs. Change the fake, not the file.

GitHub Actions plays the scenarios on that same commit of the engine for every pull request. It gets the engine without signing in, so this works for as long as 4x-engine is public.
