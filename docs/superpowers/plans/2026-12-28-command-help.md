# Command suggestions and key help: implementation plan

**Spec:** docs/superpowers/specs/2026-12-28-command-help-design.md

**Architecture:** `command.blood` owns the command line (`CommandLine`), the list of commands and their
suggestions; both screens use it. `help.blood` holds the keys per screen and draws them. `App` opens
the help over any screen that isn't taking text.

- [x] Tests for suggestions on the board and in the task view; watch them fail
- [x] `CommandLine`, `command_suggestions`, `draw_suggestions`; use them in both screens
- [x] Tests for the help on the three screens, through `App`; watch them fail
- [x] `help.blood`, opening and closing in `App`, hints on the last lines
- [x] README, main design, `tests/e2e.sh`, independent review, a look at the real program
