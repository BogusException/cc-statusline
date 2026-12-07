# Architecture

## 1. Overview

cc-statusline is one bash script that Claude Code runs to draw its statusline. It reads a JSON object from stdin and prints a blank row plus content rows. The content rows show the model, the arkitekton model-advisor state, context use, cost, what arkitekton saved this session, tokens, cache, and timing. Rows wrap between values so no value is cut when the window is narrow.

## 2. Components

| Component | Responsibility | File |
|-----------|---------------|------|
| Statusline script | Reads the JSON, computes values, packs them into rows, prints | `statusline/statusline-command.sh` |
| Installer | Smoke test, backs up the old script, links the new one | `install.sh` |
| Update | Fetches, smoke-tests the new commits in a scratch checkout, moves this checkout forward only if they pass, repairs the link | `update.sh` |
| Shared functions | `smoke_test`, `link_is_current`, `install_link` | `lib/common.sh` |
| Sample input | Fixed JSON used by the smoke test and by manual checks | `tests/sample-input.json` |
| Cost trace check | Checks each cost step in a trace against its tokens and price | `tests/cost-trace-check.sh` |
| Cost trace test | Fixed snapshots across a model switch, run through the check | `tests/cost-trace-test.sh` |
| Input and price test | Bad JSON values, escape sequences, percentage range, model prices, empty workspace | `tests/statusline-fixes-test.sh` |
| Hook test (development repo only) | The project hooks in `.claude/hooks/`, case by case | `tests/hooks-test.sh` |
| Release script test (development repo only) | `publish.sh`, `update.sh` and the git hooks, in throwaway repos | `tests/release-scripts-test.sh` |
| Arkitekton wrapper (other project) | Exports `ARKITEKTON_MODEL` and `ARKITEKTON_SOURCE` before it starts `claude` | `arkitekton/src/arkitekton/hooks/claude-wrapper.sh` |

## 3. Data flow

1. Claude Code runs the command in `~/.claude/settings.json` (`statusLine.command`). It sends the session JSON on stdin and passes its own environment.
2. The script extracts the fields with one `jq` call, then computes token, cache, time, price, and bar values.
3. The script finds the terminal width (section 5) and builds the arkitekton indicator (section 6).
4. The script adds each labelled value as a segment and packs segments into rows (section 7).
5. Claude Code draws the rows under the prompt.

The script runs again on every redraw. It keeps no state of its own between runs. With `CC_STATUSLINE_TRACE` set it appends to the trace file and reads that file's last cost for the session on every run.

## 4. External dependencies

| Dependency | Type | Purpose |
|------------|------|---------|
| Claude Code | Host program | Runs the script and supplies the JSON. Version 2.1.331 was used for development. |
| `jq` | Command | Reads the JSON. |
| `bc` | Command | Number formatting and ratios. |
| `awk`, `ps`, `stty` | Commands | Width detection. |
| `sed`, `head`, `tr`, `hostname`, `date` | Commands | Version text, host name, clock. |
| `git` | Command | Short commit hash in the project label (read only), and `update.sh`. |

The script also reads files: `package.json` of the installed Claude Code under `~/.nvm/versions/node/*/lib/node_modules/@anthropic-ai/claude-code/` (the real version, because the JSON `.version` lags after `claude update`), and `pyproject.toml`, `package.json`, `VERSION` or `CHANGELOG.md` in the project folder (the project version).
| Arkitekton wrapper | Optional | Sets the two `ARKITEKTON_*` variables. Without it the indicator shows `ark:off`. |

## 5. Width detection

Claude Code starts the script with no controlling terminal, so `/dev/tty` cannot be opened. The `COLUMNS` value it passes is set at launch and does not change when you resize the window. The script therefore does this, in order:

1. Use `CC_STATUSLINE_COLS` if it is set. A value that is not a number, or is below 20, is replaced by 120. It does not fall through to the steps below.
2. Walk up the process tree to the first ancestor that owns a pts device. Run `stty size` on that device.
3. Use `COLUMNS`.
4. Use 120.

The row limit is the width minus 5. Claude Code indents the statusline by 2 columns and cuts a row with an ellipsis past column width minus 4. This was measured at 80 columns.

## 6. Arkitekton indicator

The wrapper exports `ARKITEKTON_MODEL` and `ARKITEKTON_SOURCE`. The script compares the model it picked with the live model ID in the JSON.

| State | Display | Meaning |
|-------|---------|---------|
| Variable unset | red `ark:off` | The session did not start through the wrapper. |
| Model matches | green `ark:sonnet(global)` | The wrapper chose the model and it is still in use. The text in brackets is the source. |
| Model differs | yellow `ark:sonnet->opus` | You changed the model with `/model` after the start. |

## 7. Segment packing

Each labelled value is one segment, for example `cache 1.0k w, 4.0k r (80.0%)`. The script keeps a plain-text copy of each segment to measure its length without color codes. It fills a row with segments, joined by ` | `. When the next segment would pass the row limit, it prints the row and starts a new one. A segment is never split. A segment wider than the window stays on one row and the terminal cuts it.

The segments form one stream, in order: group A first, then group B. A group-B value can share a row with group-A values. A resize re-packs the whole stream.

- Group A, in order: model, arkitekton indicator, Claude Code version (`v2.1.331`), session id, host, project name and version (fixed at the session's start directory) with a ` > ` barrier and cwd (relative inside the project, absolute and red outside it), context bar, cost with savings, warning flags, vim mode. The savings value (`vs BASELINE saved $N` or red `vs BASELINE extra $N`) comes from a state file that arkitekton rewrites after every turn: `session-<session id>.json` in the `arkitekton/state` folder of `$CLAUDE_CONFIG_DIR` (default `~/.claude`). The old `architekton/state` folder is read as a fallback.
- Input checks: numeric fields that are not plain numbers are replaced by 0 (200000 for the context size), so a crafted JSON value cannot run a command in the arithmetic. Backslashes and control characters are removed from text taken from the JSON, git, files and the host name, because the rows are printed through `printf '%b'`. The context percentage is clamped to 0-100. An empty model ID never counts as matching the arkitekton model.
- Group B: tokens, context tokens, cache, up time, API time, tokens per second, price, line churn, clock.
- Durations (`up`, `api`): `49m 38s` under an hour, `1h 0m` under a day, then `1d` or `1d 5h`.
