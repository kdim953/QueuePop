# Battleground Queue Pushover

Get a phone notification ([Pushover](https://pushover.net)) when your WoW battleground queue pops, so you can step away from the keyboard while you wait.

It has two parts:

- **Battleground Queue Pushover** (the addon) draws two tiny 8x8 px colour blocks in the top-left corner of the screen while you are queued, and a different pair when the *Enter / Leave Queue* popup is up. Nothing is shown otherwise.
- **QueueWatch** (a Windows PowerShell script) reads those pixels once a second and sends the push. It doesn't touch the game: no key presses, no memory reading, just two screen pixels.

It works with every battleground and with several queues at once, because it reads the client's battlefield queue status rather than any particular map. It doesn't cover dungeon finder queues.

## Install

1. Clone the repo into `World of Warcraft\<flavor>\Interface\AddOns\` (`git clone https://github.com/kdim953/Battleground-Queue-Pushover.git`). If you use Code > Download ZIP instead, rename the extracted folder from `Battleground-Queue-Pushover-main` to `Battleground-Queue-Pushover` so it matches the `.toc`.
2. Restart WoW (a new addon folder isn't picked up by `/reload`).
3. In pushover.net, copy your **User Key** (dashboard, top right) and create an application under **Your Applications** to get an **API Token**.
4. Run `Watcher\QueueWatch.bat` once. It creates `Watcher\QueueWatch.config.json`. Put your token and user key in it.
5. Run `QueueWatch.bat -Test` to send a test push.
6. Run `QueueWatch.bat` and leave it open while you queue. Type `/bgqp test` in game to fake a pop for 15 seconds.

## What it sends

| When | Push |
|---|---|
| The queue pops | "Battleground ready!" |
| The popup is still up after `reminderSeconds` (45) | a reminder (skipped at priority 2) |
| You were queued and the queue is gone for `dropGraceSeconds` (30) with no pop | "Queue dropped" (disconnect, crash or you left) |
| WoW closes while you're queued | "WoW closed" |

## Config (`QueueWatch.config.json`)

| Key | Default | Meaning |
|---|---|---|
| `pushoverToken`, `pushoverUser` | | your Pushover keys |
| `priority` | `1` | Pushover priority; `2` = emergency, repeats until you acknowledge it |
| `sound` | `""` | Pushover sound name, empty = your default |
| `reminderSeconds` | `45` | second push if the popup is still up; `0` = off |
| `notifyOnDrop` | `true` | send the "Queue dropped" / "WoW closed" pushes |
| `dropGraceSeconds` | `30` | how long the queue must be gone before "dropped" (covers loading screens) |
| `pollSeconds` | `1` | how often to read the screen |
| `processNames` | `Wow`, ... | WoW process names to look for |

## Limits

- WoW must be **on screen**: any monitor, any resolution, windowed or fullscreen-windowed, but not minimised and not covered at its top-left corner. QueueWatch reports when it can't see the window instead of guessing.
- Windows only for now. `QueueWatch.ps1 -Probe` prints what it reads every second if something doesn't work.
