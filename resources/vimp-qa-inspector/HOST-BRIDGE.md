# Private QA Inspector host execution

The Inspector can now start the existing **headless** recipes on the same trusted machine without entering commands for each case. It does **not** spawn the bot into the game connected to the inspector. Bot protocol tests launch a new disposable, isolated UDP loopback server; exact Rust simulator tests run offline, and verified server-resource fixtures use their own disposable server. Headless success is not animation, game-native, or two-real-client certification.

## Operator setup (local machine only)

1. Install this resource in your **private, unlisted local QA server**. Never activate it on public Staging, Stable, Derby, or Freeroam. Ensure the loaded resource directory is private to the same OS user that runs the server and helper; on Windows use owner-only ACLs, because the helper does not inspect every Windows ACL. Do not share, expose, sync, or publish `host_bridge_runtime/`. No external service or HTTP listener is started by the bridge. **Do not run a second bridge for the same resource.**
2. Configure the local server explicitly (use `set`, not replicated/public convars):

```
set sv_master 0
set vimp_qa_inspector 1
set vimp_qa_profile local-visual
set vimp_qa_automatic_suite 1
set vimp_qa_headless 1
set vimp_autoreload 0
ensure vimp-qa-inspector
```

Bind the server to `127.0.0.1`; all connected players must also be loopback. Autoreload must be explicitly disabled: VI:MP's documented `SaveResourceFile` can otherwise restart the resource on each owned file write. This uses documented `SaveResourceFile` and `LoadResourceFile`; no shell, path, executable, or arbitrary networking API is exposed to NUI/client events.

3. Run the helper from this resource's `host` folder with explicitly trusted matching server/bot binaries and/or an authorized source checkout. Raw results must be **outside** the resource folder. The operator starts the helper manually, not the game, and can stop it with Ctrl+C. Example paths are placeholders:

```powershell
py -3 qa_host_bridge.py --results C:\QA\headless-evidence --repo C:\Projects\VI-MP --server-bin C:\Projects\VI-MP\target\release\vimp-server.exe --bot-bin C:\Projects\VI-MP\target\release\vimp-bot.exe
```

A missing matching binary, absent Rust toolchain, or unavailable recipe does not pass. The previous `qa_host_runner.py watch` and standalone `run`/`run-all` commands remain independent; the Inspector-specific bridge uses an isolated session protocol and does not require `watch` too.

4. From the **server console** `qa_inspector grant-suite <id>`, then open `/qa_inspect` in the game. Reopen after starting the bridge to receive availability. Only headless recipes in the exact runner manifest appear available, and selecting alone does not start a host job. Click **EJECUTAR TEST HEADLESS** to run the selected case. To run without per-case interaction use the `Todos headless`, `Headless desde este caso`, or `Headless área actual` scope in the automatic suite controls. For the full automated catalogue, choose **Todos · local + headless**, or its remaining/group variants. Every selected case first runs the applicable local adapter to a terminal readback or bounded 25-second deadline, then releases its local fixture/camera and requests the independently supervised allowlisted host recipe (up to 950 seconds). Missing recipes are `NOT_RUN`; unavailable bridge or local capability is `BLOCKED`. A single checkpoint row per case preserves both lane statuses, reasons, metrics and durations; the whole-case verdict is never a visual PASS. Only the exact two complete pure-server fixtures EXT.SRV.D04 and EXT.SRV.D06 may report overall PASS/FAIL with scope server and visual not applicable, after the runner and server validate complete evidence. Otherwise `visual: NOT_RUN` describes remote visual synchronization. Scope-specific failures remain failures even if the other lane passed. Game capture is off until the operator checks the game-only consent box for this run. No capture is uploaded. Use **REANUDAR SUITE** after an explicit renewed grant and reopening the Inspector: the pending next case is selected and completed rows (including the interrupted case as ABORTED) stay in the same report. Interrupted cases can be rerun explicitly later; no hidden retry or privilege renewal. If the resource/game restarts, only the local NUI JSON checkpoint remains available as previous evidence: save it and start a new report from the indicated next case (or choose the previous aborted case to retry). Simulator runs may exceed several minutes; a headless suite may need a grant renewal and resume from the next case (4h hard grant cap). No fake visual result: individual headless PASS is displayed separately and contributes `INCONCLUSIVE` with `Headless=PASS`, `Visual=NOT_RUN` in the overall suite; headless FAIL remains a scoped failure. Raw evidence path is `<--results>/<session>/<nonce>/result.json`.

## Lifecycle / trust boundary

An explicit long private grant, host opt-in, local endpoint and all-loopback participants are rechecked before start and while running. Client requests are only case + revision + unique monotonically increasing tag. Server verifies the latest selected catalog case/revision and reads the exact case allowlist from `host/headless_cases.json`; the helper independently checks its own manifest. It accepts one job at a time. Each helper startup creates a fresh random session ID and server creates a fresh 32-hex request nonce. The request contains only `caseId`, `nonce`, `session`. The ready marker is written last; a half-written ready marker waits. Each nonce is claimed once, and an old session or stale marker cannot replay. A fresh lease is required before launch. The Inspector pulses while active; the server updates the lease only while that pulse and grant remain valid. Selection, close, suite stop, revoke, player drop, resource stop, profile changes, helper restart, deadlines or pulse expiry cancel the job. A vanished server/client cannot renew the lease; the helper checks it at every owned subprocess poll and stops its own children. A brief in-place lease write does not cancel a previously valid lease or extend its original timestamp. A stalled job or missing terminal evidence never reports PASS.

