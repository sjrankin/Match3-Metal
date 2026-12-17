//
//  Shaders.metal
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

#include <metal_stdlib>
using namespace metal;

// MARK: - Layouts shared with Swift

/// One vertex of a mesh.
struct MeshVertex {
    /// The vertex position.
    float4 Position;
    /// The surface normal.
    float4 Normal;
};

/// One copy of a mesh to draw.
struct Instance {
    /// The mesh-to-world transform.
    float4x4 Model;
    /// The base color.
    float4 Color;
    /// Roughness, metallic, specular and clear coat.
    float4 Surface;
    /// Light the surface gives off.
    float4 Emission;
    /// The pattern kind (-1 is unlit) and its numbers.
    float4 Pattern;
};

/// One square facing the camera.
struct Sprite {
    /// The center, and the size in w.
    float4 PositionSize;
    /// Its color.
    float4 Color;
    /// How the shape falls off.
    float4 Params;
};

/// One vertex of a ribbon.
struct RibbonVertex {
    /// The position in the world.
    float4 Position;
    /// Its color.
    float4 Color;
};

/// A small light in the scene.
struct PointLight {
    /// The position, and the reach in w.
    float4 PositionRange;
    /// Its color.
    float4 Color;
};

/// What every shader needs for one frame.
struct FrameUniforms {
    /// World space to the camera's clip space.
    float4x4 ViewProjection;
    /// World space to the sun's clip space.
    float4x4 LightViewProjection;
    /// The camera position; time in w.
    float4 CameraPosition;
    /// The camera's right vector.
    float4 CameraRight;
    /// The camera's up vector.
    float4 CameraUp;
    /// Toward the sun; its energy in w.
    float4 SunDirection;
    /// Linear ambient color times energy; the strength of the sun's highlight in w.
    float4 Ambient;
    /// Reflections on, background kind, aspect ratio and number of point lights.
    float4 Params;
};

// MARK: - Lit meshes

/// What the mesh vertex shader passes on.
struct MeshOut {
    /// The clip-space position.
    float4 Position [[position]];
    /// The world position.
    float3 World;
    /// The world normal.
    float3 Normal;
    /// The position on the mesh.
    float3 Local;
    /// The normal on the mesh.
    float3 LocalNormal;
    /// The position on the mesh, before scaling.
    float3 Object;
    /// The middle of the instance in the world.
    float3 Center [[flat]];
    /// The instance's y axis in the world, as long as its scale: for a rod, from one piece's middle to the other's.
    float3 Spine [[flat]];
    /// The base color.
    float4 Color [[flat]];
    /// Roughness, metallic, specular and clear coat.
    float4 Surface [[flat]];
    /// Light given off.
    float4 Emission [[flat]];
    /// The pattern kind and its numbers.
    float4 Pattern [[flat]];
};

/// Places a mesh instance for the camera.
///
/// - Parameters:
///   - VertexId: Which vertex of the mesh.
///   - InstanceId: Which copy of the mesh.
///   - Vertices: The mesh's vertices.
///   - Instances: One entry for each copy.
///   - Frame: The frame's shared values.
vertex MeshOut MeshVertexShader(uint VertexId [[vertex_id]], uint InstanceId [[instance_id]],
                                const device MeshVertex *Vertices [[buffer(0)]], const device Instance *Instances [[buffer(1)]],
                                constant FrameUniforms &Frame [[buffer(2)]]) {
    MeshVertex In = Vertices[VertexId];
    Instance Item = Instances[InstanceId];
    float4 World = Item.Model * In.Position;
    MeshOut Out;
    Out.Position = Frame.ViewProjection * World;
    Out.World = World.xyz;
    Out.Normal = (Item.Model * float4(In.Normal.xyz, 0)).xyz;
    float3 Scale = float3(length(Item.Model[0].xyz), length(Item.Model[1].xyz), length(Item.Model[2].xyz));
    Out.Local = In.Position.xyz * Scale;
    Out.LocalNormal = In.Normal.xyz;
    Out.Object = In.Position.xyz;
    Out.Center = Item.Model[3].xyz;
    Out.Spine = Item.Model[1].xyz;
    Out.Color = Item.Color;
    Out.Surface = Item.Surface;
    Out.Emission = Item.Emission;
    Out.Pattern = Item.Pattern;
    return Out;
}

