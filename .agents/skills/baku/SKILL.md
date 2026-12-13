---
name: baku
description: >
  Drive Blender 5.3 through Baku (the `ba` CLI): agent-first control of an
  in-process Blender daemon. Build/edit scenes with bpy-style JavaScript
  (D=bpy.data, C=bpy.context, no Python), save .blend, render stills, contact
  sheets and MP4 sequences, rig and animate characters, export GLB.
  Use when user asks to model something in Blender, render a scene/video
  through `ba`, mentions Baku, or wants a model/animation for Babylon.js or
  another glTF target (see references/babylon.md for that pipeline).
  Triggers: "ba", "Baku", "Blender via agent", "замоделить", "заригать",
  "GLB", "/baku".
---

# Baku (ba)

`ba` (0.5.1+) controls one warm Blender 5.3 per named session — Blender is
bundled in the package, no separate install. The saved `.blend` is the source
of truth. API truth lives in the CLI itself: `ba guide`, `ba describe <cmd>`,
`ba search <words>`, and the upstream skill shipped with the install
(`~/.local/share/baku/versions/*/skills/baku/`, incl. `references/js.md`,
`references/animation.md`, `references/scene.md`). This file adds the working
loop and the traps found in practice; Babylon/game export is in
`references/babylon.md`.

## The loop

```sh
ba --session <name> script --root /abs/workdir - <<'EOF'
await ba.session.open({path: '/abs/shot.blend'});   // first round only
// edit with D / C / bpy.ops, then in the SAME program:
await ba.session.save({path: '/abs/shot.blend'});
const still = await ba.render.frame({path: '/abs/r1.png', preset: 'scene'});
return {luma: still.stats.mean_luma};
EOF
```

- One round = one `script.run`: edit → `session.save` → render → return small
  result. Renders come back in `out.previews` (CLI) — read those images and
  the output files, judge by eye + `stats.mean_luma`/`reference` metrics.
- **Open once per session.** `session.open`/`session.reset` only in the first
  round; afterwards edit the live session. Refs (`C.scene`, `D.*`) go stale
  after open/reset/restore — re-get them. Never reopen the same source twice.
- `--session <name>` on every call. Stop on first failure (scripts roll back
  by default, exit != 0): fix and rerun the round, never render after a
  failed build.
- A read-only script leaves scene/file untouched — probe by returning data,
  never by throwing. `ba.snapshot.save/restore` around risky edits.
- Reusable helpers: ESM modules under `--module_paths`, `fs.write` once under
  `--root`, then `import {f} from './h.js'` in later rounds (rewritten = re-read).
- Stop what you started: `ba --session <name> session.shutdown`; verify with
  `ba daemon list` (idle sessions hold GPU memory).

## Scripting essentials (bpy → JS)

- Operators take kwargs as one object: `bpy.ops.mesh.primitive_cube_add({location: [0,0,1]})`.
- Collections: own methods win over item names — use `coll.get(name)` for keys
  like `keys/get/new`; missing key is `null`. `coll.items()` → `[name, item]`.
- mathutils without `new`: `Vector([1,2,3])`, `Matrix(ob.matrix_world)`, `Euler`.
  No operator overloading: `v.mul(2)`, `v.add(u)`, `m.matmul(v)`; `v * 2` throws.
- Multiple returns are arrays: `const [hit, loc, norm, idx, ob, mat] = C.scene.ray_cast(...)`.
- Context override is the 2nd arg: `bpy.ops.object.join({}, {active_object: a, selected_objects: [a, b]})`.
- `matrix_world` is stale after transform writes until `C.view_layer.update()`.
- Smooth shading: `ob.data.shade_smooth()`. Sockets by name, never index
  (5.x: `Subsurface Weight`, `Emission Color`, `Emission Strength`).
- Writes that would silently no-op fail loudly (`RNA_LINKED`, `RNA_RANGE`,
  `RNA_VALUE`...). Error objects carry `details.fix` sometimes — apply it;
  retry only when `retryable`.

## Modeling

- `session.reset({width, height, fps, samples})` starts empty (no camera/light/world).
- Primitives via `bpy.ops.mesh.primitive_*_add({})`; name via `C.object.name = ...`.
  Watch out: helper functions that add end-cap spheres (limbs) create extra
  objects (`Neck_endA`...) — every part object must be accounted for later
  (skinning, export), or leftovers float at the origin in animations/exports.
- Materials: `D.materials.new(name)`, `use_nodes`, set
  `Principled BSDF` inputs by name. Colors are linear (AgX will wash them —
  saturate/darken beyond intuition).
- Camera aim: `cam.rotation_euler = Vector(t).sub(cam.location).to_track_quat('-Z', 'Y').to_euler()`.
  `ba.camera.project({objects, occlusion:true})` measures framing without rendering;
  `ba.camera.fit({objects, fill, apply:true})` frames subjects (exclude floor/props).

## Rigging & animation (traps)

