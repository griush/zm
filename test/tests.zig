const std = @import("std");
const testing = std.testing;
const pi = std.math.pi;

const float_tolerance = std.math.floatEps(f32);
/// tolerance for f64 results of a few chained operations
const tol64 = 1e-12;
/// tolerance for f32 results of a few chained operations
const tol32 = 1e-5;

const zm = @import("zm");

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

fn upper3x3(m: zm.Mat4) zm.Mat3 {
    var out: zm.Mat3 = undefined;
    for (0..3) |i| {
        for (0..3) |j| out.data[i][j] = m.data[i][j];
    }
    return out;
}

/// Transform a 3D point by a 4x4 matrix, performing the perspective divide.
fn transformPoint(m: zm.Mat4, p: zm.Vec3) zm.Vec3 {
    const h = m.multiplyVec(.{ .data = .{ p.data[0], p.data[1], p.data[2], 1 } });
    return .{ .data = .{ h.data[0] / h.data[3], h.data[1] / h.data[3], h.data[2] / h.data[3] } };
}

const x_axis = zm.Vec3{ .data = .{ 1, 0, 0 } };
const y_axis = zm.Vec3{ .data = .{ 0, 1, 0 } };
const z_axis = zm.Vec3{ .data = .{ 0, 0, 1 } };

// ---------------------------------------------------------------------------
// zm (root): ease, sigmoid, aliases
// ---------------------------------------------------------------------------

test "ease endpoints are exact for every ease type" {
    inline for (@typeInfo(zm.EaseType).@"enum".field_values) |f| {
        const e: zm.EaseType = @fromBackingInt(@intCast(f));
        try testing.expectApproxEqAbs(@as(f32, 10), zm.ease(@as(f32, 10), @as(f32, 20), 0, e), float_tolerance);
        try testing.expectApproxEqAbs(@as(f32, 20), zm.ease(@as(f32, 10), @as(f32, 20), 1, e), 1e-5);
    }
}

test "ease midpoints" {
    const a: f32 = 0;
    const b: f32 = 100;
    try testing.expectApproxEqAbs(@as(f32, 25), zm.ease(a, b, 0.25, .linear), tol32);
    try testing.expectApproxEqAbs(@as(f32, 6.25), zm.ease(a, b, 0.25, .ease_in), tol32);
    try testing.expectApproxEqAbs(@as(f32, 43.75), zm.ease(a, b, 0.25, .ease_out), tol32);
    try testing.expectApproxEqAbs(@as(f32, 50), zm.ease(a, b, 0.5, .ease_in_out), tol32);
    // ease_in_out is symmetric around t = 0.5
    const lo = zm.ease(a, b, 0.25, .ease_in_out);
    const hi = zm.ease(a, b, 0.75, .ease_in_out);
    try testing.expectApproxEqAbs(@as(f32, 100), lo + hi, 1e-4);
    try testing.expect(lo < 25); // slower than linear at the start
}

test "sigmoid" {
    try testing.expectApproxEqAbs(@as(f64, 0.5), zm.sigmoid(@as(f64, 0)), tol64);
    try testing.expectApproxEqAbs(@as(f64, 1.0 / (1.0 + @exp(-2.0))), zm.sigmoid(@as(f64, 2)), tol64);
    // sigmoid(-x) = 1 - sigmoid(x)
    try testing.expectApproxEqAbs(1 - zm.sigmoid(@as(f32, 3)), zm.sigmoid(@as(f32, -3)), tol32);
    // works on SIMD vectors too
    const v: @Vector(2, f32) = .{ 0, 0 };
    const s = zm.sigmoid(v);
    try testing.expectApproxEqAbs(@as(f32, 0.5), s[0], tol32);
}

test "type aliases resolve to the expected generic instantiations" {
    try testing.expect(zm.Vec2f == zm.Vec(2, f32));
    try testing.expect(zm.Vec3f == zm.Vec(3, f32));
    try testing.expect(zm.Vec4f == zm.Vec(4, f32));
    try testing.expect(zm.Vec2 == zm.Vec(2, f64));
    try testing.expect(zm.Vec3 == zm.Vec(3, f64));
    try testing.expect(zm.Vec4 == zm.Vec(4, f64));
    try testing.expect(zm.Mat2f == zm.Mat(2, 2, f32));
    try testing.expect(zm.Mat2 == zm.Mat(2, 2, f64));
    try testing.expect(zm.Mat3f == zm.Mat(3, 3, f32));
    try testing.expect(zm.Mat3 == zm.Mat(3, 3, f64));
    try testing.expect(zm.Mat4f == zm.Mat(4, 4, f32));
    try testing.expect(zm.Mat4 == zm.Mat(4, 4, f64));
    try testing.expect(zm.Quaternionf == zm.Quaternion(f32));
    try testing.expect(zm.Quaterniond == zm.Quaternion(f64));
    try testing.expect(zm.Rayf == zm.Ray(f32));
    try testing.expect(zm.Rayd == zm.Ray(f64));
    try testing.expect(zm.AABBf == zm.AABB(3, f32));
    try testing.expect(zm.AABBd == zm.AABB(3, f64));
    try testing.expect(zm.vec.Vec == zm.Vec);
    try testing.expect(zm.matrix.Mat == zm.Mat);
}

test "types have no hidden padding or overhead" {
    try testing.expectEqual(3 * @sizeOf(f32), @sizeOf(zm.Vec3f));
    try testing.expectEqual(16 * @sizeOf(f64), @sizeOf(zm.Mat4));
    try testing.expectEqual(4 * @sizeOf(f32), @sizeOf(zm.Quaternionf));
    try testing.expectEqual(6 * @sizeOf(f64), @sizeOf(zm.AABBd));
    try testing.expectEqual(6 * @sizeOf(f32), @sizeOf(zm.Rayf));
}

// ---------------------------------------------------------------------------
// vec
// ---------------------------------------------------------------------------

test "Vec.zero and Vec.init" {
    try expectVecApprox(zm.Vec4{ .data = .{ 0, 0, 0, 0 } }, zm.Vec4.zero(), 0);
    try expectVecApprox(zm.Vec3f{ .data = .{ 7, 7, 7 } }, zm.Vec3f.init(7), 0);
    // arbitrary dimensions are supported
    const v1 = zm.Vec(1, f64).init(2);
    try testing.expectEqual(@as(f64, 2), v1.len());
    const v8 = zm.Vec(8, f32).init(1);
    try testing.expectApproxEqAbs(@as(f32, 8), v8.lenSq(), tol32);
    const h = zm.Vec(3, f16).init(1);
    try testing.expectEqual(@as(f16, 3), h.dot(h));
}

test "Vec add/sub/scale and their assign variants" {
    const a = zm.Vec3{ .data = .{ 1, 2, 3 } };
    const b = zm.Vec3{ .data = .{ 4, -5, 6 } };

    try expectVecApprox(zm.Vec3{ .data = .{ 5, -3, 9 } }, a.add(b), tol64);
    try expectVecApprox(zm.Vec3{ .data = .{ -3, 7, -3 } }, a.sub(b), tol64);
    try expectVecApprox(zm.Vec3{ .data = .{ 2.5, 5, 7.5 } }, a.scale(2.5), tol64);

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
    const v = zm.Vec4f{ .data = .{ 1, 2, 2, 4 } };
    try testing.expectApproxEqAbs(@as(f32, 25), v.lenSq(), tol32);
    try testing.expectApproxEqAbs(@as(f32, 5), v.len(), tol32);
    try testing.expectApproxEqAbs(v.lenSq(), v.dot(v), tol32);
    const w = zm.Vec4f{ .data = .{ -1, 0, 0.5, 2 } };
    try testing.expectApproxEqAbs(@as(f32, 8), v.dot(w), tol32);
}

