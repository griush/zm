//! zm benchmarks.
//!
//! Run with `zig build benchmark` (always built with ReleaseFast).
//!
//! Every benchmark cycles through a pool of random inputs so the compiler
//! cannot constant-fold the work, and feeds each result to
//! `doNotOptimizeAway` so it cannot be removed. Each case is run several
//! times and the fastest run is reported, which is the most stable figure
//! on a noisy machine.

const std = @import("std");
const zsl = @import("zsl");
const zlg = @import("zlg");
const zgm = @import("zgm");

const Io = std.Io;

/// Number of distinct random inputs per type. Power of two so the index wrap is a mask.
/// Small enough to stay in L1/L2: these benchmarks measure compute, not memory.
const pool_size = 1024;
/// Operations per timed run.
const iterations = 1 << 21;
/// Timed runs per benchmark (best is reported).
const runs = 7;
/// Number of points for the streaming (memory-bound) benchmarks.
const batch_size = 1 << 20;

fn Pool(comptime T: type) type {
    return struct {
        vec2: [pool_size]zlg.Vec(2, T),
        vec3: [pool_size]zlg.Vec(3, T),
        /// unit vectors, for rotation axes
        unit3: [pool_size]zlg.Vec(3, T),
        vec4: [pool_size]zlg.Vec(4, T),
        mat3: [pool_size]zlg.Mat(3, 3, T),
        mat4: [pool_size]zlg.Mat(4, 4, T),
        mat8: [pool_size]zlg.Mat(8, 8, T),
        mat16: [pool_size]zlg.Mat(16, 16, T),
        /// LU factorizations of `mat4`, `mat8` and `mat16`, for the prefactored solves
        lu4: [pool_size]zlg.Mat(4, 4, T).LU,
        lu8: [pool_size]zlg.Mat(8, 8, T).LU,
        lu16: [pool_size]zlg.Mat(16, 16, T).LU,
        vec8: [pool_size]zlg.Vec(8, T),
        vec16: [pool_size]zlg.Vec(16, T),
        quat: [pool_size]zlg.Quaternion(T),
        scalar: [pool_size]T,
        aabb: [pool_size]zgm.shapes.AABB(3, T),
        ray: [pool_size]zgm.Ray(3, T),
        sphere: [pool_size]zgm.shapes.Sphere(3, T),

        const Self = @This();

        fn fill(self: *Self, rand: std.Random) void {
            for (0..pool_size) |i| {
                inline for (0..2) |k| self.vec2[i].data[k] = num(rand);
                inline for (0..3) |k| self.vec3[i].data[k] = num(rand);
                self.unit3[i] = self.vec3[i].normalize();
                inline for (0..4) |k| self.vec4[i].data[k] = num(rand);
                inline for (0..3) |r| inline for (0..3) |c| {
                    self.mat3[i].data[c][r] = num(rand);
                };
                inline for (0..4) |r| inline for (0..4) |c| {
                    self.mat4[i].data[c][r] = num(rand);
                };
                // make the 4x4 matrices diagonally dominant so they are invertible
                inline for (0..4) |d| self.mat4[i].data[d][d] += 8;

                inline for (0..8) |r| inline for (0..8) |c| {
                    self.mat8[i].data[c][r] = num(rand);
                };
                inline for (0..16) |r| inline for (0..16) |c| {
                    self.mat16[i].data[c][r] = num(rand);
                };
                // diagonally dominant too, so they are invertible and well conditioned
                inline for (0..8) |d| self.mat8[i].data[d][d] += 16;
                inline for (0..16) |d| self.mat16[i].data[d][d] += 32;
                inline for (0..8) |k| self.vec8[i].data[k] = num(rand);
                inline for (0..16) |k| self.vec16[i].data[k] = num(rand);
                self.lu4[i] = self.mat4[i].lu() catch unreachable;
                self.lu8[i] = self.mat8[i].lu() catch unreachable;
                self.lu16[i] = self.mat16[i].lu() catch unreachable;

                self.quat[i] = zlg.Quaternion(T).init(num(rand), num(rand), num(rand), num(rand)).normalize();
                self.scalar[i] = rand.float(T);
                const lo = zlg.Vec(3, T){ .data = .{ num(rand), num(rand), num(rand) } };
                self.aabb[i] = .init(lo, lo.add(zlg.Vec(3, T).splat(rand.float(T))));
                // origins in [-1, 1)^3 with unit directions, against shapes in the same
                // region: a mix of hits and misses, so the branches stay unpredictable
                const dir = zlg.Vec(3, T){ .data = .{ num(rand), num(rand), num(rand) } };
                self.ray[i] = .init(
                    .{ .data = .{ num(rand), num(rand), num(rand) } },
                    dir.normalize(),
                );
                self.sphere[i] = .init(
                    .{ .data = .{ num(rand), num(rand), num(rand) } },
                    rand.float(T) * 0.5,
                );
            }
        }

        /// uniform in [-1, 1)
        fn num(rand: std.Random) T {
            return rand.float(T) * 2 - 1;
        }
    };
}

