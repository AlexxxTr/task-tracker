# Task tracker design

Status: approved on 2026-12-28, including the column-list setup screen in place of a TOML file.
Items marked **(call)** are the author's choices, open to correction.

## Intent

A fast, keyboard-driven task board in the terminal, with an API over the same data so that a
browser version can follow. One person, one project, one computer.

**Goals:** vim keys; custom columns; a custom flow between them; summary and description rendered
as markdown; create and edit both in one editor buffer; one command starts everything.

**Non-goals:** multiple projects, comments, attachments, images, logins, remote access.

**It has failed if:** the board can't open because of an API problem, written text is lost, or the
board and API disagree about what is allowed.

## Approaches

How the data is reached:

- **A. One program with a shared core (picked).** Board and API use the same service and SQLite file.
- B. The board always goes through HTTP. One route to the data, but the board depends on the server.
- C. A JSON file. Simpler, but the board and API could overwrite each other.

How one command starts both:

- **One process, server in a background task (picked).** Nothing is left running after quitting.
- `tracker` launches `tracker serve` as a second process. Isolates crashes, but adds start-up
  waiting, cleanup and orphaned servers.
- A permanent background service. The API outlives the board, but needs installing and managing.

## Commands

| Command | Runs |
|---|---|
| `tracker` | board + API |
| `tracker board` | board only |
| `tracker serve` | API only, until Ctrl-C |

Options **(call)**: `--port` (default 8080) and `--db` (default
`$XDG_DATA_HOME/tracker/tracker.db`, else `~/.local/share/tracker/tracker.db`).

- The port is bound before the board draws. If it is taken, `tracker` still opens the board and its
  status line says `API off: port 8080 in use`. `tracker serve` exits with an error instead.
- Quitting the board stops the server. The server keeps running while the editor is open.
- With the board open, nothing may write to stdout or stderr, since that would corrupt the screen.

## Structure

```
main.blood    arguments, chooses which parts run
pkg/board     screens, keys, markdown, editor
pkg/api       TrackerApi service, HTTP routes, local-only guard
pkg/store     SQLite layer for TrackerApi
pkg/core      tasks, columns, flow rules, task-file format (no I/O)
pkg/*/tests/  all tests
```

`main.blood` is the only place that knows both the board and the server. The board needs only the
`TrackerApi` service and never imports the store or HTTP server.

**Splitting later:** add a `TrackerApi` layer that wraps the generated HTTP client, and a
`tracker board --url ...` option that selects it. Service errors therefore include `Unavailable`
from the start, and the board must show it, although the local store rarely causes it.

## Rules

- A column has a text `id`, a `name`, and `next`: the column ids a task may move to. File order is
  board order. Moving back must be listed too.
- A move not in `next` is refused by the service, so the board and API behave the same.
- A board needs at least one column, unique ids, and `next` entries that exist and aren't itself.
- A column that still has tasks can't be removed.
- New tasks start in the first column **(call)**.
- First run creates Todo -> Doing, Doing -> Done or Todo, Done -> Doing **(call)**.
- A task has a numeric id, summary, description, column, version, created/updated times, and maybe a
  due date. The summary is one non-empty line.
- An edit sends the version it started from. If the task changed meanwhile, it is refused
  as a conflict rather than overwriting **(call)**.

## Board

```
 Todo (3)              │ Doing (1)             │ Done (1)
───────────────────────┼───────────────────────┼───────────────────────
 ┏━━━━━━━━━━━━━━━━━━━┓ │ ╭───────────────────╮ │ ╭───────────────────╮
 ┃ Fix login bug     ┃ │ │ Write docs        │ │ │ Set up repo       │
 ┃ Users get logged  ┃ │ │ Cover the keys    │ │ ╰───────────────────╯
 ┃ out after an hou… ┃ │ │ and the API       │ │
 ┗━━━━━━━━━━━━━━━━━━━┛ │ ╰───────────────────╯ │
 ╭───────────────────╮ │                       │
 │ Add search        │ │                       │
 │ Find tasks by     │ │                       │
 │ title and text    │ │                       │
 ╰───────────────────╯ │                       │
 ↓ 1 more              │                       │
 API :8080                               h/l j/k H/L o e Enter  ? help
```

- A card has the summary and at most two lines of the description without its markdown markup, cut
  with `…`. Only the first 1000 bytes of a description are read for it, so markup that
  closes later, such as a link defined at the end, shows as written.
- The selected card has a thick, bright outline, so it also stands out without colour. Due dates add
  a line and a colour: see 2026-12-28-due-dates-design.md.
- `↑ N more` and `↓ N more` count the tasks that don't fit; the list follows the selection.
- 80 cells show four columns. `←` and `→` beside the names say that there are more.
- Without room for the tallest card (fewer than 10 rows for the board, or 12 cells for a column),
  each task is one line and `>` marks the selected one.