/// The idle hint's patterns: which of black and the piece's color a point gets.
///
/// - Parameter In: The mesh vertex shader's output.
static float PatternShade(MeshOut In) {
    int Kind = int(In.Pattern.x + 0.5);
    if (Kind == 1) {
        float Turn = atan2(In.Local.x, In.Local.z) / (2 * M_PI_F) + 0.5;
        return fmod(floor(Turn * In.Pattern.y), 2.0);
    }
    if (Kind == 2) {
        if (abs(normalize(In.LocalNormal).y) > 0.9) {
            return fmod(floor(length(In.Local.xz) / In.Pattern.z), 2.0);
        }
        float Turn = atan2(In.Local.x, In.Local.z) / (2 * M_PI_F) + 0.5;
        return fmod(floor(Turn * In.Pattern.y), 2.0);
    }
    if (Kind == 3) {
        float3 Cell = floor(In.Local / In.Pattern.y + 0.001);
        float Sum = Cell.x + Cell.y + Cell.z;
        return Sum - 2.0 * floor(Sum / 2.0);
    }
    // A flat checkerboard on each face.
    float3 N = abs(In.LocalNormal);
    float2 Across = N.x >= N.y && N.x >= N.z ? In.Local.zy : (N.y >= N.z ? In.Local.xz : In.Local.xy);
    float2 Cell = floor(clamp(Across / 0.92 + 0.5, 0.0, 0.999) * In.Pattern.y);
    float Sum = Cell.x + Cell.y;
    return 1.0 - (Sum - 2.0 * floor(Sum / 2.0));
}

/// How far a point is outside a box centered on the origin (negative inside).
///
/// - Parameters:
///   - P: The point.
///   - Half: Half the box's width and height.
static float BoxDistance(float2 P, float2 Half) {
    float2 D = abs(P) - Half;
    return length(max(D, 0.0)) + min(max(D.x, D.y), 0.0);
}

/// How far a point is outside a color group's symbol (negative inside). The symbol fills the square from -1 to 1, y up.
///
/// - Parameters:
///   - Symbol: Which symbol, as `PieceSymbol` numbers them.
///   - P: The point.
static float SymbolDistance(int Symbol, float2 P) {
    switch (Symbol) {
    case 0: // Circle
        return length(P) - 0.82;
    case 1: { // Triangle
        float2 Q = float2(abs(P.x), P.y + 0.12);
        float Side = dot(Q - float2(0.0, 0.95), normalize(float2(0.866, 0.5)));
        return max(Side, -Q.y - 0.475);
    }
    case 2: // Square
        return BoxDistance(P, float2(0.72));
    case 3: { // Star
        const float2 K1 = float2(0.809017, -0.587785);
        const float2 K2 = float2(-0.809017, -0.587785);
        float2 Q = float2(abs(P.x), P.y);
        Q -= 2.0 * max(dot(K1, Q), 0.0) * K1;
        Q -= 2.0 * max(dot(K2, Q), 0.0) * K2;
        Q.x = abs(Q.x);
        Q.y -= 1.05;
        float2 Edge = 0.48 * float2(0.587785, 0.809017) - float2(0, 1);
        float Along = clamp(dot(Q, Edge) / dot(Edge, Edge), 0.0, 1.05);
        return length(Q - Edge * Along) * sign(Q.y * Edge.x - Q.x * Edge.y);
    }
    case 4: // Cross
        return min(BoxDistance(P, float2(0.9, 0.3)), BoxDistance(P, float2(0.3, 0.9)));
    case 5: // Ring
        return abs(length(P) - 0.66) - 0.22;
    case 6: // Bars
        return BoxDistance(float2(P.x, abs(P.y) - 0.42), float2(0.85, 0.22));
    default: // Diamond
        return (abs(P.x) / 0.68 + abs(P.y) - 1.0) * 0.56;
    }
}

/// How much of a point is inside a symbol (x) and inside the symbol or the rim around it (y).
///
/// - Parameters:
///   - Symbol: Which symbol.
///   - P: The point.
///   - Soft: How wide one pixel is, for smooth edges.
static float2 SymbolCoverage(int Symbol, float2 P, float Soft) {
    float D = SymbolDistance(Symbol, P);
    return float2(1 - smoothstep(-Soft, Soft, D), 1 - smoothstep(-Soft, Soft, D - 0.2));
}

/// Where a point is around `Center` as the camera sees it: right and up across the line of sight to `Center`.
///
/// - Parameters:
///   - World: The point.
///   - Center: The middle it is measured from.
///   - Frame: The frame's shared values.
static float2 FacingPosition(float3 World, float3 Center, constant FrameUniforms &Frame) {
    float3 View = normalize(Frame.CameraPosition.xyz - Center);
    float3 Right = normalize(cross(Frame.CameraUp.xyz, View));
    float3 Up = cross(View, Right);
    return float2(dot(World - Center, Right), dot(World - Center, Up));
}

