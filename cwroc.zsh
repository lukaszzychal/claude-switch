# cwroc <session-id> [1|2]: move a Claude Code session between two accounts without creating a copy.
# Source this file from ~/.zshrc. Requires zsh, jq and the claude CLI.
# Account 1 always uses ~/.claude; set CWROC_ACCOUNT2_DIR before sourcing if account 2 is not in ~/.claude-2.
: ${CWROC_ACCOUNT2_DIR:="$HOME/.claude-2"}

_cwroc_live() {  # prints "account pid kind status" for a live session
  emulate -L zsh
  local -a dirs=("$HOME/.claude" "$CWROC_ACCOUNT2_DIR")
  local acc f pid kind st
  for acc in 1 2; do
    for f in "$dirs[$acc]"/sessions/*.json(N); do
      pid=
      IFS=$'\t' read -r pid kind st < <(jq -r --arg id "$1" 'select(.sessionId==$id)|[.pid,.kind,(.status//"unknown")]|@tsv' "$f")
      [[ -n $pid ]] && kill -0 $pid 2>/dev/null && { print -r -- "$acc $pid $kind $st"; return 0; }
    done
  done
  return 1
}

cwroc() {
  emulate -L zsh
  if [[ ! $1 =~ '^[0-9a-f-]{8,36}$' || ! ${2:-1} =~ '^[12]$' ]]; then
    print -u2 "Usage: cwroc <session id, at least 8 characters> [1|2]"; return 2
  fi
  local tool
  for tool in jq claude; do
    (( $+commands[$tool] )) || { print -u2 "cwroc needs '$tool' in PATH."; return 1; }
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

  live=$(_cwroc_live $id)
  local -a s=(${=live})
  local target=${2:-${s[1]:-1}}
  if [[ $target == 2 && ! "$CWROC_ACCOUNT2_DIR/projects" -ef "$HOME/.claude/projects" ]]; then
    print -u2 "$CWROC_ACCOUNT2_DIR/projects is not linked to ~/.claude/projects. Run setup.zsh first."; return 1
  fi
  # Account 1 must run without CLAUDE_CONFIG_DIR: setting it changes which login is used
  local -a on1=(env -u CLAUDE_CONFIG_DIR claude) on2=(env CLAUDE_CONFIG_DIR=$CWROC_ACCOUNT2_DIR claude) from to
  [[ $target == 1 ]] && to=($on1) || to=($on2)

  if [[ -n $live ]]; then
    if [[ $s[3] != bg ]]; then
      print -u2 "The session is open in another terminal (account $s[1], pid $s[2]). Type /exit there and try again."; return 1
    fi
    if [[ $s[1] == $target ]]; then "${to[@]}" attach ${id[1,8]}; return; fi
    if [[ $s[4] == busy ]]; then
      print -u2 "The session is working on account $s[1]. Wait until it finishes."; return 1
    fi
    [[ $s[1] == 1 ]] && from=($on1) || from=($on2)
    print "Moving the session from account $s[1] to account $target..."
    "${from[@]}" stop ${id[1,8]} || return 1
    for i in {1..20}; do _cwroc_live $id >/dev/null || break; sleep 0.5; done
    if _cwroc_live $id >/dev/null; then print -u2 "The session is still running, stopping here to avoid a copy."; return 1; fi
  fi

  # --bg keeps the session ID and name; a plain --resume of a stopped background session makes a renamed copy
  ( cd "$dir" && "${to[@]}" --bg --resume $id ) || return 1
  for i in {1..20}; do live=$(_cwroc_live $id) && break; sleep 0.5; done
  s=(${=live})
  if [[ $s[1] != $target ]]; then
    print -u2 "Session $id did not start on account $target. Check 'claude agents' (a copy may exist)."; return 1
  fi
  "${to[@]}" attach ${id[1,8]}
}
