# Working on Ping

One source folder, one installed app, one way to update it.

- **Source:** the git clone whose `origin` is `github.com/joseguardo/Ping`. Before editing, check it with `git remote -v`. Don't make other copies of the project.
- **Installed app:** `~/Applications/Ping.app`, the one Launchpad opens. Never edit, copy or replace it by hand.
- **To update the app:** commit on `main`, then run `scripts/update.sh`. It builds that commit, pushes it to GitHub and installs it. No pull request needed.
- **If it refuses, fix the cause it prints.** Don't work around the checks in `scripts/install.py`.
- **To show unfinished work:** `scripts/build.sh`, then `open -n dist/Ping.app --args --demo`. This doesn't touch the installed app.
- Other agents may be working in the same folder. Commit only your own files, and don't stash, reset or switch branches over their changes.

Tests, project layout and interface text: [CONTRIBUTING.md](CONTRIBUTING.md).
