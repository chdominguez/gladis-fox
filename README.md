<p align="center"><img src="docs/foxes.png" alt="Kit, in the cozy style (top) and the flame style (bottom)"></p>

# Gladis Fox

**A cozy pixel fox that lives on your Mac desktop, and a body for your AI agent.**

Kit walks along the tops of your windows, the Dock and the menu bar. She jumps between windows, climbs their sides, rides along when you drag a window, and falls when you close it. She chases your cursor, pounces on it when it stops, purrs when you pet her, and sleeps in her little den in the corner of the screen.

<p align="center"><img src="docs/demo.gif" alt="Kit chasing the cursor, being grabbed and tossed onto windows, and riding a window while it's dragged"></p>

She's also the mascot of Gladis, a personal agent: any agent or script can tell her to **say** something, **ask** you a question and wait for the answer, or **go find you**. All of that goes through a small CLI, locally or over SSH.

```sh
$ fox ask "Deploy to production?" --options "Ship it,Not yet"
{"answer":"Ship it","status":"answered"}
```

## Features

- **Lives on your windows.** Window tops (just the visible parts), the Dock, screen bottoms and the underside of the menu bar are all places she can stand or hang from. She finds routes with jumps and climbs, and she moves across screens.
- **Plays with the mouse.**
  - Her eyes follow the cursor.
  - She stalks it when it wiggles nearby and pounces when it rests.
  - She jumps back if it rushes at her.
  - Wiggling the cursor over her pets her (hearts).
  - You can drag her by the scruff and throw her.
  - While you hold a mouse button (dragging a window, selecting text) she stops chasing, so she rides any window you drag.
  - *Mischief mode* (off by default) lets her carry the cursor a little after a pounce.
- **Has a home.** A den in the bottom-left corner with a lamp and a mailbox. She naps there, sleeps when you're away or during quiet hours, and windows cover her inside it just like the desktop.
- **Talks for your agent.** Speech bubbles with buttons or a text field. Requests queue up, and answers come back as JSON. A message you never read goes to her mailbox.
- **Original pixel art, drawn in code.** Every pose comes from a small rig drawn at low resolution, then pixelated and outlined. There are two styles (cozy and flame) and adjustable pixel size.
- Menu bar only (no Dock icon). No dependencies. No special permissions needed.

<p align="center"><img src="docs/all-poses.png" width="420" alt="All poses"></p>

## Requirements

- macOS 15 or later
- Swift 6 toolchain (Xcode or the Command Line Tools)

## Install

```sh
git clone https://github.com/chdominguez/gladis-fox && cd gladis-fox
./build.sh   # builds, installs /Applications/GladisFox.app and ~/.local/bin/fox, launches
```

The app is ad-hoc signed. Use the fox icon in the menu bar to call her over, send her home, put her to sleep, toggle mischief mode, sounds and quiet hours, or open her at login.

## The `fox` CLI

```
fox say TEXT [--wait] [--timeout S]        show TEXT; returns once shown (or once read with --wait)
fox ask TEXT [--options "A,B"] [--text]    ask; prints {"status":"answered","answer":"..."}
fox find-me [--timeout S]                  go to the user and wave; waits for them if they're away
fox goto --app NAME | --screen N | --home
fox emote wave|happy|sleepy|think|heart|music|question|exclaim
fox sleep | wake | status | cancel
```

Every command prints one JSON line. Exit codes: `0` ok, `3` timeout, `2` app not reachable, `1` error. If the app isn't running, `fox` starts it.

### From an agent or another machine

The CLI talks to the app over a Unix socket in `~/Library/Application Support/GladisFox/`, which only your user can open. To drive her from a server, SSH in as yourself:

```sh
ssh your-mac '~/.local/bin/fox ask "Merge PR 412?" --options "Merge,Wait"'
```

If the SSH connection drops while she's waiting for an answer, the request is cancelled and the bubble closes. For coding agents that use skills, there's a ready-made one in [`examples/agent-skill/SKILL.md`](examples/agent-skill/SKILL.md).

## Settings

Most settings are in the menu. A few are only available through `defaults`:

```sh
defaults write io.github.chdominguez.gladisfox name "Kit"        # her name in bubbles
defaults write io.github.chdominguez.gladisfox style flame       # cozy (default) or flame
defaults write io.github.chdominguez.gladisfox pixelSize 3       # 2 (default), 3 or 4 points per pixel
defaults write io.github.chdominguez.gladisfox quietStart -int 23
defaults write io.github.chdominguez.gladisfox quietEnd -int 8
```

Restart the app after changing them.

## How it works

```
Sources/FoxCore/     pure logic, unit tested
  Sprites.swift      the rig, poses, den and icon; low-res rendering + outline pass
  World.swift        window/screen rects -> walkable platforms (with occlusion)
  Navigator.swift    route finding: walk, jump, climb, hang, drop
  Fox.swift          physics and behavior (play, naps, errands)
  Protocol.swift     JSON request/response shared by the app and the CLI
Sources/GladisFox/   the app: windows, frame loop, menu, bubbles, socket server
Sources/fox/         the CLI
Sources/foxsheet/    renders sprite sheets: `swift run foxsheet out.png [compare]`
```

About 30 times a second the app reads on-screen window frames with `CGWindowListCopyWindowInfo` (no Screen Recording permission is needed for frames) and rebuilds the walkable world. The fox is a tiny transparent window that only takes clicks on her own pixels.

```sh
swift test
```

## License

MIT
