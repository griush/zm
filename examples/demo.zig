//! zm demo: a tour of the library. Run with `zig build demo`.

const std = @import("std");
const zsl = @import("zsl");
const zlg = @import("zlg");
const zgm = @import("zgm");

const print = std.debug.print;
const pi = std.math.pi;

fn printVec(name: []const u8, v: anytype) void {
    print("  {s} = (", .{name});
    for (v.data, 0..) |x, i| {
        if (i != 0) print(", ", .{});
        print("{d:.4}", .{x});
    }
    print(")\n", .{});
}

fn printMat(name: []const u8, m: anytype) void {
    print("  {s} =\n", .{name});
    for (0..@TypeOf(m).rows) |i| {
        print("    [", .{});
        for (0..@TypeOf(m).cols) |j| {
            if (j != 0) print(", ", .{});
            print("{d:>8.4}", .{m.at(i, j)});
        }
        print(" ]\n", .{});
    }
}

fn printQuat(name: []const u8, q: anytype) void {
    print("  {s} = (w: {d:.4}, x: {d:.4}, y: {d:.4}, z: {d:.4})\n", .{ name, q.w, q.x, q.y, q.z });
}

pub fn main() !void {
    print("zm demo\n", .{});

    // -----------------------------------------------------------------------
    print("\n[easing and animations]\n", .{});
    inline for (.{ zsl.EaseType.linear, .ease_in, .ease_out, .ease_in_out }) |e| {
        print("  {s:<12}", .{@tagName(e)});
        for ([_]f32{ 0, 0.25, 0.5, 0.75, 1 }) |t| {
            const v: f32 = zsl.ease(@as(f32, 0), @as(f32, 100), t, e);
            print(" {d:>6.2}", .{v});
        }
        print("\n", .{});
    }
    print("  sigmoid(-2, 0, 2) = {d:.4}, {d:.4}, {d:.4}\n", .{ zsl.sigmoid(@as(f64, -2)), zsl.sigmoid(@as(f64, 0)), zsl.sigmoid(@as(f64, 2)) });

    // -----------------------------------------------------------------------
    print("\n[vectors]\n", .{});
    const v1 = zlg.Vec3f{ .data = .{ 1.0, 1.0, 0.0 } };
    printVec("v1", v1);
    print("  v1.len() = {d:.4}\n", .{v1.len()});
    printVec("v1.normalize()", v1.normalize());

    const right = zlg.Vec3{ .data = .{ 1.0, 0.0, 0.0 } };
    const up = zlg.Vec3{ .data = .{ 0.0, 1.0, 0.0 } };
    // same formula in RH and LH systems: x cross y = z in both
    printVec("right x up", right.cross(up));
    print("  angle(right, up) = {d:.4} rad\n", .{right.angle(up)});

    const incoming = zlg.Vec2{ .data = .{ 1, -1 } };
    const floor_normal = zlg.Vec2{ .data = .{ 0, 1 } };
    printVec("(1,-1) reflected off floor", incoming.reflect(floor_normal));
    printVec("lerp((0,0,0), (10,20,30), 0.25)", zlg.Vec3.zero().lerp(.{ .data = .{ 10, 20, 30 } }, 0.25));

    // vectors of any dimension, e.g. a state vector
    const state = zlg.Vec(6, f64){ .data = .{ 1, 2, 3, 0.1, 0.2, 0.3 } };
    print("  Vec(6, f64) state: |state| = {d:.4}\n", .{state.len()});

    // -----------------------------------------------------------------------
    print("\n[matrices]\n", .{});
    const a = zlg.Mat3.fromRows(.{
        .{ 4, -2, 1 },
        .{ -2, 4, -2 },
        .{ 1, -2, 4 },
    });
    printMat("A", a);
    print("  det(A) = {d:.4}, trace(A) = {d:.4}\n", .{ a.determinant(), a.trace() });

    // solve A x = b directly: LU factorization + substitution, no inverse needed
    const b = zlg.Vec3{ .data = .{ 11, -16, 17 } };
    const x = try a.solve(b);
    printVec("solution of A x = (11, -16, 17)", x);
    printVec("check A x", a.mulVec(x));

    // same A, several right-hand sides: factor once (O(n³)), then each solve is O(n²)
    const a_lu = try a.lu();
    for ([_]zlg.Vec3{ .{ .data = .{ 1, 0, 0 } }, .{ .data = .{ 3, 0, -3 } } }) |rhs| {
        printVec("LU.solve", a_lu.solve(rhs));
    }
    print("  LU.determinant = {d:.4} (same as det(A))\n", .{a_lu.determinant()});

    const singular = zlg.Mat2.fromRows(.{ .{ 1, 2 }, .{ 2, 4 } });
    if (singular.solve(b.resize(2))) |_| {} else |err| print("  solve with a singular matrix -> error.{s}\n", .{@errorName(err)});
    if (singular.inverse()) |_| {} else |err| print("  inverse of a singular matrix -> error.{s}\n", .{@errorName(err)});

    // any size: from 6x6 up, determinant and inverse use LU (O(n³) instead of O(n!))
    var big = zlg.Mat(10, 10, f64).identity();
    for (0..10) |i| for (0..10) |j| {
        big.data[j][i] += 1.0 / @as(f64, @floatFromInt(i + j + 2));
    };
    const big_inv = try big.inverse();
    print("  10x10: det = {d:.6}, |A A^-1 - I| < 1e-12: {}\n", .{
        big.determinant(),
        big.mul(big_inv).approxEql(zlg.Mat(10, 10, f64).identity(), 1e-12),
    });

    // non-square matrices
    const m23 = zlg.Mat(2, 3, f64).fromRows(.{ .{ 1, 2, 3 }, .{ 4, 5, 6 } });
    printMat("M (2x3) * M^T", m23.mul(m23.transpose()));

    // 3D transforms: model = T * R * S
    const translation = zlg.Mat4.translation(10, 0, 0);
    const rotation = zlg.Mat4.rotation(up, pi / 2.0);
    const scaling = zlg.Mat4.scaling(2, 2, 2);
    const model = translation.mul(rotation).mul(scaling);
    printMat("model = T(10,0,0) * Ry(90deg) * S(2)", model);
    printVec("model * (1, 0, 0)", model.transformPoint(.{ .data = .{ 1, 0, 0 } }));
    printVec("inverse(model) * model * (1,2,3)", model.fastInverse().mul(model).transformPoint(.{ .data = .{ 1, 2, 3 } }));

    // camera
    const eye = zlg.Vec3{ .data = .{ 0, 2, 5 } };
    const target = zlg.Vec3.zero();
    const view = zlg.Mat4.lookAtRH(eye, target, up);
    const proj = zlg.Mat4.perspectiveRH(pi / 3.0, 16.0 / 9.0, 0.1, 100, .zero_to_one);
    const view_proj = proj.mul(view);
    printVec("origin in NDC (perspective, Vulkan/D3D depth)", view_proj.projectPoint(target));
    const ortho = zlg.Mat4.orthographicRH(-10, 10, -10, 10, 0.1, 100, .minus_one_to_one);
    printVec("(5,5,-50) in NDC (orthographic, OpenGL depth)", ortho.projectPoint(.{ .data = .{ 5, 5, -50 } }));

    // depth precision: NDC z of points at increasing distance, near = 0.1, far = 1000
    print("  NDC depth by distance (near 0.1, far 1000; reversed-Z uses an infinite far plane):\n", .{});
    print("    {s:>8} {s:>12} {s:>12} {s:>12}\n", .{ "dist", "-1..1", "0..1", "1..0 inf" });
    const p_gl = zlg.Mat4.perspectiveRH(pi / 3.0, 1, 0.1, 1000, .minus_one_to_one);
    const p_vk = zlg.Mat4.perspectiveRH(pi / 3.0, 1, 0.1, 1000, .zero_to_one);
    const p_rev = zlg.Mat4.perspectiveRH(pi / 3.0, 1, 0.1, std.math.inf(f64), .one_to_zero);
    for ([_]f64{ 0.1, 0.2, 1, 10, 100, 1000 }) |dist| {
        const pt = zlg.Vec3{ .data = .{ 0, 0, -dist } };
        print("    {d:>8.1} {d:>12.6} {d:>12.6} {d:>12.6}\n", .{
            dist,
            p_gl.projectPoint(pt).data[2],
            p_vk.projectPoint(pt).data[2],
            p_rev.projectPoint(pt).data[2],
        });
    }

    // -----------------------------------------------------------------------
    print("\n[quaternions]\n", .{});
    const q_yaw = zlg.Quat.fromAxisAngle(up, pi / 2.0);
    printQuat("90deg about +Y", q_yaw);
    const q_yaw_mat = zlg.Mat3.fromQuaternion(q_yaw);
    printMat("as rotation matrix", q_yaw_mat);
    printVec("rotate (1,0,0)", q_yaw_mat.mulVec(right));

    // aerospace yaw, pitch, roll: intrinsic z-y-x, angles in sequence order
    const ypr = zlg.Vec3{ .data = .{ 0.3, 0.2, 0.1 } };
    const q_euler = zlg.Quat.fromEuler(ypr, .zyx, .intrinsic);
    printQuat("yaw 0.3, pitch 0.2, roll 0.1 (zyx intrinsic)", q_euler);
    // the same rotation as extrinsic x-y-z with the angles reversed
    printQuat("roll, pitch, yaw (xyz extrinsic)", zlg.Quat.fromEuler(.{ .data = .{ 0.1, 0.2, 0.3 } }, .xyz, .extrinsic));
    // proper Euler angles, as used in rigid-body mechanics (precession, nutation, spin)
    printQuat("zxz (0.5, 0.4, 0.3)", zlg.Quat.fromEuler(.{ .data = .{ 0.5, 0.4, 0.3 } }, .zxz, .intrinsic));
    printQuat("q * q^-1", q_euler.mul(q_euler.inverse()));

    // JPL / Shuster quaternion [q1, q2, q3, q4] (scalar last, flipped product), as in
    // spacecraft attitude software: a frame turned +90deg about z. fromJpl gives the
    // quaternion with the same matrix C(q), so rotate maps world coordinates to the frame.
    const h = @sqrt(0.5);
    const q_jpl = zlg.Quat.fromJpl(.{ 0, 0, h, h });
    printQuat("fromJpl [0, 0, sin45, cos45]", q_jpl);
    printVec("world x in the turned frame", q_jpl.rotate(right));

    const q_from_mat = zlg.Quat.fromMat4(rotation);
    printQuat("from Ry(90deg) matrix", q_from_mat);

    print("  slerp(identity -> 90deg about +Y):\n", .{});
    for ([_]f64{ 0, 0.25, 0.5, 0.75, 1 }) |t| {
        const q = zlg.Quat.identity().slerp(q_yaw, t);
        const angle = 2 * std.math.acos(q.w) * 180 / pi;
        print("    t = {d:.2} -> {d:>6.2} deg\n", .{ t, angle });
    }

    // -----------------------------------------------------------------------
    print("\n[ray]\n", .{});
    const r = zgm.Ray3.init(.{ .data = .{ 0, 1, 0 } }, (zlg.Vec3{ .data = .{ 1, 0, 1 } }).normalize());
    printVec("ray origin", r.origin);
    printVec("ray direction", r.direction);
    for ([_]f64{ 0, 1, 2.5 }) |t| {
        print("  ray.at({d:.1})", .{t});
        printVec("", r.at(t));
    }

    // -----------------------------------------------------------------------
    print("\n[aabb]\n", .{});
    const box = zgm.AABB3.init(zlg.Vec3.zero(), zlg.Vec3.splat(2));
    const other = zgm.AABB3.init(zlg.Vec3.splat(1), zlg.Vec3.splat(3));
    const far_box = zgm.AABB3.init(zlg.Vec3.splat(5), zlg.Vec3.splat(6));
    printVec("box.center()", box.center());
    printVec("box.size()", box.size());
    print("  box intersects other: {}\n", .{zgm.Intersect3.aabbAABB(box, other)});
    print("  box intersects far_box: {}\n", .{zgm.Intersect3.aabbAABB(box, far_box)});
    print("  box contains (1,1,1): {}\n", .{box.containsPoint(zlg.Vec3.splat(1))});
    print("  box contains (3,1,1): {}\n", .{box.containsPoint(.{ .data = .{ 3, 1, 1 } })});
    print("  box contains [0.5, 1.5]^3: {}\n", .{box.containsAABB(.init(zlg.Vec3.splat(0.5), zlg.Vec3.splat(1.5)))});

    // the ray from above, sampled until it leaves the box
    var t: f64 = 0;
    while (box.containsPoint(r.at(t))) : (t += 0.1) {}
    print("  ray leaves the box near t = {d:.1}\n", .{t});

    // bounding boxes of any dimension
    const rect = zgm.shapes.AABB(2, f32).init(.{ .data = .{ 0, 0 } }, .{ .data = .{ 4, 3 } });
    printVec("2D rect size", rect.size());
}
