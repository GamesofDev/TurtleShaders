#include "/generic/gtao.glsl"

vec3 calc_lighting(Positions Pos, bool IsDH, vec2 texcoord, vec3 Color, float Material, float PackSSS, float Emissiveness, vec2 Lightmap,
    vec3 Normal, vec3 FlatNormal, bool IsHand, out vec4 ShadowBuf, float LightTint) {

    vec3 BaseColor = Color;

    if (Material >= MATERIAL_TALL_PLANT_LOWER && Material <= MATERIAL_SHORT_PLANT) {
        Normal = gbufferModelView[1].xyz; // upDirection
    }
    float NdotL = dot(sLightPosN, Normal);

    Lightmap = pow4(Lightmap);

    if (IsHand) {
        // Prevents a strange rare lightleak
        NdotL *= Lightmap.y;
    }

    #ifdef DIMENSION_OVERWORLD
    vec3 SunA = dataBuf.AmbientColor; // Value written in prepare, in the data buffer
    
    SunA = mix(MinLight, SunA, Lightmap.y);
    #elif defined DIMENSION_NETHER
    // Fake lighting, to make things look less flat
    float NdotU = dot(Normal, gbufferModelView[1].xyz);
    vec3 FakeLavaLight = TorchlightColor * 0.15 * (-NdotU * 0.5 + 0.5);
    vec3 FakeAmbientLight = fogColor.rgb * 0.35 * (NdotU * 0.5 + 0.5);
    vec3 SunA = MinLight + FakeAmbientLight + FakeLavaLight;
    #else
    vec3 SunA = vec3(1);
    #endif

    vec3 BlockLightColor = TorchlightColor;
    if (LightTint == 1.0) BlockLightColor = vec3(0.4, 0.7, 1.2); // Cold blue
    else if (LightTint == 2.0) BlockLightColor = vec3(0.4, 1.2, 0.5); // Green
    else if (LightTint == 3.0) BlockLightColor = vec3(1.3, 0.4, 0.8); // Pink
    else if (LightTint == 4.0) BlockLightColor = vec3(1.2, 0.7, 0.3); // Orange
    else if (LightTint == 5.0) BlockLightColor = vec3(1.2, 0.2, 0.2); // Red
    else if (LightTint == 6.0) BlockLightColor = vec3(1.0, 0.5, 0.2); // Copper

    vec3 OutColor = Color * (SunA + Lightmap.x * BlockLightColor);

    float SSSS = PackSSS;
    if (PackSSS > 64.0 / 255.0 || PackSSS == 0) {
        if (Material == MATERIAL_SSS_WEAK) SSSS = SSS_STRENGTH_WEAK;
        else if (Material >= MATERIAL_SSS_STRONG && Material <= MATERIAL_LEAVES) SSSS = SSS_STRENGTH_STRONG;
        else SSSS = 0;
    }
    bool DoSSS = SSSS > 0;

    vec3 SunDirect = vec3(0);
    bool IsMetal, IsHardcodedMetal;
    vec3 Shadow = vec3(0);
    mat2x3 F0 = get_reflectance(texcoord, Material, Color, IsMetal, IsHardcodedMetal);
    if (NdotL > 0 || DoSSS) {
        Shadow = get_shadow(Pos.Player, Pos.View, IsDH, FlatNormal, Lightmap.y, DoSSS, ivec2(gl_FragCoord.xy));

        if (Shadow != vec3(0)) {
            vec3 LightColor;
            if (sunAngle < 0.5)
                LightColor = dataBuf.SunColor;
            else
                LightColor = dataBuf.MoonColor;

            float LHeight = sin(sunAngle * TAU); // to_player_pos(sunPosN).y;
            LightColor *= smoothstep(0, 0.05, abs(LHeight));

            SunDirect = Color / PI * max(0.1, float(!IsMetal));
            SunDirect *= LightColor * max(NdotL, 0);

            if (DoSSS) {
                SSSS = (1 - SSSS) * 5;

                float SSS = exp(-SSSS * abs(NdotL));
                float Phase = max(ISOTROPIC_PHASE, cs_phase(dot(Pos.ViewN, sLightPosN), 0.6));
                SunDirect += Color.rgb * LightColor * SSS * Phase;
            }
        }
    }
    OutColor = OutColor + SunDirect * Shadow;

    // Emissive glow added after lighting so it's not dimmed by lightmap
    vec3 EmissiveColor = BaseColor;
    int Mat = int(Material);
    if (Mat == MATERIAL_EMISSIVE_COLD) {
        EmissiveColor = BaseColor * vec3(0.5, 0.8, 1.2); // Blue/cyan tint
    } else if (Mat == MATERIAL_EMISSIVE_GREEN) {
        EmissiveColor = BaseColor * vec3(0.5, 1.2, 0.6); // Green tint
    } else if (Mat == MATERIAL_EMISSIVE_PURPLE) {
        EmissiveColor = BaseColor * vec3(1.3, 0.4, 0.8); // Pink tint
    } else if (Mat == MATERIAL_EMISSIVE_ORANGE) {
        EmissiveColor = BaseColor * vec3(1.2, 0.8, 0.4); // Orange tint
    } else if (Mat == MATERIAL_EMISSIVE_RED) {
        EmissiveColor = BaseColor * vec3(1.3, 0.3, 0.3); // Red tint
    } else if (Mat == MATERIAL_EMISSIVE_COPPER) {
        EmissiveColor = BaseColor * vec3(1.1, 0.6, 0.3); // Copper tint
    } else {
        EmissiveColor = BaseColor * vec3(1.2, 1.0, 0.7); // Warm yellow tint
    }
    OutColor += EmissiveColor * Emissiveness * 8;

    // Colored block light on surrounding surfaces
    if (Lightmap.x > 0.01 && LightTint > 0.0) {
        OutColor += BaseColor * Lightmap.x * BlockLightColor * 0.3;
    }

    ShadowBuf.r = get_luminance(Shadow);
    ShadowBuf.gba = vec3(0);

    return OutColor * max(0.33, float(!IsMetal));
}
