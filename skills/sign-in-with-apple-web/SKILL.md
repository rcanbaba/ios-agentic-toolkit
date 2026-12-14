---
name: sign-in-with-apple-web
description: Guide an Apple Developer account admin through setting up Sign in with Apple for websites. Plans identifiers, domains and return URLs (return URLs taken from how the web app builds its redirect URI), walks through App ID → Services ID → key for each site in the Apple Developer portal while checking each screen, and writes a handoff for each web team (client_id, Team ID, Key ID, where the .p8 is). Never handles the .p8 contents. Use when the user needs Apple client IDs or Services IDs for a website or web app, asks how to add Sign in with Apple to a site, or asks what to configure in the Apple Developer portal for web login.
argument-hint: "[site names, domains, web app repo]"
allowed-tools: Read, Glob, Grep, Bash(curl -sI *)
---

# Sign in with Apple for websites

A website signs in with Apple through a **Services ID** (its `client_id`),
grouped under a **primary App ID**, with a **key** (`.p8`) that signs the
`client_secret`. The user, with the Account Holder or Admin role, does the
clicks in the Apple Developer portal (Certificates, Identifiers & Profiles).
This skill plans with them, checks each screen they show, and writes the
handoff. Workflow doc: `${CLAUDE_PLUGIN_ROOT}/docs/workflows/sign-in-with-apple-web.md`.

Input: $ARGUMENTS

## Rules

- **Never handle a private key.** Do not read, print, paste or commit a
  `.p8`. If the user pastes one, do not repeat it; tell them it belongs in
  the team's secret store, and to revoke it if it went anywhere shared.
- **Leave existing items alone.** Do not suggest revoking, deleting or
  reconfiguring a key, App ID or Services ID this task did not create. An
  existing key may back a mobile app's login.
- **Identifiers are permanent.** A bundle ID or Services ID cannot be
  renamed, and a deleted one cannot be registered again. Agree on the plan
  before anything is registered.
- Handoffs carry only non-secret values. The `.p8` travels only through the
  team's secret store.

## 1. See what exists

Ask for screenshots, or for the user to read out:

- **Team ID**: top right, next to the account name (also on Membership).
- **Keys** with Sign in with Apple. The list does not show what a key is
  tied to: open it, and **Enabled Services** shows
  `<TeamID>.<bundle id>`, its primary App ID. Note who created it. A grey
  Download button means its `.p8` was downloaded once and can only come
  from whoever holds it.
- **Services IDs**: Identifiers, then the filter at the top right set to
  "Services IDs". The left menu's **Services** page is something else
  (Maps, MusicKit, email relay settings).

A Sign in with Apple key with no Services ID means web login was never set
up. The key belongs to an app.

## 2. Plan

Settle these with the user and show the plan as one table per site:

- **Grouping.** Group sites under a primary App ID only when they are the
  same brand. Apple shows the primary app's icon, terms and privacy policy
  at first sign-in and in the user's Apple Account settings. Different
  brands each get a primary App ID (a bundle ID needs no real app) and a
  key of their own (a key is tied to one primary App ID). Group under an
  existing iOS app's App ID only when the site is that app's brand.
- **One Services ID per site**, even within one brand, so each site keeps
  its own domains, return URLs and `client_id`. Its Description names the
  site in Apple's UI: use the brand name.
- **Identifiers.** Reverse DNS with one prefix for all sites:
  `<prefix>.<brand>` for the App ID and `<prefix>.<brand>.web` for the
  Services ID (it cannot equal an App ID). Key names refuse `@ & * ' " - .`.
- **Domains.** Bare hosts, comma-separated, no scheme or path:
  `example.com, www.example.com`. Add `www` when that host serves the page
  itself rather than redirecting to the apex
  (`curl -sI https://www.example.com`), and any staging host where login
  will be tested.
