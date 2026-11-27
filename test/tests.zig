const std = @import("std");
const testing = std.testing;
const pi = std.math.pi;

const float_tolerance = std.math.floatEps(f32);
/// tolerance for f64 results of a few chained operations
const tol64 = 1e-12;
/// tolerance for f32 results of a few chained operations
const tol32 = 1e-5;

const zlg = @import("zlg");

// ---------------------------------------------------------------------------
// helpers
// ---------------------------------------------------------------------------

fn expectVecApprox(expected: anytype, actual: @TypeOf(expected), tol: f64) !void {
    const T = @TypeOf(expected.data[0]);
    for (expected.data, actual.data) |e, a| {
        try testing.expectApproxEqAbs(e, a, @as(T, @floatCast(tol)));
    }
}

fn expectMatApprox(expected: anytype, actual: @TypeOf(expected), tol: f64) !void {
    const T = @TypeOf(expected.data[0][0]);
    for (expected.data, actual.data) |er, ar| {
        for (er, ar) |e, a| {
            try testing.expectApproxEqAbs(e, a, @as(T, @floatCast(tol)));
        }
    }
}

fn expectQuatApprox(expected: anytype, actual: @TypeOf(expected), tol: f64) !void {
    const T = @TypeOf(expected.w);
    const t: T = @floatCast(tol);
    try testing.expectApproxEqAbs(expected.w, actual.w, t);
    try testing.expectApproxEqAbs(expected.x, actual.x, t);
    try testing.expectApproxEqAbs(expected.y, actual.y, t);
    try testing.expectApproxEqAbs(expected.z, actual.z, t);
}

/// `q` and `-q` encode the same rotation.
fn expectSameRotation(expected: anytype, actual: @TypeOf(expected), tol: f64) !void {
    const a = if (expected.dot(actual) < 0) actual.neg() else actual;
    try expectQuatApprox(expected, a, tol);
}

fn upper3x3(m: zlg.Mat4) zlg.Mat3 {
    var out: zlg.Mat3 = undefined;
    for (0..3) |i| {
        for (0..3) |j| out.data[j][i] = m.data[j][i];
    }
    return out;
}

/// Transform a 3D point by a 4x4 matrix, performing the perspective divide.
fn transformPoint(m: zlg.Mat4, p: zlg.Vec3) zlg.Vec3 {
    const h = m.mulVec(.{ .data = .{ p.data[0], p.data[1], p.data[2], 1 } });
    return .{ .data = .{ h.data[0] / h.data[3], h.data[1] / h.data[3], h.data[2] / h.data[3] } };
}

const x_axis = zlg.Vec3{ .data = .{ 1, 0, 0 } };
const y_axis = zlg.Vec3{ .data = .{ 0, 1, 0 } };
const z_axis = zlg.Vec3{ .data = .{ 0, 0, 1 } };

// ---------------------------------------------------------------------------
// zm (root): ease, sigmoid, aliases
// ---------------------------------------------------------------------------

test "ease endpoints are exact for every ease type" {
    inline for (@typeInfo(zlg.EaseType).@"enum".field_values) |f| {
        const e: zlg.EaseType = @fromBackingInt(@intCast(f));
        try testing.expectApproxEqAbs(@as(f32, 10), zlg.ease(@as(f32, 10), @as(f32, 20), 0, e), float_tolerance);
        try testing.expectApproxEqAbs(@as(f32, 20), zlg.ease(@as(f32, 10), @as(f32, 20), 1, e), 1e-5);
    }
}

test "ease midpoints" {
    const a: f32 = 0;
    const b: f32 = 100;
    try testing.expectApproxEqAbs(@as(f32, 25), zlg.ease(a, b, 0.25, .linear), tol32);
    try testing.expectApproxEqAbs(@as(f32, 6.25), zlg.ease(a, b, 0.25, .ease_in), tol32);
    try testing.expectApproxEqAbs(@as(f32, 43.75), zlg.ease(a, b, 0.25, .ease_out), tol32);
    try testing.expectApproxEqAbs(@as(f32, 50), zlg.ease(a, b, 0.5, .ease_in_out), tol32);
    // ease_in_out is symmetric around t = 0.5
    const lo = zlg.ease(a, b, 0.25, .ease_in_out);
    const hi = zlg.ease(a, b, 0.75, .ease_in_out);
    try testing.expectApproxEqAbs(@as(f32, 100), lo + hi, 1e-4);
    try testing.expect(lo < 25); // slower than linear at the start
}

test "sigmoid" {
    try testing.expectApproxEqAbs(@as(f64, 0.5), zlg.sigmoid(@as(f64, 0)), tol64);
    try testing.expectApproxEqAbs(@as(f64, 1.0 / (1.0 + @exp(-2.0))), zlg.sigmoid(@as(f64, 2)), tol64);
    // sigmoid(-x) = 1 - sigmoid(x)
    try testing.expectApproxEqAbs(1 - zlg.sigmoid(@as(f32, 3)), zlg.sigmoid(@as(f32, -3)), tol32);
    // works on SIMD vectors too
    const v: @Vector(2, f32) = .{ 0, 0 };
    const s = zlg.sigmoid(v);
    try testing.expectApproxEqAbs(@as(f32, 0.5), s[0], tol32);
}

test "type aliases resolve to the expected generic instantiations" {
    try testing.expect(zlg.Vec2f == zlg.Vec(2, f32));
    try testing.expect(zlg.Vec3f == zlg.Vec(3, f32));
    try testing.expect(zlg.Vec4f == zlg.Vec(4, f32));
    try testing.expect(zlg.Vec2 == zlg.Vec(2, f64));
    try testing.expect(zlg.Vec3 == zlg.Vec(3, f64));
    try testing.expect(zlg.Vec4 == zlg.Vec(4, f64));
    try testing.expect(zlg.Mat2f == zlg.Mat(2, 2, f32));
    try testing.expect(zlg.Mat2 == zlg.Mat(2, 2, f64));
    try testing.expect(zlg.Mat3f == zlg.Mat(3, 3, f32));
    try testing.expect(zlg.Mat3 == zlg.Mat(3, 3, f64));
    try testing.expect(zlg.Mat4f == zlg.Mat(4, 4, f32));
    try testing.expect(zlg.Mat4 == zlg.Mat(4, 4, f64));
    try testing.expect(zlg.Quaternionf == zlg.Quaternion(f32));
    try testing.expect(zlg.Quaterniond == zlg.Quaternion(f64));
    try testing.expect(zlg.Rayf == zlg.Ray(f32));
    try testing.expect(zlg.Rayd == zlg.Ray(f64));
    try testing.expect(zlg.AABBf == zlg.AABB(3, f32));
    try testing.expect(zlg.AABBd == zlg.AABB(3, f64));
    try testing.expect(zlg.vec.Vec == zlg.Vec);
    try testing.expect(zlg.matrix.Mat == zlg.Mat);
}

test "types have no hidden padding or overhead" {
    try testing.expectEqual(3 * @sizeOf(f32), @sizeOf(zlg.Vec3f));
    try testing.expectEqual(16 * @sizeOf(f64), @sizeOf(zlg.Mat4));
    try testing.expectEqual(4 * @sizeOf(f32), @sizeOf(zlg.Quaternionf));
    try testing.expectEqual(6 * @sizeOf(f64), @sizeOf(zlg.AABBd));
    try testing.expectEqual(6 * @sizeOf(f32), @sizeOf(zlg.Rayf));
}

// ---------------------------------------------------------------------------
// vec
// ---------------------------------------------------------------------------

test "Vec.zero and Vec.splat" {
    try expectVecApprox(zlg.Vec4{ .data = .{ 0, 0, 0, 0 } }, zlg.Vec4.zero(), 0);
    try expectVecApprox(zlg.Vec3f{ .data = .{ 7, 7, 7 } }, zlg.Vec3f.splat(7), 0);
    // arbitrary dimensions are supported
    const v1 = zlg.Vec(1, f64).splat(2);
    try testing.expectEqual(@as(f64, 2), v1.len());
    const v8 = zlg.Vec(8, f32).splat(1);
    try testing.expectApproxEqAbs(@as(f32, 8), v8.lenSq(), tol32);
    const h = zlg.Vec(3, f16).splat(1);
    try testing.expectEqual(@as(f16, 3), h.dot(h));
}

test "Vec add/sub/scale and their assign variants" {
    const a = zlg.Vec3{ .data = .{ 1, 2, 3 } };
    const b = zlg.Vec3{ .data = .{ 4, -5, 6 } };

    try expectVecApprox(zlg.Vec3{ .data = .{ 5, -3, 9 } }, a.add(b), tol64);
    try expectVecApprox(zlg.Vec3{ .data = .{ -3, 7, -3 } }, a.sub(b), tol64);
    try expectVecApprox(zlg.Vec3{ .data = .{ 2.5, 5, 7.5 } }, a.scale(2.5), tol64);

    var c = a;
    c.addAssign(b);
    try expectVecApprox(a.add(b), c, 0);
    c = a;
    c.subAssign(b);
    try expectVecApprox(a.sub(b), c, 0);
    c = a;
    c.scaleAssign(-2);
    try expectVecApprox(a.scale(-2), c, 0);
    c = a;
    c.mulAssign(b);
    try expectVecApprox(a.mul(b), c, 0);
}

test "Vec dot, lenSq, len" {
    const v = zlg.Vec4f{ .data = .{ 1, 2, 2, 4 } };
    try testing.expectApproxEqAbs(@as(f32, 25), v.lenSq(), tol32);
    try testing.expectApproxEqAbs(@as(f32, 5), v.len(), tol32);
    try testing.expectApproxEqAbs(v.lenSq(), v.dot(v), tol32);
    const w = zlg.Vec4f{ .data = .{ -1, 0, 0.5, 2 } };
    try testing.expectApproxEqAbs(@as(f32, 8), v.dot(w), tol32);
}

