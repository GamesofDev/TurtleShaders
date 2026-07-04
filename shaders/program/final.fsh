#include "/lib/all_the_libs.glsl"
#include "/generic/post/cas.fsh"
in vec2 texcoord;

#include "/generic/post/taa.glsl"
#include "/generic/post/motionblur.glsl"

vec3 apply_vignette(vec3 Color, vec2 Pos) {
    Pos = Pos - 0.5;
    float Strength = len2(Pos);
    Strength = pow(Strength, 2 - VIGNETTE_FALLOFF);
    Color *= 1 - min(Strength, 1);
    return Color;
}

vec3 channel_mixer(vec3 Color) {
    vec3 NewColor = vec3(0);
    NewColor += Color.r * vec3(CM_R_IN_R, CM_G_IN_R, CM_B_IN_R);
    NewColor += Color.g * vec3(CM_R_IN_G, CM_G_IN_G, CM_B_IN_G);
    NewColor += Color.b * vec3(CM_R_IN_B, CM_G_IN_B, CM_B_IN_B);
    return clamp(NewColor, 0, 1);
}

vec3 color_balance(vec3 Color) {
    vec3 Shadows = clamp(Color + vec3(SHADOWS_CYAN_TO_RED, SHADOWS_MAGENTA_TO_GREEN, SHADOWS_YELLOW_TO_BLUE), 0, 1);
    vec3 Mids = clamp(Color + vec3(MIDS_CYAN_TO_RED, MIDS_MAGENTA_TO_GREEN, MIDS_YELLOW_TO_BLUE), 0, 1);
    vec3 Highs = clamp(Color + vec3(HIGHS_CYAN_TO_RED, HIGHS_MAGENTA_TO_GREEN, HIGHS_YELLOW_TO_BLUE), 0, 1);

    float OldL = get_luminance(Color);
    vec3 NewColor = OldL < 0.5 ? mix(Shadows, Mids, OldL * 2) : mix(Mids, Highs, OldL * 2 - 1);
    float NewL = get_luminance(NewColor);

    NewColor *= OldL / NewL;
    return NewColor;
}

#ifdef OLD_TV_EFFECT
vec3 apply_old_tv_effect(vec3 Color, vec2 Texcoord) {
    vec2 uv = Texcoord;
    
    // Screen curvature (barrel distortion)
    vec2 centered = uv - 0.5;
    float dist = dot(centered, centered);
    uv = uv + centered * dist * TV_CURVATURE;
    
    // Check if outside curved screen
    if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
        return vec3(0.0);
    }
    
    // Chromatic aberration (color fringing)
    float aberration = TV_CHROMATIC_ABERRATION;
    float r = textureLod(colortex0, uv + vec2(aberration, 0.0), 0.0).r;
    float g = textureLod(colortex0, uv, 0.0).g;
    float b = textureLod(colortex0, uv - vec2(aberration, 0.0), 0.0).b;
    Color = vec3(r, g, b);
    
    // Scanlines
    float scanline = sin(uv.y * viewHeight * TV_SCANLINE_FREQUENCY) * 0.5 + 0.5;
    scanline = pow(scanline, TV_SCANLINE_INTENSITY);
    Color *= mix(1.0, scanline, TV_SCANLINE_STRENGTH);
    
    // Static noise
    float noise = fract(sin(dot(uv + fract(frameTimeCounter), vec2(12.9898, 78.233))) * 43758.5453);
    Color += (noise - 0.5) * TV_STATIC_NOISE;
    
    // Screen flicker
    float flicker = sin(frameTimeCounter * TV_FLICKER_SPEED) * TV_FLICKER_AMOUNT;
    Color *= 1.0 + flicker;
    
    // Vignette (darker edges)
    vec2 vignetteUV = uv * (1.0 - uv);
    float vignette = vignetteUV.x * vignetteUV.y * 15.0;
    vignette = pow(vignette, TV_VIGNETTE_STRENGTH);
    Color *= vignette;
    
    // Slight color tint (greenish like old CRT)
    Color = mix(Color, Color * vec3(0.9, 1.1, 0.85), TV_CRT_TINT);
    
    // Slight brightness boost to compensate for darkening
    Color *= 1.2;
    
    return clamp(Color, 0.0, 1.0);
}
#endif

/* DRAWBUFFERS:0 */
layout(location = 0) out vec4 Color;


void main() {
    #ifdef MOTION_BLUR
    Color.rgb = motion_blur(colortex0, ivec2(gl_FragCoord.xy));
    #else
    #if AA_MODE != 0
	Color.rgb = CAS(colortex0, texcoord);
    #else
    Color.rgb = textureLod(colortex0, texcoord, 0).rgb;
    #endif
    #endif

    #ifdef COLOR_BALANCING
        Color.rgb = color_balance(Color.rgb);
    #endif

    #ifdef CHANNEL_MIXER
        Color.rgb = channel_mixer(Color.rgb);
    #endif
    
    
    // These tonemaps already have the conversion built in
    #if TONEMAP_OPERATOR != 1 && TONEMAP_OPERATOR != 3
        Color.rgb = linear_srgb(Color.rgb);
    #endif

    #ifdef FILM_GRAIN
    Color.rgb = film_grain(Color.rgb, gl_FragCoord.xy);
    #endif

    Color.rgb = apply_vibrance(Color.rgb, VIBRANCE);
    Color.rgb = apply_saturation(Color.rgb, SATURATION);
    Color.rgb = apply_contrast(Color.rgb, CONTRAST);

    #ifdef VIGNETTE
        Color.rgb = apply_vignette(Color.rgb, texcoord);
    #endif

    #ifdef CINEMATIC_BARS
        float barHeight = CINEMATIC_BARS_SIZE;
        if (texcoord.y < barHeight || texcoord.y > 1.0 - barHeight) {
            Color.rgb = vec3(0.0);
        }
    #endif

    #ifdef OLD_TV_EFFECT
        Color.rgb = apply_old_tv_effect(Color.rgb, texcoord);
    #endif

    Color.rgb += (dither(gl_FragCoord.xy, false) - 0.5) / 255;

    // Color.rgb = texture(atm_skyview_sampler, texcoord).rgb;
    // Color.rgb = texelFetch(atm_transmittance_sampler, ivec2(gl_FragCoord.xy), 0).rgb;
    // Color.rgb = texture(atm_multi_scattering_sampler, texcoord).rgb * 50;
    // Color.rgb = vec3(texture(colortex, texcoord).rgb);
}
