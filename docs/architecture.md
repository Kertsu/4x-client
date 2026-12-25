# Architecture

`FourXClient` is the only class a game has to know. Behind it, every folder has one subject and only uses the folders named here:

| Folder                                | What is in it                                           | Uses                                         |
| ------------------------------------- | ------------------------------------------------------- | -------------------------------------------- |
| `shared/`                             | Results, rewards, reading JSON, ids                     |                                              |
| `time/`                               | The clock, the server's time and days, how long to wait |                                              |
| `pack/`                               | The game's content                                      | `shared`                                     |
| `connection/`                         | Requests, sending until it is decided, reading again    | `shared`, `time`                             |
| `live/`                               | Hearing at once what is new in the alliance             | `time`, `connection`                         |
| `content/`                            | Keeping the game's content the same as the server's     | `shared`, `time`, `pack`, `connection`       |
| `base/`                               | What the base is like, and keeping that true            | `shared`, `time`, `connection`               |
| `order/`                              | What every order costs and requires, and what there is to order | `base`, `pack`                               |
| `building/`, `training/`, `healing/`, `research/` | The rules of one order each                 | `base`, `order`, `pack`                      |
| `item/`                               | The rules for using an item                             | `shared`, `base`, `order`, `pack`            |
| `role/`                               | The rules for choosing a role                           | `base`, `order`, `pack`                      |
| `rename/`                             | The rules for another name                              | `base`, `order`, `pack`                      |
| `part/`                               | What all parts beside the base share                    | `shared`, `time`, `connection`, `base`       |
| `daily_reward/`                       | The reward for every day in a row, a part               | `shared`, `time`, `pack`, `part`             |
| `quest/`                              | What to do next and its rewards, a part                 | `shared`, `time`, `pack`, `part`, `order`    |
| `march/`                              | The rules of a march, and the marches of the base       | `shared`, `base`, `order`, `pack`, `part`, `vip` |
| `formation/`                          | The rules for saving a line-up, who defends the base, and the formations of the base | `shared`, `connection`, `base`, `order`, `pack`, `part`, `march` |
| `map/`                                | The map around the base, a part                         | `pack`, `part`, and all that `part` uses     |
| `vip/`                                | The VIP level and what it gives every day, a part       | `shared`, `time`, `pack`, `part`             |
| `store/`                              | What is on sale and what buying it needs, a part        | `shared`, `time`, `pack`, `base`, `part`, `order`, `vip` |
| `event/`                              | The timed events and their rankings, a part             | `shared`, `time`, `connection`, `pack`, `base`, `part`, `order`, `profile` |
| `prize/`                              | What the player has won and not collected yet, a part   | `shared`, `base`, `part`                     |
| `report/`                             | The inbox: what happened to the base, a part            | `shared`, `base`, `part`                     |
| `profile/`                            | How others see the player, a part                       | `rename`, `order`, `vip`, and all that `map` uses |
| `alliance/`                           | The rules for founding, joining, leading, another name or tag, ranks, writing to all and build help, what ranks pay, and the alliance, a part | `shared`, `time`, `connection`, `live`, `base`, `pack`, `part`, `order`, `rename`, `profile` |
| `chat/`                               | The rules for writing in a chat, and the chats of the world and of the alliance, a part | `shared`, `connection`, `pack`, `base`, `part`, `order`, `rename`, `vip` |
| `drop/`                               | The chances of random rewards and their guarantees, a part | `shared`, `connection`, `pack`, `part`    |
| `account/`                            | The account and deleting it, a part                     | `shared`, `connection`, `part`               |
| `session/`                            | Signing in, and remembering the player                  | `shared`, `connection`                       |
| `fake/`                               | The fake server                                         | all of the above but `session` and the parts |
| `four_x_client.gd`                    | What a game can ask, do and listen to                   | all of the above but `fake`                  |

`march/`, `formation/`, `alliance/` and `chat/` have a part in them, too. The fake server only uses the rules beside it.

## How it works

