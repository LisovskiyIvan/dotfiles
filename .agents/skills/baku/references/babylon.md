# Babylon.js models via Baku — convention & pipeline

Use this chapter whenever the target is Babylon.js (or any glTF consumer that
behaves like it: named AnimationGroups, skeleton by skin, PBR materials).

## The standard (what `*_babylon.glb` means)

- **glTF 2.0 binary (.glb)**, Y-up (`export_yup`), meters, feet on y=0,
  origin under the character.
- Character faces **+Z** in glTF/Babylon space (Blender facing −Y converts to +Z).
- **Skinned meshes + one skeleton.** Six main meshes for a humanoid, named by
  node: `Head`, `Torso`, `Arm.L`, `Arm.R`, `Leg.L`, `Leg.R`. Each is a
  multi-material mesh (glTF primitives split per material); inside, vertices
  carry weights across the joints they cross (joining parts in Blender
  preserves per-bone vertex groups — see SKILL.md "Rigging").
- **Skeleton**: 14 bones for the reference humanoid — Hips, Spine, Chest,
  Head, UpperArm/Forearm/Thigh/Shin/Foot `.L`/`.R`. `skin.skeleton` must be
  set (Blender omits it — patch step below).
- **Animations = named actions → Babylon `AnimationGroup`s**, in-place (root
  travel baked OUT; clips loop where they should):
  `Walk` 2.0 s loop, `Run` 1.33 s loop, `Jump` 1.46 s one-shot. Every clip
  starts at t=0 (`export_anim_slide_to_zero`). Clip names are the action
  names — rename actions before export, they become group names.
- **Materials**: `PBRMetallicRoughness`. Colors via `baseColorFactor` or
  embedded PNG textures (UVs come from Blender primitives; texture images in
  Principled inputs export embedded). No textures in a model = empty
  Textures panel in inspectors — that's correct, not a bug.

## Pipeline

1. Build + rig in Baku scripts (segmented parts, rigid skinning is fine).
2. Join parts into the main meshes (Head/Torso/Arm.L/R/Leg.L/R).
3. Key clips as separate actions (Walk/Run/Jump), in-place root:
   Hips `location = [0, bobOrJumpZ, 0]` — zero travel in the clip.
   Loop clips: length = exact multiple of the gait period, endpoint key
   duplicates the start pose.
4. Purge every action except the intended clips (ACTIONS-mode export
   exports all actions in the file, including stale test ones).
5. Export selection-only via the glTF operator (see settings below).
6. `python3 scripts/patch_skeleton.py model_babylon.glb`
   (sets `skins[].skeleton` to the root joint; some loaders won't bind the
   skeleton/animation without it).
7. Validate the GLB (checklist below), delete intermediate .blend/pngs.

Exporter settings that matter (Blender 5.3 `export_scene.gltf`, discoverable
via `ba schema.describe --id export_scene.gltf --kind operator`):

```js
bpy.ops.export_scene.gltf({
  filepath: "/abs/model_babylon.glb",   // .glb extension => binary
  check_existing: false,
  use_selection: true,                  // only the named meshes + armature
  export_animations: true,
  export_animation_mode: "ACTIONS",     // one glTF animation per action
  export_frame_range: false,            // per-action ranges when ACTIONS
  export_anim_slide_to_zero: true,      // clips start at t=0
  export_skins: true,
  export_materials: "EXPORT",
  export_yup: true,
  export_apply: false,                  // keep modifiers (armature excluded anyway)
  export_optimize_animation_size: true, // drop constant channels/keys
});
```

Gotchas:

- `ba.asset.export` with explicit `format: "GLTF"` writes `.gltf`+`.bin`
  even to a `.glb` path. Use format AUTO (extension) or the bpy operator above.
- Verify in the output: `skins: 1`, `skeleton` present after patch,
  `animations` names/durations, `materials` present, weights sum to 1,
  single joint per part-region (no stray weights to joint 0).

## Loading in Babylon.js

```ts
const result = await BABYLON.SceneLoader.ImportMeshAsync("", "/", "model_babylon.glb", scene);

const walk = scene.getAnimationGroupByName("Walk");
walk?.start(true, 1.0, true);   // loop, speed 1
// scene.getAnimationGroupByName("Run") / ("Jump") likewise; group.stop() to end.

const skeleton = result.skeletons[0];
const thigh = skeleton.getBoneByName("Thigh.L");
thigh.setRotationQuaternion(BABYLON.Quaternion.RotationAxis(BABYLON.Axis.X, 0.5));

const torso = scene.getMeshByName("Torso");
torso.isVisible = false;        // visibility toggles work on the mesh
```

Skinned-mesh behavior in inspectors (don't fight it): the skeleton drives
mesh transforms every frame, so gizmo-dragging a skinned mesh does nothing
and selection may land on bones. Pause/stop the animation group and move
bones instead. `isVisible`/enabled toggles on the mesh itself do work.

## Variants (when the standard file is wrong tool)

Derived from the same scene by post-processing the GLB (no Blender re-export
needed; scripts in the project that produced them):

- **`model_static.glb`** — rest pose, no skin/animation, meshes joined by
  material (one mesh per material). Freely selectable/movable in inspectors;
  use for posing/kitbashing, not for projects.
- **`model_parts.glb`** — no skin; each part mesh is a child node of its bone
  node (local transform = inverse of the joint's rest world matrix). Bone
  node animation carries the parts; per-mesh Visible/Enabled behave.
  Convert from the skinned GLB by reparenting mesh nodes under their single
  weighted joint and deleting `skins`.
- **`model_flat.glb`** — no bones at all: every part is a root-level mesh
  with its own baked TRS animation
  (`MeshWorld(t) = JointWorld(t) · inv(JointWorldRest)`), set on a shared
  time axis; constant channels sampled onto it. Use when an inspector/tool
  mishandles both skins and nested bones. Verify baked centers against the
  skinned file before shipping (compare a joint-driven centroid).

For projects: ship `*_babylon.glb` (skinned). Keep variants only while
debugging inspectors.

## Validation checklist (parse the GLB JSON chunk)

- Magic `glTF`, version 2, header length == file size.
- `skins` = 1, `skin.skeleton` = root joint index, joints = bone count.
- `animations`: expected names, t starts at 0, durations as designed,
  channels target joint nodes.
- `meshes`: expected node names; primitives carry POSITION/NORMAL/TEXCOORD_0
  (+JOINTS_0/WEIGHTS_0 when skinned); weights sum to 1 per vertex.
- `materials`: expected names/colors; `textures` empty only if the source
  really has no image textures.
