# Changelog

The project has no version number. Entries use dates and commit ids.

## [Unreleased]
- Statusline input handling: numeric JSON fields are checked before bash arithmetic (a crafted value could run a command), backslashes and control characters are removed from displayed text (they were read as escape sequences), the context percentage is clamped to 0-100, an empty model id no longer shows the arkitekton match state, and an empty workspace no longer prints a stray separator.
- Sonnet 4.x ids (`claude-sonnet-4-5` and similar) were priced as Sonnet 5 because `*sonnet*5*` matched them. The 5.x price lines now need the version right after the family name.
- `publish.sh` refuses an unknown argument (a mistyped `--dry-run` published for real), stops on an invalid or missing `.publish-blocklist`, scans without regard to case, stops when it cannot read the public branch instead of making a fake first commit, and no longer puts the private commit id in the public commit subject.
- `update.sh` smoke-tests new commits in a scratch checkout and moves the checkout forward only if they pass. Before, a bad commit was live in the checkout until the rollback. `lib/common.sh` keeps extended attributes in backups and no longer lets stderr text satisfy the smoke test.
- Git hooks: `pre-commit` and `pre-push` stop when `git` fails instead of passing with no paths checked, and `pre-push` also recognises the `github` remote by name. `docs/install.md` now says to run `git config core.hooksPath .githooks`.
- Cost trace tests: the checker exits 2 when no row could be checked or the price table is missing, and compares each row with its own session's previous row. The test asserts the row count, requires exit 1 from the negative control, and runs in a private `HOME`.
- New tests: `tests/statusline-fixes-test.sh`, `tests/hooks-test.sh`, `tests/release-scripts-test.sh`. The three statusline tests (`cost-trace-check.sh`, `cost-trace-test.sh`, `statusline-fixes-test.sh`) are now in the public file list, because the public docs name them.
- Project hooks (`.claude/hooks/`, development repo only), 32 failing checks fixed. `block-dangerous-commands.sh` now splits a command into simple commands and checks each by its words: `sudo git push`, `git -C . push`, `bash -c "git push origin main"`, `rm -r -f /`, `rm --recursive --force /`, `rm -rf ${HOME}`, `TRUNCATE users`, `DELETE FROM x -- WHERE`, `npm publish --dry-run=false`, `pnpm -r publish`, `chmod a=rwx`, `curl | sudo -E bash` are blocked. `git push origin feature` from `main`, `git push --force-with-lease` and `dd if=/dev/zero of=./file` are allowed. A regex character in one protected branch name no longer switches off the others. Blocking hooks fail closed on input that is not JSON and print the reason on stderr. `warn-large-files.sh` matches names in any letter case. `notify.sh` escapes the message for osascript and PowerShell. `auto-import-skill.sh` rejects a skill name with a path in it. `auto-commit.sh` checks for a detached HEAD before it commits. `session-start.sh` removes control characters from the commit subject and no longer reads the PR title. `scan-secrets.sh` asks instead of passing silently when `jq` is missing or the input is not JSON.
- Docs: new `docs/hooks.md` (development repo only), doc-index entries for hooks, tests, cost trace, savings, durations and the project label, and the duration formats in `docs/architecture.md`.
- Docs: privacy page lists the trace file and the files the script reads, architecture and customizing pages match the code (segment order, width override, state file location, dependencies, debug switch).
- Rows fill across both groups. Group A and group B were packed separately, so a forced break fell between them and left short rows (`cost` alone, then `$2.00/$10.00 per 1M`). Now one stream fills each row up to the width and breaks only at a ` | ` divider. A resize re-packs it.
- The label names the project the session started in and never follows `cd`. Inside it, a ` > ` barrier shows the cwd relative to the project root (`cc-statusline > statusline`). Outside it, the barrier shows the absolute path in red (`cc-statusline > ~/Projects/other`), because the session's rules and memory still come from the start project. Before this, the label showed only the cwd's folder name.
- Savings label names its baseline: `vs opus saved $N` (or `vs opus extra $N`), read from the state file. It replaces `saved $N` so the figure reads as a counterfactual, not money kept.
- `CC_STATUSLINE_TRACE=/path/file.tsv` logs a row each time the session cost changes. `tests/cost-trace-check.sh` checks each cost step against its tokens and the statusline price table. `tests/cost-trace-test.sh` runs fixed snapshots across a model switch through it.
- The `up` and `api` durations switch units as they grow: `49m 38s` under an hour, `1h 0m` under a day, `1d` or `1d 5h` from a day. They were minutes-only (`2978m 07s`).
- Cost is labelled `cost $N`. The savings field follows it in the same segment as `cost $N · vs opus saved $N` (or `· vs opus extra $N` in red), so a row break cannot split the pair.
- The folder name now carries the project's own version and commit, read live on every refresh (format: `NAME vMAJOR.MINOR.PATCH+SHORTHASH`). The number comes from pyproject.toml, package.json, VERSION or the newest CHANGELOG.md heading, and the hash is the 7-character abbreviated git commit. Shown only when the project has a version.
- The arkitekton indicator reads `ARKITEKTON_MODEL` and `ARKITEKTON_SOURCE` and the `arkitekton/state` folder (arkitekton 0.9.0 renamed everything from the misspelled `architekton`). The old `ARCHITEKTON_*` names and folder are still read, so a session started by an old wrapper still shows.

## 2026-11-29

- Public repository: https://github.com/BogusException/cc-statusline. `publish.sh` adds a sanitized snapshot commit to its `public` branch (allow-list, content scan, no-reply identity, push check). Only `public` may be pushed to GitHub (`.githooks/pre-push`). A public clone updates with `./update.sh` like any other.
- New field `saved $N` (green) or `extra $N` (red): what arkitekton saved this session against the baseline model, read from the state file arkitekton rewrites after every turn. Off with `CC_STATUSLINE_SAVINGS=off` or the file `~/.claude/statusline-no-savings`. Needs arkitekton 0.6.0 or newer. The `ark:` source label is now short (`global`), set by arkitekton.
- One update command: `update.sh` now does everything `upgrade.sh` did (fetch, fast-forward pull, smoke test, rollback, link repair). `upgrade.sh` is removed. The old list-only `update.sh` is gone. Docs follow.
- Colors: green, yellow, red, cyan and magenta are now bold bright variants, and the clock is bold bright white. The ark field is bright green. The old codes looked dark and dull on dark themes. Docs: `docs/customizing.md` section 2.

## 2026-11-28

- `71176d4` README: install, update, overrides, agent compatibility.
- `0b8dc4f` Right margin set to 5 columns. Claude Code cuts a row past width minus 4.
- `eff0a27` Width read from the nearest ancestor pts. Claude Code gives no `/dev/tty`, and its `COLUMNS` does not follow a resize.
- `87cbfe8` Rows wrap between values at the ` | ` divider, using the terminal width.
- `39d8a49` First version: two content rows, architekton indicator, symlink installer with smoke test and rollback.
- `39ee073` Project scaffold from mkproj.
- `update.sh` and `upgrade.sh` added, named after `apt`. `install.sh update` removed. Shared code in `lib/common.sh`.
- Python scaffold files removed (`run.sh`, `test.sh`, `requirements.txt`, `src/`).
- Gemini CLI set to read `AGENTS.md` on the development host.
- Docs written for every page in `docs/`, plus this file.
- Rolled out to two hosts.
