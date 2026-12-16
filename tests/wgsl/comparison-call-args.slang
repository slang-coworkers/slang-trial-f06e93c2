//TEST:SIMPLE(filecheck=WGSL): -target wgsl -entry main -stage compute

// WGSL's parser treats a `<` that follows an identifier as the start of a template
// list whenever a matching `>` appears later in the token stream ("template list
// discovery", https://www.w3.org/TR/WGSL/#template-lists-sec). An unparenthesized
// comparison in a comma-separated argument list can therefore be absorbed into a
// template list that reaches into a later argument: `f(a < b, c > d)` parses as
// `f(a<b, c> d)`, and the shader module is rejected by the WGSL front end.
//
// The emitter must parenthesize `<`/`>` comparisons that appear as arguments of a
// call or constructor, so they stay comparison operators instead of becoming
// template-list brackets. This covers the constructor form (`bool2(...)`, the
// lowered shape of every vector constructor with comparison arguments) and the
// ordinary call form (`pick(...)`, kept out of line with `[noinline]`).
//
// The comparison operands come from runtime buffer loads, so the comparisons
// reach emit as instructions instead of being constant-folded away.

RWStructuredBuffer<float> buf;

[noinline]
bool2 compare(float a, float b)
{
    //WGSL: vec2<bool>(({{.*}} < {{.*}}), ({{.*}} > {{.*}}))
    return bool2(a < b, a > b);
}

[noinline]
bool2 eitherWay(float2 x, float2 y, float2 z, float2 w)
{
    // A vector `||` has no WGSL operator, so it lowers to a `select` whose
    // arguments are comparisons: the `<` and the `>` land in the same
    // comma-separated argument list.
    //WGSL: select(({{.*}} < {{.*}}), vec2<bool>(true), ({{.*}} > {{.*}}))
    return (x > y) || (z < w);
}

[noinline]
float pick(bool x, bool y)
{
    return x ? 1.0 : 0.0;
}

[shader("compute")]
[numthreads(1, 1, 1)]
void main()
{
    float a = buf[0];
    float b = buf[1];
    //WGSL: pick_0(({{.*}} < {{.*}}), ({{.*}} > {{.*}}))
    buf[2] = pick(a < b, a > b);
    // A three-argument constructor with mixed comparisons takes the same shape;
    // `<=` opens nothing (the candidate its `<` pushes is popped by the `=`),
    // so only the `<`/`>` comparisons need the parentheses.
    //WGSL: vec3<bool>({{.*}} >= {{.*}}, ({{.*}} < {{.*}}), ({{.*}} > {{.*}}))
    bool3 c = bool3(b >= a, b < a, b > a);
    float2 x = float2(a, b);
    float2 y = float2(b, a);
    float2 z = float2(a, a);
    float2 w = float2(b, b);
    buf[3] = all(compare(a, b)) || any(c) ? 1.0 : 0.0;
    buf[4] = all(eitherWay(x, y, z, w)) ? 1.0 : 0.0;
}
