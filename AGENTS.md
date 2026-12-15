# QueuePop: agent notes

- Repo: https://github.com/kdim953/QueuePop (the installed `AddOns\QueuePop` folder is the git checkout).
  Formerly QueueBeacon / Battleground-Queue-Pushover; GitHub redirects the old repo URL.
- Two parts: `Beacon.lua` paints two 8x8 px blocks at the screen's top-left (queued = blue|yellow,
  popped = magenta|cyan, otherwise hidden); `Watcher\QueuePop.ps1` reads them with GetPixel and
  sends alerts. Keep the colours identical in both files. Pure 0/1 channels only, so Gamma can't shift them.
- The watcher must never send input, click Enter or touch game memory: the owner wants it clearly
  on the notification side of Blizzard's third-party software rules. Notification only.
- Watcher: Windows PowerShell 5.1 (no Python on the owner's PC). Services: pushover, ntfy, telegram,
  discord, webhook; each is a `Required` field list plus a `Send` scriptblock in `$Services`.
  Old configs with top-level `pushoverToken`/`pushoverUser` still load (mapped to services.pushover).
- `Watcher\QueuePop.config.json` holds real keys and is gitignored. Never commit, print or upload it.
- README.md IS the store description (CurseForge gets it pasted; Wago imports it from GitHub).
  Keep it in step with features.
- Releases: `.github/workflows/release.yml` runs the BigWigs packager on any pushed tag. The addon zip
  excludes Watcher/Art (.pkgmeta); a separate QueuePop-Watcher-<tag>.zip goes on the GitHub Release,
  which the README links to. CurseForge upload needs `## X-Curse-Project-ID` in the .toc and the
  `CF_API_KEY` repo secret, which the owner manages (never handle the token). Manual "Run workflow" = dry run.
- Tested on WoW Forever only. The .toc lists Midnight (Retail), Classic Era, TBC Anniversary and MoP Classic too (basic API); treat them as untested. No other flavours: the owner plays only these five.
- Folder renames: WoW or a running watcher can hold the folder; move the contents instead.
- Wago Addons pulls GitHub Releases through its own webhook with "specify game versions" on, so it
  picks files by name: `QueuePop-<v>.zip` = Retail, `-mists`, `-bcc`, `-forever`, `-classic`. The
  workflow attaches those as renamed copies of the one addon zip (one .toc covers all five).
  Never add a Wago token / X-Wago-ID too, or releases upload twice.
