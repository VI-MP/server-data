# QA.EXT.SPECTATE.SCOPE: standalone real server scope recipe (partial)

This is an opt-in, no-game, real UDP transport test. It starts a disposable
IPv4-loopback VI:MP Stable server, four synthetic script-capable peer
connections with the normal protocol handshake, and a narrow console-only
fixture. There is no public address argument, external server, actual user,
scope change outside the lab, or game launch. The supervisor validates the
owned listener before sending console commands. The server resource requires
masterlist off, explicit QA fixture opt-in, loopback endpoints, the exact
synthetic roster and ordered phase names. It takes no arbitrary player IDs.
The Inspector grants normal local QA permissions, and each peer requests and
receives its own actual permission event. The protocol probe then measures
its own received entity membership, not just the server's command log.

Run from the repository with an explicitly authorized Stable v0.3.9 server
binary and matching own source checkout at tag commit
20f8e410826e1e9a85990f3d9f6d190247a7b68b, using Python 3.11+ and Cargo
with the required local dependencies. Build is offline.

    python tests/qa-inspector/scope_lab/run_scope_lab.py --server-bin /path/vimp-server --server-sha256 EXACT_SHA256 --proto-dir /path/own-stable/proto --workdir /new/empty/lab-directory

The work directory must not exist before the run. The source directory must be the proto crate under the exact clean own
Stable release git checkout; the host runner verifies HEAD and proto status. The server binary digest is checked against the supplied value.
The output summary, build/server/probe logs and temporary resource are saved
there. Exit 0 means the headless scope invariant passed, not visual or voice
certification. Nonzero means blocked/failure.

## Receiver-side criteria

Watcher S at x=0m, near witness A at x=10m, watched target O at x=5,000m,
far witness B at x=5,020m. Five repeated receiver membership readbacks in
each of the following nine bounded phases:

- Baseline: S sees A only, never O/B.
- Watch O: S sees A+O+B; O does not now see S.
- Move O to routing bucket 5: S retains A only. The Stable API stores the
  watch relationship but filters watched-area scope by equal bucket; it
  does not promise that the setter throws for a bucket mismatch.
- Return O to bucket 0: S sees A+O+B again.
- Retarget A: S sees A only, stale O/B removed.
- Watch O again: S sees A+O+B.
- End via VimpSpectate(S,0): S sees A only.
- Watch O once more: S sees A+O+B.
- O sends normal BYE: no manual scope clear; S returns to A only.

This is the player-replica portion only. It does not certify voice packets,
props/vehicles/NPC membership, camera framing, optical render, or fresh
rejoin semantics. The core's existing in-memory spectate scenario verifies
shared props and rate under loss; this standalone recipe does not
claim those distinct additional witnesses. No protected assets are required.

## Actual Windows run, 25 Dec 2026

Exact same Rust protocol source and server fixture here were built and run
with the private Stable 0.3.9 Windows server in a separate disposable lab.
All four ordinary grants received; all nine phases passed with five receiver
membership samples each and no reverse watcher visibility (45 sets). Both
test processes ended; the server was deliberately stopped by its supervisor.
No external instance, user/game process or production settings were changed.

Stable server SHA-256:
356d6a639c071fa8381d2cf28297e85488378c21b9b4a8d4fdaa1bf81f7af092

Test probe SHA-256 (Windows):
11afa1ceb22695712805a0a5acfffdbbe85de7c00acf3493c10d5fddfb7dd432

The host-integrated version now uses the same fixed Rust and server fixture
sources under resources/vimp-qa-inspector/host/scope_lab. Its supervisor is
covered by Python tests; the earlier actual run used an equivalent isolated
supervisor, not the newly integrated bridge path.

## Inspector integration

Start the operator-owned host bridge on a private QA lab with the normal
explicit host configuration and additional opt-in arguments:

    python qa_host_bridge.py --results /private/evidence --server-bin /path/stable-server --scope-repo /path/own-stable-checkout --scope-server-sha256 EXACT_SHA256

The exact checkout must be Stable commit shown above and clean under proto.
The server digest is independently checked before spawning anything. No NUI
or network argument can change binary, checkout, port, roster, coordinates,
commands, timeout, or process ownership. Existing bridge cancellation reaches
each bounded wait and offline Cargo build; all owned peers and server are
stopped. Without both scope options, the recipe returns BLOCKED. Its headless
verdict is separate; the overall case remains INCONCLUSIVE even after scope
PASS because voice, visual, other entity classes and fresh rejoin remain.
