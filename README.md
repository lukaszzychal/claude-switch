# cwroc

Move a [Claude Code](https://claude.com/claude-code) session between two accounts on the same computer, for example private and work. The conversation, session ID and name stay the same.

```
cwroc cdedb273 2    # continue this session on account 2
cwroc cdedb273 1    # and back on account 1
cwroc cdedb273      # open it on the account where it already runs
```

The name comes from the Polish "wróć" (come back). This is an unofficial helper, not made by Anthropic.

## Requirements

- zsh
- [jq](https://jqlang.org/)
- Claude Code with background sessions (`claude --bg`, `stop`, `attach`). Checked with 2.1.358 on macOS.

## Installation

1. Install `jq` if you do not have it: `brew install jq` on macOS, `sudo apt install jq zsh` on Debian or Ubuntu.
2. Log in to account 1 the usual way, by running `claude`.
3. Clone the repository and prepare the folder for account 2:

   ```
   git clone https://github.com/lukaszzychal/cwroc.git ~/cwroc
   ~/cwroc/setup.zsh
   ```

   The default folder is `~/.claude-2`. To use another one: `~/cwroc/setup.zsh ~/.claude-work`.
4. Add the lines printed by the script to `~/.zshrc`. With the default folder they look like this:

   ```
   export CWROC_ACCOUNT2_DIR=$HOME/.claude-2
   alias claude2='CLAUDE_CONFIG_DIR="$CWROC_ACCOUNT2_DIR" claude'
   source ~/cwroc/cwroc.zsh
   ```

5. Open a new terminal, run `claude2` and log in with the second account.
6. Check the installation: `whence -w cwroc` should print `cwroc: function`.

To update, run `git -C ~/cwroc pull` and open a new terminal.

To uninstall, remove the lines from `~/.zshrc` and delete `~/cwroc`. The folder of account 2 stays, with its login. If you delete it too, first remove the links inside it, not the files they point to.

### What the setup does

Claude Code keeps its login and data in one folder, which `CLAUDE_CONFIG_DIR` can change. The script creates a second folder and links these items to `~/.claude`, if they exist there:

| Item | Why it is shared |
|---|---|
| `projects` | session history, required by `cwroc` |
| `settings.json`, `CLAUDE.md`, `skills` | the same behaviour on both accounts; you can delete these links |

The login is not shared. The script never overwrites files. If account 2 already has its own `projects` folder, the script stops, and you need to merge that folder by hand.

**Privacy:** both accounts can read all sessions from this computer. Do not link the folders if work and private conversations must stay apart.

## Usage

1. Type `/status` in the session and copy the Session ID. The first 8 characters are enough.
2. In another terminal run `cwroc <id> 2`. You can do this from any folder.
3. Type `/status` again to check the account.

Good to know:

- Moving stops the session first, so its background commands and subagents are interrupted.
- A session that is working is refused. Wait until it finishes.
- A session open directly in another terminal is refused. Type `/exit` there first.
- Connectors from claude.ai belong to an account and may need a separate login.
- The first message after a move sends the whole conversation again, so a long session uses more of the limit. `/compact` helps later.

## Problems

| Message | What to do |
|---|---|
| `command not found: cwroc` | The terminal was opened before the setup. Run `source ~/.zshrc` or open a new one. |
| `Found 0 sessions` | Check the ID in `/status`. |
| `Found 2 sessions` | Paste the full ID. |
| `projects is not linked` | Run `setup.zsh` for the folder set in `CWROC_ACCOUNT2_DIR`. |
| `did not start on account` | Run `claude agents` and look for a copy with a new ID. |

## How it works

`cwroc` finds the session file and its project folder, runs `claude stop` on the old account, then `claude --bg --resume` and `claude attach` on the new one. A plain `claude --resume` of a stopped background session created a copy with a new ID and name, which is why the script uses `--bg`.

It reads files in `~/.claude/sessions` and `~/.claude/projects`. Their format is internal to Claude Code and may change with an update.

## Tests

```
zsh tests/cwroc_test.zsh
```

The tests use a fake `claude` command and a temporary home folder, so they need no account.

## License

[MIT](LICENSE). Built with the help of AI (Claude Code).