test "Vec.normalize f32" {
    const v = zlg.Vec2f{ .data = .{ 0, -3 } };
    try expectVecApprox(zlg.Vec2f{ .data = .{ 0, -1 } }, v.normalize(), tol32);
}

test "Vec.angle is clamped against rounding" {
    // nearly-parallel vectors where dot/|a||b| can round to slightly above 1
    const a = zlg.Vec3{ .data = .{ 0.1, 0.2, 0.3 } };
    const b = a.scale(3);
    const ang = a.angle(b);
    try testing.expect(!std.math.isNan(ang));
    try testing.expectApproxEqAbs(@as(f64, 0), ang, 1e-6);
    // opposite vectors
    try testing.expectApproxEqAbs(@as(f64, pi), a.angle(a.scale(-1)), 1e-6);
    // 45 degrees
    const c = zlg.Vec2{ .data = .{ 1, 1 } };
    try testing.expectApproxEqAbs(@as(f64, pi / 4.0), c.angle(.{ .data = .{ 1, 0 } }), tol64);
}

test "Vec.lerpAssign matches lerp" {
    const a = zlg.Vec3f{ .data = .{ 0, 10, -4 } };
    const b = zlg.Vec3f{ .data = .{ 10, 0, 4 } };
    var c = a;
    c.lerpAssign(b, 0.25);
    try expectVecApprox(a.lerp(b, 0.25), c, 0);
    try expectVecApprox(zlg.Vec3f{ .data = .{ 2.5, 7.5, -2 } }, c, tol32);
    // t = 0 and t = 1 hit the endpoints
    try expectVecApprox(a, a.lerp(b, 0), tol32);
    try expectVecApprox(b, a.lerp(b, 1), tol32);
}

test "Vec.reflect in 3D preserves length" {
    const v = zlg.Vec3{ .data = .{ 1, -2, 3 } };
    const n = zlg.Vec3{ .data = .{ 0, 1, 0 } };
    const r = v.reflect(n);
    try expectVecApprox(zlg.Vec3{ .data = .{ 1, 2, 3 } }, r, tol64);
    try testing.expectApproxEqAbs(v.len(), r.len(), tol64);
}

test "Vec cross product is anticommutative and gives the right magnitude" {
    const a = zlg.Vec3f{ .data = .{ 2, 0, 0 } };
    const b = zlg.Vec3f{ .data = .{ 1, 3, 0 } };
    const ab = a.cross(b);
    const ba = b.cross(a);
    try expectVecApprox(ab.scale(-1), ba, tol32);
    try expectVecApprox(zlg.Vec3f{ .data = .{ 0, 0, 6 } }, ab, tol32);
    // |a x b| = |a||b|sin(theta)
    try testing.expectApproxEqAbs(a.len() * b.len() * @sin(a.angle(b)), ab.len(), 1e-4);
    // z x x = y
    try expectVecApprox(y_axis, z_axis.cross(x_axis), tol64);
}

// ---------------------------------------------------------------------------
// matrix: construction and elementwise ops
// ---------------------------------------------------------------------------

test "Mat rows/cols" {
    try testing.expectEqual(2, zlg.Mat(2, 5, f32).rows());
    try testing.expectEqual(5, zlg.Mat(2, 5, f32).cols());
    try testing.expectEqual(4, zlg.Mat4.rows());
}

test "Mat storage is column-major" {
    const m = zlg.Mat(2, 3, f64).fromRows(.{ .{ 1, 2, 3 }, .{ 4, 5, 6 } });
    // data[col][row]
    try testing.expectEqual([3][2]f64{ .{ 1, 4 }, .{ 2, 5 }, .{ 3, 6 } }, m.data);
    try testing.expectEqual(m, zlg.Mat(2, 3, f64).fromCols(.{ .{ 1, 4 }, .{ 2, 5 }, .{ 3, 6 } }));
    try testing.expectEqual(@as(f64, 2), m.at(0, 1));
    try testing.expectEqual(@as(f64, 4), m.at(1, 0));

    var n = m;
    n.set(1, 2, 60);
    try testing.expectEqual(@as(f64, 60), n.at(1, 2));
    try testing.expectEqual(@as(f64, 60), n.data[2][1]);

    // translation is the contiguous last column, ready for GPU upload
    const t = zlg.Mat4f.translation(1, 2, 3);
    try testing.expectEqual([4]f32{ 1, 2, 3, 1 }, t.data[3]);
}

test "Mat zero/diagonal/identity" {
    const z = zlg.Mat(2, 3, f64).zero();
    for (z.data) |row| for (row) |v| try testing.expectEqual(@as(f64, 0), v);

    const d = zlg.Mat3f.diagonal(3);
    for (0..3) |i| {
        for (0..3) |j| {
            try testing.expectEqual(@as(f32, if (i == j) 3 else 0), d.data[j][i]);
        }
    }
    try expectMatApprox(zlg.Mat4.diagonal(1), zlg.Mat4.identity(), 0);
}

test "Mat add/sub/scale and their assign variants" {
    const a = zlg.Mat2.fromRows(.{ .{ 1, 2 }, .{ 3, 4 } });
    const b = zlg.Mat2.fromRows(.{ .{ 10, 20 }, .{ 30, 40 } });

    try expectMatApprox(zlg.Mat2.fromRows(.{ .{ 11, 22 }, .{ 33, 44 } }), a.add(b), 0);
    try expectMatApprox(zlg.Mat2.fromRows(.{ .{ 9, 18 }, .{ 27, 36 } }), b.sub(a), 0);
    try expectMatApprox(zlg.Mat2.fromRows(.{ .{ -2, -4 }, .{ -6, -8 } }), a.scale(-2), 0);

    var c = a;
    c.addAssign(b);
    try expectMatApprox(a.add(b), c, 0);
    c = a;
    c.subAssign(b);
    try expectMatApprox(a.sub(b), c, 0);
    c = a;
    c.scaleAssign(0.5);
    try expectMatApprox(a.scale(0.5), c, 0);
}

test "Mat.transpose of a non-square matrix" {
    const a = zlg.Mat(2, 3, f32).fromRows(.{ .{ 1, 2, 3 }, .{ 4, 5, 6 } });
    const t = a.transpose();
    try testing.expect(@TypeOf(t) == zlg.Mat(3, 2, f32));
    try expectMatApprox(zlg.Mat(3, 2, f32).fromRows(.{ .{ 1, 4 }, .{ 2, 5 }, .{ 3, 6 } }), t, 0);
    // transpose is an involution
    try expectMatApprox(a, t.transpose(), 0);
}

test "Mat.mul of non-square matrices" {
    const a = zlg.Mat(2, 3, f64).fromRows(.{ .{ 1, 2, 3 }, .{ 4, 5, 6 } });
    const b = zlg.Mat(3, 2, f64).fromRows(.{ .{ 7, 8 }, .{ 9, 10 }, .{ 11, 12 } });
    const ab = a.mul(b);
    try testing.expect(@TypeOf(ab) == zlg.Mat2);
    try expectMatApprox(zlg.Mat2.fromRows(.{ .{ 58, 64 }, .{ 139, 154 } }), ab, tol64);
    const ba = b.mul(a);
    try testing.expect(@TypeOf(ba) == zlg.Mat3);
    try expectMatApprox(zlg.Mat3.fromRows(.{ .{ 39, 54, 69 }, .{ 49, 68, 87 }, .{ 59, 82, 105 } }), ba, tol64);
    // identity is neutral
    try expectMatApprox(a, zlg.Mat2.identity().mul(a), 0);
    try expectMatApprox(a, a.mul(zlg.Mat3.identity()), 0);
    // (AB)^T = B^T A^T
    try expectMatApprox(ab.transpose(), b.transpose().mul(a.transpose()), tol64);
}

test "Mat.mulVec" {
    const m = zlg.Mat(2, 3, f32).fromRows(.{ .{ 1, 0, 2 }, .{ -1, 3, 1 } });
    const v = zlg.Vec3f{ .data = .{ 3, 2, 1 } };
    const r = m.mulVec(v);
    try testing.expect(@TypeOf(r) == zlg.Vec2f);
    try expectVecApprox(zlg.Vec2f{ .data = .{ 5, 4 } }, r, tol32);
}

test "Mat.trace" {
    const m = zlg.Mat3.fromRows(.{ .{ 1, 9, 9 }, .{ 9, 2, 9 }, .{ 9, 9, 3 } });
    try testing.expectEqual(@as(f64, 6), m.trace());
    try testing.expectEqual(@as(f32, 4), zlg.Mat4f.identity().trace());
}

// ---------------------------------------------------------------------------
// matrix: determinant, minor, inverse
// ---------------------------------------------------------------------------

test "Mat.determinant for sizes 1 through 5" {
    try testing.expectEqual(@as(f64, -3), (zlg.Mat(1, 1, f64).fromRows(.{.{-3}})).determinant());
    try testing.expectApproxEqAbs(@as(f64, 10), (zlg.Mat2.fromRows(.{ .{ 4, 7 }, .{ 2, 6 } })).determinant(), tol64);
    try testing.expectApproxEqAbs(@as(f64, -306), (zlg.Mat3.fromRows(.{ .{ 6, 1, 1 }, .{ 4, -2, 5 }, .{ 2, 8, 7 } })).determinant(), tol64);
    const m4 = zlg.Mat4.fromRows(.{ .{ 2, 0, 1, 3 }, .{ 1, 3, 0, 2 }, .{ 0, 1, 4, 1 }, .{ 1, 2, 1, 5 } });
    try testing.expectApproxEqAbs(@as(f64, 75), m4.determinant(), 1e-9);
    // det of a triangular matrix is the product of its diagonal
    const m5 = zlg.Mat(5, 5, f64).fromRows(.{
        .{ 2, 1, 7, 3, 1 },
        .{ 0, 3, 2, 1, 4 },
        .{ 0, 0, -1, 5, 2 },
        .{ 0, 0, 0, 4, 6 },
        .{ 0, 0, 0, 0, 0.5 },
    });
    try testing.expectApproxEqAbs(@as(f64, -12), m5.determinant(), 1e-9);
    // det(AB) = det(A) det(B)
    const a = zlg.Mat3.fromRows(.{ .{ 1, 2, 0 }, .{ 0, 1, 3 }, .{ 4, 0, 1 } });
    const b = zlg.Mat3.fromRows(.{ .{ 2, 0, 1 }, .{ 1, 1, 0 }, .{ 0, 3, 1 } });
    try testing.expectApproxEqAbs(a.determinant() * b.determinant(), a.mul(b).determinant(), 1e-9);
}