- **A question** is worked out when it is asked: from the last base the server sent, and the time on the server now. Nothing runs in between, which saves battery. `base_state.gd` never changes; a newer answer makes a new one.
- **An order** goes from the client to `base_keeper.gd`, which hands it to `courier.gd`. That sends it until it is decided. The answer is the new base.
- **News** starts with an alarm. `base_keeper.gd` sets one for the next moment something happens by itself: a job or a perk ends, a march arrives, leaves its node or comes home, a store fills up, a resource runs out, a day ends at which the server pays for quests, or an event is gone in which a reward was left. Then it tells the game and reads the base again. How a march went is only in that new base, so `march_moves.gd` compares it with the last one, and the game hears of a march when that is in. A march stays in the base after it came home, so what counts is how far it had got.
- **A march to a node** has three moments, and only the first is known when it leaves. The base says until when it gathers once it is there, so the client doesn't take it for one that gathers, or that comes home, before that answer. From then on it can leave sooner, but not later.
- **A look** is for what nobody tells: another player can come for the node where a march gathers, and drive it off or leave it with fewer units. So while one gathers, `base_keeper.gd` also reads the base half a minute after the last answer. Any other read puts that off, and one that is still under way is enough, so nothing piles up without a connection. The map gives it away sooner: when a piece of it comes in with somebody else at the node, or nobody, `map_pieces.gd` has the base read at once.
- **A part** is a subject of its own beside the base, such as the daily reward. It answers from what the server last said about it, and `part/kept_answer.gd` keeps that true: a question makes it read again when it may be old. Nothing runs while nobody asks. VIP and build help are the exceptions, see below.
- **Live updates** are a line that the server talks on. `connection/web_socket_line.gd` is one WebSocket from its beginning to its end, and `live/live_updates.gd` decides when there is one and what a message makes old. The parts read that as if somebody had asked.
- **The map** is a part that keeps many answers, one for every piece of the map that was asked for lately. `map_pieces.gd` reads one piece at a time and picks the next when it is in, from what the last questions were about. So a moving camera leaves no queue behind, and an order waits for one read at most. `map_bases.gd` settles what two pieces say about the same base: the one that was read last is right.

These choices carry the rest, and each is easy to undo by accident:

