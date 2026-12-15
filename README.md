# QueuePop

Get a notification on your phone, or any other device, the moment your WoW battleground queue pops, so you can step away while you wait.

QueuePop has two parts:

- **The addon** draws two tiny 8x8 px colour blocks in the top-left corner of the screen while you are queued, and a different pair when the *Enter / Leave Queue* popup is up. Nothing is shown otherwise.
- **The watcher** (`Watcher\QueuePop.ps1`, Windows) reads those pixels once a second and sends the notification. WoW addons can't reach the internet, so this companion is needed.

The watcher only reads two screen pixels. It reads no game memory, sends no key presses or clicks, and changes no game files. It can't accept the queue for you: you still click Enter yourself.

It works with every battleground and arena queue, and with several queues at once, because it reads the game's queue status rather than any particular map. Dungeon finder queues aren't covered.

## Install

1. Install the addon: clone this repo into `World of Warcraft\<flavor>\Interface\AddOns\` (`git clone https://github.com/kdim953/QueuePop.git`). If you use Code > Download ZIP instead, rename the extracted folder from `QueuePop-main` to `QueuePop`.
2. Restart WoW. A new addon folder isn't picked up by `/reload`.
3. Run `Watcher\QueuePop.bat` once. It creates `Watcher\QueuePop.config.json`.
4. In that file, set `"enabled": true` on one or more services and fill in their keys (see below).
5. Run `QueuePop.bat -Test` to send a test notification through every enabled service.
6. Run `QueuePop.bat` and leave it open while you queue. Type `/qpop test` in game to fake a pop for 15 seconds.

## Notification services

Turn on any mix. Each one works on iPhone, Android and desktop.

| Service | Cost | What to fill in |
|---|---|---|
| **[ntfy](https://ntfy.sh)** | free, no account | `topic`: make up a long, hard-to-guess name and subscribe to it in the ntfy app. `server` and `token` only if you self-host or use a protected topic. |
| **Telegram** | free | `botToken`: message [@BotFather](https://t.me/BotFather), send `/newbot`, copy the token. Send your new bot any message, then run `QueuePop.bat -FindTelegramChat` and copy the `chatId`. |
| **Discord** | free | `webhookUrl`: Server Settings > Integrations > Webhooks > New Webhook > Copy URL. Optional `mention`, e.g. `<@your-user-id>`, so pops ping you. |
| **[Pushover](https://pushover.net)** | one-time purchase per platform after a trial | `user`: your User Key (dashboard, top right). `token`: create an application under *Your Applications*. |
| **Webhook** | - | `url`: any endpoint that accepts a JSON POST of `title`, `message`, `priority` and `event`. A [Gotify](https://gotify.net) `/message?token=...` URL works as-is, and so does a Home Assistant webhook. |

Pop and reminder alerts are sent as urgent; "dropped" alerts are sent quietly.

Priority settings:

- `pushover.priority`: `1` (high, the default) or `2`. At `2` (emergency), the alert repeats until you acknowledge it.
- `ntfy.priority`: `5` (max, the default) down to `1`.

## What it sends

| When | Notification |
|---|---|
| The queue pops | "Queue popped!" |
| The popup is still up after `reminderSeconds` (45) | a reminder (`0` turns it off) |
| You were queued and the queue is gone for `dropGraceSeconds` (30) with no pop | "Queue dropped" (disconnect, crash or you left) |
| WoW closes while you're queued | "WoW closed" |

## Other settings

| Key | Default | Meaning |
|---|---|---|
| `notifyOnDrop` | `true` | send the "Queue dropped" / "WoW closed" alerts |
| `pollSeconds` | `1` | how often to read the screen |
| `processNames` | `Wow`, ... | WoW process names to look for |

`QueuePop.config.json` holds your keys. It's in `.gitignore`; don't share it.

## Limits

- WoW must be **on screen**: any monitor, any resolution, windowed or fullscreen-windowed, but not minimised and not covered at its top-left corner. The watcher reports when it can't see the window instead of guessing.
- The watcher is Windows only for now. If something doesn't work, `QueuePop.bat -Probe` prints what it reads every second.

## License

MIT