test "Vec.norm f32" {
    const v = zm.Vec2f{ .data = .{ 0, -3 } };
    try expectVecApprox(zm.Vec2f{ .data = .{ 0, -1 } }, v.norm(), tol32);
}

test "Vec.angle is clamped against rounding" {
    // nearly-parallel vectors where dot/|a||b| can round to slightly above 1
    const a = zm.Vec3{ .data = .{ 0.1, 0.2, 0.3 } };
    const b = a.scale(3);
    const ang = a.angle(b);
    try testing.expect(!std.math.isNan(ang));
    try testing.expectApproxEqAbs(@as(f64, 0), ang, 1e-6);
    // opposite vectors
    try testing.expectApproxEqAbs(@as(f64, pi), a.angle(a.scale(-1)), 1e-6);
    // 45 degrees
    const c = zm.Vec2{ .data = .{ 1, 1 } };
    try testing.expectApproxEqAbs(@as(f64, pi / 4.0), c.angle(.{ .data = .{ 1, 0 } }), tol64);
}

test "Vec.lerpAssign matches lerp" {
    const a = zm.Vec3f{ .data = .{ 0, 10, -4 } };
    const b = zm.Vec3f{ .data = .{ 10, 0, 4 } };
    var c = a;
    c.lerpAssign(b, 0.25);
    try expectVecApprox(a.lerp(b, 0.25), c, 0);
    try expectVecApprox(zm.Vec3f{ .data = .{ 2.5, 7.5, -2 } }, c, tol32);
    // t = 0 and t = 1 hit the endpoints
    try expectVecApprox(a, a.lerp(b, 0), tol32);
    try expectVecApprox(b, a.lerp(b, 1), tol32);
}

test "Vec.reflect in 3D preserves length" {
    const v = zm.Vec3{ .data = .{ 1, -2, 3 } };
    const n = zm.Vec3{ .data = .{ 0, 1, 0 } };
    const r = v.reflect(n);
    try expectVecApprox(zm.Vec3{ .data = .{ 1, 2, 3 } }, r, tol64);
    try testing.expectApproxEqAbs(v.len(), r.len(), tol64);
}

test "Vec cross product is anticommutative and gives the right magnitude" {
    const a = zm.Vec3f{ .data = .{ 2, 0, 0 } };
    const b = zm.Vec3f{ .data = .{ 1, 3, 0 } };
    const ab = a.crossRH(b);
    const ba = b.crossRH(a);
    try expectVecApprox(ab.scale(-1), ba, tol32);
    try expectVecApprox(zm.Vec3f{ .data = .{ 0, 0, 6 } }, ab, tol32);
    // |a x b| = |a||b|sin(theta)
    try testing.expectApproxEqAbs(a.len() * b.len() * @sin(a.angle(b)), ab.len(), 1e-4);
    // z x x = y (RH)
    try expectVecApprox(y_axis, z_axis.crossRH(x_axis), tol64);
    try expectVecApprox(y_axis.scale(-1), z_axis.crossLH(x_axis), tol64);
}

// ---------------------------------------------------------------------------
// matrix: construction and elementwise ops
// ---------------------------------------------------------------------------

test "Mat rows/cols" {
    try testing.expectEqual(2, zm.Mat(2, 5, f32).rows());
    try testing.expectEqual(5, zm.Mat(2, 5, f32).cols());
    try testing.expectEqual(4, zm.Mat4.rows());
}

test "Mat zero/diagonal/identity" {
    const z = zm.Mat(2, 3, f64).zero();
    for (z.data) |row| for (row) |v| try testing.expectEqual(@as(f64, 0), v);

    const d = zm.Mat3f.diagonal(3);
    for (0..3) |i| {
        for (0..3) |j| {
            try testing.expectEqual(@as(f32, if (i == j) 3 else 0), d.data[i][j]);
        }
    }
    try expectMatApprox(zm.Mat4.diagonal(1), zm.Mat4.identity(), 0);
}

test "Mat add/sub/scale and their assign variants" {
    const a = zm.Mat2{ .data = .{ .{ 1, 2 }, .{ 3, 4 } } };
    const b = zm.Mat2{ .data = .{ .{ 10, 20 }, .{ 30, 40 } } };

    try expectMatApprox(zm.Mat2{ .data = .{ .{ 11, 22 }, .{ 33, 44 } } }, a.add(b), 0);
    try expectMatApprox(zm.Mat2{ .data = .{ .{ 9, 18 }, .{ 27, 36 } } }, b.sub(a), 0);
    try expectMatApprox(zm.Mat2{ .data = .{ .{ -2, -4 }, .{ -6, -8 } } }, a.scale(-2), 0);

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
    const a = zm.Mat(2, 3, f32){ .data = .{ .{ 1, 2, 3 }, .{ 4, 5, 6 } } };
    const t = a.transpose();
    try testing.expect(@TypeOf(t) == zm.Mat(3, 2, f32));
    try expectMatApprox(zm.Mat(3, 2, f32){ .data = .{ .{ 1, 4 }, .{ 2, 5 }, .{ 3, 6 } } }, t, 0);
    // transpose is an involution
    try expectMatApprox(a, t.transpose(), 0);
}

test "Mat.multiply of non-square matrices" {
    const a = zm.Mat(2, 3, f64){ .data = .{ .{ 1, 2, 3 }, .{ 4, 5, 6 } } };
    const b = zm.Mat(3, 2, f64){ .data = .{ .{ 7, 8 }, .{ 9, 10 }, .{ 11, 12 } } };
    const ab = a.multiply(b);
    try testing.expect(@TypeOf(ab) == zm.Mat2);
    try expectMatApprox(zm.Mat2{ .data = .{ .{ 58, 64 }, .{ 139, 154 } } }, ab, tol64);
    const ba = b.multiply(a);
    try testing.expect(@TypeOf(ba) == zm.Mat3);
    try expectMatApprox(zm.Mat3{ .data = .{ .{ 39, 54, 69 }, .{ 49, 68, 87 }, .{ 59, 82, 105 } } }, ba, tol64);
    // identity is neutral
    try expectMatApprox(a, zm.Mat2.identity().multiply(a), 0);
    try expectMatApprox(a, a.multiply(zm.Mat3.identity()), 0);
    // (AB)^T = B^T A^T
    try expectMatApprox(ab.transpose(), b.transpose().multiply(a.transpose()), tol64);
}

test "Mat.multiplyVec" {
    const m = zm.Mat(2, 3, f32){ .data = .{ .{ 1, 0, 2 }, .{ -1, 3, 1 } } };
    const v = zm.Vec3f{ .data = .{ 3, 2, 1 } };
    const r = m.multiplyVec(v);
    try testing.expect(@TypeOf(r) == zm.Vec2f);
    try expectVecApprox(zm.Vec2f{ .data = .{ 5, 4 } }, r, tol32);
}

test "Mat.trace" {
    const m = zm.Mat3{ .data = .{ .{ 1, 9, 9 }, .{ 9, 2, 9 }, .{ 9, 9, 3 } } };
    try testing.expectEqual(@as(f64, 6), m.trace());
    try testing.expectEqual(@as(f32, 4), zm.Mat4f.identity().trace());
}

// ---------------------------------------------------------------------------
// matrix: determinant, minor, inverse
// ---------------------------------------------------------------------------