/// Paints a piece's symbol over its color, on whichever face of the piece this point belongs to: white with a black rim on dark
/// colors, black with a white rim on light ones.
///
/// A sphere (marked 2 in the pattern's w) has the symbol facing the viewer, and the rods between joined spheres (3) carry it on
/// across the part of each sphere they cover.
///
/// - Parameters:
///   - In: The mesh vertex shader's output.
///   - Frame: The frame's shared values.
///   - Base: The color under the symbol.
static float3 PaintSymbol(MeshOut In, constant FrameUniforms &Frame, float3 Base) {
    float Number = In.Emission.w;
    if (abs(Number) < 0.5) {
        return Base;
    }
    float2 Across;
    float Radius = 0.23;
    // How far a corner symbol moves from the middle, and its size.
    float2 Aside = float2(-0.23, 0.23);
    float Small = 0.17;
    // The pixel size comes from a position that has no seams.
    float Pixel;
    int Placing = int(In.Pattern.w + 0.5);
    if (Placing >= 2) {
        float Unit = length(In.Spine);
        Across = FacingPosition(In.World, In.Center, Frame) / Unit;
        if (Placing == 3) {
            // A rod reaches from one piece's middle to the next one's. Which of the two symbols a point belongs to goes by how
            // it looks from the camera: seen at a slant, the nearer piece in space can be the wrong one.
            float2 Back = FacingPosition(In.World, In.Center - In.Spine * 0.5, Frame) / Unit;
            float2 Ahead = FacingPosition(In.World, In.Center + In.Spine * 0.5, Frame) / Unit;
            Across = length_squared(Back) < length_squared(Ahead) ? Back : Ahead;
        }
        Radius = 0.25;
        Pixel = length(fwidth(In.World)) / Unit;
    } else {
        float3 N = In.LocalNormal;
        float3 A = abs(N);
        float3 P = In.Object;
        if (A.z >= A.x && A.z >= A.y) {
            Across = float2(N.z > 0 ? P.x : -P.x, P.y);
        } else if (A.x >= A.y) {
            Across = float2(N.x > 0 ? -P.z : P.z, P.y);
        } else {
            Across = float2(P.x, N.y > 0 ? -P.z : P.z);
        }
        // A cone narrows toward the top.
        if (Placing == 1) {
            Across.y += 0.19;
            Radius = 0.17;
            Aside = float2(-0.1, 0.1);
            Small = 0.11;
        }
        Pixel = length(fwidth(In.Object));
    }
    if (Number < 0) {
        // Up and to the left, clear of the countdown number.
        Across -= Aside;
        Radius = Small;
    }
    float Soft = Pixel / Radius * 0.6;
    float2 Cover = SymbolCoverage(int(abs(Number) + 0.5) - 1, Across / Radius, Soft);
    bool Light = dot(In.Color.rgb, float3(0.2126, 0.7152, 0.0722)) > 0.32;
    float3 Ink = float3(Light ? 0.006 : 0.9);
    float3 Rim = float3(Light ? 0.9 : 0.006);
    return mix(mix(Base, Rim, Cover.y), Ink, Cover.x);
}

/// How many tiny facets face the half vector (the GGX distribution).
///
/// - Parameters:
///   - NdotH: The cosine between the normal and the half vector.
///   - Roughness: The surface roughness.
static float DistributionGGX(float NdotH, float Roughness) {
    float A = Roughness * Roughness;
    float A2 = A * A;
    float D = NdotH * NdotH * (A2 - 1) + 1;
    return A2 / (M_PI_F * D * D);
}

/// How much the tiny facets shadow and mask each other.
///
/// - Parameters:
///   - NdotL: The cosine between the normal and the light.
///   - NdotV: The cosine between the normal and the viewer.
///   - Roughness: The surface roughness.
static float Visibility(float NdotL, float NdotV, float Roughness) {
    float A = Roughness * Roughness;
    float V = NdotL * sqrt(NdotV * NdotV * (1 - A * A) + A * A);
    float L = NdotV * sqrt(NdotL * NdotL * (1 - A * A) + A * A);
    return 0.5 / max(V + L, 0.0001);
}

/// How reflectance rises at grazing angles.
///
/// - Parameters:
///   - F0: The reflectance seen head on.
///   - VdotH: The cosine between the viewer and the half vector.
static float3 Fresnel(float3 F0, float VdotH) {
    return F0 + (1 - F0) * pow(1 - VdotH, 5);
}

/// How much sunlight reaches a world position: 0 in shadow, 1 in the open.
///
/// - Parameters:
///   - World: The world position.
///   - Frame: The frame's shared values.
///   - ShadowMap: The depth seen from the sun.
static float ShadowAmount(float3 World, constant FrameUniforms &Frame, depth2d<float> ShadowMap) {
    constexpr sampler Compare(coord::normalized, filter::linear, address::clamp_to_edge, compare_func::less_equal);
    float4 Spot = Frame.LightViewProjection * float4(World, 1);
    float3 P = Spot.xyz / Spot.w;
    float2 UV = float2(P.x * 0.5 + 0.5, 0.5 - P.y * 0.5);
    if (any(UV < 0) || any(UV > 1) || P.z > 1) {
        return 1;
    }
    float Texel = 1.0 / ShadowMap.get_width();
    float Sum = 0;
    for (int X = -1; X <= 1; X++) {
        for (int Y = -1; Y <= 1; Y++) {
            Sum += ShadowMap.sample_compare(Compare, UV + float2(X, Y) * Texel, P.z - 0.0008);
        }
    }
    return Sum / 9;
}

