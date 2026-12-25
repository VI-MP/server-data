# VI:MP QA Inspector (experimental)
Private, opt-in quality assurance for the VI:MP project. This resource contains a
421-case catalog, orbital camera and a local automatic traversal, plus a host
runner using exact bot lanes, server fixtures, and pinned source tests. The test catalog is a
specification, **not a statement of completed or certified coverage**.

## Run the local Inspector
Use an isolated loopback-only server / disposable player profile. Do not add
these resources to the public or default server configuration.

```cfg
endpoint_add_udp "127.0.0.1:7788"
set sv_master 0
set vimp_qa_inspector 1
set vimp_qa_profile local-visual
ensure vimp-qa-inspector
ensure vimp-qa
```

In the server console, use `qa_inspector grant <connected player ID>`, then
type `/qa_inspect` in game chat to consent. Stand on clear level ground, on
foot. Select a case to prepare its supported local fixture. Drag the camera,
scroll to zoom, left/right to select cases. Under **Suite automática local**
choose all, current group, or from current selection and click **Iniciar suite**.
The controller advances after terminal results or a bounded 25-second timeout;
it holds a looping playback for eight seconds to collect readbacks. It cleans
up its own fixtures and never takes another resource's camera. Stop at any
time; opening the pause menu or grant expiry cancels. An ordinary grant lasts 15 minutes and covers smaller groups. To run all 421
cases continuously, set `vimp_qa_automatic_suite 1` in the unlisted, strictly
loopback-only lab and use `qa_inspector grant-suite <connected player ID>`.
Then consent by opening `/qa_inspect` and select All. This separate console-only
suite grant lasts four hours (enough for every 25-second deadline); it is revoked
if the opt-in is removed, the profile changes, a non-loopback participant joins,
or the operator revokes it. It does not include ambient-prop discovery. The
ordinary 15-minute grant and public/remote observer grants are unchanged.
Before starting an automatic run, optionally check the game-only capture consent
box to include the two native capture/overhead tests without prompts. It applies
only to this run; unselected or revoked consent blocks both capture cases. The
probe reads JPEG dimensions/timing and immediately discards the image bytes.
That metadata-only probe does not store the captured image.
Separately, the unchecked screenshot-evidence option stores at most one game-only
JPEG per terminal observed local fixture in a local browser vault (421 images,
32 MiB). Images are never uploaded automatically and do not certify visual
synchronization. See [snapshot evidence](HOST-BRIDGE.md#optional-local-game-snapshot-evidence).
There is no recording, desktop/audio capture or automatic image upload.
Single-case runs still require their own consent.
The inspector checkpoints the most recent run locally in its NUI storage after
results arrive, and restores it for export if that storage is available. A UI
reload during a run requests the full in-memory evidence snapshot. Recovered
results are evidence only, not a running suite or a certification. Export the
JSON before replacing it with another run. No telemetry or images are sent to
a remote service.

The optional companion `vimp-qa` observes an explicitly bound consenting actor;
it does not claim ownership over that actor. Other optional private resources
provide state and wardrobe fixture adapters and are not started by default.
Runtime/model prerequisites and case-specific commands remain explicit.

## Host runner (protocol / simulator)
From this folder with a compatible, authorized local VI:MP checkout and binaries:
```sh
python host/qa_host_runner.py list
python host/qa_host_runner.py run F2 --out evidence/f2 --server-bin /path/to/vimp-server --bot-bin /path/to/vimp-bot
python host/qa_host_runner.py run-all --out evidence/headless --repo /path/to/VI-MP --server-bin /path/to/vimp-server --bot-bin /path/to/vimp-bot
```
`run-all` runs all registered headless recipes serially, snapshots a summary
after each case, and can resume in a new output directory using `--start-at`.
It starts only owned disposable IPv4 loopback servers, never a public server.
Use `python host/qa_host_runner.py run-all --help` to list available recipe kinds and restrict the run.
The game client is not opened by the host runner. Headless PASS is not visual PASS.

## Acceptance and outstanding work
Current catalog: 421 entries; 261 had some executable local/lab/headless route
in the v0.8 baseline, 160 had no execution adapter. All 421 are traversable by
the new local coordinator, **not all are executable or remotely validated**.
A missing runner is BLOCKED; partial local playback is INCONCLUSIVE. The host
runner also works from the Inspector when the console enables the private host
bridge and the operator starts its trusted local companion. See [HOST-BRIDGE.md](HOST-BRIDGE.md)
for the combined mode, per-case local/headless results, and resume instructions.
No companion running means no host execution. Use the live coverage audit below
rather than relying on a stale count in this README.
Full completion requires an automatically executable, scene-specific,
end-to-end stimulus and observation for every case, including remote actor
identity / ownership and video or verified native readback. Missing verified
natives/fixtures stay blocked, never substitute unrelated actions or fabricate
PASS. Camera capture tests require explicit per-case or per-run consent;
unconsented capture cases are blocked. Do not enable this resource in releases
or public server configs until reviewed and the remaining coverage is completed.

## Tests (native boundary mocks)
```sh
python tests/qa-inspector/run_lua.py tests/qa-inspector/suite_spec.lua tests/qa-inspector/server_spec.lua tests/qa-inspector/client_spec.lua
python -m unittest discover -s resources/vimp-qa-inspector/host -p test_batch.py
```
Run from repository root; Linux Lua 5.4 shared library required for the Python
driver. Browser fixture: `CHROME_PATH=/path/to/chromium node tests/qa-inspector/ui_spec.cjs` with locally installed Playwright. These tests exercise the actual UI
and script boundaries with substitute natives, not a running game.

### Completion gate

Run `python tests/qa-inspector/audit_coverage.py` from the repository root to
list missing and partial automatic adapters. `--require-complete` returns a
non-zero exit code until every catalog case has a complete declared automatic
route. Manual guides never count as automatic routes. This is an inventory gate,
not a substitute for measured live actor/observer evidence; both must be checked
before promoting the draft. See [remaining case requirements](REMAINING-CASE-REQUIREMENTS.md) for the exact dependencies and live evidence criteria.

### Consenting remote actor observations

The optional `vimp-qa` observer now measures F1/F2/F3/F5/F7/F8/F9/F10 and the
corresponding locomotion/turn/vertical/stance visual subsets. Bind a consenting
actor using the existing console grant/bind procedure. It samples position,
heading and speed every 50 ms during the 6-second observation; specific cases
also collect engine gait, duck, jump, airborne, falling, climb or ragdoll/get-up
flags. The receiver-side report includes gaps, large steps, stall duration or
speed disagreement where relevant. A disconnected/changed actor is aborted,
missing readback capability blocks the measurement. The actor is never moved
or controlled by the observer. A measured stimulus is not visual certification
and the observer cannot infer an unseen source player's actual animation.
