# Changelog

## 0.1.1 — 2026-06-04

First-run UX fixes for `boxd-dev`:

- Top-level rescue prints a clear "Run `boxd login`" message instead of a
  stack trace when the user isn't authenticated.
- Auto-creates the golden VM if it doesn't exist yet, so `boxd-dev owner/repo`
  works on a fresh boxd account with no prior setup.
- Bundles the per-repo bootstrap script inside the gem (`lib/boxd/dev_bootstrap.sh`)
  and uploads it to each fork at runtime — no dependency on a pre-baked golden.
- Better handling of missing/unauthenticated `gh` CLI: skip the preflight
  check instead of failing, and tell the user how to get the better errors back.

## 0.1.0 — 2026-06-04

Initial release. CLI-backed v0.

- `Boxd::Compute` entry point with `#boxes` / `#whoami`
- `Boxd::BoxService` with `#list`, `#get`, `#find`, `#create`, `#fork`, `#fork_or_get`, `#ephemeral`
- `Boxd::Box` with `#exec`, `#exec!`, `#write_file`, `#read_file`, `#suspend`, `#resume`, `#reboot`, `#destroy`, `#refresh!`, `#wait_for`
- Block-form streaming exec yielding `(stream, line)` tuples
- Typed errors: `AuthenticationError`, `NotFoundError`, `ExecError`, `TimeoutError`, `QuotaExceededError`, `CLIMissingError`, ...
- 5 example recipes under `examples/`
- Live smoke test in `spec/smoke_test.rb`
