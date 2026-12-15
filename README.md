# QueuePop

**Get a notification on your phone the moment your battleground queue pops.**

**TL;DR:** Queue up, go make a sandwich. When the *Enter Battle* popup appears, your phone buzzes through ntfy, Telegram, Discord, Pushover or any webhook. Walk back and click Enter.

---

## Features

📱 **Alerts on any device.** iPhone, Android, desktop, smartwatch: whatever runs ntfy, Telegram, Discord or Pushover. Turn on one service or all five.

⚔️ **Every battleground, every queue.** Alterac Valley, Warsong Gulch, Arathi Basin, arenas and anything new. QueuePop follows the game's own queue status, not a list of maps, and handles several queues at once.

⏰ **A second nudge.** If the popup is still up after 45 seconds, you get a reminder before it expires.

🔌 **Disconnect warnings.** If your queue disappears without popping (a disconnect, a crash, WoW closing), you hear about that too, so you're not waiting on a queue that's already gone.

🙈 **Out of sight.** The addon shows nothing but two 8-pixel squares in the very corner of your screen, and only while you're queued. They stay up when you hide the UI with Alt-Z.

🛡️ **Hands off the game.** The companion only looks at those two pixels. It reads no game memory, sends no key presses or clicks, and changes no game files. It can't accept the queue for you: you still click Enter yourself.

---

## Why there's a companion app

WoW addons can't connect to the internet, so an addon alone can't reach your phone. QueuePop has two parts:

1. **The QueuePop addon** (this download) shows a tiny colour code in the top-left corner of the screen while you're queued, and a different code when the queue pops.
2. **The QueuePop Watcher**, a small free script for Windows, reads that code once a second and sends the notification.

The watcher is open source (MIT) and plain PowerShell, so there's nothing to install and you can read every line. Download it from [GitHub Releases](https://github.com/kdim953/QueuePop/releases/latest).

---

## Getting Started

1. Install the QueuePop addon and restart WoW.
2. Download **QueuePop-Watcher** from [GitHub Releases](https://github.com/kdim953/QueuePop/releases/latest) and unzip it anywhere.
3. Run `QueuePop.bat` once. It creates `QueuePop.config.json` next to itself.
4. Open that file, set `"enabled": true` on the services you want, and fill in their keys (see below).
5. Run `QueuePop.bat -Test`. Your phone should buzz.
6. Run `QueuePop.bat`, leave it open, and queue up. Type `/qpop test` in game to fake a pop for 15 seconds.

---

## Notification Services

| Service | Cost | Setup |
| --- | --- | --- |
| **[ntfy](https://ntfy.sh)** | Free, no account | Make up a long, hard-to-guess `topic` name and subscribe to it in the ntfy app. Self-hosters can set `server` and `token`. |
| **Telegram** | Free | Message [@BotFather](https://t.me/BotFather), send `/newbot`, and paste the token into `botToken`. Send your new bot any message, then run `QueuePop.bat -FindTelegramChat` to get your `chatId`. |
| **Discord** | Free | Server Settings → Integrations → Webhooks → New Webhook → Copy URL, into `webhookUrl`. Optional `mention` (e.g. `<@your-user-id>`) pings you on pops. |
| **[Pushover](https://pushover.net)** | One-time purchase after a free trial | Your User Key goes in `user`. Create an application under *Your Applications* for the `token`. `"priority": 2` repeats the alert until you acknowledge it. |
| **Webhook** | — | Any `url` that accepts a JSON POST of `title`, `message`, `priority` and `event`. [Gotify](https://gotify.net) and Home Assistant work as-is. |

Pop alerts and reminders are sent as urgent. "Queue dropped" alerts are sent quietly.

---

## What You'll Get

| When | Alert |
| --- | --- |
| The queue pops | **Queue popped!** |
| The popup is still up after 45 s | **Queue still waiting** |
| You were queued, and the queue has been gone 30 s with no pop | **Queue dropped** |
| WoW closes while you're queued | **WoW closed** |

---

## Watcher Settings

Everything lives in `QueuePop.config.json`:

| Setting | Default | What it does |
| --- | --- | --- |
| `reminderSeconds` | `45` | When to send the reminder. `0` turns it off. |
| `notifyOnDrop` | `true` | Send the "Queue dropped" and "WoW closed" alerts. |
| `dropGraceSeconds` | `30` | How long the queue must be gone before "dropped" (so loading screens don't count). |
| `pollSeconds` | `1` | How often to check the screen. |

Your keys stay in that file on your PC. Don't share it.

---

## Commands

| Command | What it does |
| --- | --- |
| `/qpop` or `/queuepop` | Show the current queue state |
| `/qpop test` | Fake a queue pop for 15 seconds to test the watcher |

| Watcher | What it does |
| --- | --- |
| `QueuePop.bat` | Watch and notify (Ctrl+C or close the window to stop) |
| `QueuePop.bat -Test` | Send a test alert through every enabled service |
| `QueuePop.bat -Probe` | Print what the watcher sees every second, for troubleshooting |
| `QueuePop.bat -FindTelegramChat` | List the chat IDs your Telegram bot has seen |

---

## Good to Know

- **WoW has to be on screen.** Any monitor, any resolution, windowed or fullscreen-windowed, but not minimised and not covered at its top-left corner. The watcher tells you when it can't see WoW instead of guessing.
- **Windows only for now.** The addon works anywhere. The watcher needs Windows 10 or 11.
- **Dungeon finder queues aren't covered**, only battlegrounds and arenas.

---

## Compatibility

🟢 **WoW Forever**: tested
🟡 **Midnight (Retail), Classic Era, TBC Anniversary and MoP Classic**: the addon uses only the standard battleground queue API, so it should work, but it hasn't been tested on these yet. Reports welcome!

---

## Feedback & Source

Bugs and suggestions are welcome on [GitHub](https://github.com/kdim953/QueuePop/issues). The addon and the watcher are MIT licensed.

*Go grab a snack. We'll call you.* 📣
