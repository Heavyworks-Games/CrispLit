# Changelog

## 1.2.0

Requires Unity 6.6 (6000.6) and URP 17.6.

- **New: `Crisp/Window`**, a procedural building window - frame, glass, grille, curtains or blinds
  and an interior-mapped room behind it, with no textures. The mesh supplies window coordinates in
  UV3/UV4; see the README.
- **Mask map remap.** With a mask map, metallic and smoothness are remapped onto a `[min, max]`
  range instead of multiplied by the slider, so a poorly authored map can be pushed glossier or
  more metallic. Min defaults to 0, which matches the old result.
- **Specular AA no longer glosses up every surface.** The filtered roughness was converted back to
  smoothness as if it were perceptual roughness, raising smoothness even with zero variance
  (0.3 became 0.51). It also now filters the normal-mapped normal rather than the vertex normal,
  which missed the detail that actually sparkles.
- Keyword blocks resynced with URP 17.6 Lit: screen-space reflections, full soft-shadow quality
  set and foveated rendering in the GBuffer pass, smoothness written by the depth-normals prepass
  for SSR, precomputed velocity in the motion-vector passes.

## 1.1.1

- `CrispDFGBinder` now holds a strong reference to the DFG LUT. `Resources.UnloadUnusedAssets`
  could evict the texture while `_CrispDFGBound` stayed at 1, so the shader sampled Unity's
  default gray texture instead: every material went uniformly hazy, metals and dielectrics alike.
- The bundled `CrispDFG.asset` object name was still `ChooDFG` from before the rename.

## 1.1.0

Deferred renderer support. `Crisp/Lit` previously declared its lit pass as `UniversalForward`,
which a deferred renderer never draws — opaque materials were invisible there rather than falling
back to forward.

- `ForwardLit` is now tagged `UniversalForwardOnly`, so it runs under both forward and deferred
  renderers. Lighting stays entirely Crisp's in both.
- The depth-normals pass is now tagged `DepthNormalsOnly`, which the deferred prepass requires and
  the forward prepass also accepts.
- Added a `UniversalGBuffer` pass that fills the GBuffer without lighting, for consumers that read
  it back — URP's rendering debugger, and screen-space GI/AO packages that draw their own
  `UniversalGBuffer` renderer list.

`Crisp/Unlit` needed no change: its main pass is unnamed, so it is treated as `SRPDefaultUnlit`,
which deferred renderers already draw forward-only.

Also fixed installation from a git URL. The `.meta` files for both assembly definitions, every
folder, and the non-code files at the root were never committed. A package installed from a git
URL is read-only, so Unity cannot write the missing ones and assigns fresh GUIDs on every import,
which breaks the assembly references the shaders and inspector rely on.

## 1.0.0

First release. Built and verified against Unity 6000.3.14f1 with URP 17.3.0.

- `Crisp/Lit` and `Crisp/Unlit` shaders.
- BRDF: GGX distribution, height-correlated Smith visibility, Schlick Fresnel,
  multiscatter energy compensation, Disney diffuse, AO-derived micro-shadowing,
  specular and horizon occlusion, geometric specular anti-aliasing.
- Preintegrated split-sum DFG LUT (128×128, shipped prebuilt) with an analytic
  fallback when the LUT is missing.
- MADS mask map (R metallic, G occlusion, B unused, A smoothness).
- Custom material inspector with automatic keyword handling.
- `Tools/Crisp` menu: convert selected materials, convert scene materials,
  regenerate the DFG LUT. The converter packs URP's separate metallic-smoothness
  and occlusion maps into a single MADS texture.