const Result = struct {
    best_ns: u64,
};

/// Runs `op(pool, i)` for `iters` different indices, `runs` times, and returns the best time.
fn measure(io: Io, pool: anytype, iters: usize, comptime op: anytype) Result {
    var best: u64 = std.math.maxInt(u64);
    // warm-up (caches, branch predictors, CPU frequency)
    for (0..iters / 8) |k| std.mem.doNotOptimizeAway(op(pool, k & (pool_size - 1)));

    for (0..runs) |_| {
        const start = Io.Clock.awake.now(io);
        for (0..iters) |k| {
            std.mem.doNotOptimizeAway(op(pool, k & (pool_size - 1)));
        }
        const end = Io.Clock.awake.now(io);
        const ns: u64 = @intCast(start.durationTo(end).nanoseconds);
        best = @min(best, ns);
    }
    return .{ .best_ns = best };
}

fn report(out: *Io.Writer, name: []const u8, ops: u64, r: Result) !void {
    const ns_per_op = @as(f64, @floatFromInt(r.best_ns)) / @as(f64, @floatFromInt(ops));
    const mops = 1e3 / ns_per_op;
    try out.print("  {s:<34} {d:>9.2} ns/op {d:>10.1} Mop/s\n", .{ name, ns_per_op, mops });
}

