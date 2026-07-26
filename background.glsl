// ─── Utilities ────────────────────────────────────────────────────────────────

float hash(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    float a = hash(i);
    float b = hash(i + vec2(1.0, 0.0));
    float c = hash(i + vec2(0.0, 1.0));
    float d = hash(i + vec2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p, int oct) {
    float v = 0.0, a = 0.5;
    for (int i = 0; i < 5; i++) {
        if (i >= oct) break;
        v += a * noise(p);
        p *= 2.1;
        a *= 0.5;
    }
    return v;
}

// ─── Sky ──────────────────────────────────────────────────────────────────────

vec3 getSky(vec2 uv, float t) {
    vec3 dawnColor   = vec3(0.55, 0.35, 0.55);
    vec3 dayColor    = vec3(0.18, 0.42, 0.88);
    vec3 sunsetColor = vec3(0.65, 0.38, 0.18);
    vec3 nightColor  = vec3(0.03, 0.02, 0.09);

    vec3 horizonDawn   = vec3(1.0, 0.72, 0.35);
    vec3 horizonDay    = vec3(0.65, 0.82, 1.0);
    vec3 horizonSunset = vec3(1.0, 0.58, 0.18);
    vec3 horizonNight  = vec3(0.07, 0.04, 0.16);

    vec3 zenith, horizon;

    if (t < 0.12) {
        float f = t / 0.12;
        zenith  = mix(nightColor,   vec3(0.35, 0.18, 0.42), f);
        horizon = mix(horizonNight, vec3(0.15, 0.08, 0.22), f);
    } else if (t < 0.22) {
        float f = (t - 0.12) / 0.10;
        zenith  = mix(vec3(0.35, 0.18, 0.42), vec3(0.45, 0.28, 0.52), f);
        horizon = mix(vec3(0.15, 0.08, 0.22), horizonDawn,             f);
    } else if (t < 0.30) {
        float f = (t - 0.22) / 0.08;
        zenith  = mix(vec3(0.45, 0.28, 0.52), dayColor,   f);
        horizon = mix(horizonDawn,             horizonDay, f);
    } else if (t < 0.38) {
        zenith  = dayColor;
        horizon = horizonDay;
    } else if (t < 0.5) {
        float f = (t - 0.38) / 0.12;
        zenith  = mix(dayColor,     sunsetColor,   f);
        horizon = mix(horizonDay,   horizonSunset, f);
    } else if (t < 0.62) {
        float f = (t - 0.5) / 0.12;
        zenith  = mix(sunsetColor,   nightColor,   f);
        horizon = mix(horizonSunset, horizonNight, f);
    } else {
        zenith  = nightColor;
        horizon = horizonNight;
    }

    float atmosphere = pow(1.0 - uv.y, 1.5);
    return mix(zenith, horizon, atmosphere / 1.2);
}

// ─── Sun ──────────────────────────────────────────────────────────────────────

vec3 getSun(vec2 uv, float t) {
    if (t >= 0.5 || t <= 0.0) return vec3(0.0);

    float aspect = iResolution.x / iResolution.y;
    float sunX = 0.05 + t * 2.0 * (aspect - 0.1);
    float sunY = sin(t * 2.0 * 3.14159) * 0.62 + 0.05;
    vec2  sunPos = vec2(sunX, sunY);

    // Pixelate UV for the retro look
    float px     = 0.006;
    vec2  pUV    = floor(uv / px) * px + px * 0.5;
    float dist   = distance(pUV, sunPos);

    // Sun disc with limb darkening
    float disc   = step(dist, 0.021);
    float limb   = 1.0 - smoothstep(0.0, 0.021, dist);   // bright core
    limb = limb * limb;                                    // quadratic falloff

    // Stepped glow rings
    float glow = 0.0;
    glow += step(dist, 0.044) * 0.50;
    glow += step(dist, 0.068) * 0.26;
    glow += step(dist, 0.098) * 0.12;
    glow += step(dist, 0.140) * 0.055;
    glow += step(dist, 0.190) * 0.025;

    // Height-based colour: orange near horizon, pale yellow overhead
    float heightF = smoothstep(0.0, 0.50, sunY);
    vec3  colLow  = vec3(1.00, 0.36, 0.02);
    vec3  colHigh = vec3(1.00, 0.96, 0.62);
    vec3  sunCol  = mix(colLow, colHigh, heightF);

    // Extra scattering corona near horizon
    float scatter = (1.0 - heightF) * smoothstep(0.22, 0.0, dist) * 0.55;
    vec3  result  = sunCol * clamp(disc * (0.5 + 0.5 * limb) + glow + scatter, 0.0, 1.0);

    // Fade out gracefully near t=0 or t=0.5
    float edgeFade = smoothstep(0.0, 0.04, t) * smoothstep(0.5, 0.44, t);
    return result * edgeFade;
}

// ─── Moon ─────────────────────────────────────────────────────────────────────

vec3 getMoon(vec2 uv, float t) {
    // Visible only at night / dusk
    float moonAlpha = 0.0;
    if (t > 0.40) moonAlpha = smoothstep(0.40, 0.80, t);
    if (t < 0.14) moonAlpha = smoothstep(0.14, 0.0,  t);
    if (moonAlpha < 0.001) return vec3(0.0);

    float aspect   = iResolution.x / iResolution.y;
    // Moon arcs opposite to the sun (offset by 0.5 in t-space)
    float mt       = fract(t + 0.5);
  //float moonX    = 0.06 + mt * 2.0 * (aspect - 0.12);
  //float moonY    = sin(mt * 3.14159) * 0.55 + 0.08;
    float moonX    = 0.05 + t * 2.0 * (aspect - 0.1);
    float moonY    = sin(t * 2.0 * 3.14159) * 0.62 + 0.05;
    
float moonT = fract(t + 0.5);   // przesunięcie fazy o pół doby
moonX = 0.05 + moonT * 2.0 * (aspect - 0.1);
moonY = sin(moonT * 2.0 * 3.14159) * 0.62 + 0.05;
    
    vec2  moonPos  = vec2(moonX, moonY);

    float px   = 0.001;
    vec2  pUV  = floor(uv / px) * px + px * 0.5;
    float dist = distance(pUV, moonPos);

    float disc = step(dist, 0.018);

    // Crescent shadow: slightly offset dark circle
    vec2  shadow    = moonPos + vec2(0.010, 0.006);
    float shadowDist = distance(pUV, shadow);
    float crescent  = disc * (1.0 - step(shadowDist, 0.016));

    // Soft glow
    float glow = step(dist, 0.040) * 0.12 + step(dist, 0.060) * 0.05;

    vec3 moonCol = vec3(0.88, 0.88, 0.76);
    vec3 result  = moonCol * clamp(crescent + glow, 0.0, 1.0);
    return result * moonAlpha;
}

// ─── Stars ────────────────────────────────────────────────────────────────────

vec3 getStars(vec2 uv, float t) {
    float starAlpha = 0.0;
    if (t > 0.60 && t <= 1.0) starAlpha = smoothstep(0.60, 0.78, t);
    if (t < 0.10)              starAlpha = smoothstep(0.10, 0.0,  t);
    starAlpha *= smoothstep(0.0, 0.38, uv.y);
    if (starAlpha < 0.001) return vec3(0.0);

    float gridSm = 0.005;
    float gridLg = 0.012;

    vec3 col = vec3(0.0);

    // Small dense stars
    {
        vec2 cell = floor(uv / gridSm);
        float r   = hash(cell);
        if (r < 0.18) {
            vec2 offset  = vec2(hash(cell + 0.2), hash(cell + 0.6)) * gridSm;
            vec2 starPos = cell * gridSm + offset;
            float d      = distance(uv, starPos);
            float star   = step(d, gridSm * 0.16);
            float tw     = sin(iTime * (1.2 + r * 3.5) + r * 6.28) * 0.4 + 0.6;
            float bright = (0.2 + r * 0.8) * pow(tw, 1.6);
            vec3  sc     = mix(vec3(0.70, 0.80, 1.0), vec3(1.0, 0.95, 0.80), hash(cell + 1.1));
            col += sc * bright * star;
        }
    }

    // Large bright stars with cross spike
    {
        vec2 cell = floor(uv / gridLg);
        float r   = hash(cell + 9.3);
        if (r < 0.07) {
            vec2 offset  = vec2(hash(cell + 0.1), hash(cell + 0.9)) * gridLg;
            vec2 starPos = cell * gridLg + offset;
            vec2 delta   = uv - starPos;
            float d      = length(delta);
            float disc   = step(d, gridLg * 0.12);

            // Cross diffraction spikes
            float spW    = gridLg * 0.025;
            float spikeH = step(abs(delta.x), spW) * smoothstep(gridLg * 0.40, gridLg * 0.12, abs(delta.y));
            float spikeV = step(abs(delta.y), spW) * smoothstep(gridLg * 0.40, gridLg * 0.12, abs(delta.x));

            float tw = sin(iTime * (0.8 + r * 2.0) + r * 6.28) * 0.35 + 0.65;
            float bright = (0.5 + r * 0.5) * tw;
            vec3  sc = mix(vec3(0.78, 0.88, 1.0), vec3(1.0, 0.92, 0.72), hash(cell + 2.5));
            col += sc * bright * clamp(disc + spikeH * 0.6 + spikeV * 0.6, 0.0, 1.0) * 1.4;
        }
    }

    return col * starAlpha;
}

// ─── Clouds ───────────────────────────────────────────────────────────────────

vec4 getCloud(vec2 uv, float t) {
    float px = 0.008;
    vec2  pUV = floor(uv / px) * px + px * 0.5;

    // Two cloud layers at different altitudes and speeds
    float s1 = iTime * 0.016;
    float s2 = iTime * 0.009;
    float s3 = iTime * 0.022;

    // Layer A – mid-level cumulus
    vec2 uvA = vec2(pUV.x + s1, pUV.y * 2.6);
    float nA = fbm(uvA * 3.2, 4);

    // Layer B – high cirrus (thinner, faster)
    vec2 uvB = vec2(pUV.x + s3, pUV.y * 1.8 + 0.55);
    float nB = fbm(uvB * 2.0, 3) * 0.6;

    // Layer C – low haze band
    vec2 uvC = vec2(pUV.x + s2, pUV.y * 3.2 + 0.2);
    float nC = fbm(uvC * 4.0, 3) * 0.5;

    // Height masks
    float maskA = smoothstep(0.20, 0.36, uv.y) * smoothstep(0.68, 0.52, uv.y);
    float maskB = smoothstep(0.45, 0.58, uv.y) * smoothstep(0.85, 0.72, uv.y);
    float maskC = smoothstep(0.10, 0.22, uv.y) * smoothstep(0.30, 0.20, uv.y);

    float cloudA = smoothstep(0.44, 0.66, nA) * maskA;
    float cloudB = smoothstep(0.40, 0.58, nB) * maskB;
    float cloudC = smoothstep(0.42, 0.60, nC) * maskC * 0.55;

    // Quantize for pixel art feel
    cloudA = floor(cloudA * 5.0) / 5.0;
    cloudB = floor(cloudB * 4.0) / 4.0;
    cloudC = floor(cloudC * 3.0) / 3.0;

    float density = clamp(cloudA + cloudB * 0.65 + cloudC * 0.40, 0.0, 1.0);
    if (density < 0.001) return vec4(0.0);

    // Cloud colours per time of day
    vec3 cDay    = vec3(0.96, 0.97, 1.00);
    vec3 cDawn   = vec3(0.95, 0.75, 0.50);
    vec3 cSunset = vec3(0.92, 0.50, 0.26);
    vec3 cNight  = vec3(0.08, 0.07, 0.16);
    vec3 cDusk   = vec3(0.18, 0.10, 0.26);

    vec3 cloudColor;
    if      (t < 0.18) { cloudColor = cNight; }
    else if (t < 0.28) { cloudColor = mix(cNight, cDawn,    smoothstep(0.18, 0.28, t)); }
    else if (t < 0.36) { cloudColor = mix(cDawn,  cDay,     smoothstep(0.28, 0.36, t)); }
    else if (t < 0.42) { cloudColor = cDay; }
    else if (t < 0.52) { cloudColor = mix(cDay,    cSunset, smoothstep(0.42, 0.52, t)); }
    else if (t < 0.64) { cloudColor = mix(cSunset, cDusk,   smoothstep(0.52, 0.64, t)); }
    else if (t < 0.76) { cloudColor = mix(cDusk,   cNight,  smoothstep(0.64, 0.76, t)); }
    else               { cloudColor = cNight; }

    // Silver lining – edge brightening when sun is low
    float sunBelow = smoothstep(0.42, 0.50, t) * smoothstep(0.50, 0.42, t); // peaks at t≈0.46
    float edgeMask = (cloudA > 0.001 ? 1.0 : 0.0) * smoothstep(0.30, 0.12, cloudA); // thin edges
    cloudColor = mix(cloudColor, cloudColor * 1.6 + vec3(0.18, 0.10, 0.02), edgeMask * sunBelow * 0.7);

    // Vertical shading (tops brighter)
    float topShade = smoothstep(0.20, 0.50, uv.y);
    cloudColor *= 0.72 + topShade * 0.28;

    return vec4(cloudColor, density);
}

// ─── Main ─────────────────────────────────────────────────────────────────────

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    vec2 uv = fragCoord.xy / iResolution.y;
    float t = mod(2.0*iDate.w / 86400.0, 1.0);
    vec3 sky    = getSky(uv, t);
    vec3 sun    = getSun(uv, t);
    vec3 moon   = getMoon(uv, t);
    vec3 stars  = getStars(uv, t);
    vec4 cloud  = getCloud(uv, t);

    vec3 color  = sky + sun + moon + stars;
    color       = mix(color, cloud.rgb, cloud.a * 0.92);

    // Subtle vignette
    vec2 centered = uv - vec2(iResolution.x / iResolution.y * 0.5, 0.5);
    float vignette = 1.0 - smoothstep(0.45, 1.10, length(centered) * 0.9);
    color *= 0.88 + vignette * 0.12;

    fragColor = vec4(color, 1.0);
}