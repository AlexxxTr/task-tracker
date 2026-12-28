#!/usr/bin/env bash
# Runs the real program in a real terminal (a private tmux server) and over HTTP.
# Usage: tests/e2e.sh [PATH_TO_BINARY]   Without a path it builds the program first.
set -euo pipefail

WAIT_SECONDS=15
step="starting"
tmp=""
serve_pid=""

die() {
    echo "e2e: $1" >&2
    exit 1
}

mux() { tmux -L "$mux_name" -f /dev/null "$@"; }

# -J joins lines that the terminal wrapped.
screen() { mux capture-pane -pJ -t board 2>/dev/null || true; }

fail() {
    {
        echo "FAILED: $step"
        echo "  $1"
        echo "--- screen"
        screen
        echo "--- last API answer: ${status:-none} ${body:-}"
        if [ -s "$tmp/serve.log" ]; then
            echo "--- tracker serve"
            cat "$tmp/serve.log"
        fi
    } >&2
    exit 1
}

cleanup() {
    trap - EXIT INT TERM HUP
    [ -n "$tmp" ] || return 0
    if [ -n "$serve_pid" ]; then kill -KILL "$serve_pid" 2>/dev/null || true; fi
    mux kill-server 2>/dev/null || true
    # The tracker's own process, in case it outlived its terminal.
    if [ -s "$tmp/pid" ] && [ ! -e "$tmp/exit" ]; then kill -KILL "$(cat "$tmp/pid")" 2>/dev/null || true; fi
    rm -rf "$tmp"
}

step() {
    step=$1
    echo "- $1"
}

# until_ok SECONDS COMMAND...: repeats the command until it succeeds or the time is up.
until_ok() {
    local end=$((SECONDS + $1))
    shift
    until "$@"; do
        [ "$SECONDS" -lt "$end" ] || return 1
        sleep 0.05
    done
}

on_screen() { case $(screen) in *"$1"*) ;; *) return 1 ;; esac; }
off_screen() { ! on_screen "$1"; }
sees() { until_ok "${2:-$WAIT_SECONDS}" on_screen "$1" || fail "the screen never showed: $1"; }
sees_no_more() { until_ok "$WAIT_SECONDS" off_screen "$1" || fail "the screen still shows: $1"; }

types() { mux send-keys -t board -l -- "$1"; }
presses() { mux send-keys -t board "$1"; }

# api METHOD PATH [JSON]: sets `status` and `body`. Status 000 means no answer.
api() {
    local args=(-q -s --noproxy '*' --max-time 5 -o "$tmp/body" -w '%{http_code}' -X "$1")
    [ $# -lt 3 ] || args+=(-H 'Content-Type: application/json' -d "$3")
    : >"$tmp/body"
    status=$(curl "${args[@]}" "http://127.0.0.1:$port$2") || true
    body=$(cat "$tmp/body")
}
answers() { [ "$status" = "$1" ] || fail "expected status $1"; }
contains() { case $body in *"$1"*) ;; *) fail "the answer lacks: $1" ;; esac; }
api_works() { api GET /board && [ "$status" = 200 ]; }

port_is_open() { (exec 3<>"/dev/tcp/127.0.0.1/$port") 2>/dev/null; }
port_is_free() { ! port_is_open; }

# The modes a full-screen program changes, and the line settings.
terminal_state() {
    mux display-message -p -t board \
        '#{alternate_on} #{cursor_flag} #{keypad_flag} #{keypad_cursor_flag} #{mouse_any_flag} #{bracket_paste_flag}'
    stty -g <"$(mux display-message -p -t board '#{pane_tty}')"
}

# start ARGUMENTS: runs the tracker in the terminal.
start() {
    rm -f "$tmp/pid" "$tmp/exit"
    types "$*"
    presses Enter
}

ended() { [ -s "$tmp/exit" ]; }

