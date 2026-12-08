# Research: serving MCP from Velo's Rails app

Ticket: #129 (map #127). Researched 2026-12-08 against primary sources: the gems' own
repos (README, `docs/`, CHANGELOG, source), the MCP specification, and the source of
Thruster and kamal-proxy. Versions are as of that date.

## Answer

Use the **official `mcp` gem** (modelcontextprotocol/ruby-sdk), in the **controller
pattern** with `stateless: true` and `serve_subscriptions_listen: false`, plus a custom
token verifier that looks up Velo's own OAuth access tokens.

- `fast-mcp` is ruled out: it only speaks protocol `2024-11-05` over the old HTTP+SSE
  transport, which the spec has deprecated, and its last release was in September 2025.
- Hand-rolling is possible but no longer small. The 2026-07-28 revision added
  header/body validation, a new error vocabulary and a sessionless lifecycle, and
  clients that are still on the 2025-11-25 `initialize` handshake also have to be
  served. The SDK does both eras and passes the conformance suite.
- Hosting points the same way. Puma here runs one process with 3 threads, and Thruster
  cuts any response at 30 s. So every MCP exchange should be one short POST answered
  with JSON. Don't hold a stream open.

## 1. The three options at a glance

| | `mcp` (official) | `fast-mcp` | Hand-rolled |
|---|---|---|---|
| Latest version | 1.13.1, released 2026-12-08 | 1.6.0, released 2025-09-28 | — |
| Protocol versions | 2026-07-28 (modern, sessionless) plus 2025-11-25, 2025-06-18, 2025-03-26, 2024-11-05 through the handshake | 2024-11-05 only | Whatever we write |
| HTTP transport | Streamable HTTP. The old HTTP+SSE transport is deliberately unsupported | Old HTTP+SSE (`/mcp/sse` + `/mcp/messages`) | — |
| Activity | 8 releases between 2026-10-21 and 2026-12-08; commits the day this was written | No release since 2025-09; last push 2025-12-15; 69 open issues | — |
| API stability | SemVer and stable since 1.0 (`VERSIONING.md`) | 1.x | — |
| Runtime dependencies | `json_schemer` (plus `jwt`, loaded only if `JWTVerifier` is used) | `dry-schema`, `mime-types`, `addressable`, `base64`, `rack` | none |