The bridge never accepts a remote server address, path, executable, program arguments, source directory, timeout or output directory from game/UI requests. No logs, file paths, environment, roster or secrets are transmitted to NUI. Only exact bounded `{schema, session, nonce, caseId, headless_status, visual_status}` result data is admitted by the server. Results also require the current client revision/tag and nonce. Host summary state is separate from visual state. One operator-owned filesystem is the trust boundary; do not use this feature where untrusted local accounts can write the resource or bridge directories. The bridge stores only bounded control and summary files under a per-session directory and ignores old sessions; operator can remove inactive runtime data after both server and helper are stopped.

## Tests

No game is required for these regression checks, which exercise the real bridge code with mocked native file/UI boundaries and a real owned child-process cancellation:

```
cd resources/vimp-qa-inspector/host
python -m unittest -v test_bridge test_runner test_batch
# from server-data root:
python tests/qa-inspector/run_lua.py tests/qa-inspector/host_bridge_server_spec.lua tests/qa-inspector/client_spec.lua tests/qa-inspector/suite_spec.lua
```

The helper's actual bot/protocol witness remains in the existing runner. These bridge tests are not in-game visual tests. Test with the matching permitted private game/runtime before considering deployment.

## Optional local game snapshot evidence

The unchecked **Guardar una captura del juego por escena local en este navegador** checkbox is independent of the metadata-only game capture API test checkbox. Selecting it and starting a local or combined suite explicitly authorizes at most one game back-buffer JPEG per terminal observed local visual fixture for that execution. Host-only and public observer runs never capture. Missing native, missing confirmed visible owned fixture/camera, full local storage, malformed JPEG, stale revision, revoked/expired scope, or capture deadline are recorded separately as snapshot BLOCKED. The local stimulus verdict is retained and host execution can continue. The bounded screenshot request uses only `TakeVimpScreenshot({width=320,quality=.75}, callback)`; does not use desktop, audio, external recorder, or server transport; raw JPEG travels only to the same resource NUI. No screenshots are uploaded automatically.

The browser stores decoded JPEG blobs in the local resource-origin IndexedDB vault, capped at **421 images and 32 MiB** total (no automatic deletion). The capacity check is repeated in a single read/write storage transaction. A screenshot linked by `ref` appears in **Capturas locales del juego** and may be downloaded explicitly from that browser. The JSON report stores a bounded receipt (status, local ref, dimensions, sizes, request latency), never image bytes. Clear the vault with the two-click delete action; previous receipts then refer to deleted images. The game scene itself may contain private information; review before manually sharing. A screenshot captures one game frame, not a remote replica or continuity/video evidence. Each image is `visual: NOT_CERTIFIED`. Consent does not persist: reopen/reload or resume a suite only with a fresh opt-in. Browser persistence depends on the runtime's resource-origin storage; local capability failures never certify a case. If a browser storage commit succeeds just before the acknowledgement is lost or the suite expires, the valid previously consented image may remain in the vault without a linked receipt; it can be viewed by explicit download or cleared. In-game native capture and WebView storage are not verified by browser/mock tests.

Run regressions (synthetic JPEG, no game/desktop):
```sh
python tests/qa-inspector/run_lua.py tests/qa-inspector/snapshot_spec.lua tests/qa-inspector/client_spec.lua tests/qa-inspector/suite_spec.lua
node tests/qa-inspector/snapshot_ui_spec.cjs
```

## Human review of local snapshots

After a private local/combined run finishes or is stopped, open **Capturas locales del juego**. Choose a captured frame, optionally another snapshot of the **same case**, and compare the two local previews. Choose **Bien observado**, **Problema observado**, or **No concluyente** and enter an optional note (240 characters). **GUARDAR REVISIÓN LOCAL** appends a review explicitly attributed to `USER_REVIEW`; the vault displays recent verdicts and notes. A frame does not prove motion continuity or synchronization. Reviews are not automatic assertions and cannot change a suite outcome or any visual/network certification. They are bounded to 421 immutable entries; corrections are new entries rather than edits. Older images without run/hash metadata remain downloadable but cannot be reviewed.

Each newly stored JPEG has its own immutable local ID, a random per-consented-execution run ID, case ID, revision, attempt, dimensions, byte size and SHA-256 of the decoded JPEG bytes. The Lua receipt records the run ID and digest returned by the same local NUI; no additional network/server payload is created. **EXPORTAR EVIDENCIA Y REVISIONES (JSON)** explicitly downloads a local manifest containing image metadata and human reviews with the exact primary and optional comparison references. It contains no images (download JPEGs separately by their case and ref), no automatic grades, and is not a server-signed evidence receipt. Notes are local and may contain private text entered by the operator: review before sharing. **BORRAR CAPTURAS Y REVISIONES** requires two explicit clicks and removes both stores atomically. Browser storage version 2 adds the append-only review store and preserves previously stored images. No public observer, active automatic suite, or stale token can save a human review.

Host dispatch waits for the server's acknowledgement of the exact accepted catalogue case and selection revision. Rapid automatic local cases can hit the normal 100 ms selection-request throttle; the client retries only the same authorized selection every 250 ms for at most 3 seconds. A missing, stale or cancelled acknowledgement cannot launch a host process. The UI labels this wait `WAITING_SELECTION`, not actual headless execution. After a host-only run or automatic fixture teardown, explicitly clicking the current case again prepares a fresh local scene without needing to navigate away first.