test "Mat.determinant for sizes 1 through 5" {
    try testing.expectEqual(@as(f64, -3), (zm.Mat(1, 1, f64){ .data = .{.{-3}} }).determinant());
    try testing.expectApproxEqAbs(@as(f64, 10), (zm.Mat2{ .data = .{ .{ 4, 7 }, .{ 2, 6 } } }).determinant(), tol64);
    try testing.expectApproxEqAbs(@as(f64, -306), (zm.Mat3{ .data = .{ .{ 6, 1, 1 }, .{ 4, -2, 5 }, .{ 2, 8, 7 } } }).determinant(), tol64);
    const m4 = zm.Mat4{ .data = .{ .{ 2, 0, 1, 3 }, .{ 1, 3, 0, 2 }, .{ 0, 1, 4, 1 }, .{ 1, 2, 1, 5 } } };
    try testing.expectApproxEqAbs(@as(f64, 75), m4.determinant(), 1e-9);
    // det of a triangular matrix is the product of its diagonal
    const m5 = zm.Mat(5, 5, f64){ .data = .{
        .{ 2, 1, 7, 3, 1 },
        .{ 0, 3, 2, 1, 4 },
        .{ 0, 0, -1, 5, 2 },
        .{ 0, 0, 0, 4, 6 },
        .{ 0, 0, 0, 0, 0.5 },
    } };
    try testing.expectApproxEqAbs(@as(f64, -12), m5.determinant(), 1e-9);
    // det(AB) = det(A) det(B)
    const a = zm.Mat3{ .data = .{ .{ 1, 2, 0 }, .{ 0, 1, 3 }, .{ 4, 0, 1 } } };
    const b = zm.Mat3{ .data = .{ .{ 2, 0, 1 }, .{ 1, 1, 0 }, .{ 0, 3, 1 } } };
    try testing.expectApproxEqAbs(a.determinant() * b.determinant(), a.multiply(b).determinant(), 1e-9);
}

test "Mat.minor removes the given row and column" {
    const m = zm.Mat3{ .data = .{ .{ 1, 2, 3 }, .{ 4, 5, 6 }, .{ 7, 8, 9 } } };
    try expectMatApprox(zm.Mat2{ .data = .{ .{ 5, 6 }, .{ 8, 9 } } }, m.minor(0, 0), 0);
    try expectMatApprox(zm.Mat2{ .data = .{ .{ 1, 3 }, .{ 7, 9 } } }, m.minor(1, 1), 0);
    try expectMatApprox(zm.Mat2{ .data = .{ .{ 1, 2 }, .{ 4, 5 } } }, m.minor(2, 2), 0);
    try expectMatApprox(zm.Mat2{ .data = .{ .{ 2, 3 }, .{ 5, 6 } } }, m.minor(2, 0), 0);
}

test "Mat.inverse 2x2, 3x3, 4x4" {
    const m2 = zm.Mat2{ .data = .{ .{ 4, 7 }, .{ 2, 6 } } };
    try expectMatApprox(zm.Mat2{ .data = .{ .{ 0.6, -0.7 }, .{ -0.2, 0.4 } } }, try m2.inverse(), tol64);

    const m3 = zm.Mat3{ .data = .{ .{ 6, 1, 1 }, .{ 4, -2, 5 }, .{ 2, 8, 7 } } };
    try expectMatApprox(zm.Mat3.identity(), m3.multiply(try m3.inverse()), 1e-12);

    const m4 = zm.Mat4f{ .data = .{ .{ 2, 0, 1, 3 }, .{ 1, 3, 0, 2 }, .{ 0, 1, 4, 1 }, .{ 1, 2, 1, 5 } } };
    const inv4 = try m4.inverse();
    try expectMatApprox(zm.Mat4f.identity(), m4.multiply(inv4), tol32);
    try expectMatApprox(zm.Mat4f.identity(), inv4.multiply(m4), tol32);
}

test "Mat.inverse of a singular matrix returns error.singular" {
    const s = zm.Mat3{ .data = .{ .{ 1, 2, 3 }, .{ 2, 4, 6 }, .{ 7, 8, 9 } } };
    try testing.expectError(error.singular, s.inverse());
    try testing.expectError(error.singular, zm.Mat4f.zero().inverse());
}

test "Mat.fastInverse matches the generic inverse" {
    const m = zm.Mat4{ .data = .{ .{ 2, 0, 1, 3 }, .{ 1, 3, 0, 2 }, .{ 0, 1, 4, 1 }, .{ 1, 2, 1, 5 } } };
    try expectMatApprox(try m.inverse(), m.fastInverse(), 1e-12);

    // typical affine model matrix
    const model = zm.Mat4f.translation(1, -2, 3)
        .multiply(zm.Mat4f.rotationRH(zm.Vec3f{ .data = .{ 0, 1, 0 } }, 0.7))
        .multiply(zm.Mat4f.scaling(2, 2, 0.5));
    try expectMatApprox(zm.Mat4f.identity(), model.multiply(model.fastInverse()), tol32);
}

// ---------------------------------------------------------------------------
// matrix: 3D transforms
// ---------------------------------------------------------------------------

test "Mat translation and translationVec3" {
    const t = zm.Mat4.translation(1, 2, 3);
    try expectMatApprox(t, zm.Mat4.translationVec3(.{ .data = .{ 1, 2, 3 } }), 0);
    const p = t.multiplyVec(.{ .data = .{ 10, 20, 30, 1 } });
    try expectVecApprox(zm.Vec4{ .data = .{ 11, 22, 33, 1 } }, p, 0);
    // directions (w = 0) are not translated
    const d = t.multiplyVec(.{ .data = .{ 1, 0, 0, 0 } });
    try expectVecApprox(zm.Vec4{ .data = .{ 1, 0, 0, 0 } }, d, 0);
}

test "Mat scaling and scalingVec3" {
    const s = zm.Mat4f.scaling(2, 3, 4);
    try expectMatApprox(s, zm.Mat4f.scalingVec3(.{ .data = .{ 2, 3, 4 } }), 0);
    const p = s.multiplyVec(.{ .data = .{ 1, 1, 1, 1 } });
    try expectVecApprox(zm.Vec4f{ .data = .{ 2, 3, 4, 1 } }, p, 0);
    try testing.expectApproxEqAbs(@as(f32, 24), s.determinant(), tol32);
}

test "rotationRH rotates counter-clockwise about each axis" {
    const rx = zm.Mat4.rotationRH(x_axis, pi / 2.0);
    const ry = zm.Mat4.rotationRH(y_axis, pi / 2.0);
    const rz = zm.Mat4.rotationRH(z_axis, pi / 2.0);
    try expectVecApprox(z_axis, transformPoint(rx, y_axis), tol64); // y -> z
    try expectVecApprox(x_axis, transformPoint(ry, z_axis), tol64); // z -> x
    try expectVecApprox(y_axis, transformPoint(rz, x_axis), tol64); // x -> y
    // rotation matrices are orthonormal with det 1
    const axis = (zm.Vec3{ .data = .{ 1, 2, 3 } }).norm();
    const r = zm.Mat4.rotationRH(axis, 1.234);
    try expectMatApprox(zm.Mat4.identity(), r.multiply(r.transpose()), 1e-12);
    try testing.expectApproxEqAbs(@as(f64, 1), r.determinant(), 1e-12);
    // the axis is invariant
    try expectVecApprox(axis, transformPoint(r, axis), 1e-12);
}

test "rotationLH angle 0 returns identity" {
    const r = zm.Mat4.rotationLH(z_axis, 0);
    try expectMatApprox(zm.Mat4.identity(), r, tol64);
    try expectMatApprox(zm.Mat4f.identity(), zm.Mat4f.rotationLH(zm.Vec3f{ .data = .{ 1, 0, 0 } }, 0), tol32);
}

test "rotationLH is the inverse (transpose) of rotationRH" {
    const axis = (zm.Vec3{ .data = .{ -1, 0.5, 2 } }).norm();
    const rh = zm.Mat4.rotationRH(axis, 0.8);
    const lh = zm.Mat4.rotationLH(axis, 0.8);
    try expectMatApprox(rh.transpose(), lh, 1e-12);
    try expectMatApprox(zm.Mat4.identity(), rh.multiply(lh), 1e-12);
    // 90 deg about z in LH maps x -> -y
    try expectVecApprox(y_axis.scale(-1), transformPoint(zm.Mat4.rotationLH(z_axis, pi / 2.0), x_axis), tol64);
}