test "Mat.minor removes the given row and column" {
    const m = zlg.Mat3.fromRows(.{ .{ 1, 2, 3 }, .{ 4, 5, 6 }, .{ 7, 8, 9 } });
    try expectMatApprox(zlg.Mat2.fromRows(.{ .{ 5, 6 }, .{ 8, 9 } }), m.minor(0, 0), 0);
    try expectMatApprox(zlg.Mat2.fromRows(.{ .{ 1, 3 }, .{ 7, 9 } }), m.minor(1, 1), 0);
    try expectMatApprox(zlg.Mat2.fromRows(.{ .{ 1, 2 }, .{ 4, 5 } }), m.minor(2, 2), 0);
    try expectMatApprox(zlg.Mat2.fromRows(.{ .{ 2, 3 }, .{ 5, 6 } }), m.minor(2, 0), 0);
}

test "Mat.inverse 2x2, 3x3, 4x4" {
    const m2 = zlg.Mat2.fromRows(.{ .{ 4, 7 }, .{ 2, 6 } });
    try expectMatApprox(zlg.Mat2.fromRows(.{ .{ 0.6, -0.7 }, .{ -0.2, 0.4 } }), try m2.inverse(), tol64);

    const m3 = zlg.Mat3.fromRows(.{ .{ 6, 1, 1 }, .{ 4, -2, 5 }, .{ 2, 8, 7 } });
    try expectMatApprox(zlg.Mat3.identity(), m3.mul(try m3.inverse()), 1e-12);

    const m4 = zlg.Mat4f.fromRows(.{ .{ 2, 0, 1, 3 }, .{ 1, 3, 0, 2 }, .{ 0, 1, 4, 1 }, .{ 1, 2, 1, 5 } });
    const inv4 = try m4.inverse();
    try expectMatApprox(zlg.Mat4f.identity(), m4.mul(inv4), tol32);
    try expectMatApprox(zlg.Mat4f.identity(), inv4.mul(m4), tol32);
}

test "Mat.inverse of a singular matrix returns error.singular" {
    const s = zlg.Mat3.fromRows(.{ .{ 1, 2, 3 }, .{ 2, 4, 6 }, .{ 7, 8, 9 } });
    try testing.expectError(error.singular, s.inverse());
    try testing.expectError(error.singular, zlg.Mat4f.zero().inverse());
}

test "Mat.fastInverse matches the generic inverse" {
    const m = zlg.Mat4.fromRows(.{ .{ 2, 0, 1, 3 }, .{ 1, 3, 0, 2 }, .{ 0, 1, 4, 1 }, .{ 1, 2, 1, 5 } });
    try expectMatApprox(try m.inverse(), m.fastInverse(), 1e-12);

    // typical affine model matrix
    const model = zlg.Mat4f.translation(1, -2, 3)
        .mul(zlg.Mat4f.rotation(zlg.Vec3f{ .data = .{ 0, 1, 0 } }, 0.7))
        .mul(zlg.Mat4f.scaling(2, 2, 0.5));
    try expectMatApprox(zlg.Mat4f.identity(), model.mul(model.fastInverse()), tol32);
}

// ---------------------------------------------------------------------------
// matrix: 3D transforms
// ---------------------------------------------------------------------------

test "Mat translation and translationVec3" {
    const t = zlg.Mat4.translation(1, 2, 3);
    try expectMatApprox(t, zlg.Mat4.translationVec3(.{ .data = .{ 1, 2, 3 } }), 0);
    const p = t.mulVec(.{ .data = .{ 10, 20, 30, 1 } });
    try expectVecApprox(zlg.Vec4{ .data = .{ 11, 22, 33, 1 } }, p, 0);
    // directions (w = 0) are not translated
    const d = t.mulVec(.{ .data = .{ 1, 0, 0, 0 } });
    try expectVecApprox(zlg.Vec4{ .data = .{ 1, 0, 0, 0 } }, d, 0);
}

test "Mat scaling and scalingVec3" {
    const s = zlg.Mat4f.scaling(2, 3, 4);
    try expectMatApprox(s, zlg.Mat4f.scalingVec3(.{ .data = .{ 2, 3, 4 } }), 0);
    const p = s.mulVec(.{ .data = .{ 1, 1, 1, 1 } });
    try expectVecApprox(zlg.Vec4f{ .data = .{ 2, 3, 4, 1 } }, p, 0);
    try testing.expectApproxEqAbs(@as(f32, 24), s.determinant(), tol32);
}

test "rotation rotates counter-clockwise about each axis (right-hand rule)" {
    const rx = zlg.Mat4.rotation(x_axis, pi / 2.0);
    const ry = zlg.Mat4.rotation(y_axis, pi / 2.0);
    const rz = zlg.Mat4.rotation(z_axis, pi / 2.0);
    try expectVecApprox(z_axis, transformPoint(rx, y_axis), tol64); // y -> z
    try expectVecApprox(x_axis, transformPoint(ry, z_axis), tol64); // z -> x
    try expectVecApprox(y_axis, transformPoint(rz, x_axis), tol64); // x -> y
    // rotation matrices are orthonormal with det 1
    const axis = (zlg.Vec3{ .data = .{ 1, 2, 3 } }).normalize();
    const r = zlg.Mat4.rotation(axis, 1.234);
    try expectMatApprox(zlg.Mat4.identity(), r.mul(r.transpose()), 1e-12);
    try testing.expectApproxEqAbs(@as(f64, 1), r.determinant(), 1e-12);
    // the axis is invariant
    try expectVecApprox(axis, transformPoint(r, axis), 1e-12);
}

test "lookAtRH maps eye to origin and target onto -Z" {
    const eye = zlg.Vec3{ .data = .{ 0, 0, 5 } };
    const target = zlg.Vec3{ .data = .{ 0, 0, 0 } };
    const v = zlg.Mat4.lookAtRH(eye, target, y_axis);
    try expectMatApprox(zlg.Mat4.translation(0, 0, -5), v, tol64);

    // general case
    const eye2 = zlg.Vec3{ .data = .{ 3, 4, -2 } };
    const target2 = zlg.Vec3{ .data = .{ -1, 0.5, 7 } };
    const v2 = zlg.Mat4.lookAtRH(eye2, target2, y_axis);
    try expectVecApprox(zlg.Vec3.zero(), transformPoint(v2, eye2), 1e-12);
    const t = transformPoint(v2, target2);
    try testing.expectApproxEqAbs(@as(f64, 0), t.data[0], 1e-12);
    try testing.expectApproxEqAbs(@as(f64, 0), t.data[1], 1e-12);
    try testing.expectApproxEqAbs(-eye2.distance(target2), t.data[2], 1e-12);
    // upper 3x3 is a rotation
    const r = upper3x3(v2);
    try expectMatApprox(zlg.Mat3.identity(), r.mul(r.transpose()), 1e-12);
}

test "lookAtLH maps eye to origin and target onto +Z" {
    const eye = zlg.Vec3{ .data = .{ 0, 0, -5 } };
    const target = zlg.Vec3{ .data = .{ 0, 0, 0 } };
    const v = zlg.Mat4.lookAtLH(eye, target, y_axis);
    try expectMatApprox(zlg.Mat4.translation(0, 0, 5), v, tol64);

    const eye2 = zlg.Vec3f{ .data = .{ 3, 4, -2 } };
    const target2 = zlg.Vec3f{ .data = .{ -1, 0.5, 7 } };
    const v2 = zlg.Mat4f.lookAtLH(eye2, target2, .{ .data = .{ 0, 1, 0 } });
    const t = v2.mulVec(.{ .data = .{ target2.data[0], target2.data[1], target2.data[2], 1 } });
    try testing.expectApproxEqAbs(@as(f32, 0), t.data[0], tol32);
    try testing.expectApproxEqAbs(@as(f32, 0), t.data[1], tol32);
    try testing.expectApproxEqAbs(eye2.distance(target2), t.data[2], tol32);
}

test "Mat4.fromQuaternion matches rotation" {
    const axis = (zlg.Vec3{ .data = .{ 0.3, -1, 0.2 } }).normalize();
    const q = zlg.Quaterniond.fromAxisAngle(axis, 2.1);
    try expectMatApprox(zlg.Mat4.rotation(axis, 2.1), zlg.Mat4.fromQuaternion(q), 1e-12);
    try expectMatApprox(zlg.Mat4.identity(), zlg.Mat4.fromQuaternion(zlg.Quaterniond.identity()), 0);
}

// ---------------------------------------------------------------------------
// quaternion
// ---------------------------------------------------------------------------

test "Quaternion identity, init, fromVec3" {
    const id = zlg.Quaternionf.identity();
    try expectQuatApprox(zlg.Quaternionf.init(1, 0, 0, 0), id, 0);
    const q = zlg.Quaterniond.fromVec3(4, .{ .data = .{ 1, 2, 3 } });
    try expectQuatApprox(zlg.Quaterniond.init(4, 1, 2, 3), q, 0);
}

