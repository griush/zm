const std = @import("std");
const math = std.math;

/// `n`-dimensional vector of floats.
///
/// API conventions shared by `Vec`, `Mat` and `Quaternion`:
/// - Operations return a new value; `*Assign` variants (`addAssign`,
///   `subAssign`, `scaleAssign`, `mulAssign`, `lerpAssign`) update in place.
/// - `mul` is each type's natural product: element-wise (Hadamard) for
///   vectors, the matrix product for matrices, the Hamilton product for quaternions.
/// - Invalid input (normalizing a zero vector, a non-unit rotation axis, ...)
///   panics with a message in Debug and ReleaseSafe builds and is not checked
///   in ReleaseFast/ReleaseSmall.
pub fn Vec(n: comptime_int, comptime T: type) type {
    if (n < 1) {
        @compileError("Vec of 0 or negative dimension is not allowed");
    }

    const type_info = @typeInfo(T);
    comptime switch (type_info) {
        .float => {},
        else => @compileError("Vec is not implemented for type " ++ @typeName(T)),
    };

    return struct {
        const Self = @This();

        data: [n]T,

        pub fn zero() Self {
            return Self{ .data = @splat(0) };
        }

        /// All components set to `v`.
        pub fn splat(v: T) Self {
            return Self{ .data = @splat(v) };
        }

        pub fn add(self: Self, other: Self) Self {
            var result: Self = .{ .data = undefined };
            inline for (0..n) |i| {
                result.data[i] = self.data[i] + other.data[i];
            }
            return result;
        }

        pub fn addAssign(self: *Self, other: Self) void {
            inline for (0..n) |i| {
                self.data[i] += other.data[i];
            }
        }

        pub fn sub(self: Self, other: Self) Self {
            var result: Self = .{ .data = undefined };
            inline for (0..n) |i| {
                result.data[i] = self.data[i] - other.data[i];
            }
            return result;
        }

        pub fn subAssign(self: *Self, other: Self) void {
            inline for (0..n) |i| {
                self.data[i] -= other.data[i];
            }
        }

        pub fn scale(self: Self, other: T) Self {
            var result: Self = .{ .data = undefined };
            inline for (0..n) |i| {
                result.data[i] = self.data[i] * other;
            }
            return result;
        }

        pub fn scaleAssign(self: *Self, other: T) void {
            inline for (0..n) |i| {
                self.data[i] *= other;
            }
        }

        pub fn dot(self: Self, other: Self) T {
            var sum: T = 0;
            inline for (0..n) |i| {
                sum += self.data[i] * other.data[i];
            }
            return sum;
        }

        /// Element-wise (Hadamard) product.
        pub fn mul(self: Self, other: Self) Self {
            var result: Self = .{ .data = undefined };
            inline for (0..n) |i| {
                result.data[i] = self.data[i] * other.data[i];
            }
            return result;
        }

        /// Element-wise (Hadamard) product, in place.
        pub fn mulAssign(self: *Self, other: Self) void {
            inline for (0..n) |i| {
                self.data[i] *= other.data[i];
            }
        }

        pub fn neg(self: Self) Self {
            return self.scale(-1);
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
            var sum: T = 0;
            inline for (0..n) |i| {
                const diff = self.data[i] - other.data[i];
                sum += diff * diff;
            }
            return @sqrt(sum);
        }

        pub fn angle(a: Self, b: Self) T {
            const d = a.dot(b);
            const mag = a.len() * b.len();
            // clamp to guard against rounding pushing |cos| slightly above 1 (NaN)
            return math.acos(math.clamp(d / mag, -1, 1));
        }

        /// Extrapolates if `t` is outside of 0..1 range
        pub fn lerp(a: Self, b: Self, t: T) Self {
            var result: Self = .{ .data = undefined };
            inline for (0..n) |i| {
                result.data[i] = @mulAdd(T, b.data[i] - a.data[i], t, a.data[i]);
            }
            return result;
        }

        /// Extrapolates if `t` is outside of 0..1 range
        pub fn lerpAssign(self: *Self, b: Self, t: T) void {
            inline for (0..n) |i| {
                self.data[i] = @mulAdd(T, b.data[i] - self.data[i], t, self.data[i]);
            }
        }

        /// Reflects `self` along `normal`. `normal` must be normalized.
        pub fn reflect(self: Self, normal: Self) Self {
            const dot_val = self.dot(normal);
            var result: Self = .{ .data = undefined };
            inline for (0..n) |i| {
                result.data[i] = self.data[i] - 2 * dot_val * normal.data[i];
            }
            return result;
        }

        /// Cross product.
        ///
        /// The formula is the same in right- and left-handed coordinate systems;
        /// the result follows the right-hand rule in a right-handed system and
        /// the left-hand rule in a left-handed one.
        pub fn cross(self: Self, b: Self) Self {
            comptime {
                if (n != 3) {
                    @compileError("cross is only defined for 3 dimensional vectors");
                }
            }

            return Self{ .data = .{
                self.data[1] * b.data[2] - self.data[2] * b.data[1],
                self.data[2] * b.data[0] - self.data[0] * b.data[2],
                self.data[0] * b.data[1] - self.data[1] * b.data[0],
            } };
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

pub const Vec2f = Vec(2, f32);
pub const Vec3f = Vec(3, f32);
pub const Vec4f = Vec(4, f32);
pub const Vec2 = Vec(2, f64);
pub const Vec3 = Vec(3, f64);
pub const Vec4 = Vec(4, f64);
