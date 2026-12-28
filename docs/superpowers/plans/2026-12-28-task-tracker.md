# Task Tracker Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** One `tracker` command that opens a vim-style terminal task board and serves the same tasks over a local HTTP API.

**Architecture:** Pure rules in `pkg/core`; the `TrackerApi` service and its HTTP side in `pkg/api`; a SQLite layer in `pkg/store`; the terminal UI in `pkg/board`. Only `main.blood` knows both the board and the server.

**Tech Stack:** Blood 0.0.25 with its `http`, `bsqlite`, `tui`, `terminal` and `md` packages.

**Spec:** `docs/superpowers/specs/2026-12-28-task-tracker-design.md`

**Parallel waves:** Task 1 alone, then Tasks 2-7 at the same time in separate worktrees, then Task 8, then Task 9. The controller merges between waves.

## Global Constraints

- Blood 0.0.25. Read `blood guide`, `blood guide language`, `effects`, `ownership`, `testing` and `traps` first. Blood is not Rust: check a name with `blood show` before using it.
- Package sources: `git --git-dir=<the .git dir in ~/.cache/blood/v1/pkgs/git> show 427981f4d5a53da52eaa1f70b75170bd23c2de46:pkg/tui/README.md` (same for `http`, `bsqlite`, `md`, `terminal`).
- TDD: write the failing test, see it fail for the right reason, then implement. Record both in the report.
- Tests live only in `pkg/<name>/tests/*_tests.blood` (root package: `tests/`), never beside or inside application code.
- Edit only the files your task lists. After Task 1, only the controller changes manifests, `package.lock` or `pkg/core`; if you need such a change, report it.
- Memory is limited. Run every `blood check`, `test`, `build` and `run` as `flock /tmp/task-tracker-blood.lock blood ...`, and test only your package while iterating.
- A runtime trap ends the whole program. Input from people, files, HTTP or the database must give a typed failure, never a trap.
- Task and column text is untrusted: draw it with `text_untrusted` or after `terminal.sanitize`.
- Nothing in `pkg/` writes to stdout or stderr.
- Run `blood lint` on your package before committing. No comments that restate code.
- Out of scope: multiple projects, comments, attachments, images, logins, mouse support, a remote client.

## Review Focus

1. Summary or column name with wide characters, emoji or escape codes: stays in its column and can't control the terminal (Tasks 4, 5).
2. Terminal too small for the columns, or resized: the selected column stays visible and nothing traps (Task 4).
3. Task or board changed or deleted elsewhere while an editor, prompt or setup screen is open: refused with a message, text kept (Tasks 2, 5, 8).
4. Editor file with CRLF line endings, invalid UTF-8 or only blank lines: read correctly, or refused with the file kept (Tasks 1, 7).
5. Board and API writing at the same moment: both succeed or one reports `Unavailable`; no lost or partial write (Task 2).

---

### Task 1: Contract and core rules

**Files:**
- Create: `pkg/core/{package.blood,types.blood,rules.blood,task_file.blood}`, `pkg/core/tests/{rules_tests.blood,task_file_tests.blood}`
- Create: `pkg/store/package.blood`, `pkg/board/package.blood`, each with one small source file if Blood needs it to load
- Replace: `pkg/api/lib.blood` with `pkg/api/service.blood`; remove the old column routes and `Memory` layer
- Modify: `package.blood`, `workspace.blood`, `package.lock`, `pkg/api/package.blood`, `main.blood` (a `main` that compiles and returns 0)

