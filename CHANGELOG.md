# Changelog

## 0.1.0 — 2026-06-04

Initial release. CLI-backed v0.

- `Boxd::Compute` entry point with `#boxes` / `#whoami`
- `Boxd::BoxService` with `#list`, `#get`, `#find`, `#create`, `#fork`, `#fork_or_get`, `#ephemeral`
- `Boxd::Box` with `#exec`, `#exec!`, `#write_file`, `#read_file`, `#suspend`, `#resume`, `#reboot`, `#destroy`, `#refresh!`, `#wait_for`
- Block-form streaming exec yielding `(stream, line)` tuples
- Typed errors: `AuthenticationError`, `NotFoundError`, `ExecError`, `TimeoutError`, `QuotaExceededError`, `CLIMissingError`, ...
- 5 example recipes under `examples/`
- Live smoke test in `spec/smoke_test.rb`
