# VI:MP QA Headless adapters

Standalone companion for `vimp-qa` and QA Inspector, not a new multiplayer service. **Do not install these tools on public Staging, Stable, or Freeroam.** No server address is accepted from a test request. The host runner only targets a new local server it launched itself; simulator tests run offline inside the explicitly selected trusted source checkout.

## Before a full run (read-only doctor)

```sh
python qa_doctor.py --repo /path/to/VI-MP --server-bin /path/to/vimp-server --bot-bin /path/to/vimp-bot
```

This reports which recipe kinds have their basic prerequisites present, which
inputs are missing, and which need an explicitly supplied private candidate
root. It does **not** start a game/server/bot or certify binaries, browser,
toolchain, model compatibility, or visual results. A missing prerequisite is
not a test failure. The report omits local paths; the actual runner still
performs the stricter per-recipe checks. An ordinary contributor does not need
to install private candidates: skip those cases and report their blocked state.

## Coverage

The included immutable-by-convention JSON catalog defines **170 concrete headless recipes** from the local reference snapshot of VI:MP `8ad6933f62c604020bf4eb75e937ad7e924cb946`: 93 official cases (all 30 declared bot stimuli included), 20 NET-X cases, and 48 EXT.SRV / EXT.DIST cases plus 9 extended gameplay/interaction/visual cases. Primary lane recipes: 39; primary simulator recipes: 108; real server resource fixtures: 5; bot scenario routes: 18. Some socket recipes also have optional exact simulator subtests. These are real invocations of VI:MP's existing test tools, **not 170 completed gameplay tests**, and not all 421 cases are here. `R5/R6/R7` are intentionally routed to actual join/range/drop simulation tests instead of pretending a turn lane measures scope.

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

### Real server resource fixtures
Five cases exercise documented server natives directly in a real, disposable server process using the supplied compatible server binary. They do not require the game, Cargo, other players, or a bot binary:
- D04: crash during own uncommitted SQLite transaction, reopen and independent integrity/readback.
- D06: failed DDL rollback followed by successful migration and repeat no-op, witness table unaffected.
- D07: transient write lock with independent SQLite connection, explicit lock error and retry, plus independently checked resource heartbeat (100ms target; 2s fixture stall threshold).
- R09: restart, prior committed KVP/DB recovery, no previous generation fixture console handler.
- H03: private loopback HTTP callback behavior and protocol redirect/redirect-loop bound.
Each case generates its own fixed resource, config, owned fixture database, markers and logs in the new evidence folder. Only an explicitly supplied trusted vimp-server executable is run, with sv_master 0, loopback-only bind, strict database policy and no shared resources. Only the owned server instance is intentionally killed in the crash cases. No public host, arbitrary URL, arbitrary Lua, database path or console command can be supplied. This is scoped server evidence: real bugs may be reported FAIL; missing API/fixture/timeout or ambiguous heartbeat sampling is BLOCKED. A headless PASS still does not promote whole-case or visual status. Source compatibility must be checked on newer builds.

```powershell
py -3 qa_host_runner.py run EXT.SRV.D04 --out evidence/D04-new --server-bin C:\path\vimp-server.exe
py -3 qa_host_runner.py run-all --kind real_fixture --out evidence/server-fixtures --server-bin C:\path\vimp-server.exe
```

### Real execution evidence
Executed on the official Windows Stable 0.3.9 server binary (SHA-256 356d6a639c071fa8381d2cf28297e85488378c21b9b4a8d4fdaa1bf81f7af092). D04, D06, H03 and R09 passed their actual resource and independent host witnesses. D07 correctly FAILED the responsiveness criterion: a committed 100ms-target resource heartbeat showed a consecutive 5582ms scheduler gap (healthy baseline 154/139ms) during the held SQLite write lock, although rollback, retry and integrity passed. This is a real defect worth pursuing in the core server; no production instance was altered. These results do not certify a newer binary, a game client, or unrelated conditions.

