# Due dates: design

**Why:** see what needs attention on the board without opening tasks. Approved 2026-12-28.

**Goals:** set, move and remove a due date from the board and the task view; show it on the board;
an outline that goes from orange to red as the date comes closer.

**Non-goals:** times of day, reminders, sorting by date, a due date in the editor file.

## Approaches

- **Its own operations, `PUT` and `DELETE /tasks/{id}/due_date` (picked).** Like moving a task. Clients
  that edit text keep working and can't drop a date by accident.
- A field in `PUT /tasks/{id}`. One route less, but every body field is required there, so existing
  clients would break.
- A line in the editor file. No new keys, but `+1d` and one-key changes wouldn't exist.

What counts as finished: **the last column, on a board with more than one (picked)**, or a checkbox
per column in the board setup, which is more flexible but adds a setting.

## Commands and keys

They work on the selected card and in the task view.

| Type | Result |
|---|---|
| `:set due_date 2027-01-15` | sets that date |
| `:set due_date +1d` | a day later; `-1d`, `+2w` and `+1m` work too |
| `:remove due_date` or `D` | removes it |
| `+` / `-` | one day later / earlier |

- A change counts from the due date, or from today if there is none.
- A month later than 31 January is the last day of February.
- A command belongs to the task that was selected when `:` was pressed. If that task is no longer
  selected when Enter is pressed, because it was deleted elsewhere, nothing changes.
- Removing says which date it was.
- "Today" is the computer's local date. An open board changes it at midnight.

## Looks

- A card has one more line: `Due 15 Jan`, `Due tomorrow`, `Due today` or `2 days late`. The year shows
  when the date is more than 300 days away. A card too narrow for it leaves out the word `Due`.
- The outline and that line are normal until 3 days before, then go from orange at 3 days through 2
  and 1 to red on the day itself and after it.
- In the last column a task is finished: it shows the date without a warning.
- The selected card keeps its thick outline, in the due colour if it has one, else bright white. The
  accent colour looked like a warning.
- In the one-line list a short date stands on the right if there is room.
- The task view shows `Due 2027-01-15 (in 18 days)` under the summary.

## Data and API

- A task has `due_date`: `"2027-01-15"` or `null`. `PUT /tasks/{id}/due_date` takes `{"due_date": "2027-01-15"}`;
  another form is refused with 422. Both routes answer with the task. A real change raises its version.
- Column `due_date TEXT` comes last in `tasks`; the file version becomes 2. `prepare` upgrades older
  files in one transaction. Older trackers then refuse to open the file.
