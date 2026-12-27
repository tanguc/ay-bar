---
description: Venice's definition, balance mapping, settings, key lookup and usage history. Use when changing its connection.
---

# Venice: design

`Modules/Providers/Resources/Providers/venice.json` runs on the generic [engine](../../architecture/ENGINE_DESIGN.md); no Swift names Venice.

## Source

`GET https://api.venice.ai/api/v1/api_keys/rate_limits` with `Authorization: Bearer <key>` and `Accept: application/json`. The part of the answer that counts:

```json
{"data": {"accessPermitted": true, "apiTier": {"id": "paid", "isCharged": true}, "balances": {"USD": 9.95, "DIEM": 0, "BUNDLED_CREDITS": 0}, "rateLimits": []}}
```

- `balances.USD`: the prepaid dollars left.
- `balances.DIEM`, `balances.BUNDLED_CREDITS`: other kinds of credit, not shown.
- `rateLimits`: requests and tokens per minute of each model, not shown.

The endpoint is read-only and asks no model. `GET /billing/balance` has the balance too, but refuses an inference key: it needs an admin key. A refused key is *Authentication required*, a 429 is a rate limit, any other non-2xx is "HTTP error: N".

## Mapping

`balances.USD` maps to `left: { money }` with **no ceiling**, so the card shows dollars and no percentage, and the balance never sets a status colour. An answer without `balances.USD` fails at the mapping step.

## As data

| Setting | Kind · scope | Kept at | Used as |
|---|---|---|---|
| `apiKey` | secret · account | vault `provider.venice.apiKey` | `{"setting": "apiKey"}` |
| `authEnvVar` | text, default `VENICE_API_KEY` · provider | `venice.authEnvVar` | `{"environment": "{{setting.authEnvVar}}"}` |
| `keyFile` | text, default `~/.config/aybar/venice.json` · provider | `venice.keyFile` | `{"jsonFile": {"path": "{{setting.keyFile}}", "token": "$.api_key"}}` |

The default login looks in the environment variable, then the key file, then its saved key. An added account's lookup keeps only the account-scope `apiKey` setting: the variable and the key file are this Mac's, so an added account can't read them.

## Usage history

The [gateway](../../../README.md#configuration) counts what it sends. The definition's `usageHistory` names the host, `api.venice.ai`, and not one account: the gateway's id for an API key hashes the key, so a new key is a new account. ay-bar asks the gateway which accounts go to that host and shows them together.
