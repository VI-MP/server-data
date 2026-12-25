# Viewer receiver baseline and animation evidence boundaries

## QA.PERF.VIEWER (private lab, partial)

Bind a consenting second actor from the private server console:

```
qa_inspector bind <viewer_id> QA.PERF.VIEWER <actor_id>
```

Both participants need the appropriate private grants and the actor voluntarily
uses /qa_observe_me. The viewer selects the case after binding. The case starts
automatically when the private binding arrives, even if the actor is initially
not present in the viewer's scene. The actor remains free to move; no teleport,
culling, focus, model request or NPC/player mutation is performed. An unlisted
lab and a distinct actor in the same bucket are required. Public observer mode
never executes this measurement or receives its private model metadata.

The server sends the known exact model key as 16 hex digits; unknown key blocks.
Timing starts upon local receipt of that binding. It records initial model
residency, time to residency, time to the actor's matching exact model/handle
and time to the first of at least three consecutive native visibility,
onscreen and alpha samples sustained for at least 100 ms from a fixed own
Inspector camera. A model/actor change, revocation, invalid read, missing camera
or 8 s timeout blocks/aborts. This is neither network-ingest timing nor actual
first-pixel evidence. An initially resident model is explicitly not cold.
No prefill request is made; a separately controlled same-model prefill profile
with a consented actor's scope reentry, actual renderer capture and independent
network/native timestamps still needs a private run. The automatic single-client
suite cannot supply a separate actor and blocks this lane. No visual PASS.

## Exact animation prerequisites

Reference: own VI:MP CLIENT-API.md, Emotes and TaskPlayAnim; own
natives_fivem.inc. No third-party clips, hashes or guessed signatures.

| Case | Verified knowledge; remaining requirement |
|---|---|
| VIS.ANIM.RATE | TaskPlayAnim accepts duration in ms and -1 until stopped; own docs say blends, flags, rate and locks are not used. A natural-rate baseline requires a known authorized dictionary/clip for the exact game build/rig, exact independent playback readback, reference duration and actual video. Slow/fast/pause only after own verified rate/pause API. Do not infer clip speed from packet cadence. |
| VIS.ANIM.PARAM_PHASE | Catalog declares GetEntityAnimCurrentTime as return f, arguments eii. That declaration does not validate normalization, phase wraps, layer semantics or a particular clip; own public API does not define seek. Need compatible verified dictionary/clip, tested getter semantics and phase setter if initial offset is exercised; actual reference phase landmarks and viewport evidence. |
| VIS.ANIM.STREAM_RECOVERY | EMOTE protocol timing and late join do not prove stream-out then stream-in, LOD or pose continuity. Need authorized actor performing verified clip across real receiver scope exit/reentry, exact identity/animation epoch, streaming and visibility evidence, comparison with current actor phase. The viewer baseline above is not a substitute. |
| QA.EXT.ANIM.PHASE.CALIBRATION | Need verified phase setter/getter + compatible clip, or a consented actual reference recording independently labeled by exact animation phase and frames for calibrating visual judge. Existing still screenshots are not a phase reference; no invented phase labels and no claimed seek support. |
