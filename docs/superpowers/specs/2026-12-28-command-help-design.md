# Command suggestions and key help: design

**Why:** nobody should have to remember the commands and keys, or look them up in the README.
Approved 2026-12-28.

**Goals:** commands complete while typing after `:`; `?` shows every key of the open screen.

**Non-goals:** configurable keys, a command history, fuzzy matching.

## Approaches

- **A list above the command line, filled in with `Tab` (picked).** Shows what exists and what it does.
- Grey text after the cursor. Takes no rows, but shows one command at a time and can't explain it.
- Help as a line at the bottom. Too short for all keys; a full screen has room and scrolls.

One list of commands feeds both the suggestions and the help, so they can't disagree.

## Suggestions

```
   :board             change the columns and their moves
 > :set due_date      set or move the due date
   :remove due_date   remove the due date
   :q                 quit
 :set due_date █
```

- The list opens with `:` on the board and in the task view, and holds the commands that start with
  what was typed.
- `Tab` / `Shift+Tab` puts the next / previous suggestion on the line and goes round. `>` marks the
  suggestion that is on the line. If only one is left, `Tab` completes it and goes on to its values.
- `Enter` runs exactly what is on the line, never a suggestion that isn't on it.
- After `:set due_date ` it offers `+1d`, `+1w`, `+1m` and today's date. Each shift shows its result:
  `15 Jan → 22 Jan`, or only the new date if there was none. Anything else can still be typed.
- The task view leaves out `:board`, and there `:q` goes back. The due date commands need a selected
  task.
- If the task being read is deleted elsewhere while a command is typed, the line stays open over the
  board, and `:q` still only goes back.
- The list takes rows from the board, which may then show one line per task. In a very small terminal
  the list shrinks and disappears before the selected task does.

## Help

- `?` covers the screen with the keys of the board, the task view or the board setup, and with the
  commands that work there. Two columns side by side, or one below the other in a narrow terminal.
- `?`, `Esc` or `q` closes it; `j` `k` scroll. No other key does anything, so nothing changes below it.
  Ctrl-C works as on the screen below.
- While text is typed or a question is open, `?` doesn't open the help.
- What happens meanwhile, such as a task deleted elsewhere, shows once the help closes.
- The key hints on the last line name `? help`; in a narrow terminal it is the last hint to
  go, except in the board setup, where saving and going back come first.
