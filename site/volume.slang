// The renderer's volume program. It marches one of three datasets with marchVolume(). The cloud is
// lit from one direction by how much of the light gets to each sample and how much of that the
// cloud turns toward the eye, which a user's module changes in IVolumeShaderHooks::scatter(). The
// head phantom is a scan-like field of tissue values, lit by its gradient as a medical renderer
// would. So is the echo, a heart valve that opens and closes, seen as a 3D ultrasound probe sees
// it: speckled, in a cone that spreads from the probe. A module changes the samples of any of them
// in clip(), opacity(), color(), lit() and output().

import slangkit_volume;

type_param U : IVolumeShaderHooks;
typealias Default_IVolumeShaderHooks = DefaultVolumeShaderHooks;

struct Scene
{
    float4 eye;
    float4 right;
    float4 up;
    float4 forward;
    float4 lightDirection;
    float2 viewport;
    float  extinction;
    float  anisotropy;
    uint   dataset;
    float  time;
};

[vk::binding(0, 0)] ConstantBuffer<Scene> scene;
[vk::binding(0, 1)] ConstantBuffer<VolumeHookBlock<U>> hookBlock;

static const uint   kCloud        = 0u;
static const uint   kPhantom      = 1u;
static const uint   kEcho         = 2u;
static const float  kStep         = 0.045f;
static const float  kScanStep     = 0.012f;
static const uint   kLightSteps   = 5u;
static const float  kLightStep    = 0.06f;
static const float  kLightGrowth  = 1.6f;
static const uint   kOrders       = 3u;
static const float  kOrderWeights = 1.75f;
static const float3 kSunlight     = float3(2.6f, 2.45f, 2.2f);
static const float3 kSkylight     = float3(0.2f, 0.27f, 0.38f);

// The cloud fills the box from -1 to 1, which is the volume's texture space from 0 to 1.
static const float4x4 kWorldToTexture = float4x4(0.5f, 0.f, 0.f, 0.5f,
                                                 0.f, 0.5f, 0.f, 0.5f,
                                                 0.f, 0.f, 0.5f, 0.5f,
                                                 0.f, 0.f, 0.f, 1.f);
static const float4x4 kTextureToWorld = float4x4(2.f, 0.f, 0.f, -1.f,
                                                 0.f, 2.f, 0.f, -1.f,
                                                 0.f, 0.f, 2.f, -1.f,
                                                 0.f, 0.f, 0.f, 1.f);

float puff(float3 p, float3 center, float radius)
{
    float3 offset = (p - center) / radius;
    float  inside = max(1.f - dot(offset, offset), 0.f);
    return inside * inside * inside;
}

// A few puffs with a flat base and their edges broken up, between 0 for clear air and 1 for the
// thickest cloud.
float density(float3 texCoord)
{
    float3 p = 2.f * texCoord - 1.f;
    float3 q = p + 0.09f * sin(4.1f * p.yzx + float3(0.f, 1.3f, 2.1f)) +
               0.035f * sin(10.3f * p.zxy + float3(1.7f, 0.4f, 2.9f));
    float cloud = puff(q, float3(-0.3f, -0.12f, 0.04f), 0.46f) +
                  puff(q, float3(0.28f, -0.14f, -0.06f), 0.48f) +
                  puff(q, float3(0.f, 0.1f, 0.f), 0.46f) +
                  puff(q, float3(-0.08f, -0.16f, 0.3f), 0.38f) +
                  puff(q, float3(0.1f, -0.12f, -0.32f), 0.38f) +
                  puff(q, float3(0.18f, 0.3f, 0.08f), 0.3f) +
                  puff(q, float3(-0.2f, 0.26f, -0.06f), 0.28f);
    cloud += 0.13f * sin(13.f * q.x) * sin(13.f * q.y) * sin(13.f * q.z) +
             0.06f * sin(29.f * q.x + 1.f) * sin(29.f * q.y + 2.f) * sin(29.f * q.z);
    cloud *= smoothstep(-0.46f, -0.28f, p.y);
    return smoothstep(0.24f, 0.5f, cloud);
}

