# Agent guide

Start with the principles in [README.md](README.md); they hold for every change. Then open only the doc for the area you touch, using the table under "Docs" in the README.

- Before writing code, read [docs/conventions.md](docs/conventions.md).
- When a change adds or alters something a game can call or listen to, update its doc and the sample that uses it in the same commit.
- A new doc gets a row in the README table.
- The backend is [4x-engine](https://github.com/Kertsu/4x-engine). Work in this repo never changes it. When the client needs something the server doesn't offer, tell the owner.
