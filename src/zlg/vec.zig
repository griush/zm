const std = @import("std");
const math = std.math;

const root = @import("../zlg.zig");

/// `n`-dimensional vector of floats.
pub fn Vec(d: comptime_int, comptime T: type) type {
    if (d < 1) {
        @compileError("Vec of 0 or negative dimension is not allowed");
    }

    const type_info = @typeInfo(T);
    comptime switch (type_info) {
        .float => {},
        else => @compileError("Vec is not implemented for type " ++ @typeName(T)),
    };

    return extern struct {
        const Self = @This();

        data: [d]T,

        pub fn zero() Self {
            return Self{ .data = @splat(0) };
        }

        /// returns `true` if the axis given fits in vector dimension
        pub fn fits(axis: root.Axis) bool {
            return switch (axis) {
                .x => true,
                .y => d >= 2,
                .z => d >= 3,
                .w => d >= 4,
            };
        }

        pub fn unit(comptime axis: root.Axis) Self {
            if (comptime !Self.fits(axis)) {
                @compileError("unit vector for axis '" ++ @tagName(axis) ++ "' does not exist for type '" ++ @typeName(Self) ++ "'");
            }
            var r = Self.zero();
            switch (axis) {
                .x => r.data[0] = 1,
                .y => r.data[1] = 1,
                .z => r.data[2] = 1,
                .w => r.data[3] = 1,
            }
            return r;
        }

        /// All components set to `v`.
        pub fn splat(v: T) Self {
            return Self{ .data = @splat(v) };
        }

        pub fn add(self: Self, other: Self) Self {
            var result: Self = undefined;
            inline for (0..d) |i| result.data[i] = self.data[i] + other.data[i];
            return result;
        }

        pub fn addAssign(self: *Self, other: Self) void {
            self.* = self.add(other);
        }

        pub fn sub(self: Self, other: Self) Self {
            var result: Self = undefined;
            inline for (0..d) |i| result.data[i] = self.data[i] - other.data[i];
            return result;
        }

        pub fn subAssign(self: *Self, other: Self) void {
            self.* = self.sub(other);
        }

        pub fn scale(self: Self, other: T) Self {
            var result: Self = undefined;
            inline for (0..d) |i| result.data[i] = self.data[i] * other;
            return result;
        }

        pub fn scaleAssign(self: *Self, other: T) void {
            self.* = self.scale(other);
        }

        pub fn dot(self: Self, other: Self) T {
            var sum: T = 0;
            inline for (0..d) |i| sum += self.data[i] * other.data[i];
            return sum;
        }

        /// Element-wise (Hadamard) product.
        pub fn mul(self: Self, other: Self) Self {
            var result: Self = undefined;
            inline for (0..d) |i| result.data[i] = self.data[i] * other.data[i];
            return result;
        }

        /// Element-wise (Hadamard) product, in place.
        pub fn mulAssign(self: *Self, other: Self) void {
            self.* = self.mul(other);
        }

        /// Element-wise division. Dividing by a zero component gives inf or NaN.
        pub fn div(self: Self, other: Self) Self {
            var result: Self = undefined;
            inline for (0..d) |i| result.data[i] = self.data[i] / other.data[i];
            return result;
        }

        /// Element-wise division, in place.
        pub fn divAssign(self: *Self, other: Self) void {
            self.* = self.div(other);
        }

        pub fn neg(self: Self) Self {
            var result: Self = undefined;
            inline for (0..d) |i| result.data[i] = -self.data[i];
            return result;
        }

        pub fn lenSq(self: Self) T {
            return self.dot(self);
        }

        pub fn len(self: Self) T {
            return @sqrt(self.lenSq());
        }

        /// Unit vector in the direction of `self`. `self` must not be zero.
        pub fn normalize(self: Self) Self {
            const magnitude = self.len();
            if (std.debug.runtime_safety and magnitude == 0) @panic("cannot normalize a zero-length vector");
            return self.scale(1 / magnitude);
        }

        pub fn distance(self: Self, other: Self) T {
            return self.sub(other).len();
        }

        pub fn angle(a: Self, b: Self) T {
            const adotb = a.dot(b);
            const mag = a.len() * b.len();
            // clamp to guard against rounding pushing |cos| slightly above 1 (NaN)
            return math.acos(math.clamp(adotb / mag, -1, 1));
        }

        /// Extrapolates if `t` is outside of 0..1 range
        pub fn lerp(a: Self, b: Self, t: T) Self {
            var result: Self = undefined;
            inline for (0..d) |i| result.data[i] = @mulAdd(T, b.data[i] - a.data[i], t, a.data[i]);
            return result;
        }

        /// Extrapolates if `t` is outside of 0..1 range
        pub fn lerpAssign(self: *Self, b: Self, t: T) void {
            self.* = self.lerp(b, t);
        }

        /// Reflects `self` along `normal`. `normal` must be normalized.
        pub fn reflect(self: Self, normal: Self) Self {
            return self.sub(normal.scale(2 * self.dot(normal)));
        }

        /// Projection of `self` onto `onto`: the component of `self` along it.
        /// `onto` must not be zero (it does not need to be normalized).
        pub fn project(self: Self, onto: Self) Self {
            return onto.scale(self.dot(onto) / onto.lenSq());
        }

        /// Rejection of `self` from `onto`: the component of `self` perpendicular
        /// to it, so `v.project(n).add(v.reject(n)) == v`. `onto` must not be zero.
        pub fn reject(self: Self, onto: Self) Self {
            return self.sub(self.project(onto));
        }

        /// Cross product. Defined for 3D and 2D vectors.
        ///
        /// For 3D vectors, returns the perpendicular vector. The formula is the
        /// same in right- and left-handed systems.
        ///
        /// For 2D vectors, returns the scalar `a.x * b.y - a.y * b.x` (the "perp
        /// dot product"): the z of the 3D cross product of `(a, 0)` and `(b, 0)`.
        /// It is positive when `b` is counter-clockwise from `a`.
        pub fn cross(self: Self, b: Self) if (d == 2) T else Self {
            if (d == 2) {
                return self.data[0] * b.data[1] - self.data[1] * b.data[0];
            }
            if (d != 3) {
                @compileError("cross is only defined for 2 and 3 dimensional vectors");
            }

            return Self{ .data = .{
                self.data[1] * b.data[2] - self.data[2] * b.data[1],
                self.data[2] * b.data[0] - self.data[0] * b.data[2],
                self.data[0] * b.data[1] - self.data[1] * b.data[0],
            } };
        }

        /// Component accessors, a shorthand for `data[0]` .. `data[3]`.
        /// Using a component the vector does not have is a compile error.
        pub inline fn x(self: Self) T {
            return self.data[0];
        }

        pub inline fn y(self: Self) T {
            if (d < 2) @compileError("y() needs a vector of dimension 2 or more");
            return self.data[1];
        }

        pub inline fn z(self: Self) T {
            if (d < 3) @compileError("z() needs a vector of dimension 3 or more");
            return self.data[2];
        }

        pub inline fn w(self: Self) T {
            if (d < 4) @compileError("w() needs a vector of dimension 4 or more");
            return self.data[3];
        }

        /// Element-wise minimum.
        pub fn min(self: Self, other: Self) Self {
            var result: Self = undefined;
            inline for (0..d) |i| result.data[i] = @min(self.data[i], other.data[i]);
            return result;
        }

        /// Element-wise maximum.
        pub fn max(self: Self, other: Self) Self {
            var result: Self = undefined;
            inline for (0..d) |i| result.data[i] = @max(self.data[i], other.data[i]);
            return result;
        }

        /// Element-wise absolute value.
        pub fn abs(self: Self) Self {
            var result: Self = undefined;
            inline for (0..d) |i| result.data[i] = @abs(self.data[i]);
            return result;
        }

        /// Element-wise clamp of each component to `[lo, hi]`.
        /// Use `splat` for scalar bounds: `v.clamp(.splat(0), .splat(1))`.
        pub fn clamp(self: Self, lo: Self, hi: Self) Self {
            return self.max(lo).min(hi);
        }

        /// `true` if every component differs from `other` by at most `tolerance`.
        pub fn approxEql(self: Self, other: Self, tolerance: T) bool {
            inline for (0..d) |i| {
                if (@abs(self.data[i] - other.data[i]) > tolerance) return false;
            }
            return true;
        }

        /// Vector of dimension `n`: the first `min(d, n)` components are kept,
        /// any new ones are 0. `Vec4.resize(3)` drops `w`.
        pub fn resize(self: Self, comptime n: comptime_int) Vec(n, T) {
            var result = Vec(n, T).zero();
            inline for (0..@min(d, n)) |i| result.data[i] = self.data[i];
            return result;
        }

        /// Appends one component: `Vec3.extend(1)` is the point `(x, y, z, 1)`.
        pub fn extend(self: Self, v: T) Vec(d + 1, T) {
            var result: Vec(d + 1, T) = undefined;
            inline for (0..d) |i| result.data[i] = self.data[i];
            result.data[d] = v;
            return result;
        }

        /// `true` if `|self|` is 1 within a tolerance suited to `T`
        /// (sqrt of machine epsilon, ~3e-4 for f32, ~1.5e-8 for f64).
        pub fn isNormalized(self: Self) bool {
            return @abs(self.lenSq() - 1) <= normalized_tolerance;
        }

        /// Tolerance used by `isNormalized`.
        pub const normalized_tolerance: T = @sqrt(math.floatEps(T));
    };
}
