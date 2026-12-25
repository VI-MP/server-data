# Local NPC and controlled world scenarios (partial routes)

These local probes run as finite scenarios in the private loopback Inspector.
They use the existing verified local non-player fixture model and native task
readbacks, not bots pretending to be actual engine AI. No global relationships,
wanted level, weather, ambient population, or world objects are modified.
All positive local results remain `INCONCLUSIVE`; visual and remote claims
require separate evidence.

- `N4`: owned ped starts actual seated and standing cellphone engine scenarios,
  holds exact hash flags, exits and stands between each. No bench/smoking claim.
- `QA.EXTRA.NPC.SCENARIO`: initial stand, exact seated scenario, observed exit,
  actual `TaskWalkAway` with bounded travel and walking flag, then stand again.
  Owner transfer, re-scope and native AI continuity are not tested.
- `QA.EXTRA.GESTURE.NATURAL`: actual in-place ground seated engine scenario
  and return to standing; never a fake emote clip or a point/bench claim.
- `QA.EXTRA.ACTION.DEVICE`: actual standing cellphone and cellphone-camera
  scenario flags, confirmed stop of each. Device mesh, attachment, audio,
  flashlight/fishing, and remote pose are not inferred from scenario flags.
- `QA.EXTRA.NPC.GROUP`: two different local non-player handles in a bounded
  clear area. Turn both toward one another using the engine native, measure
  expected root yaw; disperse each away from the other, verify actual walking
  flags, displacements, increased separation and final stopped state. This is
  separately tasked local behavior, not proof of game-generated group AI,
  conversation or network continuity. No group/relationship changes.
- `W6`: one local tiny dynamic script prop contacts another in a clear private
  scene. Explicit **long-suite** grant required. Model is the repository-owned
  mapdemo default; every bounding dimension must be within 0.05–0.80m or the
  case blocks, without guessing a model. Both props are initially frozen and
  collision-disabled, then enabled only in the checked clear scene, allowed to
  settle; require exact pair-touch native plus target displacement/rotation
  after contact, reject a moving pre-contact baseline, freeze and disable
  collision before cleanup. No damage to, or mutation of, ambient objects,
  player, NPCs, vehicles or built map; no vehicle impact/network claim.

The NPC route checks current fixture ownership, exact model and private literal
loopback, finite viewer/position/readbacks, nearby pool clearance and ground.
Contact uses tighter model bounds, a short (<=800ms stimulus) low-speed local
scene and repeated neighborhood/ownership/velocity checks. Cancellation first
freezes and disables collision on still-confirmed owned contact fixtures and
then deletes own entities only. Any unsupported native/model/clearance or failed
readback remains BLOCKED. Real engine behavior needs a real private game run.

## Verified project API sources

- Scenario identifiers and exact `TaskStartScenarioInPlaceHash(ped,hash,-1,true,0,0.0,false)`
  use the existing reviewed `locomotion_next.lua` fixture facts from the user's
  own trainer and `client/pedactivity.h`. `TaskTurnPedToFaceCoord`, `TaskWalkAway`,
  `ClearPedTasks`, `TaskStandStill` and heading radians are the same verified
  calls used by `locomotion.lua`/the own `CLIENT-API.md`.
- VI:MP pinned source `8ad6933f62c604020bf4eb75e937ad7e924cb946`:
  `client/natives_fivem.inc` typed `IsEntityTouchingEntity(entity,entity)`
  and `SetEntityCollision(entity, bool, bool, bool)`; `client/vimp.cpp`
  invokes that exact collision readback and uses `SET_ENTITY_COLLISION(...,TRUE,TRUE,FALSE)`;
  `client/trafficsync.h` likewise uses the exact enable flags. The existing
  `PROP-MECHANICS.md` records the project `CreateObject` dynamic flag and
  typed `SetEntityVelocity` evidence. The known mapdemo model is validated at
  runtime; availability or suitable dimensions are never assumed.

Run local mocks from the repository root:

```sh
python tests/qa-inspector/run_lua.py tests/qa-inspector/npc_scenario_spec.lua tests/qa-inspector/npc_group_spec.lua tests/qa-inspector/prop_contact_spec.lua
```

No known safe, actual task/asset ABI yet for W2 spreading fire, W3 particles,
W5 hydrant/gas, W10 environmental marks, W11 whistle/ambient speech, W12 shop
interaction or P2 police chase. Those remain blocked rather than using fabricated
stimuli or unsafe global side effects. The requested natural bag/hat and item
interactions likewise require a real engine task/native argument and fixture.
