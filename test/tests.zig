const std = @import("std");
const testing = std.testing;
const pi = std.math.pi;

const float_tolerance = std.math.floatEps(f32);
/// tolerance for f64 results of a few chained operations
const tol64 = 1e-12;
/// tolerance for f32 results of a few chained operations
const tol32 = 1e-5;

const zsl = @import("zsl");
const zlg = @import("zlg");
const zgm = @import("zgm");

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

const x_axis = zlg.Vec3{ .data = .{ 1, 0, 0 } };
const y_axis = zlg.Vec3{ .data = .{ 0, 1, 0 } };
const z_axis = zlg.Vec3{ .data = .{ 0, 0, 1 } };

// ---------------------------------------------------------------------------
// zsl (ease, sigmoid) and type aliases of every module
// ---------------------------------------------------------------------------

test "ease endpoints are exact for every ease type" {
    inline for (@typeInfo(zsl.EaseType).@"enum".field_values) |f| {
        const e: zsl.EaseType = @fromBackingInt(@intCast(f));
        try testing.expectApproxEqAbs(@as(f32, 10), zsl.ease(@as(f32, 10), @as(f32, 20), 0, e), float_tolerance);
        try testing.expectApproxEqAbs(@as(f32, 20), zsl.ease(@as(f32, 10), @as(f32, 20), 1, e), 1e-5);
    }
}

test "ease midpoints" {
    const a: f32 = 0;
    const b: f32 = 100;
    try testing.expectApproxEqAbs(@as(f32, 25), zsl.ease(a, b, 0.25, .linear), tol32);
    try testing.expectApproxEqAbs(@as(f32, 6.25), zsl.ease(a, b, 0.25, .ease_in), tol32);
    try testing.expectApproxEqAbs(@as(f32, 43.75), zsl.ease(a, b, 0.25, .ease_out), tol32);
    try testing.expectApproxEqAbs(@as(f32, 50), zsl.ease(a, b, 0.5, .ease_in_out), tol32);
    // ease_in_out is symmetric around t = 0.5
    const lo = zsl.ease(a, b, 0.25, .ease_in_out);
    const hi = zsl.ease(a, b, 0.75, .ease_in_out);
    try testing.expectApproxEqAbs(@as(f32, 100), lo + hi, 1e-4);
    try testing.expect(lo < 25); // slower than linear at the start
}

test "sigmoid" {
    try testing.expectApproxEqAbs(@as(f64, 0.5), zsl.sigmoid(@as(f64, 0)), tol64);
    try testing.expectApproxEqAbs(@as(f64, 1.0 / (1.0 + @exp(-2.0))), zsl.sigmoid(@as(f64, 2)), tol64);
    // sigmoid(-x) = 1 - sigmoid(x)
    try testing.expectApproxEqAbs(1 - zsl.sigmoid(@as(f32, 3)), zsl.sigmoid(@as(f32, -3)), tol32);
    // works on SIMD vectors too
    const v: @Vector(2, f32) = .{ 0, 0 };
    const s = zsl.sigmoid(v);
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
    try testing.expect(zlg.Quatf == zlg.Quaternion(f32));
    try testing.expect(zlg.Quat == zlg.Quaternion(f64));
    try testing.expect(zgm.Ray3f == zgm.Ray(3, f32));
    try testing.expect(zgm.Ray3 == zgm.Ray(3, f64));
    try testing.expect(zgm.AABB3f == zgm.shapes.AABB(3, f32));
    try testing.expect(zgm.AABB3 == zgm.shapes.AABB(3, f64));
    try testing.expect(zgm.Ray2f == zgm.Ray(2, f32));
    try testing.expect(zgm.Ray2 == zgm.Ray(2, f64));
    try testing.expect(zgm.AABB2f == zgm.shapes.AABB(2, f32));
    try testing.expect(zgm.AABB2 == zgm.shapes.AABB(2, f64));
    try testing.expect(zlg.vec.Vec == zlg.Vec);
    try testing.expect(zlg.matrix.Mat == zlg.Mat);
}

