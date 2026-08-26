using UnityEngine;

namespace Crisp.Rendering
{
    public static class CrispDFGBinder
    {
        const string ResourcePath = "CrispDFG";

        // Strong reference so Resources.UnloadUnusedAssets can't evict the LUT;
        // the shader global alone doesn't keep it alive, and _CrispDFGBound would
        // stay 1 while the sampler falls back to Unity's default gray texture.
        static Texture2D s_Lut;

        [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.BeforeSceneLoad)]
        static void BindRuntime() => Bind();

#if UNITY_EDITOR
        [UnityEditor.InitializeOnLoadMethod]
        static void BindEditor() => Bind();
#endif

        public static void Bind()
        {
            s_Lut = Resources.Load<Texture2D>(ResourcePath);
            if (s_Lut != null)
            {
                Shader.SetGlobalTexture("_CrispDFG", s_Lut);
                Shader.SetGlobalFloat("_CrispDFGBound", 1f);
            }
            else
            {
                Shader.SetGlobalFloat("_CrispDFGBound", 0f);
            }
        }
    }
}