- **Everybody holds the same pack.** `content/pack_keeper.gd` makes it once, and for the server's pack all of its content is replaced in one step (`replace_with` of `pack/pack.gd`). So hold on to the `Pack` and ask it every time. What has to be made from it, such as the pieces of the map, is made again at its signal `replaced`. `tests/test_replaced_pack.gd` goes through everything that a client holds, and finds what still has something of the first pack.
- **A new pack comes in with a base.** While the player is in, `content/pack_follower.gd` hears the name of the server's pack with every answer, and gets a new one ready. It takes the old one's place in the moment in which `base_keeper.gd` has the first base from a server with that pack (`changes_pack`), so the base that the game sees at `pack_changed` fits the pack. In the seconds before, while the files are read, a base of the new server counts all the same: an order may have made it, and to wait would hold the player up. One request is on its way at a time, so nothing that was asked for under the old pack comes after that. What a part had from the old one is forgotten (`change_pack` of `part/kept_answer.gd`), unless its answer has nothing of the pack in it (`follows_pack`).
- **Nobody goes back to a server that was replaced.** While an engine is being replaced, old and new servers answer in turn. An old one refuses everything with `PACK_OUTDATED` as soon as it notices. Whoever has said that is taken at its word for 20 seconds. Until it notices, the pack that the client had before the one in use gives it away: the courier takes what such a server says to a read for the same refusal, and asks again a second later. A pack that the client never had proves nothing about its server, so it is read like any other. The one doubt is about the server that gave the first base, when it had another pack than the manifest after it. Nobody can tell which of the two is the old one, so its reads are refused for 6 seconds at most: by then an outdated engine has noticed. What an order did there counts, because it is done, and the base is read again. Only when nobody but servers with a pack from before has answered for 20 seconds, and none of them said that it is outdated, their pack counts again.
- **What a base has of something retired is worked out here.** The engine's answer about the base says it too, but by the pack of that server. `order/catalog.gd` goes by the pack in use, so the lists of the client and what is missing for an order can't say different things.
- **A quest that starts is looked for three times.** The pack has the moment, and the server tells nobody. `quest/quest_starts.gd` has the quests read then, once more after 5 seconds and after a minute while it is missing, because a server's clock can be a little behind. After that never, because a server with another pack may not have it.
- **The base is read with the right pack.** `sign_in()` asks for the base first, so that a player who isn't let in hears of it at once. Then it brings the pack up to the server's, and only after that the client looks at the answer with the base. A job can end in between, so `base_keeper.gd` tells of the first base when everybody listens. What the server says about its pack is never a reason to keep a player out who has one that works.
- **The manifest is written last.** `pack/pack_files.gd` keeps each file of the server's pack under its hash, and the manifest, which names them, replaces the one before in one step. So whenever the phone dies, the next start finds a whole pack. The paths in a manifest come from outside and never become the name of a file.
- **The server's time comes from its answers only.** `server_clock.gd` counts on from them with the ticks of the phone, which nobody can change. It starts from the earliest time an answer allows, so a job that has ended here has also ended on the server.
- **One request is on its way at a time.** So every answer is newer than the one before it, and a late one can't bring back an old base. The base has no version number to sort answers by, and its `asOf` isn't one: a read that overlaps an order can have a later `asOf` and still lack the order.
- **What a player waits for goes first.** An action leaves before every read that waits, and a read that an order needs for its result before those in the background. So an order never waits for more than the one request that is under way, also when that one fails. One that says again what is in the base can wait for a read of it, see below. Only right after signing in, the read of the VIP level goes before it, too, for as long as nothing else gets through either. When only that read fails, orders stop waiting for it. A read that the server fails to answer lets the others go first, and is tried less and less while they work.
- **A question never tells news.** The read it leads to leaves a moment later, because a server inside the game answers at once, and a screen would change while it is being drawn.
- **The VIP level is read without a question,** because a new one is told whatever the screen shows. The answer to an order doesn't say it, so `vip/vip_standing.gd` compares two reads. The first one leaves right after signing in, before any order (`goes_first`), or the points of that order would be in it and nobody would know the level from before. The others follow the three orders that can give points. Every purchase counts as one, because the server's pack can have other rates than the game's.
- **A new day makes only the claim of the VIP reward old.** The level in the same answer stays true. So `old_from_ms` of `vip/vip_status.gd` never comes, and the claim has a moment of its own. Only `is_waiting()` goes by that, with `ask_until()` of `kept_answer.gd`. Else every screen that knows the level would read it again every day.
- **A message on the live line only makes something old.** It has the item inside, and a cursor to find gaps with, but the client uses neither. A read through the usual route is right in every case, also when a message was lost, came twice or too late. Joining and leaving make only the members and those who ask to join old, and an announcement only the announcements. So a busy alliance doesn't make every phone read its base.
- **The news wait for each other.** The first message is told after 0.3 seconds with all that came by then, and the next ones a second later at the soonest. So when many join at once, a phone reads once. What no screen asks for isn't read at all.
- **After every hello the base is read,** also after the first one, right after signing in. Between the read of `sign_in()` and the hello, something can have changed that neither of them tells. The alliance, its chat and the inbox are old then, too. `resync` leads to the same, at a random moment within 5 seconds, because every client of the server gets it at once.
- **The end of a line never ends a session.** Godot doesn't say why a server refused a WebSocket, and makes another code of some. So `live_updates.gd` doesn't judge: when the token can be the reason, it asks for `/accounts/me` before the next line, and the courier deals with the answer as always. That gets the next token after 4001, tells the reason of the end after 4002, and finds out that the app is too old. When another request has brought the next token during the pause, or is getting it right then, nothing is asked. Without a connection, that request waits for it, and the line with it. A server that is only busy is asked for half a minute, and then again after the next pause.
- **A line that another client replaced stays closed.** A session has room for two on a server. Two clients that both came back by themselves would throw each other out forever, so only the player brings it back: with the app, after a sleep, or by signing in.
- **The pauses start over only after a line stood for 30 seconds.** Else a server that lets everybody in and breaks right away would be asked every second. Half of every pause is random, so that not everybody comes back at once after a restart. A server without live updates is asked every five to ten minutes in the end.
- **A dead line is noticed by its own pings.** The engine sends some every 30 seconds, but Godot answers them without a word. So the client sends its own, and gives the line up when one has no answer until the next. After a sleep it doesn't wait for that: `base_keeper.gd` tells that the phone `slept`, and there is a new line.
- **An order keeps its key** for as long as it is sent. The engine runs a key once, so sending again is always safe.
- **A formation is written when its order leaves.** The server takes all of it at once: the army, and whether it guards the base. So `FourXFormations` gives a callable as the body, and what the player didn't change is what the server said last, also in the answer to the order just before. What was sent once stays the same when it is sent again.
- **After such an order without an answer, the next one like it waits for the base.** The first may have run, and the next would take it back. `base_keeper.gd` reads the base after every failed order anyway, so this costs no request. Until that is in, the courier lets everything else go past the order (`can_write_body`). That read goes before those in the background for as long as an order waits for it. When it takes too long, the order ends with `NO_ANSWER` and was never sent.
- **A token that runs out is the courier's business.** It works for some minutes. The courier then gets the next one in the same line and sends the request again, so nobody else notices. Only one refresh can be on its way like this, which matters: the engine takes a refresh token that is used twice for a stolen one.
- **The new refresh token is stored before anything else is sent,** and the secret before the server hears of it. So the player comes back to the same base, whenever the game is closed.
- **An app that is too old is the courier's business, too.** It writes on every request which app is asking, also for a new token and for the files of the pack. After the first `426` it sends nothing any more but what the engine takes from any app (`is_for_any_app` of `connection/request.gd`), and gives everything else that refusal at once. So no part has to know about it, and what they go on asking for costs nothing. No other server is believed after that, and a refusal from one that was replaced counts, because the app gets no newer. The client keeps the base and the session. `pack_follower.gd` gives up on a new pack, which could only come in with a base. A token that only the secret of the player could get is refused as well, so then the last request ends, too.
- **A secret whose account is deleted starts a new one.** The engine does that without a word, in the middle of a game too. So the phone keeps the id of its account, and `guest_access.gd` doesn't go on with another one. Else an order would run for the wrong player, and the old base would be replaced.
- **Asking for the deletion ends the session it is sent with.** So a refusal with the reason `deletion` is a success for `account/deletion.gd`. What else is on its way ends with that refusal, and not with the answer to the deletion.
- **A sleep shows when the phone's clock runs ahead of its ticks,** because ticks stop while it sleeps. Long waits are cut into pieces of 5 seconds to notice it. A changed clock looks the same; then the base is read once too often, and that is all.
- **The number of queues follows the perks.** The server's number is for the moment of its answer. `order/queue_limits.gd` takes off what a perk granted that has ended since, because `base/` doesn't know the pack.
- **What was opened comes with the base.** The answer to `use_item()` is the base with `opened` beside it, so there is no second read, and a base that is up to date when the result comes. `base_keeper.gd` hands the whole answer on, and `item/four_x_opening.gd` reads the rest. The server keeps it with the key of the order, so a lost answer loses nothing.
- **What a march has gathered is worked out from what the base had when the client first heard of it.** The server fixes the load and the speed of a march when it leaves, and tells neither. So `four_x_marches.gd` keeps them for every march, and waits with that while the VIP level is being read. `march/gathering.gd` holds them against the time that the server gives: a march that seems to be full too soon left with less. A fight for the node doesn't change its speed, only how much it can carry, and that shows in the time it leaves. So what it has is right again after the next read.
- **The tables of random rewards are the server's.** `pack/` only knows which one an item rolls on. `fake/fake_drops.gd` reads them itself, from the folder that the fake server gets.
- **The counts towards a guarantee are read after an opening.** Its answer doesn't have them, and many rolls at once don't say in which order they came. So `use_item()` waits for `drop/guarantees.gd` before it gives its result, but only once a game has asked for a count. A game asks for one only when a table has a guarantee.
- **That a table hides its chances is an answer.** `to_refused_state` of `part/kept_answer.gd` makes a state of such a refusal, so that it holds as long as any other. After every other refusal the part keeps what it knows and tries again.
- **What an item unlocks is known without a read.** The item names it, and it is for good. `profile/wardrobe.gd` adds it to what the server said before. So `use_item()` gives its result with it, and other orders on the base don't make the profile old.
- **A change of the profile makes the whole map old.** The map shows the player's own name too. Its pieces hold for 10 seconds, which is long for somebody who has just changed it. Only what is on the screen is read again.
- **A new name or picture makes the alliance old,** and every order about one, such as founding it or sending somebody away, makes the map old. Each shows something that the other order changes.
- **Who asks to join is read only for a screen that shows it.** Its list has ids alone, so `profile/profile_reader.gd` also reads the profile of each, one at a time, and keeps it for as long as they are on the list. What the map or the members say of a base isn't used: most of those who ask stand where nobody has looked.
- **The announcements have no gap.** New ones push the others into later pages, so a page that was read before doesn't fit the next one. `alliance/announcement_feed.gd` puts a new first page on top of what it has only when the page reaches down to that. Otherwise the list begins anew. An older page is only taken when the list still ends where it was asked to go on.
- **The first page of them is old after 10 seconds, but not in the minute after the newest,** because the engine lets nobody write then. No order reads it again but `announce()`. Authors are looked for among the members first, so that only the profile of somebody who has left is read.
- **A chat has no gap, by its numbers.** Every message has a `seq`, and there is none without a message. `chat/chat_log.gd` puts together only what fits by that, whatever the answer was for. So it doesn't matter that the player's own message is in its answer and in the next read. The next read asks for what comes after the last one, and goes on at once until it has the newest. One that waited can still ask for what came after a message of another list, so an answer that begins a list has to be the newest page (`answered_path` of `connection/reader.gd`). When the server has dropped what comes next, the newest page begins the list anew.
- **The own message is shown from its answer** when it comes right after the last one in the list. Otherwise others have written in between, and the client reads those before it gives the result. A message reads nothing else again: `send()` of `part/part_keeper.gd` is for such an order, because it changes nothing about the base. Only after a sleep the base is read for its time, because the player's wait goes by that.
- **A chat is another one in another alliance.** Every answer names its channel, and `chat/chat_room.gd` begins a new list when that changes. The alliance can know it first, such as after `leave()`, so it tells the chat with every answer of the server. That asks nothing: a game that never opens a chat reads the alliance as often as without one. In no alliance, the refusal is an answer that holds for 30 seconds. So the live line tells the chat, too, that there may be another alliance. Else a player who was just let in and only looks at the chat would wait that long.
- **What ranks and titles pay doesn't go by the alliance.** `alliance/rewards.gd` asks nobody whether the player is in one, because what was earned stays. The client doesn't work out the next payout: the server never says when a rank began, and a guess would be wrong after every change of it. So the list is read every half a minute while somebody asks, and sooner only when it is full and its first payout runs out.
- **Only the list of build help says that somebody has helped.** The base has the new end of the upgrade, but not that there is one. So `alliance/help_watch.gd` reads the list every half a minute while an upgrade of the player's own is on it and can still get help, and the base only when the list has another end. After signing in it can't know whether the player asked before, so it looks once when something is being built. What an alliance has closed, such as by sending the player away, isn't on the list, and then the base is read once more: somebody can have helped just before.
- **The alliance looks for who came and went.** Being let in or put out is no order of the player's, so it compares every answer with the one before, and makes the map old when they differ. So does a tag that another member changed. Another rank or title doesn't, because the map shows none.
- **Only what is new of a name and a tag is sent.** What the client knows of the alliance can be half a minute old, so the rest could take back what another member has changed. And `alliance/identity.gd` counts a wait only after a change of what it had read within the last half minute: the server says nowhere when the last one was, and its answer looks the same when another member had already made the same change.
- **A mark counts before the server has it.** `report/read_marks.gd` lays the marks that are on their way over the inbox, and leaves the inbox itself as the server said it. So a read that left before a mark can't take it back, and after a refusal nothing has to be undone. When the server took a mark and the inbox in hand still has the report as new, the mark stays until a newer one is in: the connection can fail in between.
- **The base doesn't say when an event pays.** Only the last answer about the events does, so `event/event_standing.gd` tells the base when to read, and reads nothing for it. When the player did something since that answer, a tier may have been reached that isn't in it. Then the base is read when the event is gone, for as long as a tier is left. A server that has closed an event doesn't list it any more, so one with something left stays known until the base is from after that moment.
- **A ranking is read as a whole.** Players move between its pages all the time, so pages from different moments don't fit together. `event/ranking_reader.gd` reads the first page again every half minute, and right after it as many more as the game has wanted. `event/ranking_list.gd` puts them together, and a game sees the new list when all are in. When one can't be read, the old list stays for another half minute. Those pages wait behind all else, like every read in the background, unless a game waits for them. The names have one reader for all rankings, so that two of them on a screen don't read twice as fast.
- **A ranking is the one of the home world,** `home_world_id`, which the base belongs to. The map is the one of the world that it stands on, `map_world_id`. The two are the same until the engine lets a base visit another world.
- **The rankings have a keeper of their own.** So a claim doesn't wait for them, and `is_known()` of the events doesn't either. What the player does makes them old, but not the profiles of the others: those have `follows_orders` off, which `follows_base` respects. Once a ranking is final, nobody asks for it any more.
- **What a prize has no room for is worked out here.** The server says it too, but only for the moment of its answer. `room_for` of `base/base_state.gd` goes by the base in hand and the clock, so it is right after an order without another read of the prizes. The server's word counts in two cases: for a resource that the base has never had, because the base doesn't say its limit, and while the list is newer than the base, such as just after a claim. Then the base only says how much the room has changed since.
- **The base has the number of prizes, and nothing else about them.** So `FourXPrizes` holds every new base against its list, and reads that again when the number is another. A base that nobody reads says nothing, so while somebody asks, the list is also read every half minute, like a ranking.
- **Only the first page of prizes is read.** They are there to be claimed, and after every claim the list is read again, so the others move up. The server counts all of them.
- **Marking all sends the ids.** With the engine's `all`, the server would also mark what it files at that moment, and the player would never learn of it.
- **What something gives is read in one place,** `pack/four_x_bonus.gd`, for roles, perks and every level. Games get the pack's own objects, so that asking in every frame costs nothing. For that they can't be changed: dictionaries and lists are read-only, and a property only has a getter. A field without one would let a screen change the rules of the client. The daily reward of a VIP level is a copy, because a `FourXReward` can be changed.
- **Amounts arrive rounded down.** So a store counts as full, or empty, up to one unit late rather than early, when the server surely agrees.

