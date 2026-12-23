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
- **Has a friend (optional).** Turn on *Sunny, the yellow fox* in the menu (or `fox friend on`) and she moves in. See [Two foxes](#two-foxes).
- **Talks for your agent.** Speech bubbles with buttons or a text field. Requests queue up, and answers come back as JSON. A message you never read goes to her mailbox.
- **Original pixel art, drawn in code.** Every pose comes from a small rig drawn at low resolution, then pixelated and outlined. There are two styles (cozy and flame) and adjustable pixel size.
- Menu bar only (no Dock icon). No dependencies. No special permissions needed.

<p align="center"><img src="docs/all-poses.png" width="420" alt="All poses"></p>

## Two foxes

<p align="center"><img src="docs/friends.png" alt="Kit and Sunny: a nose boop, play bows, leapfrog, tag, a chat, and a nap in the den"></p>

Kit can share her den with **Sunny**, a yellow fox. Each one still does her own thing: walks your windows, chases the cursor, can be petted, picked up and thrown. Every minute or two, when both are free, they do something together:

- **Say hi.** When they meet, they walk up to each other and boop noses with hearts.
- **Tag.** One play-bows and dashes off across your windows; the other gives chase. Whoever gets tagged becomes "it".
- **Leapfrog.** They face off, play-bow, and take turns jumping over each other.
- **Chat.** They sit nose to nose and trade little emotes.
- **Walk.** One leads a stroll to another window and the other trots behind, then they sit and enjoy the view.
- **Nap together.** Both go home and curl up nose to nose in the den. Wake one and the other wakes too.

When Kit runs an errand for your agent, Sunny tags along and sits next to her while she talks. Only Kit carries messages. Start a game from the menu (*Play together*) or with `fox play`.

## The garden and the den

Next to the den there's a little vegetable garden, and it's a game you can play for a minute at a time. Nothing dies, nothing is lost, missing a day costs nothing, and it never interrupts you.

<p align="center"><img src="docs/game.png" alt="The den as a burrow, cottage and treehouse, postcards from trips, the garden with a visiting badger, and the icons"></p>

Click the basket to open the panel. Every part of it is also in the menu bar menu.

- **Today.** Three small wishes from the foxes, with coins for each and a bonus for all three. Ones you finish but forget to collect are paid overnight.
- **Garden.** Click an empty plot and choose a seed. Crops take from 30 minutes (radish, always free) to a day, and keep growing while the app is closed. When the foxes have nothing else to do they water and harvest, or you can click a plot yourself.
- **Den.** Build the burrow up into a **cottage** and then a **treehouse**. It has up to six spots, with two furnishings to choose from for each. A comfier den means better naps and more guests.
- **Trips.** Pack a snack and a fox goes off for half an hour to four hours, then brings back a postcard, a souvenir and coins. A lucky charm decides where. If your agent needs Kit while she's away, she pops back to deliver the message and then carries on.
- **Shop.** Seeds, plots, clothes, furnishings, and upgrades that help: compost, a sprinkler, a beehive, a bird bath.
- **Bag.** Give treats, sell goods, and choose who wears what.
- **Album.** Six postcards, twelve souvenirs, eight garden guests and sixteen stickers. Guests come for different things (an owl wants a lantern and the night, a frog wants rain). Click one to say hello. After three visits it leaves a keepsake.

**Focus together** (15, 25 or 50 minutes): the foxes go home and nap while you work, with the time left in the menu bar. When it's over Kit brings you coins and maybe a seed. Messages from your agent still come through, and `fox status` reports `quiet` so agents know to hold back.

They also have needs (food, energy, fun and love) that change what they do: a hungry fox gets a snack from the pantry, a tired one naps, a lonely one sits near your cursor. Seasons follow the calendar, showers water everything (the weather is make-believe, nothing is looked up online), and a crow sits on your plants until a fox chases it off.

Your agent's errands always come first. Turn the garden off with *Show the garden* in the menu. It's saved in `~/Library/Application Support/GladisFox/farm.json`.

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
fox friend on|off                          invite Sunny, the yellow fox, or say bye
fox play [greet|chase|leapfrog|chat|walk|nap]   the two foxes play together
fox farm [open [TAB]]                      the garden's state (open: show its panel)
fox focus [MINUTES|stop]                   focus time: the foxes nap while you work
fox plant CROP                             sow in the first free plot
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
defaults write io.github.chdominguez.gladisfox friendName "Sunny" # her friend's name
defaults write io.github.chdominguez.gladisfox style flame       # cozy (default) or flame
defaults write io.github.chdominguez.gladisfox pixelSize 3       # 2 (default), 3 or 4 points per pixel
defaults write io.github.chdominguez.gladisfox quietStart -int 23
defaults write io.github.chdominguez.gladisfox quietEnd -int 8
defaults write io.github.chdominguez.gladisfox southern -bool true # southern-hemisphere seasons
```

Restart the app after changing them.

## How it works

```
Sources/FoxCore/     pure logic, unit tested
  Sprites.swift      the rig, poses, den and icon; low-res rendering + outline pass
  World.swift        window/screen rects -> walkable platforms (with occlusion)
  Navigator.swift    route finding: walk, jump, climb, hang, drop
  Fox.swift          physics and behavior (play, naps, errands)
  Duo.swift          two foxes together: games, tagging along, napping side by side
  Farm.swift         the garden's rules and save file
  Adventures.swift   the den, trips, guests, wishes, stickers and focus time
  Weather.swift      seasons and showers, from the date alone
  Keeper.swift       chores for idle foxes, and visitors
  FarmArt.swift      beds, crops, clothes, tools and icons
  AdventureArt.swift the growing den, guests, postcards and menu icons
  Protocol.swift     JSON request/response shared by the app and the CLI
Sources/GladisFox/   the app: windows, frame loop, menu, bubbles, socket server
Sources/fox/         the CLI
Sources/foxsheet/    renders sprite sheets: `swift run foxsheet out.png [compare|friends|farm|game|sprites|icon]`
```

About 30 times a second the app reads on-screen window frames with `CGWindowListCopyWindowInfo` (no Screen Recording permission is needed for frames) and rebuilds the walkable world. The fox is a tiny transparent window that only takes clicks on her own pixels.

```sh
swift test
```

To try a change next to your own foxes, give it another folder: `FOX_HOME=/tmp/fox swift run GladisFox` (and `FOX_HOME=/tmp/fox swift run fox status`).

## License

MIT