/// What glossy pieces reflect: the drawn sky's gradient, or a soft sky when the background is the plain color.
///
/// - Parameters:
///   - Direction: The direction reflected.
///   - Roughness: The surface roughness.
///   - Background: Which background is shown.
static float3 ReflectedSky(float3 Direction, float Roughness, int Background) {
    float Up = clamp(Direction.y * 0.5 + 0.5, 0.0, 1.0);
    if (Background == 1) {
        return mix(float3(0.60, 0.82, 0.98), float3(0.12, 0.40, 0.88), Up);
    }
    if (Background == 2) {
        return mix(float3(0.035, 0.05, 0.14), float3(0.005, 0.012, 0.05), Up) * 0.6;
    }
    if (Background == 3) {
        return float3(0.01, 0.012, 0.03);
    }
    float3 Top = float3(0.171, 0.319, 0.787);
    float3 Horizon = float3(0.787, 0.787, 0.888);
    float3 GroundHorizon = float3(0.214, 0.214, 0.262);
    float3 Bottom = float3(0.013, 0.013, 0.019);
    float3 Sharp = Direction.y > 0 ? mix(Horizon, Top, pow(saturate(Direction.y), 0.5))
                                   : mix(GroundHorizon, Bottom, pow(saturate(-Direction.y), 0.4));
    return mix(Sharp, mix(float3(0.11), float3(0.42, 0.52, 0.78), Up), Roughness);
}

/// The color of a surface under the sun, the ambient light and the point lights.
///
/// - Parameters:
///   - Albedo: The surface color.
///   - Surface: Roughness, metallic, specular and clear coat.
///   - World: The world position.
///   - Normal: The surface normal.
///   - Frame: The frame's shared values.
///   - Lights: The point lights.
///   - ShadowMap: The depth seen from the sun.
static float3 Lit(float3 Albedo, float4 Surface, float3 World, float3 Normal, constant FrameUniforms &Frame,
                  constant PointLight *Lights, depth2d<float> ShadowMap) {
    float Roughness = clamp(Surface.x, 0.05, 1.0);
    float Metallic = Surface.y;
    float3 N = normalize(Normal);
    float3 V = normalize(Frame.CameraPosition.xyz - World);
    float3 L = normalize(Frame.SunDirection.xyz);
    float3 H = normalize(L + V);
    float NdotL = saturate(dot(N, L));
    float NdotV = max(dot(N, V), 0.001);
    float NdotH = saturate(dot(N, H));
    float VdotH = saturate(dot(V, H));
    float3 F0 = mix(float3(0.16 * Surface.z * Surface.z), Albedo, Metallic);
    float3 Diffuse = Albedo * (1 - Metallic);

    float3 Color = Diffuse * Frame.Ambient.rgb;
    if (NdotL > 0) {
        /// How much sunlight reaches a world position: 0 in shadow, 1 in the open.
        float Shadow = ShadowAmount(World, Frame, ShadowMap);
        /// How many tiny facets face the half vector (the GGX distribution).
        float3 Specular = DistributionGGX(NdotH, Roughness) * Visibility(NdotL, NdotV, Roughness) * Fresnel(F0, VdotH)
            * M_PI_F * Frame.Ambient.w;
        float3 Sun = Diffuse + Specular;
        if (Surface.w > 0) {
            /// How many tiny facets face the half vector (the GGX distribution).
            float Coat = DistributionGGX(NdotH, 0.12) * 0.25 / max(VdotH * VdotH, 0.01) * Fresnel(float3(0.04), VdotH).x;
            Sun += Coat * Surface.w * M_PI_F;
        }
        Color += Sun * NdotL * Frame.SunDirection.w * Shadow;
    }
    for (int Index = 0; Index < int(Frame.Params.w); Index++) {
        float3 To = Lights[Index].PositionRange.xyz - World;
        float Distance = length(To);
        float Range = Lights[Index].PositionRange.w;
        float Falloff = saturate(1 - pow(Distance / Range, 4));
        float Attenuation = Falloff * Falloff / max(Distance, 1.0);
        Color += (Diffuse + F0 * 0.3) * Lights[Index].Color.rgb * saturate(dot(N, To / max(Distance, 0.001))) * Attenuation;
    }
    if (Frame.Params.x > 0.5) {
        float3 Sky = ReflectedSky(reflect(-V, N), Roughness, int(Frame.Params.y));
        // How much is reflected for this roughness and viewing angle (Karis's approximation, as Godot uses).
        float4 R = Roughness * float4(-1, -0.0275, -0.572, 0.022) + float4(1, 0.0425, 1.04, -0.04);
        float A = min(R.x * R.x, exp2(-9.28 * NdotV)) * R.x + R.y;
        float2 Environment = float2(-1.04, 1.04) * A + R.zw;
        float3 Reflected = Sky * (F0 * Environment.x + Environment.y * clamp(50 * F0.g, Metallic, 1.0));
        if (Surface.w > 0) {
            // The clear coat takes some of the light the layer under it would have had.
            /// How reflectance rises at grazing angles.
            float Coat = Fresnel(float3(0.04), max(NdotV, 0.25)).x * Surface.w;
            Color *= 1 - Coat;
            Reflected = Reflected * (1 - Coat) + ReflectedSky(reflect(-V, N), 0.06, int(Frame.Params.y)) * Coat;
        }
        Color += Reflected;
    }
    return Color;
}