## What can be replaced

| Behind                            | Today                                                      | Later                                                                                                                    |
| --------------------------------- | ---------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------ |
| `connection/four_x_connection.gd` | `FourXHttpConnection`, `FourXFakeServer`                   | One of your own: only `address()` and `send()` are needed. `listen()` gives a line for live updates, and `doorbell_rang` says that anything may be old |
| `pack/pack_source.gd`             | `FourXPackFolder`, `FourXServerPack`                       |                                                                                                                          |
| `pack/pack_store.gd`              | Files, or memory for the fake server                       |                                                                                                                          |
| `session/session_store.gd`        | Files, only for development, or memory for the fake server | The phone's own store for secrets, before a game is released                                                             |
| `time/clock.gd`                   | The phone's clock, or a test's                             |                                                                                                                          |
| `connection/access.gd`            | `session/guest_access.gd`                                  | Signing in with an account of a store, so that a player can continue on a new phone                                      |

None of these changes a game's code.

## The check

GDScript lets any script use any other. `tests/architecture/` holds the table above, and a test fails when a script uses a folder it may not, also through a global class name.

The same test keeps rules and state free of nodes, HTTP and files. A script may only use `RefCounted`, `JSON` and `RegEx` of Godot's classes, unless it is listed as one that touches the outside, with the classes it needs. Samples may only use the add-on's global classes, like a game.

