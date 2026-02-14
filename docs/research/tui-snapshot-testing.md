# TUI Snapshot Testing Research

Research into automated visual/snapshot testing of terminal UI applications, conducted for mtp.el integration testing. The goal: programmatically drive Emacs in a terminal, capture what the user sees, and assert on the output.

## Proof of Concept

Successfully demonstrated on macOS with tmux 3.6a and Emacs 30.2:

```sh
tmux new-session -d -s test -x 80 -y 24 "emacs -nw --init-directory=dev ..."
tmux send-keys -t test M-x
tmux send-keys -t test 'mtp-list-devices' Enter
sleep 3
tmux capture-pane -t test -p   # captures full rendered frame as plain text
```

Captured frames included the `*MTP Devices*` tabulated list with real device data, and after pressing RET, a full dired listing of `/mtp:Supernote_A5_X2_Manta:/` with file entries.

## Approach Comparison

### Tier 1: tmux (Recommended)

tmux solves all three sub-problems at once:

| Problem | tmux Solution |
|---------|---------------|
| Contain Emacs in fixed-size terminal | `tmux new-session -d -x 80 -y 24` |
| Send keystrokes | `tmux send-keys -t SESSION M-x`, `send-keys -l "literal"` |
| Capture screen state | `tmux capture-pane -t SESSION -p` |

**Key commands:**

```sh
tmux new-session -d -s NAME -x COLS -y ROWS "command"  # create
tmux send-keys -t NAME keystroke                        # input
tmux send-keys -t NAME -l "literal text"                # literal input
tmux capture-pane -t NAME -p                            # snapshot to stdout
tmux capture-pane -t NAME -p -J                         # join wrapped lines
tmux capture-pane -t NAME -p -e                         # include escape sequences
tmux resize-pane -t NAME -x COLS -y ROWS                # resize
tmux kill-session -t NAME                               # cleanup
```

**Pros:** Zero dependencies beyond tmux (pre-installed or `brew install tmux`). `capture-pane -p` gives already-rendered text — no VT100 parsing needed. Works with any terminal program. Shell-scriptable. Proven at scale by Ruby Jard.

**Cons:** Timing-dependent (need sleep or polling between send-keys and capture-pane). Tests are slower than unit tests (real process, real terminal).

### Tier 2: Hybrid tmux + emacsclient

Run Emacs in tmux with `server-start`, then use emacsclient for control and tmux for visual capture:

```sh
# Reliable command execution (no timing issues)
emacsclient -s $DAEMON -e '(mtp-list-devices)'

# Visual capture (what the user sees)
tmux capture-pane -t $SESSION -p > snapshot.txt

# Error log capture
emacsclient -s $DAEMON -e '(with-current-buffer "*Messages*" (buffer-string))'
```

Best of both worlds: emacsclient for deterministic control, tmux for visual verification.

### Tier 3: Pure emacsclient (Already Implemented)

The `test/test-integ.sh` harness. Uses `emacs --daemon` + `emacsclient -e` for logic/data testing. Can be extended with:

- `ert-simulate-command` (built-in, `ert-x.el`): simulates command loop with proper `this-command`/`last-command`/hook setup
- `ert-simulate-keys` (built-in, `ert-x.el`): pushes keys to `unread-command-events` for batch mode testing
- `with-simulated-input` (MELPA): gold standard for testing interactive commands, uses `execute-kbd-macro` internally
- `tabulated-list-entries`: read data structure directly without visual capture

### Tier 4: Python + pyte

`pyte` is an in-memory VT100-compatible terminal emulator. Spawn Emacs as subprocess, feed output through pyte, get character grid:

```python
import pexpect, pyte

screen = pyte.Screen(80, 24)
stream = pyte.Stream(screen)
child = pexpect.spawn('emacs -nw', dimensions=(24, 80))
child.expect(pexpect.TIMEOUT, timeout=2)
stream.feed(child.before)
rendered = screen.display  # list of 80-char strings, one per row
```

More programmatic control than tmux (cell attributes, colors), but adds Python dependency and pyte has performance issues with heavy output.