test "lookAtRH maps eye to origin and target onto -Z" {
    const eye = zm.Vec3{ .data = .{ 0, 0, 5 } };
    const target = zm.Vec3{ .data = .{ 0, 0, 0 } };
    const v = zm.Mat4.lookAtRH(eye, target, y_axis);
    try expectMatApprox(zm.Mat4.translation(0, 0, -5), v, tol64);

    // general case
    const eye2 = zm.Vec3{ .data = .{ 3, 4, -2 } };
    const target2 = zm.Vec3{ .data = .{ -1, 0.5, 7 } };
    const v2 = zm.Mat4.lookAtRH(eye2, target2, y_axis);
    try expectVecApprox(zm.Vec3.zero(), transformPoint(v2, eye2), 1e-12);
    const t = transformPoint(v2, target2);
    try testing.expectApproxEqAbs(@as(f64, 0), t.data[0], 1e-12);
    try testing.expectApproxEqAbs(@as(f64, 0), t.data[1], 1e-12);
    try testing.expectApproxEqAbs(-eye2.distance(target2), t.data[2], 1e-12);
    // upper 3x3 is a rotation
    const r = upper3x3(v2);
    try expectMatApprox(zm.Mat3.identity(), r.multiply(r.transpose()), 1e-12);
}

test "lookAtLH maps eye to origin and target onto +Z" {
    const eye = zm.Vec3{ .data = .{ 0, 0, -5 } };
    const target = zm.Vec3{ .data = .{ 0, 0, 0 } };
    const v = zm.Mat4.lookAtLH(eye, target, y_axis);
    try expectMatApprox(zm.Mat4.translation(0, 0, 5), v, tol64);

    const eye2 = zm.Vec3f{ .data = .{ 3, 4, -2 } };
    const target2 = zm.Vec3f{ .data = .{ -1, 0.5, 7 } };
    const v2 = zm.Mat4f.lookAtLH(eye2, target2, .{ .data = .{ 0, 1, 0 } });
    const t = v2.multiplyVec(.{ .data = .{ target2.data[0], target2.data[1], target2.data[2], 1 } });
    try testing.expectApproxEqAbs(@as(f32, 0), t.data[0], tol32);
    try testing.expectApproxEqAbs(@as(f32, 0), t.data[1], tol32);
    try testing.expectApproxEqAbs(eye2.distance(target2), t.data[2], tol32);
}

test "orthographicRH maps the view box to the NDC cube" {
    const m = zm.Mat4.orthographicRH(-4, 2, -1, 3, 0.5, 10);
    try expectVecApprox(zm.Vec3{ .data = .{ -1, -1, -1 } }, transformPoint(m, .{ .data = .{ -4, -1, -0.5 } }), tol64);
    try expectVecApprox(zm.Vec3{ .data = .{ 1, 1, 1 } }, transformPoint(m, .{ .data = .{ 2, 3, -10 } }), tol64);
}

test "orthographicLH maps the view box to the NDC cube" {
    const m = zm.Mat4f.orthographicLH(-4, 2, -1, 3, 0.5, 10);
    const lo = m.multiplyVec(.{ .data = .{ -4, -1, 0.5, 1 } });
    const hi = m.multiplyVec(.{ .data = .{ 2, 3, 10, 1 } });
    try expectVecApprox(zm.Vec4f{ .data = .{ -1, -1, -1, 1 } }, lo, tol32);
    try expectVecApprox(zm.Vec4f{ .data = .{ 1, 1, 1, 1 } }, hi, tol32);
}

test "perspectiveRH maps near/far planes to -1/1" {
    const near = 0.1;
    const far = 100.0;
    const m = zm.Mat4.perspectiveRH(pi / 2.0, 16.0 / 9.0, near, far);
    try testing.expectApproxEqAbs(@as(f64, -1), transformPoint(m, .{ .data = .{ 0, 0, -near } }).data[2], 1e-9);
    try testing.expectApproxEqAbs(@as(f64, 1), transformPoint(m, .{ .data = .{ 0, 0, -far } }).data[2], 1e-9);
    // with fov = 90deg, a point at 45deg up lands on the top edge
    try testing.expectApproxEqAbs(@as(f64, 1), transformPoint(m, .{ .data = .{ 0, 5, -5 } }).data[1], 1e-12);
    // aspect squashes x
    try testing.expectApproxEqAbs(@as(f64, 9.0 / 16.0), transformPoint(m, .{ .data = .{ 5, 0, -5 } }).data[0], 1e-12);
}

test "perspectiveLH maps near/far planes to -1/1" {
    const near = 0.1;
    const far = 100.0;
    const m = zm.Mat4.perspectiveLH(pi / 3.0, 1.0, near, far);
    try testing.expectApproxEqAbs(@as(f64, -1), transformPoint(m, .{ .data = .{ 0, 0, near } }).data[2], 1e-9);
    try testing.expectApproxEqAbs(@as(f64, 1), transformPoint(m, .{ .data = .{ 0, 0, far } }).data[2], 1e-9);
    const top = transformPoint(m, .{ .data = .{ 0, @tan(pi / 6.0) * 7, 7 } });
    try testing.expectApproxEqAbs(@as(f64, 1), top.data[1], 1e-12);
}

test "fromQuaternion matches rotationRH" {
    const axis = (zm.Vec3{ .data = .{ 0.3, -1, 0.2 } }).norm();
    const q = zm.Quaterniond.fromAxisAngleRH(axis, 2.1);
    try expectMatApprox(zm.Mat4.rotationRH(axis, 2.1), zm.Mat4.fromQuaternion(q), 1e-12);
    try expectMatApprox(zm.Mat4.identity(), zm.Mat4.fromQuaternion(zm.Quaterniond.identity()), 0);
}

// ---------------------------------------------------------------------------
// quaternion
// ---------------------------------------------------------------------------

test "Quaternion identity, init, fromVec3" {
    const id = zm.Quaternionf.identity();
    try expectQuatApprox(zm.Quaternionf.init(1, 0, 0, 0), id, 0);
    const q = zm.Quaterniond.fromVec3(4, .{ .data = .{ 1, 2, 3 } });
    try expectQuatApprox(zm.Quaterniond.init(4, 1, 2, 3), q, 0);
}

test "fromAxisAngleRH normalizes the axis" {
    const q = zm.Quaterniond.fromAxisAngleRH(.{ .data = .{ 0, 0, 10 } }, pi / 2.0);
    try expectQuatApprox(zm.Quaterniond.init(@cos(pi / 4.0), 0, 0, @sin(pi / 4.0)), q, tol64);
    try testing.expectApproxEqAbs(@as(f64, 1), q.dot(q), tol64);
}

test "fromAxisAngleLH matches rotationLH" {
    const axis = (zm.Vec3{ .data = .{ 1, 1, 0 } }).norm();
    const q = zm.Quaterniond.fromAxisAngleLH(axis, 0.9);
    try expectMatApprox(zm.Mat4.rotationLH(axis, 0.9), zm.Mat4.fromQuaternion(q), 1e-12);
}

fn eulerMatrix(comptime handed: enum { rh, lh }, angles: zm.Vec3, order: zm.EulerOrder, frame: zm.FrameConvention) zm.Mat4 {
    const rot = if (handed == .rh) zm.Mat4.rotationRH else zm.Mat4.rotationLH;
    const rx = rot(x_axis, angles.data[0]);
    const ry = rot(y_axis, angles.data[1]);
    const rz = rot(z_axis, angles.data[2]);
    const a, const b, const c = switch (order) {
        .xyz => .{ rx, ry, rz },
        .xzy => .{ rx, rz, ry },
        .yxz => .{ ry, rx, rz },
        .yzx => .{ ry, rz, rx },
        .zxy => .{ rz, rx, ry },
        .zyx => .{ rz, ry, rx },
    };
    return switch (frame) {
        .intrinsic => a.multiply(b).multiply(c),
        .extrinsic => c.multiply(b).multiply(a),
    };
}

