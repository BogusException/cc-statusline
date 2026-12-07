# cc-statusline

A Claude Code statusline script. It shows the model, the arkitekton model-advisor state, context use, cost, what arkitekton saved this session, tokens, cache, and timing. Rows wrap between values to fit the terminal width.

## Install

```bash
git clone https://github.com/BogusException/cc-statusline.git <checkout>
cd <checkout>
./install.sh
```

`install.sh` runs a smoke test, backs up any existing `~/.claude/statusline-command.sh` to `~/.claude/backups/`, then symlinks it to `statusline/statusline-command.sh` in the checkout. Claude Code runs the script on every redraw, so a pulled change is live at once.

## Update

The scripts:

| Command | Does |
|---------|------|
| `./install.sh` | First-time setup on a host. |
| `./update.sh` | Grabs the latest commits, runs the smoke test, rolls back if it fails, and repairs a missing link. |

Run `./update.sh` to update a host. That is the only command you need after the first install.

## Settings and overrides

| Name | Effect |
|------|--------|
| `CC_STATUSLINE_COLS` | Force the width used for wrapping. |
| `CC_STATUSLINE_DEBUG=1` or file `~/.claude/statusline-debug` | Log the detected width and its source to `~/.claude/statusline-debug.log`. Any non-empty value turns it on. |
| `CC_STATUSLINE_TRACE=/path/file.tsv` | Append a row each time the session cost changes. See `docs/customizing.md`. |
| `CC_STATUSLINE_SAVINGS=off` or file `~/.claude/statusline-no-savings` | Hide the arkitekton savings label. |

The width comes from the nearest ancestor process that owns a pts device. Claude Code gives the script no controlling terminal, and its `COLUMNS` value does not follow a resize.

## Agent compatibility

The goal is to support the three main vendor CLIs: Claude Code (Anthropic), Codex CLI (OpenAI), and Gemini CLI (Google). Desktop and chat apps are out of scope. The goal is only partly reachable, and this section says where.

| Item | Claude Code | Codex CLI | Gemini CLI |
|------|-------------|-----------|------------|
| Directive file the tool reads | `CLAUDE.md` | `AGENTS.md` | `GEMINI.md` by default. `AGENTS.md` when `context.fileName` in `~/.gemini/settings.json` lists it. |
| This statusline script | Yes | No | No |

- To keep one source of directives, make `AGENTS.md` a pointer to `CLAUDE.md`.
- The statusline script uses the Claude Code statusline JSON and command interface. Codex CLI and Gemini CLI have their own status displays, with different inputs. This project does not support them.
- Hooks, permission rules, and the arkitekton model advisor are Claude Code features. Another vendor's CLI follows the written directives only. Nothing enforces them there, so the behavior will not match.
- Each vendor changes its CLI often. Treat the table as the state on 2026-11-28.