test "fromMat3 round-trips through every branch" {
    // trace > 0, and the three 180-degree cases where each diagonal element dominates
    const cases = [_]struct { axis: zlg.Vec3, angle: f64 }{
        .{ .axis = (zlg.Vec3{ .data = .{ 1, 2, 3 } }).normalize(), .angle = 0.5 },
        .{ .axis = x_axis, .angle = pi },
        .{ .axis = y_axis, .angle = pi },
        .{ .axis = z_axis, .angle = pi },
        .{ .axis = (zlg.Vec3{ .data = .{ 1, 0.1, 0.1 } }).normalize(), .angle = 3.0 },
        .{ .axis = (zlg.Vec3{ .data = .{ 0.1, 1, 0.1 } }).normalize(), .angle = 3.0 },
        .{ .axis = (zlg.Vec3{ .data = .{ 0.1, 0.1, 1 } }).normalize(), .angle = 3.0 },
    };
    for (cases) |cs| {
        const expected = zlg.Quaterniond.fromAxisAngle(cs.axis, cs.angle);
        const m4 = zlg.Mat4.rotation(cs.axis, cs.angle);
        try expectSameRotation(expected, zlg.Quaterniond.fromMat3(upper3x3(m4)), 1e-12);
        try expectSameRotation(expected, zlg.Quaterniond.fromMat4(m4), 1e-12);
    }
}

test "fromMat4 ignores translation" {
    const q = zlg.Quaterniond.fromAxisAngle(y_axis, 1.0);
    const m = zlg.Mat4.translation(5, 6, 7).mul(zlg.Mat4.fromQuaternion(q));
    try expectSameRotation(q, zlg.Quaterniond.fromMat4(m), 1e-12);
}

test "Quaternion arithmetic and its assign variants" {
    const a = zlg.Quaternionf.init(1, 2, 3, 4);
    const b = zlg.Quaternionf.init(-1, 0.5, 2, -3);
    try expectQuatApprox(zlg.Quaternionf.init(0, 2.5, 5, 1), a.add(b), 0);
    try expectQuatApprox(zlg.Quaternionf.init(2, 1.5, 1, 7), a.sub(b), 0);
    try expectQuatApprox(zlg.Quaternionf.init(2, 4, 6, 8), a.scale(2), 0);
    try expectQuatApprox(zlg.Quaternionf.init(-1, -2, -3, -4), a.neg(), 0);
    try testing.expectApproxEqAbs(@as(f32, -1 + 1 + 6 - 12), a.dot(b), 0);

    var c = a;
    c.scaleAssign(3);
    try expectQuatApprox(a.scale(3), c, 0);
    c = a;
    c.addAssign(b);
    try expectQuatApprox(a.add(b), c, 0);
    c = a;
    c.subAssign(b);
    try expectQuatApprox(a.sub(b), c, 0);
    c = a;
    c.mulAssign(b);
    try expectQuatApprox(a.mul(b), c, 0);
    c = a;
    c.lerpAssign(b, 0.25);
    try expectQuatApprox(a.lerp(b, 0.25), c, 0);
}

test "Quaternion len, lenSq, isNormalized" {
    const q = zlg.Quaterniond.init(0, 3, 0, 4);
    try testing.expectApproxEqAbs(@as(f64, 25), q.lenSq(), 0);
    try testing.expectApproxEqAbs(@as(f64, 5), q.len(), tol64);
    try testing.expect(!q.isNormalized());
    try testing.expect(zlg.Quaterniond.identity().isNormalized());
    try testing.expect(zlg.Quaternionf.fromAxisAngle(.{ .data = .{ 0, 1, 0 } }, 1.3).isNormalized());
}

test "Quaternion.normalize returns a copy" {
    const q = zlg.Quaterniond.init(0, 3, 0, 4);
    const n = q.normalize();
    try expectQuatApprox(zlg.Quaterniond.init(0, 0.6, 0, 0.8), n, tol64);
    try expectQuatApprox(zlg.Quaterniond.init(0, 3, 0, 4), q, 0); // unchanged
    try testing.expect(n.isNormalized());
}

test "Quaternion.conjugate and inverse" {
    const q = zlg.Quaterniond.init(1, 2, 3, 4);
    try expectQuatApprox(zlg.Quaterniond.init(1, -2, -3, -4), q.conjugate(), 0);
    try expectQuatApprox(zlg.Quaterniond.identity(), q.mul(q.inverse()), tol64);
    try expectQuatApprox(zlg.Quaterniond.identity(), q.inverse().mul(q), tol64);
    // unit quaternion: inverse == conjugate
    const u = zlg.Quaterniond.fromAxisAngle(x_axis, 0.4);
    try expectQuatApprox(u.conjugate(), u.inverse(), tol64);
}

test "Quaternion.mul composes rotations like matrices" {
    const a = zlg.Quaterniond.fromAxisAngle(x_axis, 0.3);
    const b = zlg.Quaterniond.fromAxisAngle(z_axis, 1.2);
    const m = zlg.Mat4.fromQuaternion(a).mul(zlg.Mat4.fromQuaternion(b));
    try expectMatApprox(m, zlg.Mat4.fromQuaternion(a.mul(b)), 1e-12);
    // Hamilton product basis: i*j = k
    const i = zlg.Quaternionf.init(0, 1, 0, 0);
    const j = zlg.Quaternionf.init(0, 0, 1, 0);
    try expectQuatApprox(zlg.Quaternionf.init(0, 0, 0, 1), i.mul(j), 0);
    try expectQuatApprox(zlg.Quaternionf.init(0, 0, 0, -1), j.mul(i), 0);
    try expectQuatApprox(zlg.Quaternionf.init(-1, 0, 0, 0), i.mul(i), 0);
}

test "Quaternion.lerp" {
    const a = zlg.Quaternionf.init(1, 0, 0, 0);
    const b = zlg.Quaternionf.init(0, 1, 0, 0);
    try expectQuatApprox(zlg.Quaternionf.init(0.5, 0.5, 0, 0), a.lerp(b, 0.5), tol32);
    try expectQuatApprox(a, a.lerp(b, 0), tol32);
    try expectQuatApprox(b, a.lerp(b, 1), tol32);
}

test "Quaternion.slerp follows the great arc" {
    const a = zlg.Quaterniond.identity();
    const b = zlg.Quaterniond.fromAxisAngle(z_axis, pi / 2.0);
    try expectQuatApprox(a, a.slerp(b, 0), 1e-12);
    try expectQuatApprox(b, a.slerp(b, 1), 1e-12);
    const mid = a.slerp(b, 0.5);
    try expectQuatApprox(zlg.Quaterniond.fromAxisAngle(z_axis, pi / 4.0), mid, 1e-12);
    try testing.expectApproxEqAbs(@as(f64, 1), mid.dot(mid), 1e-12);
}

test "Quaternion.slerp takes the shortest path when dot < 0" {
    const a = zlg.Quaterniond.identity();
    const b = zlg.Quaterniond.fromAxisAngle(z_axis, pi / 2.0).neg(); // same rotation, opposite hemisphere
    const mid = a.slerp(b, 0.5);
    try expectSameRotation(zlg.Quaterniond.fromAxisAngle(z_axis, pi / 4.0), mid, 1e-12);
}

test "Quaternion.slerp of nearly-identical rotations (linear fallback)" {
    const a = zlg.Quaterniond.fromAxisAngle(y_axis, 0.3);
    const b = zlg.Quaterniond.fromAxisAngle(y_axis, 0.31);
    const mid = a.slerp(b, 0.5);
    try expectSameRotation(zlg.Quaterniond.fromAxisAngle(y_axis, 0.305), mid, 1e-6);
    // also from the opposite hemisphere: must not collapse towards zero
    const mid_neg = a.slerp(b.neg(), 0.5);
    try testing.expectApproxEqAbs(@as(f64, 1), mid_neg.dot(mid_neg), 1e-4);
    try expectSameRotation(zlg.Quaterniond.fromAxisAngle(y_axis, 0.305), mid_neg, 1e-6);
}

// ---------------------------------------------------------------------------
// ray
// ---------------------------------------------------------------------------

test "Rayf init and at" {
    const r = zlg.Rayf.init(.{ .data = .{ 1, 1, 1 } }, .{ .data = .{ 0, 0, -2 } });
    try expectVecApprox(zlg.Vec3f{ .data = .{ 1, 1, 1 } }, r.origin, 0);
    try expectVecApprox(zlg.Vec3f{ .data = .{ 0, 0, -2 } }, r.direction, 0);
    try expectVecApprox(zlg.Vec3f{ .data = .{ 1, 1, -2 } }, r.at(1.5), tol32);
}

// ---------------------------------------------------------------------------
// aabb
// ---------------------------------------------------------------------------

test "AABB init, center, size" {
    const b = zlg.AABBd.init(.{ .data = .{ -1, 0, 2 } }, .{ .data = .{ 3, 4, 3 } });
    try expectVecApprox(zlg.Vec3{ .data = .{ 1, 2, 2.5 } }, b.center(), tol64);
    try expectVecApprox(zlg.Vec3{ .data = .{ 4, 4, 1 } }, b.size(), tol64);
}

test "AABB.intersects 3D" {
    const a = zlg.AABBf.init(zlg.Vec3f.zero(), zlg.Vec3f.splat(1));
    try testing.expect(a.intersects(zlg.AABBf.init(zlg.Vec3f.splat(0.5), zlg.Vec3f.splat(2))));
    // touching faces count as intersecting
    try testing.expect(a.intersects(zlg.AABBf.init(.{ .data = .{ 1, 0, 0 } }, .{ .data = .{ 2, 1, 1 } })));
    // one box fully inside the other
    try testing.expect(a.intersects(zlg.AABBf.init(zlg.Vec3f.splat(0.25), zlg.Vec3f.splat(0.75))));
    // separated along each axis, on each side
    for (0..3) |axis| {
        var lo = zlg.Vec3f.zero();
        var hi = zlg.Vec3f.splat(1);
        lo.data[axis] = 2;
        hi.data[axis] = 3;
        try testing.expect(!a.intersects(zlg.AABBf.init(lo, hi)));
        lo.data[axis] = -3;
        hi.data[axis] = -2;
        try testing.expect(!a.intersects(zlg.AABBf.init(lo, hi)));
    }
}

