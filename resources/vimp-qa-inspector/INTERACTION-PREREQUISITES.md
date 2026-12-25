# Interaction authority and unresolved natural-item/effect prerequisites

Stable server core version 0.3.9 (20f8e410826e1e9a85990f3d9f6d190247a7b68b)
has NPC WorldSync-specific authority transitions. The interaction authority
case (QA.INTERACTION.AUTHORITY) now runs two exact existing server simulation
tests, separately from natural actions:

- npc_handover_preserves_entity_when_owner_releases
- npc_silent_handover_removes_when_no_one_reports

Both exact tests passed individually on the Windows Stable server-sim
binary (SHA-256
C24CFC1366A1152FEB9F6C84F1FCD307647ABBC3CDBBF2670FDB9ED0379767D3;
one test passed, zero failed, 200 filtered each). This is a valid NPC ownership
facet, not actual task recovery, real-game continuity or a shared prop handoff.
The completed headless route remains INCONCLUSIVE for the whole case.

## I2: giving an item or money

The official server-data resources do not expose a general validated inventory
or economy transfer endpoint. The documented GiveWeaponToPed and removal calls
apply to the local player only. PROTOCOL.md documents ground DROP/PICKUP with
one server winner, but that is a separate drop/pickup flow (W8), not direct
item or money transfer and does not prove actual inventory conservation.
Do not invent an inventory implementation in QA or mutate real profiles.
To implement I2, require a specific approved inventory/economy resource,
its exact server-authoritative transfer API, balance/item reads, transaction
idempotency contract, and two isolated disposable player profiles with approved
items/balances. Then exercise transfer, duplicate request, rejected recipient,
rollback and conservation, and verify cleanup.

## Natural prop pass, interruption and bag/hat pickup

CLIENT-API.md and PROTOCOL.md specify that a shared script prop is owned by
its creating client, keyed by owner and local id, and removed if creator
leaves. NetworkRequestControl transfers eligible nearby unoccupied vehicles;
it does not move shared prop ownership or NPC authority. Therefore simple
reattachment, script-root reparenting or object recreation is not legitimate
ownership transfer. To test PROP.PASS or natural item interaction INTERRUPT,
require supported item/prop ownership transition API with two live actors,
exact model/rig/item/slot hashes, a verified real engine interaction task,
state/phase/readback, cancel/recovery behavior and authoritative inventory
reads. If only a handoff animation is available, report it separately and
do not invent delivery or duplicate-item claims.

## W3 and QA.EXTRA.WORLD.EFFECTS

The own pinned native table lists the particle asset request/load/release
calls (RequestNamedPtfxAsset, HasNamedPtfxAssetLoaded, RemoveNamedPtfxAsset),
UseParticleFxAsset, DoesParticleFxLoopedExist, StopParticleFxLooped and
RemoveParticleFx. It has no verified typed StartParticleFx* call in this
build, and the approved server-data resources contain no verified effect
asset/name pair or safe starting sequence. The case stays blocked pending
a confirmed native start signature/hash and harmless local asset/effect ID,
own handle identity, actual existence/origin/duration witnesses and bounded
stop/remove cleanup. Never use range-wide cleanup that could alter unrelated
effects; no network/pixel claim until an actual remote observer sees it.

## Ground virtual-item pickup/drop and holster hand-state protocol facets

QA.INTERACTION.WEAPON.PICKUP and QA.INTERACTION.WEAPON.DROP both reference
the exact existing Stable server simulation test already used by W8
(a_dropped_weapon_is_seen_by_all_and_taken_once_with_20_percent_loss).
It observes the server's accepted ground item metadata across all negotiated
synthetic peers, refusal of a distant drop, a single common winner under
competing pickup requests, removal of the drop from server state, late-join
replay and timed expiry, and isolation from incompatible older peers.
It does not assert the original player's inventory removal, a physical
ground prop, the recipient's actual equipment, animation, or conserved
real inventory. The test passed once on the same Stable server-sim executable
above (one passed, zero failed, 200 filtered, exit 0). The two catalog cases
reuse that shared witness and must not be counted as two distinct test runs.

QA.INTERACTION.WEAPON.HOLSTER uses the existing rifle bot socket judge also
used by L5. In own Stable bot/src/synctest.rs and bot/src/judge.rs, that lane
reports the virtual held-item state transitioning between held and no item.
The independent receiver judge requires both held values and a LOADOUT node.
It does not assert body mount, concealment, exact visual attachment, hand
animation, holster clip, or actual inventory. The prior authorized L5
Stable loopback run of this exact shared lane passed in 55.125 s (1/1
lanes, exit 0, visual NOT_RUN); that is supporting protocol evidence, not a
new separate HOLSTER execution. All three routes are partial and remain
INCONCLUSIVE as full gameplay cases even when the headless check passes.
