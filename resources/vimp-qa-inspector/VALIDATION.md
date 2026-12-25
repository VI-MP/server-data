# Candidate validation ledger (2026-12-25)

These are observed scoped results for the draft, not a declaration that all gameplay cases passed.

| Execution | Result and boundary |
|---|---|
| Actual Stable v0.3.9 server and matching bot, 39-case socket batch | 39/39 headless PASS, zero failures, visual NOT_RUN. Earlier private build also 39/39. |
| Stable exact server simulation executable | 200 passed, 0 failed, 1 intentionally ignored (printed fight table), 24.65 s, exact server-data submodule and guard fixtures present. The two earlier attempts were missing fixtures, not a passing run. |
| Exact server-sim recipe selectors | 24 incorrect unqualified names (31 references) repaired; all 101 distinct selectors then matched the actual `--list` inventory of 201 tests. |
| Real private bot scenarios | 9 distinct scenarios, 36/36 RTT rounds (0/40/100/200 ms); no rendered client. |
| Integrated spectate scope fixture | Actual Stable, four normal synthetic peers, nine phases × five samples = 45 receiver membership observations; headless PASS, voice and visual NOT_RUN. |
| D04/D06 real server-only fixtures | Complete-server PASS for crash/restore and SQLite migration/rollback assertions respectively; visual not applicable. H03/R09 scoped PASS separately. |
| D07 lock/heartbeat fixture | FAIL: approximately 5.58 s stall during locked SQLite access despite restored integrity. Do not hide this behind passing bot or simulator results. |
| Private masterlist fixture M01 | Real local Stable heartbeat, two bots, private HTTP fixture TTL/disabled checks; not production masterlist. |
| Exact source-side C++ checks | Mapper parser/placement fake-game suite, pause clock (16), outfit preservation/refusal (126), HUD restore (18); actual engine/render not exercised. |
| Exact source-side Rust checks | FocusState cross-resource state ownership (12), protocol streaming paths/names (2), and selected test assertions included in Stable server simulation; no actual NUI or visual proof. |
| Real Chromium local DOM/storage | Inspector, locale/role, loadscreen lifecycle, DUI and snapshot/review storage. Game-native callbacks and images in browser tests are synthetic. Native capture/WebView2 remain separate. |
| Local Lua and host contracts | Mock/native-boundary test suites and the exact fixture-dispatch registry verified. Coverage is declared route inventory, not results or live certification. |

Stable build commit: `20f8e410826e1e9a85990f3d9f6d190247a7b68b`.
Stable server SHA-256: `356d6a639c071fa8381d2cf28297e85488378c21b9b4a8d4fdaa1bf81f7af092`.
Matching bot SHA-256: `bccdab6bd551890570f19ac97c2c1ed14f9a58420c1b27e492a9bdaff07ed621`.
Exact server-sim test binary SHA-256: `c24cfc1366a1152feb9f6c84f1fcd307647abbc3cdbbf2670fdb9ed0379767d3`.
Stable server-data reference: `2415c50efaa0ccbc2fc7e25dc63b0079b113090d`.

The live runs were isolated and unlisted; no public server restart, game launch, or release deployment was performed for this patch tranche. Do not merge this draft solely because its tests are green. See [remaining case requirements](REMAINING-CASE-REQUIREMENTS.md) and rerun the completion gate; real game actor/observer evidence is still required.