## Real multi-bot scenario judges
18 additional catalogue routes execute nine fixed upstream scenarios against a newly owned IPv4 loopback server, using a matching trusted bot binary. Select them via --mode bot_scenario or --kind bot_scenario. Four rounds (0/40/100/200ms simulated ping) use actor(s) plus an independent protocol observer or late entrant. Each report must contain exactly four unique recognized metric or failure lines, a consistent terminal summary, matching exit status and a plausible minimum successful duration. Missing, truncated, duplicated or contradictory output is INCONCLUSIVE rather than success. The concrete scenario names are never user-supplied commands, server addresses or arbitrary bot arguments.

- emote: finite and persistent animation metadata; observer shared-clock delta, late join and stop latency (O03 timing facet).
- props: actual shared props creation/movement/held-state/deletion, old-client behavior and late join.
- objects: shared displaced cone, final rest, conflicting sender ignored and late observer.
- ride: actor position relative to moving vehicle, observer error and departure.
- tow: trailer offset, ownership handover and detach.
- indoors/fire: interior or player burning state propagation/clear and late join.
- stun/blast: synthetic video-game reaction state and independent protocol observer latency; not native physics.

The scope is protocol-only: the bot is not a rendered game, shared props are not native entity handles, and shared-clock node timestamps do not measure animation frame/application time. One scenario may be relevant to multiple catalogue routes; run each route separately for independent evidence, or explicitly run only one representative per scenario during a smoke test. The scope text identifies the untested remainder. Diagnostic consent submission (O02) still has no established integrated consent/receiver contract in the current server, so deliberately remains uncovered.

```powershell
py -3 qa_host_runner.py run EXT.SRV.O03 --out evidence/O03-new --server-bin C:\path\vimp-server.exe --bot-bin C:\path\vimp-bot.exe
py -3 qa_host_runner.py run-all --kind bot_scenario --out evidence/scenarios --server-bin C:\path\vimp-server.exe --bot-bin C:\path\vimp-bot.exe
```

## Output and result semantics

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
Use `--once` to process at most one pending request, return 0 if no request. The watcher accepts one request at a time, claims each nonce irrevocably inside the queue, and writes the result to `qa-evidence/<nonce>/result.json`. Preserve the claims directory; a repeated nonce never reruns (including rejected or interrupted jobs). Ctrl+C cancels own children and stops watch. This standalone watcher is not the Inspector bridge. For explicit grant-gated local NUI execution use the separate [private host bridge](../HOST-BRIDGE.md). Same-user trusted local filesystem boundary; do not share the queue with others. On POSIX the queue refuses group/other-writable dirs, and regular request files must be operator-owned. On Windows choose an owner-only ACL folder; ACL verification has not been added.

## Validation in this candidate

`python -m unittest -v test_runner` → 29 checks passed. Tests exercised strict judge/summary and Rust exact parsing, partner closure, inventory, missing binary, existing-output refusal, actual isolated UDP loopback handshake between synthetic child doubles (terminated owned PID; suspicious immediate fake PASS refused), reverse socket ownership and wrong wildcard, exact Cargo CLI via test double and continued whole-case INCONCLUSIVE, valid queue request, duplicate nonce, malformed/mismatched/unknown/extra field, duplicate key, symlink rejection. **No real vimp-server/vimp-bot binaries or complete VI:MP Cargo checkout existed in this cloud workspace**, so runtime integration against the actual binary remains unverified. No game, public server, or external repo touched. No binary included and no dependencies added.

### Complete server-only fixtures

The audited `EXT.SRV.D04` crash/recovery plus online backup/restore and
`EXT.SRV.D06` schema rollback/migration fixtures satisfy all of their measurable
server-only criteria. They return a whole-case `PASS` only when their real
server fixture subcheck explicitly verifies every criterion and reports an
actual binary hash. `visual_status` remains `NOT_RUN` and
`visual_applicable=false`: no gameplay or animation proof is implied. All other
headless recipes continue to report only scoped headless success.

### Map host cases

`QA.CLIENT.MAP.PARSER` and `QA.CLIENT.MAP.PLACEMENT` use the exact
VI:MP mapper C++ test from the operator's local source checkout. The reviewed
mapper blobs are identical in v0.3.9 and the manifest reference commit.
Install an existing C++17 GCC or Clang toolchain and use
`python qa_host_runner.py run QA.CLIENT.MAP.PARSER --repo /path/to/VI-MP --out evidence/map-parser-new`.
The runner verifies the Git objects and their SHA-256, compiles in an owned
temporary directory, then removes the source copy and executable. It rejects
unreviewed revisions. No game files or live server needed. Its fake game tests
parser, local placement lifecycle and resource range/cap logic, not rendering.