test "fromEulerAnglesRH matches matrix composition for every order and frame" {
    const angles = zm.Vec3{ .data = .{ 0.3, -1.1, 2.4 } };
    inline for (@typeInfo(zm.EulerOrder).@"enum".field_values) |of| {
        inline for (@typeInfo(zm.FrameConvention).@"enum".field_values) |ff| {
            const order: zm.EulerOrder = @fromBackingInt(@intCast(of));
            const frame: zm.FrameConvention = @fromBackingInt(@intCast(ff));
            const q = zm.Quaterniond.fromEulerAnglesRH(angles, order, frame);
            try expectMatApprox(eulerMatrix(.rh, angles, order, frame), zm.Mat4.fromQuaternion(q), 1e-12);
        }
    }
}

test "fromEulerAnglesLH matches matrix composition for every order and frame" {
    const angles = zm.Vec3{ .data = .{ -0.7, 0.4, 1.9 } };
    inline for (@typeInfo(zm.EulerOrder).@"enum".field_values) |of| {
        inline for (@typeInfo(zm.FrameConvention).@"enum".field_values) |ff| {
            const order: zm.EulerOrder = @fromBackingInt(@intCast(of));
            const frame: zm.FrameConvention = @fromBackingInt(@intCast(ff));
            const q = zm.Quaterniond.fromEulerAnglesLH(angles, order, frame);
            try expectMatApprox(eulerMatrix(.lh, angles, order, frame), zm.Mat4.fromQuaternion(q), 1e-12);
        }
    }
}

test "extrinsic xyz equals intrinsic zyx" {
    const angles = zm.Vec3{ .data = .{ 0.5, 0.6, 0.7 } };
    const ext = zm.Quaterniond.fromEulerAnglesRH(angles, .xyz, .extrinsic);
    const x = zm.Quaterniond.fromAxisAngleRH(x_axis, 0.5);
    const y = zm.Quaterniond.fromAxisAngleRH(y_axis, 0.6);
    const z = zm.Quaterniond.fromAxisAngleRH(z_axis, 0.7);
    try expectQuatApprox(z.multiply(y).multiply(x), ext, tol64);
}

test "fromMat3 round-trips through every branch" {
    // trace > 0, and the three 180-degree cases where each diagonal element dominates
    const cases = [_]struct { axis: zm.Vec3, angle: f64 }{
        .{ .axis = (zm.Vec3{ .data = .{ 1, 2, 3 } }).norm(), .angle = 0.5 },
        .{ .axis = x_axis, .angle = pi },
        .{ .axis = y_axis, .angle = pi },
        .{ .axis = z_axis, .angle = pi },
        .{ .axis = (zm.Vec3{ .data = .{ 1, 0.1, 0.1 } }).norm(), .angle = 3.0 },
        .{ .axis = (zm.Vec3{ .data = .{ 0.1, 1, 0.1 } }).norm(), .angle = 3.0 },
        .{ .axis = (zm.Vec3{ .data = .{ 0.1, 0.1, 1 } }).norm(), .angle = 3.0 },
    };
    for (cases) |cs| {
        const expected = zm.Quaterniond.fromAxisAngleRH(cs.axis, cs.angle);
        const m4 = zm.Mat4.rotationRH(cs.axis, cs.angle);
        try expectSameRotation(expected, zm.Quaterniond.fromMat3(upper3x3(m4)), 1e-12);
        try expectSameRotation(expected, zm.Quaterniond.fromMat4(m4), 1e-12);
    }
}

test "fromMat4 ignores translation" {
    const q = zm.Quaterniond.fromAxisAngleRH(y_axis, 1.0);
    const m = zm.Mat4.translation(5, 6, 7).multiply(zm.Mat4.fromQuaternion(q));
    try expectSameRotation(q, zm.Quaterniond.fromMat4(m), 1e-12);
}

test "Quaternion add, sub, scale, scaleAssign, neg, dot" {
    const a = zm.Quaternionf.init(1, 2, 3, 4);
    const b = zm.Quaternionf.init(-1, 0.5, 2, -3);
    try expectQuatApprox(zm.Quaternionf.init(0, 2.5, 5, 1), a.add(b), 0);
    try expectQuatApprox(zm.Quaternionf.init(2, 1.5, 1, 7), a.sub(b), 0);
    try expectQuatApprox(zm.Quaternionf.init(2, 4, 6, 8), a.scale(2), 0);
    try expectQuatApprox(zm.Quaternionf.init(-1, -2, -3, -4), a.neg(), 0);
    try testing.expectApproxEqAbs(@as(f32, -1 + 1 + 6 - 12), a.dot(b), 0);

    var c = a;
    const ret = c.scaleAssign(3);
    try expectQuatApprox(a.scale(3), c, 0);
    try expectQuatApprox(c, ret, 0);
}

test "Quaternion.normalize" {
    var q = zm.Quaterniond.init(0, 3, 0, 4);
    q.normalize();
    try expectQuatApprox(zm.Quaterniond.init(0, 0.6, 0, 0.8), q, tol64);
    // zero quaternion falls back to identity
    var z = zm.Quaterniond.init(0, 0, 0, 0);
    z.normalize();
    try expectQuatApprox(zm.Quaterniond.identity(), z, 0);
}

test "Quaternion.conjugate and inverse" {
    const q = zm.Quaterniond.init(1, 2, 3, 4);
    try expectQuatApprox(zm.Quaterniond.init(1, -2, -3, -4), q.conjugate(), 0);
    try expectQuatApprox(zm.Quaterniond.identity(), q.multiply(q.inverse()), tol64);
    try expectQuatApprox(zm.Quaterniond.identity(), q.inverse().multiply(q), tol64);
    // unit quaternion: inverse == conjugate
    const u = zm.Quaterniond.fromAxisAngleRH(x_axis, 0.4);
    try expectQuatApprox(u.conjugate(), u.inverse(), tol64);
    // zero quaternion: identity fallback
    try expectQuatApprox(zm.Quaterniond.identity(), zm.Quaterniond.init(0, 0, 0, 0).inverse(), 0);
}

test "Quaternion.multiply composes rotations like matrices" {
    const a = zm.Quaterniond.fromAxisAngleRH(x_axis, 0.3);
    const b = zm.Quaterniond.fromAxisAngleRH(z_axis, 1.2);
    const m = zm.Mat4.fromQuaternion(a).multiply(zm.Mat4.fromQuaternion(b));
    try expectMatApprox(m, zm.Mat4.fromQuaternion(a.multiply(b)), 1e-12);
    // Hamilton product basis: i*j = k
    const i = zm.Quaternionf.init(0, 1, 0, 0);
    const j = zm.Quaternionf.init(0, 0, 1, 0);
    try expectQuatApprox(zm.Quaternionf.init(0, 0, 0, 1), i.multiply(j), 0);
    try expectQuatApprox(zm.Quaternionf.init(0, 0, 0, -1), j.multiply(i), 0);
    try expectQuatApprox(zm.Quaternionf.init(-1, 0, 0, 0), i.multiply(i), 0);
}

test "Quaternion.lerp" {
    const a = zm.Quaternionf.init(1, 0, 0, 0);
    const b = zm.Quaternionf.init(0, 1, 0, 0);
    try expectQuatApprox(zm.Quaternionf.init(0.5, 0.5, 0, 0), a.lerp(b, 0.5), tol32);
    try expectQuatApprox(a, a.lerp(b, 0), tol32);
    try expectQuatApprox(b, a.lerp(b, 1), tol32);
}