Sources:
- `mcp`: `lib/mcp/configuration.rb` (`SUPPORTED_STABLE_PROTOCOL_VERSIONS`), `ROADMAP.md`,
  `CHANGELOG.md` and `mcp.gemspec` in
  [modelcontextprotocol/ruby-sdk](https://github.com/modelcontextprotocol/ruby-sdk).
  `ROADMAP.md` says the SDK "implements the 2025-06-18, 2025-11-25, and 2026-07-28 spec
  revisions, and passes all scored server and client conformance scenarios", and that
  the "Legacy SSE transport (2024-11-05) is intentionally out of scope".
- `fast-mcp`: `lib/mcp/server.rb` has `PROTOCOL_VERSION = '2024-11-05'` ("For now, only
  version 2024-11-05 is supported"), and `lib/mcp/transports/rack_transport.rb` sets the
  `sse` and `messages` routes. Both are in
  [yjacquin/fast-mcp](https://github.com/yjacquin/fast-mcp).
- Streamable HTTP support in `fast-mcp`: issue
  [#17](https://github.com/yjacquin/fast-mcp/issues/17) is still open, and PR #27 is
  stalled. Commenters there say they "switched to … modelcontextprotocol/ruby-sdk".
- Deprecation of HTTP+SSE: the spec's Streamable HTTP page says the 2024-11-05
  transport "has been deprecated since protocol version 2025-03-26 … New implementations
  **SHOULD NOT** adopt it"
  ([2026-07-28 Streamable HTTP](https://modelcontextprotocol.io/specification/2026-07-28/basic/transports/streamable-http)).

### Why hand-rolling is no longer the cheap option

The current spec revision, 2026-07-28, requires the following on every POST:
- `MCP-Protocol-Version`, `Mcp-Method` and `Mcp-Name` headers that must match the body,
  with a `400` + `-32020 HeaderMismatch` error when they don't, including Base64-sentinel
  decoding.
- `x-mcp-header` parameter mirroring.
- `UnsupportedProtocolVersionError`.
- `404` + `-32601` for unknown methods.
- `202` for notifications.
- `405` for GET and DELETE.
- `Origin` validation.

Clients that haven't moved to 2026-07-28 still use the `initialize` handshake, and they
discover a modern server by inspecting its `400` bodies (see "Backward Compatibility" in
the [Streamable HTTP page](https://modelcontextprotocol.io/specification/2026-07-28/basic/transports/streamable-http)).
So a hand-rolled server has to implement both eras correctly or it breaks some
assistants. The SDK already has all of this and is conformance-tested. Writing it
ourselves would leave Velo maintaining a protocol implementation that tracks a spec
which changes several times a year.

## 2. Mounting in Rails

`MCP::Server::Transports::StreamableHTTPTransport` is a Rack app. The SDK documents two
ways to use it (`docs/_server/transports.md`, "Rails (mount)" and "Rails (controller)").

**Mount** (`mount transport => "/mcp"`):
- One server object is built at boot.
- The transport handles POST, GET (the legacy standalone SSE stream) and DELETE itself.
- This is the only way to serve long-lived streams (`subscriptions/listen`, streamed
  progress), and we don't want those (see §4).

**Controller** (`McpController#create`):
- An `MCP::Server` is built per request and `transport.handle_request(request)` is
  called, which returns `[status, headers, body]`.
- The docs pair it with `stateless: true` and `serve_subscriptions_listen: false`.
  Then every exchange is one request in and one response out, and `server/discover` stops
  advertising `listChanged`/`subscribe`.
- With `stream_request_notifications: true` the SDK raises `ArgumentError`, because a
  buffered `render` can't stream.

**Stateless mode** (`stateless: true`):
- No `Mcp-Session-Id` is issued.
- GET returns `405` (`handle_get` → `method_not_allowed_response`).
- Each POST stands alone against an ephemeral session.
- "works with any server configuration" (no sticky sessions, no single-process
  requirement).
- Trade-off: progress and log notifications are dropped, and server-to-client requests
  (sampling, elicitation, roots) raise an error. Velo's read tools and planned-route
  writes need none of these.
- Requests from 2026-07-28 clients are sessionless whatever this flag says.

**Response format:**
- A legacy-era request in stateless/JSON mode gets `application/json`.
- A modern-era request also gets `application/json` unless its handler emitted
  notifications. In that case the transport returns SSE frames, buffered into a single
  body, with `content-type: text/event-stream` (`handle_modern` in
  `streamable_http_transport.rb`).
- The doc's controller example does `render(json: body.first, …)`, which would label
  such a body as JSON. A Velo controller should copy the transport's status, headers and
  body as they are (`self.status = status; response.headers.merge!(headers);
  self.response_body = body`). Check this in the implementation spike.

**Restricting which hosts may call:** the transport checks `Host`/`Origin` by default to
protect against DNS rebinding. Behind kamal-proxy, `allowed_hosts:` needs
`velo.armandmgt.fr`. A bearer-token-only endpoint may pass `allowed_origins: :any`.

## 3. Declaring tools and resources, and getting the user into a tool

**Tools** are classes:
- Each one subclasses `MCP::Tool` with `description`, `input_schema` (JSON Schema) and
  `annotations`.
- `self.call(**args, server_context:)` returns `MCP::Tool::Response`.
- `MCP::Tool.define` and `server.define_tool` are block-based alternatives.
- Source: `docs/_server/tools.md`.

**Resources:**
- A `MCP::Resource` subclass declares `uri`, `resource_name` and `mime_type`, and
  implements `contents`, which can also take `server_context:`.
- Resource templates exist too.
- An unknown URI answers `-32602`.
- Source: `docs/_server/resources.md`.

**Per-request visibility:** `server.tools_list_handler { |params, server_context:| … }`
(added in 1.12.0) makes the tool list depend on the caller. Velo's tools are the same for
every rider, so this is optional.

**Per-request auth** reaches a tool by three routes:

1. **`server_context` hash.** It is passed when the server is constructed (the
   controller example literally does `server_context: { user_id: current_user.id }`), and
   every tool, prompt and resource receives it (`docs/_server/server-context.md`).
2. **`token_verifier:`**
   - The transport verifies `Authorization: Bearer` on every request.
   - Failures are answered with RFC 6750 `401 invalid_token` / `403 insufficient_scope`
     challenges that point to the RFC 9728 Protected Resource Metadata.
   - The verified `MCP::Server::OAuth::AccessToken` (`subject`, `client_id`, `scopes`,
     `expires_at`, `claims`) reaches handlers as `server_context.auth_info`, and
     `server_context.require_scopes!` is available.
   - A verifier is any object whose `verify(token)` returns an `AccessToken` or raises
     `InvalidTokenError`.
   - The SDK only acts as the resource server: "Token issuance belongs to an external
     authorization server (… Doorkeeper, etc.)".
   - Source: `docs/_server/authorization.md`.
3. **`Current.user`.** In the controller pattern the tool runs synchronously inside the
   controller action. So a `before_action` that resolves the bearer token and sets
   `Current.user` (as the `Authentication` concern does for cookies) leaves `Current.user`
   set inside every tool, with no extra plumbing. In the mount pattern no Velo controller
   runs. `Current` would then have to be set from a custom verifier or `around_request`.
   The SDK notes that streamed handlers run after middleware `call`s return, but while
   executor-scoped state (such as `CurrentAttributes`) is still alive.

Suggested wiring:
- One custom verifier object, built once at boot, that looks up Velo's own access tokens
  (whatever #130 or a later ticket picks).
- Pass it to the transport so the spec-compliant 401/403 challenges come for free.
- Mount `ProtectedResourceMetadataMiddleware` for
  `/.well-known/oauth-protected-resource/mcp`.
- In the controller, resolve the same token's user into `Current.user`.
- Tools then call the same scopes the web uses (`Current.user.activities…`), which keeps
  the map's rule that the assistant sees what the rider sees.

## 4. Constraints from Puma, Thruster and kamal-proxy

What Velo runs, from `Dockerfile`, `config/puma.rb` and `config/deploy.yml`:

```
kamal-proxy (TLS) → Thruster (`bin/thrust`) → Puma (single process, `RAILS_MAX_THREADS` = 3)
```

| Layer | What it does to a response | Source |
|---|---|---|
| **Puma** | One process, 3 threads, no workers. An open SSE response (a legacy GET stream, `subscriptions/listen`, or a streamed tool call) occupies one of the 3 threads for as long as it stays open. A few connected assistants could starve the web app. | `config/puma.rb`. SDK transports doc: listen streams are "held in memory by the process that accepted it" |
| **Thruster** | Go `http.Server` `WriteTimeout`, `HTTP_WRITE_TIMEOUT`, **30 s by default**. Go's write timeout covers the whole response, so any stream (or slow tool call) is cut at 30 s unless this is raised. `HTTP_IDLE_TIMEOUT` is 60 s. Gzip (`klauspost/compress/gzhttp`, MinSize 1 KB) doesn't exclude `text/event-stream`, but it honours `Flush`. | thruster `README.md`, `internal/config.go`, `internal/server.go`, `internal/compression_handler.go`. gzhttp `compress.go` |
| **kamal-proxy** | `response_timeout` (Go `ResponseHeaderTimeout`) is **30 s by default**: the time allowed until response *headers*, so a slow tool call gets a 504. Response buffering, when enabled, switches to pass-through for `text/event-stream` or chunked responses, so SSE isn't buffered. | kamal-proxy `internal/server/service.go` (`DefaultTargetTimeout`), `target.go`, `response_buffer_middleware.go`. kamal `configuration/docs/proxy.yml` |
| **MCP spec** | 2026-07-28 removed the GET stream and sessions. The server may answer any request with plain `application/json`. Long-lived streams are opt-in through `subscriptions/listen`. SSE responses SHOULD send `X-Accel-Buffering: no`, which the SDK does. | [Streamable HTTP](https://modelcontextprotocol.io/specification/2026-07-28/basic/transports/streamable-http) |

What follows for Velo:
- Use stateless mode with no listen streams, so each call is a short JSON
  request/response and none of the 30 s limits matters as long as tools are fast.
- That fits the map's "summaries only, no raw streams" rule.
- Don't change Thruster, kamal-proxy or Puma settings for v1.
- If streaming is wanted later (progress, list-changed notifications), it needs all of
  these together:
  - the mount pattern
  - a higher `HTTP_WRITE_TIMEOUT` for Thruster
  - more Puma threads, or a separate process for `/mcp`
  - a subscription bus if Puma ever runs workers

## 5. Dependency conflict with `rails-mcp-server`

- `rails-mcp-server` 2.0.0 (development group) pins `fast-mcp ~> 1.6.0`.
- `fast-mcp` uses the `FastMcp` namespace, and `mcp` uses `MCP`. Both load their own
  `lib/mcp/*.rb` files through `require_relative`, so the identical relative paths
  (`mcp/server.rb`, `mcp/tool.rb`) don't collide on `$LOAD_PATH`.
- The two gems share no runtime dependency that would pin versions against each other.
- `fast-mcp`'s Railtie defines `::ActionTool`/`::ActionResource` in development only.
  Velo's MCP code shouldn't reuse those names.
- Adding `gem "mcp"` to the default group should resolve cleanly. Confirm with
  `bundle add mcp` in the implementation ticket.

## 6. Open points for the spec (#134)

- Which authorization server and token format (opaque + DB lookup, or JWT) the custom
  verifier checks. This is the OAuth ticket's job. The SDK has no opinion beyond
  `verify(token)`.
- Whether any tool can take long enough to approach the 30 s proxy limits. Per-call
  result caps fall under the map's "Abuse & cost limits".
- A spike to confirm the controller pattern's response handling for a modern-era client
  (the `render json:` caveat in §2), using the SDK's own `MCP::Client` or the MCP
  Inspector.
