#!/usr/bin/env zsh
# Prepares config folders for extra accounts: shares history and settings with ~/.claude, keeps logins separate.
# Usage: ./setup.zsh [folder...]   (default: ~/.claude-2). Never overwrites anything.
# To add an account later, pass all extra folders again: finished ones are only checked.
emulate -L zsh
main="$HOME/.claude"
folders=("${@:-$HOME/.claude-2}")
folders=("${(@)folders:a}")

[[ -d $main/projects ]] || { print -u2 "$main/projects not found. Run 'claude' once on account 1 first."; exit 1; }

failed=0
for folder in "$folders[@]"; do
  print "$folder"
  if [[ $folder == ${main:a} ]]; then print -u2 "  $main is account 1, choose another folder"; failed=1; continue; fi
  mkdir -p "$folder" && chmod 700 "$folder" || { failed=1; continue; }
  for item in projects settings.json CLAUDE.md skills; do
    [[ -e $main/$item ]] || continue
    if [[ $folder/$item -ef $main/$item ]]; then
      print "  ok       $item"
    elif [[ -e $folder/$item || -L $folder/$item ]]; then
      print -u2 "  skipped  $item: already exists, merge it by hand"
      [[ $item == projects ]] && failed=1
    else
      ln -s "$main/$item" "$folder/$item" && print "  linked   $item" || failed=1
    fi
  done
done
(( failed )) && { print -u2 "Not finished: every account needs its own folder with 'projects' linked to $main/projects."; exit 1; }

print "\nAdd to ~/.zshrc:\n"
print -r -- "CLAUDE_SWITCH_DIRS=(~/.claude ${(@q)folders})"
for (( n = 1; n <= $#folders; n++ )); do
  print -r -- "alias claude$(( n + 1 ))='CLAUDE_CONFIG_DIR=\"\$CLAUDE_SWITCH_DIRS[$(( n + 1 ))]\" claude'"
done
print -r -- "source ${(q)${0:A:h}}/claude-switch.zsh"
print "\nThen open a new terminal, run each new command (claude2, ...) and log in with that account."
