# MCP authorization for a remote Velo endpoint

Research for [#128](https://github.com/armandmgt/velo/issues/128) (map [#127](https://github.com/armandmgt/velo/issues/127)).
Question: what does Velo have to build so a rider can connect a remote MCP endpoint
(Streamable HTTP, served by the Rails app, e.g. `https://<host>/mcp`) from claude.ai, Claude
Desktop, Claude Code and ChatGPT, under the current MCP authorization spec?

Sources were read on 2026-12-08. Client behaviour changes fast; re-check the client docs
linked below before building.

## TL;DR

- **Spec version.** The current revision is **2026-07-28** (previous: 2025-11-25). It
  **deprecates Dynamic Client Registration** in favour of **Client ID Metadata Documents
  (CIMD)**, and adds a SHOULD for the RFC 9207 `iss` parameter on authorization responses.
- **CIMD alone covers all four clients.** claude.ai / Desktop / mobile, Claude Code and
  ChatGPT all use CIMD when the authorization server (AS) metadata advertises
  `client_id_metadata_document_supported: true` and lists `"none"` in
  `token_endpoint_auth_methods_supported`. Velo doesn't need a `/register` endpoint.
- **What Velo must serve:** a 401 with `WWW-Authenticate: Bearer resource_metadata=…`,
  protected resource metadata (RFC 9728), AS metadata (RFC 8414) with
  `code_challenge_methods_supported: ["S256"]`, an authorize + consent screen, a token
  endpoint (authorization_code + refresh_token, PKCE, rotation for public clients),
  audience binding to the `resource` (RFC 8707), and a CIMD fetcher that is safe against SSRF.
  Emit `iss` too: ChatGPT's CIMD redirect URI only works when the AS supports RFC 9207.
- **Static tokens:** Claude (custom connector "request headers" / API key, all plans) and
  Claude Code (`--header`) accept a fixed bearer. ChatGPT does not; it offers OAuth or no auth.
  A personal access token would therefore be a Claude-only shortcut, not a replacement for OAuth.
- **Rails:** **Doorkeeper 6.0** (currently `6.0.0.rc4`, 2026-11-23) now ships nearly the whole
  MCP AS feature set: RFC 8414 metadata, PKCE, RFC 8707, CIMD with SSRF guards, RFC 9207 `iss`,
  port-agnostic loopback redirects, refresh rotation. It's still a release candidate.
  rodauth-oauth has all of it as well but assumes Rodauth. Hand-rolling on `Session` is feasible
  and fits Velo's model best, but the CIMD fetcher and code/refresh handling are where the risk lies.
- **Fit with `Session`:** one `Session` row per grant ("connection") gives revocation for free:
  destroying the row kills the tokens, and the password reset's `sessions.destroy_all` already
  revokes them. The hand-rolled route does this natively. With Doorkeeper it needs a link from
  its token rows to a `Session` (or a parallel revocation path).

## 1. What the spec requires of Velo (2026-07-28)

Authorization is optional in MCP, but HTTP servers that do it "**SHOULD** conform". The
roles: `/mcp` is an OAuth 2.1 *resource server*. Velo is also its own *authorization
server*, which the spec allows ("It may be hosted with the resource server or a separate
entity"). [Authorization][spec-auth]

Revision history relevant to auth: 2025-03-26 introduced OAuth; 2025-06-18 split RS/AS and
added RFC 9728 + RFC 8707; 2025-11-25 added CIMD and the scope-selection rules; **2026-07-28**
deprecated DCR (PR #2858, kept for at least 12 months), added the RFC 9207 `iss` SHOULD, and made
the protocol stateless: no `initialize`, no `Mcp-Session-Id`, and a required
`Mcp-Method` header. [Changelog][spec-changelog]

### 1.1 Resource server (`/mcp`)

| Requirement | Level | Source |
| - | - | - |
| Implement RFC 9728 Protected Resource Metadata (PRM); it must list ≥1 `authorization_servers` | MUST | [Discovery][spec-discovery] |
| Advertise PRM via `WWW-Authenticate: Bearer resource_metadata="…"` on 401, **or** at a well-known URI (`/.well-known/oauth-protected-resource/mcp` first, then `/.well-known/oauth-protected-resource`) | MUST (one of) | [Discovery][spec-discovery] |
| Include `scope="…"` in the 401 challenge | SHOULD | [Authorization § Scope Selection][spec-auth] |
| Validate tokens per OAuth 2.1 §5.2; invalid or expired → 401 | MUST | [Authorization § Token Handling][spec-auth] |
| Accept only tokens issued **for this server** (audience = canonical URI, RFC 8707) | MUST | [Authorization][spec-auth], [Security][spec-sec] |
| No token passthrough; tokens never in query strings | MUST | [Authorization][spec-auth] |
| Insufficient scope → 403 with `error="insufficient_scope"`, `scope`, `resource_metadata` | SHOULD | [Authorization § Scope Challenge][spec-auth] |
| Don't put `offline_access` in the challenge or the PRM `scopes_supported` | SHOULD NOT | [Authorization § Refresh Tokens][spec-auth] |

The canonical URI is the most specific URI for the server, without a fragment, preferably
without a trailing slash: `https://velo.example/mcp`. The PRM `resource` must equal it.

**Claude is stricter than the spec** ([Claude auth docs][claude-auth]): sign-in starts only on
an HTTP **401** (a `WWW-Authenticate` on a 200, or a tool result with `isError`, does nothing).
Claude uses only the **first** `authorization_servers` entry. `resource` must equal the URL exactly
as the user typed it. Endpoints get 10 s (refresh: 30 s). A 403 only triggers re-auth when it
carries `error="insufficient_scope"`. Claude caches discovery documents globally for about 5 min.
([Lazy auth][claude-lazy])

### 1.2 Authorization server (Velo itself)

| Requirement | Level | Source |
| - | - | - |
| OAuth 2.1 for public and confidential clients | MUST | [Authorization][spec-auth] |
| Serve RFC 8414 metadata **or** OIDC Discovery. For issuer `https://velo.example` clients try `/.well-known/oauth-authorization-server` then `/.well-known/openid-configuration`. The `issuer` in the doc must equal the issuer used to build the URL | MUST | [Discovery][spec-discovery] |
| `code_challenge_methods_supported` containing `S256`. Clients **MUST refuse** to proceed if it's absent | MUST (effectively) | [Security § Authorization Code Protection][spec-sec] |
| Support CIMD | SHOULD | [Client Registration][spec-reg] |
| Support DCR (RFC 7591) | MAY, **deprecated** | [Client Registration][spec-reg] |
| Exact redirect URI matching against registered values | MUST | [Security § Open Redirection][spec-sec] |
| All AS endpoints over HTTPS; redirect URIs are `localhost` or HTTPS | MUST | [Security][spec-sec] |
| Short-lived access tokens | SHOULD | [Security § Token Theft][spec-sec] |
| **Rotate refresh tokens for public clients** | MUST | [Security § Token Theft][spec-sec] |
| `iss` in authorization responses + `authorization_response_iss_parameter_supported: true` | SHOULD (expected to become MUST) | [Authorization § Response Validation][spec-auth] |

**CIMD obligations on the AS** ([Client Registration][spec-reg], [Security § CIMD][spec-sec]):
fetch the `client_id` URL (SHOULD). Verify the document's `client_id` equals the URL exactly, that
it's valid JSON with `client_id`, `client_name`, `redirect_uris`, and that the requested
`redirect_uri` is in its list (MUST). Cache per HTTP headers (SHOULD). Guard the fetch against
SSRF (SHOULD). **Clearly display the redirect URI hostname** on consent (MUST), warn on
loopback-only redirect URIs (SHOULD). Domain allowlists are allowed (MAY). Claude adds: name the
**host of the `client_id` URL** on the consent screen, not the self-asserted `client_name`
([Lazy auth][claude-lazy]).

**Selection order clients follow** ([Client Registration][spec-reg]): pre-registered client →
CIMD (if `client_id_metadata_document_supported`) → DCR (if `registration_endpoint`) → ask the
user.

### 1.3 Resource indicators (RFC 8707)

Clients **MUST** send `resource=<canonical URI>` on both the authorization and the token
request, "regardless of whether authorization servers support it". The server **MUST**
check that the token was issued for it. For Velo, the AS and RS share a process, so it's enough
to record the `resource` on the grant and token, refuse any other value with `invalid_target`,
and check it on every `/mcp` request. ChatGPT explicitly sends `resource` on both requests and
expects it copied into `aud` ([OpenAI auth][openai-auth]).

## 2. What each client supports today

| | claude.ai / Desktop / mobile | Claude Code | ChatGPT |
| - | - | - | - |
| Where the OAuth flow runs | Anthropic cloud (egress `160.79.104.0/21`); Desktop and mobile share claude.ai's connector | Locally, loopback redirect | OpenAI cloud |
| CIMD | Yes. Uses it when AS advertises `client_id_metadata_document_supported` **and** `none` in `token_endpoint_auth_methods_supported`, otherwise falls back to DCR | Yes, `client_id=https://claude.ai/oauth/claude-code-client-metadata` | Yes, **preferred**: `client_id=https://chatgpt.com/oauth/client.json` |
| DCR | Yes (fallback; one new client per fresh connection) | Yes | Yes (one registration per connection) |
| Pre-registered client | Yes ("Your own OAuth client" field: client ID + optional secret) | Yes (`--client-id`, `--client-secret`, `--callback-port`) | Yes ("predefined OAuth client") |
| Redirect URI | `https://claude.ai/api/mcp/auth_callback` | `http://localhost:<any>/callback`, `http://127.0.0.1:<any>/callback` (port-agnostic match needed for both) | `https://chatgpt.com/connector_platform_oauth_redirect` when the AS supports RFC 9207 `iss`, otherwise `https://chatgpt.com/connector/oauth/{callback_id}` |
| PKCE S256 | Always sent; required | Required | Required; server "not supported" without `S256` in metadata |
| `resource` | Sent | Sent (spec MUST) | Sent on authorize + token |
| Refresh | Proactive (5 min before expiry) + on 401; expects `invalid_grant` for dead refresh tokens; rotation expected | Refreshes on 401 and retries once | Tokens "can expire or rotate normally" |
| Static bearer / PAT | **Yes**: "request headers" (`static_headers`) on Free, Pro, Max, Ultra, Team, Enterprise; send `Authorization: Bearer …` | **Yes**: `claude mcp add --transport http … --header "Authorization: Bearer …"` or `headersHelper` | **No**: OAuth, no auth, or mixed only. No custom API keys |
| Plan gating | Custom connectors on all plans (Free: one) | n/a | Custom MCP servers: Business and Enterprise/Edu, web only, per the help centre (a community post says the gate was widened; unverified) |

Sources: [Claude auth][claude-auth], [Claude remote MCP][claude-remote], [Claude lazy auth][claude-lazy],
[Claude Code MCP][cc-mcp], [OpenAI auth][openai-auth], [OpenAI developer mode][openai-devmode],
[OpenAI help][openai-help]. I fetched the CIMD documents themselves on 2026-12-08:

- Claude Code: `redirect_uris: ["http://localhost/callback","http://127.0.0.1/callback"]`,
  `grant_types: ["authorization_code","refresh_token"]`, `token_endpoint_auth_method: "none"`.
- ChatGPT: `redirect_uris: ["https://chatgpt.com/connector_platform_oauth_redirect"]`,
  `token_endpoint_auth_method: "private_key_jwt"`, `token_endpoint_auth_methods_supported:
  ["none","private_key_jwt"]`, `jwks_uri: https://chatgpt.com/oauth/jwks.json`. If Velo offers
  only `none`, ChatGPT authenticates as a public client with PKCE (see Doorkeeper #1962/#1997
  below). Its only redirect URI is the stable one, so **Velo must emit `iss`** (RFC 9207), or
  ChatGPT's CIMD sign-in can't use it.

The claude.ai CIMD URL isn't published in the docs read. It doesn't matter: the AS fetches whatever
`client_id` arrives.

**Takeaway.** One AS configuration serves all four clients:

```json
{
  "issuer": "https://velo.example",
  "authorization_endpoint": "https://velo.example/oauth/authorize",
  "token_endpoint": "https://velo.example/oauth/token",
  "revocation_endpoint": "https://velo.example/oauth/revoke",
  "response_types_supported": ["code"],
  "grant_types_supported": ["authorization_code", "refresh_token"],
  "code_challenge_methods_supported": ["S256"],
  "token_endpoint_auth_methods_supported": ["none"],
  "client_id_metadata_document_supported": true,
  "authorization_response_iss_parameter_supported": true,
  "scopes_supported": ["…velo scopes…", "offline_access"]
}
```

Plus PRM at `/.well-known/oauth-protected-resource/mcp` (and the root form):
`{"resource":"https://velo.example/mcp","authorization_servers":["https://velo.example"],"scopes_supported":[…],"bearer_methods_supported":["header"]}`.
Redirect URIs must be allowed for the claude.ai callback, ChatGPT's stable callback and loopback
on any port. With CIMD those come from the clients' own documents, so Velo has no per-client config.
DCR can be skipped. Add it only if a client without CIMD turns up; the spec now treats it as legacy.

## 3. Rails options for the authorization server

### 3.1 Doorkeeper 6.0 (`6.0.0.rc4`, 2026-11-23; stable line 5.9.10)

Doorkeeper's 6.0 line has added almost exactly the MCP feature set
([CHANGELOG][dk-changelog], [README][dk-readme]):

| Spec need | Doorkeeper 6.0 | Entry |
| - | - | - |
| RFC 8414 metadata at `/.well-known/oauth-authorization-server` (`issuer`, `custom_metadata`) | Built in | beta1 #1838 |
| `code_challenge_methods_supported` advertised; `force_pkce` for all clients | Built in (needs `doorkeeper:pkce` migration) | beta1 #1842, rc3 #1990 |
| RFC 8707 `resource` stored on grants and tokens, `invalid_target`, `aud` in introspection | `resource_indicator_validator` + `doorkeeper:resource_indicators` migration; `require_resource_indicator` on main (unreleased) | beta1 #1886, main #2013 |
| CIMD (`use_client_id_metadata_documents`, allowlist `allow_client_id_metadata_document`) | Built in; fetcher has timeout, byte budget, special-use-address refusal | rc3 #1956, #1973, #1975, #1997 |
| ChatGPT CIMD with `private_key_jwt` + `none` | Treated as public `none` client unless server offers `private_key_jwt` | rc3 #1962, rc4 #1998 |
| RFC 9207 `iss` + `authorization_response_iss_parameter_supported` | Built in when `issuer` is set | beta1 #1849 |
| Port-agnostic `http://localhost` loopback (Claude Code) | Built in | rc3 #1960 |
| Exact redirect matching | Built in (breaking change) | beta2 #1871 |
| Refresh rotation; reuse closes chain | `revoke_previous_refresh_token_on_use`; security fix in rc4 | rc4 GHSA-88xh-fgq2-m396 |
| Validate client before login | `validate_client_before_resource_owner_authentication` | rc1 #1910 |
| DCR (RFC 7591) | **Not in core.** `doorkeeper-openid_connect` 2.1.1 ships DCR | [OIDC README][dk-oidc] |
| RFC 9728 PRM | **Not provided.** Serve it from Velo (or the MCP Ruby SDK middleware) | — |

Caveats:
- RFC 8707 via Rack: repeated `resource=` keys collapse to the last value ([README][dk-readme]).
  MCP sends one value, so this is harmless.
- Velo would be on a release candidate. The rc2–rc4 security fixes show the code is moving fast.
- Doorkeeper keeps its own `oauth_applications` / `oauth_access_grants` / `oauth_access_tokens`
  tables, with `resource_owner_authenticator` reading Velo's cookie session. That sits beside
  `Session` rather than on it (see §4).

**Cost against the spec:** low. You configure options, generate migrations, write the consent view
(showing the client_id host and redirect host), add a PRM route, and add a `/mcp` bearer check
(`Doorkeeper::AccessToken.by_token` + resource check). The remaining work is integration, not
protocol.

### 3.2 rodauth-oauth (1.7.3, 2026-12-04)

Feature-complete for MCP: RFC 8414, PKCE, `oauth_resource_indicators`,
`oauth_dynamic_client_registration`, `oauth_client_id_metadata_document`, OIDC
([README][rodauth-oauth]). Rails support goes through `rodauth-rails`. A non-Rodauth setup is
possible but documented only in a blog post. No RFC 9728 PRM listed. **Cost:** Velo would bring
in Roda/Rodauth next to its Rails 8 hand-rolled `Authentication`. That's a second auth stack to
own, so it's hard to justify given Doorkeeper.

### 3.3 `mcp-auth` gem (0.6.1, 2026-10-06)

Claims RFC 7591/7636/8414/8707/9728 for Rails MCP servers ([rubygems][mcp-auth]). It's a
single-maintainer repo (4 stars), DCR-centred, and doesn't mention CIMD. **Not recommended** for
something holding riders' data.

### 3.4 Official MCP Ruby SDK (`mcp` 1.13.1, 2026-12-08)

This is the resource-server half, not an AS ([server authorization docs][mcp-ruby-auth]). It
covers 2026-07-28. `MCP::Server::OAuth::ProtectedResourceMetadata` +
`ProtectedResourceMetadataMiddleware` serve PRM. `StreamableHTTPTransport.new(token_verifier:,
required_scopes:, resource_metadata:)` emits correct 401/403 challenges. Any object with
`verify(token)` returning `MCP::Server::OAuth::AccessToken` can be the verifier (a custom
verifier must check the audience itself). It mounts in Rails (`mount transport => "/mcp"`) or
runs per request from a controller with `stateless: true`. It pairs with any of the AS options,
including hand-rolled. (Velo's Gemfile currently has only the dev-tool `rails-mcp-server` /
`fast-mcp`.)

### 3.5 Hand-rolled on `Session`

What you'd write, and the spec risk in each part:

| Piece | Effort | Risk |
| - | - | - |
| PRM + AS metadata (static JSON) | Trivial | Low |
| `/oauth/authorize`: validate client (CIMD) **before** login, show consent with client host + redirect host + loopback warning, issue code, append `iss` and `state` | Medium | Medium: open-redirect rules (only redirect once the client and redirect are validated) |
| CIMD fetcher: https only, `client_id` equality, JSON shape, redirect list, cache by headers, **SSRF guard** (resolve and refuse private/special-use IPs, no redirects, timeout, size cap) | Medium | **High**: this is the part Doorkeeper spent three RCs hardening (#1975, #1997) |
| Authorization code: single use, short TTL, bound to client_id, redirect_uri, PKCE challenge, resource, scopes. It needs server state (a table or Solid Cache entry) because single use can't be done with a stateless signed blob | Small | Medium |
| `/oauth/token`: form-urlencoded only; `authorization_code` (verify S256, redirect, client, resource) and `refresh_token` (rotation, `invalid_grant`) | Medium | Medium |
| Revocation endpoint (RFC 7009) | Small | Low (optional for these clients) |
| `/mcp` bearer check + resource check + 401/403 challenges | Small (or the MCP SDK) | Low |

**Cost:** about one focused feature's worth of code plus a solid request-spec suite. You get
the tightest fit with `Session` and nothing borrowed, but you own the security review of
CIMD and the token endpoint.

## 4. Fitting a grant onto `Session`

What exists ([session.rb](../../app/models/session.rb),
[NativeApiSession](../../app/models/concerns/native_api_session.rb),
[ServiceAccountSession](../../app/models/concerns/service_account_session.rb),
[Authentication](../../app/controllers/concerns/authentication.rb),
[ServiceAccountAuthentication](../../app/controllers/concerns/service_account_authentication.rb),
[ADR 0008](../adr/0008-native-json-is-served-by-the-html-controllers.md)):

- One `sessions` row per signed-in device (`user_id`, `ip_address`, `user_agent`,
  `service_account`). Bearer tokens are `generates_token_for` purposes (`:native_api`,
  `:service_account_api`) bound to the immutable `created_at`. They're never stored and
  last as long as the row. **Revocation = destroy the row.** `User has_many :sessions,
  dependent: :destroy`, and `PasswordsController#update` runs `@user.sessions.destroy_all`.
- `Authentication#resume_session` takes a bearer only when `request.format.json?` and only
  `:native_api`. It answers 401 with a bare `WWW-Authenticate: Bearer`, without
  `resource_metadata`.
- Purposes are already isolated: `find_by_native_api_token` refuses service-account rows, and
  service-account routes ignore native tokens.

### Option A: hand-rolled, a `Session` per connection (best fit)

- Add a kind to `sessions` (e.g. `mcp_connection`, alongside the `service_account` flag or
  replacing it with an enum), plus `oauth_client_id` (the CIMD URL), `client_name`, `scopes`,
  `refresh_generation` (integer) and `last_used_at`. A `McpConnectionSession` concern in the
  style of the existing two.
- **Access token:** `generates_token_for :mcp_access, expires_in: 1.hour { [created_at.to_i,
  refresh_generation] }`. It's short-lived, as the spec SHOULD asks, and stateless. The purpose
  name binds the audience; there's only one resource. Keep the `resource` on the row for
  completeness.
- **Refresh token:** `generates_token_for :mcp_refresh { [created_at.to_i, refresh_generation] }`.
  Redeeming it increments `refresh_generation`, which **invalidates the old refresh token and any
  outstanding access token at once**. That's rotation (spec MUST for public clients) with no
  token storage. Caveat: `TokenFor` can't tell a replayed old token from garbage, so reuse
  *detection* (revoke the whole connection on reuse, per OAuth 2.1) would need the generation
  also carried readably in the token, or a stored digest.
- **Revocation** follows the existing model. Settings list the rider's `mcp_connection`
  sessions ("Claude, connected 3 Dec, last used today") and *Disconnect* destroys the row.
  Password reset and account deletion already cover it.
- The `/mcp` controller does its own bearer lookup (`Session.find_by_token_for(:mcp_access, …)`,
  restricted to that kind) rather than going through `resume_session`. The MCP POST's `Accept`
  is `application/json, text/event-stream`, so tying it to the `format.json?` branch would be
  fragile, and a native token must never authorize `/mcp` (nor an MCP token the JSON
  endpoints). Its 401 adds `resource_metadata` and `scope`.

### Option B: Doorkeeper, with `Session` as the revocation anchor

- Doorkeeper owns clients, grants and tokens. A "connection" is Doorkeeper's
  `(application, resource_owner)` pair, which its `AuthorizedApplicationsController`
  already lists and revokes.
- To keep "every credential is a `Session`": create a `Session` (kind `mcp_connection`) in an
  authorization hook and store its id on the token. Doorkeeper's
  `custom_access_token_attributes` (≥ 5.7) adds columns copied from grant to token. `/mcp`
  then resolves `AccessToken.by_token` → `session_id` and refuses the request if the session is
  gone. Destroying the session (settings, password reset) must also revoke its Doorkeeper
  tokens (`after_destroy`), or the password-reset guarantee is silently lost.
- Simpler variant: skip the `Session` link and add a Doorkeeper-token revoke to
  `PasswordsController` and account deletion. That gives two revocation models, against the grain
  of ADR 0008's "one place per concern".

### Option C: personal access token (Claude-only stopgap)

A `Session` kind `mcp_pat` with `generates_token_for :mcp_pat`, created from settings and pasted
into Claude's "request headers" field or `claude mcp add --header`. It's nearly free given
the existing pattern and covers claude.ai/Desktop/Code. It **doesn't cover ChatGPT**, it's
long-lived and bearer-only, and it conflicts with #127's standing decision that connecting is
OAuth-based. At most a dev/testing aid.

## 5. Open points for the spec ticket

- **Doorkeeper RC vs hand-rolled.** Doorkeeper 6.0 removes the riskiest code (CIMD fetcher,
  token endpoint), at the cost of an RC dependency and a second token table. Hand-rolled keeps
  one credential model. A middle path: hand-roll on `Session`, but copy or port Doorkeeper's
  CIMD validation rules (#1975, #1997) and its test cases.
- **Scopes.** Read-only vs planned-route writes map naturally to two scopes (e.g. `read`,
  `routes:write`) with 403 step-up. Note that Claude asks for everything in `scopes_supported` when
  the 401 has no `scope`.
- **Client allowlist.** The spec allows domain trust policies. Accepting only `claude.ai` and
  `chatgpt.com` CIMD hosts at first would shrink the SSRF surface. Decide whether arbitrary
  clients (Cursor, etc.) are welcome.
- **Token lifetimes.** Access is about 1 h; refresh lives as long as the connection (rotated),
  with optional idle expiry from `last_used_at`.
- **Self-hosting.** Velo is self-hosted, so the issuer is each instance's base URL. Root
  well-known paths work. Each instance has to be reachable from Anthropic's and OpenAI's egress
  ranges for the web clients; Claude Code works against a private instance.

## Sources

- <https://modelcontextprotocol.io/specification/2026-07-28/basic/authorization> — MCP Authorization (2026-07-28)
- <https://modelcontextprotocol.io/specification/2026-07-28/basic/authorization/authorization-server-discovery>
- <https://modelcontextprotocol.io/specification/2026-07-28/basic/authorization/client-registration>
- <https://modelcontextprotocol.io/specification/2026-07-28/basic/authorization/security-considerations>
- <https://modelcontextprotocol.io/specification/2026-07-28/changelog>
- <https://claude.com/docs/connectors/building/authentication>
- <https://claude.com/docs/connectors/building/lazy-authentication>
- <https://claude.com/docs/connectors/custom/remote-mcp>
- <https://code.claude.com/docs/en/mcp>
- Claude Code CIMD: https://claude.ai/oauth/claude-code-client-metadata
- <https://developers.openai.com/apps-sdk/build/auth>
- <https://developers.openai.com/api/docs/guides/developer-mode>
- <https://help.openai.com/en/articles/12584461-developer-mode-apps-and-full-mcp-client-support-in-chatgpt>
- ChatGPT CIMD: https://chatgpt.com/oauth/client.json
- <https://github.com/doorkeeper-gem/doorkeeper/blob/main/CHANGELOG.md>
- <https://github.com/doorkeeper-gem/doorkeeper/blob/main/README.md>
- <https://github.com/doorkeeper-gem/doorkeeper-openid_connect>
- <https://gitlab.com/os85/rodauth-oauth>
- <https://rubygems.org/gems/mcp-auth>
- <https://ruby.sdk.modelcontextprotocol.io/server/authorization/>

[spec-auth]: https://modelcontextprotocol.io/specification/2026-07-28/basic/authorization
[spec-discovery]: https://modelcontextprotocol.io/specification/2026-07-28/basic/authorization/authorization-server-discovery
[spec-reg]: https://modelcontextprotocol.io/specification/2026-07-28/basic/authorization/client-registration
[spec-sec]: https://modelcontextprotocol.io/specification/2026-07-28/basic/authorization/security-considerations
[spec-changelog]: https://modelcontextprotocol.io/specification/2026-07-28/changelog
[claude-auth]: https://claude.com/docs/connectors/building/authentication
[claude-lazy]: https://claude.com/docs/connectors/building/lazy-authentication
[claude-remote]: https://claude.com/docs/connectors/custom/remote-mcp
[cc-mcp]: https://code.claude.com/docs/en/mcp
[openai-auth]: https://developers.openai.com/apps-sdk/build/auth
[openai-devmode]: https://developers.openai.com/api/docs/guides/developer-mode
[openai-help]: https://help.openai.com/en/articles/12584461-developer-mode-apps-and-full-mcp-client-support-in-chatgpt
[dk-changelog]: https://github.com/doorkeeper-gem/doorkeeper/blob/main/CHANGELOG.md
[dk-readme]: https://github.com/doorkeeper-gem/doorkeeper/blob/main/README.md
[dk-oidc]: https://github.com/doorkeeper-gem/doorkeeper-openid_connect
[rodauth-oauth]: https://gitlab.com/os85/rodauth-oauth
[mcp-auth]: https://rubygems.org/gems/mcp-auth
[mcp-ruby-auth]: https://ruby.sdk.modelcontextprotocol.io/server/authorization/
