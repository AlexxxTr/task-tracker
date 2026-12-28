# Task Tracker

A task board for the terminal, with keys like vim's. Its main goal is an easy overview of which
tasks are busy, done or still have to be done, and which are due soon.

You choose the columns and which moves between them are allowed. While the board is open, it also
serves the same tasks over a small HTTP API, so that a browser version can follow. There is no
browser version yet.

It is written in the Blood programming language, to explore what the language can do and how it works.

```
 Todo (3)              │ Doing (1)             │ Done (1)
───────────────────────┼───────────────────────┼───────────────────────
 ┏━━━━━━━━━━━━━━━━━━━┓ │ ╭───────────────────╮ │ ╭───────────────────╮
 ┃ Fix login bug     ┃ │ │ Write docs        │ │ │ Set up repo       │
 ┃ Users get logged  ┃ │ │ Cover the keys    │ │ ╰───────────────────╯
 ┃ out after an hou… ┃ │ │ and the API       │ │
 ┃ Due tomorrow      ┃ │ │ Due 15 Jan        │ │
 ┗━━━━━━━━━━━━━━━━━━━┛ │ ╰───────────────────╯ │
 ╭───────────────────╮ │                       │
 │ Add search        │ │                       │
 │ Find tasks by     │ │                       │
 │ title and text    │ │                       │
 ╰───────────────────╯ │                       │
 ╭───────────────────╮ │                       │
 │ Dark mode         │ │                       │
 ╰───────────────────╯ │                       │
 API :8080                               h/l j/k H/L o e Enter  ? help
```

## Build

You need Blood 0.0.25. Only Linux has been tried. In this folder, run:

```sh
blood build
./task_tracker --help
```

`blood build` produces the program `./task_tracker`. The help and the rest of this page call it
`tracker`; to be able to type that, copy it to a folder on your `PATH`, for example:

```sh
mkdir -p ~/.local/bin
cp task_tracker ~/.local/bin/tracker
```

## Run

| Command | What it does |
|---|---|
| `tracker` | opens the board and serves the API while it is open |
| `tracker board` | opens the board only |
| `tracker serve` | serves the API only, until Ctrl-C |

| Option | Meaning |
|---|---|
| `--port PORT` | port of the API, 8080 if you don't give one |
| `--db FILE` | file with the tasks |

If the port is taken, `tracker` still opens the board and says `API off` on the last line;
`tracker serve` stops with an error. The last line also changes to `API off` if the API stops later.

Tasks are stored in one SQLite file: `$XDG_DATA_HOME/tracker/tracker.db`, or
`~/.local/share/tracker/tracker.db` when `XDG_DATA_HOME` isn't set. Several trackers can use the same
file at once, and each board shows the others' changes within a second or two.

`tracker` refuses, without changing it, a file that is a database of another program or that was made
by a newer version of the tracker.

## The board

Each task is a card with its summary, the first two lines of its description and its due date. The
selected card has a thick outline.

- `↑ 2 more` and `↓ 2 more` count the tasks above and below that don't fit.
- `←` and `→` beside the column names mean that there are more columns on that side. A terminal of
  80 characters wide shows four.
- In a small terminal each task is one line instead, with `>` before the selected one and the due
  date on the right if there is room.

## Keys

Press `?` on any screen to see its keys and commands; `?` or `Esc` closes that list again.

On the board:

| Key | Action |
|---|---|
| `h` `l` | previous / next column |
| `j` `k` | next / previous task |
| `gg` `G` | first / last task of the column |
| `H` `L` | move the task to a column on the left / right; asks which one if several are allowed |
| `o` | write a new task in your editor |
| `e` | edit the task in your editor |
| `Enter` | read the task; `j` `k` scroll, `e` edits, `q` goes back, and the due date keys below work |
| `dd` | delete the task, after a question |
| `+` `-` | due one day later / earlier |
| `D` | remove the due date |
| `:` | type a command, such as `:board`; see below |
| `?` | show all keys and commands |
| `r` | reload |
| `q` or Ctrl-C | quit |

### Commands

Press `:` to type a command. The commands that fit what you typed are listed above it. `Tab` and
`Shift+Tab` put the next or previous one on the line, `Enter` runs exactly what is on the line, and
`Esc` cancels.

```
   +1d          15 Jan → 16 Jan
 > +1w          15 Jan → 22 Jan
   +1m          15 Jan → 15 Feb
   2026-12-28   today
 :set due_date +1w█
```

| Command | Action |
|---|---|
| `:board` | change the columns and the moves between them; only on the board |
| `:set due_date 2027-01-15` | set that due date |
| `:set due_date +1d` | move it; `-1d`, `+2w` and `+1m` work too |
| `:remove due_date` | remove the due date |
| `:q` | quit, or go back to the board while reading a task |

### Due dates

The due date commands and the keys `+`, `-` and `D` work on the selected task and while reading one.
`+1d` and the like count from the due date, or from today if there is none. Dates have no time of day,
and today is your computer's date.

Three days before the due date the outline of the card turns orange. It gets redder each day, and is
red on the date itself and after it. The card also says it in words, such as `Due tomorrow` or
`2 days late`. Tasks in the last column count as finished and don't warn, unless it is the only column.

### Writing a task

