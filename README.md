# 4x-client

The client half of [4x-engine](https://github.com/Kertsu/4x-engine): a Godot add-on that every game on the engine can install. It talks to the server, knows what is true right now, and tells the game when something changes. It draws nothing. A new game is its own screens, art and content pack on top of this add-on, not a copy of another game's client code.

## Principles

- **No look.** The add-on has no screens, art, sounds, colours or text for players. If two games would want something done differently, it belongs to the game. If a different answer would be a bug, it belongs here.
- **Ask, do, listen.** A game asks what is true and gets the answer at once, from what the client already knows. It does something with one call and gets back ok or a reason; resending, waiting for a busy server and signing in happen inside. It listens for news, such as a finished build, and decides how that looks.
- **The server is authoritative.** The client shows what the server decided and what follows from that by the clock, such as a timer that ends or a resource that fills up. It never makes up a result.
- **Generic nouns only.** Like the engine, the add-on says base, resource, building, unit and march. A species, biome or theme name in it is a bug.
- **Samples come first.** Nothing goes into the add-on before a sample or a game needs it. A sample uses only the public methods, as a game would.
- **Every state without a server.** A fake server can put the client in any state, so a screen can be built and tested without running the backend.

## Try it

`scripts/sample.sh` opens a plain base screen on the fake server, `scripts/sample.sh map_screen` a map, and `scripts/sample.sh profile_screen` two players with a profile each, who can found alliances, join each other's, lead them, give out ranks and titles that pay, write to all members, and help each other to build. It needs Godot 4.7.2 and nothing else.

## Docs

Each file covers one topic, so read only the one you need.

| Topic                                                            | File                                         |
| ---------------------------------------------------------------- | -------------------------------------------- |
| Installing and updating the add-on in a game, releasing versions | [docs/installing.md](docs/installing.md)     |
| Using the client in a game: ask, do, listen                      | [docs/client.md](docs/client.md)             |
| The fake server and the states it can be put in                  | [docs/fake-server.md](docs/fake-server.md)   |
| Running the samples, the tests and the checks                    | [docs/development.md](docs/development.md)   |
| How the add-on is built, and how to add an order or a part       | [docs/architecture.md](docs/architecture.md) |
| Code layout, naming, errors, commits, issues, branches           | [docs/conventions.md](docs/conventions.md)   |
