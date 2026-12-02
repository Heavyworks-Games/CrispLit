#ifndef CRISP_WINDOW_FORWARD_PASS_INCLUDED
#define CRISP_WINDOW_FORWARD_PASS_INCLUDED

// Crisp Lit's forward pass with the surface built by CrispWindow.hlsl instead of textures.

#include "CrispLighting.hlsl"
#include "CrispWindow.hlsl"

#if defined(LOD_FADE_CROSSFADE)
    #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/LODCrossFade.hlsl"
#endif

struct Attributes
{
    float4 positionOS   : POSITION;
    float3 normalOS     : NORMAL;
    float4 tangentOS    : TANGENT;
    float2 texcoord     : TEXCOORD0;
    float2 staticLightmapUV   : TEXCOORD1;
    float2 dynamicLightmapUV  : TEXCOORD2;
    float4 window       : TEXCOORD3;    // x, y 0..1 across the window, width, height (m)
    float4 windowCenter : TEXCOORD4;    // the window's centre, object space
    UNITY_VERTEX_INPUT_INSTANCE_ID
};

struct Varyings
{
    float2 uv                       : TEXCOORD0;
    float3 positionWS               : TEXCOORD1;
    float3 normalWS                 : TEXCOORD2;
    float4 window                   : TEXCOORD3;
    nointerpolation float seed      : TEXCOORD4;

#ifdef _ADDITIONAL_LIGHTS_VERTEX
    half4 fogFactorAndVertexLight   : TEXCOORD5;
#else
    half  fogFactor                 : TEXCOORD5;
#endif

#if defined(REQUIRES_VERTEX_SHADOW_COORD_INTERPOLATOR)
    float4 shadowCoord              : TEXCOORD6;
#endif

    DECLARE_LIGHTMAP_OR_SH(staticLightmapUV, vertexSH, 8);
#ifdef DYNAMICLIGHTMAP_ON
    float2  dynamicLightmapUV       : TEXCOORD9;
#endif

#ifdef USE_APV_PROBE_OCCLUSION
    float4 probeOcclusion           : TEXCOORD10;
#endif

    float4 positionCS               : SV_POSITION;
    UNITY_VERTEX_INPUT_INSTANCE_ID
    UNITY_VERTEX_OUTPUT_STEREO
};

// Each window's dice: from its centre in the world, so every copy of a building differs.
float CrispWindowSeed(float3 centerOS)
{
    float3 c = TransformObjectToWorld(centerOS);
    return floor(CrispWindowHash(floor(c * 4.0) + 0.5 + _Seed) * 4096.0);
}

void InitializeInputData(Varyings input, float3 normalWS, out InputData inputData)
{
    inputData = (InputData)0;
    inputData.positionWS = input.positionWS;
#if defined(DEBUG_DISPLAY)
    inputData.positionCS = input.positionCS;
#endif
    inputData.normalWS = normalWS;
    inputData.viewDirectionWS = GetWorldSpaceNormalizeViewDir(input.positionWS);
#if defined(REQUIRES_VERTEX_SHADOW_COORD_INTERPOLATOR)
    inputData.shadowCoord = input.shadowCoord;
#elif defined(MAIN_LIGHT_CALCULATE_SHADOWS)
    inputData.shadowCoord = TransformWorldToShadowCoord(inputData.positionWS);
#else
    inputData.shadowCoord = float4(0, 0, 0, 0);
#endif
#ifdef _ADDITIONAL_LIGHTS_VERTEX
    inputData.fogCoord = InitializeInputDataFog(float4(input.positionWS, 1.0), input.fogFactorAndVertexLight.x);
    inputData.vertexLighting = input.fogFactorAndVertexLight.yzw;
#else
    inputData.fogCoord = InitializeInputDataFog(float4(input.positionWS, 1.0), input.fogFactor);
#endif
    inputData.normalizedScreenSpaceUV = GetNormalizedScreenSpaceUV(input.positionCS);
#if defined(DEBUG_DISPLAY)
    #if defined(DYNAMICLIGHTMAP_ON)
    inputData.dynamicLightmapUV = input.dynamicLightmapUV;
    #endif
    #if defined(LIGHTMAP_ON)
    inputData.staticLightmapUV = input.staticLightmapUV;
    #else
    inputData.vertexSH = input.vertexSH;
    #endif
    #if defined(USE_APV_PROBE_OCCLUSION)
    inputData.probeOcclusion = input.probeOcclusion;
    #endif
#endif
}

