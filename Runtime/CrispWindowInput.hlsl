#ifndef CRISP_WINDOW_INPUT_INCLUDED
#define CRISP_WINDOW_INPUT_INCLUDED

#include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
#include "Packages/com.unity.render-pipelines.core/ShaderLibrary/CommonMaterial.hlsl"
#include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/SurfaceInput.hlsl"
#include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/DBuffer.hlsl"
#include "Packages/com.unity.render-pipelines.core/ShaderLibrary/DebugMipmapStreamingMacros.hlsl"

// SRP Batcher: the layout must stay identical across passes - never ifdef these properties.
// The first block is the contract URP's shared passes (shadow, depth, GBuffer, meta, motion) read.
CBUFFER_START(UnityPerMaterial)
float4 _BaseMap_ST;
float4 _BaseMap_TexelSize;
half4 _BaseColor;
half4 _EmissionColor;       // the night light, written by the day-night script: its luminance lights the rooms
half _Cutoff;
half _Smoothness;
half _Metallic;
half _BumpScale;
half _Surface;
half4 _FrameColor;
half _FrameMetallic;
half _FrameSmoothness;
half _FrameWidth;
half _MullionWidth;
half _PaneWidth;
half _GlassSmoothness;
half _GlassDirt;
float4 _Room;               // room width (at least), height, depth, sill height - metres
half _LitRatio;
half _RoomLight;
half _RoomAmbient;
half _CurtainChance;
half _BlindChance;
half _GrilleChance;
half _Seed;
UNITY_TEXTURE_STREAMING_DEBUG_VARS;
CBUFFER_END

half4 SampleMetallicSpecGloss(float2 uv, half albedoAlpha)
{
    return half4(_Metallic, half(0.0), half(0.0), _Smoothness);
}

// What the GBuffer and meta passes see: the window on average (no per-window layout there).
inline void InitializeStandardLitSurfaceData(float2 uv, out SurfaceData outSurfaceData)
{
    outSurfaceData = (SurfaceData)0;
    outSurfaceData.alpha = half(1.0);
    outSurfaceData.albedo = _BaseColor.rgb;
    outSurfaceData.metallic = _Metallic;
    outSurfaceData.smoothness = _Smoothness;
    outSurfaceData.occlusion = half(1.0);
    outSurfaceData.normalTS = half3(0.0, 0.0, 1.0);
    outSurfaceData.emission = _EmissionColor.rgb * (_LitRatio * _RoomLight * 0.3);
}

#endif