- **Return URLs.** Each must equal the redirect URI the web app sends,
  character for character: a trailing `/`, `www` or the scheme makes it a
  different URL. `https` only. No `localhost` or IP addresses, so local
  testing needs a staging host or a tunnel. Take them from the code, not
  from a guess (grep the web app for `redirectURI`, `redirect_uri`,
  `AppleID.auth.init`), or ask the web team for the exact string.
  - `redirectURI: window.location.origin` sends the bare origin with no
    trailing slash: register one Return URL per origin the page is served
    from, `https://example.com, https://www.example.com`.
  - With `usePopup: true`, the result comes back to the page and the Return
    URL only has to be registered. In redirect mode with the name or email
    scope, Apple POSTs the result to the Return URL (`form_post`), so it
    must be an endpoint that accepts POST, not a static page.

Register nothing until the user approves the plan.

## 3. Register each site: App ID → Services ID → key

The order matters: the Services ID and the key both point at the App ID.
The user can run two sites side by side, one step at a time.

| Step | Where | Fields |
|---|---|---|
| App ID | Identifiers → + → App IDs → App | Description: brand · Bundle ID: Explicit, `<prefix>.<brand>` · Capabilities: Sign in with Apple, as a primary App ID → Register |
| Services ID | Identifiers → + → Services IDs | Description: brand · Identifier: `<prefix>.<brand>.web` → Register. Open it from the list, tick Sign in with Apple → **Configure**: Primary App ID, Domains, Return URLs → Next → Done → Continue → **Save** |
| Key | Keys → + | Key Name: `<Brand> Sign in with Apple` · Sign in with Apple → **Configure** → the same primary App ID → Save → Continue → Register → **Download** |

Check each from the user's screenshot:

- **Services ID, confirm screen:** Primary Bundle ID is the planned one;
  the domains and Return URLs are exactly the planned strings. Nothing is
  kept until **Save** on the Services ID page; leaving before it loses the
  configuration.
- **Key, Configure screen:** under **Grouped App IDs** the site's Services
  ID (`<prefix>.<brand>.web`) is listed. This is the proof that the
  Services ID was saved under the key's primary App ID. If it is missing,
  login fails with `invalid_client`: go back to the Services ID.
- **Key, download:** the `.p8` downloads once. Have the user rename it
  `<brand>_AuthKey_<KeyID>.p8`, put it in the secret store, and note the
  Key ID.

If the portal offers a verification file and a Verify button for a domain,
the file has to be served at
`https://<domain>/.well-known/apple-developer-domain-association.txt`
before Verify passes. In the real run the portal asked for none.

## 4. Hand off

One block per site, for its web team:

```
Name: <Brand> Sign in with Apple
Key ID: <Key ID>
Services: Sign in with Apple
Team ID: <Team ID>
client_id: <prefix>.<brand>.web
Return URLs: <as registered>
.p8 file: via <secret store>
```

Before calling it done, have the user confirm that each site's Services ID
appears under its key's Grouped App IDs, and that each `.p8` is filed with
its own Key ID. A `.p8` used with another site's Key ID fails as
`invalid_client`.

## What the web team does with it

For checking their questions and errors:

- **`client_secret`** is an ES256 JWT signed with the `.p8`. Header
  `kid` = Key ID. Claims `iss` = Team ID, `sub` = `client_id`,
  `aud` = `https://appleid.apple.com`, `iat`, and `exp` at most six months
  after `iat`. It has to be renewed before it expires.
- **`invalid_client`**: Team ID, Key ID, `.p8` and `client_id` do not
  belong together (the Services ID is not grouped under the key's primary
  App ID, or the key is another site's), or the `client_secret` is expired
  or malformed.
- **Invalid `redirect_uri`**: the redirect URI sent is not a registered
  Return URL, character for character.
- **Hidden emails**: users who hide their email arrive with an
  `@privaterelay.appleid.com` address. To email them, the sending domains
  and addresses must be registered under Services → Sign in with Apple for
  Email Communication. Login works without it.