test "Quaternion.slerp follows the great arc" {
    const a = zm.Quaterniond.identity();
    const b = zm.Quaterniond.fromAxisAngleRH(z_axis, pi / 2.0);
    try expectQuatApprox(a, a.slerp(b, 0), 1e-12);
    try expectQuatApprox(b, a.slerp(b, 1), 1e-12);
    const mid = a.slerp(b, 0.5);
    try expectQuatApprox(zm.Quaterniond.fromAxisAngleRH(z_axis, pi / 4.0), mid, 1e-12);
    try testing.expectApproxEqAbs(@as(f64, 1), mid.dot(mid), 1e-12);
}

test "Quaternion.slerp takes the shortest path when dot < 0" {
    const a = zm.Quaterniond.identity();
    const b = zm.Quaterniond.fromAxisAngleRH(z_axis, pi / 2.0).neg(); // same rotation, opposite hemisphere
    const mid = a.slerp(b, 0.5);
    try expectSameRotation(zm.Quaterniond.fromAxisAngleRH(z_axis, pi / 4.0), mid, 1e-12);
}

test "Quaternion.slerp of nearly-identical rotations (linear fallback)" {
    const a = zm.Quaterniond.fromAxisAngleRH(y_axis, 0.3);
    const b = zm.Quaterniond.fromAxisAngleRH(y_axis, 0.31);
    const mid = a.slerp(b, 0.5);
    try expectSameRotation(zm.Quaterniond.fromAxisAngleRH(y_axis, 0.305), mid, 1e-6);
    // also from the opposite hemisphere: must not collapse towards zero
    const mid_neg = a.slerp(b.neg(), 0.5);
    try testing.expectApproxEqAbs(@as(f64, 1), mid_neg.dot(mid_neg), 1e-4);
    try expectSameRotation(zm.Quaterniond.fromAxisAngleRH(y_axis, 0.305), mid_neg, 1e-6);
}

// ---------------------------------------------------------------------------
// ray
// ---------------------------------------------------------------------------

test "Rayf init and at" {
    const r = zm.Rayf.init(.{ .data = .{ 1, 1, 1 } }, .{ .data = .{ 0, 0, -2 } });
    try expectVecApprox(zm.Vec3f{ .data = .{ 1, 1, 1 } }, r.origin, 0);
    try expectVecApprox(zm.Vec3f{ .data = .{ 0, 0, -2 } }, r.direction, 0);
    try expectVecApprox(zm.Vec3f{ .data = .{ 1, 1, -2 } }, r.at(1.5), tol32);
}

// ---------------------------------------------------------------------------
// aabb
// ---------------------------------------------------------------------------

test "AABB init, center, size" {
    const b = zm.AABBd.init(.{ .data = .{ -1, 0, 2 } }, .{ .data = .{ 3, 4, 3 } });
    try expectVecApprox(zm.Vec3{ .data = .{ 1, 2, 2.5 } }, b.center(), tol64);
    try expectVecApprox(zm.Vec3{ .data = .{ 4, 4, 1 } }, b.size(), tol64);
}

test "AABB.intersects 3D" {
    const a = zm.AABBf.init(zm.Vec3f.zero(), zm.Vec3f.init(1));
    try testing.expect(a.intersects(zm.AABBf.init(zm.Vec3f.init(0.5), zm.Vec3f.init(2))));
    // touching faces count as intersecting
    try testing.expect(a.intersects(zm.AABBf.init(.{ .data = .{ 1, 0, 0 } }, .{ .data = .{ 2, 1, 1 } })));
    // one box fully inside the other
    try testing.expect(a.intersects(zm.AABBf.init(zm.Vec3f.init(0.25), zm.Vec3f.init(0.75))));
    // separated along each axis, on each side
    for (0..3) |axis| {
        var lo = zm.Vec3f.zero();
        var hi = zm.Vec3f.init(1);
        lo.data[axis] = 2;
        hi.data[axis] = 3;
        try testing.expect(!a.intersects(zm.AABBf.init(lo, hi)));
        lo.data[axis] = -3;
        hi.data[axis] = -2;
        try testing.expect(!a.intersects(zm.AABBf.init(lo, hi)));
    }
}

test "AABB.containsPoint 3D" {
    const a = zm.AABBd.init(zm.Vec3.zero(), zm.Vec3.init(1));
    try testing.expect(a.containsPoint(zm.Vec3.init(0.5)));
    try testing.expect(a.containsPoint(zm.Vec3.init(1))); // edge
    try testing.expect(a.containsPoint(zm.Vec3.zero())); // corner
    for (0..3) |axis| {
        var p = zm.Vec3.init(0.5);
        p.data[axis] = 1.5;
        try testing.expect(!a.containsPoint(p));
        p.data[axis] = -0.5;
        try testing.expect(!a.containsPoint(p));
    }
}

test "AABB.containsAABB" {
    const outer = zm.AABBd.init(zm.Vec3.zero(), zm.Vec3.init(10));
    try testing.expect(outer.containsAABB(zm.AABBd.init(zm.Vec3.init(1), zm.Vec3.init(2))));
    try testing.expect(outer.containsAABB(outer));
    try testing.expect(!outer.containsAABB(zm.AABBd.init(zm.Vec3.init(5), zm.Vec3.init(11))));
    try testing.expect(!outer.containsAABB(zm.AABBd.init(zm.Vec3.init(-1), zm.Vec3.init(5))));
}

test "AABB 2D" {
    const B = zm.AABB(2, f32);
    const a = B.init(.{ .data = .{ 0, 0 } }, .{ .data = .{ 2, 1 } });
    try testing.expect(a.intersects(B.init(.{ .data = .{ 1, 0.5 } }, .{ .data = .{ 3, 3 } })));
    try testing.expect(!a.intersects(B.init(.{ .data = .{ 0, 1.5 } }, .{ .data = .{ 1, 2 } })));
    try testing.expect(!a.intersects(B.init(.{ .data = .{ 2.5, 0 } }, .{ .data = .{ 3, 1 } })));
    try testing.expect(a.containsPoint(.{ .data = .{ 1, 1 } }));
    try testing.expect(!a.containsPoint(.{ .data = .{ 1, -1 } }));
    try testing.expect(!a.containsPoint(.{ .data = .{ 3, 0.5 } }));
    try expectVecApprox(zm.Vec2f{ .data = .{ 1, 0.5 } }, a.center(), 0);
    try expectVecApprox(zm.Vec2f{ .data = .{ 2, 1 } }, a.size(), 0);
}

test "AABB in N dimensions and non-default float types" {
    const B4 = zm.AABB(4, f64);
    const a = B4.init(zm.Vec4.zero(), zm.Vec4.init(1));
    try testing.expect(a.containsPoint(zm.Vec4.init(0.5)));
    try testing.expect(!a.containsPoint(.{ .data = .{ 0.5, 0.5, 0.5, 2 } }));
    try testing.expect(!a.intersects(B4.init(.{ .data = .{ 0, 0, 0, 2 } }, zm.Vec4.init(3))));

    const B1h = zm.AABB(1, f16);
    const s = B1h.init(.{ .data = .{-1} }, .{ .data = .{1} });
    try testing.expect(s.containsPoint(.{ .data = .{0} }));
    try testing.expectEqual(@as(f16, 2), s.size().data[0]);
}

// ---------------------------------------------------------------------------
// tests kept from the original suite
// ---------------------------------------------------------------------------

test "dot product with orthogonal vectors is zero" {
    const expectApproxEqAbs = std.testing.expectApproxEqAbs;

    const a = zm.Vec2{ .data = .{ 1.0, 0.0 } };
    const b = zm.Vec2{ .data = .{ 0.0, 42.0 } };

    try expectApproxEqAbs(0.0, a.dot(b), float_tolerance);
}

