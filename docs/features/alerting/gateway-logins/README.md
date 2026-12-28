---
description: The red dot and the dropdown card that tell you an ay-gateway login is broken, read from the login watcher's status file. Use when the dot shows, never shows, or the card says the watcher is not reporting.
---

# Gateway logins

An ay-gateway login can break without anything in ay-bar going red: a
refresh token is revoked, an account is signed out, the gateway answers
`503 auth_unavailable`. A separate login watcher checks every login every few
minutes and writes what it found to:

```
~/Library/Application Support/ay-watch/status.json
```

ay-bar reads that file every 30 seconds. When a login in it breaks, ay-bar also
reads the limits of that account, as a refresh does, to see whether
[its plan ended](#a-plan-that-ended). It asks for nothing else.

## What you see

- **A red dot** after the menu bar readout while any login is `failing`,
  `dead` or `error`. The tooltip names the broken logins.
- **A red card** at the top of the dropdown, one row per broken login: its
  name, the reason, since what time, and the command that fixes it with a copy
  button.
- **A grey line**, *Login watch not reporting since …*, when the file is more
  than 20 minutes old. The watcher has stopped, so nothing is marked broken
  until it writes again.
- **Nothing** when every login is fine, or when there is no file at all.

With **Hide account emails** on, email addresses in login names and reasons
are masked, in the dropdown and in the tooltip.

## A plan that ended

The watcher tries each gateway pin and sees the same `503` for a login that is
signed out and for one [whose plan ended](../../../providers/claude/README.md#a-plan-that-ended).
When the card of the account that the pin reaches says *Plan ended*, ay-bar
leaves it out of the red card, the menu bar and its notifications, because
signing in again would not help. Other broken logins stay, with their commands.

- The watcher names its check `probe:` and the pin's name, and ay-bar knows an
  account by the pin that reaches it alone. When the names differ, the login
  stays in the red card.
- Between refreshes only the accounts in the menu bar are read, so ay-bar reads
  this one before it calls the login broken, and waits up to two minutes for it.
- While the card says *Plan ended*, the account is read again with every report
  of the watcher. A login that is broken for another reason comes back as soon
  as ay-gateway gives that reason.
- Once the plan works again, a watcher report from before that is ignored.
- The watcher sends notifications of its own. ay-bar can't hold those back.

## Gotchas

- **The dot stays after a fix**: the file only changes at the watcher's next
  check, a few minutes later.
- **Never anything**: the file is missing. ay-bar stays silent on purpose;
  start the watcher.