## Adding an order

Sending again, waiting, refusals and the new base come for free. Research is a good one to follow. It took:

1. The order in `four_x_client.gd`: a path under the base, its body, and the job or perk it starts. An order that starts none, such as choosing a role, leaves that out.

    ```gdscript
    func research(research_id: String) -> FourXResult:
    	var job := FourXResearch.new("", 0, research_id, research_level_of(research_id) + 1)
    	return await _give_order("research", {"researchId": research_id}, job)
    ```

2. The job in `base/four_x_research.gd`, with what makes two of them the same and the engine's name for its queue, which lets speed-ups work on it. `base_state.gd` reads the running ones from the base, and counts one that has ended as done. The client has a list of them and a signal for a finished one.
3. A `research/` folder with the rules: its cost and everything that is missing, in the order in which the engine checks it. `order/order_rules.gd` has the parts all orders share, and `pack/` reads what the rules need.
4. The same in the fake server, and scenarios recorded on the real engine. What the engine records a fact for, `fake_base.gd` notes with the engine's name and details, so that quests count it.

## Adding a part

What isn't about the base itself becomes a part. Reading, joining reads, being old, reading again, orders, refusals, and signing in and out come for free. The daily reward is the example, in `daily_reward/`:

1. A state in a folder of its own: what one answer of the server says. It extends `part/part_state.gd` and never changes. `old_from_ms` is the moment from which it may not be true any more.

    ```gdscript
    static func of(answer: JsonRecord, at_ms: int, day_starts_at_hour: int) -> DailyRewardStatus:
    	var status := DailyRewardStatus.new()
    	status.old_from_ms = GameDay.holds_until_ms(at_ms, day_starts_at_hour)
    	status.streak = answer.whole_number("streak")
    	...
    ```

    For what other players change, that is some seconds after `at_ms`. Leave it out for what only the player's own orders change.