test "norm produces unit vector" {
    const v = zm.Vec3{ .data = .{ 3.0, 4.0, 0.0 } };
    const n = v.norm();

    // length of normalized vector should be 1
    try testing.expectApproxEqAbs(1.0, n.len(), float_tolerance);

    // normalized vector should point in same direction (dot product > 0)
    try testing.expect(n.dot(v) > 0);
}

test "distance is symmetric and consistent with len" {
    const a = zm.Vec3{ .data = .{ 1.0, 2.0, 3.0 } };
    const b = zm.Vec3{ .data = .{ 4.0, 6.0, 3.0 } };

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

    const a = zm.Vec2{ .data = .{ 0.0, 0.0 } };
    const b = zm.Vec2{ .data = .{ 10.0, 20.0 } };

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
    const v1 = zm.Vec2{ .data = .{ 1.0, -1.0 } };
    const v2 = zm.Vec2{ .data = .{ 1.0, 0.0 } };
    const normal = v2.norm();

    const reflected = v1.reflect(normal);
    try expectApproxEqAbs(-1.0, reflected.data[0], float_tolerance);
    try expectApproxEqAbs(-1.0, reflected.data[1], float_tolerance);
}

test "angle between orthogonal and parallel vectors" {
    const expectApproxEqAbs = testing.expectApproxEqAbs;

    const x = zm.Vec2{ .data = .{ 1.0, 0.0 } };
    const y = zm.Vec2{ .data = .{ 0.0, 1.0 } };

    // 90 degrees between x and y
    const angle_xy = zm.Vec2.angle(x, y);
    try expectApproxEqAbs(pi / 2.0, angle_xy, float_tolerance);

    // 0 degrees between x and itself
    const angle_xx = zm.Vec2.angle(x, x);
    try expectApproxEqAbs(0.0, angle_xx, float_tolerance);
}

test "crossRH and crossLH basic correctness" {
    const v1 = zm.Vec3{ .data = .{ 1.0, 0.0, 0.0 } }; // x-axis
    const v2 = zm.Vec3{ .data = .{ 0.0, 1.0, 0.0 } }; // y-axis

    const rh = v1.crossRH(v2);
    const lh = v1.crossLH(v2);

    // RH rule: x × y = z
    try testing.expectApproxEqAbs(0.0, rh.data[0], float_tolerance);
    try testing.expectApproxEqAbs(0.0, rh.data[1], float_tolerance);
    try testing.expectApproxEqAbs(1.0, rh.data[2], float_tolerance);

    // LH should be the negative
    try testing.expectApproxEqAbs(-rh.data[0], lh.data[0], float_tolerance);
    try testing.expectApproxEqAbs(-rh.data[1], lh.data[1], float_tolerance);
    try testing.expectApproxEqAbs(-rh.data[2], lh.data[2], float_tolerance);

    // orthogonality check
    const dot1 = rh.dot(v1);
    const dot2 = rh.dot(v2);
    try testing.expectApproxEqAbs(0.0, dot1, float_tolerance);
    try testing.expectApproxEqAbs(0.0, dot2, float_tolerance);
}

test "crossRH and crossLH other ordering" {
    const v1 = zm.Vec3{ .data = .{ 0.0, 1.0, 0.0 } }; // y-axis
    const v2 = zm.Vec3{ .data = .{ 0.0, 0.0, 1.0 } }; // z-axis

    const rh = v1.crossRH(v2);
    const lh = v1.crossLH(v2);

    // RH: y × z = x
    try testing.expectApproxEqAbs(1.0, rh.data[0], float_tolerance);
    try testing.expectApproxEqAbs(0.0, rh.data[1], float_tolerance);
    try testing.expectApproxEqAbs(0.0, rh.data[2], float_tolerance);

    // LH is opposite
    try testing.expectApproxEqAbs(-1.0, lh.data[0], float_tolerance);
    try testing.expectApproxEqAbs(0.0, lh.data[1], float_tolerance);
    try testing.expectApproxEqAbs(0.0, lh.data[2], float_tolerance);
}

test "cross product with parallel vectors is zero" {
    const expectApproxEqAbs = std.testing.expectApproxEqAbs;

    const a = zm.Vec3{ .data = .{ 1.0, 2.0, 3.0 } };
    const b = a.scale(5.0); // parallel to a

    const rh = a.crossRH(b);
    try expectApproxEqAbs(0.0, rh.data[0], float_tolerance);
    try expectApproxEqAbs(0.0, rh.data[1], float_tolerance);
    try expectApproxEqAbs(0.0, rh.data[2], float_tolerance);
}

test "fromAxisAngleRH 90deg about X" {
    const expectApproxEqAbs = std.testing.expectApproxEqAbs;

    const axis = zm.Vec3{ .data = .{ 1.0, 0.0, 0.0 } };
    const q = zm.Quaternion(f64).fromAxisAngleRH(axis, pi / 2.0);

    // Should represent cos(θ/2) + x·sin(θ/2)
    try expectApproxEqAbs(std.math.cos(pi / 4.0), q.w, float_tolerance);
    try expectApproxEqAbs(std.math.sin(pi / 4.0), q.x, float_tolerance);
    try expectApproxEqAbs(0.0, q.y, float_tolerance);
    try expectApproxEqAbs(0.0, q.z, float_tolerance);
}

test "fromAxisAngleLH is negation of RH" {
    const expectApproxEqAbs = std.testing.expectApproxEqAbs;

    const axis = zm.Vec3{ .data = .{ 0.0, 1.0, 0.0 } };
    const q_rh = zm.Quaternion(f64).fromAxisAngleRH(axis, pi / 3.0);
    const q_lh = zm.Quaternion(f64).fromAxisAngleLH(axis, pi / 3.0);

    try expectApproxEqAbs(q_rh.w, q_lh.w, float_tolerance);
    try expectApproxEqAbs(q_rh.x, -q_lh.x, float_tolerance);
    try expectApproxEqAbs(q_rh.y, -q_lh.y, float_tolerance);
    try expectApproxEqAbs(q_rh.z, -q_lh.z, float_tolerance);
}

test "fromEulerAnglesRH xyz order matches axis-angle composition" {
    const expectApproxEqAbs = std.testing.expectApproxEqAbs;

    const euler = zm.Vec3{ .data = .{ pi / 2.0, 0.0, 0.0 } };
    const q_euler = zm.Quaternion(f64).fromEulerAnglesRH(euler, .xyz, .intrinsic);

    const axis = zm.Vec3{ .data = .{ 1.0, 0.0, 0.0 } };
    const q_axis = zm.Quaternion(f64).fromAxisAngleRH(axis, pi / 2.0);

    try expectApproxEqAbs(q_axis.w, q_euler.w, float_tolerance);
    try expectApproxEqAbs(q_axis.x, q_euler.x, float_tolerance);
    try expectApproxEqAbs(q_axis.y, q_euler.y, float_tolerance);
    try expectApproxEqAbs(q_axis.z, q_euler.z, float_tolerance);
}

test "fromMat3 identity matrix gives identity quaternion" {
    const expectApproxEqAbs = std.testing.expectApproxEqAbs;
    const i = zm.Mat(3, 3, f64).identity();

    const q = zm.Quaternion(f64).fromMat3(i);
    try expectApproxEqAbs(1.0, q.w, float_tolerance);
    try expectApproxEqAbs(0.0, q.x, float_tolerance);
    try expectApproxEqAbs(0.0, q.y, float_tolerance);
    try expectApproxEqAbs(0.0, q.z, float_tolerance);
}

