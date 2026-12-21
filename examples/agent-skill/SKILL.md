---
name: fox
description: Talk to the user through Kit, the pixel fox on their Mac. Use when you need to tell them something on screen, ask a quick question and get the answer back, or find out whether they are at their desk. Commands go through the `fox` CLI, locally or over SSH.
---

# Kit, the desktop fox

Kit is a small pixel fox on the user's Mac. She walks on their windows, the Dock and the menu bar, plays with the mouse, and sleeps in a den in the bottom-left corner. When you send her a command she runs to the cursor and speaks in a bubble.

Run commands on the Mac directly, or over SSH from another machine (replace `your-mac` with your SSH host):

```sh
ssh your-mac '~/.local/bin/fox status'
```

Every command prints **one JSON line**. Exit codes: 0 = ok, 3 = timeout, 2 = the app isn't reachable (Mac asleep, logged out or offline), 1 = error.

## Commands

| Command | What happens | Reply |
|---|---|---|
| `fox status` | Where she is and what the user is doing | `{"status":"ok","state":"sit","user_idle_s":12.3,"quiet":false,"at_home":false,"mailbox":0,"queue":0,"screen":1,"position":[x,y]}` |
| `fox say "TEXT"` | Runs to the user and shows TEXT. Returns once it's shown | `{"status":"shown"}` |
| `fox say "TEXT" --wait [--timeout 120]` | Same, but waits until they click OK | `{"status":"read"}` or `{"status":"timeout"}` |
| `fox ask "QUESTION" --options "Yes,Not now"` | Buttons; blocks until they pick one | `{"status":"answered","answer":"Yes"}` |
| `fox ask "QUESTION" --text` | Free-text answer | `{"status":"answered","answer":"..."}` |
| `fox find-me [--timeout 600]` | Goes to them and waves; if they're away, waits by the cursor until they're back | `{"status":"found","waited_s":0}` |
| `fox goto --app Safari` / `--screen 2` / `--home` | Walks there | `{"status":"arrived"}` |
| `fox emote wave\|happy\|think\|heart\|music\|sleepy` | A small reaction | `{"status":"ok"}` |
| `fox cancel` | Drops everything queued and closes the bubble | `{"status":"ok"}` |

`ask` times out after 300 s by default. A `say` that's never clicked goes to her mailbox in the den, so it isn't lost. Commands queue: she does one at a time. If your connection drops while waiting, that request is cancelled and the bubble closes.

Over SSH the text goes through two shells: wrap the remote command in single quotes and the text in double quotes, and avoid `'` in the text.

## Etiquette
- Check `fox status` first. If `quiet` is true (quiet hours), only speak for something urgent. If `user_idle_s` is large, they're away: use `find-me` or another channel rather than `ask`.
- Keep bubbles to one or two sentences. At most a few messages an hour unless they asked for updates.
- Use `ask` only when you need a decision, and pass `--options` when the answers are known.
- Never put secrets in a bubble.
