# Task Tracker

A task board for the terminal, with keys like vim's. Its main goal is an easy overview of which
tasks are busy, done or still have to be done.

You choose the columns and which moves between them are allowed. While the board is open, it also
serves the same tasks over a small HTTP API, so that a browser version can follow. There is no
browser version yet.

It is written in the Blood programming language, to explore what the language can do and how it works.

```
 Todo (2)                 Doing (1)                Done (1)
 > Fix login              Write docs               Set up repo
   Add search

 API :8080                                                       h/l j/k H/L o e Enter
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

## Keys

On the board:

| Key | Action |
|---|---|
| `h` `l` | previous / next column |
| `j` `k` | next / previous task |
| `gg` `G` | first / last task of the column |
| `H` `L` | move the task to a column on the left / right; asks which one if several are allowed |
| `o` | write a new task in your editor |
| `e` | edit the task in your editor |
| `Enter` | read the task; `j` `k` scroll, `e` edits, `q` goes back |
| `dd` | delete the task, after a question |
| `+` `-` | due one day later / earlier |
| `D` | remove the due date |
| `:board` then `Enter` | change the columns and the moves between them |
| `r` | reload |
| `q` or Ctrl-C | quit |

### Due dates

These commands and the keys above work on the selected task and while reading one:

| Command | Action |
|---|---|
| `:set due_date 2027-01-15` | set that date |
| `:set due_date +1d` | move it; `-1d`, `+2w` and `+1m` work too |
| `:remove due_date` | remove it |

A change counts from the due date, or from today if there is none. From three days before the date,
the outline of the card goes from orange to red. Tasks in the last column count as finished and
don't warn.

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
| 422 | `invalid` | the content isn't valid, such as an empty summary |
| 503 | `unavailable` | the task file can't be used right now |

Other statuses for a request that can't be handled, such as 400 and 405, also have the code `invalid`;
those from 500 up have `unavailable`.

## Limits

- **Older versions of the tracker can't open the task file** once this version has opened it: due
  dates changed its tables. Tasks and columns are kept.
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
| `pkg/core` | tasks, columns and the rules for moves |
| `pkg/store` | the SQLite file |
| `pkg/api` | the HTTP API |
| `pkg/board` | the terminal screens |

The design and the reasons behind it are in
[`docs/superpowers/specs`](docs/superpowers/specs/2026-12-28-task-tracker-design.md).