### Tier 5: Headless Terminal Emulators

**ht (headless terminal):** Built by asciinema creator. JSON over stdin/stdout, `takeSnapshot` command. Designed for LLM agents interacting with terminals. Rust binary.

**shadow-terminal:** Uses WezTerm's `wezterm-term` engine in-memory. `SteppableTerminal` mode for E2E testing: `send_command()`, `wait_for_any_change()`, `screen_as_string()`. Rust crate.

Both interesting but add compiled dependencies.

### Tier 6: Asciinema / asciicast

Asciicast v2 format is newline-delimited JSON recording terminal sessions:

```json
{"version": 2, "width": 80, "height": 24}
[0.248, "o", "\u001b[?1h"]
[1.001, "o", "$ "]
[2.143, "i", "l"]
```

Useful as recording/archival format but not directly a testing tool — no API for driving interactive programs.

### Not Suitable: `script` command

Pre-installed on all Unix, but captures raw byte stream (not rendered screen), cannot send keystrokes, purely passive recorder.

## How Other TUI Frameworks Test

### Neovim — `screen:expect()` (Gold Standard)

Custom `Screen` class implementing an Nvim UI client via RPC. Tests specify expected screens as inline ASCII art with highlight markup:

```lua
screen:expect([[
  hello screen^             |
  {1:~                        }|*8
  {5:-- INSERT --}             |
]])
```

- `^` marks cursor position
- `{N:text}` = text with highlight group N
- `*n` suffix repeats a line
- `snapshot_util()` auto-generates expected state from current screen

Each test spawns a fresh Nvim process (10-30ms). `screen:expect()` polls via RPC event loop until screen matches or timeout.

### Ratatui (Rust) — In-Memory `TestBackend`

Replaces real terminal with in-memory `Buffer` (2D grid of `Cell` structs). Completely deterministic, no real terminal:

```rust
let backend = TestBackend::new(80, 24);
let mut terminal = Terminal::new(backend)?;
terminal.draw(|frame| { /* render */ })?;
terminal.backend().assert_buffer_lines(["expected line 1"]);
```

Snapshot testing via `insta` crate: `cargo insta review` for interactive accept/reject. Color info not yet captured in snapshots.

`ratatui-testlib` (experimental) adds PTY-based integration testing using `portable-pty` + `vt100` crate.

### Textual (Python) — SVG Screenshot Snapshots

Highest fidelity approach. Apps run headless via `run_test()` with `Pilot` for programmatic interaction:

```python
async with app.run_test(size=(80, 24)) as pilot:
    await pilot.press("tab", "enter")
    await pilot.click("#my-button")
```

`pytest-textual-snapshot` captures SVG screenshots — human-viewable in browser, captures colors/styling, diffable. `pytest --snapshot-update` regenerates snapshots.

### Bubbletea (Go) — Golden File Testing

`teatest` package provides golden file comparison:

```go
tm := teatest.NewTestModel(t, m, teatest.WithInitialTermSize(300, 100))
teatest.WaitFor(t, tm.Output(), func(bts []byte) bool {
    return bytes.Contains(bts, []byte("expected"))
})
tm.Send(tea.KeyMsg{Type: tea.KeyRunes, Runes: []rune("q")})
out, _ := io.ReadAll(tm.FinalOutput(t))
teatest.RequireEqualOutput(t, out)
```

Golden files in `testdata/TestName.golden`. Update with `go test -update`.

`teastraw` (third-party) runs compiled binary in real PTY for black-box E2E testing.

### Zellij — Cautionary Tale

Original `FakeInputOutput` approach grew to 4,600+ lines of repetitive test code. Hard-coded input sequences broke on every keybinding change. Replaced with Docker-based black-box E2E tests + module-level unit tests. Lesson: keep tests high-level, driven by user-visible output.

### Ruby Jard — tmux-Based (Closest Precedent)

`JardIntegrationTest` class:

1. Creates tmux sessions with configurable width/height (default 80x24)
2. Unique UUID session names for isolation
3. Sends keystrokes via `tmux send-keys` with `-l` for literal strings
4. Captures screen via `capture-pane` with retry logic (3 attempts)
5. Compares against expected record files with marked sections
6. `?` wildcard character for dynamic content (timestamps, addresses)
7. Recording mode (`RECORD_ACTUAL=1`) captures `.actual` files for review

Expected record file format:

```
### START SEND_KEYS ###
...input commands...
### END SEND_KEYS ###

### START SCREEN ###
...expected screen content...
### END SCREEN ###
```

## Emacs-Specific Findings

### Emacs Has No `screen-to-string` Function

The redisplay engine writes directly to the terminal via escape sequences. There is no built-in API to capture rendered terminal output as text. External capture (tmux `capture-pane`) is the only way to get actual rendered output.

### Emacs Server Protocol Cannot Send Keystrokes

The protocol supports `-eval EXPR` but not `-keystroke`. Workarounds:

- `execute-kbd-macro` via `emacsclient -e`: closest to real keystrokes, processes through command loop
- `unread-command-events`: inject events consumed by next command loop iteration
- `call-interactively`: works for commands without interactive args, hangs on minibuffer reads

### Buffer Content vs Screen Content

| Aspect | `buffer-substring` | Rendered screen |
|--------|-------------------|-----------------|
| Overlays with `display` property | Not reflected | Shows replacement |
| `invisible` text property | Included | Hidden |
| `tabulated-list-mode` formatting | Raw inserted text | Formatted with padding |
| Truncated lines | Full text | Truncated at window edge |
| Header lines | Not in buffer | Displayed at top |
| Modeline | Not in buffer | Displayed at bottom |

### Messages Buffer Capture

Three approaches for capturing errors and messages:

**A) Dump after each step:**
```sh
emacsclient -s $DAEMON -e '(with-current-buffer "*Messages*" (buffer-string))'
```

**B) Live logging via advice:**
```elisp
(advice-add 'message :after
  (lambda (fmt &rest args)
    (when fmt
      (write-region (concat (apply #'format-message fmt args) "\n")
                    nil "/tmp/mtp-integ-messages.log" t 'silent))))
```

**C) tmux capture-pane catches the echo area** (bottom line) — transient error messages appear there if snapshot is timed right.

## Key Takeaways

1. **tmux is the right tool for Emacs TUI testing.** It handles containment, control, and capture with zero additional dependencies.

2. **Every successful TUI testing framework has a snapshot auto-generation workflow.** Writing expected terminal grids by hand doesn't scale. A recording mode (`RECORD_ACTUAL=1`) is essential.

3. **No existing Emacs TUI testing framework exists.** This would be novel in the Emacs ecosystem.

4. **The hybrid approach (emacsclient for control + tmux for visual capture) is the sweet spot** for mtp.el: deterministic command execution with visual verification.

5. **Wildcard matching for dynamic content** (Ruby Jard's `?` pattern) is necessary for storage sizes, timestamps, and other values that change between runs.

## Tools Available on Test Machine

- tmux 3.6a (`/opt/homebrew/bin/tmux`)
- expect (`/usr/bin/expect`)
- Emacs 30.2 with dynamic modules via `emacs-plus@30`
- No asciinema, no pyte (could be installed)

## References

- Ruby Jard integration tests: `https://github.com/nguyenquangminh0711/ruby_jard`
- Neovim screen.lua: `https://github.com/neovim/neovim/blob/master/test/functional/ui/screen.lua`
- Ratatui TestBackend: `https://docs.rs/ratatui/latest/ratatui/backend/struct.TestBackend.html`
- Textual testing guide: `https://textual.textualize.io/guide/testing/`
- Bubbletea teatest: `https://github.com/charmbracelet/x/tree/main/exp/teatest`
- shadow-terminal: `https://github.com/tattoy-org/shadow-terminal`
- ht (headless terminal): `https://github.com/andyk/ht`
- pyte: `https://pyte.readthedocs.io/`
- libtmux: `https://github.com/tmux-python/libtmux`
- with-simulated-input: `https://github.com/DarwinAwardWinner/with-simulated-input`