void InitializeBakedGIData(Varyings input, inout InputData inputData)
{
    #if defined(_SCREEN_SPACE_IRRADIANCE)
    inputData.bakedGI = SAMPLE_GI(_ScreenSpaceIrradiance, input.positionCS.xy, inputData.normalWS);
    #elif defined(DYNAMICLIGHTMAP_ON)
    inputData.bakedGI = SAMPLE_GI(input.staticLightmapUV, input.dynamicLightmapUV, input.vertexSH, inputData.normalWS);
    inputData.shadowMask = SAMPLE_SHADOWMASK(input.staticLightmapUV);
    #elif !defined(LIGHTMAP_ON) && (defined(PROBE_VOLUMES_L1) || defined(PROBE_VOLUMES_L2))
    inputData.bakedGI = SAMPLE_GI(input.vertexSH,
        GetAbsolutePositionWS(inputData.positionWS),
        inputData.normalWS,
        inputData.viewDirectionWS,
        input.positionCS.xy,
        input.probeOcclusion,
        inputData.shadowMask);
    #else
    inputData.bakedGI = SAMPLE_GI(input.staticLightmapUV, input.vertexSH, inputData.normalWS);
    inputData.shadowMask = SAMPLE_SHADOWMASK(input.staticLightmapUV);
    #endif
}

Varyings CrispWindowPassVertex(Attributes input)
{
    Varyings output = (Varyings)0;

    UNITY_SETUP_INSTANCE_ID(input);
    UNITY_TRANSFER_INSTANCE_ID(input, output);
    UNITY_INITIALIZE_VERTEX_OUTPUT_STEREO(output);

    VertexPositionInputs vertexInput = GetVertexPositionInputs(input.positionOS.xyz);
    VertexNormalInputs normalInput = GetVertexNormalInputs(input.normalOS, input.tangentOS);

    half3 vertexLight = VertexLighting(vertexInput.positionWS, normalInput.normalWS);

    half fogFactor = 0;
    #if !defined(_FOG_FRAGMENT)
        fogFactor = ComputeFogFactor(vertexInput.positionCS.z);
    #endif

    output.uv = TRANSFORM_TEX(input.texcoord, _BaseMap);
    output.normalWS = normalInput.normalWS;
    output.window = input.window;
    output.seed = CrispWindowSeed(input.windowCenter.xyz);

    OUTPUT_LIGHTMAP_UV(input.staticLightmapUV, unity_LightmapST, output.staticLightmapUV);
#ifdef DYNAMICLIGHTMAP_ON
    output.dynamicLightmapUV = input.dynamicLightmapUV.xy * unity_DynamicLightmapST.xy + unity_DynamicLightmapST.zw;
#endif
    OUTPUT_SH4(vertexInput.positionWS, output.normalWS.xyz, GetWorldSpaceNormalizeViewDir(vertexInput.positionWS), output.vertexSH, output.probeOcclusion);
#ifdef _ADDITIONAL_LIGHTS_VERTEX
    output.fogFactorAndVertexLight = half4(fogFactor, vertexLight);
#else
    output.fogFactor = fogFactor;
#endif

    output.positionWS = vertexInput.positionWS;
#if defined(REQUIRES_VERTEX_SHADOW_COORD_INTERPOLATOR)
    output.shadowCoord = GetShadowCoord(vertexInput);
#endif
    output.positionCS = vertexInput.positionCS;
    return output;
}

