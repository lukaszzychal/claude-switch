#!/usr/bin/env zsh
# Runs cwroc against a fake claude CLI in a temporary HOME. No login or network needed.
root=${0:A:h:h}
tmp=$(mktemp -d); tmp=${tmp:A}
sleep 300 & live_pid=$!
trap 'kill $live_pid 2>/dev/null; rm -rf "$tmp"' EXIT
export HOME=$tmp/home LOG=$tmp/log LIVE_PID=$live_pid ID=aaaaaaaa-1111-2222-3333-444444444444
unset CLAUDE_CONFIG_DIR
export CWROC_ACCOUNT2_DIR=$HOME/.claude-2
mkdir -p $tmp/bin $tmp/work/my.app $HOME/.claude/sessions
project=$tmp/work/my.app
slug=${project//[^a-zA-Z0-9]/-}
mkdir -p $HOME/.claude/projects/$slug
print -r -- "{\"cwd\":\"$project\"}" > $HOME/.claude/projects/$slug/$ID.jsonl

cat > $tmp/bin/claude <<'STUB'
#!/usr/bin/env zsh
cfg=${CLAUDE_CONFIG_DIR:-$HOME/.claude}
print -r -- "${cfg:t} ${PWD:t} $*" >> $LOG
case $1 in
  stop) rm -f $cfg/sessions/*.json ;;
  --bg) [[ -n $STUB_COPY ]] || print -r -- "{\"pid\":$LIVE_PID,\"sessionId\":\"$3\",\"kind\":\"bg\",\"status\":\"idle\"}" > $cfg/sessions/1.json ;;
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
  [[ -z $1 ]] || print -r -- "{\"pid\":$LIVE_PID,\"sessionId\":\"$ID\",\"kind\":\"$2\",\"status\":\"$3\"}" > $HOME/$1/sessions/1.json
}
calls() { cut -d' ' -f1,3- $LOG | paste -sd'|' -; }

source $root/cwroc.zsh
cd $tmp
: > $LOG

cwroc aaaaaaaa 2 2>/dev/null;  check "refuses account 2 before setup" 1 $?
$root/setup.zsh >/dev/null;    check "setup succeeds" 0 $?
[[ $HOME/.claude-2/projects -ef $HOME/.claude/projects ]]; check "setup links history" 0 $?
$root/setup.zsh >/dev/null;    check "setup can run again" 0 $?
mkdir -p $HOME/other/projects
$root/setup.zsh $HOME/other >/dev/null 2>&1; check "setup keeps an existing history folder" 1 $?
mkdir -p $HOME/.claude-2/sessions

cwroc short 2>/dev/null;       check "rejects a short id" 2 $?
cwroc aaaaaaaa 3 2>/dev/null;  check "rejects an unknown account" 2 $?
cwroc bbbbbbbb 2>/dev/null;    check "rejects an unknown session" 1 $?

session .claude bg idle; cwroc aaaaaaaa 2 >/dev/null
check "moves 1 -> 2 with the same id" ".claude stop aaaaaaaa|.claude-2 --bg --resume $ID|.claude-2 attach aaaaaaaa" "$(calls)"
check "resumes from the project folder" my.app "$(grep -- --resume $LOG | cut -d' ' -f2)"

session .claude-2 bg waiting; cwroc $ID 1 >/dev/null
check "moves 2 -> 1 with the same id" ".claude-2 stop aaaaaaaa|.claude --bg --resume $ID|.claude attach aaaaaaaa" "$(calls)"

session .claude-2 bg idle; cwroc aaaaaaaa
check "without a number stays where it runs" ".claude-2 attach aaaaaaaa" "$(calls)"

session; cwroc aaaaaaaa 2 >/dev/null
check "opens a closed session" ".claude-2 --bg --resume $ID|.claude-2 attach aaaaaaaa" "$(calls)"

session .claude bg busy; cwroc aaaaaaaa 2 2>/dev/null; check "refuses a busy session" "1:" "$?:$(calls)"
session .claude interactive idle; cwroc aaaaaaaa 2 2>/dev/null; check "refuses a session open elsewhere" "1:" "$?:$(calls)"

sleep() { :; }  # skip the wait for a session that never starts
session; STUB_COPY=1 cwroc aaaaaaaa 2 >/dev/null 2>&1; check "reports when the session does not start" 1 $?

(( fails == 0 )) && print "All tests passed" || { print "$fails failed"; exit 1; }
