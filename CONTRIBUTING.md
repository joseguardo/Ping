# Contributing

Open an issue before starting a large change. Small fixes can go straight to a pull request. English and Spanish are both fine; most code comments are in Spanish.

## Build and test

```sh
swift build && scripts/test.py && scripts/test_vscode.py
swift build -c release && scripts/stress.py   # optional: 300 sessions, 60 terminals
```

The tests use a temporary folder and don't touch your agent settings or sessions. They do open Ping on your screen. Run both test scripts before you open a pull request.

To check the design, save a picture of every screen: `.build/debug/Ping --shots /tmp/ping-shots --lang en`

## Publish

`scripts/update.sh` builds the latest commit on `main`, pushes it to GitHub and installs it. It needs write access to the repository. `scripts/install.py` only installs a build of GitHub's `main`, so the installed app always matches it. To look at unfinished work, run `scripts/build.sh` and then `open -n dist/Ping.app --args --demo`.

## Where things are

- `Sources/PingCore`: the protocol, and replies in each agent's format.
- `Sources/ping-hook`: the command the agents' hooks run. It talks to the app through `~/.ping/ping.sock`.
- `Sources/Ping`: the app. `Store` holds the state, `Views` the interface and `PingPanel` the window.
- `vscode`: the companion extension that opens sessions and pastes messages in VS Code.
- `spike/`: early experiments with the agents' hooks, with results.

## Interface text

Write the Spanish text in the code as `T("…")` and add its English version to `Lang.swift`. The tests fail if a translation is missing or unused.