2. The part, which is what a game sees. It extends `FourXPart`, says where its answer is under the base, and has a method for each question and order.

    ```gdscript
    func _init(keeper: PartKeeper, pack: Pack) -> void:
    	super(keeper)
    	_kept = keeper.keep("sign-in", DailyRewardStatus.of.bind(pack.day_starts_at_hour))

    func streak() -> int:
    	return _status().streak

    func claim() -> FourXClaim:
    	return await _keeper.claim("sign-in")

    func _status() -> DailyRewardStatus:
    	var known: DailyRewardStatus = _kept.ask()
    	return known if known else DailyRewardStatus.new()
    ```

    `_keeper.claim()` is for an order that gives a reward, and `_keeper.give_order()` for any other. With `Request.PATCH`, that one changes what is there instead of doing something new, with `Request.PUT` it puts something in its place, and with `Request.DELETE` it takes something back. A part can keep several answers, each with an age of its own.

3. A property of the client for it, made in `_init` with `_new_part_keeper()`.
4. The folder in the table above and in `tests/architecture/dependency_rules.gd`, the same rules in the fake server, and a scenario recorded on the real engine. `tests/scenarios/transcript.gd` has to know what the client takes from the answers. Until it does, the whole answers are compared.

Most answers are under the base. One that isn't gives its whole address, starting with a `/`, and so does an order. A part whose answers come and go gives one up with `let_go()`, and `stopped` on its keeper says when the player has left. If it has so many that they can't all be read at once, it decides itself: `is_due()` says whether one may be old, and `read_again()` reads it. An answer that is a list and no object is in `Answer.LIST`.

