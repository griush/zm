const std = @import("std");
const math = std.math;

const vec = @import("vec.zig");
const Quaternion = @import("quaternion.zig").Quaternion;
const euler = @import("euler.zig");
const EulerOrder = euler.EulerOrder;
const EulerFrame = euler.EulerFrame;

/// Range that a projection maps depth into, after the perspective divide (NDC z).
pub const DepthRange = enum {
    /// near -> -1, far -> 1
    minus_one_to_one,
    /// near -> 0, far -> 1
    zero_to_one,
    /// near -> 1, far -> 0 ("reversed-Z")
    one_to_zero,

    /// NDC z values of the near and far planes.
    pub fn ndc(self: DepthRange, comptime T: type) struct { T, T } {
        return switch (self) {
            .minus_one_to_one => .{ -1, 1 },
            .zero_to_one => .{ 0, 1 },
            .one_to_zero => .{ 1, 0 },
        };
    }
};

/// Matrix of `r` rows and `c` columns.
pub fn Mat(r: comptime_int, c: comptime_int, comptime T: type) type {
    if (r < 1 or c < 1) {
        @compileError("Mat of 0 or negative dimension is not allowed");
    }

    const type_info = @typeInfo(T);
    comptime switch (type_info) {
        .float => {},
        else => @compileError("Mat is not implemented for type " ++ @typeName(T)),
    };

    return extern struct {
        const Self = @This();

        /// Column-major: `data[col][row]`.
        data: [c][r]T,

        pub const rows = r;
        pub const cols = c;

        /// Builds a matrix from its rows, so literals read in mathematical order.
        pub fn fromRows(m: [r][c]T) Self {
            var result: Self = undefined;
            inline for (0..r) |i| {
                inline for (0..c) |j| {
                    result.data[j][i] = m[i][j];
                }
            }
            return result;
        }

        /// Builds a matrix from its columns (the storage layout).
        pub fn fromCols(m: [c][r]T) Self {
            return .{ .data = m };
        }

        /// Element at `row`, `col`.
        pub inline fn at(self: Self, row: usize, col: usize) T {
            return self.data[col][row];
        }

        /// Sets the element at `row`, `col`.
        pub inline fn set(self: *Self, row: usize, col: usize, v: T) void {
            self.data[col][row] = v;
        }

        pub fn zero() Self {
            var result: Self = undefined;
            inline for (0..c) |j| {
                inline for (0..r) |i| {
                    result.data[j][i] = 0.0;
                }
            }
            return result;
        }

        pub fn diagonal(v: T) Self {
            comptime {
                if (c != r) {
                    @compileError("Mat.diagonal constructor is only available for square matrices (rows == cols)");
                }
            }
            var result = Self.zero();
            inline for (0..r) |i| {
                result.data[i][i] = v;
            }
            return result;
        }

        pub fn identity() Self {
            comptime {
                if (c != r) {
                    @compileError("Mat.identity constructor is only available for square matrices (rows == cols)");
                }
            }
            return diagonal(1.0);
        }

        pub fn add(self: Self, other: Self) Self {
            var result: Self = undefined;
            inline for (0..c) |j| {
                inline for (0..r) |i| {
                    result.data[j][i] = self.data[j][i] + other.data[j][i];
                }
            }
            return result;
        }

        pub fn addAssign(self: *Self, other: Self) void {
            inline for (0..c) |j| {
                inline for (0..r) |i| {
                    self.data[j][i] += other.data[j][i];
                }
            }
        }

        pub fn sub(self: Self, other: Self) Self {
            var result: Self = undefined;
            inline for (0..c) |j| {
                inline for (0..r) |i| {
                    result.data[j][i] = self.data[j][i] - other.data[j][i];
                }
            }
            return result;
        }

        pub fn subAssign(self: *Self, other: Self) void {
            inline for (0..c) |j| {
                inline for (0..r) |i| {
                    self.data[j][i] -= other.data[j][i];
                }
            }
        }

        pub fn scale(self: Self, scalar: T) Self {
            var result: Self = undefined;
            inline for (0..c) |j| {
                inline for (0..r) |i| {
                    result.data[j][i] = self.data[j][i] * scalar;
                }
            }
            return result;
        }

        pub fn scaleAssign(self: *Self, scalar: T) void {
            inline for (0..c) |j| {
                inline for (0..r) |i| {
                    self.data[j][i] *= scalar;
                }
            }
        }

        /// Transpose. Matrices whose sides are multiples of 4 and that are
        /// larger than 64 bytes (`Mat4` f64, `Mat8`, `Mat16`, ...) are transposed
        /// in 4x4 blocks with vector shuffles. Smaller ones (`Mat4f` fits in two
        /// AVX registers, and the compiler already shuffles it well) and other
        /// shapes are copied element by element.
        ///
        /// For large matrices (e.g. 16x16) prefer `transposeInto`: passing and
        /// returning them by value copies them, which can cost as much as the transpose.
        pub fn transpose(self: Self) Mat(c, r, T) {
            var result: Mat(c, r, T) = undefined;
            if (r * c * @sizeOf(T) > 64) {
                self.transposeInto(&result);
            } else {
                inline for (0..c) |j| {
                    inline for (0..r) |i| {
                        result.data[i][j] = self.data[j][i];
                    }
                }
            }
            return result;
        }

        /// Transpose of `self`, written to `out`, with no copies of the matrix:
        /// the fast path for large matrices. Matrices whose sides are multiples
        /// of 4 use 4x4 shuffle blocks at every size (through pointers the
        /// compiler does not shuffle small ones by itself); others are copied
        /// element by element.
        /// `out` must not alias `self` (checked in Debug and ReleaseSafe).
        pub fn transposeInto(self: *const Self, out: *Mat(c, r, T)) void {
            // addresses are only known at runtime; `transpose` also runs at comptime
            if (std.debug.runtime_safety and !@inComptime() and @intFromPtr(out) == @intFromPtr(self)) {
                @panic("transposeInto: out must not alias self");
            }
            if (r % 4 == 0 and c % 4 == 0) {
                inline for (0..r / 4) |bi| {
                    inline for (0..c / 4) |bj| {
                        transposeBlock(self, out, 4 * bi, 4 * bj);
                    }
                }
            } else {
                inline for (0..c) |j| {
                    inline for (0..r) |i| {
                        out.data[i][j] = self.data[j][i];
                    }
                }
            }
        }

        /// Transposes the 4x4 block of `self` at rows `row0..row0+4`, columns `col0..col0+4`
        /// into `result` at rows `col0..col0+4`, columns `row0..row0+4`: four column loads,
        /// eight shuffles (two rounds of interleaving) and four column stores.
        inline fn transposeBlock(self: *const Self, result: *Mat(c, r, T), comptime row0: usize, comptime col0: usize) void {
            const V = @Vector(4, T);
            const c0: V = self.data[col0 + 0][row0..][0..4].*;
            const c1: V = self.data[col0 + 1][row0..][0..4].*;
            const c2: V = self.data[col0 + 2][row0..][0..4].*;
            const c3: V = self.data[col0 + 3][row0..][0..4].*;
            // interleave pairs of columns: (c0[0], c1[0], c0[1], c1[1]), ...
            const t0 = @shuffle(T, c0, c1, [4]i32{ 0, -1, 1, -2 });
            const t1 = @shuffle(T, c0, c1, [4]i32{ 2, -3, 3, -4 });
            const t2 = @shuffle(T, c2, c3, [4]i32{ 0, -1, 1, -2 });
            const t3 = @shuffle(T, c2, c3, [4]i32{ 2, -3, 3, -4 });
            // then the halves: row k of the block is (c0[k], c1[k], c2[k], c3[k])
            result.data[row0 + 0][col0..][0..4].* = @shuffle(T, t0, t2, [4]i32{ 0, 1, -1, -2 });
            result.data[row0 + 1][col0..][0..4].* = @shuffle(T, t0, t2, [4]i32{ 2, 3, -3, -4 });
            result.data[row0 + 2][col0..][0..4].* = @shuffle(T, t1, t3, [4]i32{ 0, 1, -1, -2 });
            result.data[row0 + 3][col0..][0..4].* = @shuffle(T, t1, t3, [4]i32{ 2, 3, -3, -4 });
        }

        pub fn neg(self: Self) Self {
            return self.scale(-1);
        }

        /// Matrix product `self * other`. `other` can be any `Mat(c, k, T)`.
        ///
        /// Column `j` of the result is `sum_k self.col[k] * other(k, j)`:
        /// broadcasts and FMAs over contiguous columns, no horizontal adds.
        /// Result columns are computed in blocks (see `mul_block`), so each
        /// column of `self` is loaded once per block and the block's
        /// accumulators are independent: the FMAs overlap instead of each
        /// waiting for the previous one.
        ///
        /// For large matrices (e.g. 16x16) prefer `mulInto`: passing and
        /// returning them by value copies them, which can cost as much as the product.
        pub fn mul(self: Self, other: anytype) Mat(r, @TypeOf(other).cols, T) {
            var result: Mat(r, @TypeOf(other).cols, T) = undefined;
            self.mulInto(&other, &result);
            return result;
        }

        /// Matrix product `self * other.*`, written to `out`, with no copies of
        /// the operands: the fast path for large matrices. `other` is a pointer
        /// to any `Mat(c, k, T)` and `out` a `*Mat(r, k, T)`.
        /// `out` must not alias `self` or `other` (checked in Debug and ReleaseSafe).
        pub fn mulInto(self: *const Self, other: anytype, out: *Mat(r, @typeInfo(@TypeOf(other)).pointer.child.cols, T)) void {
            const Other = @typeInfo(@TypeOf(other)).pointer.child;
            comptime {
                if (c != Other.rows) {
                    @compileError("Cannot multiply matrices: self.cols != other.rows");
                }
            }
            // addresses are only known at runtime; `mul` also runs at comptime
            if (std.debug.runtime_safety and !@inComptime() and
                (@intFromPtr(out) == @intFromPtr(self) or @intFromPtr(out) == @intFromPtr(other)))
            {
                @panic("mulInto: out must not alias self or other");
            }

            const oc = Other.cols;
            const nb = @min(oc, mul_block);
            for (0..oc / nb) |b| mulColumns(nb, self, other, out, b * nb);
            if (oc % nb != 0) mulColumns(oc % nb, self, other, out, oc - oc % nb);
        }

        /// Result columns per block in `mul`: about 8 vector registers of
        /// accumulators, enough to hide FMA latency and few enough to leave
        /// registers for the loaded column. 4 for `Mat16f`, 2 for `Mat16` on AVX2.
        const mul_block = blk: {
            const lanes = std.simd.suggestVectorLength(T) orelse 1;
            const regs_per_col = (r + lanes - 1) / lanes;
            break :blk @max(1, 8 / regs_per_col);
        };

        /// Columns `j0 .. j0 + n` of `self * other` into `result`.
        inline fn mulColumns(comptime n: comptime_int, self: *const Self, other: anytype, result: anytype, j0: usize) void {
            const V = @Vector(r, T);
            var acc: [n]V = @splat(@splat(0));
            for (0..c) |k| {
                const acol: V = self.data[k]; // array -> vector, once for the whole block
                inline for (0..n) |b| {
                    acc[b] = @mulAdd(V, acol, @splat(other.data[j0 + b][k]), acc[b]);
                }
            }
            inline for (0..n) |b| result.data[j0 + b] = acc[b]; // vector -> array
        }

        /// `self = self * other`. Only for square matrices, so the type is preserved.
        pub fn mulAssign(self: *Self, other: Self) void {
            comptime {
                if (r != c) {
                    @compileError("mulAssign is only defined for square matrices");
                }
            }
            self.* = self.mul(other);
        }

        /// Matrix-vector product `self * v` (column vector).
        ///
        /// Computed as `sum_j col[j] * v[j]`: broadcasts and FMAs, no horizontal adds.
        pub fn mulVec(self: Self, v: vec.Vec(c, T)) vec.Vec(r, T) {
            const V = @Vector(r, T);
            var acc: V = @splat(0);
            inline for (0..c) |j| {
                acc = @mulAdd(V, self.data[j], @splat(v.data[j]), acc);
            }
            return .{ .data = acc };
        }

        /// Applies an affine 4x4 transform to the point `p` (w = 1): rotation,
        /// scale and translation. The bottom row is ignored and there is no
        /// divide, so use `projectPoint` for projection matrices.
        pub fn transformPoint(self: Self, p: vec.Vec(3, T)) vec.Vec(3, T) {
            comptime assertMat4("transformPoint");
            const V = @Vector(4, T);
            var acc: V = self.data[3];
            inline for (0..3) |j| {
                acc = @mulAdd(V, self.data[j], @splat(p.data[j]), acc);
            }
            return .{ .data = .{ acc[0], acc[1], acc[2] } };
        }

        /// Applies a 4x4 transform to the direction `v` (w = 0): translation
        /// is ignored. To transform normals under non-uniform scale, use the
        /// inverse transpose of the matrix instead.
        pub fn transformDirection(self: Self, v: vec.Vec(3, T)) vec.Vec(3, T) {
            comptime assertMat4("transformDirection");
            const V = @Vector(4, T);
            var acc: V = @splat(0);
            inline for (0..3) |j| {
                acc = @mulAdd(V, self.data[j], @splat(v.data[j]), acc);
            }
            return .{ .data = .{ acc[0], acc[1], acc[2] } };
        }

        /// Applies a 4x4 transform to the point `p` (w = 1) and performs the
        /// perspective divide. Use it with projection matrices: the result is
        /// in normalized device coordinates.
        pub fn projectPoint(self: Self, p: vec.Vec(3, T)) vec.Vec(3, T) {
            comptime assertMat4("projectPoint");
            const h = self.mulVec(p.extend(1));
            return h.resize(3).scale(1 / h.data[3]);
        }

        /// Matrix of `nr` rows and `nc` columns: the overlapping top-left block
        /// is copied, the rest comes from the identity. `Mat4.resize(3, 3)` is
        /// the upper-left 3x3 (rotation and scale), `Mat3.resize(4, 4)` embeds
        /// a 3x3 into a 4x4 transform with no translation.
        pub fn resize(self: Self, comptime nr: comptime_int, comptime nc: comptime_int) Mat(nr, nc, T) {
            var result: Mat(nr, nc, T) = undefined;
            inline for (0..nc) |j| {
                inline for (0..nr) |i| {
                    result.data[j][i] = if (i < r and j < c) self.data[j][i] else if (i == j) 1 else 0;
                }
            }
            return result;
        }

        /// `true` if every element differs from `other` by at most `tolerance`.
        pub fn approxEql(self: Self, other: Self, tolerance: T) bool {
            inline for (0..c) |j| {
                inline for (0..r) |i| {
                    if (@abs(self.data[j][i] - other.data[j][i]) > tolerance) return false;
                }
            }
            return true;
        }

        /// Returns the sum of the diagonal
        pub fn trace(self: Self) T {
            comptime {
                if (r != c) {
                    @compileError("trace is only defined for square matrices");
                }
            }

            var result: T = 0.0;
            inline for (0..c) |i| {
                result += self.data[i][i];
            }
            return result;
        }

        /// Smallest size that uses LU in `determinant` and `inverse`. Below it the
        /// unrolled Laplace / cofactor code is faster (see `zig build benchmark`).
        const lu_min_size = 6;

        /// Determinant. Laplace expansion (O(n!), fully unrolled) below
        /// `lu_min_size`, LU factorization (O(n³)) from there on.
        pub fn determinant(self: Self) T {
            comptime {
                if (r != c) {
                    @compileError("determinant is only defined for square matrices");
                }
            }

            if (r >= lu_min_size) {
                const f = self.lu() catch return 0;
                return f.determinant();
            } else if (r == 1) {
                return self.data[0][0];
            } else if (r == 2) {
                return self.data[0][0] * self.data[1][1] -
                    self.data[0][1] * self.data[1][0];
            }

            var det: T = 0;
            inline for (0..r) |row| {
                const sign: T = if (row % 2 == 0) 1 else -1;
                const minor_matrix = self.minor(row, 0);
                det += sign * self.data[0][row] * minor_matrix.determinant();
            }
            return det;
        }

        /// Compute the minor matrix after removing row and col
        pub fn minor(self: Self, row: usize, col: usize) Mat(r - 1, c - 1, T) {
            var result: Mat(r - 1, c - 1, T) = undefined;

            var cc: usize = 0;
            for (0..c) |j| {
                if (j == col) continue;
                var rr: usize = 0;
                for (0..r) |i| {
                    if (i == row) continue;
                    result.data[cc][rr] = self.data[j][i];
                    rr += 1;
                }
                cc += 1;
            }
            return result;
        }

        /// Inverse. Returns `error.singular` if the matrix has no inverse.
        /// Uses `fastInverse` for 4x4, the adjugate below `lu_min_size`, and LU
        /// factorization (O(n³)) from there on.
        pub fn inverse(self: Self) error{singular}!Self {
            comptime {
                if (r != c) {
                    @compileError("inverse is only defined for square matrices");
                }
            }

            if (r >= lu_min_size) {
                return (try self.lu()).inverse();
            }

            const det_val = self.determinant();
            if (det_val == 0) return error.singular;

            if (r == 1) return .{
                .data = .{
                    .{1 / self.data[0][0]},
                },
            };

            if (r == 4) {
                return fastInverse(self);
            }

            // inverse = adjugate / det, where adjugate(i, j) = cofactor(j, i)
            var inv: Self = undefined;
            inline for (0..r) |i| {
                inline for (0..c) |j| {
                    const sign: T = if (((i + j) % 2) == 0) 1 else -1;
                    inv.set(i, j, sign * self.minor(j, i).determinant() / det_val);
                }
            }

            return inv;
        }

        /// Closed-form 4x4 inverse (no singularity check).
        /// Layout-agnostic: inverse(Mᵀ) = inverse(M)ᵀ, so it works on the
        /// storage directly.
        pub fn fastInverse(self: Self) Self {
            comptime assertMat4("fastInverse");
            const m = self.data;

            const t0 = m[2][2] * m[3][3];
            const t1 = m[3][2] * m[2][3];
            const t2 = m[1][2] * m[3][3];
            const t3 = m[3][2] * m[1][3];
            const t4 = m[1][2] * m[2][3];
            const t5 = m[2][2] * m[1][3];
            const t6 = m[0][2] * m[3][3];
            const t7 = m[3][2] * m[0][3];
            const t8 = m[0][2] * m[2][3];
            const t9 = m[2][2] * m[0][3];
            const t10 = m[0][2] * m[1][3];
            const t11 = m[1][2] * m[0][3];
            const t12 = m[2][0] * m[3][1];
            const t13 = m[3][0] * m[2][1];
            const t14 = m[1][0] * m[3][1];
            const t15 = m[3][0] * m[1][1];
            const t16 = m[1][0] * m[2][1];
            const t17 = m[2][0] * m[1][1];
            const t18 = m[0][0] * m[3][1];
            const t19 = m[3][0] * m[0][1];
            const t20 = m[0][0] * m[2][1];
            const t21 = m[2][0] * m[0][1];
            const t22 = m[0][0] * m[1][1];
            const t23 = m[1][0] * m[0][1];

            var result = Self.diagonal(0.0);

            result.data[0][0] = (t0 * m[1][1] + t3 * m[2][1] + t4 * m[3][1]) - (t1 * m[1][1] + t2 * m[2][1] + t5 * m[3][1]);
            result.data[0][1] = (t1 * m[0][1] + t6 * m[2][1] + t9 * m[3][1]) - (t0 * m[0][1] + t7 * m[2][1] + t8 * m[3][1]);
            result.data[0][2] = (t2 * m[0][1] + t7 * m[1][1] + t10 * m[3][1]) - (t3 * m[0][1] + t6 * m[1][1] + t11 * m[3][1]);
            result.data[0][3] = (t5 * m[0][1] + t8 * m[1][1] + t11 * m[2][1]) - (t4 * m[0][1] + t9 * m[1][1] + t10 * m[2][1]);

            const d = 1.0 / (m[0][0] * result.data[0][0] +
                m[1][0] * result.data[0][1] +
                m[2][0] * result.data[0][2] +
                m[3][0] * result.data[0][3]);

            result.data[0][0] *= d;
            result.data[0][1] *= d;
            result.data[0][2] *= d;
            result.data[0][3] *= d;

            result.data[1][0] = d * ((t1 * m[1][0] + t2 * m[2][0] + t5 * m[3][0]) - (t0 * m[1][0] + t3 * m[2][0] + t4 * m[3][0]));
            result.data[1][1] = d * ((t0 * m[0][0] + t7 * m[2][0] + t8 * m[3][0]) - (t1 * m[0][0] + t6 * m[2][0] + t9 * m[3][0]));
            result.data[1][2] = d * ((t3 * m[0][0] + t6 * m[1][0] + t11 * m[3][0]) - (t2 * m[0][0] + t7 * m[1][0] + t10 * m[3][0]));
            result.data[1][3] = d * ((t4 * m[0][0] + t9 * m[1][0] + t10 * m[2][0]) - (t5 * m[0][0] + t8 * m[1][0] + t11 * m[2][0]));

            result.data[2][0] = d * ((t12 * m[1][3] + t15 * m[2][3] + t16 * m[3][3]) - (t13 * m[1][3] + t14 * m[2][3] + t17 * m[3][3]));
            result.data[2][1] = d * ((t13 * m[0][3] + t18 * m[2][3] + t21 * m[3][3]) - (t12 * m[0][3] + t19 * m[2][3] + t20 * m[3][3]));
            result.data[2][2] = d * ((t14 * m[0][3] + t19 * m[1][3] + t22 * m[3][3]) - (t15 * m[0][3] + t18 * m[1][3] + t23 * m[3][3]));
            result.data[2][3] = d * ((t17 * m[0][3] + t20 * m[1][3] + t23 * m[2][3]) - (t16 * m[0][3] + t21 * m[1][3] + t22 * m[2][3]));

            result.data[3][0] = d * ((t14 * m[2][2] + t17 * m[3][2] + t13 * m[1][2]) - (t16 * m[3][2] + t12 * m[1][2] + t15 * m[2][2]));
            result.data[3][1] = d * ((t20 * m[3][2] + t12 * m[0][2] + t19 * m[2][2]) - (t18 * m[2][2] + t21 * m[3][2] + t13 * m[0][2]));
            result.data[3][2] = d * ((t18 * m[1][2] + t23 * m[3][2] + t15 * m[0][2]) - (t22 * m[3][2] + t14 * m[0][2] + t19 * m[1][2]));
            result.data[3][3] = d * ((t22 * m[2][2] + t16 * m[0][2] + t21 * m[1][2]) - (t20 * m[1][2] + t23 * m[2][2] + t17 * m[0][2]));

            return result;
        }

        /// LU factorization with partial pivoting: `P * A = L * U`.
        /// Factor once with `Mat.lu`, then `solve` as many right-hand sides as needed.
        pub const LU = struct {
            /// L and U packed in one matrix: L strictly below the diagonal
            /// (its unit diagonal is implied), U on and above it.
            factors: Self,
            /// Row `i` of `P * A` is row `perm[i]` of `A`.
            perm: [r]usize,
            /// Parity of the permutation: +1 for an even number of row swaps, -1 for odd.
            sign: T,

            /// Solves `A * x = b` by forward and back substitution. O(n²).
            pub fn solve(self: LU, b: vec.Vec(r, T)) vec.Vec(r, T) {
                const m = self.factors.data;
                var x: vec.Vec(r, T) = undefined;
                for (0..r) |i| x.data[i] = b.data[self.perm[i]];

                // L * y = P * b (unit lower triangular), column by column
                for (0..r) |k| {
                    for (k + 1..r) |i| x.data[i] -= m[k][i] * x.data[k];
                }
                // U * x = y, column by column from the last
                var k: usize = r;
                while (k > 0) {
                    k -= 1;
                    x.data[k] /= m[k][k];
                    for (0..k) |i| x.data[i] -= m[k][i] * x.data[k];
                }
                return x;
            }

            /// Determinant of `A`: the product of U's diagonal, times the permutation sign. O(n).
            pub fn determinant(self: LU) T {
                var det = self.sign;
                for (0..r) |i| det *= self.factors.data[i][i];
                return det;
            }

            /// Inverse of `A`: column `j` is the solution of `A * x = e_j`. O(n³).
            /// To compute `A⁻¹ * b`, `solve(b)` is faster and more accurate.
            pub fn inverse(self: LU) Self {
                var inv: Self = undefined;
                for (0..r) |j| {
                    var e = vec.Vec(r, T).zero();
                    e.data[j] = 1;
                    inv.data[j] = self.solve(e).data;
                }
                return inv;
            }
        };

        /// LU factorization with partial pivoting (Doolittle). O(n³).
        /// Returns `error.singular` if a pivot is exactly zero.
        pub fn lu(self: Self) error{singular}!LU {
            comptime {
                if (r != c) {
                    @compileError("lu is only defined for square matrices");
                }
            }

            var result: LU = .{ .factors = self, .perm = undefined, .sign = 1 };
            const m = &result.factors.data;
            for (0..r) |i| result.perm[i] = i;

            for (0..r) |k| {
                // pivot: largest magnitude in column k, at or below the diagonal
                var p = k;
                for (k + 1..r) |i| {
                    if (@abs(m[k][i]) > @abs(m[k][p])) p = i;
                }
                if (m[k][p] == 0) return error.singular;

                if (p != k) {
                    for (0..c) |j| std.mem.swap(T, &m[j][k], &m[j][p]);
                    std.mem.swap(usize, &result.perm[k], &result.perm[p]);
                    result.sign = -result.sign;
                }

                // multipliers of L, then the Schur complement update,
                // column by column so the inner loop is contiguous
                const inv_pivot = 1 / m[k][k];
                for (k + 1..r) |i| m[k][i] *= inv_pivot;
                for (k + 1..c) |j| {
                    const ukj = m[j][k];
                    for (k + 1..r) |i| m[j][i] -= m[k][i] * ukj;
                }
            }
            return result;
        }

        /// Solves `self * x = b`. Shorthand for `(try self.lu()).solve(b)`;
        /// to solve several right-hand sides with the same matrix, keep the `LU`.
        pub fn solve(self: Self, b: vec.Vec(r, T)) error{singular}!vec.Vec(r, T) {
            return (try self.lu()).solve(b);
        }

        /// Rotation matrix from a quaternion. Defined for 3x3 and 4x4 matrices.
        /// `q` should be normalized.
        pub fn fromQuaternion(q: Quaternion(T)) Self {
            comptime assertRotationSize("fromQuaternion");

            // From https://www.euclideanspace.com/maths/geometry/rotations/conversions/quaternionToMatrix/index.htm
            var result = Self.identity();

            result.set(0, 0, 1 - 2 * q.y * q.y - 2 * q.z * q.z);
            result.set(0, 1, 2 * q.x * q.y - 2 * q.z * q.w);
            result.set(0, 2, 2 * q.x * q.z + 2 * q.y * q.w);

            result.set(1, 0, 2 * q.x * q.y + 2 * q.z * q.w);
            result.set(1, 1, 1 - 2 * q.x * q.x - 2 * q.z * q.z);
            result.set(1, 2, 2 * q.y * q.z - 2 * q.x * q.w);

            result.set(2, 0, 2 * q.x * q.z - 2 * q.y * q.w);
            result.set(2, 1, 2 * q.y * q.z + 2 * q.x * q.w);
            result.set(2, 2, 1 - 2 * q.x * q.x - 2 * q.y * q.y);

            return result;
        }

        /// Rotation matrix from Euler angles. Defined for 3x3 and 4x4 matrices.
        /// `angles` are in sequence order; see `zlg.euler` for the conventions.
        pub fn fromEuler(angles: vec.Vec(3, T), order: EulerOrder, frame: EulerFrame) Self {
            comptime assertRotationSize("fromEuler");
            return Self.fromQuaternion(Quaternion(T).fromEuler(angles, order, frame));
        }

        /// Rotation of `angle` radians about `axis`. Defined for 3x3 and 4x4 matrices.
        ///
        /// `axis` must be normalized (checked in Debug and ReleaseSafe builds).
        ///
        /// There is a single rotation function for both handedness conventions:
        /// the same matrix rotates counter-clockwise (right-hand rule) in a
        /// right-handed coordinate system and clockwise (left-hand rule) in a
        /// left-handed one, as in GLM and DirectXMath.
        pub fn rotation(axis: vec.Vec(3, T), angle: T) Self {
            comptime assertRotationSize("rotation");
            if (std.debug.runtime_safety and !axis.isNormalized()) @panic("rotation axis must be normalized");

            var result = Self.identity();

            const cos_a = @cos(angle);
            const sin_a = @sin(angle);
            const omc = 1.0 - cos_a;

            const x = axis.data[0];
            const y = axis.data[1];
            const z = axis.data[2];

            result.set(0, 0, x * x * omc + cos_a);
            result.set(0, 1, x * y * omc - z * sin_a);
            result.set(0, 2, x * z * omc + y * sin_a);

            result.set(1, 0, y * x * omc + z * sin_a);
            result.set(1, 1, y * y * omc + cos_a);
            result.set(1, 2, y * z * omc - x * sin_a);

            result.set(2, 0, z * x * omc - y * sin_a);
            result.set(2, 1, z * y * omc + x * sin_a);
            result.set(2, 2, z * z * omc + cos_a);

            return result;
        }

        fn assertRotationSize(comptime name: []const u8) void {
            if (r != c or (r != 3 and r != 4)) {
                @compileError(name ++ " is only defined for 3x3 and 4x4 matrices");
            }
        }

        fn assertMat4(comptime name: []const u8) void {
            if (r != 4 or c != 4) {
                @compileError(name ++ " is only defined for 4x4 matrices");
            }
        }

        /// Right-handed view matrix: the camera looks down -Z, +Y is up, +X is right.
        /// Same as GLM `lookAtRH` and DirectXMath `XMMatrixLookAtRH`.
        pub fn lookAtRH(eye: vec.Vec(3, T), target: vec.Vec(3, T), up: vec.Vec(3, T)) Self {
            comptime assertMat4("lookAtRH");

            const f = target.sub(eye).normalize();
            const s = f.cross(up).normalize();
            const u = s.cross(f);

            return Self.fromRows(.{
                .{ s.data[0], s.data[1], s.data[2], -s.dot(eye) },
                .{ u.data[0], u.data[1], u.data[2], -u.dot(eye) },
                .{ -f.data[0], -f.data[1], -f.data[2], f.dot(eye) },
                .{ 0, 0, 0, 1 },
            });
        }

        /// Left-handed view matrix: the camera looks down +Z, +Y is up, +X is right.
        /// Same as GLM `lookAtLH` and DirectXMath `XMMatrixLookAtLH`.
        pub fn lookAtLH(eye: vec.Vec(3, T), target: vec.Vec(3, T), up: vec.Vec(3, T)) Self {
            comptime assertMat4("lookAtLH");

            const f = target.sub(eye).normalize();
            const s = up.cross(f).normalize();
            const u = f.cross(s);

            return Self.fromRows(.{
                .{ s.data[0], s.data[1], s.data[2], -s.dot(eye) },
                .{ u.data[0], u.data[1], u.data[2], -u.dot(eye) },
                .{ f.data[0], f.data[1], f.data[2], -f.dot(eye) },
                .{ 0, 0, 0, 1 },
            });
        }

        /// Right-handed orthographic projection (view space looks down -Z).
        /// `near` and `far` are positive distances in front of the camera.
        pub fn orthographicRH(left: T, right: T, bottom: T, top: T, near: T, far: T, depth: DepthRange) Self {
            comptime assertMat4("orthographicRH");
            return orthographic(left, right, bottom, top, near, far, depth, -1);
        }

        /// Left-handed orthographic projection (view space looks down +Z).
        /// `near` and `far` are positive distances in front of the camera.
        pub fn orthographicLH(left: T, right: T, bottom: T, top: T, near: T, far: T, depth: DepthRange) Self {
            comptime assertMat4("orthographicLH");
            return orthographic(left, right, bottom, top, near, far, depth, 1);
        }

        /// `forward` is the sign of view-space z in front of the camera (-1 RH, +1 LH).
        fn orthographic(left: T, right: T, bottom: T, top: T, near: T, far: T, depth: DepthRange, comptime forward: T) Self {
            const rl = right - left;
            const tb = top - bottom;
            const zn, const zf = depth.ndc(T);
            // ndc_z = a * distance + b, with ndc_z(near) = zn and ndc_z(far) = zf
            const a = (zf - zn) / (far - near);
            const b = (zn * far - zf * near) / (far - near);

            return Self.fromRows(.{
                .{ 2 / rl, 0, 0, -(right + left) / rl },
                .{ 0, 2 / tb, 0, -(top + bottom) / tb },
                .{ 0, 0, forward * a, b },
                .{ 0, 0, 0, 1 },
            });
        }

        /// Right-handed perspective projection (view space looks down -Z).
        ///
        /// `fov` is the vertical field of view in radians, `aspect` is width / height,
        /// `near` and `far` are positive distances in front of the camera.
        /// Pass `far = std.math.inf(T)` for an infinite far plane (best combined
        /// with `.one_to_zero`).
        pub fn perspectiveRH(fov: T, aspect: T, near: T, far: T, depth: DepthRange) Self {
            comptime assertMat4("perspectiveRH");
            return perspective(fov, aspect, near, far, depth, -1);
        }

        /// Left-handed perspective projection (view space looks down +Z).
        ///
        /// `fov` is the vertical field of view in radians, `aspect` is width / height,
        /// `near` and `far` are positive distances in front of the camera.
        /// Pass `far = std.math.inf(T)` for an infinite far plane (best combined
        /// with `.one_to_zero`).
        pub fn perspectiveLH(fov: T, aspect: T, near: T, far: T, depth: DepthRange) Self {
            comptime assertMat4("perspectiveLH");
            return perspective(fov, aspect, near, far, depth, 1);
        }

        /// `forward` is the sign of view-space z in front of the camera (-1 RH, +1 LH).
        fn perspective(fov: T, aspect: T, near: T, far: T, depth: DepthRange, comptime forward: T) Self {
            const f = 1 / @tan(fov / 2);
            const zn, const zf = depth.ndc(T);
            // clip_w = distance, ndc_z = a + b / distance,
            // with ndc_z(near) = zn and ndc_z(far) = zf
            const a, const b = if (math.isInf(far)) .{
                zf,
                (zn - zf) * near,
            } else .{
                (zf * far - zn * near) / (far - near),
                (zn - zf) * near * far / (far - near),
            };

            return Self.fromRows(.{
                .{ f / aspect, 0, 0, 0 },
                .{ 0, f, 0, 0 },
                .{ 0, 0, forward * a, b },
                .{ 0, 0, forward, 0 },
            });
        }

        pub fn translation(x: T, y: T, z: T) Self {
            comptime assertMat4("translation");

            return Self.fromRows(.{
                .{ 1, 0, 0, x },
                .{ 0, 1, 0, y },
                .{ 0, 0, 1, z },
                .{ 0, 0, 0, 1 },
            });
        }

        pub fn translationVec3(v: vec.Vec(3, T)) Self {
            comptime assertMat4("translationVec3");

            return Self.translation(v.data[0], v.data[1], v.data[2]);
        }

        pub fn scaling(x: T, y: T, z: T) Self {
            comptime assertMat4("scaling");

            return Self.fromRows(.{
                .{ x, 0, 0, 0 },
                .{ 0, y, 0, 0 },
                .{ 0, 0, z, 0 },
                .{ 0, 0, 0, 1 },
            });
        }

        pub fn scalingVec3(v: vec.Vec(3, T)) Self {
            comptime assertMat4("scalingVec3");

            return Self.scaling(v.data[0], v.data[1], v.data[2]);
        }

        /// Translation, rotation and scale of an affine 4x4 transform.
        pub const TRS = struct {
            translation: vec.Vec(3, T),
            rotation: Quaternion(T),
            scale: vec.Vec(3, T),
        };

        /// `T * R * S`: scales, then rotates, then translates.
        /// Same result as `translationVec3(t).mul(fromQuaternion(q)).mul(scalingVec3(s))`,
        /// without the two matrix products. `rotation` should be normalized.
        pub fn fromTRS(trs: TRS) Self {
            comptime assertMat4("fromTRS");
            var result = Self.fromQuaternion(trs.rotation);
            inline for (0..3) |j| {
                inline for (0..3) |i| result.data[j][i] *= trs.scale.data[j];
            }
            result.data[3] = trs.translation.extend(1).data;
            return result;
        }

        /// Splits an affine 4x4 transform into translation, rotation and scale,
        /// the inverse of `fromTRS`.
        ///
        /// The upper-left 3x3 must be a rotation times a scale, with no shear
        /// and no zero scale. A mirroring transform (negative determinant) is
        /// returned with a negative x scale.
        pub fn decompose(self: Self) TRS {
            comptime assertMat4("decompose");
            const a = self.column3(0);
            const b = self.column3(1);
            const cc = self.column3(2);

            var s = vec.Vec(3, T){ .data = .{ a.len(), b.len(), cc.len() } };
            if (a.dot(b.cross(cc)) < 0) s.data[0] = -s.data[0];

            const rot = Mat(3, 3, T).fromCols(.{
                a.scale(1 / s.data[0]).data,
                b.scale(1 / s.data[1]).data,
                cc.scale(1 / s.data[2]).data,
            });
            return .{
                .translation = self.column3(3),
                .rotation = Quaternion(T).fromMat3(rot),
                .scale = s,
            };
        }

        /// Matrix that transforms normals: the inverse transpose of the upper-left
        /// 3x3. Defined for 3x3 and 4x4 matrices, returns a 3x3.
        ///
        /// Needed when the transform has non-uniform scale; for rotations and
        /// uniform scale, `transformDirection` already gives the right direction.
        /// The upper-left 3x3 must be invertible.
        pub fn normalMatrix(self: Self) Mat(3, 3, T) {
            comptime assertRotationSize("normalMatrix");
            // columns a, b, c: inverse(M)^T = [b × c, c × a, a × b] / det
            const a = self.column3(0);
            const b = self.column3(1);
            const cc = self.column3(2);
            const bc = b.cross(cc);
            const inv_det = 1 / a.dot(bc);
            return Mat(3, 3, T).fromCols(.{
                bc.scale(inv_det).data,
                cc.cross(a).scale(inv_det).data,
                a.cross(b).scale(inv_det).data,
            });
        }

        /// First 3 elements of column `j`.
        fn column3(self: Self, comptime j: usize) vec.Vec(3, T) {
            return .{ .data = self.data[j][0..3].* };
        }

        /// 2D translation as a 3x3 affine transform (homogeneous 2D).
        pub fn translation2d(x: T, y: T) Self {
            comptime assertMat3("translation2d");
            return Self.fromRows(.{
                .{ 1, 0, x },
                .{ 0, 1, y },
                .{ 0, 0, 1 },
            });
        }

        /// 2D scale as a 3x3 affine transform (homogeneous 2D).
        pub fn scaling2d(x: T, y: T) Self {
            comptime assertMat3("scaling2d");
            return Self.fromRows(.{
                .{ x, 0, 0 },
                .{ 0, y, 0 },
                .{ 0, 0, 1 },
            });
        }

        /// 2D rotation of `angle` radians, counter-clockwise when +y is up.
        /// Defined for 2x2 matrices and 3x3 affine transforms (homogeneous 2D).
        pub fn rotation2d(angle: T) Self {
            comptime {
                if (r != c or (r != 2 and r != 3)) @compileError("rotation2d is only defined for 2x2 and 3x3 matrices");
            }
            const cos_a = @cos(angle);
            const sin_a = @sin(angle);
            return Mat(2, 2, T).fromRows(.{
                .{ cos_a, -sin_a },
                .{ sin_a, cos_a },
            }).resize(r, c);
        }

        fn assertMat3(comptime name: []const u8) void {
            if (r != 3 or c != 3) {
                @compileError(name ++ " is only defined for 3x3 matrices");
            }
        }
    };
}
