# Ping

[Español](README.es.md)

A floating macOS panel that tells you when Claude Code or Codex finishes or needs you, and lets you reply without switching windows.

![Ping showing five agent sessions grouped by project](docs/panel.png)

![A permission request from Claude, with buttons to allow or deny it](docs/approval.png)

## Install

You need macOS 14 or later, Swift 6.1 (it comes with Xcode 16.3) and Python 3.

```sh
git clone https://github.com/joseguardo/Ping.git
cd Ping
scripts/build.sh
scripts/install.py
```

The installer copies the app to `~/Applications`, starts it at login, and adds hooks to `~/.claude/settings.json` and `~/.codex/hooks.json`. It backs up each existing file before changing it. Codex also asks you to approve the hooks once, with `/hooks`.

- Try it without installing: `open dist/Ping.app --args --demo`
- See what the installer would change: `scripts/install.py --dry-run`
- Uninstall, removing only what Ping added: `scripts/install.py --uninstall`

## What it does

- Shows every session by project, with its worktree and branch.
- Lets you answer permission requests, questions and plans. You can edit a plan before approving it.
- Opens new Claude sessions, and terminals in the same folder as a session.
- Attaches files and screenshots.
- Works in English and Spanish.

## Good to know

- Ping approves nothing by itself, except in sessions where you turn on "Approve all". Your `deny` rules still apply there.
- If Ping is closed, your agents ask you in their usual place.
- The VS Code extension doesn't accept text in a session that is already open. Ping copies your message and opens the session, and you paste it.
- Codex support is less tested than Claude Code. See [TODO.md](TODO.md) (in Spanish).

## Contributing

Bug reports and pull requests are welcome, in English or Spanish. See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE). The built-in terminal is [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm), also MIT.