`QA.CLIENT.MAP.STREAM` and `QA.CLIENT.MAP.REVISION` use the same local repository
with offline Cargo and fixed exact test names. These cover manifest/path and
cache/readback behavior, not actual runtime mounting, streamed textures, or
visual revision continuity. All four are partial whole-case routes.

### Optional private distribution/diagnostic witnesses
`EXT.DIST.M01` requires the **exact reviewed Stable 0.3.9 Windows server and bot binary SHA-256** values in `qa_master_fixture.py`. Unknown binaries are blocked before starting: an old server might ignore a custom masterlist URL. This fixture only binds to 127.0.0.1, uses a generated receiver key and private recipient, and checks off/zero-to-two-bot heartbeat metadata, query and expiry after process stop. No production masterlist contacts; the receiver expiry is a fixture, not deployed service proof.

`EXT.DIST.L01/L02/L03` and `EXT.SRV.O02` require the operator to provide the private first-party Launch v2 QA candidate directory via `--candidate-root PATH` (for CLI or bridge). These source files are not included in this resource. The runner copies only exact hash-pinned files into fresh evidence directories; no game paths, arbitrary script arguments or downloads. Candidate tests require Python 3, and where applicable Node v24+. Exact candidate filesystem/inert subprocess/loopback SQLite receiver assertions are exercised, not a released launcher. L03 does not certify real server admission; O02 does not certify the missing actual uploader UI or uncertain-delivery deduplication. Whole cases remain INCONCLUSIVE and visual NOT_RUN; missing or changed candidate files are BLOCKED.

## Real player spectate scope

QA.EXT.SPECTATE.SCOPE requires explicit --scope-repo (exact clean Stable 0.3.9 proto checkout), --scope-server-sha256 and --server-bin. The fixed recipe builds a normal-protocol probe offline, launches only an owned IPv4-loopback disposable server with ordinary Inspector permissions, verifies nine phases of receiver membership, and cleans up owned processes. No caller-provided input from NUI determines execution. Voice and visual remain NOT_RUN. See tests/qa-inspector/scope_lab/README.md.

### Loadscreen resource smoke test

Run `python qa_host_runner.py run QA.CLIENT.NUI.LOADSCREEN --out evidence/loadscreen-new`.
The operator must have the sibling `vimp-loadscreen` resource, an installed Lua
5.4 interpreter/library and Node with Playwright Chromium already installed.
No downloads occur. The Lua lane executes the real script with a deterministic
scheduler and native doubles (auto/manual/timeout/incompatible/closed core).
The browser lane executes the real page messages, DOM and CSS fade in standalone
Chromium with network requests blocked. Optionally set operator-owned absolute
paths `VIMP_QA_NODE_MODULE_DIR` (directory containing installed Playwright)
and `VIMP_QA_CHROME_BIN` (trusted Chromium executable) before starting runner
or bridge. These never come from NUI or request files.
Missing tools are explicitly inconclusive; these lanes do not prove actual
in-game NUI focus, key suppression or native shutdown.

### Exact native-unit cases

The fixed `native_unit` recipes require the operator's local VI:MP source
checkout and an installed offline compiler. `QA.EXT.TRAINER.HUD.RESTORE`
compiles the exact existing game HUD snapshot/restore C++ unit test.
`QA.EXT.NUI.STACK.OWNERSHIP` compiles the reviewed pure Rust FocusState fragment
with a QA-specific two-resource scenario (drop non-owner, drop owner, explicit
reacquire). Both reject changed source blobs, use fresh temporary directories,
and retain only logs/digests. Neither uses the game, arbitrary inputs or
external trainer plugins. Focus state is not actual OS key routing.
`QA.CLIENT.MAP.COMPOSITE` exposes the existing actual local root attachment
fixture plus the independent real shared-prop protocol case as separate
partial lanes. A simultaneous mixed scene on two rendering clients is still
required for certification.
