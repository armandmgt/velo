# MCP tools render their own representations

The MCP tools a rider's AI assistant calls read through the same scopes and model
methods as the web (`Current.user.activities`, `heart_rate_zone_distribution`,
`Forme`, …), but render their own JSON under an `mcp/` namespace. They don't reuse
the native Jbuilder views and partials from
[ADR 0008](0008-native-json-is-served-by-the-html-controllers.md).

## Why

What 0008 protects is one set of scopes and validations per resource; the bytes are
a separate matter. The native JSON is a frozen contract: changes are additive only,
gated by `MINIMUM_NATIVE_BUILD`, so its slips (`track` for what `CONTEXT.md` calls
the path, unsuffixed `distance` beside `distance_meters`) have to stay. An MCP
client re-reads the tool schemas every session, so the MCP shape can change freely
and should be written for a language model rather than for a decoder. Half the
tool catalogue (athlete, forme, gear, the route list with tags) also has no native
view to reuse.

## Considered and rejected

- **Render the native views from the tools.** Zero drift in shape, but MCP would
  inherit the native freeze and its naming, and the views carry app plumbing
  (`map_hidden`, removed best efforts, navigation ids) a model doesn't need.

## Consequences

- Every quantity's key carries its SI unit (`distance_m`, `moving_time_s`,
  `avg_speed_mps`, `power_w`, `heart_rate_bpm`); no display conversions are added.
  Counts, ranks, percents and scores stay bare.
- Timestamps are ISO 8601 with the app zone's offset (Europe/Paris), not UTC: the
  model is the "front" here and converts zones poorly, and an offset loses nothing.
- Errors are tool results with `isError: true` and `{ code, message }`: the
  native error codes, with an English message written for the model.
- Keeping the MCP scopes in step with the web's is no longer automatic, so tests
  have to catch drift.