/// All per-operation benchmarks, instantiated for `T`.
fn Ops(comptime T: type) type {
    const P = Pool(T);
    const V3 = zlg.Vec(3, T);
    const M4 = zlg.Mat(4, 4, T);
    const M8 = zlg.Mat(8, 8, T);
    const M16 = zlg.Mat(16, 16, T);
    const Q = zlg.Quaternion(T);
    const nxt = struct {
        inline fn j(i: usize) usize {
            return (i + 1) & (pool_size - 1);
        }
    }.j;

    return struct {
        // vectors
        fn vec3Add(p: *const P, i: usize) V3 {
            return p.vec3[i].add(p.vec3[nxt(i)]);
        }
        fn vec3Dot(p: *const P, i: usize) T {
            return p.vec3[i].dot(p.vec3[nxt(i)]);
        }
        fn vec4Dot(p: *const P, i: usize) T {
            return p.vec4[i].dot(p.vec4[nxt(i)]);
        }
        fn vec3Cross(p: *const P, i: usize) V3 {
            return p.vec3[i].cross(p.vec3[nxt(i)]);
        }
        fn vec3Normalize(p: *const P, i: usize) V3 {
            return p.vec3[i].normalize();
        }
        fn vec3Len(p: *const P, i: usize) T {
            return p.vec3[i].len();
        }
        fn vec3Distance(p: *const P, i: usize) T {
            return p.vec3[i].distance(p.vec3[nxt(i)]);
        }
        fn vec3Lerp(p: *const P, i: usize) V3 {
            return p.vec3[i].lerp(p.vec3[nxt(i)], p.scalar[i]);
        }
        fn vec3Reflect(p: *const P, i: usize) V3 {
            return p.vec3[i].reflect(p.vec3[nxt(i)]);
        }
        fn vec3Angle(p: *const P, i: usize) T {
            return p.vec3[i].angle(p.vec3[nxt(i)]);
        }

        // matrices
        fn mat4Multiply(p: *const P, i: usize) M4 {
            return p.mat4[i].mul(p.mat4[nxt(i)]);
        }
        fn mat4MultiplyVec(p: *const P, i: usize) zlg.Vec(4, T) {
            return p.mat4[i].mulVec(p.vec4[i]);
        }
        fn mat4TransformPoint(p: *const P, i: usize) V3 {
            return p.mat4[i].transformPoint(p.vec3[i]);
        }
        fn mat3MultiplyVec(p: *const P, i: usize) V3 {
            return p.mat3[i].mulVec(p.vec3[i]);
        }
        fn mat4Transpose(p: *const P, i: usize) M4 {
            return p.mat4[i].transpose();
        }
        fn mat4TransposeInto(p: *const P, i: usize) *const M4 {
            const out = &transpose_into_out4[i & 1];
            p.mat4[i].transposeInto(out);
            return out;
        }
        var transpose_into_out4: [2]M4 = undefined;
        fn mat3Determinant(p: *const P, i: usize) T {
            return p.mat3[i].determinant();
        }
        fn mat4Determinant(p: *const P, i: usize) T {
            return p.mat4[i].determinant();
        }
        fn mat4Inverse(p: *const P, i: usize) M4 {
            return p.mat4[i].inverse() catch M4.identity();
        }
        fn mat4FastInverse(p: *const P, i: usize) M4 {
            return p.mat4[i].fastInverse();
        }
        fn mat4Rotation(p: *const P, i: usize) M4 {
            return M4.rotation(p.unit3[i], p.scalar[i]);
        }
        fn mat4FromQuaternion(p: *const P, i: usize) M4 {
            return M4.fromQuaternion(p.quat[i]);
        }
        fn mat4LookAtRH(p: *const P, i: usize) M4 {
            const up = V3{ .data = .{ 0, 1, 0 } };
            return M4.lookAtRH(p.vec3[i], p.vec3[nxt(i)], up);
        }
        fn mat4PerspectiveRH(p: *const P, i: usize) M4 {
            return M4.perspectiveRH(0.5 + p.scalar[i], 16.0 / 9.0, 0.1, 100, .zero_to_one);
        }
        fn mat4Trs(p: *const P, i: usize) M4 {
            // typical game/scene-graph model matrix: T * R * S
            return M4.translationVec3(p.vec3[i])
                .mul(M4.fromQuaternion(p.quat[i]))
                .mul(M4.scalingVec3(p.vec3[nxt(i)]));
        }
        fn mat4Solve(p: *const P, i: usize) zlg.Vec(4, T) {
            return p.mat4[i].solve(p.vec4[i]) catch p.vec4[i];
        }
        fn mat4LuSolve(p: *const P, i: usize) zlg.Vec(4, T) {
            return p.lu4[i].solve(p.vec4[i]);
        }
        fn mat8Determinant(p: *const P, i: usize) T {
            return p.mat8[i].determinant();
        }
        fn mat8Inverse(p: *const P, i: usize) M8 {
            return p.mat8[i].inverse() catch M8.identity();
        }
        fn mat8Lu(p: *const P, i: usize) M8.LU {
            return p.mat8[i].lu() catch p.lu8[i];
        }
        fn mat8Solve(p: *const P, i: usize) zlg.Vec(8, T) {
            return p.mat8[i].solve(p.vec8[i]) catch p.vec8[i];
        }
        fn mat8LuSolve(p: *const P, i: usize) zlg.Vec(8, T) {
            return p.lu8[i].solve(p.vec8[i]);
        }
        fn mat16Determinant(p: *const P, i: usize) T {
            return p.mat16[i].determinant();
        }
        fn mat16Inverse(p: *const P, i: usize) M16 {
            return p.mat16[i].inverse() catch M16.identity();
        }
        fn mat16Solve(p: *const P, i: usize) zlg.Vec(16, T) {
            return p.mat16[i].solve(p.vec16[i]) catch p.vec16[i];
        }
        fn mat16LuSolve(p: *const P, i: usize) zlg.Vec(16, T) {
            return p.lu16[i].solve(p.vec16[i]);
        }
        fn mat16Multiply(p: *const P, i: usize) M16 {
            return p.mat16[i].mul(p.mat16[nxt(i)]);
        }
        /// `mulInto` writes to `out`; returning a pointer to it (not a copy)
        /// keeps the stores from being optimized away without measuring a copy.
        fn mat16MultiplyInto(p: *const P, i: usize) *const M16 {
            const out = &mul_into_out[i & 1];
            p.mat16[i].mulInto(&p.mat16[nxt(i)], out);
            return out;
        }
        var mul_into_out: [2]M16 = undefined;
        fn mat16Transpose(p: *const P, i: usize) M16 {
            return p.mat16[i].transpose();
        }
        fn mat16TransposeInto(p: *const P, i: usize) *const M16 {
            const out = &transpose_into_out16[i & 1];
            p.mat16[i].transposeInto(out);
            return out;
        }
        var transpose_into_out16: [2]M16 = undefined;

        // quaternions
        fn quatMultiply(p: *const P, i: usize) Q {
            return p.quat[i].mul(p.quat[nxt(i)]);
        }
        fn quatSlerp(p: *const P, i: usize) Q {
            return p.quat[i].slerp(p.quat[nxt(i)], p.scalar[i]);
        }
        fn quatFromAxisAngle(p: *const P, i: usize) Q {
            return Q.fromAxisAngle(p.unit3[i], p.scalar[i]);
        }
        fn quatFromEuler(p: *const P, i: usize) Q {
            return Q.fromEuler(p.vec3[i], .zyx, .intrinsic);
        }
        fn quatFromMat4(p: *const P, i: usize) Q {
            return Q.fromMat4(p.mat4[i]);
        }
        fn quatRotate(p: *const P, i: usize) V3 {
            return p.quat[i].rotate(p.vec3[i]);
        }
        fn quatInverse(p: *const P, i: usize) Q {
            return p.quat[i].inverse();
        }

        // geometry
        fn rayAt(p: *const P, i: usize) V3 {
            return zgm.Ray(3, T).init(p.vec3[i], p.vec3[nxt(i)]).at(p.scalar[i]);
        }
        fn aabbAABB(p: *const P, i: usize) bool {
            return zgm.Intersect(3, T).aabbAABB(p.aabb[i], p.aabb[nxt(i)]);
        }
        fn aabbContainsPoint(p: *const P, i: usize) bool {
            return p.aabb[i].containsPoint(p.vec3[i]);
        }
        fn raySphere(p: *const P, i: usize) ?T {
            return zgm.Intersect(3, T).raySphere(p.ray[i], p.sphere[i], 0, std.math.inf(T));
        }
        fn rayAABB(p: *const P, i: usize) ?T {
            return zgm.Intersect(3, T).rayAABB(p.ray[i], p.aabb[i], 0, std.math.inf(T));
        }
        fn sphereSphere(p: *const P, i: usize) bool {
            return zgm.Intersect(3, T).sphereSphere(p.sphere[i], p.sphere[nxt(i)]);
        }
        fn sphereAABB(p: *const P, i: usize) bool {
            return zgm.Intersect(3, T).sphereAABB(p.sphere[i], p.aabb[i]);
        }

        // scalar helpers
        fn ease(p: *const P, i: usize) T {
            return zsl.ease(@as(T, 0), @as(T, 1), p.scalar[i], .ease_in_out);
        }
        fn sigmoid(p: *const P, i: usize) T {
            return zsl.sigmoid(p.scalar[i]);
        }
    };
}

