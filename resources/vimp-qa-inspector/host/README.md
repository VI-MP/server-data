# VI:MP QA Headless adapters

Standalone companion for `vimp-qa` and QA Inspector, not a new multiplayer service. **Do not install these tools on public Staging, Stable, or Freeroam.** No server address is accepted from a test request. The host runner only targets a new local server it launched itself; simulator tests run offline inside the explicitly selected trusted source checkout.

## Coverage

The included immutable-by-convention JSON catalog defines **147 concrete headless recipes** from the local reference snapshot of VI:MP `8ad6933f62c604020bf4eb75e937ad7e924cb946`: 85 official cases (all 30 declared bot stimuli included), 20 NET-X cases, and 42 EXT.SRV / EXT.DIST cases. Primary lane recipes: 39; primary simulator recipes: 108. Some socket recipes also have optional exact simulator subtests. These are real invocations of VI:MP's existing test tools, **not 147 completed gameplay tests**, and not all 421 cases are here. `R5/R6/R7` are intentionally routed to actual join/range/drop simulation tests instead of pretending a turn lane measures scope.

The package contains:
- `headless_cases.json`: precise case IDs, lane names, exact upstream Rust test names, original stimulus scope or partial scope, and evidence boundary.
- `../../vimp-qa/headless_cases.lua`: safe integration for Inspector core, `QAHeadlessCases.describe(caseId)` returns mode, plan command, status message; returns nil for unmapped cases. No process or network operations.
- `qa_host_runner.py`: operator-initiated local CLI, case selection, private socket supervisor and exact Rust test runner, strict conservative result parsing and bounded logs.
- `test_runner.py`: integration tests using explicit synthetic process doubles; no real game tests.

### Server and diagnostics expansion
23 additional concrete recipes add 75 case/check mappings for server script/manager, callback correlation, SQLite/KVP, temporary resource preflight, loopback HTTP/health and launcher diagnostic/update fixtures. All 61 distinct exact non-ignored test declarations and their modules were checked in 12 files, and relevant test bodies reviewed, at the pinned VI:MP commit listed above. CLI targets are the vimp binary. These use existing test fixtures and local endpoints. The runner never counts a source-level assertion as complete gameplay, a real launch, an actual update, a real crash or a visual result; each recipe's scope names untested portions.

### Integration into existing resource

The companion already includes `headless_cases.lua` in `resources/vimp-qa/`, loaded before client.lua by its resource manifest. Where the old pilot shows “Case catalogued; execution adapter not implemented”, use `local h=QAHeadlessCases.describe(id)` and, if a recipe exists but no bound game actor or local preview, show `h.message` with `NOT_RUN` and `canRun=false`. Native/visual fixtures and other adapters retain priority. Do not relabel as passed, do not call arbitrary process APIs from the game, and do not expose an untrusted network event that writes host requests or imports results.

## Run from a local trusted machine

Python 3.10+ on Windows or Linux:

```sh
python qa_host_runner.py list
python qa_host_runner.py plan F2
python qa_host_runner.py plan NET-X05
```

Build the official existing binaries from your authorized VI:MP source checkout with toolchain/dependencies already available:
```sh
cargo build --release --locked --offline -p vimp-server -p vimp-bot
```

For a case with `bot_socket`, e.g. F2 on Windows:
```powershell
py -3 qa_host_runner.py run F2 --out evidence/F2-001 --server-bin C:\Projects\VI-MP\target\release\vimp-server.exe --bot-bin C:\Projects\VI-MP\target\release\vimp-bot.exe
```

Server and bot binaries must come from the same trusted build; the runner records SHA256 of both. It calls the bot's real `--list-lanes` first and resolves the partner closure (melee/shoot, duel/victim, etc.). It does not open GTA; the bot's native `--check` spawns an independent protocol judge and runs the selected lanes against a newly started disposable IPv4 loopback server (`sv_master 0`, empty resources, memory DB). Port is chosen automatically, then ownership verified by PID via Linux procfs or Windows netstat. Unknown platform/ownership blocks execution. The server must remain alive/own endpoint until the judge finishes. No reusable external target, --center, --hit-cars, --open-doors, --ghost, --replay, arbitrary args, resource installation, or config copying. The existing checker autonomously centers in empty headless space and starts its lane actors. Both child processes are stopped/cleaned up by the supervising run. The checker may take up to 90s plus join time; timeout is 150s. Windows PID ownership/cleanup is implemented but not tested in this cloud environment.

