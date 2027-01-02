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

The installer copies the app to `~/Applications`, so you can open it from Launchpad, starts it at login, and adds hooks to `~/.claude/settings.json` and `~/.codex/hooks.json`. If you have VS Code, it also installs a small companion extension from [`vscode/`](vscode). It backs up each existing file before changing it. Codex also asks you to approve the hooks once, with `/hooks`.

- Update it: `git pull`, then `scripts/build.sh` and `scripts/install.py` again
- Try it without installing: `open dist/Ping.app --args --demo`
- See what the installer would change: `scripts/install.py --dry-run`
- Uninstall, removing only what Ping added: `scripts/install.py --uninstall`

## What it does

- Shows every session by project, with its worktree and branch.
- Opens a session's last message when it finishes, if Ping is minimised, without taking your keyboard.
- Minimises or opens with ⌃⌥P from any app. You can change the shortcut in Settings. After you minimise it this way, only requests that need an answer open it.
- Resizes when you drag an edge or corner of the panel, or a corner of the minimised pill. It remembers one size for vertical, one for horizontal and one for the pill. Right-click and choose "Automatic size" to go back.
- Takes dictation with ⌃⌥D from any app, in Spanish or English. Tap to start and stop, or hold while you speak. The text goes to the field on screen or your latest session, and waits for Return. Settings has the language, the shortcut and an option to send 3 seconds after you stop. Audio is transcribed on your Mac.
- Lets you answer permission requests, questions and plans. You can edit a plan before approving it.
- Opens new Claude sessions, and terminals in the same folder as a session.
- Continues a Claude session in Anthropic's cloud, so it keeps going with the Mac closed and you follow it in the Claude phone app. Ping shows what will be sent, pushes it to a new `ping/…` branch and can bring the session back later. Your folder doesn't change.
- Attaches files and screenshots.
- Lets you choose its two colours, background and accent, for dark and light mode.
- Works in English and Spanish.

## Good to know

- Ping approves nothing by itself, except in sessions where you turn on "Approve all". Your `deny` rules still apply there.
- If Ping is closed, your agents ask you in their usual place.
- In VS Code, `+` opens a new Claude tab ready for your prompt. ⌥-click it to write the prompt in Ping or choose the mode.
- Messages to a session open in VS Code are pasted into it, and you press Return. This replaces what's on your clipboard. If Ping can't paste, it tells you to press ⌘V.
- Sending a session to the cloud needs a GitHub repository that the [Claude GitHub App](https://github.com/apps/claude) can write to. Claude gets a summary of the conversation, not all of it. In a public repository, anyone can see the branch.
- Codex support is less tested than Claude Code. See [TODO.md](TODO.md) (in Spanish).

## Contributing

Bug reports and pull requests are welcome, in English or Spanish. See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE). The built-in terminal is [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm), also MIT.