- **Pose bones default to `rotation_mode = 'QUATERNION'`** — `rotation_euler`
  writes are stored but ignored on evaluation. Set
  `b.rotation_mode = 'XYZ'` for every pose bone before euler keyframing.
- Bone local axes: Y along the bone. For a limb bone pointing down, local-X
  rotation swings it forward/back in the character's facing plane (negative X
  = forward for a character facing -Y). Verify signs with a side-view
  contact sheet of a few frames BEFORE keying a full clip.
- **Root motion goes on the root bone's `location`, never on the armature
  object.** Moving/rotating the armature object broke rigid skinning
  (parts explode); keep the armature object at identity. For a Hips bone
  pointing up (probed): local X→world X, local Y→world Z (bob/jump height),
  local Z→world −Y (travel along facing −Y means +local Z). Probe axes per
  rig before trusting.
- Rigid skinning (whole part → 1 bone) is enough for toy/stylized rigs:
  vertex group with all vertices weight 1 + Armature modifier. Joint spheres
  at pivots hide gaps. Joining parts afterwards merges vertex groups by bone
  name, so a joined limb keeps per-vertex weights across joints and becomes
  one multi-material mesh — prefer this for deliverable models (6 meshes:
  Head, Torso, Arm.L/R, Leg.L/R).
- **Multiple actions/clips:** per clip,
  `const act = D.actions.new(name); arm.animation_data.action = act;`
  `act.fcurve_ensure_for_datablock(arm, 'pose.bones["Hips"].rotation_euler', {index: 0})`
  (creates + binds the slot), then
  `arm.animation_data.action_slot = act.slots[0]` when switching.
  `animation_data_clear()` unbinds but the action datablock remains — and
  ACTIONS-mode export exports **every** action in the file. Purge stale
  actions before export; keep only intended clips (careful: also the camera
  action lives in `D.actions` — purging it freezes a follow camera).
- Keyframe every 2 frames is plenty; make loop clips period-exact
  (keys at both endpoints with identical pose, e.g. frames 1 and 49 for a
  48-frame loop) so Babylon/GLB looping is seamless.
- Keyed values win at the next frame change: set pose after `C.scene.frame_set(f)`,
  then `keyframe_insert('rotation_euler', {frame: f})`.

## Renders & video

- In-script: `ba.render.frame({path, preset:'scene'})`,
  `ba.render.contact_sheet({path, frames:[...]})` or `{images:[...]}` to tile files.
- Ranges from the shell, outside script budget:
  `ba --session <name> render.sequence --out_dir /abs/frames --frame_start 1 --frame_end 192 --encode_mp4 clip.mp4 --width 960 --height 540 --samples 16 --fps 24`
  (keep w/h even; `encode_mp4` path is relative to `out_dir` unless absolute).
  Judge speed by `steady_frame_ms`, not total.
- Follow camera: keyframe camera `location` + `rotation_euler` at each sample
  alongside the subject's root motion (+ a little height follow on jumps).
- Engines: `C.scene.render.engine = 'BLENDER_EEVEE'|'CYCLES'`;
  GPU via `device:'GPU'` param or `cycles.device`. Check `session.info`
  `gpu.renderer` — a software fallback (SwiftShader) refuses EEVEE/Workbench.

## Export

- `ba.asset.export({path, objects:[...], export_animations})`: format `AUTO`
  picks from extension — `.glb` = binary. Explicit `format:'GLTF'` writes
  text `.gltf` + `.bin` even to a `.glb` path (trap).
- Blender's glTF exporter omits `skin.skeleton`; run
  `scripts/patch_skeleton.py model.glb` after every skinned export.
- Babylon/game-engine models: follow `references/babylon.md`.

## Daemon trouble

- **ONE live GPU session / ONE render at a time, machine-wide — hard rule.**
  Concurrent `ba-daemon --gpu` processes wedged the NVIDIA driver twice in one
  day (kernel spin in `btreeUnlink` holding the GPU rwlock;
  anomalyco/baku#174): one daemon R at 100% in kernel, siblings D on
  `os_acquire_rwlock_write`, `nvidia-smi` hangs too, TERM/KILL/STOP all stay
  pending — reboot is the only recovery. Before spawning: `ba daemon list`;
  if any `--gpu` daemon is alive, `ba daemon stop <name>` it (verify it is
  gone), then reuse that session name. Never invent a parallel session name
  to work around an unresponsive daemon, and never let parallel agents
  render at the same time.
- `gpu_slots: 1` in `~/.config/baku/config.json` (set on this machine) is
  necessary but NOT sufficient: slots serialize render admission, yet every
  spawned daemon still initializes a GPU context concurrently. The limit is
  on live daemons, not just renders.
- Wedge signature (spinning ba-daemon + others D on
  `os_acquire_rwlock_write`): spawn nothing more, tell the user a reboot is
  required, and after reboot add the new occurrence to issue #174.
- Cancel renders via `job.cancel`/`session.shutdown`, never kill a live
  daemon mid-render.
- After `ba update`: `session.save`, then `session.shutdown` (next call
  starts the new build); stale daemons report `daemon_stale`.