**Interfaces produced** (all `pub`; if one can't compile as written, make the smallest change and report it; the committed code is then the contract):

```blood
namespace core
// all derive std.Json, Eq, Show
struct Column { id: str, name: str, next: Vec<str> }
struct Board { version: u64, columns: Vec<Column> }
struct BoardEdit { version: u64, columns: Vec<Column> }
struct Task { id: u64, summary: str, description: str, column: str, version: u64, created_at: str, updated_at: str }
struct TaskDraft { summary: str, description: str }
struct TaskEdit { version: u64, summary: str, description: str }
struct MoveTo { column: str }
struct Invalid { reason: str }
struct MoveRefused { reason: str }

fn default_board() -> Board
fn validate_columns(columns: Vec<Column>) fails { Invalid }
fn validate_summary(summary: str) fails { Invalid }
fn allowed_moves(board: Board, from: str) -> Vec<str>
fn check_move(board: Board, from: str, to: str) fails { MoveRefused }
fn format_task_file(draft: TaskDraft) -> str
fn parse_task_file(text: str) -> Option<TaskDraft> fails { Invalid }

namespace api
enum Error { NotFound, MoveRefused { reason: str }, Conflict, ColumnInUse { name: str }, Invalid { reason: str }, Unavailable { reason: str } }

@derive(http.Api)
service TrackerApi {              // every operation fails { Error }
    list_tasks() -> Vec<core.Task>                          // GET /tasks
    get_task(id: u64) -> core.Task                          // GET /tasks/{id}
    create_task(draft: core.TaskDraft) -> core.Task         // POST /tasks, 201
    edit_task(id: u64, edit: core.TaskEdit) -> core.Task    // PUT /tasks/{id}
    move_task(id: u64, target: core.MoveTo) -> core.Task    // POST /tasks/{id}/move
    delete_task(id: u64)                                    // DELETE /tasks/{id}
    get_board() -> core.Board                               // GET /board
    replace_board(edit: core.BoardEdit) -> core.Board       // PUT /board
}
```

`api.Error` implements `http.Status`: `NotFound` 404; `MoveRefused`, `Conflict`, `ColumnInUse` 409; `Invalid` 422; `Unavailable` 503.

**Manifests:** `store` depends on `core`, `api`, `bsqlite`. `board` depends on `core`, `api`, `tui`, `md`, and in tests on `store`. The root depends on all four and has `ffi: Ffi {}`. Grants: keep the http ones and add `Grant { via: ["tui", "terminal"], caps: [.Env], allow_ffi: true }`. The working example is `/tmp/tracker-trial.DV2X/package.blood`; its `main.blood` shows a board, server and editor in one process.

- [ ] **Step 1: Write failing tests** with these cases:
  - Default board: `todo -> [doing]`, `doing -> [done, todo]`, `done -> [doing]`; names `Todo`, `Doing`, `Done`; version 1; passes `validate_columns`.
  - `check_move`: todo to doing passes; todo to done, a move to the same column, and unknown ids are refused with a reason that uses column names where known.
  - `validate_columns` refuses: no columns, duplicate id, empty id, blank name, name containing a line break, unknown `next`, `next` naming itself, duplicate `next`.
  - `validate_summary` refuses blank text and line breaks.
  - `parse_task_file("Fix login\n\nSteps:\n- one\n")` gives summary `Fix login`, description `Steps:\n- one\n`. Also: no blank line after the summary, CRLF input, summary only. Blank-only text gives `.None`; a blank first line followed by text fails `Invalid`.
  - `parse_task_file(format_task_file(d)) == d` for an empty description, a description starting with a blank line, and Unicode text.
- [ ] **Step 2:** Run `blood test pkg/core`; the new tests fail.
- [ ] **Step 3:** Implement the rules and the service declaration.
- [ ] **Step 4:** `blood check` and `blood test` pass for the workspace.
- [ ] **Step 5:** Commit `Add core rules and API contract`.

### Task 2: SQLite store

**Files:** `pkg/store/{schema,store}.blood`, `pkg/store/tests/{store,concurrency}_tests.blood`

**Interfaces:** Consumes `core.*`, `api.TrackerApi`, `api.Error`. Produces `layer store.Sqlite(path: str): api.TrackerApi`, which can serve calls from the board and server tasks at once, and `fn store.prepare(path: str) fails { api.Error }`, which creates the folder and schema and is safe to repeat.

- [ ] **Step 1: Write failing tests** against real files in a `TempDir`:
  - A first run gives `core.default_board()`; a created task has id 1, version 1, the first column, and equal created and updated times.
  - Tasks and board survive closing and reopening. Text with quotes, newlines and emoji is unchanged.
  - Tasks list in id order. Ids of deleted tasks are not reused.
  - Edit raises the version and `updated_at`; an old version gives `Conflict` and changes nothing.
  - A move follows `core.check_move` and gives `MoveRefused` otherwise. Missing ids give `NotFound` for get, edit, move and delete.
  - `replace_board`: rename and reorder keep tasks; removing a column with tasks gives `ColumnInUse` with its name; old version gives `Conflict`; an invalid board gives `Invalid`; every refusal leaves the board unchanged.
  - Two layers on one file, 50 creates each from parallel tasks: 100 tasks with unique ids, and `PRAGMA integrity_check` is `ok`.
  - A folder that can't be created, and a file that isn't a database, give `Unavailable`.
- [ ] **Step 2:** Run them; they fail.
- [ ] **Step 3:** Implement: WAL mode, bound parameters only, check and write in one write transaction, `std.sys.Clock` wall time in UTC ISO 8601. Retry a locked database for up to 2 seconds, then `Unavailable`.
- [ ] **Step 4:** `blood test pkg/store` passes, repeated 5 times for the concurrency test.
- [ ] **Step 5:** Commit `Add SQLite task store`.

### Task 3: HTTP API

**Files:** `pkg/api/{server,local_only}.blood`, `pkg/api/tests/{routes_tests,local_only_tests,fake}.blood` (`fake.blood` is an in-memory `TrackerApi` for tests only)

**Interfaces:** Consumes the Task 1 service. Produces `fn api.serve(listener: std.os.Fd)`, which runs until its task scope is cancelled; `fn api.serve_on_signals(listener: std.os.Fd)`, which stops cleanly on Ctrl-C or SIGTERM; and a layer `api.LocalOnly` that wraps `http.App`. The caller binds the listener with `http.listen(port)`.

- [ ] **Step 1: Write failing tests** with `http.Call.Loopback`:
  - Every route's success status and JSON, through both the generated client and raw requests.
  - Every `api.Error` maps to its status. The body is JSON `{"error": "<reason>"}` and contains no file paths.
  - Broken JSON, missing fields, a non-numeric or overflowing id, and an unknown route give a 4xx, never a trap.
  - `LocalOnly`: `Host` of `localhost`, `127.0.0.1` or `[::1]`, with any port, passes. Another or missing `Host` gives 403. An `Origin` whose host isn't one of those gives 403; no `Origin` passes.
- [ ] **Step 2:** Run them; they fail.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** `blood test pkg/api` passes, plus one real-socket test: bind port 0, serve in a scope, request `/board`, cancel, and the port can be bound again.
- [ ] **Step 5:** Commit `Add local HTTP API`.

### Task 4: Board and task screens

**Files:** `pkg/board/{board_screen,task_screen}.blood`, `pkg/board/tests/{board_screen,task_screen}_tests.blood`

**Interfaces:** Consumes `core.*`. Pure state, no service calls. Produces:

```blood
namespace board
enum BoardAction { None, Redraw, Quit, Reload, OpenTask { id: u64 }, CreateTask, EditTask { id: u64 }, MoveTask { id: u64, column: str }, DeleteTask { id: u64 }, OpenSetup }
fn BoardScreen.new(board: core.Board, tasks: Vec<core.Task>) -> BoardScreen
fn BoardScreen.refresh(mut s: BoardScreen, board: core.Board, tasks: Vec<core.Task>)
fn BoardScreen.select_task(mut s: BoardScreen, id: u64)
fn BoardScreen.set_message(mut s: BoardScreen, text: str)      // shown until the next key
fn BoardScreen.on_key(mut s: BoardScreen, ev: terminal.Event) -> BoardAction
fn draw_board<Msg>(s: BoardScreen, status: str, width: u16, height: u16, mut v: tui.View<Msg>)

enum TaskAction { None, Redraw, Back, Edit { id: u64 } }
fn TaskScreen.new(task: core.Task) -> TaskScreen
fn TaskScreen.on_key(mut s: TaskScreen, ev: terminal.Event) -> TaskAction
fn draw_task<Msg>(mut s: TaskScreen, width: u16, height: u16, mut v: tui.View<Msg>, body: |mut tui.View<Msg>| -> ())
```

`body` draws the rendered markdown, so this task doesn't depend on Task 6.

- [ ] **Step 1: Write failing tests** with `tui.TestApp` at 80x24:
  - The spec's board layout: names with counts, tasks in order, selection marker, `status` and key hints on the last line.
  - `h j k l gg G` including edges, empty columns and an empty board. A lone `g` or `d` followed by another key does nothing.
  - `H` and `L`: no allowed target on that side shows a message; one target gives `MoveTask`; several open a picker (`j k Enter Esc`). Targets are only those in `next`, split by whether they are left or right of the current column.
  - `dd` asks `Delete "<summary>"? y/n`; only `y` gives `DeleteTask`. `:board` + Enter gives `OpenSetup`; `:q` quits; an unknown command shows a message; Esc cancels.
  - `refresh` keeps the selected id after a move or reorder; if it was deleted, the nearest task in that column is selected. An open prompt for a task that has gone closes with a message.
  - At 20x6 and 1x1, with 12 columns and 200 tasks: the selection stays visible and nothing traps. Wide characters, emoji and `\u{1b}[2J` in a summary keep the layout intact.
  - Task screen: `j k gg G` scroll within bounds, `e` edits, `q` and Esc go back.
- [ ] **Step 2:** Run them; they fail. - [ ] **Step 3:** Implement. - [ ] **Step 4:** They pass.
- [ ] **Step 5:** Commit `Add board and task screens`.

### Task 5: Board setup screen

**Files:** `pkg/board/{setup_draft,setup_screen}.blood`, `pkg/board/tests/{setup_draft,setup_screen}_tests.blood`

**Interfaces:** Consumes `core.*`. Pure state. Produces:

```blood
namespace board
enum SetupAction { None, Redraw, Leave, Save { edit: core.BoardEdit } }
fn SetupScreen.new(board: core.Board, tasks: Vec<core.Task>) -> SetupScreen
fn SetupScreen.set_message(mut s: SetupScreen, text: str)
fn SetupScreen.on_key(mut s: SetupScreen, ev: terminal.Event) -> SetupAction
fn draw_setup<Msg>(s: SetupScreen, width: u16, height: u16, mut v: tui.View<Msg>)
```

- [ ] **Step 1: Write failing tests**:
  - Draft: add, rename, reorder, toggle, remove. New ids are lowercase words joined by `-`, with `-2`, `-3` added when taken, and `column` when the name has no letters or digits. Rename keeps the id. Removing a column removes moves to it. Every edit sequence tested gives columns that pass `core.validate_columns`.
  - Removing a column with tasks shows `"Doing" has 2 tasks. Move or delete them first.`; removing the last column is refused.
  - Screen: matches the spec's sketch at 80x24; `j k Tab Space o r J K dd s q` work as specified; the name field accepts Unicode and handles Enter, Esc, Backspace and a blank name; letters typed there don't trigger commands.
  - `* unsaved` appears only when the draft differs from the original. `q` with changes asks `Discard changes? y/n`. `s` without changes does nothing. After `Save`, the draft stays, so a refused save loses nothing.
  - Hints: `tasks can't enter` (ignoring the first column, where new tasks start) and `tasks can't leave`.
  - 20x6, 1x1, 12 columns, wide and unsafe names: no trap, selection visible.
- [ ] **Step 2:** Run them; they fail. - [ ] **Step 3:** Implement. - [ ] **Step 4:** They pass.
- [ ] **Step 5:** Commit `Add board setup screen`.

### Task 6: Markdown view

**Files:** `pkg/board/markdown.blood`, `pkg/board/tests/markdown_tests.blood`

**Interfaces:** Produces `fn board.draw_markdown<Msg>(source: str, width: u16, mut v: tui.View<Msg>)`. Draw from `md.EventStream` or `md.parse_events` (GFM), not from `md.to_ansi`.

- [ ] **Step 1: Write failing tests** with `tui.TestApp`, checking text and attributes: headings bold without `#`; bold, italic, strike and inline code; nested bullet, numbered and task lists; quotes; fenced code keeping its spaces; links as `text (url)`; tables as readable rows; rules; wrapping at `width` with wide characters; empty input; unfinished markup; an escape sequence in text and in code is not passed through; widths 1 and 0 don't trap.
- [ ] **Step 2:** Run them; they fail. - [ ] **Step 3:** Implement. - [ ] **Step 4:** They pass.
- [ ] **Step 5:** Commit `Add markdown view`.

### Task 7: Editor

**Files:** `pkg/board/editor.blood`, `pkg/board/tests/editor_tests.blood`

**Interfaces:** Consumes `core.format_task_file`, `core.parse_task_file`. Produces:

```blood
namespace board
enum EditOutcome { Unchanged, Edited { draft: core.TaskDraft, path: str }, Failed { reason: str, path: str } }
fn editor_command(visual: Option<str>, editor: Option<str>) -> Vec<str>
fn edit_in_editor(initial: core.TaskDraft) -> EditOutcome    // needs Env, Fs, Process and Signals as required
fn discard_edit(path: str)                                   // delete the file once saved
```

- [ ] **Step 1: Write failing tests**, using small shell scripts as the editor:
  - `editor_command`: `$VISUAL`, then `$EDITOR`, then `vi`; blank counts as unset; `code --wait` and quoted arguments split correctly.
  - An edit gives `Edited`. An unchanged, emptied or blank-only file gives `Unchanged` and removes the file. The path is one argument, even with spaces.
  - A missing program, non-zero exit or death by signal gives `Failed`. The file is kept if its text changed, else removed and `path` is empty.
  - Invalid UTF-8 or a blank first line followed by text gives `Failed` with the file kept.
  - The file ends in `.md` and only its owner can read it.
  - SIGINT sent to the process group while the editor runs doesn't end the caller, and normal SIGINT handling returns afterwards.
- [ ] **Step 2:** Run them; they fail. - [ ] **Step 3:** Implement with `std.sys.run_raw_inherit`. - [ ] **Step 4:** They pass.
- [ ] **Step 5:** Commit `Add editor support`.

### Task 8: Connect everything

**Files:** `pkg/board/app.blood`, `pkg/board/tests/app_tests.blood`, `main.blood`, `args.blood`, `tests/args_tests.blood`

**Interfaces:** Consumes everything above. Produces `fn board.run(api_status: str) -> u8 needs { api.TrackerApi, ... }`, and a testable `App` that handles each screen's actions without a terminal.

- [ ] **Step 1: Write failing tests** with `store.Sqlite` in a `TempDir`:
  - Create, edit, move, delete and board save reach the store and update the screen. A new task is selected.
  - Each `api.Error` shows a readable message. A refused save after editing shows the reason and the kept file's path. A refused board save keeps the setup draft open.
  - Another connection's change appears after a reload message without losing the selection, an open prompt or a setup draft.
  - Arguments: no command, `board`, `serve`, `--port`, `--db`, `--help`; port 0, 65536 or text, and unknown words, give usage on stderr and exit code 2. The default database path follows the spec, with `XDG_DATA_HOME` set, unset and relative (ignored).
- [ ] **Step 2:** Run them; they fail.
- [ ] **Step 3:** Implement. Bind the port before drawing. If it is taken, `tracker` opens with `API off: port 8080 in use` and `serve` exits 1. Reload once a second through the inbox and `WakeChannel`, not inside `draw`. Use a new `tui.Runtime` after each editor run. Quitting cancels the server and reload tasks.
- [ ] **Step 4:** Workspace `blood check` and `blood test` pass, and `blood build task_tracker.main -o ./task_tracker` succeeds.
- [ ] **Step 5:** Commit `Connect board, API and store`.

### Task 9: Whole-program test and README

**Files:** `tests/e2e.sh`, `README.md`, plus fixes for anything it finds

- [ ] **Step 1:** Write `tests/e2e.sh`: a private tmux server, a temporary database, a free port and a scripted `$VISUAL`; exits non-zero on the first failure and always cleans up. It covers: create through the editor; the task visible through the API; an API change visible on the board within 3 seconds; an allowed and a refused move; setup adding a column; the API answering while the editor is open; a taken port; `serve` with SIGTERM; `q` and Ctrl-C giving exit code 0, a freed port and a restored terminal.
- [ ] **Step 2:** Run it 3 times; fix failures with a failing unit test first where possible.
- [ ] **Step 3:** Update the README: purpose, build, commands, keys, API routes, data location, running tests, and that an API crash closes a combined board.
- [ ] **Step 4:** `blood check`, `blood lint`, `blood test` and `tests/e2e.sh` all pass.
- [ ] **Step 5:** Commit `Add end-to-end test and README`.
