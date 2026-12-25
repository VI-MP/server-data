# What is still needed to complete every QA case

The catalog is not a pass list. Use `python tests/qa-inspector/audit_coverage.py --require-complete` from the repository root to obtain the current inventory and enforce zero missing/partial routes. An executable **partial** route is still not complete. A network receipt, mocked native, headless unit assertion, or screenshot is not proof of remotely rendered animation or physical behavior.

For live certification, use a private unlisted lab, two independently identified consenting actors when applicable, a real game receiver, known model/rig and build, bounded setup/cleanup, and matching source/receiver evidence. Only case-specific assertions may promote an adapter. Missing APIs and unavailable fixtures remain blocked.

## Exact inputs that unlock remaining adapters

The following groups identify the test dependencies rather than substituting a generic action. IDs that later gain a partial route still require the remainder below. Consult the linked specifications and current coverage audit; never infer coverage from this table.

| Case(s) | Required verified fixture or API |
|---|---|
| L8, L12, QA.EXTRA.GESTURE.LOOK | Working pointing and head/eye look-at call/clip, compatible ped rig and ABI; actual independent target/readback and root heading preservation. [Locomotion](LOCOMOTION-PREREQUISITES.md). |
| L13, I4, I1, VIS.ANIM.INTERACT_PAIR, QA.EXT.TRAINER.GROUP.EMOTE | Real two-actor carry/drag/greeting/handshake or coordinated emote API with paired phase, consent, relative position/contact, interruption and restoration; independent observing client. |
| C10, C16, C19 | Exact in-game virtual projectile payload/readback, armour state transition, and attributed actual rendered impact/glass readback, respectively. [Virtual combat](host/GAME-COMBAT-ROUTES.md). |
| K8 | Known compatible vehicle model and actual hydraulics/suspension control plus corresponding state readback, not an unrelated suspension movement. |
| X4, X5 | Verified owned-car/NPC collision fixture with actual contact and shared NPC response; exact peer-to-peer ped collision/push event or physical readback with cooperating participants. Never target arbitrary players or shared NPCs. |
| W3, QA.EXTRA.WORLD.EFFECTS | Verified typed local particle start call, asset/effect ID, existence and cleanup. [Interactions](INTERACTION-PREREQUISITES.md). |
| W5, W10, W11, QA.EXTRA.WORLD.BREAKABLE | Known harmless isolated breakable/effect model and supported game event, visual-decal or fluid/effect existence readback, and sound event with observed legitimate game audio. No guessed native or synthetic screen effect used as proof. |
| P2 | Exact police pursuit stimulus, ownership, pursuit/target readback, area migration and actual remote continuity; generic crime state is not pursuit. |
| I2 | A server-authoritative testable inventory/economy API, disposable accounts and item/balance conservation including duplicate and rejected transactions. [Interactions](INTERACTION-PREREQUISITES.md). |
| QA.INTERACTION.BAG.PICKUP/EQUIP/CARRY/DROP, HAT.PICKUP/REMOVE, OUTFIT.PUTON/REMOVE, PROP.HAND/PASS, INTERRUPT | Working same-build natural item pickup/equip/put-on/pass/drop native sequence; exact approved model and rig, bone/slot and offsets, phase/time state, inventory/authority and interruption/cleanup. Attach/reparent alone is not a real natural pickup. |
| QA.EXTRA.WATER.TRANSITION | Valid safe water-surface/depth query and shallow/deep fixture, actual engine swim/diving transition and flags, observer and safe teardown. [Locomotion](LOCOMOTION-PREREQUISITES.md). |
| QA.EXTRA.STATE.SURFACE | Known reproducible surfaces and exact supported surface/material readback, actual crossing and observer response, not just position or floor height. |
| QA.CLIENT.MAP.COMPOSITE | Mixed local/shared entity scene with stable independent network IDs, actual render, streaming/reentry and cleanup. Separate owned-prop tests do not prove a full mixed map. |
| QA.CLIENT.CAPTURE.UI | Actual documented rendering pipeline for including/excluding user-consented NUI pixels from game-only capture; back-buffer JPEG alone is not the UI composite. No desktop capture substitute. |
| VIS.ANIM.UPPER_LAYER, RATE, PARAM_PHASE, QA.EXT.ANIM.PHASE.CALIBRATION | Authorized working dictionary/clip and compatible rig, exact animation blend/layer/rate/phase read/seek API with actual expected motion and independent sampling. [Animation requirements](VIEWER-AND-ANIM-PREREQUISITES.md). |
| VIS.ANIM.PROP_CONTACT | A genuine item/equipment action with hand/bone relative contact and both actor/observer evidence. A scripted attach is insufficient. |
| VIS.ANIM.STREAM_RECOVERY | A real actor executing a known animation while another client streams out/in and proves stable identity, phase and continuity with bounded latency. |
| QA.EXT.TRAINER.PERF.ATTRIBUTION | Actual per-resource engine/tool workload metrics and controlled baseline/loaded comparison; global FPS alone cannot attribute overhead. |
| QA.EXT.TRAINER.TARGET.BONE, TARGET.NESTED, WALKSTYLE.RESTORE, OUTFIT.THUMBNAIL | Working verified bone/target/menu contract, exact movement-style reset/readback or disposable wardrobe/camera preview fixture, respectively. [Trainer requirements](TRAINER-TARGET-PREREQUISITES.md). |
| QA.EXT.TRAINER.PLUGIN.VERSION, QA.EXT.VICEX.MOCK.LIFECYCLE | Explicit first-party or authorized plugin contract/version interface, mock implementation provenance and lifecycle hooks. No unverified third-party dependency or guessed ABI. |
| QA.EXT.TRAINER.HUD.RESTORE, QA.EXT.NUI.STACK.OWNERSHIP | Actual native/game HUD state restore and cross-resource focus/overlay ownership with real browser/game observation. Unit tests can cover state semantics only. |

The most helpful input from a contributor is a minimal existing working Lua/C++ example **on the current build**, plus exact documented signatures and model/rig/clip identifiers. Provide observed before/after state and the cleanup sequence. A runtime failure or absent capability is valuable evidence and should remain a separate BLOCKED outcome. Do not collect private paths, account IDs, unapproved captures, copyrighted game files, or third-party code with unclear rights.

## Evidence criteria for partially automated routes

- Protocol: exact sender/observer IDs, payload state, count/order, loss/rejoin and continuity; real socket or in-memory witness.
- Local scene: verified native call, actual model creation/visibility/readback, bounded latency, safe fixture ownership and cleanup; distinguish calls from observed physical results.
- Visual: two real game clients or explicit actor/receiver lane as applicable, consistent timestamps, camera/FPS and screenshots or video (with consent); score the **specific** motion/animation, not packet receipt.
- Whole case: all applicable criteria; a missing observation must not be displayed as PASS. Pure server-only cases may use exact server witness with visual marked not applicable.