void CrispWindowPassFragment(
    Varyings input
    , out half4 outColor : SV_Target0
#ifdef _WRITE_RENDERING_LAYERS
    , out uint outRenderingLayers : SV_Target1
#endif
)
{
    UNITY_SETUP_INSTANCE_ID(input);
    UNITY_SETUP_STEREO_EYE_INDEX_POST_VERTEX(input);

#ifdef LOD_FADE_CROSSFADE
    LODFadeCrossFade(input.positionCS);
#endif

    float2 size = max(input.window.zw, 0.05);
    float2 p = input.window.xy * size;
    float px = max(length(fwidth(p)) * 0.7071, 1e-4);
    float seed = input.seed;

    // The window's frame: x along it, y up, N out of the building.
    float3 N = normalize(input.normalWS);
    float3 T = cross(N, float3(0, 1, 0));
    T = dot(T, T) > 1e-4 ? normalize(T) : float3(1, 0, 0);
    float3 B = cross(T, N);

    CrispWindowLayout layout = CrispWindowFrame(p, size, seed, px);
    float glass = (1.0 - layout.frame) * (1.0 - layout.grille);

    // Frame: aluminium mostly, some painted white, green or brown; grimier at the bottom.
    float rPaint = CrispWindowRoll(seed, 5.0);
    half3 frameAlbedo = _FrameColor.rgb;
    half frameMetal = _FrameMetallic, frameSmooth = _FrameSmoothness;
    if (rPaint > 0.55)
    {
        frameAlbedo = rPaint < 0.75 ? half3(0.74, 0.73, 0.69) : (rPaint < 0.9 ? half3(0.17, 0.30, 0.24) : half3(0.27, 0.19, 0.13));
        frameMetal = 0.0;
        frameSmooth = 0.4;
    }
    float grime = CrispWindowNoise(p * 3.0 + seed) * 0.6 + 0.4 * saturate(1.0 - p.y / 0.4);
    frameAlbedo *= lerp(1.0, 0.65, grime) * lerp(1.0, 0.85, layout.sash);

    // Glass: a dusty haze and smudges in its gloss, each pane set at a slightly different angle.
    float dirt = CrispWindowNoise(p * 2.2 + seed * 1.3) * CrispWindowNoise(p * 7.0 - seed);
    half3 glassAlbedo = 0.012 + _GlassDirt * 0.08 * dirt;
    half glassSmooth = _GlassSmoothness - _GlassDirt * 0.35 * dirt;
    float2 tilt = (float2(CrispWindowHash(float3(layout.pane, seed)), CrispWindowHash(float3(layout.pane, seed + 7.0))) - 0.5) * 0.03;
    float3 glassN = normalize(N + T * tilt.x + B * tilt.y);


    // The grille: painted iron, rusting.
    half3 grilleAlbedo = lerp(half3(0.07, 0.07, 0.07), half3(0.24, 0.12, 0.07), CrispWindowNoise(p * 4.0 + 3.0));

    SurfaceData surfaceData = (SurfaceData)0;
    surfaceData.alpha = 1.0;
    surfaceData.albedo = lerp(lerp(glassAlbedo, frameAlbedo, layout.frame), grilleAlbedo, layout.grille) * (1.0 - 0.8 * layout.groove);
    surfaceData.metallic = lerp(lerp(0.0, frameMetal, layout.frame), 0.3, layout.grille);
    surfaceData.smoothness = lerp(lerp(glassSmooth, frameSmooth, layout.frame), 0.3, layout.grille);
    surfaceData.occlusion = lerp(1.0, 0.4, layout.groove) * lerp(1.0, layout.glassShade, glass);
    surfaceData.normalTS = half3(0, 0, 1);

    InputData inputData;
    InitializeInputData(input, normalize(lerp(N, glassN, glass)), inputData);
    SETUP_DEBUG_TEXTURE_DATA(inputData, UNDO_TRANSFORM_TEX(input.uv, _BaseMap));
    InitializeBakedGIData(input, inputData);

    // The room behind the glass, less what the glass reflects.
    float3 v = inputData.viewDirectionWS;
    float3 dir = -v;
    float3 d = float3(dot(dir, T), dot(dir, B), max(-dot(dir, N), 1e-3));
    half night = dot(_EmissionColor.rgb, half3(0.2126, 0.7152, 0.0722));
    half3 room = CrispWindowInterior(p, size, normalize(d), seed, night, inputData.bakedGI, px);
    half fresnel = 0.04 + 0.96 * pow(1.0 - saturate(dot(N, v)), 5.0);
    surfaceData.emission = room * (glass * layout.glassShade * 0.85 * (1.0 - fresnel));


#if defined(_DBUFFER)
    ApplyDecalToSurfaceData(input.positionCS, surfaceData, inputData);
#endif

    half4 color = CrispFragmentPBR(inputData, surfaceData);
    color.rgb = MixFog(color.rgb, inputData.fogCoord);
    color.a = 1.0;
    outColor = color;

#ifdef _WRITE_RENDERING_LAYERS
    outRenderingLayers = EncodeMeshRenderingLayer();
#endif
}

