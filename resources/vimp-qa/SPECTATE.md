# I5: private bound camera observation (partial)

In a local-visual or password-protected remote-visual QA lab, authorize
viewer and consenting remote actor using the Inspector's existing server
console grants and actor binding. Bind the live actor to case I5, open
Inspector, select I5, then start once the camera is active. The actor may
walk voluntarily in the already-streamed area. The observer measures for six
seconds at a nominal 20 Hz; no commands or mutations are issued to the actor.

The trusted Inspector bridge revalidates case/revision, private grant, bound
server ID and resolved ped, and rejects local previews, public profiles,
host jobs, automatic local-suite conflicts, actor replacement and stale
camera generations. Camera handle stays inside Inspector. Actual native
GetCamCoord, GetCamFov, IsCamActive, IsCamRendering readbacks are
compared with the orbit's expected pose. Displacement follow and stable-orbit
samples require genuine observed actor movement. Changing orbit is allowed
but does not count as actor-motion evidence. Completion releases only the
same camera generation (existing lifecycle) and independently checks camera
destruction and gameplay camera restoration. Camera takeover is not forced
off. The result is INCONCLUSIVE even when these measurements succeed;
unavailable/insufficient movement and failed readbacks remain distinct.
No proof of optical aim, pixels, network scope, remote streams, or voice.

Native prototypes are from own VI:MP pinned native table
(GetCamCoord(i)->v, GetCamFov(i)->f, IsCamActive(i)->b), and own Inspector
already controls the exact script camera using SetCamCoord, PointCamAtCoord,
IsCamRendering, and IsGameplayCamRendering. The separate local camera case
already demonstrated these API argument shapes in a mock. No unknown native
rotation convention is assumed.

## Scope extension: separate real-server headless route

The project's SERVER-API.md documents the server-only VimpSpectate(id,target)
API (nil/0 ends): additional target-area scope and proximity voice while
retaining viewer-area scope, same routing bucket only, automatically ends when
target leaves. That is not the script camera. QA.EXT.SPECTATE.SCOPE now has
a separate partial host recipe with an explicitly configured Stable binary
digest and exact clean Stable source checkout. Four synthetic ordinary-granted
loopback peers independently measure player replica memberships across nine
phases; the Windows standalone run observed all 45 membership sets. The
host-integrated wrapper has its own mocked dispatch/cancellation tests.
Voice, camera/pixels, mixed entity classes, fresh rejoin and rate remain
separate. See tests/qa-inspector/scope_lab/README.md. This I5 camera observer
itself never calls VimpSpectate, SetFocusEntity, culling or routing mutations.

Run mocks from repository root:

    python tests/qa-inspector/run_lua.py tests/qa-inspector/spectate_spec.lua
    python tests/qa-inspector/run_lua.py tests/qa-inspector/client_spec.lua
