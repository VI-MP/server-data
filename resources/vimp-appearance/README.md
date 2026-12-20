# Character studio

Run `ensure vimp-appearance` after `chat` on a VI:MP freeroam server. Use a recent client
with NUI, body and outfit editing enabled. Stand on foot, open chat and type `/character`.

- Pick a female or male base. Changing models starts a new selection.
- Adjust height, body fat and muscle. The sliders are relative to each model.
- Search tops, shorts or shoes by label or item ID. Each model has four choices per category.
- Use the arrows to orbit and Zoom for a closer view when the camera is available.
- **Save character** stores one selection per player license on this server. Wait for confirmation.
  The resource reapplies it after the next connection. Esc closes the editor and keeps the live
  preview for this session. Other players may see preview changes to models and clothing.

The server validates the model, ranges and item indices, then saves a small profile in resource
KVP. A zero item index leaves that slot alone. This does not snapshot the rest of an outfit.
Keep existing catalog indices stable when adding items. Item IDs were cross-checked against
[Save Garage's item reference](https://github.com/HelloMoon-1/save-garage/blob/main/engine/itemcatalog.py).
No game files are included.

VI:MP handles model and outfit sync. Saved proportions use player state and are applied to each
remote ped as it enters scope. Avoid running other model or body controllers at the same time.
The game can reject a garment or ignore a control on a particular model.

## Verification

Run `lua5.4 tests/studio.lua` and `node --check studio.js` in this directory.
In game, try both models, all tabs and the camera. Check control returns after Esc, death and a
resource stop. Save, reconnect and compare the look from a second client, including after leaving
and re-entering scope. Confirm that a different account starts with its own appearance.