const sections = .{
    .{ "vectors", .{
        .{ "Vec3.add", "vec3Add" },
        .{ "Vec3.dot", "vec3Dot" },
        .{ "Vec4.dot", "vec4Dot" },
        .{ "Vec3.cross", "vec3Cross" },
        .{ "Vec3.len", "vec3Len" },
        .{ "Vec3.normalize", "vec3Normalize" },
        .{ "Vec3.distance", "vec3Distance" },
        .{ "Vec3.lerp", "vec3Lerp" },
        .{ "Vec3.reflect", "vec3Reflect" },
        .{ "Vec3.angle", "vec3Angle" },
    } },
    .{ "matrices", .{
        .{ "Mat4.mul", "mat4Multiply" },
        .{ "Mat4.mulVec", "mat4MultiplyVec" },
        .{ "Mat4.transformPoint", "mat4TransformPoint" },
        .{ "Mat3.mulVec", "mat3MultiplyVec" },
        .{ "Mat4.transpose", "mat4Transpose" },
        .{ "Mat4.transposeInto", "mat4TransposeInto" },
        .{ "Mat3.determinant", "mat3Determinant" },
        .{ "Mat4.determinant", "mat4Determinant" },
        .{ "Mat4.inverse (generic)", "mat4Inverse" },
        .{ "Mat4.fastInverse", "mat4FastInverse" },
        .{ "Mat4.rotation", "mat4Rotation" },
        .{ "Mat4.fromQuaternion", "mat4FromQuaternion" },
        .{ "Mat4.lookAtRH", "mat4LookAtRH" },
        .{ "Mat4.perspectiveRH", "mat4PerspectiveRH" },
        .{ "Mat4 T*R*S model matrix", "mat4Trs" },
        .{ "Mat16.mul", "mat16Multiply" },
        .{ "Mat16.mulInto", "mat16MultiplyInto" },
        .{ "Mat16.transpose", "mat16Transpose" },
        .{ "Mat16.transposeInto", "mat16TransposeInto" },
    } },
    // heavier ops: third field is the number of operations per run
    .{ "linear systems (LU)", .{
        .{ "Mat4.solve (factor + solve)", "mat4Solve" },
        .{ "Mat4 LU.solve (prefactored)", "mat4LuSolve" },
        .{ "Mat8.determinant (LU)", "mat8Determinant", 1 << 18 },
        .{ "Mat8.inverse (LU)", "mat8Inverse", 1 << 16 },
        .{ "Mat8.lu", "mat8Lu", 1 << 18 },
        .{ "Mat8.solve (factor + solve)", "mat8Solve", 1 << 18 },
        .{ "Mat8 LU.solve (prefactored)", "mat8LuSolve" },
        .{ "Mat16.determinant (LU)", "mat16Determinant", 1 << 16 },
        .{ "Mat16.inverse (LU)", "mat16Inverse", 1 << 14 },
        .{ "Mat16.solve (factor + solve)", "mat16Solve", 1 << 16 },
        .{ "Mat16 LU.solve (prefactored)", "mat16LuSolve", 1 << 18 },
    } },
    .{ "quaternions", .{
        .{ "Quaternion.mul", "quatMultiply" },
        .{ "Quaternion.slerp", "quatSlerp" },
        .{ "Quaternion.inverse", "quatInverse" },
        .{ "Quaternion.rotate", "quatRotate" },
        .{ "Quaternion.fromAxisAngle", "quatFromAxisAngle" },
        .{ "Quaternion.fromEuler", "quatFromEuler" },
        .{ "Quaternion.fromMat4", "quatFromMat4" },
    } },
    .{ "geometry", .{
        .{ "Ray.at", "rayAt" },
        .{ "Intersect.aabbAABB", "aabbAABB" },
        .{ "Intersect.raySphere", "raySphere" },
        .{ "Intersect.rayAABB", "rayAABB" },
        .{ "Intersect.sphereSphere", "sphereSphere" },
        .{ "Intersect.sphereAABB", "sphereAABB" },
        .{ "AABB.containsPoint", "aabbContainsPoint" },
    } },
    .{ "scalar", .{
        .{ "ease (ease_in_out)", "ease" },
        .{ "sigmoid", "sigmoid" },
    } },
};