// A head phantom after Shepp and Logan's: ellipsoids that each add their value inside them, in a
// frame with x across the head, y from back to front and z up. Bone is 1, brain 0.2, the fluid in
// the ventricles 0 like the air, and the denser tissue and small lesions 0.3. The values change
// at the edges with nothing in between, so no edge passes for another tissue; the lighting takes
// its normal from a copy with soft edges.
static const float4 kEllipsoidCenterAngle[10] = {
    float4(0.f, 0.f, 0.f, 0.f),          float4(0.f, -0.0184f, 0.f, 0.f),
    float4(0.22f, 0.f, 0.f, -0.314f),    float4(-0.22f, 0.f, 0.f, 0.314f),
    float4(0.f, 0.35f, -0.15f, 0.f),     float4(0.f, 0.1f, 0.25f, 0.f),
    float4(0.f, -0.1f, 0.25f, 0.f),      float4(-0.08f, -0.605f, 0.f, 0.f),
    float4(0.f, -0.606f, 0.f, 0.f),      float4(0.06f, -0.605f, 0.f, 0.f),
};
static const float4 kEllipsoidAxesValue[10] = {
    float4(0.69f, 0.92f, 0.81f, 1.f),    float4(0.645f, 0.86f, 0.765f, -0.8f),
    float4(0.11f, 0.31f, 0.22f, -0.2f),  float4(0.16f, 0.41f, 0.28f, -0.2f),
    float4(0.21f, 0.25f, 0.41f, 0.1f),   float4(0.046f, 0.046f, 0.05f, 0.1f),
    float4(0.046f, 0.046f, 0.05f, 0.1f), float4(0.046f, 0.023f, 0.05f, 0.1f),
    float4(0.023f, 0.023f, 0.02f, 0.1f), float4(0.023f, 0.046f, 0.02f, 0.1f),
};

float phantom(float3 texCoord, float soft)
{
    float3 p = 2.f * texCoord - 1.f;
    float3 q = float3(p.x, -p.z, p.y) / 0.95f;
    float  value = 0.f;
    for (uint i = 0u; i < 10u; i++) {
        float4 ca = kEllipsoidCenterAngle[i];
        float4 av = kEllipsoidAxesValue[i];
        float3 d  = q - ca.xyz;
        float  c  = cos(ca.w);
        float  s  = sin(ca.w);
        float3 r  = float3(c * d.x + s * d.y, c * d.y - s * d.x, d.z) / av.xyz;
        float  rr = dot(r, r);
        value += av.w * (soft > 0.f ? 1.f - smoothstep(1.f - soft, 1.f + soft, rr) : float(rr < 1.f));
    }
    return value;
}

float phantom(float3 texCoord) { return phantom(texCoord, 0.f); }