# quits_cleanly: after a quitting key, checks the exit code, the port and the terminal.
quits_cleanly() {
    until_ok "$WAIT_SECONDS" ended || fail "the tracker didn't end"
    [ "$(cat "$tmp/exit")" = 0 ] || fail "the exit code was $(cat "$tmp/exit")"
    port_is_free || fail "port $port is still open"
    sees "ready>"
    local now
    now=$(terminal_state)
    [ "$now" = "$plain_terminal" ] || fail "the terminal changed from [$plain_terminal] to [$now]"
}

lost_shows() { case $(mux capture-pane -pJ -t lost 2>/dev/null) in *"$1"*) ;; *) return 1 ;; esac; }

editor_is_open() { [ -s "$tmp/editor-file" ]; }
opens_editor() {
    until_ok "$WAIT_SECONDS" editor_is_open || fail "the editor never opened"
    edited_file=$(cat "$tmp/editor-file")
}
# finish_editor TEXT: lets the waiting editor save this text and close.
finish_editor() {
    rm "$tmp/editor-file"
    printf '%s' "$1" >"$tmp/editor-text.new"
    mv "$tmp/editor-text.new" "$tmp/editor-text"
}

for tool in tmux curl; do
    command -v "$tool" >/dev/null || die "this test needs $tool; install it and try again"
done

trap cleanup EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM
tmp=$(mktemp -d "${TMPDIR:-/tmp}/tracker-e2e.XXXXXX")
mux_name="tracker-e2e-$$"

