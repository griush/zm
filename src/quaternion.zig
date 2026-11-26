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
        /// is the angle of the first rotation in `order`. See `zm.euler` for the conventions.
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
                q.w = 0.25 * s;
                q.x = (m.at(2, 1) - m.at(1, 2)) / s;
                q.y = (m.at(0, 2) - m.at(2, 0)) / s;
                q.z = (m.at(1, 0) - m.at(0, 1)) / s;
            } else if (m.at(0, 0) > m.at(1, 1) and m.at(0, 0) > m.at(2, 2)) {
                const s = @sqrt(1.0 + m.at(0, 0) - m.at(1, 1) - m.at(2, 2)) * 2.0;
                q.w = (m.at(2, 1) - m.at(1, 2)) / s;
                q.x = 0.25 * s;
                q.y = (m.at(0, 1) + m.at(1, 0)) / s;
                q.z = (m.at(0, 2) + m.at(2, 0)) / s;
            } else if (m.at(1, 1) > m.at(2, 2)) {
                const s = @sqrt(1.0 + m.at(1, 1) - m.at(0, 0) - m.at(2, 2)) * 2.0;
                q.w = (m.at(0, 2) - m.at(2, 0)) / s;
                q.x = (m.at(0, 1) + m.at(1, 0)) / s;
                q.y = 0.25 * s;
                q.z = (m.at(1, 2) + m.at(2, 1)) / s;
            } else {
                const s = @sqrt(1.0 + m.at(2, 2) - m.at(0, 0) - m.at(1, 1)) * 2.0;
                q.w = (m.at(1, 0) - m.at(0, 1)) / s;
                q.x = (m.at(0, 2) + m.at(2, 0)) / s;
                q.y = (m.at(1, 2) + m.at(2, 1)) / s;
                q.z = 0.25 * s;
            }

            return q;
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

        pub fn conjugate(self: Self) Self {
            return Self.init(self.w, -self.x, -self.y, -self.z);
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