/// Shades a solid piece.
///
/// - Parameters:
///   - In: The mesh vertex shader's output.
///   - Frame: The frame's shared values.
///   - Lights: The point lights.
///   - ShadowMap: The depth seen from the sun.
fragment float4 LitFragmentShader(MeshOut In [[stage_in]], constant FrameUniforms &Frame [[buffer(2)]],
                                  constant PointLight *Lights [[buffer(3)]], depth2d<float> ShadowMap [[texture(0)]]) {
    if (In.Pattern.x < -0.5) {
        return In.Color;
    }
    if (In.Pattern.x > 0.5) {
        return float4(PaintSymbol(In, Frame, PatternShade(In) * In.Color.rgb), In.Color.a);
    }
    float3 Color = Lit(PaintSymbol(In, Frame, In.Color.rgb), In.Surface, In.World, In.Normal, Frame, Lights, ShadowMap) + In.Emission.rgb;
    return float4(Color, In.Color.a);
}

/// The checkerboard floor, squares one unit across. With the Sky behind, the gray squares are see-through.
///
/// - Parameters:
///   - In: The mesh vertex shader's output.
///   - Frame: The frame's shared values.
///   - Lights: The point lights.
///   - ShadowMap: The depth seen from the sun.
fragment float4 FloorFragmentShader(MeshOut In [[stage_in]], constant FrameUniforms &Frame [[buffer(2)]],
                                    constant PointLight *Lights [[buffer(3)]], depth2d<float> ShadowMap [[texture(0)]]) {
    float2 P = In.World.xz;
    // The checker averaged over the pixel's footprint, so it does not shimmer in the distance.
    float2 Width = max(fwidth(P), 0.001);
    float2 Wave = (abs(fract((P - Width * 0.5) * 0.5) - 0.5) - abs(fract((P + Width * 0.5) * 0.5) - 0.5)) * 2 / Width;
    float Gray = 0.5 + 0.5 * Wave.x * Wave.y;
    float3 GrayColor = float3(0.0222, 0.0222, 0.0242);
    float3 DarkColor = float3(0.0040, 0.0040, 0.0048);
    bool SeeThrough = int(Frame.Params.y) == 1;
    float Alpha = SeeThrough ? 1 - Gray : 1;
    if (Alpha < 0.01) {
        discard_fragment();
    }
    float3 Albedo = SeeThrough ? DarkColor : mix(DarkColor, GrayColor, Gray);
    float3 Color = Lit(Albedo, float4(0.9, 0, 0.5, 0), In.World, In.Normal, Frame, Lights, ShadowMap);
    return float4(Color, Alpha);
}

/// A Blocker's ball of light: nearly solid out to the middle, then fading to the rim.
///
/// - Parameters:
///   - In: The mesh vertex shader's output.
///   - Frame: The frame's shared values.
fragment float4 BallFragmentShader(MeshOut In [[stage_in]], constant FrameUniforms &Frame [[buffer(2)]]) {
    float Facing = abs(dot(normalize(In.Normal), normalize(Frame.CameraPosition.xyz - In.World)));
    float Out = sqrt(saturate(1 - Facing * Facing));
    float Alpha = Out < 0.4 ? mix(1.0, 0.9, Out / 0.4) : (Out < 0.7 ? mix(0.9, 0.4, (Out - 0.4) / 0.3) : mix(0.4, 0.0, (Out - 0.7) / 0.3));
    return float4(In.Color.rgb, Alpha * In.Color.a);
}

/// The veil multiplies what is behind it.
///
/// - Parameter In: The mesh vertex shader's output.
fragment float4 VeilFragmentShader(MeshOut In [[stage_in]]) {
    return float4(In.Color.rgb, 1);
}

/// The light the veil adds of its own, in its filter color: the same everywhere, so what it hides stays hidden.
///
/// - Parameter In: The mesh vertex shader's output.
fragment float4 VeilGlowFragmentShader(MeshOut In [[stage_in]]) {
    return float4(In.Color.rgb * In.Color.a * 0.006, 1);
}

/// Places a mesh instance as the sun sees it.
///
/// - Parameters:
///   - VertexId: Which vertex of the mesh.
///   - InstanceId: Which copy of the mesh.
///   - Vertices: The mesh's vertices.
///   - Instances: One entry for each copy.
///   - Frame: The frame's shared values.
vertex float4 ShadowVertexShader(uint VertexId [[vertex_id]], uint InstanceId [[instance_id]],
                                 const device MeshVertex *Vertices [[buffer(0)]], const device Instance *Instances [[buffer(1)]],
                                 constant FrameUniforms &Frame [[buffer(2)]]) {
    return Frame.LightViewProjection * (Instances[InstanceId].Model * Vertices[VertexId].Position);
}

