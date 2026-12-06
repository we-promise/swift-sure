# Dismissing an AI insight

Dismissing an insight is a write to Sure, not a local hide.

## What the person does

Swipe an insight row toward the leading edge. Crossing one third of the row's
width hides it at once, without a tap. A context-menu action and a VoiceOver
action do the same, and macOS has a Dismiss button.

## What the app does

It calls `PATCH /api/v1/insights/{uuid}/acknowledge` through the authenticated,
subscription-gated transport.

- The row is hidden while the request runs. A failed request brings it back
  with an error, ready to retry.
- Only `204 No Content` removes the insight from the downloaded feed and the
  Watch snapshot.
- There is no offline fallback and no queued write.
- After an acknowledgment the client fences stale refreshes, updates cached
  payloads atomically while keeping their original freshness, and publishes the
  remaining feed to the Watch. Logout and connection changes discard late UI
  updates.

## The server side

The endpoint was added to Sure in
[we-promise/sure#4782](https://github.com/we-promise/sure/pull/4782), merged
on 2026-11-07. That is later than the general pin in
[SureContractBaseline.md](SureContractBaseline.md), so treat it as a pinned
extension. A server without it rejects the write; the app reports the failure
and keeps the insight.

The API accepts an OAuth bearer token or an API key, requires `read_write`
scope and preview-feature access, and rejects guests. Family tenancy and
shared-account visibility match the insight feed. The action marks an active
insight read and then acknowledged (stored status `dismissed`), keeping an
existing read stamp. Repeated requests keep their timestamps, and an expired
insight stays expired. Sure's generators can bring back an observation that
has materially changed.

## Tests

Offline API, finance-state and scoped-cache regression tests run on iOS and
macOS. The swipe is tested on production views in the isolated UI host.
