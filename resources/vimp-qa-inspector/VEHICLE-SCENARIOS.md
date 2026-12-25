# Automatic private vehicle fixtures

These scenarios run on isolated private loopback grants only. They use verified VI:MP API/native calls and own fixture entities. No player input is required after selecting the case. A local readback is **not** a synchronization certificate.

- `V1`, `V4`, `V9`, `QA.EXTRA.VEHICLE.NATURAL-ACCESS`: issue a real native driver entry and stationary exit; require exact seat and vehicle relationship readback, then on-foot readback. No direct seat warp fallback. Passenger entry is exercised by `V7`; moving jump-out and rolling-on physics remain unverified.
- `V7`: choose a confirmed free passenger seat, enter/exit naturally, and verify that exact seat, not just a generic occupant flag. Remote player passenger replication remains unverified.
- `V5`: with an explicit `grant-suite`, inspect a level, clear corridor, enter a local owned vehicle, issue two low-speed native drive tasks in different directions, and verify actual displacement and two natural stops before freezing for final inspection. Motion or stopping failures report `BLOCKED`, never a fake pass. Drift, handbrake, burnouts and remote interpolation remain unverified. Use an open private lab scene; unsuitable or occupied ground blocks the attempt without moving ambient vehicles. The ordinary grant cannot initiate this moving fixture.
- `QA.EXTRA.VEHICLE.SIGN-PLATE`: on documented `lowline`, verify initial and updated plate, set patrol sign before livery, wait at least 400 ms, apply documented livery and verify sign and plate prefix. This proves no remote sign/livery replication.

All intermediate native tasks report `RUNNING`; only the terminal local evidence reports `INCONCLUSIVE`. Ownership, occupancy, capability, and scene checks fail closed. Cancellation cleans owned entities and stops an owned moving fixture if identity and seating still permit it. Foreign or shared handles are never intentionally frozen or deleted.

Mock scenario regression: `python tests/qa-inspector/run_lua.py tests/qa-inspector/vehicle_scenario_spec.lua`. The test doubles exercise the native call contract, two-leg movement/readback, no-warp timeout, grant gating, sign/livery order, failure, cancellation, and foreign entity guards. No live-game animation was certified by these tests.
