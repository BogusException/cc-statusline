# Customizing

## 1. Configuration

| Name | Where | Effect |
|------|-------|--------|
| `CC_STATUSLINE_COLS` | Environment | Forces the width used for wrapping. |
| `CC_STATUSLINE_DEBUG=1` | Environment | Logs the detected width and its source to `~/.claude/statusline-debug.log`. Any non-empty value turns it on, `0` included. The log has no size limit. |
| `~/.claude/statusline-debug` | Empty file | Same as `CC_STATUSLINE_DEBUG=1`. Use it when you cannot change the environment. Delete the file when you are done. |
| `CC_STATUSLINE_TRACE=/path/file.tsv` | Environment | Appends one row each time the session cost changes: time, session id, model id, cost, last call input, output, cache read and cache write tokens. A session with no id writes nothing. The file holds session ids and is never trimmed. Check the rows with `tests/cost-trace-check.sh`. Off by default. |
| `CC_STATUSLINE_SAVINGS=off` | Environment | Hides the `· vs BASELINE saved $N` part after `cost $N`. BASELINE is the model named in the state file (for example `opus`). It shows what arkitekton saved this session against that model, read from the state file arkitekton writes after every turn. `vs BASELINE extra $N` in red means the session cost more than the baseline. |
| `~/.claude/statusline-no-savings` | Empty file | Same as `CC_STATUSLINE_SAVINGS=off`. |
| `CLAUDE_CONFIG_DIR` | Environment | Folder that holds the arkitekton `state` folder. Default `~/.claude`. |
| `WARN_PCT` | Top of the script | Context percent where the red flag appears, for example `>180.0k` at a 200k window. Default 90. |
| `BAR_WIDTH` | Script, bar section | Width of the context bar. Default 20. |
| `MAX_W` margin | Script, width section | Columns kept free at the right. Default 5. |

## 2. Extension points

**Add a value.** Call `seg "plain text"` in group A or group B near the end of the script. Both groups share one stream, so the value lands wherever the packing puts it. It takes the plain text, and an optional second argument with the colored text. Start the text with a label. The plain text must match the colored text without the color codes, because the script measures it to decide where rows break.

**Add a model price.** Add a `case` line in the pricing table. Put the specific model before the family line. Write the version right after the family name (`*sonnet-5*`, not `*sonnet*5*`), or older IDs such as `claude-sonnet-4-5` match it too. The table gives dollars per million tokens, input then output. Run `tests/statusline-fixes-test.sh` after a change.

**Add a color.** Define it with the other colors, then use it in the colored argument of `seg`.

**Change the colors.** The color names (`GREEN`, `YELLOW`, `RED`, `CYAN`, `MAGENTA`, `GREY`) are defined once, near the top of the color block. They use the bright codes (`91` to `96`) with bold (`1;`) because the plain codes `31` to `33` look dark on most dark themes. `GREY` is the clock and is bold bright white. To make a color softer, remove the `1;` or use a plain code such as `\033[32m`.

## 3. Changing default behavior

- To keep the statusline to one row, use a very wide terminal or drop segments. Rows always wrap at a ` | ` divider.
- To change the divider, edit `SEP_PLAIN` and `SEP_COLOR` together. They must have the same visible width.
- To remove the arkitekton indicator, delete the `seg "$ARK_PLAIN" "$ARK_COLOR"` line.

After any change, run `./install.sh`. It runs the smoke test. Because the installed file is a symlink to the repo, the change is live on the next redraw.
