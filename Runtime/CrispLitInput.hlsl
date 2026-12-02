#ifndef CRISP_LIT_INPUT_INCLUDED
#define CRISP_LIT_INPUT_INCLUDED

#include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
#include "Packages/com.unity.render-pipelines.core/ShaderLibrary/CommonMaterial.hlsl"
#include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/SurfaceInput.hlsl"
#include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/DBuffer.hlsl"
#include "Packages/com.unity.render-pipelines.core/ShaderLibrary/DebugMipmapStreamingMacros.hlsl"

// SRP Batcher: the layout must stay identical across passes - never ifdef these properties.
CBUFFER_START(UnityPerMaterial)
float4 _BaseMap_ST;
float4 _BaseMap_TexelSize;
half4 _BaseColor;
half4 _EmissionColor;
half _Cutoff;
half _Smoothness;
half _Metallic;
half _MaskMetallicMin;
half _MaskSmoothnessMin;
half _BumpScale;
half _OcclusionStrength;
half _SpecAAVariance;
half _SpecAAThreshold;
half _Surface;
UNITY_TEXTURE_STREAMING_DEBUG_VARS;
CBUFFER_END

// MADS mask map (same packing as HDRP): R = Metallic, G = AO, B = Detail mask (reserved), A = Smoothness
TEXTURE2D(_MaskMap); SAMPLER(sampler_MaskMap);

// With a mask map the channel is remapped from [0,1] to [Mask*Min, slider], so a badly authored map can be
// pushed glossier/more metallic without editing the texture. Min = 0 is the old "map * slider" behaviour.
half RemapMetallic(half mask)   { return lerp(_MaskMetallicMin, _Metallic, mask); }
half RemapSmoothness(half mask) { return lerp(_MaskSmoothnessMin, _Smoothness, mask); }

half4 SampleMetallicSpecGloss(float2 uv, half albedoAlpha)
{
#if defined(_MASKMAP)
    half4 mads = SAMPLE_TEXTURE2D(_MaskMap, sampler_MaskMap, uv);
    return half4(RemapMetallic(mads.r), half(0.0), half(0.0), RemapSmoothness(mads.a));
#else
    return half4(_Metallic, half(0.0), half(0.0), _Smoothness);
#endif
}

// This name is the contract URP's shared pass files (LitMetaPass, LitDepthNormalsPass) expect,
// which is what lets those passes be included rather than forked.
inline void InitializeStandardLitSurfaceData(float2 uv, out SurfaceData outSurfaceData)
{
    outSurfaceData = (SurfaceData)0;

    half4 albedoAlpha = SampleAlbedoAlpha(uv, TEXTURE2D_ARGS(_BaseMap, sampler_BaseMap));
    outSurfaceData.alpha = Alpha(albedoAlpha.a, _BaseColor, _Cutoff);
    outSurfaceData.albedo = albedoAlpha.rgb * _BaseColor.rgb;
    outSurfaceData.albedo = AlphaModulate(outSurfaceData.albedo, outSurfaceData.alpha);

#if defined(_MASKMAP)
    half4 mads = SAMPLE_TEXTURE2D(_MaskMap, sampler_MaskMap, uv);
    outSurfaceData.metallic = RemapMetallic(mads.r);
    outSurfaceData.occlusion = LerpWhiteTo(mads.g, _OcclusionStrength);
    outSurfaceData.smoothness = RemapSmoothness(mads.a);
#else
    outSurfaceData.metallic = _Metallic;
    outSurfaceData.occlusion = half(1.0);
    outSurfaceData.smoothness = _Smoothness;
#endif

    outSurfaceData.specular = half3(0.0, 0.0, 0.0);
    outSurfaceData.normalTS = SampleNormal(uv, TEXTURE2D_ARGS(_BumpMap, sampler_BumpMap), _BumpScale);
    outSurfaceData.emission = SampleEmission(uv, _EmissionColor.rgb, TEXTURE2D_ARGS(_EmissionMap, sampler_EmissionMap));
    outSurfaceData.clearCoatMask = half(0.0);
    outSurfaceData.clearCoatSmoothness = half(0.0);
}

#endif
