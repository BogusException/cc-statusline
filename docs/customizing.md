# Customizing

## 1. Configuration

| Name | Where | Effect |
|------|-------|--------|
| `CC_STATUSLINE_COLS` | Environment | Forces the width used for wrapping. |
| `CC_STATUSLINE_DEBUG=1` | Environment | Logs the detected width and its source to `~/.claude/statusline-debug.log`. |
| `~/.claude/statusline-debug` | Empty file | Same as `CC_STATUSLINE_DEBUG=1`. Use it when you cannot change the environment. Delete the file when you are done. |
| `CC_STATUSLINE_SAVINGS=off` | Environment | Hides the `saved $N` field. It shows what arkitekton saved this session against the baseline model, read from the state file arkitekton writes after every turn. `extra $N` in red means the session cost more than the baseline. |
| `~/.claude/statusline-no-savings` | Empty file | Same as `CC_STATUSLINE_SAVINGS=off`. |
| `WARN_PCT` | Top of the script | Context percent where the red `>NNNk` flag appears. Default 90. |
| `BAR_WIDTH` | Script, bar section | Width of the context bar. Default 20. |
| `MAX_W` margin | Script, width section | Columns kept free at the right. Default 5. |

## 2. Extension points

**Add a value.** Call `seg "plain text"` in group A or group B near the end of the script. It takes the plain text, and an optional second argument with the colored text. Start the text with a label. The plain text must match the colored text without the color codes, because the script measures it to decide where rows break.

**Add a model price.** Add a `case` line in the pricing table. Put the specific model before the family line. The table gives dollars per million tokens, input then output.

**Add a color.** Define it with the other colors, then use it in the colored argument of `seg`.

**Change the colors.** The color names (`GREEN`, `YELLOW`, `RED`, `CYAN`, `MAGENTA`, `GREY`) are defined once, near the top of the color block. They use the bright codes (`91` to `96`) with bold (`1;`) because the plain codes `31` to `33` look dark on most dark themes. `GREY` is the clock and is bold bright white. To make a color softer, remove the `1;` or use a plain code such as `\033[32m`.

## 3. Changing default behavior

- To keep the statusline to one row, delete the second `flush_segs` call and move the group B `seg` lines into group A. Rows still wrap.
- To change the divider, edit `SEP_PLAIN` and `SEP_COLOR` together. They must have the same visible width.
- To remove the architekton indicator, delete the `seg "$ARK_PLAIN" "$ARK_COLOR"` line.

After any change, run `./install.sh`. It runs the smoke test. Because the installed file is a symlink to the repo, the change is live on the next redraw.
