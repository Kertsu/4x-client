# Conventions

These follow [4x-engine's conventions](https://github.com/Kertsu/4x-engine/blob/main/docs/conventions.md) wherever they fit a Godot add-on. What holds here is written out, so you don't need both files open.

**Language.** GDScript, with a type on every variable, parameter and return value. Every warning of Godot counts as an error here, so a missing type doesn't load. Not C#: Godot still calls its export to phones experimental.

**Layout.** The add-on lives in `addons/`, the only folder a game installs, and the samples in `samples/`. Inside the add-on, code is grouped by feature, not by kind: `march/` holds the march model, its rules and its orders. One main class or one group of closely related functions per file, named after it in snake_case (`server_clock.gd`).

**Naming.** Names are spelled out: `base`, `march`, `resource_id`, never `b`, `m`, `rid`. A `find_*` function returns the thing or null. A `get_*` function is for something that must exist, so a missing one is a bug in the caller. The rest follows Godot's [style guide](https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/gdscript_styleguide.html): tabs, constants in `CONSTANT_CASE`, signals in the past tense (`build_finished`).

**Global names.** Godot puts every `class_name` in one list for the whole game, so ours can clash with a game's own. Give one only to classes that games use, with a prefix.

**Errors.** GDScript has no exceptions. An order the server refuses is a normal result that carries the engine's error code (`QUEUE_BUSY`), also when this version doesn't know the code. Every public method that can fail says in its doc comment which codes to expect and when.

**Numbers.** No unexplained literals in rules: name the constant, with its unit (`RETRY_DELAY_SECONDS`).

**Functions.** Blank lines separate a function's steps: load, check, change, save.

**Godot's files.** Commit the `.uid` and `.import` files that Godot writes next to scripts and assets. `.godot/` is a cache and stays out.

**Commits.** [Conventional Commits](https://www.conventionalcommits.org/) with the feature as scope, subject at most 50 characters: `feat(march): ...`, `refactor(session): ...`. The body says why in a `Summary:` paragraph, then what in a `Changes:` bullet list. A footer, when there is one, links the work: `Implements <link>` for a feature or task, `Resolves <link>` for an issue or bug. A commit made with Claude Code ends with a `Co-Authored-By: Claude <noreply@anthropic.com>` trailer, after the footer and a blank line; `.claude/settings.json` turns it on for this repository, and other agents don't add it. Run `git config core.hooksPath .githooks` once per clone to have the subject checked.

**Issues.** An issue is small enough when it adds one thing that somebody can see or try, such as one order that a game can give, and can't be split without leaving something half-working. If the `Changes:` of its commits would cover several features, split it. Split by what a game can do, never by layer: each issue brings its own part of the rules, the fake server, the sample, the tests and the docs. One commit for one issue is fine. About 300 to 600 new lines outside the tests are a good size, as a guide and not a limit: much smaller ones cost more to review and merge than to build.

**Branches.** Work happens on a branch named after its type (`feat/first-slice`, `fix/late-answers`) and goes through a pull request into `next`, the branch that collects finished work until it is merged into `main`.

**CI.** On every pull request and push to `main` or `next`, GitHub Actions checks the subjects of new commits with the same hook, the format and lint, runs the tests, and plays the scenarios on the real engine. Before you push, run `scripts/check.sh` and `scripts/test.sh` yourself. Do not merge a pull request until its checks pass.
