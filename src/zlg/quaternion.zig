const std = @import("std");

const vec = @import("vec.zig");
const mat = @import("matrix.zig");
const euler = @import("euler.zig");

const EulerOrder = euler.EulerOrder;
const EulerFrame = euler.EulerFrame;

/// Rotation quaternion `w + xi + yj + zk` (Hamilton convention).
///
/// Memory layout is `x, y, z, w`, the order used by glTF, GPU buffers and most
/// engines, so arrays of quaternions can be uploaded without conversion.
/// `init` still takes `w` first, like Eigen and GLM.
///
/// Rotations follow the same convention as `Mat.rotation`: the math is the
/// same in right- and left-handed coordinate systems.
///
/// JPL / Shuster quaternions (common in spacecraft attitude software) store
/// the scalar last, `[q1, q2, q3, q4]`, and use a flipped product: JPL
/// `q ⊗ p` has the components of Hamilton `p * q`, and JPL's matrix `C(q̄)`
/// is the transpose of Hamilton's. Convert at the boundary with `fromJpl` and
/// `toJpl`; then JPL formulas keep their order, see `fromJpl`.
pub fn Quaternion(comptime T: type) type {
    const type_info = @typeInfo(T);
    switch (type_info) {
        .float => {},
        else => @compileError("Quaternion is only defined for floating point types. Type '" ++ @typeName(T) ++ "' is not supported"),
    }

    // extern: guarantees the x, y, z, w memory layout
    return extern struct {
        const Self = @This();

        x: T,
        y: T,
        z: T,
        w: T,

        pub fn identity() Self {
            return Self.init(1, 0, 0, 0);
        }

        /// Note: `w` (the scalar part) comes first.
        pub fn init(w: T, x: T, y: T, z: T) Self {
            return Self{ .x = x, .y = y, .z = z, .w = w };
        }

        pub fn fromVec3(w: T, v: vec.Vec(3, T)) Self {
            return Self.init(w, v.data[0], v.data[1], v.data[2]);
        }

        /// Rotation of `radians` about `axis`. `axis` must be normalized
        /// (checked in Debug and ReleaseSafe builds).
        pub fn fromAxisAngle(axis: vec.Vec(3, T), radians: T) Self {
            if (std.debug.runtime_safety and !axis.isNormalized()) @panic("rotation axis must be normalized");
            const half = radians / 2;
            return Self.fromVec3(@cos(half), axis.scale(@sin(half)));
        }

        /// Rotation about the x (0), y (1) or z (2) basis axis.
        fn fromBasisAxis(axis: u2, radians: T) Self {
            const half = radians / 2;
            var q = Self.init(@cos(half), 0, 0, 0);
            switch (axis) {
                0 => q.x = @sin(half),
                1 => q.y = @sin(half),
                2 => q.z = @sin(half),
                3 => unreachable,
            }
            return q;
        }

        /// Rotation from Euler angles. `angles` are in sequence order: `angles.data[0]`
        /// is the angle of the first rotation in `order`. See `zlg.euler` for the conventions.
        pub fn fromEuler(angles: vec.Vec(3, T), order: EulerOrder, frame: EulerFrame) Self {
            const axes = order.axes();
            const q0 = fromBasisAxis(axes[0], angles.data[0]);
            const q1 = fromBasisAxis(axes[1], angles.data[1]);
            const q2 = fromBasisAxis(axes[2], angles.data[2]);
            return switch (frame) {
                .intrinsic => q0.mul(q1).mul(q2),
                .extrinsic => q2.mul(q1).mul(q0),
            };
        }

        /// From a pure rotation matrix.
        pub fn fromMat3(m: mat.Mat(3, 3, T)) Self {
            return fromRotationPart(m);
        }

        /// From the rotation part (upper-left 3x3) of a 4x4 transform. Translation is ignored.
        /// The upper-left 3x3 must be a pure rotation (no scale or shear).
        pub fn fromMat4(m: mat.Mat(4, 4, T)) Self {
            return fromRotationPart(m);
        }

        fn fromRotationPart(m: anytype) Self {
            // https://www.euclideanspace.com/maths/geometry/rotations/conversions/matrixToQuaternion/
            const trace = m.at(0, 0) + m.at(1, 1) + m.at(2, 2);
            var q: Self = undefined;

            if (trace > 0) {
                const s = @sqrt(trace + 1.0) * 2.0;
                const inv_s = 1.0 / s;
                q.w = 0.25 * s;
                q.x = (m.at(2, 1) - m.at(1, 2)) * inv_s;
                q.y = (m.at(0, 2) - m.at(2, 0)) * inv_s;
                q.z = (m.at(1, 0) - m.at(0, 1)) * inv_s;
            } else if (m.at(0, 0) > m.at(1, 1) and m.at(0, 0) > m.at(2, 2)) {
                const s = @sqrt(1.0 + m.at(0, 0) - m.at(1, 1) - m.at(2, 2)) * 2.0;
                const inv_s = 1.0 / s;
                q.w = (m.at(2, 1) - m.at(1, 2)) * inv_s;
                q.x = 0.25 * s;
                q.y = (m.at(0, 1) + m.at(1, 0)) * inv_s;
                q.z = (m.at(0, 2) + m.at(2, 0)) * inv_s;
            } else if (m.at(1, 1) > m.at(2, 2)) {
                const s = @sqrt(1.0 + m.at(1, 1) - m.at(0, 0) - m.at(2, 2)) * 2.0;
                const inv_s = 1.0 / s;
                q.w = (m.at(0, 2) - m.at(2, 0)) * inv_s;
                q.x = (m.at(0, 1) + m.at(1, 0)) * inv_s;
                q.y = 0.25 * s;
                q.z = (m.at(1, 2) + m.at(2, 1)) * inv_s;
            } else {
                const s = @sqrt(1.0 + m.at(2, 2) - m.at(0, 0) - m.at(1, 1)) * 2.0;
                const inv_s = 1.0 / s;
                q.w = (m.at(1, 0) - m.at(0, 1)) * inv_s;
                q.x = (m.at(0, 2) + m.at(2, 0)) * inv_s;
                q.y = (m.at(1, 2) + m.at(2, 1)) * inv_s;
                q.z = 0.25 * s;
            }

            return q;
        }

        /// Shortest rotation that turns the direction of `from` into the direction
        /// of `to`. Neither needs to be normalized, but both must be non-zero.
        /// For opposite vectors it rotates 180° about an axis perpendicular to `from`.
        pub fn fromTo(from: vec.Vec(3, T), to: vec.Vec(3, T)) Self {
            // q = (|a||b| + a·b, a × b), normalized: half the angle between a and b
            const n = @sqrt(from.lenSq() * to.lenSq());
            const w = n + from.dot(to);
            if (w <= std.math.floatEps(T) * n) {
                // opposite: any axis perpendicular to `from`
                const a = from.data;
                const axis: vec.Vec(3, T) = if (@abs(a[0]) > @abs(a[2]))
                    .{ .data = .{ -a[1], a[0], 0 } }
                else
                    .{ .data = .{ 0, -a[2], a[1] } };
                return Self.fromVec3(0, axis).normalize();
            }
            return Self.fromVec3(w, from.cross(to)).normalize();
        }

        /// Orientation of an object whose local forward axis (-Z) points along
        /// `forward`, with its local +Y as close to `up` as possible.
        /// Right-handed, like `Mat.lookAtRH`: this is the camera's rotation,
        /// and its `conjugate` is the rotation part of `lookAtRH`.
        /// `forward` must be non-zero and not parallel to `up`.
        pub fn lookRotationRH(forward: vec.Vec(3, T), up: vec.Vec(3, T)) Self {
            return lookRotation(forward.neg().normalize(), up);
        }

        /// Orientation of an object whose local forward axis (+Z) points along
        /// `forward`, with its local +Y as close to `up` as possible.
        /// Left-handed, like `Mat.lookAtLH` (and Unity's `LookRotation`): its
        /// `conjugate` is the rotation part of `lookAtLH`.
        /// `forward` must be non-zero and not parallel to `up`.
        pub fn lookRotationLH(forward: vec.Vec(3, T), up: vec.Vec(3, T)) Self {
            return lookRotation(forward.normalize(), up);
        }

        /// `z` is the unit local z axis, in world space.
        fn lookRotation(z: vec.Vec(3, T), up: vec.Vec(3, T)) Self {
            const x = up.cross(z).normalize();
            const y = z.cross(x);
            return fromMat3(mat.Mat(3, 3, T).fromCols(.{ x.data, y.data, z.data }));
        }

        pub const AxisAngle = struct {
            axis: vec.Vec(3, T),
            angle: T,
        };

        /// Axis (normalized) and angle in radians, with the angle in `[0, π]`.
        /// The inverse of `fromAxisAngle`, up to the sign of the axis.
        /// For the identity, where any axis works, the axis is +X.
        /// `self` should be normalized.
        pub fn toAxisAngle(self: Self) AxisAngle {
            // q and -q are the same rotation: pick w >= 0 so the angle is at most π
            const q = if (self.w < 0) self.neg() else self;
            const v = vec.Vec(3, T){ .data = .{ q.x, q.y, q.z } };
            const s = v.len();
            if (s == 0) return .{ .axis = .{ .data = .{ 1, 0, 0 } }, .angle = 0 };
            return .{ .axis = v.scale(1 / s), .angle = 2 * std.math.atan2(s, q.w) };
        }

        /// Euler angles of this rotation, in sequence order, the inverse of
        /// `fromEuler`. `self` should be normalized.
        ///
        /// The first and third angles are in `[-π, π]`. The second is in
        /// `[-π/2, π/2]` for Tait-Bryan orders and `[0, π]` for proper Euler orders.
        /// In gimbal lock (second angle at the end of its range) the first and
        /// third angles are not unique; the third is then set to 0, like SciPy.
        ///
        /// Method: Bernardes & Viollet, "Quaternion to Euler angles conversion:
        /// A direct, general and computationally efficient method" (2022).
        pub fn toEuler(self: Self, order: EulerOrder, frame: EulerFrame) vec.Vec(3, T) {
            const pi = std.math.pi;
            const atan2 = std.math.atan2;
            const hypot = std.math.hypot;

            // The method is for extrinsic sequences. Intrinsic `abc` with angles
            // (p, q, r) is extrinsic `cba` with (r, q, p).
            const extrinsic = frame == .extrinsic;
            const seq = order.axes();
            const i: usize = if (extrinsic) seq[0] else seq[2];
            const j: usize = seq[1];
            const proper = seq[0] == seq[2];
            const k: usize = if (proper) 3 - i - j else (if (extrinsic) seq[2] else seq[0]);

            // +1 for an even permutation of (x, y, z), -1 for an odd one
            const ii: i32 = @intCast(i);
            const jj: i32 = @intCast(j);
            const kk: i32 = @intCast(k);
            const sign: T = @floatFromInt(@divExact((ii - jj) * (jj - kk) * (kk - ii), 2));

            const q = [4]T{ self.x, self.y, self.z, self.w };
            const a, const b, const c, const d = if (proper)
                .{ q[3], q[i], q[j], q[k] * sign }
            else
                .{ q[3] - q[j], q[i] + q[k] * sign, q[j] + q[3], q[k] * sign - q[i] };

            var angles: [3]T = undefined;
            angles[1] = 2 * atan2(hypot(c, d), hypot(a, b));

            const half_sum = atan2(b, a);
            const half_diff = atan2(d, c);
            const tolerance = 16 * std.math.floatEps(T);
            const first: usize = if (extrinsic) 0 else 2; // becomes angles[0] after the reversal
            const third = 2 - first;

            if (@abs(angles[1]) <= tolerance) {
                // gimbal lock: only first + third is defined
                angles[third] = 0;
                angles[first] = 2 * half_sum;
            } else if (@abs(angles[1] - pi) <= tolerance) {
                // gimbal lock: only third - first is defined
                angles[third] = 0;
                angles[first] = if (extrinsic) -2 * half_diff else 2 * half_diff;
            } else {
                angles[0] = half_sum - half_diff;
                angles[2] = half_sum + half_diff;
            }

            if (!proper) {
                angles[2] *= sign;
                angles[1] -= pi / 2.0;
            }

            if (!extrinsic) std.mem.swap(T, &angles[0], &angles[2]);

            for (&angles) |*angle| {
                if (angle.* < -pi) angle.* += 2 * pi else if (angle.* > pi) angle.* -= 2 * pi;
            }
            return .{ .data = angles };
        }

        pub fn add(self: Self, other: Self) Self {
            return Self.init(self.w + other.w, self.x + other.x, self.y + other.y, self.z + other.z);
        }

        pub fn addAssign(self: *Self, other: Self) void {
            self.* = self.add(other);
        }

        pub fn sub(self: Self, other: Self) Self {
            return Self.init(self.w - other.w, self.x - other.x, self.y - other.y, self.z - other.z);
        }

        pub fn subAssign(self: *Self, other: Self) void {
            self.* = self.sub(other);
        }

        pub fn scale(self: Self, scalar: T) Self {
            return Self.init(self.w * scalar, self.x * scalar, self.y * scalar, self.z * scalar);
        }

        pub fn scaleAssign(self: *Self, scalar: T) void {
            self.* = self.scale(scalar);
        }

        pub fn neg(self: Self) Self {
            return self.scale(-1);
        }

        /// Hamilton product `self * other`: the rotation `other` followed by `self`.
        pub fn mul(self: Self, other: Self) Self {
            return Self{
                .w = self.w * other.w - self.x * other.x - self.y * other.y - self.z * other.z,
                .x = self.w * other.x + self.x * other.w + self.y * other.z - self.z * other.y,
                .y = self.w * other.y - self.x * other.z + self.y * other.w + self.z * other.x,
                .z = self.w * other.z + self.x * other.y - self.y * other.x + self.z * other.w,
            };
        }

        /// `self = self * other`.
        pub fn mulAssign(self: *Self, other: Self) void {
            self.* = self.mul(other);
        }

        pub fn dot(self: Self, other: Self) T {
            return self.w * other.w + self.x * other.x + self.y * other.y + self.z * other.z;
        }

        pub fn lenSq(self: Self) T {
            return self.dot(self);
        }

        pub fn len(self: Self) T {
            return @sqrt(self.lenSq());
        }

        /// `true` if `|self|` is 1 within the same tolerance as `Vec.isNormalized`.
        pub fn isNormalized(self: Self) bool {
            return @abs(self.lenSq() - 1) <= vec.Vec(4, T).normalized_tolerance;
        }

        /// Unit quaternion in the direction of `self`. `self` must not be zero.
        pub fn normalize(self: Self) Self {
            const magnitude = self.len();
            if (std.debug.runtime_safety and magnitude == 0) @panic("cannot normalize a zero quaternion");
            return self.scale(1 / magnitude);
        }

        /// Rotates the vector `v` by `self`, i.e. `q * v * q⁻¹`.
        /// `self` must be normalized (not checked: this is a hot path).
        pub fn rotate(self: Self, v: vec.Vec(3, T)) vec.Vec(3, T) {
            // t = 2 (u × v), v' = v + w t + u × t
            const u = vec.Vec(3, T){ .data = .{ self.x, self.y, self.z } };
            const t = u.cross(v).scale(2);
            return v.add(t.scale(self.w)).add(u.cross(t));
        }

        /// `true` if every component differs from `other` by at most `tolerance`.
        /// Component-wise: `q` and `-q` are the same rotation but not `approxEql`.
        pub fn approxEql(self: Self, other: Self, tolerance: T) bool {
            return @abs(self.w - other.w) <= tolerance and
                @abs(self.x - other.x) <= tolerance and
                @abs(self.y - other.y) <= tolerance and
                @abs(self.z - other.z) <= tolerance;
        }

        pub fn conjugate(self: Self) Self {
            return Self.init(self.w, -self.x, -self.y, -self.z);
        }

        /// From a JPL / Shuster quaternion `[q1, q2, q3, q4]` (scalar last).
        ///
        /// The result is the quaternion with the same matrix: `Mat.fromQuaternion`
        /// of it equals JPL's `C(q̄)`, so `rotate` applies `C(q̄)`. JPL products
        /// keep their order: `fromJpl(a ⊗ b) == fromJpl(a).mul(fromJpl(b))`.
        ///
        /// Frames: for a JPL attitude `ᴮ_W q̄`, `fromJpl` gives the transform of
        /// world coordinates into body coordinates. The same four numbers read
        /// with `init(q4, q1, q2, q3)` give the body's orientation in the world
        /// (its `rotate` maps body coordinates to world): the conjugate rotation.
        pub fn fromJpl(q: [4]T) Self {
            return Self.init(q[3], -q[0], -q[1], -q[2]);
        }

        /// To a JPL / Shuster quaternion `[q1, q2, q3, q4]` (scalar last).
        /// The inverse of `fromJpl`. The sign is kept as is (`q` and `-q` are the
        /// same rotation), so negate the result if you need `q4 >= 0`.
        pub fn toJpl(self: Self) [4]T {
            return .{ -self.x, -self.y, -self.z, self.w };
        }

        /// Multiplicative inverse. For unit quaternions this equals `conjugate`,
        /// which is cheaper. `self` must not be zero.
        pub fn inverse(self: Self) Self {
            const len_sq = self.lenSq();
            if (std.debug.runtime_safety and len_sq == 0) @panic("cannot invert a zero quaternion");
            return self.conjugate().scale(1 / len_sq);
        }

        /// Component-wise linear interpolation (result is not normalized).
        /// Extrapolates if `t` is outside of 0..1 range.
        pub fn lerp(self: Self, other: Self, t: T) Self {
            return Self.init(
                std.math.lerp(self.w, other.w, t),
                std.math.lerp(self.x, other.x, t),
                std.math.lerp(self.y, other.y, t),
                std.math.lerp(self.z, other.z, t),
            );
        }

        pub fn lerpAssign(self: *Self, other: Self, t: T) void {
            self.* = self.lerp(other, t);
        }

        /// Spherical interpolation along the shortest arc. Inputs should be unit quaternions.
        /// Extrapolates if `t` is outside of 0..1 range.
        /// Implementation from: https://gitlab.com/bztsrc/slerp-opt/-/blob/master/slerp_cross.c
        pub fn slerp(qa: Self, qb: Self, t: T) Self {
            const d = qa.dot(qb);
            const c = @abs(d);
            // take the shortest arc (q and -q represent the same rotation)
            const sign: T = if (d < 0) -1 else 1;

            var a = 1.0 - t;
            var b = t * sign;

            if (c < 0.999) {
                const theta = std.math.acos(c);
                const inv_sin = 1.0 / @sqrt(1.0 - c * c); // = 1 / sin(theta), no trig
                const s = @sin(@Vector(2, T){ a * theta, t * theta });
                a = s[0] * inv_sin;
                b = s[1] * inv_sin * sign;
                return Self.init(qa.w * a + qb.w * b, qa.x * a + qb.x * b, qa.y * a + qb.y * b, qa.z * a + qb.z * b);
            }

            // nearly parallel: normalized lerp is accurate and avoids dividing by sin(~0)
            return Self.init(qa.w * a + qb.w * b, qa.x * a + qb.x * b, qa.y * a + qb.y * b, qa.z * a + qb.z * b).normalize();
        }
    };
}
