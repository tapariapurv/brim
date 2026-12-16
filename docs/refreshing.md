# Refreshing

Brim refreshes every account every 5 minutes. There is no setting for the interval.

## When data updates

| Trigger | What refreshes |
| --- | --- |
| Launch | Accounts whose saved values are 5 minutes old or more |
| Every 5 minutes | Every account. A pass missed during sleep runs on wake |
| Adding an account | That account |
| **⌘R**, or clicking **Next update in …** | Every account, skipping the cache and the wait after a failure |
| An account's **Refresh** menu item | Its accounts, like ⌘R |
| Claiming a rate-limit reset | That account |
| Launch, opening Accounts, and hourly | Each [CLIProxyAPI hub](cliproxyapi.md#staying-in-sync)'s login list |
| Replacing a hub's management key | Every account from that hub |

A wait a provider asked for (HTTP 429) holds even for ⌘R. Accounts fetch in parallel.

## Caching

Usage is read on every refresh. These reads happen at most once an hour, and on ⌘R:

- The plan name, and Cursor's membership.
- ChatGPT's reset credits. The count still updates every refresh.
- Claude's reset grants. ⌘R rereads them only after 15 minutes. If Anthropic can't be reached, the
  last count stays and Brim tries again after 15 minutes.

Usage history:

- [Cursor](providers.md#cursor) reads today and yesterday every refresh, and each older day until
  one read of it succeeds.
- [Ollama](providers.md#ollama) and [ChatGPT](providers.md#chatgpt) read it hourly, at the start
  of a UTC day, and on ⌘R.

The last values are saved on disk and shown at launch. They stay fresh for 5 minutes, across a
relaunch too.

## When a fetch fails

A failed refresh keeps the last good values. The account shows under **Needs Attention** in
Priority, and **Fix** opens its page with the reason. The next successful refresh clears the error.

An account that failed waits before the next try:

- 5 minutes, doubling with each failure in a row, up to an hour.
- One request an hour if its key or sign-in keeps being refused.
- No extra wait if it never reached the provider, such as with no internet.
- A manual refresh skips the wait.

When a provider rate-limits Brim (HTTP 429, or GitHub's HTTP 403), the account waits as long as
`Retry-After` asks, up to an hour, or on the doubling schedule. Claude's wait covers every card
signed in to the same Anthropic login, and survives a relaunch.

An account that doesn't answer within two minutes shows "Refresh timed out after 120s" and is tried
again on a later pass.

Values more than two refresh cycles old get a clock next to the account's name, and the
[`brim` command](cli.md) marks them `"stale": true`.

## Expired sign-ins

OAuth accounts renew their sign-in 5 minutes before it expires. Cursor renews in the last 7 days of
its 60-day token. If Claude, ChatGPT, Grok, or Antigravity refuses the token anyway (HTTP 401),
Brim renews once and retries.

If the provider still refuses the token or refuses the renewal, the warning says the sign-in
expired. Use **Sign In Again…** on the account's page.

Other renewal failures, such as an outage, a rate limit, or no connection, don't mean the sign-in
expired. The account keeps its current token while it works and retries the renewal on the next
pass. Once the token expires, the refresh fails like any [failed fetch](#when-a-fetch-fails).

## Brim

The interval is yours to set in Settings > General. Claude reads are spaced and capped, and can come from the Claude Code Live Feed instead. See the [README](../README.md#claude-refreshes).

## Local logs

Claude Code's `~/.claude/projects`, Codex's `~/.codex/sessions` and OpenCode's `~/.local/share/opencode/opencode.db` (its messages only, never its credentials) give Brim tokens by model, and Codex's also give its limits. Claude's limits need the Live Feed. OpenCode's logs have no limits, only tokens and the cost it recorded.

- A provider with no signed-in account gets a card labelled Local. The first read of a large log folder can take a while; later reads only open changed files.
- When a signed-in read fails, Brim shows the logs' limits and says so on the account. An expired Claude sign-in isn't flagged while the logs fill the card, so signing in again stays optional.
- A Local card with no use in the last 30 days says so.
- Costs marked `est.` are tokens at LiteLLM's public API rates, refreshed daily to `~/.brim/model-prices.json`. Claude models it doesn't list, such as retired ones, use built-in prices; any other model it doesn't list counts toward tokens only.
- **Local Only** for a provider in Settings → General → Local Tracking reads just its logs. A signed-in account stays saved and comes back when you turn this off.
- **Remove Account…** on a Local card removes it. Turning on **Local Only** for that provider brings it back.
- Turn all of this off with **Use Local Logs** in the same section.