A part whose answers go together with the base, such as the store, whose prices are paid from it, gets the base of this moment from `find_base()` and the time from `now_ms()`.

A part whose answers depend on what the player does, such as the progress of quests, sets `follows_base` on its keeper. It is old then after every order, also one of another part, after every job that ends, and after everything that a march does. `base_keeper.gd` is the one place that knows all of these, and its signal `moved_on` says so. It says so again 5 seconds and a minute after the last of these, because another server may be a little behind and not count it before then.

The inbox has all of these reasons, and two more: the moment at which the server pays for quests or an event, and a minute, because nothing tells what others do. Both follow from the time of the answer, so they are in the `old_from_ms` of its state.

When anything else makes a part old, whoever knows it calls `outdate()` on the part's keeper. It can be called at any time and costs nothing until somebody asks. When that is an order of another part, connect its keeper's `ordered`, as the client does for the map and the profile.

A part that keeps no answer because the base says it all, such as the marches and the formations, sets `shows_base` on its keeper. Then it is known as soon as the player is in, and the news of the base is its own. It asks `find_base()`, and gives its orders with `give_order_on_base()`.

A part can keep an answer that something in the base makes old, but not all of its answers. The map does that for the piece where a march of the player arrived or left its node: it looks at the marches when somebody asks, and once the server says so, it calls `outdate()` on that one answer.

An order reads all answers of its part again. One that no order changes sets `follows_orders` to false, like the profiles of those who ask to join an alliance. For an order of another part, `outdate_for_order()` leaves the same ones alone. Something to show once, such as an alliance by its id, isn't kept: `look_up()` on the keeper asks for it and gives the answer.