float hash(float3 p)
{
    p = frac(p * 0.3183099f + float3(0.1f, 0.2f, 0.3f));
    p *= 17.f;
    return frac(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(float3 p)
{
    float3 i = floor(p);
    float3 f = p - i;
    f = f * f * (3.f - 2.f * f);
    float4 low  = float4(hash(i), hash(i + float3(1.f, 0.f, 0.f)),
                         hash(i + float3(0.f, 1.f, 0.f)), hash(i + float3(1.f, 1.f, 0.f)));
    float4 high = float4(hash(i + float3(0.f, 0.f, 1.f)), hash(i + float3(1.f, 0.f, 1.f)),
                         hash(i + float3(0.f, 1.f, 1.f)), hash(i + float3(1.f, 1.f, 1.f)));
    float4 mixed = lerp(low, high, f.z);
    return lerp(lerp(mixed.x, mixed.y, f.x), lerp(mixed.z, mixed.w, f.x), f.y);
}

float capsule(float3 p, float3 a, float3 b, float radius)
{
    float3 along = b - a;
    float  h     = saturate(dot(p - a, along) / dot(along, along));
    return length(p - a - h * along) - radius;
}

// The echo's anatomy as a distance, negative inside tissue: a chamber wall around the z axis, two
// leaflets that meet along a curved line and part as the valve opens, and behind them the far wall
// and two muscles tethered to the leaflets.
float echoTissue(float3 p)
{
    float rho    = length(p.xy);
    float angle  = atan2(p.y, p.x);
    float radius = 0.6f + 0.035f * sin(3.f * angle + 0.7f) + 0.1f * smoothstep(0.1f, -0.7f, p.z);
    float wall   = max(radius - rho, abs(p.z + 0.1f) - 0.75f);

    float beat    = 0.5f + 0.5f * sin(4.f * scene.time);
    float opening = 0.015f + 0.2f * beat * beat;
    float across  = 1.f - p.x * p.x / 0.17f;
    float gap     = opening * across - abs(p.y - 0.13f + 0.55f * p.x * p.x);
    // The free edges fall away from the probe as they part.
    float dome    = 0.1f - 0.25f * rho * rho - 0.9f * opening * exp(-14.f * max(-gap, 0.f));
    float leaflet = max(max(abs(p.z - dome) - 0.045f, rho - 0.66f), gap);

    float back   = -0.72f + 0.25f * rho * rho - p.z;
    float muscle = min(capsule(p, float3(-0.3f, -0.2f, -0.75f), float3(-0.2f, -0.05f, -0.4f), 0.1f),
                       capsule(p, float3(0.32f, -0.12f, -0.75f), float3(0.2f, 0.f, -0.42f), 0.09f));
    return min(min(wall, leaflet), min(-back, muscle));
}

float echo(float3 texCoord)
{
    float3 p = 2.f * texCoord - 1.f;
    // The cone the probe sees, from an apex in front of the volume.
    float cone = length(p.xy) - 0.42f * (1.95f - p.z);
    if (cone > 0.f || p.z > 0.62f)
        return 0.f;
    float tissue = echoTissue(p);
    // Speckle only matters near a boundary.
    if (tissue > 0.14f)
        return 0.06f;
    float speckle = 0.65f * noise(11.f * p) + 0.35f * noise(27.f * p);
    return lerp(0.06f, 0.55f + 0.4f * speckle, smoothstep(0.045f, -0.045f, tissue + 0.07f * (speckle - 0.5f)));
}

float field(float3 texCoord)
{
    switch (scene.dataset) {
    case kPhantom: return phantom(texCoord);
    case kEcho:    return echo(texCoord);
    default:       return density(texCoord);
    }
}

struct Cloud : IVolumeSampler
{
    typealias Cursor = float3;
    VolumeGrid grid()
    {
        VolumeGrid g = VolumeGrid();
        g.dims       = float3(128.f);
        g.spacing    = float3(2.f / 127.f);
        return g;
    }
    float3 locate(float3 texCoord) { return texCoord; }
    float4 sample(float3 c) { return float4(field(c), 0.f, 0.f, 0.f); }
    // Scattering needs no normal, so the cloud spares the march the six samples of a gradient.
    // The scans are lit by theirs.
    override float3 gradient(float3 c, float3 texCoord, uint component)
    {
        if (scene.dataset == kCloud)
            return float3(0.f);
        if (scene.dataset == kEcho) {
            const float w = 1.f / 100.f;
            return float3(echo(c + float3(w, 0.f, 0.f)) - echo(c - float3(w, 0.f, 0.f)),
                          echo(c + float3(0.f, w, 0.f)) - echo(c - float3(0.f, w, 0.f)),
                          echo(c + float3(0.f, 0.f, w)) - echo(c - float3(0.f, 0.f, w))) /
                   (2.f * w);
        }
        const float h    = 1.f / 256.f;
        const float soft = 0.08f;
        return float3(phantom(c + float3(h, 0.f, 0.f), soft) - phantom(c - float3(h, 0.f, 0.f), soft),
                      phantom(c + float3(0.f, h, 0.f), soft) - phantom(c - float3(0.f, h, 0.f), soft),
                      phantom(c + float3(0.f, 0.f, h), soft) - phantom(c - float3(0.f, 0.f, h), soft)) /
               (2.f * h);
    }
};

// The cloud's droplets, and presets for the scans: for the phantom one that shows the skull faintly
// and the denser tissue inside it, and for the echo one that shows tissue in gray and leaves out
// blood.
struct Droplets : ITransferFunction
{
    float normalize(uint component, float value) { return value; }
    float opacity(uint component, float normalized)
    {
        if (scene.dataset == kPhantom)
            return 0.25f * smoothstep(0.6f, 0.9f, normalized) +
                   0.6f * smoothstep(0.26f, 0.3f, normalized) * (1.f - smoothstep(0.34f, 0.38f, normalized));
        if (scene.dataset == kEcho)
            return 0.7f * smoothstep(0.3f, 0.5f, normalized);
        return 1.f - exp(-scene.extinction * normalized);
    }
    float3 color(uint component, float normalized)
    {
        if (scene.dataset == kPhantom)
            return normalized > 0.5f ? float3(0.93f, 0.9f, 0.82f) : float3(0.9f, 0.45f, 0.35f);
        if (scene.dataset == kEcho)
            return float3(normalized);
        return float3(0.97f);
    }
};

// What the light sees of the cloud at a point, before any hook.
VolumeSample cloudSample(float3 texCoord, float step)
{
    VolumeSample s = VolumeSample();
    s.texCoord     = texCoord;
    s.position     = mul(kTextureToWorld, float4(texCoord, 1.f)).xyz;
    s.step         = step;
    s.normalized   = density(texCoord);
    s.values       = float4(s.normalized, 0.f, 0.f, 0.f);
    return s;
}

// How much of the light gets to a point of the cloud: a short march toward the light, with
// steps that grow as they leave the point. clip() and opacity() run on its samples too, so what
// a module hides or thins casts the shadow it should.
float lightReaching(float3 texCoord, float3 toLight)
{
    Droplets droplets;
    float    reaching = 1.f;
    float    from     = 0.f;
    float    step     = kLightStep;
    for (uint i = 0u; i < kLightSteps; i++) {
        float3 at = texCoord + mul(kWorldToTexture, float4(toLight * (from + 0.5f * step), 0.f)).xyz;
        from += step;
        if (all(at >= float3(0.f)) && all(at <= float3(1.f))) {
            VolumeSample s = cloudSample(at, step);
            if (hookBlock.hooks.clip(s)) {
                s.opacity = droplets.opacity(0u, s.normalized);
                hookBlock.hooks.opacity(s);
                reaching *= 1.f - correctOpacity(s.opacity, step, 1.f, 1.f);
            }
        }
        step *= kLightGrowth;
    }
    return reaching;
}

struct Sunlit : IVolumeHooks
{
    float3 view;

    override bool shades() { return true; }

    // The march's own sample, so scatter() sees where the sample is along the ray and the
    // opacity that opacity() left it.
    override float3 shadeSample(VolumeSample s, float3 normal)
    {
        if (scene.dataset != kCloud)
            return gradientLit(s.color, normal);
        float3 toLight = normalize(scene.lightDirection.xyz);

        // Light that has scattered more than once has lost its direction and gets further into
        // the cloud. Each order stands for that with half the anisotropy, a thinner cloud and
        // half the weight of the one before. scatter() runs on every one of them.
        float through  = lightReaching(s.texCoord, toLight);
        float weight   = 1.f;
        float sunlight = 0.f;
        for (uint order = 0u; order < kOrders; order++) {
            VolumeScatter c = volumeScatter(s, 0u, toLight, view, scene.anisotropy * weight);
            c.order         = order;
            c.transmittance = through;
            sunlight += weight * scatterLight(hookBlock.hooks, c);
            weight *= 0.5f;
            through = sqrt(through);
        }
        float3 radiance = s.color * (kSunlight * sunlight / kOrderWeights + kSkylight);
        return 1.f - exp(-radiance);
    }

    // Two-sided Blinn-Phong with the gradient as the normal and a light near the eye. Where the
    // field is flat there is no normal, and the sample keeps its color.
    float3 gradientLit(float3 color, float3 gradient)
    {
        float length = sqrt(dot(gradient, gradient));
        if (length < 1e-3f)
            return color;
        float3 n       = -gradient / length;
        float3 toLight = normalize(view + 0.6f * normalize(scene.lightDirection.xyz));
        float  diffuse = abs(dot(n, toLight));
        float  shine   = pow(abs(dot(n, normalize(toLight + view))), 48.f);
        return color * (0.3f + 0.7f * diffuse) + 0.3f * shine;
    }
};

float3 sky(float3 direction)
{
    if (scene.dataset != kCloud)
        return lerp(float3(0.015f, 0.017f, 0.022f), float3(0.06f, 0.065f, 0.08f),
                    0.5f + 0.5f * direction.y);
    float  sun  = max(dot(direction, normalize(scene.lightDirection.xyz)), 0.f);
    float3 air  = lerp(float3(0.36f, 0.52f, 0.78f), float3(0.09f, 0.2f, 0.46f),
                       smoothstep(-0.3f, 0.7f, direction.y));
    return air + float3(1.f, 0.95f, 0.85f) * (0.2f * pow(sun, 24.f) + 4.f * pow(sun, 5000.f));
}

[shader("vertex")]
float4 vertexMain(uint vertex : SV_VertexID) : SV_Position
{
    return float4(vertex == 1u ? 3.f : -1.f, vertex == 2u ? 3.f : -1.f, 0.f, 1.f);
}

[shader("fragment")]
float4 fragmentMain(float4 position : SV_Position) : SV_Target
{
    float2 ndc = float2(position.x / scene.viewport.x * 2.f - 1.f,
                        1.f - position.y / scene.viewport.y * 2.f);
    float3 direction = normalize(scene.forward.xyz + ndc.x * scene.right.xyz + ndc.y * scene.up.xyz);

    bool        scan = scene.dataset != kCloud;
    float       step = scan ? kScanStep : kStep;
    VolumeMarch m    = VolumeMarch();
    m.baseStep       = step;
    // Opacity is per unit of distance: a scan's is per 2% of half the box, so a thin skull stays
    // visible at the finer step.
    m.unitDistance   = scan ? 0.02f : 1.f;
    m.maxSteps       = scan ? 320u : 128u;
    m.jitter         = jitterHash(position.xy) * step;
    m.textureToWorld = kTextureToWorld;

    Sunlit sunlit;
    sunlit.view = -direction;
    VolumeResult r = marchVolume(Cloud(), Droplets(), NoMacrocells(), sunlit, hookBlock.hooks,
                                 volumeRay(kWorldToTexture, scene.eye.xyz, direction, kFarAway), m);
    return float4(r.color.rgb + (1.f - r.color.a) * sky(direction), 1.f);
}