// The depth-normals prepass: what screen-space reflections read, so glass and frames get their
// own smoothness there too.
struct WindowDepthNormalsAttributes
{
    float4 positionOS   : POSITION;
    float3 normalOS     : NORMAL;
    float4 window       : TEXCOORD3;
    float4 windowCenter : TEXCOORD4;
    UNITY_VERTEX_INPUT_INSTANCE_ID
};

struct WindowDepthNormalsVaryings
{
    float4 positionCS   : SV_POSITION;
    float3 normalWS     : TEXCOORD0;
    float4 window       : TEXCOORD1;
    nointerpolation float seed : TEXCOORD2;
    UNITY_VERTEX_INPUT_INSTANCE_ID
    UNITY_VERTEX_OUTPUT_STEREO
};

WindowDepthNormalsVaryings CrispWindowDepthNormalsVertex(WindowDepthNormalsAttributes input)
{
    WindowDepthNormalsVaryings output = (WindowDepthNormalsVaryings)0;
    UNITY_SETUP_INSTANCE_ID(input);
    UNITY_TRANSFER_INSTANCE_ID(input, output);
    UNITY_INITIALIZE_VERTEX_OUTPUT_STEREO(output);
    output.positionCS = TransformObjectToHClip(input.positionOS.xyz);
    output.normalWS = TransformObjectToWorldNormal(input.normalOS);
    output.window = input.window;
    output.seed = CrispWindowSeed(input.windowCenter.xyz);
    return output;
}

void CrispWindowDepthNormalsFragment(
    WindowDepthNormalsVaryings input
    , out half4 outNormalWS : SV_Target0
#ifdef _WRITE_RENDERING_LAYERS
    , out uint outRenderingLayers : SV_Target1
#endif
)
{
    UNITY_SETUP_INSTANCE_ID(input);
    UNITY_SETUP_STEREO_EYE_INDEX_POST_VERTEX(input);
#if defined(LOD_FADE_CROSSFADE)
    LODFadeCrossFade(input.positionCS);
#endif
    float3 normalWS = normalize(input.normalWS);
#if defined(_GBUFFER_NORMALS_OCT)
    float2 octNormalWS = PackNormalOctQuadEncode(normalWS);
    outNormalWS = half4(PackFloat2To888(saturate(octNormalWS * 0.5 + 0.5)), 0.0);
#else
    outNormalWS = half4(normalWS, 0.0);
#endif
#if defined(_WRITE_SMOOTHNESS)
    float2 size = max(input.window.zw, 0.05);
    float2 p = input.window.xy * size;
    float px = max(length(fwidth(p)) * 0.7071, 1e-4);
    CrispWindowLayout layout = CrispWindowFrame(p, size, input.seed, px);
    float rPaint = CrispWindowRoll(input.seed, 5.0);
    half frameSmooth = rPaint > 0.55 ? 0.4 : _FrameSmoothness;
    float dirt = CrispWindowNoise(p * 2.2 + input.seed * 1.3) * CrispWindowNoise(p * 7.0 - input.seed);
    half glassSmooth = _GlassSmoothness - _GlassDirt * 0.35 * dirt;
    outNormalWS.a = lerp(lerp(glassSmooth, frameSmooth, layout.frame), 0.3, layout.grille);
#endif
#ifdef _WRITE_RENDERING_LAYERS
    outRenderingLayers = EncodeMeshRenderingLayer();
#endif
}

#endif
