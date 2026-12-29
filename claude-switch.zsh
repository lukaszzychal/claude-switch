# claude-switch <session-id> [account number]: move a Claude Code session between accounts without creating a copy.
# Source this file from ~/.zshrc. Requires zsh, jq and the claude CLI.
# CLAUDE_SWITCH_DIRS lists the config folder of each account; the position is the account number.
(( $#CLAUDE_SWITCH_DIRS )) || typeset -ga CLAUDE_SWITCH_DIRS=("$HOME/.claude" "$HOME/.claude-2")

_claude_switch_live() {  # prints "account pid kind status" for a live session
  emulate -L zsh
  local acc f pid kind st
  for acc in {1..$#CLAUDE_SWITCH_DIRS}; do
    for f in "$CLAUDE_SWITCH_DIRS[$acc]"/sessions/*.json(N); do
      pid=
      IFS=$'\t' read -r pid kind st < <(jq -r --arg id "$1" 'select(.sessionId==$id)|[.pid,.kind,(.status//"unknown")]|@tsv' "$f")
      [[ -n $pid ]] && kill -0 $pid 2>/dev/null && { print -r -- "$acc $pid $kind $st"; return 0; }
    done
  done
  return 1
}

# Runs claude on the given account: _claude_switch_run <account> <arguments...>
_claude_switch_run() {
  emulate -L zsh
  local dir=$CLAUDE_SWITCH_DIRS[$1]; shift
  # ~/.claude must run without CLAUDE_CONFIG_DIR: setting it changes which login is used
  if [[ ${dir:a} == ${HOME:a}/.claude ]]; then
    env -u CLAUDE_CONFIG_DIR claude "$@"
  else
    env CLAUDE_CONFIG_DIR="$dir" claude "$@"
  fi
}

claude-switch() {
  emulate -L zsh
  local count=$#CLAUDE_SWITCH_DIRS
  if [[ ! $1 =~ '^[0-9a-f-]{8,36}$' || ! ${2:-1} =~ '^[1-9][0-9]?$' ]] || (( ${2:-1} > count )); then
    print -u2 "Usage: claude-switch <session id, at least 8 characters> [account 1-$count]"; return 2
  fi
  local tool
  for tool in jq claude; do
    (( $+commands[$tool] )) || { print -u2 "claude-switch needs '$tool' in PATH."; return 1; }
  done

  local -a files=("$HOME"/.claude/projects/*/$1*.jsonl(N))
  files=(${files:#*.orphaned-*})
  if (( $#files != 1 )); then
    print -u2 "Found $#files sessions matching $1, need exactly one."; return 1
  fi
  local id=${files[1]:t:r} slug=${files[1]:h:t} dir= d live i
  # --resume only finds the session from the project folder it belongs to
  while IFS= read -r d; do
    [[ ${d//[^a-zA-Z0-9]/-} == $slug ]] && { dir=$d; break; }
  done < <(jq -r '.cwd? // empty' "${files[1]}" 2>/dev/null | awk '!seen[$0]++')
  if [[ ! -d $dir ]]; then print -u2 "Cannot find the project folder of this session ($slug)."; return 1; fi

  live=$(_claude_switch_live $id)
  local -a s=(${=live})
  local target=${2:-${s[1]:-1}}
  local target_dir=$CLAUDE_SWITCH_DIRS[$target]
  if [[ ! "$target_dir/projects" -ef "$HOME/.claude/projects" ]]; then
    print -u2 "$target_dir/projects is not linked to ~/.claude/projects. Run setup.zsh first."; return 1
  fi

  if [[ -n $live ]]; then
    if [[ $s[3] != bg ]]; then
      print -u2 "The session is open in another terminal (account $s[1], pid $s[2]). Type /exit there and try again."; return 1
    fi
    if [[ $s[1] == $target ]]; then _claude_switch_run $target attach ${id[1,8]}; return; fi
    if [[ $s[4] == busy ]]; then
      print -u2 "The session is working on account $s[1]. Wait until it finishes."; return 1
    fi
    print "Moving the session from account $s[1] to account $target..."
    _claude_switch_run $s[1] stop ${id[1,8]} || return 1
    for i in {1..20}; do _claude_switch_live $id >/dev/null || break; sleep 0.5; done
    if _claude_switch_live $id >/dev/null; then print -u2 "The session is still running, stopping here to avoid a copy."; return 1; fi
  fi

  # --bg keeps the session ID and name; a plain --resume of a stopped background session makes a renamed copy
  ( cd "$dir" && _claude_switch_run $target --bg --resume $id ) || return 1
  for i in {1..20}; do live=$(_claude_switch_live $id) && break; sleep 0.5; done
  s=(${=live})
  if [[ $s[1] != $target ]]; then
    print -u2 "Session $id did not start on account $target. Check 'claude agents' (a copy may exist)."; return 1
  fi
  _claude_switch_run $target attach ${id[1,8]}
}