test "AABB.containsPoint 3D" {
    const a = zlg.AABBd.init(zlg.Vec3.zero(), zlg.Vec3.splat(1));
    try testing.expect(a.containsPoint(zlg.Vec3.splat(0.5)));
    try testing.expect(a.containsPoint(zlg.Vec3.splat(1))); // edge
    try testing.expect(a.containsPoint(zlg.Vec3.zero())); // corner
    for (0..3) |axis| {
        var p = zlg.Vec3.splat(0.5);
        p.data[axis] = 1.5;
        try testing.expect(!a.containsPoint(p));
        p.data[axis] = -0.5;
        try testing.expect(!a.containsPoint(p));
    }
}

test "AABB.containsAABB" {
    const outer = zlg.AABBd.init(zlg.Vec3.zero(), zlg.Vec3.splat(10));
    try testing.expect(outer.containsAABB(zlg.AABBd.init(zlg.Vec3.splat(1), zlg.Vec3.splat(2))));
    try testing.expect(outer.containsAABB(outer));
    try testing.expect(!outer.containsAABB(zlg.AABBd.init(zlg.Vec3.splat(5), zlg.Vec3.splat(11))));
    try testing.expect(!outer.containsAABB(zlg.AABBd.init(zlg.Vec3.splat(-1), zlg.Vec3.splat(5))));
}

test "AABB 2D" {
    const B = zlg.AABB(2, f32);
    const a = B.init(.{ .data = .{ 0, 0 } }, .{ .data = .{ 2, 1 } });
    try testing.expect(a.intersects(B.init(.{ .data = .{ 1, 0.5 } }, .{ .data = .{ 3, 3 } })));
    try testing.expect(!a.intersects(B.init(.{ .data = .{ 0, 1.5 } }, .{ .data = .{ 1, 2 } })));
    try testing.expect(!a.intersects(B.init(.{ .data = .{ 2.5, 0 } }, .{ .data = .{ 3, 1 } })));
    try testing.expect(a.containsPoint(.{ .data = .{ 1, 1 } }));
    try testing.expect(!a.containsPoint(.{ .data = .{ 1, -1 } }));
    try testing.expect(!a.containsPoint(.{ .data = .{ 3, 0.5 } }));
    try expectVecApprox(zlg.Vec2f{ .data = .{ 1, 0.5 } }, a.center(), 0);
    try expectVecApprox(zlg.Vec2f{ .data = .{ 2, 1 } }, a.size(), 0);
}

test "AABB in N dimensions and non-default float types" {
    const B4 = zlg.AABB(4, f64);
    const a = B4.init(zlg.Vec4.zero(), zlg.Vec4.splat(1));
    try testing.expect(a.containsPoint(zlg.Vec4.splat(0.5)));
    try testing.expect(!a.containsPoint(.{ .data = .{ 0.5, 0.5, 0.5, 2 } }));
    try testing.expect(!a.intersects(B4.init(.{ .data = .{ 0, 0, 0, 2 } }, zlg.Vec4.splat(3))));

    const B1h = zlg.AABB(1, f16);
    const s = B1h.init(.{ .data = .{-1} }, .{ .data = .{1} });
    try testing.expect(s.containsPoint(.{ .data = .{0} }));
    try testing.expectEqual(@as(f16, 2), s.size().data[0]);
}

// ---------------------------------------------------------------------------
// handedness: cross and rotation are convention-free
// ---------------------------------------------------------------------------

test "cross of basis vectors cycles x -> y -> z" {
    try expectVecApprox(z_axis, x_axis.cross(y_axis), 0);
    try expectVecApprox(x_axis, y_axis.cross(z_axis), 0);
    try expectVecApprox(y_axis, z_axis.cross(x_axis), 0);
    try expectVecApprox(z_axis.scale(-1), y_axis.cross(x_axis), 0);
    // result is orthogonal to both inputs
    const a = zlg.Vec3{ .data = .{ 1, 2, 3 } };
    const b = zlg.Vec3{ .data = .{ -2, 0.5, 4 } };
    try testing.expectApproxEqAbs(@as(f64, 0), a.cross(b).dot(a), tol64);
    try testing.expectApproxEqAbs(@as(f64, 0), a.cross(b).dot(b), tol64);
}

test "rotation matches the GLM / DirectXMath elemental rotation matrices" {
    // GLM's rotate() and DirectXMath's XMMatrixRotationX/Y/Z (transposed, since
    // DirectXMath uses row vectors) both produce exactly these matrices.
    const t = 0.7;
    const c = @cos(t);
    const s = @sin(t);
    try expectMatApprox(zlg.Mat3.fromRows(.{ .{ 1, 0, 0 }, .{ 0, c, -s }, .{ 0, s, c } }), zlg.Mat3.rotation(x_axis, t), tol64);
    try expectMatApprox(zlg.Mat3.fromRows(.{ .{ c, 0, s }, .{ 0, 1, 0 }, .{ -s, 0, c } }), zlg.Mat3.rotation(y_axis, t), tol64);
    try expectMatApprox(zlg.Mat3.fromRows(.{ .{ c, -s, 0 }, .{ s, c, 0 }, .{ 0, 0, 1 } }), zlg.Mat3.rotation(z_axis, t), tol64);
}

test "Mat3.rotation equals the upper 3x3 of Mat4.rotation" {
    const axis = (zlg.Vec3{ .data = .{ 2, -1, 0.5 } }).normalize();
    const m4 = zlg.Mat4.rotation(axis, -2.2);
    try expectMatApprox(upper3x3(m4), zlg.Mat3.rotation(axis, -2.2), 0);
    // the 4x4 version has no translation and a unit w
    try expectVecApprox(zlg.Vec4{ .data = .{ 0, 0, 0, 1 } }, .{ .data = m4.data[3] }, 0);
    try testing.expectEqual(@as(f64, 0), m4.data[3][0]);
}

test "rotation by -angle is the inverse (transpose)" {
    const axis = (zlg.Vec3f{ .data = .{ -1, 0.5, 2 } }).normalize();
    const r = zlg.Mat3f.rotation(axis, 0.8);
    const r_inv = zlg.Mat3f.rotation(axis, -0.8);
    try expectMatApprox(r.transpose(), r_inv, tol32);
    try expectMatApprox(zlg.Mat3f.identity(), r.mul(r_inv), tol32);
}

test "Mat3.fromQuaternion matches Mat3.rotation" {
    const axis = (zlg.Vec3{ .data = .{ 0.3, -1, 0.2 } }).normalize();
    const q = zlg.Quaterniond.fromAxisAngle(axis, 2.1);
    try expectMatApprox(zlg.Mat3.rotation(axis, 2.1), zlg.Mat3.fromQuaternion(q), 1e-12);
}

test "Vec.isNormalized" {
    try testing.expect(x_axis.isNormalized());
    try testing.expect((zlg.Vec3f{ .data = .{ 1, 2, 3 } }).normalize().isNormalized());
    try testing.expect(!(zlg.Vec3{ .data = .{ 1, 1, 0 } }).isNormalized());
    try testing.expect(!zlg.Vec2.zero().isNormalized());
    // tolerance scales with the float type
    try testing.expect((zlg.Vec2f{ .data = .{ 1 + 1e-5, 0 } }).isNormalized());
    try testing.expect(!(zlg.Vec2{ .data = .{ 1 + 1e-5, 0 } }).isNormalized());
}

// ---------------------------------------------------------------------------
// camera matrices: lookAt handedness, projection depth ranges
// ---------------------------------------------------------------------------

test "lookAtLH is lookAtRH with x and z flipped (matches DirectXMath)" {
    // XMMatrixLookAtLH and XMMatrixLookAtRH differ exactly by negating the
    // camera's x and z axes.
    const eye = zlg.Vec3{ .data = .{ 3, 4, -2 } };
    const target = zlg.Vec3{ .data = .{ -1, 0.5, 7 } };
    const flip = zlg.Mat4.scaling(-1, 1, -1);
    try expectMatApprox(flip.mul(zlg.Mat4.lookAtRH(eye, target, y_axis)), zlg.Mat4.lookAtLH(eye, target, y_axis), 1e-12);
}

test "DepthRange.ndc" {
    try testing.expectEqual(.{ @as(f32, -1), @as(f32, 1) }, zlg.DepthRange.minus_one_to_one.ndc(f32));
    try testing.expectEqual(.{ @as(f64, 0), @as(f64, 1) }, zlg.DepthRange.zero_to_one.ndc(f64));
    try testing.expectEqual(.{ @as(f64, 1), @as(f64, 0) }, zlg.DepthRange.one_to_zero.ndc(f64));
}

const all_depth_ranges = [_]zlg.DepthRange{ .minus_one_to_one, .zero_to_one, .one_to_zero };

test "perspective maps near and far to the chosen depth range, both handednesses" {
    const near = 0.1;
    const far = 100.0;
    for (all_depth_ranges) |depth| {
        const zn, const zf = depth.ndc(f64);
        const rh = zlg.Mat4.perspectiveRH(pi / 2.0, 16.0 / 9.0, near, far, depth);
        const lh = zlg.Mat4.perspectiveLH(pi / 2.0, 16.0 / 9.0, near, far, depth);
        try testing.expectApproxEqAbs(zn, transformPoint(rh, .{ .data = .{ 0, 0, -near } }).data[2], 1e-9);
        try testing.expectApproxEqAbs(zf, transformPoint(rh, .{ .data = .{ 0, 0, -far } }).data[2], 1e-9);
        try testing.expectApproxEqAbs(zn, transformPoint(lh, .{ .data = .{ 0, 0, near } }).data[2], 1e-9);
        try testing.expectApproxEqAbs(zf, transformPoint(lh, .{ .data = .{ 0, 0, far } }).data[2], 1e-9);
        // with fov = 90deg, a point at 45deg up lands on the top edge; aspect squashes x
        try testing.expectApproxEqAbs(@as(f64, 1), transformPoint(rh, .{ .data = .{ 0, 5, -5 } }).data[1], 1e-12);
        try testing.expectApproxEqAbs(@as(f64, 9.0 / 16.0), transformPoint(lh, .{ .data = .{ 5, 0, 5 } }).data[0], 1e-12);
        // depth changes monotonically from near to far
        const mid = transformPoint(rh, .{ .data = .{ 0, 0, -10 } }).data[2];
        try testing.expect((mid - zn) * (zf - mid) > 0);
    }
}

