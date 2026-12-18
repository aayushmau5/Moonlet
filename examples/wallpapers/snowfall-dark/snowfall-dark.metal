// Snowfall Dark — moonlit pines and three depths of falling snow.
// pines.jpg: Samuel Pagel, 2015, CC0, resized for Moonlet.
// https://commons.wikimedia.org/wiki/File:Fog_over_the_Snow_Topped_pines_(Unsplash).jpg

constant float3 ink[] = {
    float3(0.016, 0.027, 0.059),
    float3(0.027, 0.055, 0.098),
    float3(0.047, 0.094, 0.145),
    float3(0.074, 0.145, 0.200),
    float3(0.118, 0.200, 0.263),
    float3(0.176, 0.263, 0.337),
    float3(0.263, 0.345, 0.427),
    float3(0.427, 0.518, 0.604)
};

constant int bayer[] = {
     0,  8,  2, 10,
    12,  4, 14,  6,
     3, 11,  1,  9,
    15,  7, 13,  5
};

float3 forest(float2 pixel, float2 size, texture2d<float> photo) {
    // Use a fixed mip level across each block so sampling doesn't shimmer.
    constexpr sampler s(filter::linear, mip_filter::linear, address::clamp_to_edge);
    float2 imageSize = float2(photo.get_width(), photo.get_height());
    float zoom = min(imageSize.x / size.x, imageSize.y / size.y);
    float2 uv = ((pixel + 0.5) - size * 0.5) * zoom / imageSize + 0.5;
    float3 rgb = photo.sample(s, uv, level(log2(zoom))).rgb;
    float light = dot(rgb, float3(0.25, 0.65, 0.10));
    int2 xy = int2(pixel) & 3;
    float dither = (float(bayer[xy.x + 4 * xy.y]) - 7.5) / 16.0;
    float tone = (light - 0.10) * 8.0 + 0.58 * dither;
    float3 trees = ink[int(clamp(round(tone), 0.0, 7.0))];
    // Pool the moonlight in the mist just above the tree line.
    float mist = smoothstep(0.75, 0.89, light) * smoothstep(0.45, 0.72, uv.y);
    float3 sky = mix(ink[3], float3(0.29, 0.34, 0.48), saturate((light - 0.81) * 7.0));
    sky = mix(sky, float3(0.028, 0.043, 0.106), smoothstep(0.68, 1.04, uv.y));
    return mix(trees, sky, mist);
}

uint hash(uint x) {
    x ^= x >> 16;
    x *= 0x7feb352du;
    x ^= x >> 15;
    x *= 0x846ca68bu;
    return x ^ (x >> 16);
}

// Each moving cell contains at most one flake. Keep its whole path inside
// that cell so no fragment has to search neighboring cells.
float snow(float2 pixel, float side, float time, float speed, float wind, uint seed, bool close) {
    float x = pixel.x / side - wind;
    uint column = hash(as_type<uint>(int(floor(x))) ^ seed);
    // Vary descent by column. Only the fractional travel goes into the
    // pixel coordinates, preserving precision over long sessions.
    float fall = time * speed * (0.75 + float(column & 255u) / 512.0);
    float y = pixel.y / side + fract(fall);
    uint row = uint(floor(y)) + uint(fall);
    uint flake = hash(column + row);
    float2 jitter = float2(flake & 255u, (flake >> 8) & 255u) / 255.0 - 0.5;
    float phase = float((flake >> 16) & 255u) * (2.0 * M_PI_F / 256.0);
    float2 center = 0.5 + jitter * float2(0.56, 0.78);
    center.x += 0.13 * sin(time * (0.9 + jitter.y * 0.6) + phase);
    // Snap the center to a whole pixel. A few close flakes span five pixels.
    float2 d = abs(round((fract(float2(x, y)) - center) * side));
    float opacity = float(flake >> 24) / 255.0;
    float radius = close && opacity > 0.74 ? 1.0 : 0.0;
    return d.x + d.y <= radius ? smoothstep(0.10, 0.85, opacity) : 0.0;
}

fragment float4 wallpaper(VertexOut in [[stage_in]], constant Uniforms& u [[buffer(0)]],
                          texture2d<float> photo [[texture(0)]]) {
    // Keep the pixel grid near 300 rows and always use whole drawable pixels.
    float block = max(1.0, round(u.resolution.y / 300.0));
    float2 size = u.resolution / block;
    float2 pixel = floor(in.uv * size);
    float3 color = forest(pixel, size, photo);
    float t = u.time;
    float breeze = 0.22 * sin(t * 0.31) + 0.09 * sin(t * 0.71);
    float wind = t * 0.052 + breeze;
    float farSnow = snow(pixel, size.y / 19.0, t, 0.43, wind, 71u, false);
    float middle = snow(pixel, size.y / 12.0, t, 0.56, wind * 1.3, 123u, false);
    float nearSnow = snow(pixel, size.y / 6.5, t, 0.51, wind * 1.6, 513u, true);
    float cover = max(0.38 * farSnow, max(0.72 * middle, nearSnow));
    return float4(mix(color, float3(0.72, 0.82, 0.94), cover), 1.0);
}
