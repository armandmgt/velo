# One partial `update` per resource, no per-field endpoints

A resource's attributes are changed through its single `update` action, which
only changes the fields the request sends. We don't add per-field actions such
as `update_visibility` or `update_tags`. Where one exists today, it is folded
into `update`.

## Why

Per-field endpoints were first added to protect a field from a full-form save.
`PlannedRoutesController#update` used to rebuild the waypoints from the form and
re-route through BRouter on every save, so changing a route's visibility needed
its own action. That fixed the wrong layer. Each new field (tags were next)
would then need its own endpoint, route, JSON branch and test. And per
[ADR 0008](0008-native-json-is-served-by-the-html-controllers.md), each of these
becomes a contract the native apps depend on and can't easily drop.

A partial `update` deals with the problem itself. A field that isn't sent stays
as it is, and expensive side effects only run when the fields that need them are
sent: BRouter re-routes only when `waypoints` or `sport` change. The web's inline
controls and the native planner then share one action, with one set of
validations.

## Considered and rejected

- **Keep a per-field action for each inline control.** Safe in isolation, but
  every new field adds another endpoint, and the native apps would have to know
  about all of them.

## Consequences

- `update` has to tell "not sent" apart from "sent as empty": an omitted
  `tags` keeps the route's tags, while an empty list removes them.
- Inline controls submit as Turbo Stream, and `update` replies by replacing just
  the section that changed. A normal form submit still redirects.
- State the server stamps is still changed through `update`, as a flag the
  client sends: a best effort's Retirer / Rétablir is `PATCH /best_efforts/:id`
  with `removed: true | false`, and the server sets or clears `removed_at`. It
  used to be a nested `removal` resource (`POST` / `DELETE`), a second write
  pattern the apps would have had to learn for one column.
