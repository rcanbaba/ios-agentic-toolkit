# Workflow: Sign in with Apple for Websites

**Status:** implemented, derived from a real setup · **Skill:** [`sign-in-with-apple-web`](../../skills/sign-in-with-apple-web/SKILL.md)

Sets up Sign in with Apple for one or more websites in the Apple Developer
portal: a primary App ID, a Services ID (the site's `client_id`) and a key
for each site, with domains and return URLs that match what the web app
actually sends. An account admin does the clicks; the agent plans, checks
each screen from screenshots, and writes a handoff for each web team.

## Why

Web teams ask for an "Apple client ID", and the answer sits in the iOS
team's Apple Developer account, in a part of the portal that iOS work
rarely touches. Done once in a while, it goes wrong in ways that show up
late:

- **Opaque failures.** A Services ID under the wrong primary App ID, or a
  return URL that differs by a trailing slash or `www`, surfaces only when
  the web team tests, as `invalid_client` or an invalid `redirect_uri`.
- **Permanent names.** Bundle IDs and Services IDs cannot be renamed or
  registered again after deletion.
- **One-time keys.** The `.p8` downloads once. An existing key whose file
  nobody holds cannot be reused.
- **Grouping is visible to users.** Apple shows the primary app's icon,
  terms and privacy policy at first sign-in and in the user's Apple Account
  settings, so grouping a site under another brand's app shows up for users.

## Architecture

```mermaid
flowchart TD
    IN["Sites: brands · domains<br/>web app repo or web team"] --> E["See what exists<br/>Team ID · keys and their primary App IDs · Services IDs"]
    E --> P["Plan per site<br/>grouping · identifiers · domains ·<br/>Return URLs from the code's redirect URI"]
    P --> H{"Human approves"}
    H -- changes --> P
    H -- approve --> A["App ID"]
    A --> S["Services ID + web configuration"]
    S --> CS{"Confirm screen matches the plan?"}
    CS -- no --> S
    CS -- yes --> K["Key → download .p8 once → secret store"]
    K --> CK{"Services ID under the key's<br/>Grouped App IDs?"}
    CK -- no --> S
    CK -- yes --> HO["Handoff per site<br/>client_id · Team ID · Key ID · Return URLs"]
```

## Deterministic vs agentic responsibilities

| Responsibility | Approach |
|---|---|
| Clicks in the portal, key download, storing the `.p8` | **Human** (Account Holder or Admin) |
| Grouping and brand names | Agent proposes, **human** decides |
| The redirect URI the web app sends | Read from the web app's code, or asked from the web team as an exact string |
| Return URLs and domains | **Deterministic** rules applied to the redirect URI and the hosts that serve the page |
| Each registered item matches the plan | **Agent**, from screenshots of the confirm and Configure Key screens |
| Services ID saved under the key's primary App ID | **Deterministic**, shown by the portal: the Services ID listed under the key's Grouped App IDs |

## Usage

```
/ios-agentic-toolkit:sign-in-with-apple-web three sites, one brand each: brand-a.example, brand-b.example, brand-c.example
```

The skill starts by asking for screenshots of the Keys list and of
Identifiers filtered to Services IDs, then proposes a plan like this one
(synthetic values):

| Site | App ID (primary) | Services ID (`client_id`) | Domains | Return URLs |
|---|---|---|---|---|
| Brand A | `com.example.branda` | `com.example.branda.web` | `brand-a.example, www.brand-a.example` | `https://brand-a.example, https://www.brand-a.example` |

and ends with one handoff block per site:

```
Name: BrandA Sign in with Apple
Key ID: ABCDE12345
Services: Sign in with Apple
Team ID: A1B2C3D4E5
client_id: com.example.branda.web
Return URLs: https://brand-a.example, https://www.brand-a.example
.p8 file: via the team's secret store
```

## Design decisions

- **The human clicks, the agent checks.** Creating keys needs the Account
  Holder or Admin role, and the key's one-time download must land with a
  person who files it. The Services ID's web configuration and the key
  download happen in the portal. The agent's value is the plan and the
  check of each screen, not driving the browser.
- **One primary App ID and key per brand.** Grouping is what users see at
  sign-in and in their Apple Account settings. One key across brands would
  save a few clicks and tie every site's login to one credential.
- **One Services ID per site.** Each site keeps its own domains, return
  URLs and `client_id`, and one can change or go away without touching
  the others.
- **Return URLs come from the code.** The redirect URI is a string in the
  web app. Reading it decides the trailing slash, the `www` origin and
  whether the target must accept a POST; guessing a callback path does not.
- **The `.p8` never passes through the agent.** The skill names where it
  goes and checks it is filed with its Key ID; it never reads it.
- **No script yet.** The plan has a handful of fields per site, and the
  checks that matter are on portal screens. A validator for the plan
  (identifier format, scheme-less domains, `https` return URLs whose hosts
  are registered domains) is the first candidate once a real run gets one
  of these wrong.

## Lessons from real use

| Observed in a real run | Change |
|---|---|
| The account had a Sign in with Apple key but no Services ID; the key was tied to a mobile app's primary App ID | Step 1 opens each key to read its primary App ID and lists Services IDs separately before planning |
| The first plan grouped all sites under that app; the sites were separate brands, so users would have seen another app at sign-in | One primary App ID and key per brand; group under an app only for the same brand |
| The web app sent `window.location.origin` as its redirect URI | Return URLs are read from the code: bare origins, no trailing slash, the `www` origin included |
| The key's Configure screen listing the site's Services ID under Grouped App IDs was the one screen that proved the Services ID was saved under the right primary | It is the check after each key |
| Three keys downloaded in one session | Each `.p8` is renamed with its brand and Key ID on download |