| Key | Action |
|---|---|
| `h` `l` / `j` `k` | choose column / task |
| `gg` `G` | first / last task |
| `H` `L` | move the task to an allowed column on the left / right; asks if there are several |
| `o` `e` | create / edit in the editor |
| `Enter` | task view: rendered summary and description, scrolls with `j` `k` |
| `dd` | delete, after confirmation |
| `+` `-` / `D` | move the due date a day / remove it; also in the task view |
| `:set due_date` / `:remove due_date` | change / remove the due date; also in the task view |
| `:board` | open board setup |
| `?` | all keys and commands of the open screen: see 2026-12-28-command-help-design.md |
| `r` | reload |
| `q` | go back, or quit from the board |

The board also checks once a second for changes made through the API or another window **(call)**.
Selection follows the task's id across reloads. The mouse is not used.

Markdown is drawn from the `md` package's parsed events: headings, lists, code, links, emphasis.
Text from tasks is untrusted, so terminal control sequences are removed.

## Board setup

```
 Board setup                                      * unsaved
 Columns              From "Doing", tasks can move to
   1 Todo             [x] Todo
 > 2 Doing            [ ] Review
   3 Review           [x] Done
   4 Done
 Todo → Doing    Doing → Todo, Done    Review → Done    Done → Doing
 j/k select  Tab switch side  Space toggle  o add  r rename
 J/K reorder  dd remove  s save  q back  ? help
```

- Works on a draft; nothing changes until `s`. Leaving with unsaved changes asks first.
- The right side lists every other column, so a column can't point at itself.
- `o` and `r` open a one-line name field: Enter accepts, Esc cancels, an empty name is refused.
- Ids are generated from the name when a column is added, never shown, and never change. Renaming
  and reordering therefore keep the flow and tasks.
- A column with tasks can't be removed, nor can the last column; the screen says why. Removing a
  column also removes moves to it.
- A new column has no moves ticked. Columns that can't be entered or left get a hint, not an error.
- The board has a version. If it changed meanwhile, saving is refused as a conflict **(call)** and
  the draft stays on screen.

## Editor

- `$VISUAL`, then `$EDITOR`, then `vi`. Values with arguments, such as `code --wait`, work.
- The file's first line is the summary; the rest, after an optional blank line, is the description.
- An empty file, an unchanged file or a failing editor changes nothing.
- If saving is refused, the temporary file is kept and the board shows the reason and its path.
- Ctrl-C while the editor is open must not end the tracker.
- The board closes its terminal session before the editor starts, then opens a new `tui.Runtime`.

## API

JSON on `127.0.0.1` only.

| Route | Action |
|---|---|
| `GET /tasks`, `POST /tasks` | list, create |
| `GET`, `PUT`, `DELETE /tasks/{id}` | read, edit, delete |
| `POST /tasks/{id}/move` | move to a column |
| `PUT`, `DELETE /tasks/{id}/due_date` | set, remove the due date |
| `GET /board`, `PUT /board` | read, replace columns and flow |

`PUT /board` replaces the current `/columns` and `/columns/add` routes. Errors: 404 unknown task,
409 refused move, conflict or column in use, 422 invalid content, 503 storage unavailable.

An error body is `{"error": "<reason>", "code": "<code>"}`. The reason is for people; the code is
stable: `not_found`, `move_refused`, `conflict`, `column_in_use`, `invalid`, `unavailable`, or
`forbidden` for the refusals (403) below. An error that the HTTP package makes itself gets
`not_found` for 404, `unavailable` from 500 up, and `invalid` otherwise.

There is no login, so requests with a non-local `Host` or a foreign `Origin` are refused **(call)**.
Otherwise a web page open in your browser could reach the API.

## Storage

SQLite through `bsqlite`, in WAL mode, with writes in transactions. Several trackers may use the
same file. A locked database is retried briefly, then reported as `Unavailable`.

## Testing

Failing test first for every behaviour. Tests live in `pkg/*/tests/*_tests.blood`.

- Core: plain unit tests.
- Store: temporary folders, reopening, two connections.
- API: `http.Call.Loopback`, no network.
- Board: `tui.TestApp`, no terminal.
- Whole program: a scripted run in tmux covering start, edit, port in use, and quit.

## Trial results (2026-12-28, Blood 0.0.25, Linux, throwaway code)

Board, HTTP server, nvim and SQLite in one process:

- The API answered with the board open, with nvim open, and after returning to the board.
- `q` and Ctrl-C both exited with status 0; after `q` the port was closed and the terminal restored.
- A second copy still opened its board while the port was taken.
- Python's `sqlite3` read the resulting database, and its integrity check passed.

Not tried: board and API writing at the same time, `io_uring` being unavailable, macOS.

## Known limit

In one process, a crash in the API also closes the board. Saved tasks are safe. Running
`tracker board` and `tracker serve` separately avoids this.

## Left to the builder

File layout inside each package, SQL schema, colours, how connections are shared, and the wording
of messages.
