# Local script-prop mechanics (partial routes)

These four cases run automatically in the private local-visual loopback
Inspector. All models are checked with `IsModelValid`, `IsModelAnObject` and
`GetModelDimensions`; the primary model name is the repository-owned mapdemo
default `prop_barrier_windsock_01a`. It is not assumed to exist in every build.
If it fails bounds/type checks, fallback is read-only ambient model discovery
only where the separate private discovery grant allows it. Nothing touches that
source object. A clear, flat scene and local entity pools are required.

- `QA.EXTRA.PROP.COMPOUND`: create one owned local QA ped, one local child prop
  and one local independent control. Call the typed attachment API on the
  ped root (bone 0), move the parent once using bounded script translation,
  verify child-to-parent handle and relative position plus unchanged independent
  prop, detach, re-attach and detach, then delete all own fixtures. This is NOT a
  natural pickup/hand/hat/bag or locomotion animation and does not prove observer
  replication or bone-specific appearance.
- `QA.EXT.ATTACH.REPARENT`: create two distinct local peds and one unique local
  child, verify both parent relationships are exclusive (A → detached → B),
  move each parent independently and observe the expected child's relative
  transform and unaffected other parent across four consecutive reads. Delete
  detached A only after B owns the child and confirm B and child are unchanged
  across another four reads. Finally detach and remove the remaining own
  fixtures. The fixed graph does not accept arbitrary handles or cyclic links;
  no unsafe engine calls on foreign entities. This covers local script-root
  reparenting only, not bone-specific mounts/carry animation or network handover.
- `QA.EXTRA.PROP.DYNAMIC`: spawn one local dynamic and one local frozen control;
  keep collisions disabled, request a bounded low-speed velocity, measure actual
  translation/speed, check the frozen control did not move, restore freeze and
  observe repeated settled readbacks. The motion is limited to a short private
  interval and all fixtures are deleted. There is no claim about collision,
  physical contact, ground settling, natural interactions, or remote physics.
- `QA.EXTRA.PROP.LIFECYCLE`: two sequential owned local generations must have
  no network ID, confirm deletion and re-create from the same verified model.
  This is the local-only control part, not evidence about absence on a remote
  observer, shared/late-join lifecycle, or resource reload behavior.

All completed routes return local `INCONCLUSIVE` and explicit metrics, not PASS.
Failures in native readback, capabilities, scope, fixture bounds or ownership
are BLOCKED. Cancellation deletes only confirmed own local fixtures; child
first in compound cleanup, no arbitrary attachment/detach of world objects.
No manual intervention occurs once a valid fixture is selected.

## Source evidence for typed calls

Own VI:MP source commit `8ad6933f62c604020bf4eb75e937ad7e924cb946`:
`client/scripts_test.cpp::propTest` verifies both coordinate/vector overloads
of `AttachEntityToEntity` and dynamic `CreateObject` flags at the Lua boundary;
`client/carry.h` uses ped root bone 0, `false,false,false,true,2` and verifies
`IsEntityAttachedToEntity`; `client/propsync.h` unfreezes a prop for attach and
uses `DetachEntity(prop,true,true)` then freezes it. `client/natives_fivem.inc`
lists the typed entity readbacks, vector velocity and no-offset coordinate setters;
`client/animsync.h` uses `SetEntityCoordsNoOffset(entity,vector,false,false,false,-1.0)`
and `SetEntityVelocity(entity,vector)`. The committed SDK docs give the
64-bit model key and local/network `CreateObject(...,dynamic)` contract.

`L3` needs a verified hand bone/prop pair, while true bag/hat/wardrobe/pickup
Interaction cases require their own real engine task and item/model IDs. This
module deliberately does not stand in for them. Their blocked status is retained.

Other unresolved composite cases:

- `QA.EXTRA.STATE.SURFACE`: direct wetness setters/clear calls are listed, but
  neither a natural traversable wet/dirty/clean scene nor an independent ped
  surface-state getter is verified. Require a build-specific, reproducible safe
  terrain/material route and an independent surface-state or visual witness.
  Vehicle dirt APIs do not establish ped clothing surface state.
- `QA.EXTRA.WORLD.BREAKABLE`: a fragment-bone break callable is listed, but
  no confirmed owned breakable fixture with bounded debris lifetime and
  independent fragment-state readback exists here. Require an authorized
  model/hash, local-only fragmentation semantics, observable intact/broken
  oracle and own debris enumeration/cleanup, before stimulating such effects.
- `QA.EXTRA.STREAM.SCENE`: individual local ped/prop/vehicle creation is not
  evidence of streamed composite scene correctness. Local ped clothes are not
  settable by the documented local-player wardrobe API. Require a real
  owner/observer pair, verified shared fixture/model/outfit identities and
  ordered enter/exit/late-join observations; avoid altering the viewer's
  appearance to pretend a shared NPC outfit is supported.

Run from repo root:

```sh
python tests/qa-inspector/run_lua.py tests/qa-inspector/prop_mechanics_spec.lua
```

The tests substitute native functions, exercise exact argument shape, verify
owned cleanup and negative/error/cancel cases; they do not launch a game.