test "perspective matches GLM and DirectXMath reference matrices" {
    const fov: f64 = 1.1;
    const aspect: f64 = 1.5;
    const n: f64 = 0.5;
    const f: f64 = 50.0;
    const h = 1 / @tan(fov / 2.0);
    const w = h / aspect;

    // GLM perspectiveRH_NO (OpenGL default)
    try expectMatApprox(zlg.Mat4.fromRows(.{
        .{ w, 0, 0, 0 },
        .{ 0, h, 0, 0 },
        .{ 0, 0, -(f + n) / (f - n), -2 * f * n / (f - n) },
        .{ 0, 0, -1, 0 },
    }), zlg.Mat4.perspectiveRH(fov, aspect, n, f, .minus_one_to_one), 1e-12);

    // GLM perspectiveRH_ZO == DirectXMath XMMatrixPerspectiveFovRH (transposed)
    try expectMatApprox(zlg.Mat4.fromRows(.{
        .{ w, 0, 0, 0 },
        .{ 0, h, 0, 0 },
        .{ 0, 0, f / (n - f), n * f / (n - f) },
        .{ 0, 0, -1, 0 },
    }), zlg.Mat4.perspectiveRH(fov, aspect, n, f, .zero_to_one), 1e-12);

    // GLM perspectiveLH_ZO == DirectXMath XMMatrixPerspectiveFovLH (transposed)
    try expectMatApprox(zlg.Mat4.fromRows(.{
        .{ w, 0, 0, 0 },
        .{ 0, h, 0, 0 },
        .{ 0, 0, f / (f - n), -n * f / (f - n) },
        .{ 0, 0, 1, 0 },
    }), zlg.Mat4.perspectiveLH(fov, aspect, n, f, .zero_to_one), 1e-12);

    // GLM perspectiveLH_NO
    try expectMatApprox(zlg.Mat4.fromRows(.{
        .{ w, 0, 0, 0 },
        .{ 0, h, 0, 0 },
        .{ 0, 0, (f + n) / (f - n), -2 * f * n / (f - n) },
        .{ 0, 0, 1, 0 },
    }), zlg.Mat4.perspectiveLH(fov, aspect, n, f, .minus_one_to_one), 1e-12);

    // reversed-Z is zero_to_one with near and far swapped
    try expectMatApprox(zlg.Mat4.perspectiveRH(fov, aspect, f, n, .zero_to_one), zlg.Mat4.perspectiveRH(fov, aspect, n, f, .one_to_zero), 1e-12);
}

test "perspective with an infinite far plane" {
    const inf = std.math.inf(f64);
    const n = 0.1;
    // GLM infinitePerspectiveRH (OpenGL depth)
    const gl = zlg.Mat4.perspectiveRH(1.0, 1.0, n, inf, .minus_one_to_one);
    try testing.expectEqual(@as(f64, -1), gl.data[2][2]);
    try testing.expectApproxEqAbs(@as(f64, -2 * n), gl.data[3][2], tol64);
    // matches the limit of a very distant far plane
    try expectMatApprox(zlg.Mat4.perspectiveRH(1.0, 1.0, n, 1e12, .zero_to_one), zlg.Mat4.perspectiveRH(1.0, 1.0, n, inf, .zero_to_one), 1e-9);
    try expectMatApprox(zlg.Mat4.perspectiveLH(1.0, 1.0, n, 1e12, .minus_one_to_one), zlg.Mat4.perspectiveLH(1.0, 1.0, n, inf, .minus_one_to_one), 1e-9);

    // infinite reversed-Z: near -> 1, depth = near / distance, never reaches 0
    const rev = zlg.Mat4f.perspectiveRH(1.0, 1.0, n, std.math.inf(f32), .one_to_zero);
    try testing.expectEqual(@as(f32, 0), rev.data[2][2]);
    for ([_]f32{ 0.1, 1, 10, 1e3, 1e6 }) |d| {
        const h = rev.mulVec(.{ .data = .{ 0, 0, -d, 1 } });
        const z = h.data[2] / h.data[3];
        try testing.expectApproxEqRel(@as(f32, n) / d, z, 1e-5);
        try testing.expect(z > 0);
    }
}

test "orthographic maps the view box to the chosen depth range, both handednesses" {
    for (all_depth_ranges) |depth| {
        const zn, const zf = depth.ndc(f64);
        const rh = zlg.Mat4.orthographicRH(-4, 2, -1, 3, 0.5, 10, depth);
        const lh = zlg.Mat4.orthographicLH(-4, 2, -1, 3, 0.5, 10, depth);
        try expectVecApprox(zlg.Vec3{ .data = .{ -1, -1, zn } }, transformPoint(rh, .{ .data = .{ -4, -1, -0.5 } }), tol64);
        try expectVecApprox(zlg.Vec3{ .data = .{ 1, 1, zf } }, transformPoint(rh, .{ .data = .{ 2, 3, -10 } }), tol64);
        try expectVecApprox(zlg.Vec3{ .data = .{ -1, -1, zn } }, transformPoint(lh, .{ .data = .{ -4, -1, 0.5 } }), tol64);
        try expectVecApprox(zlg.Vec3{ .data = .{ 1, 1, zf } }, transformPoint(lh, .{ .data = .{ 2, 3, 10 } }), tol64);
    }
}

test "orthographic matches GLM and DirectXMath reference matrices" {
    const l: f64 = -3.0;
    const r: f64 = 5.0;
    const b: f64 = -2.0;
    const t: f64 = 4.0;
    const n: f64 = 1.0;
    const f: f64 = 20.0;
    // GLM orthoRH_NO (OpenGL default)
    try expectMatApprox(zlg.Mat4.fromRows(.{
        .{ 2 / (r - l), 0, 0, -(r + l) / (r - l) },
        .{ 0, 2 / (t - b), 0, -(t + b) / (t - b) },
        .{ 0, 0, -2 / (f - n), -(f + n) / (f - n) },
        .{ 0, 0, 0, 1 },
    }), zlg.Mat4.orthographicRH(l, r, b, t, n, f, .minus_one_to_one), 1e-12);
    // DirectXMath XMMatrixOrthographicOffCenterLH (transposed) == GLM orthoLH_ZO
    try expectMatApprox(zlg.Mat4.fromRows(.{
        .{ 2 / (r - l), 0, 0, -(r + l) / (r - l) },
        .{ 0, 2 / (t - b), 0, -(t + b) / (t - b) },
        .{ 0, 0, 1 / (f - n), -n / (f - n) },
        .{ 0, 0, 0, 1 },
    }), zlg.Mat4.orthographicLH(l, r, b, t, n, f, .zero_to_one), 1e-12);
    // DirectXMath XMMatrixOrthographicOffCenterRH (transposed) == GLM orthoRH_ZO
    try expectMatApprox(zlg.Mat4.fromRows(.{
        .{ 2 / (r - l), 0, 0, -(r + l) / (r - l) },
        .{ 0, 2 / (t - b), 0, -(t + b) / (t - b) },
        .{ 0, 0, 1 / (n - f), n / (n - f) },
        .{ 0, 0, 0, 1 },
    }), zlg.Mat4.orthographicRH(l, r, b, t, n, f, .zero_to_one), 1e-12);
}

// ---------------------------------------------------------------------------
// Euler angles
// ---------------------------------------------------------------------------

test "EulerOrder.axes and isProperEuler" {
    try testing.expectEqual([3]u2{ 2, 1, 0 }, zlg.EulerOrder.zyx.axes());
    try testing.expectEqual([3]u2{ 2, 0, 2 }, zlg.EulerOrder.zxz.axes());
    var proper: usize = 0;
    for (std.enums.values(zlg.EulerOrder)) |o| {
        const a = o.axes();
        // consecutive rotations are always about different axes
        try testing.expect(a[0] != a[1] and a[1] != a[2]);
        if (o.isProperEuler()) proper += 1;
    }
    try testing.expectEqual(@as(usize, 6), proper);
    try testing.expectEqual(@as(usize, 12), std.enums.values(zlg.EulerOrder).len);
}

test "Euler angles are given in sequence order" {
    // yaw-pitch-roll: zyx intrinsic, angles = (yaw, pitch, roll)
    const yaw = zlg.Quaterniond.fromEuler(.{ .data = .{ 0.7, 0, 0 } }, .zyx, .intrinsic);
    try expectQuatApprox(zlg.Quaterniond.fromAxisAngle(z_axis, 0.7), yaw, tol64);
    const roll = zlg.Quaterniond.fromEuler(.{ .data = .{ 0, 0, 0.7 } }, .zyx, .intrinsic);
    try expectQuatApprox(zlg.Quaterniond.fromAxisAngle(x_axis, 0.7), roll, tol64);
    // proper Euler: both z rotations are used
    const zxz = zlg.Quaterniond.fromEuler(.{ .data = .{ 0.2, 0, 0.3 } }, .zxz, .intrinsic);
    try expectQuatApprox(zlg.Quaterniond.fromAxisAngle(z_axis, 0.5), zxz, tol64);
}

