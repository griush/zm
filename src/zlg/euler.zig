//! Euler angle conventions.
//!
//! An Euler rotation is three rotations about coordinate axes, described by:
//! - an `EulerOrder`: which axes, in which sequence (e.g. `.zyx`, `.zxz`), and
//! - an `EulerFrame`: whether each rotation is about the body's own (moving)
//!   axes, or about the fixed world axes.
//!
//! Angles are always given in sequence order: `angles.data[0]` is the angle of
//! the first rotation in the sequence, `angles.data[1]` the second, and so on.
//! For example, aerospace yaw-pitch-roll is `.zyx`, `.intrinsic`, with
//! `angles = (yaw, pitch, roll)`.
//!
//! This matches SciPy's `Rotation.from_euler`: SciPy's uppercase sequences
//! (`"ZYX"`) are `.intrinsic`, lowercase (`"zyx"`) are `.extrinsic`.

/// Rotation axis sequence.
///
/// Tait-Bryan sequences (three different axes) are common in vehicles, games
/// and cameras (yaw/pitch/roll). Proper Euler sequences (first and last axis
/// equal) are common in rigid-body mechanics, robotics and crystallography.
pub const EulerOrder = enum {
    // Tait-Bryan
    xyz,
    xzy,
    yxz,
    yzx,
    zxy,
    zyx,
    // proper Euler
    xyx,
    xzx,
    yxy,
    yzy,
    zxz,
    zyz,

    /// Axis indices (0 = x, 1 = y, 2 = z) of the three rotations, in sequence order.
    pub fn axes(self: EulerOrder) [3]u2 {
        return switch (self) {
            .xyz => .{ 0, 1, 2 },
            .xzy => .{ 0, 2, 1 },
            .yxz => .{ 1, 0, 2 },
            .yzx => .{ 1, 2, 0 },
            .zxy => .{ 2, 0, 1 },
            .zyx => .{ 2, 1, 0 },
            .xyx => .{ 0, 1, 0 },
            .xzx => .{ 0, 2, 0 },
            .yxy => .{ 1, 0, 1 },
            .yzy => .{ 1, 2, 1 },
            .zxz => .{ 2, 0, 2 },
            .zyz => .{ 2, 1, 2 },
        };
    }

    /// `true` for proper Euler sequences (first axis == last axis).
    pub fn isProperEuler(self: EulerOrder) bool {
        const a = self.axes();
        return a[0] == a[2];
    }
};

/// Which frame each of the three rotations is taken about.
pub const EulerFrame = enum {
    /// About the body's axes, which move with each rotation.
    /// `R = R0 * R1 * R2`.
    intrinsic,
    /// About the fixed world axes.
    /// `R = R2 * R1 * R0`.
    /// Extrinsic `abc` with angles `(p, q, r)` equals intrinsic `cba` with `(r, q, p)`.
    extrinsic,
};
