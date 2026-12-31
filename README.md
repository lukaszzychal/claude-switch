# claude-switch

Move a [Claude Code](https://claude.com/claude-code) session between your accounts on the same computer, for example private, work and client. The conversation and the session name stay the same.

```
claude-switch cdedb273 2    # continue this session on account 2
claude-switch cdedb273 3    # then on account 3
claude-switch cdedb273 1    # and back on account 1
claude-switch cdedb273      # open it on the account where it already runs
```

It works with two or more accounts. This is an unofficial helper, not made by Anthropic.

## Requirements

- zsh
- [jq](https://jqlang.org/)
- Claude Code with background sessions (`claude --bg`, `stop`, `attach`). Checked with 2.1.358 on macOS.

## Installation

1. Install `jq` if you do not have it: `brew install jq` on macOS, `sudo apt install jq zsh` on Debian or Ubuntu.
2. Log in to account 1 the usual way, by running `claude`.
3. Clone the repository and prepare a folder for each extra account:

   ```
   git clone https://github.com/lukaszzychal/claude-switch.git ~/claude-switch
   ~/claude-switch/setup.zsh
   ```

   Without arguments it prepares one folder, `~/.claude-2`. For more accounts, or other names, list the folders:

   ```
   ~/claude-switch/setup.zsh ~/.claude-work ~/.claude-client
   ```

4. Add the lines printed by the script to `~/.zshrc`. For the example above they look like this (with full paths):

   ```
   CLAUDE_SWITCH_DIRS=(~/.claude ~/.claude-work ~/.claude-client)
   alias claude2='CLAUDE_CONFIG_DIR="$CLAUDE_SWITCH_DIRS[2]" claude'
   alias claude3='CLAUDE_CONFIG_DIR="$CLAUDE_SWITCH_DIRS[3]" claude'
   source ~/claude-switch/claude-switch.zsh
   ```

   The position on the list is the account number. Keep `~/.claude` first.

5. Open a new terminal, run `claude2` (then `claude3`, and so on) and log in with that account.
6. Check the installation: `whence -w claude-switch` should print `claude-switch: function`.

To update, run `git -C ~/claude-switch pull` and open a new terminal.

To uninstall, remove the lines from `~/.zshrc` and delete `~/claude-switch`. The folders of the extra accounts stay, with their logins. If you delete them too, first remove the links inside them, not the files they point to.

### Adding another account later

This example adds a third account to a setup that already has `~/.claude-2`.

1. Run the setup with all extra folders, the old one and the new one. Folders that are ready are only checked:

   ```
   ~/claude-switch/setup.zsh ~/.claude-2 ~/.claude-3
   ```

2. In `~/.zshrc`, replace the old lines with the ones the script prints. The list gets a third folder and there is a new `claude3` alias:

   ```
   CLAUDE_SWITCH_DIRS=(~/.claude ~/.claude-2 ~/.claude-3)
   alias claude2='CLAUDE_CONFIG_DIR="$CLAUDE_SWITCH_DIRS[2]" claude'
   alias claude3='CLAUDE_CONFIG_DIR="$CLAUDE_SWITCH_DIRS[3]" claude'
   source ~/claude-switch/claude-switch.zsh
   ```

3. Open a new terminal, run `claude3` and log in with the third account.
4. Move a session there: `claude-switch <id> 3`.

Add new folders at the end of the list, because the position is the account number.

### What the setup does

Claude Code keeps its login and data in one folder, which `CLAUDE_CONFIG_DIR` can change. The script creates one folder per extra account and links these items to `~/.claude`, if they exist there:

| Item | Why it is shared |
|---|---|
| `projects` | session history, required by `claude-switch` |
| `settings.json`, `CLAUDE.md`, `skills` | the same behaviour on all accounts; you can delete these links |

The login is not shared. The script never overwrites files. If a folder already has its own `projects`, the script reports it, and you need to merge that folder by hand.

**Privacy:** all linked accounts can read all sessions from this computer. Do not link the folders if work and private conversations must stay apart.

## Usage

1. Type `/status` in the session and copy the Session ID. The first 8 characters are enough.
2. In another terminal run `claude-switch <id> 2`. You can do this from any folder.
3. Type `/status` again to check the account.

Good to know:

- On the first message after a move Claude Code shows "This session belongs to another account". Choose "Copy to ... and continue", then "Continue". The conversation goes on as a copy with a new session ID, and `claude-switch` gives it the old name. The list in `claude agents` still shows the old ID; both IDs work with `claude-switch`.
- Moving stops the session first, so its background commands and subagents are interrupted.
- A session that is working is refused. Wait until it finishes.
- A session open directly in another terminal is refused. Type `/exit` there first.
- Connectors from claude.ai belong to an account and may need a separate login.
- The first message after a move sends the whole conversation again, so a long session uses more of the limit. `/compact` helps later.

## Problems

| Message | What to do |
|---|---|
| `command not found: claude-switch` | The terminal was opened before the setup. Run `source ~/.zshrc` or open a new one. |
| The session is now called "... (Branch)" | It was moved with an older version. Type `/rename <old name>` in it once and update `claude-switch`. |
| `Found 0 sessions` | Check the ID in `/status`. |
| `Found 2 sessions` | Paste the full ID. |
| `projects is not linked` | Run `setup.zsh` with the folder named in the message. |
| `did not start on account` | Run `claude agents` and look for a copy with a new ID. |

## How it works

`claude-switch` finds the session file and its project folder, runs `claude stop` on the old account, then `claude --bg --resume` and `claude attach` on the new one. A plain `claude --resume` of a stopped background session created a copy with a new ID and name, which is why the script uses `--bg`.

Claude Code also makes a copy when you continue the session on another account, and names it after the first message. To keep the name, the script starts the session with a `UserPromptSubmit` hook that sets the title of that one copy. The hook belongs to the moved session only; your `settings.json` is not changed.

It reads files in `~/.claude/sessions` and `~/.claude/projects`. Their format is internal to Claude Code and may change with an update.

## Tests

```
zsh tests/claude_switch_test.zsh
```

The tests use a fake `claude` command and a temporary home folder, so they need no account.

## License

[MIT](LICENSE). Built with the help of AI (Claude Code).