test "extrinsic abc (p, q, r) equals intrinsic cba (r, q, p) for every order" {
    const angles = zlg.Vec3{ .data = .{ 0.5, -0.6, 0.7 } };
    const reversed = zlg.Vec3{ .data = .{ 0.7, -0.6, 0.5 } };
    for (std.enums.values(zlg.EulerOrder)) |o| {
        const a = o.axes();
        const names = "xyz";
        const rev_name = [3]u8{ names[a[2]], names[a[1]], names[a[0]] };
        const rev = std.meta.stringToEnum(zlg.EulerOrder, &rev_name).?;
        try expectQuatApprox(
            zlg.Quaterniond.fromEuler(reversed, rev, .intrinsic),
            zlg.Quaterniond.fromEuler(angles, o, .extrinsic),
            tol64,
        );
    }
}

/// Expected Euler rotation built from elemental rotation matrices, independent
/// of the quaternion code path.
fn eulerMatrix(comptime T: type, angles: zlg.Vec(3, T), order: zlg.EulerOrder, frame: zlg.EulerFrame) zlg.Mat(3, 3, T) {
    const M = zlg.Mat(3, 3, T);
    const basis = [3]zlg.Vec(3, T){ .{ .data = .{ 1, 0, 0 } }, .{ .data = .{ 0, 1, 0 } }, .{ .data = .{ 0, 0, 1 } } };
    const axes = order.axes();
    const r0 = M.rotation(basis[axes[0]], angles.data[0]);
    const r1 = M.rotation(basis[axes[1]], angles.data[1]);
    const r2 = M.rotation(basis[axes[2]], angles.data[2]);
    return switch (frame) {
        .intrinsic => r0.mul(r1).mul(r2),
        .extrinsic => r2.mul(r1).mul(r0),
    };
}

test "fromEuler matches elemental matrix composition for all 12 sequences, intrinsic and extrinsic" {
    const angles = zlg.Vec3{ .data = .{ 0.3, -1.1, 2.4 } };
    const angles32 = zlg.Vec3f{ .data = .{ 0.3, -1.1, 2.4 } };
    for (std.enums.values(zlg.EulerOrder)) |order| {
        for (std.enums.values(zlg.EulerFrame)) |frame| {
            const expected = eulerMatrix(f64, angles, order, frame);
            try expectMatApprox(expected, zlg.Mat3.fromQuaternion(zlg.Quaterniond.fromEuler(angles, order, frame)), 1e-12);
            try expectMatApprox(expected, zlg.Mat3.fromEuler(angles, order, frame), 1e-12);
            try expectMatApprox(expected, upper3x3(zlg.Mat4.fromEuler(angles, order, frame)), 1e-12);
            try expectMatApprox(eulerMatrix(f32, angles32, order, frame), zlg.Mat3f.fromEuler(angles32, order, frame), tol32);
        }
    }
}

// ---------------------------------------------------------------------------
// quaternion layout
// ---------------------------------------------------------------------------

test "Quaternion memory layout is x, y, z, w" {
    try testing.expectEqual(0, @offsetOf(zlg.Quaternionf, "x"));
    try testing.expectEqual(4, @offsetOf(zlg.Quaternionf, "y"));
    try testing.expectEqual(8, @offsetOf(zlg.Quaternionf, "z"));
    try testing.expectEqual(12, @offsetOf(zlg.Quaternionf, "w"));
    // init still takes w first
    const q = zlg.Quaternionf.init(4, 1, 2, 3);
    const raw: *const [4]f32 = @ptrCast(&q);
    try testing.expectEqual([4]f32{ 1, 2, 3, 4 }, raw.*);
    // a packed array can be reinterpreted as glTF-style xyzw floats
    const qs = [_]zlg.Quaternionf{ .identity(), q };
    const flat: *const [8]f32 = @ptrCast(&qs);
    try testing.expectEqual([8]f32{ 0, 0, 0, 1, 1, 2, 3, 4 }, flat.*);
}

// ---------------------------------------------------------------------------
// API consistency across Vec, Mat and Quaternion
// ---------------------------------------------------------------------------

test "Vec.neg and Mat.neg" {
    try expectVecApprox(zlg.Vec3{ .data = .{ -1, 2, -3 } }, (zlg.Vec3{ .data = .{ 1, -2, 3 } }).neg(), 0);
    const m = zlg.Mat2f.fromRows(.{ .{ 1, -2 }, .{ 0, 4 } });
    try expectMatApprox(zlg.Mat2f.fromRows(.{ .{ -1, 2 }, .{ 0, -4 } }), m.neg(), 0);
}

test "Mat.mulAssign equals mul" {
    const a = zlg.Mat3.fromRows(.{ .{ 1, 2, 0 }, .{ 0, 1, 3 }, .{ 4, 0, 1 } });
    const b = zlg.Mat3.fromRows(.{ .{ 2, 0, 1 }, .{ 1, 1, 0 }, .{ 0, 3, 1 } });
    var c = a;
    c.mulAssign(b);
    try expectMatApprox(a.mul(b), c, 0);
}

test "Vec, Mat and Quaternion share the same core API" {
    const shared = .{ "add", "addAssign", "sub", "subAssign", "scale", "scaleAssign", "mul", "mulAssign", "neg" };
    inline for (.{ zlg.Vec3, zlg.Mat4, zlg.Quaterniond }) |Type| {
        inline for (shared) |name| {
            if (!@hasDecl(Type, name)) {
                std.debug.print("{s} is missing {s}\n", .{ @typeName(Type), name });
                return error.TestUnexpectedResult;
            }
        }
    }
    // vector-like types: Vec and Quaternion
    const vector_like = .{ "dot", "len", "lenSq", "normalize", "isNormalized", "lerp", "lerpAssign" };
    inline for (.{ zlg.Vec4f, zlg.Quaternionf }) |Type| {
        inline for (vector_like) |name| {
            if (!@hasDecl(Type, name)) {
                std.debug.print("{s} is missing {s}\n", .{ @typeName(Type), name });
                return error.TestUnexpectedResult;
            }
        }
    }
    // `init` always takes one value per component; `splat` fills every component
    try testing.expect(!@hasDecl(zlg.Vec3, "init"));
    // normalize is never in-place: it returns a value of the same type
    try testing.expect(@typeInfo(@TypeOf(zlg.Vec3.normalize)).@"fn".return_type.? == zlg.Vec3);
    try testing.expect(@typeInfo(@TypeOf(zlg.Quaterniond.normalize)).@"fn".return_type.? == zlg.Quaterniond);
}

test "ease accepts f64 interpolation factors" {
    const t: f64 = 0.25;
    try testing.expectApproxEqAbs(@as(f64, 25), zlg.ease(@as(f64, 0), @as(f64, 100), t, .linear), tol64);
    try testing.expectApproxEqAbs(@as(f32, 50), zlg.ease(@as(f32, 0), @as(f32, 100), 0.5, .ease_in_out), tol32);
}

// ---------------------------------------------------------------------------
// tests kept from the original suite
// ---------------------------------------------------------------------------

test "dot product with orthogonal vectors is zero" {
    const expectApproxEqAbs = std.testing.expectApproxEqAbs;

    const a = zlg.Vec2{ .data = .{ 1.0, 0.0 } };
    const b = zlg.Vec2{ .data = .{ 0.0, 42.0 } };

    try expectApproxEqAbs(0.0, a.dot(b), float_tolerance);
}

test "normalize produces unit vector" {
    const v = zlg.Vec3{ .data = .{ 3.0, 4.0, 0.0 } };
    const n = v.normalize();

    // length of normalized vector should be 1
    try testing.expectApproxEqAbs(1.0, n.len(), float_tolerance);

    // normalized vector should point in same direction (dot product > 0)
    try testing.expect(n.dot(v) > 0);
}

test "distance is symmetric and consistent with len" {
    const a = zlg.Vec3{ .data = .{ 1.0, 2.0, 3.0 } };
    const b = zlg.Vec3{ .data = .{ 4.0, 6.0, 3.0 } };

    const d1 = a.distance(b);
    const d2 = b.distance(a);

    // symmetry
    try testing.expectApproxEqAbs(d1, d2, float_tolerance);

    // distance from a to itself is zero
    try testing.expectApproxEqAbs(0.0, a.distance(a), float_tolerance);

    // distance should match len(b - a)
    const diff = b.sub(a);
    try testing.expectApproxEqAbs(diff.len(), d1, float_tolerance);
}

test "lerp between two vectors" {
    const expectApproxEqAbs = testing.expectApproxEqAbs;

    const a = zlg.Vec2{ .data = .{ 0.0, 0.0 } };
    const b = zlg.Vec2{ .data = .{ 10.0, 20.0 } };

    const mid = a.lerp(b, 0.5);
    try expectApproxEqAbs(5.0, mid.data[0], float_tolerance);
    try expectApproxEqAbs(10.0, mid.data[1], float_tolerance);

    // extrapolation: t = 2 should go past b
    const extra = a.lerp(b, 2.0);
    try expectApproxEqAbs(20.0, extra.data[0], float_tolerance);
    try expectApproxEqAbs(40.0, extra.data[1], float_tolerance);
}

test "reflect across axis" {
    const expectApproxEqAbs = testing.expectApproxEqAbs;

    // reflect (1, -1) across y-axis normal (1,0)
    const v1 = zlg.Vec2{ .data = .{ 1.0, -1.0 } };
    const v2 = zlg.Vec2{ .data = .{ 1.0, 0.0 } };
    const normal = v2.normalize();

    const reflected = v1.reflect(normal);
    try expectApproxEqAbs(-1.0, reflected.data[0], float_tolerance);
    try expectApproxEqAbs(-1.0, reflected.data[1], float_tolerance);
}

test "angle between orthogonal and parallel vectors" {
    const expectApproxEqAbs = testing.expectApproxEqAbs;

    const x = zlg.Vec2{ .data = .{ 1.0, 0.0 } };
    const y = zlg.Vec2{ .data = .{ 0.0, 1.0 } };

    // 90 degrees between x and y
    const angle_xy = zlg.Vec2.angle(x, y);
    try expectApproxEqAbs(pi / 2.0, angle_xy, float_tolerance);

    // 0 degrees between x and itself
    const angle_xx = zlg.Vec2.angle(x, x);
    try expectApproxEqAbs(0.0, angle_xx, float_tolerance);
}