// MARK: - Sprites, ribbons and labels

/// What the sprite vertex shader passes on.
struct SpriteOut {
    /// The clip-space position.
    float4 Position [[position]];
    /// Where in the square, from -1 to 1.
    float2 Corner;
    /// Its color.
    float4 Color [[flat]];
    /// How the shape fades toward its edge.
    float Falloff [[flat]];
    /// Which symbol a symbol sprite shows.
    float Symbol [[flat]];
};

/// Turns a sprite into a square facing the camera.
///
/// - Parameters:
///   - VertexId: Which corner of the square.
///   - InstanceId: Which sprite.
///   - Sprites: The sprites to draw.
///   - Frame: The frame's shared values.
vertex SpriteOut SpriteVertexShader(uint VertexId [[vertex_id]], uint InstanceId [[instance_id]],
                                    const device Sprite *Sprites [[buffer(0)]], constant FrameUniforms &Frame [[buffer(2)]]) {
    float2 Corner = float2(VertexId & 1 ? 1 : -1, VertexId & 2 ? 1 : -1);
    Sprite Item = Sprites[InstanceId];
    float3 World = Item.PositionSize.xyz
        + (Frame.CameraRight.xyz * Corner.x + Frame.CameraUp.xyz * Corner.y) * Item.PositionSize.w * 0.5
        + Frame.CameraRight.xyz * Item.Params.z + Frame.CameraUp.xyz * Item.Params.w;
    SpriteOut Out;
    Out.Position = Frame.ViewProjection * float4(World, 1);
    Out.Corner = Corner;
    Out.Color = Item.Color;
    Out.Falloff = Item.Params.x;
    Out.Symbol = Item.Params.y;
    return Out;
}

/// Draws the soft round shape of a sprite.
///
/// - Parameter In: The sprite vertex shader's output.
fragment float4 SpriteFragmentShader(SpriteOut In [[stage_in]]) {
    int Kind = int(In.Falloff + 0.5);
    if (Kind == 3) {
        // Room is left around the symbol for its rim.
        float2 P = In.Corner * 1.25;
        float2 Cover = SymbolCoverage(int(In.Symbol + 0.5), P, fwidth(P.x));
        if (Cover.y <= 0) {
            discard_fragment();
        }
        return float4(mix(float3(0.006), In.Color.rgb, Cover.x), Cover.y * In.Color.a);
    }
    float R = length(In.Corner);
    if (R >= 1) {
        discard_fragment();
    }
    float Alpha;
    if (Kind == 0) {
        Alpha = R < 0.25 ? mix(1.0, 0.55, R / 0.25) : (R < 0.6 ? mix(0.55, 0.12, (R - 0.25) / 0.35) : mix(0.12, 0.0, (R - 0.6) / 0.4));
    } else if (Kind == 1) {
        Alpha = R < 0.5 ? mix(1.0, 0.8, R / 0.5) : mix(0.8, 0.0, (R - 0.5) / 0.5);
    } else {
        Alpha = 1 - R;
    }
    return float4(In.Color.rgb, Alpha * In.Color.a);
}

/// Draws a countdown number.
///
/// - Parameters:
///   - In: The sprite vertex shader's output.
///   - Text: The label's texture.
fragment float4 LabelFragmentShader(SpriteOut In [[stage_in]], texture2d<float> Text [[texture(0)]]) {
    constexpr sampler Smooth(filter::linear, address::clamp_to_edge);
    float4 Sample = Text.sample(Smooth, float2(In.Corner.x * 0.5 + 0.5, 0.5 - In.Corner.y * 0.5));
    return Sample;
}

/// What the ribbon vertex shader passes on.
struct RibbonOut {
    /// The clip-space position.
    float4 Position [[position]];
    /// Its color.
    float4 Color;
};

/// Places one ribbon vertex.
///
/// - Parameters:
///   - VertexId: Which vertex of the ribbon.
///   - Vertices: The ribbon's vertices.
///   - Frame: The frame's shared values.
vertex RibbonOut RibbonVertexShader(uint VertexId [[vertex_id]], const device RibbonVertex *Vertices [[buffer(0)]],
                                    constant FrameUniforms &Frame [[buffer(2)]]) {
    RibbonOut Out;
    Out.Position = Frame.ViewProjection * float4(Vertices[VertexId].Position.xyz, 1);
    Out.Color = Vertices[VertexId].Color;
    return Out;
}

/// Draws a ribbon in its vertex color.
///
/// - Parameter In: The ribbon vertex shader's output.
fragment float4 RibbonFragmentShader(RibbonOut In [[stage_in]]) {
    return In.Color;
}

// MARK: - Full screen: backgrounds, bloom and the final image

/// What the full-screen vertex shader passes on.
struct ScreenOut {
    /// The clip-space position.
    float4 Position [[position]];
    /// Where on the screen, from 0 to 1.
    float2 UV;
};

