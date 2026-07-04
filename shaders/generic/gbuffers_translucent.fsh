in Data {
    vec2 lmcoord;
    vec2 texcoord;
    vec4 glcolor;
    flat uint Material;
    flat mat3 TBN;
    vec3 ViewPos;
} DataIn;

#ifdef GBUFFERS_TRANSLUCENT
/* DRAWBUFFERS:7125 */
#else
/* DRAWBUFFERS:0125 */
#endif
layout(location = 0) out vec4 Albedo;
layout(location = 1) out vec4 buf1;
layout(location = 2) out vec4 buf2;
layout(location = 3) out vec4 Shadow;

void init_frag_translucent() {
    vec3 ScreenPos = gl_FragCoord.xyz * vec3(resolutionInv, 1);
    #ifdef DH_TERRAIN
        bool IsDH = true;
    #else
        bool IsDH = false;
    #endif
    Positions Pos = get_positions(ScreenPos.xy, ScreenPos.z, IsDH, false);

    #ifdef DISTANT_HORIZONS
        float Dither = bayer8(gl_FragCoord.xy);
        if (transition_to_dh(Pos.Player, Dither)) {
            discard;
            return;
        }
        #ifdef DH_TERRAIN
            float Depth = texture(depthtex0, ScreenPos.xy).x;
            if(Depth < 1) {
                discard; return;
            }
        #endif

        #if (defined DH_NOISE) && (defined DH_TERRAIN)
            Albedo.rgb = dh_noise(Pos.Player, Albedo.rgb);
        #endif
    #endif
    
    #ifndef GBUFFERS_BASIC
        Albedo = DataIn.glcolor * texture(texture, DataIn.texcoord);
    #else
        Albedo = glcolor_flat;
    #endif

    if (Albedo.a < 0.1) {
        discard;
        return;
    }

    Albedo.rgb = srgb_linear(Albedo.rgb);

    Albedo.rgb *= texture(normals, DataIn.texcoord).b;

    #ifdef GBUFFERS_ENTITIES
    Albedo.rgb = mix(Albedo.rgb, entityColor.rgb, entityColor.a);
    #endif

    if (DataIn.Material == MATERIAL_WATER) {
        Albedo = vec4(0);
    }

    buf1.x = packUnorm2x8(Albedo.rg);
    buf1.y = packUnorm2x8(vec2(Albedo.b, float(DataIn.Material) / 255));

    buf1.z = packUnorm2x8(texture(specular, DataIn.texcoord).rg);

    vec3 PackNormal = get_normal(DataIn.texcoord);
    vec3 Normal = DataIn.TBN * PackNormal;

    buf1.w = packUnorm2x8(encodeUnitVector(view_player(Normal)) * 0.5 + 0.5);

    vec2 Lightmap = DataIn.lmcoord + bayer8(gl_FragCoord.xy) / 255.0;

    buf2.x = packUnorm2x8(Lightmap);

    float LightTint = 0.0;
    int MatT = int(DataIn.Material);
    if (MatT == MATERIAL_EMISSIVE_COLD) LightTint = 1.0;
    else if (MatT == MATERIAL_EMISSIVE_GREEN) LightTint = 2.0;
    else if (MatT == MATERIAL_EMISSIVE_PURPLE) LightTint = 3.0;
    else if (MatT == MATERIAL_EMISSIVE_ORANGE) LightTint = 4.0;
    else if (MatT == MATERIAL_EMISSIVE_RED) LightTint = 5.0;
    else if (MatT == MATERIAL_EMISSIVE_COPPER) LightTint = 6.0;
    buf2.y = LightTint / 6.0;

    buf2.w = packUnorm2x8(encodeUnitVector(view_player(DataIn.TBN[2])) * 0.5 + 0.5);

    float PackSSS = get_sss(DataIn.texcoord);
    float Emissiveness = get_emissiveness(DataIn.texcoord);
    if (DataIn.Material == MATERIAL_EMISSIVE) {
        Emissiveness = 1.0;
    }
    if (DataIn.Material == MATERIAL_EMISSIVE_COLD) {
        Emissiveness = 1.0;
    }
    if (DataIn.Material == MATERIAL_EMISSIVE_GREEN) {
        Emissiveness = 1.0;
    }
    if (DataIn.Material == MATERIAL_EMISSIVE_PURPLE) {
        Emissiveness = 1.0;
    }
    if (DataIn.Material == MATERIAL_EMISSIVE_ORANGE) {
        Emissiveness = 1.0;
    }
    if (DataIn.Material == MATERIAL_EMISSIVE_RED) {
        Emissiveness = 1.0;
    }
    if (DataIn.Material == MATERIAL_EMISSIVE_COPPER) {
        Emissiveness = 1.0;
    }

    if (DataIn.Material != MATERIAL_WATER) {
        Albedo.rgb = calc_lighting(Pos, IsDH, DataIn.texcoord, Albedo.rgb, DataIn.Material, PackSSS, Emissiveness, DataIn.lmcoord,
                Normal, DataIn.TBN[2], false, Shadow, LightTint);
    }
    else {
        Shadow.r = get_shadow_unfiltered(Pos.Player, DataIn.TBN[2], DataIn.lmcoord.y);
    }
}