test "cross product with parallel vectors is zero" {
    const expectApproxEqAbs = std.testing.expectApproxEqAbs;

    const a = zlg.Vec3{ .data = .{ 1.0, 2.0, 3.0 } };
    const b = a.scale(5.0); // parallel to a

    const rh = a.cross(b);
    try expectApproxEqAbs(0.0, rh.data[0], float_tolerance);
    try expectApproxEqAbs(0.0, rh.data[1], float_tolerance);
    try expectApproxEqAbs(0.0, rh.data[2], float_tolerance);
}

test "fromAxisAngle 90deg about X" {
    const expectApproxEqAbs = std.testing.expectApproxEqAbs;

    const axis = zlg.Vec3{ .data = .{ 1.0, 0.0, 0.0 } };
    const q = zlg.Quaternion(f64).fromAxisAngle(axis, pi / 2.0);

    // Should represent cos(θ/2) + x·sin(θ/2)
    try expectApproxEqAbs(std.math.cos(pi / 4.0), q.w, float_tolerance);
    try expectApproxEqAbs(std.math.sin(pi / 4.0), q.x, float_tolerance);
    try expectApproxEqAbs(0.0, q.y, float_tolerance);
    try expectApproxEqAbs(0.0, q.z, float_tolerance);
}

test "fromMat3 identity matrix gives identity quaternion" {
    const expectApproxEqAbs = std.testing.expectApproxEqAbs;
    const i = zlg.Mat(3, 3, f64).identity();

    const q = zlg.Quaternion(f64).fromMat3(i);
    try expectApproxEqAbs(1.0, q.w, float_tolerance);
    try expectApproxEqAbs(0.0, q.x, float_tolerance);
    try expectApproxEqAbs(0.0, q.y, float_tolerance);
    try expectApproxEqAbs(0.0, q.z, float_tolerance);
}

test "fromMat4 rotation about Z matches axis-angle" {
    const expectApproxEqAbs = std.testing.expectApproxEqAbs;

    // Rotation 90deg about Z
    var r = zlg.Mat(4, 4, f64).identity();
    r.data[0][0] = 0.0;
    r.data[1][0] = -1.0;
    r.data[0][1] = 1.0;
    r.data[1][1] = 0.0;

    const q_mat = zlg.Quaternion(f64).fromMat4(r);

    const axis = zlg.Vec3{ .data = .{ 0.0, 0.0, 1.0 } };
    const q_axis = zlg.Quaternion(f64).fromAxisAngle(axis, pi / 2.0);

    try expectApproxEqAbs(q_axis.w, q_mat.w, float_tolerance);
    try expectApproxEqAbs(q_axis.x, q_mat.x, float_tolerance);
    try expectApproxEqAbs(q_axis.y, q_mat.y, float_tolerance);
    try expectApproxEqAbs(q_axis.z, q_mat.z, float_tolerance);
}

test "rotation angle 0 returns identity" {
    const expectApproxEqAbs = std.testing.expectApproxEqAbs;

    const axis = zlg.Vec3{ .data = .{ 1.0, 0.0, 0.0 } };
    const rot = zlg.Mat(4, 4, f64).rotation(axis, 0.0);
    const ident = zlg.Mat(4, 4, f64).identity();

    for (0..4) |i| {
        for (0..4) |j| {
            try expectApproxEqAbs(ident.data[j][i], rot.data[j][i], float_tolerance);
        }
    }
}

test "rotation 90deg about Z matches expected matrix" {
    const expectApproxEqAbs = std.testing.expectApproxEqAbs;

    const axis = zlg.Vec3{ .data = .{ 0.0, 0.0, 1.0 } };
    const rot = zlg.Mat(4, 4, f64).rotation(axis, pi / 2.0);

    try expectApproxEqAbs(rot.data[0][0], 0.0, float_tolerance);
    try expectApproxEqAbs(rot.data[1][0], -1.0, float_tolerance);
    try expectApproxEqAbs(rot.data[0][1], 1.0, float_tolerance);
    try expectApproxEqAbs(rot.data[1][1], 0.0, float_tolerance);
    try expectApproxEqAbs(rot.data[2][2], 1.0, float_tolerance);
}

test "Ray.at returns origin when t = 0" {
    const expectApproxEqAbs = std.testing.expectApproxEqAbs;

    const origin = zlg.Vec3{ .data = .{ 1.0, 2.0, 3.0 } };
    const dir = zlg.Vec3{ .data = .{ 0.0, 1.0, 0.0 } };

    const ray = zlg.Rayd.init(origin, dir);

    const p = ray.at(0.0);
    try expectApproxEqAbs(1.0, p.data[0], float_tolerance);
    try expectApproxEqAbs(2.0, p.data[1], float_tolerance);
    try expectApproxEqAbs(3.0, p.data[2], float_tolerance);
}

test "Ray.at moves along direction for positive t" {
    const expectApproxEqAbs = std.testing.expectApproxEqAbs;

    const origin = zlg.Vec3{ .data = .{ 0.0, 0.0, 0.0 } };
    const dir = zlg.Vec3{ .data = .{ 1.0, 2.0, 3.0 } };

    const ray = zlg.Rayd.init(origin, dir);

    const p = ray.at(2.0);
    try expectApproxEqAbs(2.0, p.data[0], float_tolerance);
    try expectApproxEqAbs(4.0, p.data[1], float_tolerance);
    try expectApproxEqAbs(6.0, p.data[2], float_tolerance);
}

test "Ray.at handles negative t (extends backwards)" {
    const expectApproxEqAbs = std.testing.expectApproxEqAbs;

    const origin = zlg.Vec3{ .data = .{ 5.0, 5.0, 5.0 } };
    const dir = zlg.Vec3{ .data = .{ 1.0, 0.0, 0.0 } };

    const ray = zlg.Rayd.init(origin, dir);

    const p = ray.at(-3.0);
    try expectApproxEqAbs(2.0, p.data[0], float_tolerance);
    try expectApproxEqAbs(5.0, p.data[1], float_tolerance);
    try expectApproxEqAbs(5.0, p.data[2], float_tolerance);
}

test "Matrix3 multiplication" {
    const expectApproxEqAbs = std.testing.expectApproxEqAbs;

    const mat_a = zlg.Mat(3, 3, f32).fromRows(.{
        .{ 1.0, 2.0, 3.0 },
        .{ 4.0, 5.0, 6.0 },
        .{ 7.0, 8.0, 9.0 },
    });
    const mat_b = zlg.Mat(3, 3, f32).fromRows(.{
        .{ 9.0, 8.0, 7.0 },
        .{ 6.0, 5.0, 4.0 },
        .{ 3.0, 2.0, 1.0 },
    });

    const result = mat_a.mul(mat_b);
    const expected = zlg.Mat(3, 3, f32).fromRows(.{
        .{ 30.0, 24.0, 18.0 },
        .{ 84.0, 69.0, 54.0 },
        .{ 138.0, 114.0, 90.0 },
    });

    for (0..@TypeOf(expected).rows()) |i| {
        for (0..@TypeOf(expected).cols()) |j| {
            try expectApproxEqAbs(expected.data[j][i], result.data[j][i], float_tolerance);
        }
    }
}

test "Matrix4 multiplication" {
    const expectApproxEqAbs = std.testing.expectApproxEqAbs;

    const mat_a = zlg.Mat(4, 4, f32).fromRows(.{
        .{ 1.0, 2.0, 3.0, 4.0 },
        .{ 5.0, 6.0, 7.0, 8.0 },
        .{ 9.0, 10.0, 11.0, 12.0 },
        .{ 13.0, 14.0, 15.0, 16.0 },
    });
    const mat_b = zlg.Mat(4, 4, f32).fromRows(.{
        .{ 16.0, 15.0, 14.0, 13.0 },
        .{ 12.0, 11.0, 10.0, 9.0 },
        .{ 8.0, 7.0, 6.0, 5.0 },
        .{ 4.0, 3.0, 2.0, 1.0 },
    });

    const result = mat_a.mul(mat_b);
    const expected = zlg.Mat(4, 4, f32).fromRows(.{
        .{ 80.0, 70.0, 60.0, 50.0 },
        .{ 240.0, 214.0, 188.0, 162.0 },
        .{ 400.0, 358.0, 316.0, 274.0 },
        .{ 560.0, 502.0, 444.0, 386.0 },
    });

    for (0..@TypeOf(expected).rows()) |i| {
        for (0..@TypeOf(expected).cols()) |j| {
            try expectApproxEqAbs(expected.data[j][i], result.data[j][i], float_tolerance);
        }
    }
}

test "Vec3 multiplication" {
    const expectApproxEqAbs = std.testing.expectApproxEqAbs;

    const v1 = zlg.Vec3{ .data = .{ 1.0, 2.0, 3.0 } };
    const v2 = zlg.Vec3{ .data = .{ 4.0, 5.0, 6.0 } };

    const result = v1.mul(v2);
    const expected = zlg.Vec3{ .data = .{ 4.0, 10.0, 18.0 } };

    for (0..3) |i| {
        try expectApproxEqAbs(expected.data[i], result.data[i], float_tolerance);
    }
}

test "Vec4 multiplication" {
    const expectApproxEqAbs = std.testing.expectApproxEqAbs;

    const v1 = zlg.Vec4{ .data = .{ -1.0, -2.0, -3.0, -4.0 } };
    const v2 = zlg.Vec4{ .data = .{ 2.0, 3.0, -4.0, -5.0 } };

    const result = v1.mul(v2);
    const expected = zlg.Vec4{ .data = .{ -2.0, -6.0, 12.0, 20.0 } };

    for (0..4) |i| {
        try expectApproxEqAbs(expected.data[i], result.data[i], float_tolerance);
    }
}