/// Covers the whole screen with one triangle.
///
/// - Parameter VertexId: Which corner of the triangle.
vertex ScreenOut ScreenVertexShader(uint VertexId [[vertex_id]]) {
    float2 UV = float2((VertexId << 1) & 2, VertexId & 2);
    ScreenOut Out;
    Out.Position = float4(UV.x * 2 - 1, 1 - UV.y * 2, 1, 1);
    Out.UV = UV;
    return Out;
}

/// A repeatable pseudo-random number for a point.
///
/// - Parameter P: The point.
static float SkyHash(float2 P) {
    P = fract(P * float2(123.34, 456.21));
    P += dot(P, P + 45.32);
    return fract(P.x * P.y);
}

/// Smooth noise.
///
/// - Parameter P: The point.
static float Noise(float2 P) {
    float2 I = floor(P);
    float2 F = fract(P);
    F = F * F * (3.0 - 2.0 * F);
    /// A repeatable pseudo-random number for a point.
    return mix(mix(SkyHash(I), SkyHash(I + float2(1, 0)), F.x), mix(SkyHash(I + float2(0, 1)), SkyHash(I + float2(1, 1)), F.x), F.y);
}

/// Several layers of noise, for clouds.
///
/// - Parameter P: The point.
static float Fbm(float2 P) {
    float Sum = 0;
    float Amplitude = 0.5;
    for (int Octave = 0; Octave < 5; Octave++) {
        Sum += Amplitude * Noise(P);
        P = P * 2.03 + float2(17.1, 9.7);
        Amplitude *= 0.5;
    }
    return Sum;
}

/// Two repeatable pseudo-random numbers for a point.
///
/// - Parameter P: The point.
static float2 Hash2(float2 P) {
    float3 Q = fract(float3(P.xyx) * float3(0.1031, 0.1030, 0.0973));
    Q += dot(Q, Q.yzx + 33.33);
    return fract((Q.xx + Q.yz) * Q.zy);
}

/// A blue sky with slowly drifting, fluffy clouds.
///
/// - Parameters:
///   - UV: Where on the screen.
///   - Aspect: Width over height.
///   - Time: Seconds the scene has run.
static float3 CloudSky(float2 UV, float Aspect, float Time) {
    float3 Color = mix(float3(0.12, 0.40, 0.88), float3(0.60, 0.82, 0.98), pow(UV.y, 1.3));
    float2 P = float2(UV.x * Aspect, UV.y) * 2.6 + float2(Time * 0.1125, Time * 0.0075);
    /// Several layers of noise, for clouds.
    float Density = Fbm(P);
    /// Several layers of noise, for clouds.
    float Toward = Fbm(P + float2(-0.06, -0.09));
    float Cover = smoothstep(0.46, 0.74, Density);
    float Light = clamp(0.62 + (Density - Toward) * 5.0, 0.0, 1.0);
    float3 Cloud = mix(float3(0.66, 0.73, 0.86), float3(1.0), Light);
    return mix(Color, Cloud, Cover);
}

/// A dark blue night with three layers of stars that twinkle slowly.
///
/// - Parameters:
///   - UV: Where on the screen.
///   - Aspect: Width over height.
///   - Time: Seconds the scene has run.
static float3 NightSky(float2 UV, float Aspect, float Time) {
    float3 Color = mix(float3(0.005, 0.012, 0.05), float3(0.035, 0.05, 0.14), pow(UV.y, 2.0));
    for (int Layer = 0; Layer < 3; Layer++) {
        float Density = 14.0 + float(Layer) * 16.0;
        float2 Grid = float2(UV.x * Aspect, UV.y) * Density + float(Layer) * 31.7;
        float2 Cell = floor(Grid);
        float2 Local = fract(Grid) - 0.5;
        /// Two repeatable pseudo-random numbers for a point.
        float2 Random = Hash2(Cell);
        /// Two repeatable pseudo-random numbers for a point.
        float2 Other = Hash2(Cell + 71.3);
        if (Random.x > 0.55) {
            float2 Place = (Random - 0.5) * 0.6;
            float Size = mix(0.045, 0.018, float(Layer) / 2.0) * (0.6 + Other.x * 0.8);
            float Dot = pow(1.0 - smoothstep(0.0, Size, length(Local - Place)), 1.5);
            float Twinkle = 0.55 + 0.45 * sin(Time * (0.5 + Other.x) + Other.y * 6.2832);
            float3 Tint = mix(float3(0.75, 0.85, 1.0), float3(1.0, 0.92, 0.8), Other.y);
            Color += Tint * Dot * Twinkle * (0.5 + Random.y * 0.5);
        }
    }
    return Color;
}