test "fromMat4 rotation about Z matches axis-angle" {
    const expectApproxEqAbs = std.testing.expectApproxEqAbs;

    // Rotation 90deg about Z
    var r = zm.Mat(4, 4, f64).identity();
    r.data[0][0] = 0.0;
    r.data[0][1] = -1.0;
    r.data[1][0] = 1.0;
    r.data[1][1] = 0.0;

    const q_mat = zm.Quaternion(f64).fromMat4(r);

    const axis = zm.Vec3{ .data = .{ 0.0, 0.0, 1.0 } };
    const q_axis = zm.Quaternion(f64).fromAxisAngleRH(axis, pi / 2.0);

    try expectApproxEqAbs(q_axis.w, q_mat.w, float_tolerance);
    try expectApproxEqAbs(q_axis.x, q_mat.x, float_tolerance);
    try expectApproxEqAbs(q_axis.y, q_mat.y, float_tolerance);
    try expectApproxEqAbs(q_axis.z, q_mat.z, float_tolerance);
}

test "rotationRH angle 0 returns identity" {
    const expectApproxEqAbs = std.testing.expectApproxEqAbs;

    const axis = zm.Vec3{ .data = .{ 1.0, 0.0, 0.0 } };
    const rot = zm.Mat(4, 4, f64).rotationRH(axis, 0.0);
    const ident = zm.Mat(4, 4, f64).identity();

    for (0..4) |i| {
        for (0..4) |j| {
            try expectApproxEqAbs(ident.data[i][j], rot.data[i][j], float_tolerance);
        }
    }
}

test "rotationRH 90deg about Z matches expected matrix" {
    const expectApproxEqAbs = std.testing.expectApproxEqAbs;

    const axis = zm.Vec3{ .data = .{ 0.0, 0.0, 1.0 } };
    const rot = zm.Mat(4, 4, f64).rotationRH(axis, pi / 2.0);

    try expectApproxEqAbs(rot.data[0][0], 0.0, float_tolerance);
    try expectApproxEqAbs(rot.data[0][1], -1.0, float_tolerance);
    try expectApproxEqAbs(rot.data[1][0], 1.0, float_tolerance);
    try expectApproxEqAbs(rot.data[1][1], 0.0, float_tolerance);
    try expectApproxEqAbs(rot.data[2][2], 1.0, float_tolerance);
}

test "Ray.at returns origin when t = 0" {
    const expectApproxEqAbs = std.testing.expectApproxEqAbs;

    const origin = zm.Vec3{ .data = .{ 1.0, 2.0, 3.0 } };
    const dir = zm.Vec3{ .data = .{ 0.0, 1.0, 0.0 } };

    const ray = zm.Rayd.init(origin, dir);

    const p = ray.at(0.0);
    try expectApproxEqAbs(1.0, p.data[0], float_tolerance);
    try expectApproxEqAbs(2.0, p.data[1], float_tolerance);
    try expectApproxEqAbs(3.0, p.data[2], float_tolerance);
}

test "Ray.at moves along direction for positive t" {
    const expectApproxEqAbs = std.testing.expectApproxEqAbs;

    const origin = zm.Vec3{ .data = .{ 0.0, 0.0, 0.0 } };
    const dir = zm.Vec3{ .data = .{ 1.0, 2.0, 3.0 } };

    const ray = zm.Rayd.init(origin, dir);

    const p = ray.at(2.0);
    try expectApproxEqAbs(2.0, p.data[0], float_tolerance);
    try expectApproxEqAbs(4.0, p.data[1], float_tolerance);
    try expectApproxEqAbs(6.0, p.data[2], float_tolerance);
}

test "Ray.at handles negative t (extends backwards)" {
    const expectApproxEqAbs = std.testing.expectApproxEqAbs;

    const origin = zm.Vec3{ .data = .{ 5.0, 5.0, 5.0 } };
    const dir = zm.Vec3{ .data = .{ 1.0, 0.0, 0.0 } };

    const ray = zm.Rayd.init(origin, dir);

    const p = ray.at(-3.0);
    try expectApproxEqAbs(2.0, p.data[0], float_tolerance);
    try expectApproxEqAbs(5.0, p.data[1], float_tolerance);
    try expectApproxEqAbs(5.0, p.data[2], float_tolerance);
}

test "Matrix3 multiplication" {
    const expectApproxEqAbs = std.testing.expectApproxEqAbs;

    const mat_a = zm.Mat(3, 3, f32){ .data = .{
        .{ 1.0, 2.0, 3.0 },
        .{ 4.0, 5.0, 6.0 },
        .{ 7.0, 8.0, 9.0 },
    } };
    const mat_b = zm.Mat(3, 3, f32){ .data = .{
        .{ 9.0, 8.0, 7.0 },
        .{ 6.0, 5.0, 4.0 },
        .{ 3.0, 2.0, 1.0 },
    } };

    const result = mat_a.multiply(mat_b);
    const expected = zm.Mat(3, 3, f32){ .data = .{
        .{ 30.0, 24.0, 18.0 },
        .{ 84.0, 69.0, 54.0 },
        .{ 138.0, 114.0, 90.0 },
    } };

    for (0..@TypeOf(expected).rows()) |i| {
        for (0..@TypeOf(expected).cols()) |j| {
            try expectApproxEqAbs(expected.data[i][j], result.data[i][j], float_tolerance);
        }
    }
}

test "Matrix4 multiplication" {
    const expectApproxEqAbs = std.testing.expectApproxEqAbs;

    const mat_a = zm.Mat(4, 4, f32){ .data = .{
        .{ 1.0, 2.0, 3.0, 4.0 },
        .{ 5.0, 6.0, 7.0, 8.0 },
        .{ 9.0, 10.0, 11.0, 12.0 },
        .{ 13.0, 14.0, 15.0, 16.0 },
    } };
    const mat_b = zm.Mat(4, 4, f32){ .data = .{
        .{ 16.0, 15.0, 14.0, 13.0 },
        .{ 12.0, 11.0, 10.0, 9.0 },
        .{ 8.0, 7.0, 6.0, 5.0 },
        .{ 4.0, 3.0, 2.0, 1.0 },
    } };

    const result = mat_a.multiply(mat_b);
    const expected = zm.Mat(4, 4, f32){ .data = .{
        .{ 80.0, 70.0, 60.0, 50.0 },
        .{ 240.0, 214.0, 188.0, 162.0 },
        .{ 400.0, 358.0, 316.0, 274.0 },
        .{ 560.0, 502.0, 444.0, 386.0 },
    } };

    for (0..@TypeOf(expected).rows()) |i| {
        for (0..@TypeOf(expected).cols()) |j| {
            try expectApproxEqAbs(expected.data[i][j], result.data[i][j], float_tolerance);
        }
    }
}

test "Vec3 multiplication" {
    const expectApproxEqAbs = std.testing.expectApproxEqAbs;

    const v1 = zm.Vec3{ .data = .{ 1.0, 2.0, 3.0 } };
    const v2 = zm.Vec3{ .data = .{ 4.0, 5.0, 6.0 } };

    const result = v1.mul(v2);
    const expected = zm.Vec3{ .data = .{ 4.0, 10.0, 18.0 } };

    for (0..3) |i| {
        try expectApproxEqAbs(expected.data[i], result.data[i], float_tolerance);
    }
}

test "Vec4 multiplication" {
    const expectApproxEqAbs = std.testing.expectApproxEqAbs;

    const v1 = zm.Vec4{ .data = .{ -1.0, -2.0, -3.0, -4.0 } };
    const v2 = zm.Vec4{ .data = .{ 2.0, 3.0, -4.0, -5.0 } };

    const result = v1.mul(v2);
    const expected = zm.Vec4{ .data = .{ -2.0, -6.0, 12.0, 20.0 } };

    for (0..4) |i| {
        try expectApproxEqAbs(expected.data[i], result.data[i], float_tolerance);
    }
}
