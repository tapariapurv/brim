# Brim

A native macOS menu-bar app for your AI usage limits, in Liquid Glass.

> **Brim is an unofficial fork of [OpenUsage](https://github.com/robinebers/openusage) by Robin Ebers.** Nearly all of the app, its providers and its architecture come from that project. Brim isn't affiliated with or endorsed by OpenUsage. As [its trademark policy](TRADEMARK.md) requires, this fork has its own name and logo. Internal Swift modules keep the `OpenUsage` name so upstream changes stay easy to merge.

![Brim's panel](assets/brim-panel.png)

## Download

[Download Brim.dmg](https://github.com/tapariapurv/brim/releases/latest/download/Brim.dmg) or visit [the website](https://tapariapurv.github.io/brim/). Requires macOS 26.

Brim isn't notarized yet. The first time you open it, macOS says it can't verify it: choose Done, then go to System Settings > Privacy & Security and choose Open Anyway.

## What Brim changes

- **Liquid Glass throughout.** Requires macOS 26 or later.
- **Backgrounds.** Liquid Fill (rises with your most-used limit), Aurora, Sunset or None, in Settings > General.
- **Your refresh interval.** 1 minute to 1 hour, in Settings > General.
- **Fewer blocked Claude refreshes.** See below.
- **OpenUsage's look, refined.** Thick pill bars on a near-solid panel, with animated levels.
- **Cost estimates.** Today, yesterday and 30 days for Claude and ChatGPT, from your local logs at [LiteLLM's public API rates](https://github.com/BerriAI/litellm). They show what the same tokens would cost on the API, not what you pay on a plan, and are marked `est.`
- **No sign-in needed.** Without an account, Brim reads Claude Code's, Codex's and OpenCode's local logs. A signed-in account stays the main source, and the logs step in when its read fails. An expired Claude sign-in isn't flagged while Claude Code's data fills the card. Set a provider to **Local Only** to use just its logs. Removing a provider's Local card or last account stops its logs too, until you turn on Local Only.
- **Automatic updates.** Brim checks for new releases itself and installs them when you quit or restart it.
- **Your menu bar.** Choose any metrics in Settings > General > Menu Bar Items, or right-click a metric.
- **No analytics and no auto-updates.** Brim sends nothing to the original project. Update by rebuilding.
- **[Raycast extension](raycast/).** Type `cc` in Raycast to open your limits, with current, average and estimated usage.

## Claude refreshes

Anthropic allows about 30 usage requests an hour per account, shared with Claude Code and any other monitor. Brim stays under that rather than around it:

- Refresh sends one request instead of three.
- Requests are at least a minute apart when you press Refresh, 5 minutes on a schedule, and capped at 20 an hour. A press inside those limits keeps the last reading.
- If Anthropic still pauses checks, Brim keeps showing the last reading and when it will check next.

**Claude Code Live Feed** (Settings > General) goes further: it adds a status line to Claude Code that saves your 5-hour and weekly limits to `~/.brim/claude-feed.json`, with no request to Anthropic. It updates while you use Claude Code in the terminal, and the API is then read about every 30 minutes for the other rows. Use it with one Claude login in Brim, the same one Claude Code uses. It won't replace a status line you already have, and it backs up `settings.json` to `settings.json.brim-backup` first.

## Raycast

The [Brim](raycast/) extension shows the same limits in Raycast. Type `cc` to open it, or add its widgets to Root Search.

## Building

```sh
swift build
script/test_quiet.sh
./script/build_and_run.sh
```

The app is staged at `dist/Brim.app`. See [docs/](docs/) for behavior and architecture.

## License

[MIT](LICENSE), keeping the original copyright of Robin Ebers. The OpenUsage name and logo aren't covered; see [TRADEMARK.md](TRADEMARK.md).
