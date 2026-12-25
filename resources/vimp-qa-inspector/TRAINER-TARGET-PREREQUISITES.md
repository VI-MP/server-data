# Trainer-comparable camera, recreation and target facets

These exercise only VI:MP's own inspector and a private lab; no trainer or
other project's asset/code is required.

- **QA.EXT.VISE.CAMERA.PHOTO**: consent authorizes two game back-buffer
  captures (metadata only, each at most 320 px; no retained bytes). A new own
  camera uses fixed position/aim and measured 44° then 60° FOV, including actual
  final rendered coordinate readback and a stationary local subject. The
  camera is refused if an unrelated view is active; it is destroyed on
  completion/revocation without disabling a foreign renderer. Verify gameplay
  restored. Raw SetCamRot native table lists `ivib` and GetCamRot `v,ii` but no
  confirmed VI:MP rotation-order/roll semantics for this scenario. HUD ownership,
  lighting, overlay inclusion and actual image composition remain unverified;
  no full visual pass.
- **QA.EXT.TRAINER.STREAM.RECREATE**: three actual small collision-disabled
  local prop generations. Actual alpha readbacks restore unchanged state A→B
  and then the latest state B→C from logical metadata. Stale generation and
  metadata-revision callbacks are refused before any native write, even if
  numeric handles are reused. Confirm deletion, exact model and no net id.
  This is local generation reconstruction, not server scope reentry or
  remote metadata/visual reconstruction.
- **QA.EXT.TRAINER.TARGET.BONE**: local-player GetPlayerBoneRig with the
  documented skel_head tag 0x34c53e77 is read-only scan, but it is not an
  own disposable target. GetPedBoneIndex/GetEntityBoneIndexByName and
  GetWorldPositionOfEntityBone declarations establish argument types only.
  Need verified compatible own ped model, exact target bone ID/lookup ABI
  and world transform readback, target lifetime/range/owner and stale
  interaction callback contract. Do not repurpose the player's pose-preview
  token or infer a head/hand attachment from a root-bone example.
- **QA.EXT.TRAINER.TARGET.NESTED**: no real target-dispatch nested menu for
  authorized own entities is documented here. A synthetic mock HTML menu
  would not prove targeting or callback ownership. Need actual scoped
  target API, registered allowlisted actions, parent/child navigation,
  selection-once and stale revision rejection, cancellation and native
  resource focus lifecycle. The Inspector's existing guide panel is not
  a target submenu.
- **QA.EXT.TRAINER.WALKSTYLE.RESTORE**: gait/task readbacks exist, but no
  verified own setter/getter pair for a compatible movement style/clipset,
  exact style identifier, style persistence through vehicle enter/exit, or
  exact original state restoration. A change of walking speed or stance
  is not a change of walkstyle.
- **QA.EXT.TRAINER.OUTFIT.THUMBNAIL**: native capture and selected
  wardrobe replacement exist but need explicit disposable avatar permission,
  two exact known compatible outfit variants, before/after actual worn-item
  readbacks and rollback, constant camera/FOV/lights and opt-in image
  evaluation. A screenshot of the same outfit twice or JPEG metadata only
  cannot certify repeatable variant thumbnails. No asset catalog generated.