The editor is `$VISUAL`, else `$EDITOR`, else `vi`. The first line is the summary, and everything
below it is the description, which may use Markdown. Close the editor without changes, or with an
empty file, to change nothing; the tracker then says `Nothing changed.`

An editor that opens its own window may return at once, before you have written anything. The tracker
then sees no change. Such an editor needs an option that makes it wait, for example:

```sh
export VISUAL="code --wait"
```

If your text can't be saved, for example because the task was changed elsewhere meanwhile, it stays
in a temporary file. The board shows where until you save that same text, and `tracker` prints the
path of every such file when you quit. Many systems empty the temporary folder on restart, so copy
the text before then. A file you delete yourself is no longer mentioned.

### Changing the board

A new board has the columns Todo, Doing and Done. `:board` shows the columns on the left, and on the
right where tasks in the selected column can move to.

| Key | Action |
|---|---|
| `j` `k` | select |
| `Tab` | switch between the columns and their moves |
| `Space` | allow or forbid the selected move |
| `o` `r` | add / rename a column |
| `J` `K` | move the column down / up the list |
| `dd` | remove the column; it must have no tasks |
| `s` | save |
| `q` | go back; asks first if something isn't saved |

Nothing changes until you save. Ctrl-C quits; if something isn't saved it asks first, and a second
Ctrl-C quits anyway.

## API

The API speaks JSON on `http://127.0.0.1:8080`.

| Route | Action | Body |
|---|---|---|
| `GET /tasks` | list all tasks | |
| `POST /tasks` | create a task in the first column | `summary`, `description` |
| `GET /tasks/{id}` | read a task | |
| `PUT /tasks/{id}` | edit a task | `version`, `summary`, `description` |
| `DELETE /tasks/{id}` | delete a task | |
| `POST /tasks/{id}/move` | move a task | `column` |
| `PUT /tasks/{id}/due_date` | set the due date | `due_date` |
| `DELETE /tasks/{id}/due_date` | remove the due date | |
| `GET /board` | read the columns and their moves | |
| `PUT /board` | replace the columns and their moves | `version`, `columns` |

A task's `due_date` is a date like `"2027-01-15"`, or `null`.

Every body field is required. `version` is the one you last read; if the task or board has changed
since, the edit is refused. `column` is a column's `id` from `GET /board`, not its name.

With `tracker` or `tracker serve` running, and no tasks yet:

```sh
curl http://127.0.0.1:8080/tasks -d '{"summary": "Fix login", "description": ""}'
curl http://127.0.0.1:8080/tasks/1/move -d '{"column": "doing"}'
curl -X PUT http://127.0.0.1:8080/tasks/1/due_date -d '{"due_date": "2027-01-15"}'
curl -X PUT http://127.0.0.1:8080/tasks/1 -d '{"version": 3, "summary": "Fix the login", "description": "On **phones**"}'
curl http://127.0.0.1:8080/tasks
curl http://127.0.0.1:8080/board
curl -X DELETE http://127.0.0.1:8080/tasks/1
```

A refused request answers `{"error": "<reason>", "code": "<code>"}`. The reason is for people and may
be reworded; the code stays the same.

| Status | Code | Meaning |
|---|---|---|
| 403 | `forbidden` | the request came from another site or was addressed to another computer |
| 404 | `not_found` | no such task or route |
| 409 | `move_refused` | the move isn't allowed |
| 409 | `conflict` | the version is old |
| 409 | `column_in_use` | a removed column still has tasks |
| 422 | `invalid` | the content isn't valid, such as an empty summary or a due date that doesn't exist |
| 503 | `unavailable` | the task file can't be used right now |

Other statuses for a request that can't be handled, such as 400 and 405, also have the code `invalid`;
those from 500 up have `unavailable`.

## Limits

- **Older versions of the tracker can't open the task file** once this version has opened it: due
  dates changed its tables. Tasks and columns are kept. Copy the file first if you may want to go back.
- **Cards read only the first 1000 bytes of a description.** Markdown that ends after that, such as a
  link defined at the end, shows its symbols on the card. Reading the task shows it properly.
- **An API crash closes the board too**, because `tracker` runs both in one program. Saved tasks are
  safe. To avoid it, run `tracker board` and `tracker serve` in two terminals.
- **The API has no login.** It accepts requests from this computer only, but from every user and
  program on it.
- **Web pages served from this computer can use the API**, for example a development server on another
  port. Pages from other sites are refused.

## Development

```sh
blood check
blood lint
blood test
tests/e2e.sh
```

`tests/e2e.sh` builds the program and uses it like a person would, in a real terminal and over HTTP. It
needs `tmux` and `curl`, and stays away from your own tasks and tmux sessions. To test a program you
have already built, run `tests/e2e.sh ./task_tracker`.

| Folder | Contents |
|---|---|
| `main.blood`, `args.blood` | the command and its options |
| `pkg/core` | tasks, columns, and the rules for moves and due dates |
| `pkg/store` | the SQLite file |
| `pkg/api` | the HTTP API |
| `pkg/board` | the terminal screens |

The designs and the reasons behind them are in `docs/superpowers/specs`:
[the tracker](docs/superpowers/specs/2026-12-28-task-tracker-design.md) and
[due dates](docs/superpowers/specs/2026-12-28-due-dates-design.md).