if [ $# -gt 0 ]; then
    [ -x "$1" ] || die "$1 is not a program"
    tracker=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
else
    command -v blood >/dev/null || die "this test needs blood to build the program, or the path of a built one"
    echo "- building the program"
    tracker=$tmp/tracker
    (cd "$(dirname "$0")/.." && blood build task_tracker.main -o "$tracker")
fi

# From here on nothing can reach the user's files, tmux server or settings.
mkdir "$tmp/home"
export HOME=$tmp/home TMPDIR=$tmp TMUX_TMPDIR=$tmp LC_ALL=C.UTF-8
export VISUAL="'$tmp/editor' --wait"
unset XDG_DATA_HOME TMUX TMUX_PANE
db=tasks.db # in $tmp, where everything below runs
cd "$tmp"

port=""
for _ in 1 2 3 4 5 6 7 8 9 10; do
    port=$((20000 + RANDOM % 10000))
    if port_is_free; then break; fi
    port=""
done
[ -n "$port" ] || die "found no free port"

# Says which file it got, waits for the text to save, and saves it.
cat >"$tmp/editor" <<EOF
#!/bin/sh
[ "\$1" = --wait ] || exit 9
[ ! -e "$tmp/editor-quick" ] || exit 0
rm -f "$tmp/editor-text"
cp "\$2" "$tmp/editor-start"
echo "\$2" >"$tmp/editor-file"
tries=0
until [ -e "$tmp/editor-text" ]; do
    tries=\$((tries + 1))
    [ \$tries -lt 1200 ] || exit 8
    sleep 0.05
done
cp "$tmp/editor-text" "\$2"
EOF
# Runs the tracker with each line it reads. A shell's own prompt would change the terminal modes
# this test compares. The trap keeps it alive when Ctrl-C reaches everything in the terminal.
cat >"$tmp/shell" <<EOF
trap : INT
while :; do
    printf 'ready> '
    # Ctrl-C interrupts this too.
    read -r arguments || continue
    clear
    sh -c 'echo \$\$ >pid; exec "\$@"' sh "$tracker" \$arguments
    echo \$? >exit.new
    mv exit.new exit
done
EOF
chmod +x "$tmp/editor"

mux new-session -d -s board -x 100 -y 30 -c "$tmp" "exec sh ./shell"
sees "ready>"
plain_terminal=$(terminal_state)

step "tracker opens the board and the API"
start --port "$port" --db "$db"
sees "Todo (0)"
sees "API :$port"
api GET /tasks
answers 200

step "the API answers while the editor is open, and Ctrl-C there doesn't end the tracker"
types o
opens_editor
api GET /tasks
answers 200
[ "$body" = "[]" ] || fail "expected no tasks yet"
presses C-c
finish_editor $'Write the report\n\nWith **numbers**.\n'

step "a task written in the editor is on the board and in the API"
sees "┃ Write the report"
sees "Todo (1)"
api GET /tasks
contains '"summary":"Write the report"'
contains '"description":"With **numbers**.\n"'
contains '"column":"todo"'
[ ! -e "$edited_file" ] || fail "the edited file is still there: $edited_file"
task=$(printf '%s' "$body" | sed 's/.*"id":\([0-9]*\).*/\1/')

step "an editor that returns at once is pointed out"
echo "" >"$tmp/editor-quick"
types e
sees "Nothing changed. If your editor opens its own window"
rm "$tmp/editor-quick"

step "in the task view, a message about an edit shows until the next one is saved"
presses Enter
sees "j/k scroll"
echo "" >"$tmp/editor-quick"
types e
sees "Nothing changed. If your editor opens its own window"
sees "With numbers."
rm "$tmp/editor-quick"
types e
opens_editor
finish_editor $'Write the report\n\nWith **more** numbers.\n'
sees "With more numbers."
sees "j/k scroll"
types q
sees "┃ Write the report"
off_screen "Nothing changed." || fail "the board repeats an old message"

step "a task added through the API is on the board within 3 seconds"
api POST /tasks '{"summary":"Call the bank","description":""}'
answers 201
sees "Call the bank" 3

step "H and L move a task along the allowed moves only"
types L
sees "Doing (1)"
api GET "/tasks/$task"
contains '"column":"doing"'
types H
sees "Doing (0)"
types H
sees "Todo has no move to the left"
api GET "/tasks/$task"
contains '"column":"todo"'

step "the API refuses the same move and allows an allowed one"
api POST "/tasks/$task/move" '{"column":"done"}'
answers 409
contains "Todo can't move to Done"
contains '"code":"move_refused"'
api POST "/tasks/$task/move" '{"column":"doing"}'
answers 200
sees "Doing (1)"

step "a due date is set, moved and removed on the board and in the task view"
types ":set due_date +1d"
presses Enter
sees "Due tomorrow"
api GET "/tasks/$task"
contains "\"due_date\":\"$(date -d tomorrow +%F)\""
types -
sees "Due today"
presses Enter
sees "Due $(date +%F) (today)"
types ":set due_date 2031-01-31"
presses Enter
sees "Due 2031-01-31 (in "
types ":set due_date +1m"
presses Enter
sees "Due 2031-02-28 (in "
types q
sees "28 Feb 2031"
types ":remove due_date"
presses Enter
sees "Removed the due date 2031-02-28"
api PUT "/tasks/$task/due_date" '{"due_date":"soon"}'
answers 422
api PUT "/tasks/$task/due_date" "{\"due_date\":\"$(date +%F)\"}"
answers 200
sees "Due today"
types D
sees "Removed the due date"
api GET "/tasks/$task"
contains '"due_date":null'

step "Tab completes a command and ? shows the keys"
types ":s"
sees ":set due_date   set or move the due date"
presses Tab
sees "+1w"
presses Tab
presses Tab
presses BTab
sees "> +1d"
presses Enter
sees "Due tomorrow"
types ":r"
presses Tab
presses Enter
sees "Removed the due date"
types "?"
sees "Keys on the board"
types "?"
sees_no_more "Keys on the board"

step "setup adds a column with a pasted name"
types ":board"
presses Enter
sees "Board setup"
types o
sees "New column:"
# Typed instead of pasted, the line break would accept the name after "In".
mux set-buffer $'In\nreview'
mux paste-buffer -p -t board
sees "New column: In review"
# A paste holding bytes that aren't UTF-8.
mux send-keys -t board -H 1b 5b 32 30 30 7e 21 ff c3 1b 5b 32 30 31 7e
sees "New column: In review!"
presses BSpace
presses BSpace
presses BSpace
sees_no_more "review!"
presses Enter
sees "2 In review"
types s
sees "In review (0)"
api GET /board
contains '"name":"In review"'

step "text that can't be saved is kept, and its file is named after quitting"
types e
opens_editor
api GET "/tasks/$task"
version=$(printf '%s' "$body" | sed 's/.*"version":\([0-9]*\).*/\1/')
api PUT "/tasks/$task" "{\"version\":$version,\"summary\":\"Changed elsewhere\",\"description\":\"\"}"
answers 200
finish_editor $'My own words\n'
sees "Not saved"
api GET "/tasks/$task"
contains '"summary":"Changed elsewhere"'
first_kept=$edited_file
types o
opens_editor
finish_editor $'\nNo summary\n'
sees "The first line must be the summary"
second_kept=$edited_file
types o
opens_editor
finish_editor $'Unrelated\n'
sees "┃ Unrelated"

step "q ends the tracker, frees the port and restores the terminal"
types q
quits_cleanly
sees "tracker: text you didn't save is in $first_kept"
sees "tracker: text you didn't save is in $second_kept"
[ "$(cat "$first_kept")" = "My own words" ] || fail "the kept file lost its text"

step "tracker serve serves the same tasks"
"$tracker" serve --port "$port" --db "$db" 2>"$tmp/serve.log" &
serve_pid=$!
until_ok "$WAIT_SECONDS" api_works || fail "the API never answered"
api GET /tasks
contains "Call the bank"

step "with the port taken, the board opens without the API and serve refuses"
start --port "$port" --db "$db"
sees "API off: port $port in use"
sees "Call the bank"
code=0
"$tracker" serve --port "$port" --db "$db" 2>"$tmp/second.log" || code=$?
[ "$code" = 1 ] || fail "a second serve gave exit code $code"
grep -qF "port $port in use" "$tmp/second.log" || fail "a second serve said: $(cat "$tmp/second.log")"

step "SIGTERM ends tracker serve with exit code 0 and frees the port"
kill -TERM "$serve_pid"
code=0
wait "$serve_pid" || code=$?
serve_pid=""
[ "$code" = 0 ] || fail "the exit code was $code"
port_is_free || fail "port $port is still open"
types q
quits_cleanly

step "Ctrl-C ends the tracker, frees the port and restores the terminal"
start --port "$port" --db "$db"
sees "API :$port"
api GET /board
answers 200
presses C-c
quits_cleanly

step "Ctrl-C asks before it drops unsaved changes to the board"
start --port "$port" --db "$db"
sees "API :$port"
types ":board"
presses Enter
sees "Board setup"
types J
sees "* unsaved"
presses C-c
sees "Discard changes? y/n"
presses C-c
quits_cleanly

step "pressing Ctrl-C again and again while text is refused doesn't hide its file"
start --port "$port" --db "$db"
sees "API :$port"
types o
opens_editor
finish_editor $'\nNo summary\n'
for _ in {1..2000}; do
    if ended; then break; fi
    presses C-c
done
quits_cleanly
sees "tracker: text you didn't save is in $edited_file"

step "a kept file is named when the terminal is gone"
mux new-session -d -s lost -c "$tmp" \
    "trap '' HUP; '$tracker' board --db '$db' 2>lost.log; echo \$? >lost.exit.new; mv lost.exit.new lost.exit"
until_ok "$WAIT_SECONDS" lost_shows "API off" || fail "the second board never opened"
mux send-keys -t lost o
opens_editor
mux kill-session -t lost
finish_editor $'\nNo summary\n'
until_ok "$WAIT_SECONDS" [ -s lost.exit ] || fail "the tracker didn't end"
[ "$(cat lost.exit)" = 1 ] || fail "the exit code was $(cat lost.exit)"
grep -qF "tracker: text you didn't save is in $edited_file" lost.log || fail "the tracker said: $(cat lost.log)"

echo "ok"
