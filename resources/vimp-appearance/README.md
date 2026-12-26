# Character studio

Run `ensure vimp-appearance` after `chat` on a VI:MP freeroam server. Use a recent client with
NUI, body and outfit editing enabled. Stand on foot and type `/character`.

To change with one line instead, on foot: `/look cs_abel` (part of a name lists the looks that have it),
`/look random`, `/look random cs_a`, `/look next`, `/look prev`, `/look near` (as the nearest person),
`/look male`, `/look female`. It is not saved. To see how others see each look, start bots that dress as you:
`vimp-bot --server 127.0.0.1:7788 --count 5 --copy-look <your name>`; the first wears what you wear, the next ones
what you wore before.

- **Build** selects either protagonist, presets, height, body fat and muscle. Changing models
  starts a new selection. Reset clears individual offsets and restores neutral proportions.
- **NPCs** searches 2,202 candidate model names and categories. Nearby refreshes the list of
  cataloged human NPCs in the local game, closest first, excluding players and dead peds.
  On builds other than 1.0.2.1 the pool may only include networked peds. This switches the
  player's base model. The original NPC, its clothes and its randomized details stay separate.
- **Details** exposes the named controls reported by this model. An individual adjustment
  overrides the corresponding general slider until cleared. Some peds have no named controls.
- **Style** searches 6,184 candidate item IDs in 39 categories, filtered by fit. Select a
  category or search an eight-digit hexadecimal ID. Each edit must appear in the live outfit
  reader before it is recorded. Availability, combinations and replication of cosmetics
  vary by build and model. Some items including tattoos may never appear in that reader.
- Orbit or zoom when a scripted camera is available. Esc closes the studio and keeps the
  live preview until reconnect. Other players may see model and clothing previews.

**Save character** stores one profile per license in server KVP. Wait for confirmation.
On reconnect the resource requests the saved model and replays selected pieces by slot.
When the client supports outfit references, the resource also stores a private base snapshot.
It waits for the model, requests that base and waits for completion before applying body
adjustments and individual pieces. The client rejects snapshots from another build or model.
If the game returns no references, the editor caches the most recent worn item IDs and
variants locally, scoped to this server address and resource. Only a lookup tag goes into the
server profile. The list is replayed only for a matching tag, build and model on the same
client. An older client, a different device or an unavailable capture can leave a randomized
base. Neither path guarantees an exact face or hair match.
The game can reject a model, drop a conflicting
piece or ignore a body offset. Avoid running other body controllers at the same time.
The server checks models, control names, ranges, item IDs and slots. Existing three-index
profiles load through the original tables in catalog.lua. VI:MP handles model and outfit
sync. Clients apply saved proportions from player state as remote peds enter scope.

## Data

The model names and item ID, category, fit and replacement slot mappings are derived from
[ACDevkit/Kerosene](https://github.com/ACDevkit/Kerosene/tree/c5e0897c3905ed29cdff0ec25c53644d6752c7ee)
(data/peds.txt and src/wardrobe_catalog.inc). See LICENSE-Kerosene.txt. Regenerate from that
checkout with `node tests/generate.cjs <checkout>`. No game assets or localized game text
are included. The original 24 IDs were cross-checked against
[Save Garage](https://github.com/HelloMoon-1/save-garage/blob/main/engine/itemcatalog.py).
Body control names follow VI:MP's client/bodynames.h.

## Verification

Run `lua5.4 tests/studio.lua` and `node --check studio.js` here. Try both protagonists, a
nearby ped and a catalog model on foot. Change body details and clothes, save and reconnect.
Check camera cleanup on Esc, death and resource stop. Compare from another client after
leaving and entering scope. Verify a different license keeps its own profile.