fn runOps(comptime T: type, io: Io, out: *Io.Writer, pool: *const Pool(T)) !void {
    const O = Ops(T);
    try out.print("\n== {s} ==\n", .{@typeName(T)});
    inline for (sections) |section| {
        try out.print(" {s}\n", .{section[0]});
        inline for (section[1]) |case| {
            const iters = if (case.len > 2) case[2] else iterations;
            const r = measure(io, pool, iters, @field(O, case[1]));
            try report(out, case[0], iters, r);
        }
        try out.flush();
    }
}

/// Memory-bound streaming kernels over large arrays: closer to what a physics
/// step, particle system, or mesh transform does every frame.
fn runBatch(comptime T: type, io: Io, out: *Io.Writer, gpa: std.mem.Allocator, rand: std.Random) !void {
    const V3 = zlg.Vec(3, T);
    const M4 = zlg.Mat(4, 4, T);

    const src = try gpa.alloc(V3, batch_size);
    defer gpa.free(src);
    const dst = try gpa.alloc(V3, batch_size);
    defer gpa.free(dst);
    for (src) |*p| p.* = .{ .data = .{ rand.float(T), rand.float(T), rand.float(T) } };

    const m = M4.translation(1, 2, 3)
        .mul(M4.rotation((V3{ .data = .{ 1, 1, 0 } }).normalize(), 0.3))
        .mul(M4.scaling(2, 2, 2));

    try out.print(" batch ({d} points, {d} KiB per array)\n", .{ batch_size, batch_size * @sizeOf(V3) / 1024 });

    // transform points by an affine 4x4 matrix
    {
        var best: u64 = std.math.maxInt(u64);
        for (0..runs) |_| {
            const start = Io.Clock.awake.now(io);
            for (src, dst) |p, *d| d.* = m.transformPoint(p);
            std.mem.doNotOptimizeAway(dst.ptr);
            best = @min(best, @as(u64, @intCast(start.durationTo(Io.Clock.awake.now(io)).nanoseconds)));
        }
        try report(out, "Mat4 transformPoint", batch_size, .{ .best_ns = best });
    }

    // rotate points by a unit quaternion
    {
        const q = zlg.Quaternion(T).fromAxisAngle((V3{ .data = .{ 1, 1, 0 } }).normalize(), 0.3);
        var best: u64 = std.math.maxInt(u64);
        for (0..runs) |_| {
            const start = Io.Clock.awake.now(io);
            for (src, dst) |p, *d| d.* = q.rotate(p);
            std.mem.doNotOptimizeAway(dst.ptr);
            best = @min(best, @as(u64, @intCast(start.durationTo(Io.Clock.awake.now(io)).nanoseconds)));
        }
        try report(out, "Quaternion.rotate", batch_size, .{ .best_ns = best });
    }

    // axpy-style update: x += v * dt (explicit Euler integration step)
    {
        var best: u64 = std.math.maxInt(u64);
        const dt: T = 1.0 / 60.0;
        for (0..runs) |_| {
            const start = Io.Clock.awake.now(io);
            for (dst, src) |*x, v| x.addAssign(v.scale(dt));
            std.mem.doNotOptimizeAway(dst.ptr);
            best = @min(best, @as(u64, @intCast(start.durationTo(Io.Clock.awake.now(io)).nanoseconds)));
        }
        try report(out, "Vec3 x += v*dt (Euler step)", batch_size, .{ .best_ns = best });
    }

    // reduction: sum of squared lengths
    {
        var best: u64 = std.math.maxInt(u64);
        for (0..runs) |_| {
            const start = Io.Clock.awake.now(io);
            var acc: T = 0;
            for (src) |p| acc += p.lenSq();
            std.mem.doNotOptimizeAway(acc);
            best = @min(best, @as(u64, @intCast(start.durationTo(Io.Clock.awake.now(io)).nanoseconds)));
        }
        try report(out, "Vec3 sum of lenSq (reduction)", batch_size, .{ .best_ns = best });
    }
    try out.flush();
}

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const gpa = init.gpa;

    var buf: [4096]u8 = undefined;
    var stdout = Io.File.stdout().writer(io, &buf);
    const out = &stdout.interface;

    try out.print("zm - Benchmarks\n", .{});
    try out.print("  {d} ops per run, best of {d} runs, ReleaseFast\n", .{ iterations, runs });
    try out.flush();

    var prng = std.Random.DefaultPrng.init(0x5eed);
    const rand = prng.random();

    const pool32 = try gpa.create(Pool(f32));
    defer gpa.destroy(pool32);
    pool32.fill(rand);
    const pool64 = try gpa.create(Pool(f64));
    defer gpa.destroy(pool64);
    pool64.fill(rand);

    try runOps(f32, io, out, pool32);
    try runBatch(f32, io, out, gpa, rand);
    try runOps(f64, io, out, pool64);
    try runBatch(f64, io, out, gpa, rand);
}
