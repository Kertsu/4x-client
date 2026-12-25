# Installing the add-on in a game

A game keeps its own copy of the add-on, at the version it chose. Nothing changes in the game until it takes another version.

The add-on is made and tested with Godot 4.7.2.

## Install or update

Both are the same steps. Have a clone of this repository next to the game, and run this in the game's folder:

```bash
git -C ../4x-client fetch --tags
rm -rf addons/4x_client
git -C ../4x-client archive v0.1.0 addons/4x_client | tar -x
godot --headless --import
```

`v0.1.0` is the version to take: any tag of this repository. The last line lets Godot find the new classes; opening the project in the editor does the same.

Commit `addons/4x_client` with the game. Before an update, read the [changelog](../addons/4x_client/CHANGELOG.md) from the version you have up to the one you take. The top entry in the game's own copy says which one that is.

Don't change the copy in a game, because the next update replaces it. Change it here and take the new version.

## In the game

- The game needs its content pack, the same folder the engine runs with, for example at `res://content`. Godot takes its JSON files along when it exports the game.
- Leave the tables of [random rewards](client.md#random-rewards) out of the export: they are for servers only, and anybody could read them in the game. In the export preset, under "Resources", put `content/drops.json, content/drops/*` into the filter to exclude files. The client works without them.
- With `FourXServerPack`, a change of the pack [reaches players without a new version of the game](client.md#the-servers-pack). Put the server's latest pack into every new version all the same: the first start goes by it when the server's can't be read.
- Godot for Android only reaches the network with the **Internet** permission, in the export preset under "Permissions".
- **Set the version** in the project settings, under Application > Config, and raise it with every release. Without one, your server can never ask for [a newer app](client.md#when-the-app-is-too-old). Only numbers with dots between them count, such as `1.4.0`, 32 characters at most. `v1.4` or `1.4.0-beta` is no version for the server.
- Leave the version that players see empty in the export presets: "Version > Name" for Android and "Short Version" for iOS. The stores then show the project's. One that is set there is for the store only: the game itself doesn't know it and tells the server the project's. "Version > Code" for Android and "Version" for iOS are something else, the number of the build. Only the stores look at them, and want a higher one with every upload.
- A released game should use an `https://` address, because every request carries the player's token.
- **Don't release a game with this version.** It keeps the secret that signs the player in as plain text in the game's own folder, which is fine while you develop. A released game has to keep it in the phone's own store for secrets, and the add-on can't do that yet.

Then go on with [using the client](client.md).

## Live updates on your server

The engine tells players at once what is new in their alliance, over a WebSocket at `/live`. The [engine's doc](https://github.com/Kertsu/4x-engine/blob/main/docs/live-updates.md) has all of it. If you put a proxy or a load balancer in front of the engine, it has to:

- **let the WebSocket through:** pass on `GET /live` over HTTP/1.1 with its headers `Upgrade` and `Connection`. Many proxies drop those until you tell them not to.
- **pass on `Authorization`, `X-Client-Platform` and `X-Client-Version`,** like for every other request. The player's token is never in the address, so it is in no log of addresses.
- **leave a quiet connection open for more than a minute.** The engine and the client each send a sign of life every 30 seconds.

An `https://` address leads to a `wss://` one, with the same certificate.

Nothing else depends on it. When it doesn't get through, players have the same game, and see the news of their alliance up to half a minute later. A game can also [turn it off](client.md#live-updates).

## Release a version

1. Put the new version and what changed for a game at the top of `addons/4x_client/CHANGELOG.md`. While the version starts with `0.`, the second number goes up when a game has to change something, and the third when it doesn't.
2. Merge it into `main`.
3. Tag that commit: `git tag v0.1.0 && git push origin v0.1.0`. Never move a tag.
