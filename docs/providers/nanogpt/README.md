---
description: Show your NanoGPT subscription's input-token and image quotas and your balance, using a NanoGPT API key from an environment variable, a key file or the Keychain. Use when setting up NanoGPT or when the connection test fails.
---

# NanoGPT

Shows what is left of your [NanoGPT](https://nano-gpt.com) subscription: input tokens for the week and images for the day, with their resets. Next to them is the balance that pays for models outside the subscription.

## Setup

1. Create an API key in your NanoGPT account.
2. Settings → Providers → NanoGPT → turn it on. It is **off by default**.
3. Give ay-bar the key in one of three ways, checked in this order:
   - **Environment variable:** the one named in **Environment variable** (default `NANOGPT_API_KEY`).
   - **Key file:** the JSON file named in **Key file** (default `~/.config/aybar/nanogpt.json`), with the key at `$.api_key`: `{"api_key": "..."}`. Keep it readable by you only (`chmod 600`).
   - **API key:** paste the key into **API key** and press **Save**. It is stored in the macOS Keychain.
4. Check it with **Test Connection** in **NanoGPT Configuration**.
5. A second NanoGPT account: **Accounts → Add Account** asks for that account's own API key.

## What it shows

- **Weekly:** the subscription's input tokens left this week, with the count used (*2K of 60M input tokens*).
- **Daily tokens:** the same for the day, only when your subscription has a daily limit.
- **Images:** the images left today.
- **Balance:** the dollars you can still spend. Charges that are still pending are named beside it.
- **Daily usage and cost:** today's tokens and cost, counted by ay-gateway for the requests it sent to `api.nano-gpt.com`. Only requests that go through the gateway are counted ([more](../../features/usage-history/daily-usage/README.md#usage-from-the-gateway)).

## Permissions

- The key is sent only to `api.nano-gpt.com`.
- An added account uses only its own saved key, never the environment variable or the key file.

## Gotchas

- **"No active subscription"** at 0%: the key works, but NanoGPT reports no running subscription. The balance still shows.
- **"Usage unknown right now"** at 0%: NanoGPT answered without that counter. ay-bar doesn't guess, so it shows nothing left until the next answer has it.
- **"Subscription used up: requests now spend the balance"** (or *are refused*) is what NanoGPT says it does with your next request.
- **No balance on the card:** it is read separately. When only that read fails, the quotas still show.
- **The environment variable must be in ay-bar's environment**, not only your shell profile. A variable exported in `~/.zshrc` isn't seen when the app starts from Finder or at login. Use the key file or paste the key instead.

## See also

[troubleshooting](../../troubleshooting.md) · [NanoGPT usage](https://nano-gpt.com/usage)
