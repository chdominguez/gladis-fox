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

## Her friend

Kit can have a friend: Sunny, a yellow fox who lives in the den with her. They greet each other, play tag, leapfrog, chat in emotes, go for walks and nap together. When Kit runs an errand, Sunny tags along and sits beside her. Only Kit carries messages.

| Command | What happens | Reply |
|---|---|---|
| `fox friend on` / `off` | Invite Sunny over, or say bye | `{"status":"ok","friend":"fall"}` |
| `fox play [greet\|chase\|leapfrog\|chat\|walk\|nap]` | They play together (random game if none given). Errors if there's no friend or it's quiet hours | `{"status":"ok"}` |

`fox status` also reports `friend` (her state, or absent if she's not over) and `game` (what they're playing). This is for fun: don't start games unless asked.

## The garden

The foxes keep a small vegetable garden by the den. It belongs to the user: look, but only sow when they ask.

| Command | What happens | Reply |
|---|---|---|
| `fox farm` | Plots, pantry, coins, friendship level, weather and how each fox feels (0 to 100) | `{"status":"ok","farm":{...}}` |
| `fox plant radish` | Sows in the first free plot. Other crops need a seed | `{"status":"ok","farm":{...}}`, or an error such as `no seeds of that kind` |
| `fox focus 25` / `stop` | Starts or stops focus time: the foxes nap and the user works. Only when they ask | `{"status":"ok","farm":{...}}` |

`farm` also has the day's `wishes`, `trip_back_in_s` while a fox is on a trip, and `focus_left_s` during focus time. If Kit is on a trip (`"state":"travelling"`), send messages as usual: she comes back for them.

## Etiquette
- Check `fox status` first. If `quiet` is true (quiet hours or focus time), only speak for something urgent. If `user_idle_s` is large, they're away: use `find-me` or another channel rather than `ask`.
- Keep bubbles to one or two sentences. At most a few messages an hour unless they asked for updates.
- Use `ask` only when you need a decision, and pass `--options` when the answers are known.
- Never put secrets in a bubble.
