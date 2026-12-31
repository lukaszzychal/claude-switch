#!/usr/bin/env zsh
# Runs claude-switch against a fake claude CLI in a temporary HOME. No login or network needed.
root=${0:A:h:h}
tmp=$(mktemp -d); tmp=${tmp:A}
sleep 300 & live_pid=$!
trap 'kill $live_pid 2>/dev/null; rm -rf "$tmp"' EXIT
export HOME=$tmp/home LOG=$tmp/log LIVE_PID=$live_pid ID=aaaaaaaa-1111-2222-3333-444444444444
unset CLAUDE_CONFIG_DIR
CLAUDE_SWITCH_DIRS=($HOME/.claude $HOME/.claude-2 "$HOME/.claude 3")
mkdir -p $tmp/bin $tmp/work/my.app $HOME/.claude/sessions
project=$tmp/work/my.app
slug=${project//[^a-zA-Z0-9]/-}
mkdir -p $HOME/.claude/projects/$slug
print -r -- "{\"cwd\":\"$project\"}" > $HOME/.claude/projects/$slug/$ID.jsonl

cat > $tmp/bin/claude <<'STUB'
#!/usr/bin/env zsh
cfg=${CLAUDE_CONFIG_DIR:-$HOME/.claude}
print -r -- "${${cfg:t}// /-} ${PWD:t} $*" >> $LOG
case $1 in
  stop) rm -f "$cfg"/sessions/*.json ;;
  --bg) [[ -n $STUB_COPY ]] || print -r -- "{\"pid\":$LIVE_PID,\"sessionId\":\"$3\",\"kind\":\"bg\",\"status\":\"idle\"}" > "$cfg/sessions/1.json" ;;
esac
STUB
chmod +x $tmp/bin/claude
path=($tmp/bin $path)

fails=0
check() {  # check <name> <expected> <actual>
  if [[ $2 == $3 ]]; then print "ok   $1"; else print "FAIL $1\n  expected: $2\n  actual:   $3"; (( ++fails )); fi
}
session() {  # session <config dir> <kind> <status>
  rm -f $HOME/.claude*/sessions/*.json(N); : > $LOG
  [[ -z $1 ]] || print -r -- "{\"pid\":$LIVE_PID,\"sessionId\":\"$ID\",\"kind\":\"$2\",\"status\":\"$3\"}" > "$HOME/$1/sessions/1.json"
}
calls() { cut -d' ' -f1,3- $LOG | paste -sd'|' -; }

source $root/claude-switch.zsh
cd $tmp
: > $LOG

claude-switch aaaaaaaa 2 2>/dev/null;  check "refuses account 2 before setup" 1 $?
$root/setup.zsh >/dev/null;    check "setup succeeds" 0 $?
[[ $HOME/.claude-2/projects -ef $HOME/.claude/projects ]]; check "setup links history" 0 $?
$root/setup.zsh >/dev/null;    check "setup can run again" 0 $?
mkdir -p $HOME/other/projects
$root/setup.zsh $HOME/other >/dev/null 2>&1; check "setup keeps an existing history folder" 1 $?
config=$($root/setup.zsh $HOME/.claude-2 "$HOME/.claude 3"); check "setup prepares several accounts" 0 $?
printed=$(zsh -fc "$(print -r -- $config | sed -n '/^CLAUDE_SWITCH_DIRS/,/^source/p')"$'\nprint -r -- "$#CLAUDE_SWITCH_DIRS|$CLAUDE_SWITCH_DIRS[3]|$+aliases[claude3]|$+functions[claude-switch]"')
check "setup prints a working config" "3|$HOME/.claude 3|1|1" "$printed"
mkdir -p $HOME/.claude-2/sessions "$HOME/.claude 3/sessions"

claude-switch short 2>/dev/null;       check "rejects a short id" 2 $?
for n in 0 4 x; do claude-switch aaaaaaaa $n 2>/dev/null; check "rejects account $n" 2 $?; done
claude-switch bbbbbbbb 2>/dev/null;    check "rejects an unknown session" 1 $?

session .claude bg idle; claude-switch aaaaaaaa 2 >/dev/null
check "moves 1 -> 2 with the same id" ".claude stop aaaaaaaa|.claude-2 --bg --resume $ID|.claude-2 attach aaaaaaaa" "$(calls)"
check "resumes from the project folder" my.app "$(grep -- --resume $LOG | cut -d' ' -f2)"

session .claude-2 bg waiting; claude-switch $ID 1 >/dev/null
check "moves 2 -> 1 with the same id" ".claude-2 stop aaaaaaaa|.claude --bg --resume $ID|.claude attach aaaaaaaa" "$(calls)"

session .claude-2 bg idle; claude-switch aaaaaaaa 3 >/dev/null
check "moves 2 -> 3" ".claude-2 stop aaaaaaaa|.claude-3 --bg --resume $ID|.claude-3 attach aaaaaaaa" "$(calls)"

session ".claude 3" bg idle; claude-switch aaaaaaaa 1 >/dev/null
check "moves 3 -> 1" ".claude-3 stop aaaaaaaa|.claude --bg --resume $ID|.claude attach aaaaaaaa" "$(calls)"

session .claude-2 bg idle; claude-switch aaaaaaaa
check "without a number stays where it runs" ".claude-2 attach aaaaaaaa" "$(calls)"

session; claude-switch aaaaaaaa 2 >/dev/null
check "opens a closed session" ".claude-2 --bg --resume $ID|.claude-2 attach aaaaaaaa" "$(calls)"

session .claude bg busy; claude-switch aaaaaaaa 2 2>/dev/null; check "refuses a busy session" "1:" "$?:$(calls)"
session .claude interactive idle; claude-switch aaaaaaaa 2 2>/dev/null; check "refuses a session open elsewhere" "1:" "$?:$(calls)"

# Claude Code copies a session on the first message after a move: new session ID, same job ID
copy_id=cccccccc-1111-2222-3333-444444444444
print -r -- "{\"cwd\":\"$project\"}" > $HOME/.claude/projects/$slug/$copy_id.jsonl
copied() { session; print -r -- "{\"pid\":$LIVE_PID,\"sessionId\":\"$copy_id\",\"jobId\":\"aaaaaaaa\",\"kind\":\"bg\",\"status\":\"idle\"}" > $HOME/.claude/sessions/1.json; }
for given in cccccccc aaaaaaaa; do
  copied; claude-switch $given 2 >/dev/null
  check "moves a copied session given as $given" ".claude stop aaaaaaaa|.claude-2 --bg --resume $copy_id|.claude-2 attach cccccccc" "$(calls)"
done
copied; claude-switch cccccccc
check "attaches to a copied session by its job id" ".claude attach aaaaaaaa" "$(calls)"

name="It's \"Recircle\" \$HOME ż"
transcript=$HOME/.claude/projects/$slug/$ID.jsonl
jq -nc --arg n "$name" '{type:"custom-title",customTitle:$n},{type:"ai-title",aiTitle:"automatic"}' >> $transcript
session; claude-switch aaaaaaaa 2 >/dev/null
check "passes the name set by the user" ".claude-2 --bg --resume $ID --name $name --settings" "$(calls | sed 's/ --settings.*/ --settings/')"
hook=$(sed -n 's/.* --settings //p' $LOG | jq -r '.hooks.UserPromptSubmit[0].hooks[0].command')
run_hook() {  # run_hook <id the copy comes from> <current title>
  print -r -- "{\"forkedFrom\":{\"sessionId\":\"$1\"}}" > $tmp/copy.jsonl; 
  jq -nc --arg f $tmp/copy.jsonl --arg t "$2" '{transcript_path:$f,session_title:$t}' | sh -c "$hook"
}
check "the copy gets the name back" "$name" "$(run_hook $ID "first message (Branch 2)" | jq -r .hookSpecificOutput.sessionTitle)"
check "other copies keep their own name" "" "$(run_hook $copy_id "$name (Branch)")"
check "a later rename is kept" "" "$(run_hook $ID "New name")"

mkdir -p $HOME/.claude-2/jobs/aaaaaaaa; print '{}' > $HOME/.claude-2/jobs/aaaaaaaa/state.json
session; claude-switch aaaaaaaa 2 >/dev/null
check "adds no options to a job known on the target" ".claude-2 --bg --resume $ID|.claude-2 attach aaaaaaaa" "$(calls)"

sleep() { :; }  # skip the wait for a session that never starts
session; STUB_COPY=1 claude-switch aaaaaaaa 2 >/dev/null 2>&1; check "reports when the session does not start" 1 $?

(( fails == 0 )) && print "All tests passed" || { print "$fails failed"; exit 1; }
