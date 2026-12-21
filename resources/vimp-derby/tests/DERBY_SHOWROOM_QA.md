# Derby Garage release checklist

Run on a staging copy, never production first. Record core client SHA, server-data SHA, OS (Windows/macOS + VODKA build), viewport and both client/server logs. Use two accounts (A, B) and a second client observing the world. Keep the deployable artifact undisturbed until the gates below pass. Save a 15-second capture spanning open, preview, equip and Escape; use Presentation timing, not an NUI data polling frequency, for motion checks.

| Case | Procedure | Expected |
| --- | --- | --- |
| Physical access | From outside the garage, another floor, inside a vehicle, and while participating in Derby, try opening the garage. Then stand on foot inside the configured garage. | Only valid on-foot position opens it. Standing in the garage, browsing and equipping do not add to any queue. Joining an arena still requires its own pad. |
| Native showroom with provider | Open in Windows. Browse all enabled models. Rotate using Q/E and pause. Repeat at 1920×1080 and a scaled UI. | The scripted camera shows the real car. Rotation is smooth and stops after the turn. |
| Default catalog | With no showroom provider, switch the two stock models with the arrow keys. Rotate each with Q/E. | Each model has a distinct illustrated 3D preview. Custom IDs without artwork still support selection. No game vehicle is spawned. |
| Grid camera | Stage a round, then repeat with cancellation. | The orbit uses the driver's frozen car and ends before the last two countdown seconds or immediately on cancellation. |
| Pause map | Visit the lobby, garage and entry. Reopen the map during a round and after cleanup. | Supported clients show a Derby Arcade tab with venue labels. The circular arena radius follows shrinkage and disappears after the round. |
| Two-client isolation | As A, select a preview and rotate. As B, keep another real vehicle nearby and watch A. Repeat with B entering the garage. | No preview vehicle appears on B's client, no ownership/seat changes for A or B, and cleanup does not delete existing cars. Both players can browse separately. |
| Preview vs equip | Note the current equipped model, browse B then C without pressing Equip, close and reopen. Then choose B, press Equip once, wait for server confirmation, close and reopen. | No server selection event during browsing. Equipped model changes only on server acknowledgement; pending/rejected requests never look equipped. Confirmed B remains equipped. |
| Persistence and race spawn | With A's confirmed selection, reconnect as A; reconnect using B; then stage a real two-player round with A. | A retains B-model; B gets its own preference/default; locked preparation creates A's selected vehicle. If paint is in scope, verify actual chosen paint, not only the displayed swatch. |
| Stale/failed load | Rapidly select adjacent models, Escape while one is loading, then reopen immediately. Repeat with a known failing load in a staging fixture. | Latest preview wins; a late load cannot restore the camera or leave a car behind. Failed preview is explained without saving/equipping a different model. |
| Cleanup | Close via Escape and close button; walk/teleport out; try round preparation and resource stop/restart. After each attempt, use normal movement, mouse and gameplay camera. | Camera returns to gameplay, focus releases, only owned preview vehicles/cameras disappear, and no screen stays black or frozen. Round staging is not blocked. Repeat two complete cycles. |
| Existing scripted camera | Open from a resource that legitimately owns a scripted camera. | Showroom refuses or yields cleanly without resetting or destroying another resource's camera. |
| Mac without NUI | On the Mac that can already chat, run /dd autos. On foot in the garage run /dd auto <listed-id>. Repeat outside, in a vehicle and during an active round. | A private list/ack appears; the choice uses the same validation and persists. No invisible browser takes input on unsupported builds; no showroom optics are claimed where the browser is missing. |
| Queue and gameplay regression | Walk onto one marked arena pad, wait for dwell, step off and repeat; join a match and use the charged ram. | Only the selected arena queue changes. List/equip/showroom never changes countdown, position or enrollment. |

## Merge gates

1. Existing server, Arcade, client lifecycle, marker and zone Lua suites green.
2. New showroom native mocks cover fresh preview, timeout/replacement, camera ownership, cleanup and no unexpected network event. UI tests cover distinct preview/equip actions and Escape.
3. Test a real staging client before claiming camera quality, exact FPS, non-replication, Mac compatibility, or deploy readiness. A headless Lua pass does not verify GTA natives, CEF compositing or visual cadence.
4. Submit capture plus both logs for any failure. Mark unsupported/untested cells explicitly. Keep the current Derby resource and its preference backup available for rollback.

