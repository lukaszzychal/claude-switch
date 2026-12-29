#!/usr/bin/env zsh
# Prepares the config folder of account 2: shares history and settings with account 1, keeps the login separate.
# Usage: ./setup.zsh [folder]   (default: ~/.claude-2). Never overwrites anything.
emulate -L zsh
main="$HOME/.claude"
second="${1:-${CWROC_ACCOUNT2_DIR:-$HOME/.claude-2}}"
second="${second:a}"

[[ -d $main/projects ]] || { print -u2 "$main/projects not found. Run 'claude' once on account 1 first."; exit 1; }
[[ $second != ${main:a} ]] || { print -u2 "Account 2 needs a folder other than $main."; exit 1; }
mkdir -p "$second" && chmod 700 "$second" || exit 1

failed=0
for item in projects settings.json CLAUDE.md skills; do
  [[ -e $main/$item ]] || continue
  if [[ $second/$item -ef $main/$item ]]; then
    print "ok       $item"
  elif [[ -e $second/$item || -L $second/$item ]]; then
    print -u2 "skipped  $item: $second/$item already exists, merge it by hand"
    [[ $item == projects ]] && failed=1
  else
    ln -s "$main/$item" "$second/$item" && print "linked   $item" || failed=1
  fi
done
(( failed )) && { print -u2 "Sessions are not shared yet: 'projects' must be a link."; exit 1; }

print "
Add to ~/.zshrc:

export CWROC_ACCOUNT2_DIR=${(q)second}
alias claude2='CLAUDE_CONFIG_DIR=\"\$CWROC_ACCOUNT2_DIR\" claude'
source ${(q)${0:A:h}}/cwroc.zsh

Then open a new terminal, run 'claude2' and log in with the second account."