For a case with `sim_tests`:
```powershell
py -3 qa_host_runner.py run NET-X05 --out evidence/NET-X05-001 --repo C:\Projects\VI-MP
```

The test runner uses `cargo test --locked --offline -p <fixed-package> --test <fixed-target> <exact-test> -- --exact` (or --lib). Only the exact case's known names are accepted; a zero-test result, missing test, compile error, ignored test, inconsistent summary, timeout, or unsupported dependency is **INCONCLUSIVE**, not success. Existing simulator tests can be rerun against a different checkout but require source review if behavior changed. Output includes the local checkout commit if Git metadata is available, dirty flag, exact target/test names and separate logs. Where both modes exist, use `--mode sim_tests` to select the established Rust subtests separately; a headless result is scoped to mode.

### Output and result semantics

Each run must have a *new* output directory; duplicate run directories are refused without overwrite. The file `result.json` always separates:
- `headless_status`: PASS only if complete, consistent actual judge or exact Rust assertion evidence exists; FAIL only if the judge or assertion really failed; BLOCKED, ABORTED, or INCONCLUSIVE otherwise.
- `status`: FAIL if a concrete headless check failed, else INCONCLUSIVE. Passing a headless check does not pass the whole case.
- `visual_status`: NOT_RUN always. A real game observer must independently validate appearance, animations, native state, sound/cameras, vehicle physics and other visual expectations.

CLI exit codes 0=headless PASS, 1=headless FAIL, 2=BLOCKED/INCONCLUSIVE, 130=cancelled. Evidence never fabricates latencies or visual outcomes. Raw logs are local and may include checkout paths; review/minimize them before sending any report. No automatic uploading. Children receive a narrow runtime/build environment rather than inherited secrets, tokens, or VIMP_* configuration.

### Optional local file queue

Operator starts `watch` explicitly on a private, same-user directory. No web server, no port, no public Staging linkage. The local UI may prepare exactly one request file named `<nonce>.json`, e.g. `4df6211f9f954a7baa2f027ee5b7a1c3.json`:
```json
{"caseId":"F2","nonce":"4df6211f9f954a7baa2f027ee5b7a1c3"}
```
Write into a temporary filename, then atomically rename to the final JSON filename once closed. Allowed keys are exactly caseId + nonce; the request cannot choose a server, source path, executable, mode, timeout, argument or output path. Nonce is 16–64 alphanumeric/_/- characters; duplicates, symlinks, mismatching nonce, unrecognized ID, >256 bytes and extra JSON keys are rejected. The operator controls binaries/repo and queue/output paths in CLI only.
```powershell
py -3 qa_host_runner.py watch --queue qa-requests --results qa-evidence --repo C:\Projects\VI-MP --server-bin C:\Projects\VI-MP\target\release\vimp-server.exe --bot-bin C:\Projects\VI-MP\target\release\vimp-bot.exe
```
Use `--once` to process at most one pending request, return 0 if no request. The watcher accepts one request at a time, claims each nonce irrevocably inside the queue, and writes the result to `qa-evidence/<nonce>/result.json`. Preserve the claims directory; a repeated nonce never reruns (including rejected or interrupted jobs). Ctrl+C cancels own children and stops watch. There is no NUI or server event bridge and no claim that remote game UI launches host binaries. Same-user trusted local filesystem boundary; do not share the queue with others. On POSIX the queue refuses group/other-writable dirs, and regular request files must be operator-owned. On Windows choose an owner-only ACL folder; ACL verification has not been added.

## Validation in this candidate

`python -m unittest -v test_runner` → 29 checks passed. Tests exercised strict judge/summary and Rust exact parsing, partner closure, inventory, missing binary, existing-output refusal, actual isolated UDP loopback handshake between synthetic child doubles (terminated owned PID; suspicious immediate fake PASS refused), reverse socket ownership and wrong wildcard, exact Cargo CLI via test double and continued whole-case INCONCLUSIVE, valid queue request, duplicate nonce, malformed/mismatched/unknown/extra field, duplicate key, symlink rejection. **No real vimp-server/vimp-bot binaries or complete VI:MP Cargo checkout existed in this cloud workspace**, so runtime integration against the actual binary remains unverified. No game, public server, or external repo touched. No binary included and no dependencies added.