test "types have no hidden padding or overhead" {
    try testing.expectEqual(3 * @sizeOf(f32), @sizeOf(zlg.Vec3f));
    try testing.expectEqual(16 * @sizeOf(f64), @sizeOf(zlg.Mat4));
    try testing.expectEqual(4 * @sizeOf(f32), @sizeOf(zlg.Quatf));
    try testing.expectEqual(6 * @sizeOf(f64), @sizeOf(zgm.AABB3));
    try testing.expectEqual(6 * @sizeOf(f32), @sizeOf(zgm.Ray3f));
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

test "Vec.fits and Vec.unit" {
    try testing.expect(zlg.Vec2.fits(.x));
    try testing.expect(zlg.Vec2.fits(.y));
    try testing.expect(!zlg.Vec2.fits(.z));
    try testing.expect(zlg.Vec3.fits(.z));
    try testing.expect(!zlg.Vec3.fits(.w));
    try testing.expect(zlg.Vec4.fits(.w));

    const v = zlg.Vec2.unit(.y);
    try testing.expectEqual(0.0, v.x());
    try testing.expectEqual(1.0, v.y());

    const v2 = zlg.Vec3.unit(.x);
    try testing.expectEqual(1.0, v2.x());
    try testing.expectEqual(0.0, v2.y());
    try testing.expectEqual(0.0, v2.z());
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
    try testing.expectEqual(2, zlg.Mat(2, 5, f32).rows);
    try testing.expectEqual(5, zlg.Mat(2, 5, f32).cols);
    try testing.expectEqual(4, zlg.Mat4.rows);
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

test "Mat.transpose and transposeInto match element-wise, block and element paths" {
    // 4x4-block shuffles: sides multiple of 4 and larger than 64 bytes
    // (Mat4 f64, 16x16, non-square 8x12 and 12x8, 4x8 f32); element by
    // element: Mat4f and sides that are not multiples of 4
    const shapes = .{
        .{ f64, 4, 4 },  .{ f32, 4, 4 },  .{ f32, 16, 16 }, .{ f64, 16, 16 },
        .{ f32, 8, 12 }, .{ f64, 12, 8 }, .{ f32, 4, 8 },   .{ f64, 3, 5 },
        .{ f32, 6, 8 },
    };
    var prng = std.Random.DefaultPrng.init(7);
    const rand = prng.random();
    inline for (shapes) |s| {
        const T, const n, const m = s;
        var a: zlg.Mat(n, m, T) = undefined;
        for (&a.data) |*col| for (col) |*e| {
            e.* = rand.float(T);
        };
        const t = a.transpose();
        for (0..n) |i| for (0..m) |j| {
            try testing.expectEqual(a.at(i, j), t.at(j, i));
        };
        try expectMatApprox(a, t.transpose(), 0);
        var into: zlg.Mat(m, n, T) = undefined;
        a.transposeInto(&into);
        try expectMatApprox(t, into, 0);
    }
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

test "Mat.mul and mulInto match a naive triple loop, blocked and leftover columns" {
    // `mul` computes result columns in blocks sized for the target's vectors;
    // these shapes give full blocks plus a leftover block on AVX2 and narrower
    // targets (e.g. 16x16 * 16x3 in f64: one block of 2 and a leftover 1).
    const shapes = .{
        .{ f32, 16, 16, 16 }, .{ f64, 16, 16, 16 },
        .{ f64, 16, 16, 3 },  .{ f32, 9, 5, 6 },
        .{ f32, 3, 7, 5 },    .{ f64, 5, 1, 9 },
    };
    var prng = std.Random.DefaultPrng.init(42);
    const rand = prng.random();
    inline for (shapes) |s| {
        const T, const n, const m, const p = s;
        var a: zlg.Mat(n, m, T) = undefined;
        var b: zlg.Mat(m, p, T) = undefined;
        for (&a.data) |*col| for (col) |*e| {
            e.* = rand.float(T) * 2 - 1;
        };
        for (&b.data) |*col| for (col) |*e| {
            e.* = rand.float(T) * 2 - 1;
        };
        var expected: zlg.Mat(n, p, T) = undefined;
        for (0..n) |i| for (0..p) |j| {
            var sum: T = 0;
            for (0..m) |k| sum += a.data[k][i] * b.data[j][k];
            expected.data[j][i] = sum;
        };
        try expectMatApprox(expected, a.mul(b), if (T == f64) tol64 else tol32);
        var into: zlg.Mat(n, p, T) = undefined;
        a.mulInto(&b, &into);
        try expectMatApprox(a.mul(b), into, 0);
    }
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

test "Mat.inverse 1x1" {
    const m = zlg.Mat(1, 1, f64).fromRows(.{.{4}});
    try expectMatApprox(zlg.Mat(1, 1, f64).fromRows(.{.{0.25}}), try m.inverse(), 0);
    try testing.expectError(error.singular, zlg.Mat(1, 1, f32).zero().inverse());
}

test "Vec, Mat, Ray and AABB have a guaranteed (extern) layout" {
    inline for (.{ zlg.Vec3f, zlg.Vec4, zlg.Mat3f, zlg.Mat4, zgm.Ray3f, zgm.Ray2, zgm.AABB3, zgm.AABB2f }) |Type| {
        try testing.expect(@typeInfo(Type).@"struct".layout == .@"extern");
    }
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
// matrix: LU factorization and linear solve
// ---------------------------------------------------------------------------

test "Mat.solve 3x3 with a known solution" {
    const a = zlg.Mat3.fromRows(.{ .{ 2, -1, 0 }, .{ -1, 3, -1 }, .{ 0, -1, 2 } });
    const x = zlg.Vec3{ .data = .{ 1, 2, 3 } };
    try expectVecApprox(x, try a.solve(a.mulVec(x)), tol64);
}

test "Mat.solve needs pivoting (zero on the diagonal)" {
    const a = zlg.Mat3.fromRows(.{ .{ 0, 2, 1 }, .{ 1, 0, 0 }, .{ 3, 1, 4 } });
    const x = zlg.Vec3{ .data = .{ -1, 0.5, 2 } };
    try expectVecApprox(x, try a.solve(a.mulVec(x)), tol64);
}

test "Mat.solve 1x1, 6x6 and f32" {
    const one = zlg.Mat(1, 1, f64).fromRows(.{.{4}});
    try expectVecApprox(zlg.Vec(1, f64){ .data = .{2.5} }, try one.solve(.{ .data = .{10} }), tol64);

    const a = zlg.Mat(6, 6, f64).fromRows(.{
        .{ 4, 1, 0, 2, 0, 1 },
        .{ 1, 5, 1, 0, 3, 0 },
        .{ 0, 1, 6, 1, 0, 2 },
        .{ 2, 0, 1, 7, 1, 0 },
        .{ 0, 3, 0, 1, 8, 1 },
        .{ 1, 0, 2, 0, 1, 9 },
    });
    const x = zlg.Vec(6, f64){ .data = .{ 1, -2, 3, -4, 5, -6 } };
    try expectVecApprox(x, try a.solve(a.mulVec(x)), 1e-10);

    const af = zlg.Mat3f.fromRows(.{ .{ 1, 2, 3 }, .{ 0, 1, 4 }, .{ 5, 6, 0 } });
    const xf = zlg.Vec3f{ .data = .{ 1, 1, 1 } };
    try expectVecApprox(xf, try af.solve(af.mulVec(xf)), tol32);
}

test "Mat.LU reuses one factorization for several right-hand sides" {
    const a = zlg.Mat4.fromRows(.{ .{ 2, 0, 1, 3 }, .{ 1, 3, 0, 2 }, .{ 0, 1, 4, 1 }, .{ 1, 2, 1, 5 } });
    const f = try a.lu();
    for ([_]zlg.Vec4{
        .{ .data = .{ 1, 0, 0, 0 } },
        .{ .data = .{ 0, 1, 0, 0 } },
        .{ .data = .{ 3, -1, 2, 7 } },
    }) |x| {
        try expectVecApprox(x, f.solve(a.mulVec(x)), tol64);
    }
}

test "Mat.LU.determinant matches the Laplace determinant" {
    const a = zlg.Mat4.fromRows(.{ .{ 2, 0, 1, 3 }, .{ 1, 3, 0, 2 }, .{ 0, 1, 4, 1 }, .{ 1, 2, 1, 5 } });
    try testing.expectApproxEqAbs(a.determinant(), (try a.lu()).determinant(), tol64);

    // odd number of row swaps flips the sign
    const swapped = zlg.Mat3.fromRows(.{ .{ 0, 1, 0 }, .{ 1, 0, 0 }, .{ 0, 0, 1 } });
    try testing.expectApproxEqAbs(@as(f64, -1), (try swapped.lu()).determinant(), tol64);
}

fn testMat(comptime n: usize) zlg.Mat(n, n, f64) {
    // deterministic, well-conditioned (diagonally dominant), not symmetric
    var m: zlg.Mat(n, n, f64) = undefined;
    for (0..n) |j| for (0..n) |i| {
        m.data[j][i] = @as(f64, @floatFromInt((i * 7 + j * 3) % 11)) / 11 - 0.5;
    };
    for (0..n) |d| m.data[d][d] += @floatFromInt(n);
    return m;
}

test "Mat.LU.inverse matches the adjugate inverse (sizes 2 to 5)" {
    inline for (2..6) |n| {
        const m = testMat(n);
        try expectMatApprox(try m.inverse(), (try m.lu()).inverse(), 1e-12);
        try testing.expectApproxEqRel(m.determinant(), (try m.lu()).determinant(), 1e-12);
    }
}

test "Mat.inverse and determinant use LU from 6x6 up" {
    inline for (.{ 6, 7, 8, 12, 20 }) |n| {
        const M = zlg.Mat(n, n, f64);
        const m = testMat(n);
        try expectMatApprox(M.identity(), m.mul(try m.inverse()), 1e-12);
        try expectMatApprox(M.identity(), (try m.inverse()).mul(m), 1e-12);
        // det(A) det(A⁻¹) = 1
        try testing.expectApproxEqRel(@as(f64, 1), m.determinant() * (try m.inverse()).determinant(), 1e-12);
    }
}

test "Mat.determinant 6x6: permuted triangular, row swap sign, det(AB)" {
    // upper triangular with diagonal 1..6 (det 720), rows 0 and 5 swapped (det -720)
    const m = zlg.Mat(6, 6, f64).fromRows(.{
        .{ 0, 0, 0, 0, 0, 6 },
        .{ 0, 2, 1, 3, 1, 2 },
        .{ 0, 0, 3, 2, 5, 1 },
        .{ 0, 0, 0, 4, 1, 7 },
        .{ 0, 0, 0, 0, 5, 3 },
        .{ 1, 4, 2, 1, 3, 9 },
    });
    try testing.expectApproxEqAbs(@as(f64, -720), m.determinant(), 1e-9);

    const a = testMat(6);
    const b = testMat(6).transpose();
    try testing.expectApproxEqRel(a.determinant() * b.determinant(), a.mul(b).determinant(), 1e-12);
}

test "Mat.inverse/determinant of a singular 6x6" {
    // a zero column stays exactly zero through elimination: exact zero pivot
    var z = testMat(6);
    z.data[4] = @splat(0);
    try testing.expectEqual(@as(f64, 0), z.determinant());
    try testing.expectError(error.singular, z.inverse());

    // two equal columns: rounding leaves a tiny pivot instead of an exact zero,
    // so the determinant is only ~0 (and `inverse` does not report singular)
    var m = testMat(6);
    m.data[4] = m.data[1];
    try testing.expectApproxEqAbs(@as(f64, 0), m.determinant(), 1e-9);
}

test "Mat.solve of a singular matrix returns error.singular" {
    const a = zlg.Mat3.fromRows(.{ .{ 1, 2, 3 }, .{ 2, 4, 6 }, .{ 0, 0, 1 } });
    try testing.expectError(error.singular, a.solve(zlg.Vec3.zero()));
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
    try expectVecApprox(z_axis, rx.transformPoint(y_axis), tol64); // y -> z
    try expectVecApprox(x_axis, ry.transformPoint(z_axis), tol64); // z -> x
    try expectVecApprox(y_axis, rz.transformPoint(x_axis), tol64); // x -> y
    // rotation matrices are orthonormal with det 1
    const axis = (zlg.Vec3{ .data = .{ 1, 2, 3 } }).normalize();
    const r = zlg.Mat4.rotation(axis, 1.234);
    try expectMatApprox(zlg.Mat4.identity(), r.mul(r.transpose()), 1e-12);
    try testing.expectApproxEqAbs(@as(f64, 1), r.determinant(), 1e-12);
    // the axis is invariant
    try expectVecApprox(axis, r.transformPoint(axis), 1e-12);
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
    try expectVecApprox(zlg.Vec3.zero(), v2.transformPoint(eye2), 1e-12);
    const t = v2.transformPoint(target2);
    try testing.expectApproxEqAbs(@as(f64, 0), t.data[0], 1e-12);
    try testing.expectApproxEqAbs(@as(f64, 0), t.data[1], 1e-12);
    try testing.expectApproxEqAbs(-eye2.distance(target2), t.data[2], 1e-12);
    // upper 3x3 is a rotation
    const r = v2.resize(3, 3);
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
    const q = zlg.Quat.fromAxisAngle(axis, 2.1);
    try expectMatApprox(zlg.Mat4.rotation(axis, 2.1), zlg.Mat4.fromQuaternion(q), 1e-12);
    try expectMatApprox(zlg.Mat4.identity(), zlg.Mat4.fromQuaternion(zlg.Quat.identity()), 0);
}

// ---------------------------------------------------------------------------
// quaternion
// ---------------------------------------------------------------------------

test "Quaternion identity, init, fromVec3" {
    const id = zlg.Quatf.identity();
    try expectQuatApprox(zlg.Quatf.init(1, 0, 0, 0), id, 0);
    const q = zlg.Quat.fromVec3(4, .{ .data = .{ 1, 2, 3 } });
    try expectQuatApprox(zlg.Quat.init(4, 1, 2, 3), q, 0);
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
        const expected = zlg.Quat.fromAxisAngle(cs.axis, cs.angle);
        const m4 = zlg.Mat4.rotation(cs.axis, cs.angle);
        try expectSameRotation(expected, zlg.Quat.fromMat3(m4.resize(3, 3)), 1e-12);
        try expectSameRotation(expected, zlg.Quat.fromMat4(m4), 1e-12);
    }
}

test "fromMat4 ignores translation" {
    const q = zlg.Quat.fromAxisAngle(y_axis, 1.0);
    const m = zlg.Mat4.translation(5, 6, 7).mul(zlg.Mat4.fromQuaternion(q));
    try expectSameRotation(q, zlg.Quat.fromMat4(m), 1e-12);
}

test "Quaternion arithmetic and its assign variants" {
    const a = zlg.Quatf.init(1, 2, 3, 4);
    const b = zlg.Quatf.init(-1, 0.5, 2, -3);
    try expectQuatApprox(zlg.Quatf.init(0, 2.5, 5, 1), a.add(b), 0);
    try expectQuatApprox(zlg.Quatf.init(2, 1.5, 1, 7), a.sub(b), 0);
    try expectQuatApprox(zlg.Quatf.init(2, 4, 6, 8), a.scale(2), 0);
    try expectQuatApprox(zlg.Quatf.init(-1, -2, -3, -4), a.neg(), 0);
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
    const q = zlg.Quat.init(0, 3, 0, 4);
    try testing.expectApproxEqAbs(@as(f64, 25), q.lenSq(), 0);
    try testing.expectApproxEqAbs(@as(f64, 5), q.len(), tol64);
    try testing.expect(!q.isNormalized());
    try testing.expect(zlg.Quat.identity().isNormalized());
    try testing.expect(zlg.Quatf.fromAxisAngle(.{ .data = .{ 0, 1, 0 } }, 1.3).isNormalized());
}

test "Quaternion.normalize returns a copy" {
    const q = zlg.Quat.init(0, 3, 0, 4);
    const n = q.normalize();
    try expectQuatApprox(zlg.Quat.init(0, 0.6, 0, 0.8), n, tol64);
    try expectQuatApprox(zlg.Quat.init(0, 3, 0, 4), q, 0); // unchanged
    try testing.expect(n.isNormalized());
}

test "Quaternion.conjugate and inverse" {
    const q = zlg.Quat.init(1, 2, 3, 4);
    try expectQuatApprox(zlg.Quat.init(1, -2, -3, -4), q.conjugate(), 0);
    try expectQuatApprox(zlg.Quat.identity(), q.mul(q.inverse()), tol64);
    try expectQuatApprox(zlg.Quat.identity(), q.inverse().mul(q), tol64);
    // unit quaternion: inverse == conjugate
    const u = zlg.Quat.fromAxisAngle(x_axis, 0.4);
    try expectQuatApprox(u.conjugate(), u.inverse(), tol64);
}

/// JPL attitude matrix `C(q̄) = (2q4² - 1) I - 2 q4 [q×] + 2 q qᵀ`
/// (Trawny & Roumeliotis 2005, eq. 78), written out independently of zm.
fn jplMatrix(comptime T: type, q: [4]T) zlg.Mat(3, 3, T) {
    const q1, const q2, const q3, const q4 = q;
    const d = 2 * q4 * q4 - 1;
    return zlg.Mat(3, 3, T).fromRows(.{
        .{ d + 2 * q1 * q1, 2 * q4 * q3 + 2 * q1 * q2, -2 * q4 * q2 + 2 * q1 * q3 },
        .{ -2 * q4 * q3 + 2 * q2 * q1, d + 2 * q2 * q2, 2 * q4 * q1 + 2 * q2 * q3 },
        .{ 2 * q4 * q2 + 2 * q3 * q1, -2 * q4 * q1 + 2 * q3 * q2, d + 2 * q3 * q3 },
    });
}

/// JPL product `q ⊗ p = [q4 p + p4 q - q × p ; q4 p4 - q · p]` (Trawny & Roumeliotis 2005, eq. 8).
fn jplMul(comptime T: type, q: [4]T, p: [4]T) [4]T {
    const qv = zlg.Vec(3, T){ .data = .{ q[0], q[1], q[2] } };
    const pv = zlg.Vec(3, T){ .data = .{ p[0], p[1], p[2] } };
    const v = pv.scale(q[3]).add(qv.scale(p[3])).sub(qv.cross(pv));
    return .{ v.data[0], v.data[1], v.data[2], q[3] * p[3] - qv.dot(pv) };
}

test "Quaternion.fromJpl and toJpl" {
    inline for (.{ f64, f32 }) |T| {
        const Q = zlg.Quaternion(T);
        const tol: f64 = if (T == f64) tol64 else tol32;
        // two unit JPL quaternions with every component non-zero
        const a = (zlg.Vec(4, T){ .data = .{ 0.1, -0.5, 0.3, 0.8 } }).normalize().data;
        const b = (zlg.Vec(4, T){ .data = .{ -0.7, 0.2, 0.4, -0.3 } }).normalize().data;

        // round trip is exact, sign included
        try testing.expectEqual(a, Q.fromJpl(a).toJpl());
        try testing.expectEqual(b, Q.fromJpl(b).toJpl());

        // same matrix: Mat.fromQuaternion(fromJpl(q)) == JPL C(q)
        try expectMatApprox(jplMatrix(T, a), zlg.Mat(3, 3, T).fromQuaternion(Q.fromJpl(a)), tol);
        try expectMatApprox(jplMatrix(T, b), zlg.Mat(3, 3, T).fromQuaternion(Q.fromJpl(b)), tol);

        // JPL products keep their order
        try expectQuatApprox(Q.fromJpl(jplMul(T, a, b)), Q.fromJpl(a).mul(Q.fromJpl(b)), tol);
        // and C(a ⊗ b) == C(a) C(b), the defining property of the JPL product
        try expectMatApprox(jplMatrix(T, jplMul(T, a, b)), jplMatrix(T, a).mul(jplMatrix(T, b)), tol);

        // frame turned +90° about z: the world x axis is -y in the new frame
        const h: T = @sqrt(@as(T, 0.5));
        const r = Q.fromJpl(.{ 0, 0, h, h }).rotate(.{ .data = .{ 1, 0, 0 } });
        try expectVecApprox(zlg.Vec(3, T){ .data = .{ 0, -1, 0 } }, r, tol);
    }
}

test "Quaternion.mul composes rotations like matrices" {
    const a = zlg.Quat.fromAxisAngle(x_axis, 0.3);
    const b = zlg.Quat.fromAxisAngle(z_axis, 1.2);
    const m = zlg.Mat4.fromQuaternion(a).mul(zlg.Mat4.fromQuaternion(b));
    try expectMatApprox(m, zlg.Mat4.fromQuaternion(a.mul(b)), 1e-12);
    // Hamilton product basis: i*j = k
    const i = zlg.Quatf.init(0, 1, 0, 0);
    const j = zlg.Quatf.init(0, 0, 1, 0);
    try expectQuatApprox(zlg.Quatf.init(0, 0, 0, 1), i.mul(j), 0);
    try expectQuatApprox(zlg.Quatf.init(0, 0, 0, -1), j.mul(i), 0);
    try expectQuatApprox(zlg.Quatf.init(-1, 0, 0, 0), i.mul(i), 0);
}

test "Quaternion.lerp" {
    const a = zlg.Quatf.init(1, 0, 0, 0);
    const b = zlg.Quatf.init(0, 1, 0, 0);
    try expectQuatApprox(zlg.Quatf.init(0.5, 0.5, 0, 0), a.lerp(b, 0.5), tol32);
    try expectQuatApprox(a, a.lerp(b, 0), tol32);
    try expectQuatApprox(b, a.lerp(b, 1), tol32);
}

test "Quaternion.slerp follows the great arc" {
    const a = zlg.Quat.identity();
    const b = zlg.Quat.fromAxisAngle(z_axis, pi / 2.0);
    try expectQuatApprox(a, a.slerp(b, 0), 1e-12);
    try expectQuatApprox(b, a.slerp(b, 1), 1e-12);
    const mid = a.slerp(b, 0.5);
    try expectQuatApprox(zlg.Quat.fromAxisAngle(z_axis, pi / 4.0), mid, 1e-12);
    try testing.expectApproxEqAbs(@as(f64, 1), mid.dot(mid), 1e-12);
}

test "Quaternion.slerp takes the shortest path when dot < 0" {
    const a = zlg.Quat.identity();
    const b = zlg.Quat.fromAxisAngle(z_axis, pi / 2.0).neg(); // same rotation, opposite hemisphere
    const mid = a.slerp(b, 0.5);
    try expectSameRotation(zlg.Quat.fromAxisAngle(z_axis, pi / 4.0), mid, 1e-12);
}

test "Quaternion.slerp of nearly-identical rotations (linear fallback)" {
    const a = zlg.Quat.fromAxisAngle(y_axis, 0.3);
    const b = zlg.Quat.fromAxisAngle(y_axis, 0.31);
    const mid = a.slerp(b, 0.5);
    try expectSameRotation(zlg.Quat.fromAxisAngle(y_axis, 0.305), mid, 1e-6);
    // also from the opposite hemisphere: must not collapse towards zero
    const mid_neg = a.slerp(b.neg(), 0.5);
    try testing.expectApproxEqAbs(@as(f64, 1), mid_neg.dot(mid_neg), 1e-4);
    try expectSameRotation(zlg.Quat.fromAxisAngle(y_axis, 0.305), mid_neg, 1e-6);
}

// ---------------------------------------------------------------------------
// conversions, point/direction transforms, comparisons
// ---------------------------------------------------------------------------

test "Vec.min, max, abs, clamp" {
    const a = zlg.Vec3{ .data = .{ -1, 5, 2 } };
    const b = zlg.Vec3{ .data = .{ 3, -2, 2 } };
    try expectVecApprox(zlg.Vec3{ .data = .{ -1, -2, 2 } }, a.min(b), 0);
    try expectVecApprox(zlg.Vec3{ .data = .{ 3, 5, 2 } }, a.max(b), 0);
    try expectVecApprox(zlg.Vec3{ .data = .{ 1, 5, 2 } }, a.abs(), 0);
    try expectVecApprox(zlg.Vec3{ .data = .{ 0, 1, 1 } }, a.clamp(.splat(0), .splat(1)), 0);
    const lo = zlg.Vec3{ .data = .{ -2, 0, 3 } };
    const hi = zlg.Vec3{ .data = .{ 0, 4, 4 } };
    try expectVecApprox(zlg.Vec3{ .data = .{ -1, 4, 3 } }, a.clamp(lo, hi), 0);
}

test "Vec.approxEql" {
    const a = zlg.Vec3f{ .data = .{ 1, 2, 3 } };
    try testing.expect(a.approxEql(a, 0));
    try testing.expect(a.approxEql(.{ .data = .{ 1.05, 1.95, 3 } }, 0.1));
    try testing.expect(!a.approxEql(.{ .data = .{ 1, 2, 3.2 } }, 0.1));
    try testing.expect(!a.approxEql(.{ .data = .{ 0.8, 2, 3 } }, 0.1));
}

test "Vec.resize and extend" {
    const v4 = zlg.Vec4{ .data = .{ 1, 2, 3, 4 } };
    try expectVecApprox(zlg.Vec3{ .data = .{ 1, 2, 3 } }, v4.resize(3), 0);
    try expectVecApprox(zlg.Vec2{ .data = .{ 1, 2 } }, v4.resize(2), 0);
    try expectVecApprox(v4, v4.resize(4), 0);
    try expectVecApprox(zlg.Vec(6, f64){ .data = .{ 1, 2, 3, 4, 0, 0 } }, v4.resize(6), 0);
    const v3 = zlg.Vec3f{ .data = .{ 1, 2, 3 } };
    try expectVecApprox(zlg.Vec4f{ .data = .{ 1, 2, 3, 1 } }, v3.extend(1), 0);
    try expectVecApprox(zlg.Vec4f{ .data = .{ 1, 2, 3, 0 } }, v3.extend(0), 0);
}

const test_model = zlg.Mat4.translation(1, -2, 3)
    .mul(zlg.Mat4.rotation(.{ .data = .{ 0, 0.6, 0.8 } }, 0.9))
    .mul(zlg.Mat4.scaling(2, 3, 0.5));

test "Mat4.transformPoint matches mulVec with w = 1" {
    const p = zlg.Vec3{ .data = .{ 0.3, -1.2, 4 } };
    try expectVecApprox(test_model.mulVec(p.extend(1)).resize(3), test_model.transformPoint(p), tol64);
    try expectVecApprox(zlg.Vec3{ .data = .{ 1, -2, 3 } }, test_model.transformPoint(.zero()), tol64);
}

test "Mat4.transformDirection matches mulVec with w = 0 and ignores translation" {
    const v = zlg.Vec3{ .data = .{ 0.3, -1.2, 4 } };
    try expectVecApprox(test_model.mulVec(v.extend(0)).resize(3), test_model.transformDirection(v), tol64);
    const t = zlg.Mat4.translation(5, 6, 7);
    try expectVecApprox(v, t.transformDirection(v), 0);
}

test "Mat4.projectPoint equals transformPoint for affine matrices" {
    const p = zlg.Vec3{ .data = .{ 0.3, -1.2, 4 } };
    try expectVecApprox(test_model.transformPoint(p), test_model.projectPoint(p), tol64);
}

test "Mat4.projectPoint divides by w" {
    // bottom row (0, 0, 0, 2): every result is halved
    var m = zlg.Mat4.identity();
    m.set(3, 3, 2);
    try expectVecApprox(zlg.Vec3{ .data = .{ 0.5, 1, 1.5 } }, m.projectPoint(.{ .data = .{ 1, 2, 3 } }), 0);
}

test "Mat.resize" {
    const m4 = zlg.Mat4.fromRows(.{
        .{ 1, 2, 3, 4 },
        .{ 5, 6, 7, 8 },
        .{ 9, 10, 11, 12 },
        .{ 13, 14, 15, 16 },
    });
    try expectMatApprox(zlg.Mat3.fromRows(.{ .{ 1, 2, 3 }, .{ 5, 6, 7 }, .{ 9, 10, 11 } }), m4.resize(3, 3), 0);
    try expectMatApprox(m4, m4.resize(4, 4), 0);

    const m3 = zlg.Mat3f.fromRows(.{ .{ 1, 2, 3 }, .{ 4, 5, 6 }, .{ 7, 8, 9 } });
    try expectMatApprox(zlg.Mat4f.fromRows(.{
        .{ 1, 2, 3, 0 },
        .{ 4, 5, 6, 0 },
        .{ 7, 8, 9, 0 },
        .{ 0, 0, 0, 1 },
    }), m3.resize(4, 4), 0);

    // non-square: identity fill only on the diagonal
    try expectMatApprox(zlg.Mat(2, 4, f32).fromRows(.{ .{ 1, 2, 3, 0 }, .{ 4, 5, 6, 0 } }), m3.resize(2, 4), 0);
    try expectMatApprox(zlg.Mat(4, 2, f32).fromRows(.{ .{ 1, 2 }, .{ 4, 5 }, .{ 7, 8 }, .{ 0, 0 } }), m3.resize(4, 2), 0);

    // a rotation survives the round trip 3 -> 4 -> 3
    const r = zlg.Mat3.rotation(.{ .data = .{ 0, 0.6, 0.8 } }, 0.9);
    try expectMatApprox(r, r.resize(4, 4).resize(3, 3), 0);
    try expectMatApprox(zlg.Mat4.rotation(.{ .data = .{ 0, 0.6, 0.8 } }, 0.9), r.resize(4, 4), 0);
}

test "Mat.approxEql" {
    const a = zlg.Mat3.rotation(z_axis, 0.4);
    try testing.expect(a.approxEql(a, 0));
    var b = a;
    b.set(2, 1, b.at(2, 1) + 0.01);
    try testing.expect(a.approxEql(b, 0.02));
    try testing.expect(!a.approxEql(b, 0.005));
}

test "Quaternion.rotate" {
    const q = zlg.Quat.fromAxisAngle(z_axis, pi / 2.0);
    try expectVecApprox(y_axis, q.rotate(x_axis), tol64);
    try expectVecApprox(x_axis.neg(), q.rotate(y_axis), tol64);
    try expectVecApprox(z_axis, q.rotate(z_axis), tol64);

    const v = zlg.Vec3{ .data = .{ 0.3, -1.2, 4 } };
    try expectVecApprox(v, zlg.Quat.identity().rotate(v), 0);

    // matches the rotation matrix, for f32 and f64
    const axis = zlg.Vec3{ .data = .{ 0, 0.6, 0.8 } };
    const qd = zlg.Quat.fromAxisAngle(axis, 2.1);
    try expectVecApprox(zlg.Mat3.fromQuaternion(qd).mulVec(v), qd.rotate(v), tol64);
    const qf = zlg.Quatf.fromAxisAngle(.{ .data = .{ 0, 0.6, 0.8 } }, 2.1);
    const vf = zlg.Vec3f{ .data = .{ 0.3, -1.2, 4 } };
    try expectVecApprox(zlg.Mat3f.fromQuaternion(qf).mulVec(vf), qf.rotate(vf), tol32);

    // composition: (a * b).rotate(v) == a.rotate(b.rotate(v))
    const a = zlg.Quat.fromAxisAngle(x_axis, 0.7);
    try expectVecApprox(a.rotate(qd.rotate(v)), a.mul(qd).rotate(v), tol64);
    // inverse undoes it
    try expectVecApprox(v, qd.conjugate().rotate(qd.rotate(v)), tol64);
}

test "Quaternion.approxEql" {
    const q = zlg.Quatf.init(1, 2, 3, 4);
    try testing.expect(q.approxEql(q, 0));
    try testing.expect(q.approxEql(.init(1, 2, 3, 4.05), 0.1));
    try testing.expect(!q.approxEql(.init(1.2, 2, 3, 4), 0.1));
    try testing.expect(!q.approxEql(.init(1, 2, 2.8, 4), 0.1));
    // q and -q: same rotation, but not component-wise equal
    try testing.expect(!q.approxEql(q.neg(), 0.1));
}

// ---------------------------------------------------------------------------
// ray
// ---------------------------------------------------------------------------

test "Ray2 init and at" {
    const r = zgm.Ray2.init(.{ .data = .{ 1, 2 } }, .{ .data = .{ 3, -1 } });
    try expectVecApprox(zlg.Vec2{ .data = .{ 7, 0 } }, r.at(2), 0);
}

test "Ray3f init and at" {
    const r = zgm.Ray3f.init(.{ .data = .{ 1, 1, 1 } }, .{ .data = .{ 0, 0, -2 } });
    try expectVecApprox(zlg.Vec3f{ .data = .{ 1, 1, 1 } }, r.origin, 0);
    try expectVecApprox(zlg.Vec3f{ .data = .{ 0, 0, -2 } }, r.direction, 0);
    try expectVecApprox(zlg.Vec3f{ .data = .{ 1, 1, -2 } }, r.at(1.5), tol32);
}

// ---------------------------------------------------------------------------
// aabb
// ---------------------------------------------------------------------------

test "AABB init, center, size" {
    const b = zgm.AABB3.init(.{ .data = .{ -1, 0, 2 } }, .{ .data = .{ 3, 4, 3 } });
    try expectVecApprox(zlg.Vec3{ .data = .{ 1, 2, 2.5 } }, b.center(), tol64);
    try expectVecApprox(zlg.Vec3{ .data = .{ 4, 4, 1 } }, b.size(), tol64);
}

test "Intersect.aabbAABB 3D" {
    const I = zgm.Intersect3f;
    const a = zgm.AABB3f.init(zlg.Vec3f.zero(), zlg.Vec3f.splat(1));
    try testing.expect(I.aabbAABB(a, zgm.AABB3f.init(zlg.Vec3f.splat(0.5), zlg.Vec3f.splat(2))));
    // touching faces count as intersecting
    try testing.expect(I.aabbAABB(a, zgm.AABB3f.init(.{ .data = .{ 1, 0, 0 } }, .{ .data = .{ 2, 1, 1 } })));
    // one box fully inside the other
    try testing.expect(I.aabbAABB(a, zgm.AABB3f.init(zlg.Vec3f.splat(0.25), zlg.Vec3f.splat(0.75))));
    // separated along each axis, on each side
    for (0..3) |axis| {
        var lo = zlg.Vec3f.zero();
        var hi = zlg.Vec3f.splat(1);
        lo.data[axis] = 2;
        hi.data[axis] = 3;
        try testing.expect(!I.aabbAABB(a, zgm.AABB3f.init(lo, hi)));
        lo.data[axis] = -3;
        hi.data[axis] = -2;
        try testing.expect(!I.aabbAABB(a, zgm.AABB3f.init(lo, hi)));
    }
}

test "AABB.containsPoint 3D" {
    const a = zgm.AABB3.init(zlg.Vec3.zero(), zlg.Vec3.splat(1));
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
    const outer = zgm.AABB3.init(zlg.Vec3.zero(), zlg.Vec3.splat(10));
    try testing.expect(outer.containsAABB(zgm.AABB3.init(zlg.Vec3.splat(1), zlg.Vec3.splat(2))));
    try testing.expect(outer.containsAABB(outer));
    try testing.expect(!outer.containsAABB(zgm.AABB3.init(zlg.Vec3.splat(5), zlg.Vec3.splat(11))));
    try testing.expect(!outer.containsAABB(zgm.AABB3.init(zlg.Vec3.splat(-1), zlg.Vec3.splat(5))));
}

test "AABB 2D" {
    const B = zgm.shapes.AABB(2, f32);
    const I = zgm.Intersect2f;
    const a = B.init(.{ .data = .{ 0, 0 } }, .{ .data = .{ 2, 1 } });
    try testing.expect(I.aabbAABB(a, B.init(.{ .data = .{ 1, 0.5 } }, .{ .data = .{ 3, 3 } })));
    try testing.expect(!I.aabbAABB(a, B.init(.{ .data = .{ 0, 1.5 } }, .{ .data = .{ 1, 2 } })));
    try testing.expect(!I.aabbAABB(a, B.init(.{ .data = .{ 2.5, 0 } }, .{ .data = .{ 3, 1 } })));
    try testing.expect(a.containsPoint(.{ .data = .{ 1, 1 } }));
    try testing.expect(!a.containsPoint(.{ .data = .{ 1, -1 } }));
    try testing.expect(!a.containsPoint(.{ .data = .{ 3, 0.5 } }));
    try expectVecApprox(zlg.Vec2f{ .data = .{ 1, 0.5 } }, a.center(), 0);
    try expectVecApprox(zlg.Vec2f{ .data = .{ 2, 1 } }, a.size(), 0);
}

test "AABB in N dimensions and non-default float types" {
    const B4 = zgm.shapes.AABB(4, f64);
    const I = zgm.Intersect(4, f64);
    const a = B4.init(zlg.Vec4.zero(), zlg.Vec4.splat(1));
    try testing.expect(a.containsPoint(zlg.Vec4.splat(0.5)));
    try testing.expect(!a.containsPoint(.{ .data = .{ 0.5, 0.5, 0.5, 2 } }));
    try testing.expect(!I.aabbAABB(a, B4.init(.{ .data = .{ 0, 0, 0, 2 } }, zlg.Vec4.splat(3))));

    const B1h = zgm.shapes.AABB(1, f16);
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
    try expectMatApprox(m4.resize(3, 3), zlg.Mat3.rotation(axis, -2.2), 0);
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
    const q = zlg.Quat.fromAxisAngle(axis, 2.1);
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
    try testing.expectEqual(.{ @as(f32, -1), @as(f32, 1) }, zlg.matrix.DepthRange.minus_one_to_one.ndc(f32));
    try testing.expectEqual(.{ @as(f64, 0), @as(f64, 1) }, zlg.matrix.DepthRange.zero_to_one.ndc(f64));
    try testing.expectEqual(.{ @as(f64, 1), @as(f64, 0) }, zlg.matrix.DepthRange.one_to_zero.ndc(f64));
}

const all_depth_ranges = [_]zlg.matrix.DepthRange{ .minus_one_to_one, .zero_to_one, .one_to_zero };

test "perspective maps near and far to the chosen depth range, both handednesses" {
    const near = 0.1;
    const far = 100.0;
    for (all_depth_ranges) |depth| {
        const zn, const zf = depth.ndc(f64);
        const rh = zlg.Mat4.perspectiveRH(pi / 2.0, 16.0 / 9.0, near, far, depth);
        const lh = zlg.Mat4.perspectiveLH(pi / 2.0, 16.0 / 9.0, near, far, depth);
        try testing.expectApproxEqAbs(zn, rh.projectPoint(.{ .data = .{ 0, 0, -near } }).data[2], 1e-9);
        try testing.expectApproxEqAbs(zf, rh.projectPoint(.{ .data = .{ 0, 0, -far } }).data[2], 1e-9);
        try testing.expectApproxEqAbs(zn, lh.projectPoint(.{ .data = .{ 0, 0, near } }).data[2], 1e-9);
        try testing.expectApproxEqAbs(zf, lh.projectPoint(.{ .data = .{ 0, 0, far } }).data[2], 1e-9);
        // with fov = 90deg, a point at 45deg up lands on the top edge; aspect squashes x
        try testing.expectApproxEqAbs(@as(f64, 1), rh.projectPoint(.{ .data = .{ 0, 5, -5 } }).data[1], 1e-12);
        try testing.expectApproxEqAbs(@as(f64, 9.0 / 16.0), lh.projectPoint(.{ .data = .{ 5, 0, 5 } }).data[0], 1e-12);
        // depth changes monotonically from near to far
        const mid = rh.projectPoint(.{ .data = .{ 0, 0, -10 } }).data[2];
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
        try expectVecApprox(zlg.Vec3{ .data = .{ -1, -1, zn } }, rh.projectPoint(.{ .data = .{ -4, -1, -0.5 } }), tol64);
        try expectVecApprox(zlg.Vec3{ .data = .{ 1, 1, zf } }, rh.projectPoint(.{ .data = .{ 2, 3, -10 } }), tol64);
        try expectVecApprox(zlg.Vec3{ .data = .{ -1, -1, zn } }, lh.projectPoint(.{ .data = .{ -4, -1, 0.5 } }), tol64);
        try expectVecApprox(zlg.Vec3{ .data = .{ 1, 1, zf } }, lh.projectPoint(.{ .data = .{ 2, 3, 10 } }), tol64);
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
    const yaw = zlg.Quat.fromEuler(.{ .data = .{ 0.7, 0, 0 } }, .zyx, .intrinsic);
    try expectQuatApprox(zlg.Quat.fromAxisAngle(z_axis, 0.7), yaw, tol64);
    const roll = zlg.Quat.fromEuler(.{ .data = .{ 0, 0, 0.7 } }, .zyx, .intrinsic);
    try expectQuatApprox(zlg.Quat.fromAxisAngle(x_axis, 0.7), roll, tol64);
    // proper Euler: both z rotations are used
    const zxz = zlg.Quat.fromEuler(.{ .data = .{ 0.2, 0, 0.3 } }, .zxz, .intrinsic);
    try expectQuatApprox(zlg.Quat.fromAxisAngle(z_axis, 0.5), zxz, tol64);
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
            zlg.Quat.fromEuler(reversed, rev, .intrinsic),
            zlg.Quat.fromEuler(angles, o, .extrinsic),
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
            try expectMatApprox(expected, zlg.Mat3.fromQuaternion(zlg.Quat.fromEuler(angles, order, frame)), 1e-12);
            try expectMatApprox(expected, zlg.Mat3.fromEuler(angles, order, frame), 1e-12);
            try expectMatApprox(expected, zlg.Mat4.fromEuler(angles, order, frame).resize(3, 3), 1e-12);
            try expectMatApprox(eulerMatrix(f32, angles32, order, frame), zlg.Mat3f.fromEuler(angles32, order, frame), tol32);
        }
    }
}

// ---------------------------------------------------------------------------
// quaternion layout
// ---------------------------------------------------------------------------

test "Quaternion memory layout is x, y, z, w" {
    try testing.expectEqual(0, @offsetOf(zlg.Quatf, "x"));
    try testing.expectEqual(4, @offsetOf(zlg.Quatf, "y"));
    try testing.expectEqual(8, @offsetOf(zlg.Quatf, "z"));
    try testing.expectEqual(12, @offsetOf(zlg.Quatf, "w"));
    // init still takes w first
    const q = zlg.Quatf.init(4, 1, 2, 3);
    const raw: *const [4]f32 = @ptrCast(&q);
    try testing.expectEqual([4]f32{ 1, 2, 3, 4 }, raw.*);
    // a packed array can be reinterpreted as glTF-style xyzw floats
    const qs = [_]zlg.Quatf{ .identity(), q };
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
    inline for (.{ zlg.Vec3, zlg.Mat4, zlg.Quat }) |Type| {
        inline for (shared) |name| {
            if (!@hasDecl(Type, name)) {
                std.debug.print("{s} is missing {s}\n", .{ @typeName(Type), name });
                return error.TestUnexpectedResult;
            }
        }
    }
    // vector-like types: Vec and Quaternion
    const vector_like = .{ "dot", "len", "lenSq", "normalize", "isNormalized", "lerp", "lerpAssign" };
    inline for (.{ zlg.Vec4f, zlg.Quatf }) |Type| {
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
    try testing.expect(@typeInfo(@TypeOf(zlg.Quat.normalize)).@"fn".return_type.? == zlg.Quat);
}

test "ease accepts f64 interpolation factors" {
    const t: f64 = 0.25;
    try testing.expectApproxEqAbs(@as(f64, 25), zsl.ease(@as(f64, 0), @as(f64, 100), t, .linear), tol64);
    try testing.expectApproxEqAbs(@as(f32, 50), zsl.ease(@as(f32, 0), @as(f32, 100), 0.5, .ease_in_out), tol32);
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

    const ray = zgm.Ray3.init(origin, dir);

    const p = ray.at(0.0);
    try expectApproxEqAbs(1.0, p.data[0], float_tolerance);
    try expectApproxEqAbs(2.0, p.data[1], float_tolerance);
    try expectApproxEqAbs(3.0, p.data[2], float_tolerance);
}

test "Ray.at moves along direction for positive t" {
    const expectApproxEqAbs = std.testing.expectApproxEqAbs;

    const origin = zlg.Vec3{ .data = .{ 0.0, 0.0, 0.0 } };
    const dir = zlg.Vec3{ .data = .{ 1.0, 2.0, 3.0 } };

    const ray = zgm.Ray3.init(origin, dir);

    const p = ray.at(2.0);
    try expectApproxEqAbs(2.0, p.data[0], float_tolerance);
    try expectApproxEqAbs(4.0, p.data[1], float_tolerance);
    try expectApproxEqAbs(6.0, p.data[2], float_tolerance);
}

test "Ray.at handles negative t (extends backwards)" {
    const expectApproxEqAbs = std.testing.expectApproxEqAbs;

    const origin = zlg.Vec3{ .data = .{ 5.0, 5.0, 5.0 } };
    const dir = zlg.Vec3{ .data = .{ 1.0, 0.0, 0.0 } };

    const ray = zgm.Ray3.init(origin, dir);

    const p = ray.at(-3.0);
    try expectApproxEqAbs(2.0, p.data[0], float_tolerance);
    try expectApproxEqAbs(5.0, p.data[1], float_tolerance);
    try expectApproxEqAbs(5.0, p.data[2], float_tolerance);
}

test "Intersect.raySphere hits sphere in front, returns near t" {
    const r = zgm.Ray3.init(zlg.Vec3.zero(), zlg.Vec3{ .data = .{ 0, 0, -1 } });
    const s = zgm.Sphere3.init(zlg.Vec3{ .data = .{ 0, 0, -5 } }, 1);
    const t = zgm.Intersect3.raySphere(r, s, 0, std.math.inf(f64)) orelse return error.TestExpectedHit;
    try testing.expectApproxEqAbs(4.0, t, tol64);
}

test "Intersect.raySphere misses sphere behind the ray" {
    const r = zgm.Ray3.init(zlg.Vec3.zero(), zlg.Vec3{ .data = .{ 0, 0, -1 } });
    const s = zgm.Sphere3.init(zlg.Vec3{ .data = .{ 0, 0, 5 } }, 1);
    try testing.expectEqual(null, zgm.Intersect3.raySphere(r, s, 0, std.math.inf(f64)));
}

test "Intersect.raySphere misses sphere off to the side" {
    const r = zgm.Ray3f.init(zlg.Vec3f.zero(), zlg.Vec3f{ .data = .{ 0, 0, -1 } });
    const s = zgm.Sphere3f.init(zlg.Vec3f{ .data = .{ 3, 0, -5 } }, 1);
    try testing.expectEqual(null, zgm.Intersect3f.raySphere(r, s, 0, std.math.inf(f32)));
}

test "Intersect.raySphere from inside returns exit t" {
    const r = zgm.Ray3.init(zlg.Vec3.zero(), zlg.Vec3{ .data = .{ 2, 0, 0 } });
    const s = zgm.Sphere3.init(zlg.Vec3.zero(), 3);
    const t = zgm.Intersect3.raySphere(r, s, 0, std.math.inf(f64)) orelse return error.TestExpectedHit;
    try testing.expectApproxEqAbs(1.5, t, tol64);
}

test "Intersect.raySphere respects t_max" {
    const r = zgm.Ray3.init(zlg.Vec3.zero(), zlg.Vec3{ .data = .{ 0, 0, -1 } });
    const s = zgm.Sphere3.init(zlg.Vec3{ .data = .{ 0, 0, -5 } }, 1);
    try testing.expectEqual(null, zgm.Intersect3.raySphere(r, s, 0, 3.5));
}

test "Intersect.raySphere works in 2D (circle)" {
    const r = zgm.Ray2.init(zlg.Vec2{ .data = .{ -5, 0 } }, zlg.Vec2{ .data = .{ 1, 0 } });
    const s = zgm.Sphere2.init(zlg.Vec2.zero(), 2);
    const t = zgm.Intersect2.raySphere(r, s, 0, std.math.inf(f64)) orelse return error.TestExpectedHit;
    try testing.expectApproxEqAbs(3.0, t, tol64);
}

test "Intersect.rayAABB hits box in front, returns entry t" {
    const r = zgm.Ray3.init(zlg.Vec3{ .data = .{ 0.5, 0.5, 5 } }, zlg.Vec3{ .data = .{ 0, 0, -1 } });
    const b = zgm.AABB3.init(zlg.Vec3.zero(), zlg.Vec3.splat(1));
    const t = zgm.Intersect3.rayAABB(r, b, 0, std.math.inf(f64)) orelse return error.TestExpectedHit;
    try testing.expectApproxEqAbs(4.0, t, tol64);
}

test "Intersect.rayAABB diagonal ray, unnormalized direction" {
    const r = zgm.Ray3.init(zlg.Vec3.splat(-1), zlg.Vec3.splat(2));
    const b = zgm.AABB3.init(zlg.Vec3.zero(), zlg.Vec3.splat(1));
    const t = zgm.Intersect3.rayAABB(r, b, 0, std.math.inf(f64)) orelse return error.TestExpectedHit;
    try testing.expectApproxEqAbs(0.5, t, tol64);
}

test "Intersect.rayAABB misses box behind the ray" {
    const r = zgm.Ray3.init(zlg.Vec3{ .data = .{ 0.5, 0.5, 5 } }, zlg.Vec3{ .data = .{ 0, 0, 1 } });
    const b = zgm.AABB3.init(zlg.Vec3.zero(), zlg.Vec3.splat(1));
    try testing.expectEqual(null, zgm.Intersect3.rayAABB(r, b, 0, std.math.inf(f64)));
}

test "Intersect.rayAABB misses box off to the side" {
    const r = zgm.Ray3f.init(zlg.Vec3f{ .data = .{ 3, 0.5, 5 } }, zlg.Vec3f{ .data = .{ 0, 0, -1 } });
    const b = zgm.AABB3f.init(zlg.Vec3f.zero(), zlg.Vec3f.splat(1));
    try testing.expectEqual(null, zgm.Intersect3f.rayAABB(r, b, 0, std.math.inf(f32)));
}

test "Intersect.rayAABB from inside returns exit t" {
    const r = zgm.Ray3.init(zlg.Vec3.splat(0.5), zlg.Vec3{ .data = .{ 1, 0, 0 } });
    const b = zgm.AABB3.init(zlg.Vec3.zero(), zlg.Vec3.splat(1));
    const t = zgm.Intersect3.rayAABB(r, b, 0, std.math.inf(f64)) orelse return error.TestExpectedHit;
    try testing.expectApproxEqAbs(0.5, t, tol64);
}

test "Intersect.rayAABB respects t_max" {
    const r = zgm.Ray3.init(zlg.Vec3{ .data = .{ 0.5, 0.5, 5 } }, zlg.Vec3{ .data = .{ 0, 0, -1 } });
    const b = zgm.AABB3.init(zlg.Vec3.zero(), zlg.Vec3.splat(1));
    try testing.expectEqual(null, zgm.Intersect3.rayAABB(r, b, 0, 3.5));
}

test "Intersect.rayAABB axis-parallel ray on a face plane" {
    const b = zgm.AABB3.init(zlg.Vec3.zero(), zlg.Vec3.splat(1));
    // origin on the x = 0 plane, moving along z: grazes the face
    const graze = zgm.Ray3.init(zlg.Vec3{ .data = .{ 0, 0.5, 5 } }, zlg.Vec3{ .data = .{ 0, 0, -1 } });
    const t = zgm.Intersect3.rayAABB(graze, b, 0, std.math.inf(f64)) orelse return error.TestExpectedHit;
    try testing.expectApproxEqAbs(4.0, t, tol64);
    // just outside the x slab, parallel to it
    const miss = zgm.Ray3.init(zlg.Vec3{ .data = .{ -0.1, 0.5, 5 } }, zlg.Vec3{ .data = .{ 0, 0, -1 } });
    try testing.expectEqual(null, zgm.Intersect3.rayAABB(miss, b, 0, std.math.inf(f64)));
}

test "Intersect.rayAABB works in 2D" {
    const r = zgm.Ray2.init(zlg.Vec2{ .data = .{ -5, 1 } }, zlg.Vec2{ .data = .{ 1, 0 } });
    const b = zgm.AABB2.init(zlg.Vec2.zero(), zlg.Vec2.splat(2));
    const t = zgm.Intersect2.rayAABB(r, b, 0, std.math.inf(f64)) orelse return error.TestExpectedHit;
    try testing.expectApproxEqAbs(5.0, t, tol64);
}

test "Intersect.sphereSphere" {
    const I = zgm.Intersect3;
    const a = zgm.Sphere3.init(zlg.Vec3.zero(), 1);
    try testing.expect(I.sphereSphere(a, zgm.Sphere3.init(zlg.Vec3{ .data = .{ 1.5, 0, 0 } }, 1)));
    // touching counts as intersecting
    try testing.expect(I.sphereSphere(a, zgm.Sphere3.init(zlg.Vec3{ .data = .{ 0, 3, 0 } }, 2)));
    // one fully inside the other
    try testing.expect(I.sphereSphere(a, zgm.Sphere3.init(zlg.Vec3.splat(0.1), 0.2)));
    try testing.expect(!I.sphereSphere(a, zgm.Sphere3.init(zlg.Vec3{ .data = .{ 0, 0, -3.1 } }, 2)));
    // 2D circles
    const c = zgm.Sphere2f.init(zlg.Vec2f.zero(), 1);
    try testing.expect(!zgm.Intersect2f.sphereSphere(c, zgm.Sphere2f.init(zlg.Vec2f.splat(2), 1)));
}

test "Intersect.sphereAABB" {
    const I = zgm.Intersect3;
    const b = zgm.AABB3.init(zlg.Vec3.zero(), zlg.Vec3.splat(1));
    // center inside the box
    try testing.expect(I.sphereAABB(zgm.Sphere3.init(zlg.Vec3.splat(0.5), 0.1), b));
    // overlapping a face
    try testing.expect(I.sphereAABB(zgm.Sphere3.init(zlg.Vec3{ .data = .{ 1.5, 0.5, 0.5 } }, 0.6), b));
    // touching a face
    try testing.expect(I.sphereAABB(zgm.Sphere3.init(zlg.Vec3{ .data = .{ 0.5, 0.5, -1 } }, 1), b));
    // near a corner: within reach of each face plane but not of the corner
    try testing.expect(!I.sphereAABB(zgm.Sphere3.init(zlg.Vec3.splat(1.5), 0.8), b));
    try testing.expect(I.sphereAABB(zgm.Sphere3.init(zlg.Vec3.splat(1.5), 0.9), b));
    try testing.expect(!I.sphereAABB(zgm.Sphere3.init(zlg.Vec3{ .data = .{ 3, 0.5, 0.5 } }, 1), b));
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

    for (0..@TypeOf(expected).rows) |i| {
        for (0..@TypeOf(expected).cols) |j| {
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

    for (0..@TypeOf(expected).rows) |i| {
        for (0..@TypeOf(expected).cols) |j| {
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

// ---------------------------------------------------------------------------
// tier 2: vector helpers, TRS, normal matrix, 2D transforms, quaternion conversions
// ---------------------------------------------------------------------------

test "Vec.div and divAssign" {
    const a = zlg.Vec3{ .data = .{ 6, -4, 1 } };
    const b = zlg.Vec3{ .data = .{ 2, 8, -4 } };
    try expectVecApprox(zlg.Vec3{ .data = .{ 3, -0.5, -0.25 } }, a.div(b), 0);
    var c = a;
    c.divAssign(b);
    try expectVecApprox(a.div(b), c, 0);
}

test "Vec.project and reject" {
    const v = zlg.Vec3{ .data = .{ 3, 4, 5 } };
    const n = zlg.Vec3{ .data = .{ 0, 2, 0 } }; // not normalized on purpose
    try expectVecApprox(zlg.Vec3{ .data = .{ 0, 4, 0 } }, v.project(n), tol64);
    try expectVecApprox(zlg.Vec3{ .data = .{ 3, 0, 5 } }, v.reject(n), tol64);
    try expectVecApprox(v, v.project(n).add(v.reject(n)), tol64);
    const d = zlg.Vec3{ .data = .{ 1, -2, 0.5 } };
    try testing.expectApproxEqAbs(@as(f64, 0), v.reject(d).dot(d), tol64);
}

test "Vec.cross for 2D vectors is the perp dot product" {
    const a = zlg.Vec2f{ .data = .{ 1, 0 } };
    const b = zlg.Vec2f{ .data = .{ 0, 1 } };
    try testing.expectEqual(@as(f32, 1), a.cross(b)); // b counter-clockwise from a
    try testing.expectEqual(@as(f32, -1), b.cross(a));
    try testing.expectEqual(@as(f32, 0), a.cross(a));
    // matches the z of the 3D cross product
    const p = zlg.Vec2{ .data = .{ 2, -3 } };
    const q = zlg.Vec2{ .data = .{ 0.5, 4 } };
    try testing.expectEqual(p.extend(0).cross(q.extend(0)).z(), p.cross(q));
}

test "Vec component accessors" {
    const v = zlg.Vec4{ .data = .{ 1, 2, 3, 4 } };
    try testing.expectEqual(@as(f64, 1), v.x());
    try testing.expectEqual(@as(f64, 2), v.y());
    try testing.expectEqual(@as(f64, 3), v.z());
    try testing.expectEqual(@as(f64, 4), v.w());
    const v2 = zlg.Vec2f{ .data = .{ 5, 6 } };
    try testing.expectEqual(@as(f32, 6), v2.y());
}

test "Mat4.fromTRS matches T * R * S" {
    const trs = zlg.Mat4.TRS{
        .translation = .{ .data = .{ 1, -2, 3 } },
        .rotation = zlg.Quat.fromAxisAngle(.{ .data = .{ 0, 0.6, 0.8 } }, 0.9),
        .scale = .{ .data = .{ 2, 3, 0.5 } },
    };
    const expected = zlg.Mat4.translationVec3(trs.translation)
        .mul(zlg.Mat4.fromQuaternion(trs.rotation))
        .mul(zlg.Mat4.scalingVec3(trs.scale));
    try expectMatApprox(expected, zlg.Mat4.fromTRS(trs), tol64);
}

test "Mat4.decompose inverts fromTRS" {
    const rotations = [_]zlg.Quat{
        .identity(),
        zlg.Quat.fromAxisAngle(.{ .data = .{ 0, 0.6, 0.8 } }, 0.9),
        zlg.Quat.fromAxisAngle(x_axis, 3.0), // > 90°, w small
        zlg.Quat.fromEuler(.{ .data = .{ 2.5, -1.1, 0.4 } }, .zyx, .intrinsic),
    };
    for (rotations) |rot| {
        const trs = zlg.Mat4.TRS{
            .translation = .{ .data = .{ 1, -2, 3 } },
            .rotation = rot,
            .scale = .{ .data = .{ 2, 3, 0.5 } },
        };
        const out = zlg.Mat4.fromTRS(trs).decompose();
        try expectVecApprox(trs.translation, out.translation, tol64);
        try expectVecApprox(trs.scale, out.scale, tol64);
        try expectSameRotation(trs.rotation, out.rotation, 1e-12);
    }
}

test "Mat4.decompose of a mirroring transform gives a negative x scale" {
    const m = zlg.Mat4.fromQuaternion(zlg.Quat.fromAxisAngle(z_axis, 0.5)).mul(zlg.Mat4.scaling(1, -2, 3));
    const out = m.decompose();
    try testing.expect(out.scale.x() < 0);
    try testing.expect(out.rotation.isNormalized());
    // whatever the split, it rebuilds the same matrix
    try expectMatApprox(m, zlg.Mat4.fromTRS(out), tol64);
}

test "Mat.normalMatrix is the inverse transpose of the upper 3x3" {
    const m = zlg.Mat4.translation(4, 5, 6)
        .mul(zlg.Mat4.rotation(.{ .data = .{ 0, 0.6, 0.8 } }, 0.9))
        .mul(zlg.Mat4.scaling(2, 3, 0.5));
    const expected = (try m.resize(3, 3).inverse()).transpose();
    try expectMatApprox(expected, m.normalMatrix(), 1e-12);
    try expectMatApprox(expected, m.resize(3, 3).normalMatrix(), 1e-12);

    // a normal stays perpendicular to the surface under non-uniform scale
    const tangent = zlg.Vec3{ .data = .{ 1, -1, 0 } };
    const normal = zlg.Vec3{ .data = .{ 1, 1, 0 } };
    const t2 = m.transformDirection(tangent);
    try testing.expectApproxEqAbs(@as(f64, 0), t2.dot(m.normalMatrix().mulVec(normal)), 1e-12);
    try testing.expect(@abs(t2.dot(m.transformDirection(normal))) > 0.1); // the naive way is wrong

    // rotations: the normal matrix is the rotation itself
    const r = zlg.Mat3.rotation(z_axis, 0.3);
    try expectMatApprox(r, r.normalMatrix(), 1e-12);
}

test "Mat3 2D transforms" {
    const p = zlg.Vec3{ .data = .{ 1, 0, 1 } }; // 2D point (1, 0)
    try expectVecApprox(zlg.Vec3{ .data = .{ 0, 1, 1 } }, zlg.Mat3.rotation2d(pi / 2.0).mulVec(p), tol64);
    try expectVecApprox(zlg.Vec3{ .data = .{ 4, -2, 1 } }, zlg.Mat3.translation2d(3, -2).mulVec(p), 0);
    try expectVecApprox(zlg.Vec3{ .data = .{ 5, 0, 1 } }, zlg.Mat3.scaling2d(5, 7).mulVec(p), 0);
    // directions (w = 0) ignore translation
    const dir = zlg.Vec3{ .data = .{ 1, 2, 0 } };
    try expectVecApprox(dir, zlg.Mat3.translation2d(3, -2).mulVec(dir), 0);
    // T * R * S composes like in 3D
    const m = zlg.Mat3.translation2d(3, -2).mul(zlg.Mat3.rotation2d(pi / 2.0)).mul(zlg.Mat3.scaling2d(2, 2));
    try expectVecApprox(zlg.Vec3{ .data = .{ 3, 0, 1 } }, m.mulVec(p), tol64);
}

test "Mat2.rotation2d" {
    const r = zlg.Mat2f.rotation2d(pi / 2.0);
    try expectVecApprox(zlg.Vec2f{ .data = .{ 0, 1 } }, r.mulVec(.{ .data = .{ 1, 0 } }), tol32);
    try expectMatApprox(zlg.Mat2.rotation2d(0.4), zlg.Mat3.rotation2d(0.4).resize(2, 2), 0);
    // same as the 3D rotation about +z
    try expectMatApprox(zlg.Mat3.rotation(z_axis, 0.4).resize(2, 2), zlg.Mat2.rotation2d(0.4), tol64);
    try testing.expectApproxEqAbs(@as(f64, 1), zlg.Mat2.rotation2d(1.3).determinant(), tol64);
}

test "Quaternion.fromTo" {
    const cases = [_][2]zlg.Vec3{
        .{ x_axis, y_axis },
        .{ .{ .data = .{ 1, 2, 3 } }, .{ .data = .{ -3, 0.5, 2 } } }, // not normalized
        .{ x_axis, x_axis }, // same: identity
        .{ .{ .data = .{ 0.3, -0.2, 0.9 } }, .{ .data = .{ 0.6, -0.4, 1.8 } } }, // parallel, different length
        // opposite, including along every basis axis
        .{ x_axis, x_axis.neg() },
        .{ y_axis, y_axis.neg() },
        .{ z_axis, z_axis.neg() },
        .{ .{ .data = .{ 1, 2, 3 } }, .{ .data = .{ -2, -4, -6 } } },
    };
    for (cases) |cs| {
        const q = zlg.Quat.fromTo(cs[0], cs[1]);
        try testing.expect(q.isNormalized());
        try expectVecApprox(cs[1].normalize(), q.rotate(cs[0].normalize()), 1e-12);
    }
    try expectQuatApprox(zlg.Quat.identity(), zlg.Quat.fromTo(y_axis, y_axis), 0);
    // shortest arc: the axis is perpendicular to both
    try expectSameRotation(zlg.Quat.fromAxisAngle(z_axis, pi / 2.0), zlg.Quat.fromTo(x_axis, y_axis), tol64);
}

test "Quaternion.lookRotationRH and lookRotationLH" {
    const up = y_axis;
    const forwards = [_]zlg.Vec3{
        .{ .data = .{ 0, 0, -1 } },
        .{ .data = .{ 1, 0.5, -2 } },
        .{ .data = .{ -3, -1, 0.2 } },
    };
    for (forwards) |f| {
        const f_unit = f.normalize();
        const rh = zlg.Quat.lookRotationRH(f, up);
        try expectVecApprox(f_unit, rh.rotate(z_axis.neg()), 1e-12);
        const lh = zlg.Quat.lookRotationLH(f, up);
        try expectVecApprox(f_unit, lh.rotate(z_axis), 1e-12);

        // local +Y stays in the plane of up and forward, on the up side
        inline for (.{ rh, lh }) |q| {
            const y = q.rotate(y_axis);
            try testing.expectApproxEqAbs(@as(f64, 0), y.dot(f_unit), 1e-12);
            try testing.expectApproxEqAbs(@as(f64, 0), y.dot(f_unit.cross(up)), 1e-12);
            try testing.expect(y.dot(up) > 0);
        }

        // the conjugate is the rotation part of the matching view matrix
        const eye = zlg.Vec3{ .data = .{ 1, 2, 3 } };
        try expectMatApprox(zlg.Mat4.lookAtRH(eye, eye.add(f), up).resize(3, 3), zlg.Mat3.fromQuaternion(rh.conjugate()), 1e-12);
        try expectMatApprox(zlg.Mat4.lookAtLH(eye, eye.add(f), up).resize(3, 3), zlg.Mat3.fromQuaternion(lh.conjugate()), 1e-12);
    }
    // looking down the default forward is the identity
    try expectSameRotation(zlg.Quat.identity(), zlg.Quat.lookRotationRH(z_axis.neg(), up), tol64);
    try expectSameRotation(zlg.Quat.identity(), zlg.Quat.lookRotationLH(z_axis, up), tol64);
}

test "Quaternion.toAxisAngle" {
    const axis = zlg.Vec3{ .data = .{ 0, 0.6, 0.8 } };
    for ([_]f64{ 0.1, 1.0, 2.5, pi - 1e-3 }) |angle| {
        const aa = zlg.Quat.fromAxisAngle(axis, angle).toAxisAngle();
        try expectVecApprox(axis, aa.axis, 1e-12);
        try testing.expectApproxEqAbs(angle, aa.angle, 1e-12);
    }
    // angles above π come back as the shorter rotation the other way
    const aa = zlg.Quat.fromAxisAngle(axis, 4.0).toAxisAngle();
    try expectVecApprox(axis.neg(), aa.axis, 1e-12);
    try testing.expectApproxEqAbs(2 * pi - 4.0, aa.angle, 1e-12);
    // -q gives the same answer as q
    const q = zlg.Quat.fromAxisAngle(axis, 1.0);
    try expectVecApprox(q.toAxisAngle().axis, q.neg().toAxisAngle().axis, 1e-12);
    // identity
    const id = zlg.Quatf.identity().toAxisAngle();
    try testing.expectEqual(@as(f32, 0), id.angle);
    try testing.expect(id.axis.isNormalized());
}

test "Quaternion.toEuler recovers the angles for every order and frame" {
    const tait_bryan = [_]zlg.Vec3{
        .{ .data = .{ 0.5, -0.6, 0.7 } },
        .{ .data = .{ -2.9, 1.2, 3.0 } },
        .{ .data = .{ 0, 0, 0 } },
        .{ .data = .{ 1.0, 0, -1.0 } },
    };
    const proper_euler = [_]zlg.Vec3{
        .{ .data = .{ 0.5, 0.6, 0.7 } },
        .{ .data = .{ -2.9, 2.8, 3.0 } },
        .{ .data = .{ 1.0, 1.5, -1.0 } },
    };
    for (std.enums.values(zlg.EulerOrder)) |order| {
        for ([_]zlg.EulerFrame{ .intrinsic, .extrinsic }) |frame| {
            const set: []const zlg.Vec3 = if (order.isProperEuler()) &proper_euler else &tait_bryan;
            for (set) |angles| {
                const q = zlg.Quat.fromEuler(angles, order, frame);
                try expectVecApprox(angles, q.toEuler(order, frame), 1e-9);
                // f32 too
                const qf = zlg.Quatf.fromEuler(.{ .data = .{
                    @floatCast(angles.data[0]), @floatCast(angles.data[1]), @floatCast(angles.data[2]),
                } }, order, frame);
                try expectSameRotation(qf, zlg.Quatf.fromEuler(qf.toEuler(order, frame), order, frame), 1e-5);
            }
        }
    }
}

test "Quaternion.toEuler round-trips arbitrary rotations" {
    var prng = std.Random.DefaultPrng.init(0x5eed);
    const rand = prng.random();
    for (0..200) |_| {
        const q = zlg.Quat.init(rand.floatNorm(f64), rand.floatNorm(f64), rand.floatNorm(f64), rand.floatNorm(f64)).normalize();
        for (std.enums.values(zlg.EulerOrder)) |order| {
            for ([_]zlg.EulerFrame{ .intrinsic, .extrinsic }) |frame| {
                const angles = q.toEuler(order, frame);
                try expectSameRotation(q, zlg.Quat.fromEuler(angles, order, frame), 1e-9);
                // ranges
                try testing.expect(@abs(angles.data[0]) <= pi and @abs(angles.data[2]) <= pi);
                if (order.isProperEuler()) {
                    try testing.expect(angles.data[1] >= 0 and angles.data[1] <= pi);
                } else {
                    try testing.expect(@abs(angles.data[1]) <= pi / 2.0 + 1e-12);
                }
            }
        }
    }
}

test "Quaternion.toEuler in gimbal lock sets the third angle to 0" {
    for (std.enums.values(zlg.EulerOrder)) |order| {
        // the two ends of the middle angle's range
        const middles: [2]f64 = if (order.isProperEuler()) .{ 0, pi } else .{ pi / 2.0, -pi / 2.0 };
        for (middles) |middle| {
            for ([_]zlg.EulerFrame{ .intrinsic, .extrinsic }) |frame| {
                inline for (.{ f64, f32 }) |F| {
                    const Q = zlg.Quaternion(F);
                    const input = zlg.Vec(3, F){ .data = .{ 0.4, @floatCast(middle), 0.9 } };
                    const q = Q.fromEuler(input, order, frame);
                    const angles = q.toEuler(order, frame);
                    try testing.expectEqual(@as(F, 0), angles.data[2]);
                    const tol: f64 = if (F == f32) 1e-5 else 1e-12;
                    try expectSameRotation(q, Q.fromEuler(angles, order, frame), tol);
                }
            }
        }
    }
}