/// Flying through space: stars drift out from the middle of the screen, growing and brightening as they come near.
///
/// - Parameters:
///   - UV: Where on the screen.
///   - Aspect: Width over height.
///   - Time: Seconds the scene has run.
static float3 StarFlight(float2 UV, float Aspect, float Time) {
    float3 Color = float3(0.004, 0.006, 0.02);
    float2 Centered = (UV - 0.5) * float2(Aspect, 1.0);
    const int Layers = 10;
    for (int Layer = 0; Layer < Layers; Layer++) {
        float Phase = float(Layer) / float(Layers) + Time * 0.045;
        float Depth = fract(Phase);
        float Round = floor(Phase);
        float Scale = mix(18.0, 1.2, Depth * Depth);
        float2 Grid = Centered * Scale + float2(float(Layer) * 13.7 + Round * 5.3, float(Layer) * 7.1 - Round * 2.9);
        float2 Cell = floor(Grid);
        float2 Local = fract(Grid) - 0.5;
        /// Two repeatable pseudo-random numbers for a point.
        float2 Random = Hash2(Cell + float(Layer) * 19.0 + Round * 3.0);
        if (Random.x > 0.78) {
            float2 Place = (Random - 0.5) * 0.7;
            float Size = mix(0.03, 0.06, Depth) * (0.7 + Random.y * 0.6);
            float Dot = pow(1.0 - smoothstep(0.0, Size, length(Local - Place)), 1.5);
            float Fade = smoothstep(0.0, 0.15, Depth) * (1.0 - smoothstep(0.85, 1.0, Depth));
            float3 Tint = mix(float3(0.7, 0.82, 1.0), float3(1.0, 0.9, 0.78), Random.y);
            Color += Tint * Dot * Fade * mix(0.5, 1.0, Depth);
        }
    }
    return Color;
}

/// Draws the chosen background.
///
/// - Parameters:
///   - In: The full-screen vertex shader's output.
///   - Frame: The frame's shared values.
fragment float4 BackgroundFragmentShader(ScreenOut In [[stage_in]], constant FrameUniforms &Frame [[buffer(2)]]) {
    int Kind = int(Frame.Params.y);
    float Aspect = Frame.Params.z;
    float Time = Frame.CameraPosition.w;
    float3 Color = Kind == 1 ? CloudSky(In.UV, Aspect, Time) : (Kind == 2 ? NightSky(In.UV, Aspect, Time) : StarFlight(In.UV, Aspect, Time));
    return float4(Color, 1);
}

/// A blurred half-size copy. `Threshold` keeps only what is brighter than the lit scene itself (for the first step).
///
/// - Parameters:
///   - In: The full-screen vertex shader's output.
///   - Source: The image to shrink.
///   - Threshold: The brightness above which light blooms.
fragment float4 BloomDownFragmentShader(ScreenOut In [[stage_in]], texture2d<float> Source [[texture(0)]],
                                        constant float &Threshold [[buffer(0)]]) {
    constexpr sampler Smooth(filter::linear, address::clamp_to_edge);
    float2 Texel = 1.0 / float2(Source.get_width(), Source.get_height());
    float3 Sum = 0;
    for (int X = -1; X <= 1; X += 2) {
        for (int Y = -1; Y <= 1; Y += 2) {
            float3 Color = Source.sample(Smooth, In.UV + float2(X, Y) * Texel).rgb;
            // A pinpoint highlight would otherwise spread a halo over its whole piece.
            Color = min(Color, 4.0);
            float Brightest = max(Color.r, max(Color.g, Color.b));
            Sum += Threshold > 0 ? Color * saturate((Brightest - Threshold) / max(Brightest, 0.001)) : Color;
        }
    }
    return float4(Sum / 4, 1);
}

/// A tent-filtered copy of the next smaller level, added to the one it is drawn into.
///
/// - Parameters:
///   - In: The full-screen vertex shader's output.
///   - Source: The blurred image to enlarge.
fragment float4 BloomUpFragmentShader(ScreenOut In [[stage_in]], texture2d<float> Source [[texture(0)]]) {
    constexpr sampler Smooth(filter::linear, address::clamp_to_edge);
    float2 Texel = 1.0 / float2(Source.get_width(), Source.get_height());
    float3 Sum = 0;
    for (int X = -1; X <= 1; X++) {
        for (int Y = -1; Y <= 1; Y++) {
            float Weight = (2 - abs(X)) * (2 - abs(Y)) / 16.0;
            Sum += Source.sample(Smooth, In.UV + float2(X, Y) * Texel).rgb * Weight;
        }
    }
    return float4(Sum, 1);
}

/// Adds the bloom and produces the final image.
///
/// - Parameters:
///   - In: The full-screen vertex shader's output.
///   - Scene: The drawn scene.
///   - Bloom: The blurred bright parts.
fragment float4 CompositeFragmentShader(ScreenOut In [[stage_in]], texture2d<float> Scene [[texture(0)]],
                                        texture2d<float> Bloom [[texture(1)]]) {
    constexpr sampler Smooth(filter::linear, address::clamp_to_edge);
    float3 Color = Scene.sample(Smooth, In.UV).rgb + Bloom.sample(Smooth, In.UV).rgb * 0.3;
    return float4(saturate(Color), 1);
}
