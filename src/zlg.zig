const std = @import("std");

pub const Axis = enum { x, y, z, w };

// rotation conventions
pub const euler = @import("zlg/euler.zig");
pub const EulerOrder = euler.EulerOrder;
pub const EulerFrame = euler.EulerFrame;

// vec namespace
pub const vec = @import("zlg/vec.zig");
pub const Vec = vec.Vec;

// vec builtins
pub const Vec2f = Vec(2, f32);
pub const Vec2 = Vec(2, f64);

pub const Vec3f = Vec(3, f32);
pub const Vec3 = Vec(3, f64);

pub const Vec4f = Vec(4, f32);
pub const Vec4 = Vec(4, f64);

// matrix namespace
pub const matrix = @import("zlg/matrix.zig");
pub const Mat = matrix.Mat;

// matrix builtins
pub const Mat2f = Mat(2, 2, f32);
pub const Mat2 = Mat(2, 2, f64);

pub const Mat3f = Mat(3, 3, f32);
pub const Mat3 = Mat(3, 3, f64);

pub const Mat4f = Mat(4, 4, f32);
pub const Mat4 = Mat(4, 4, f64);

// quaternion namespace
pub const quaternion = @import("zlg/quaternion.zig");
pub const Quaternion = quaternion.Quaternion;

// quaternion builtins
pub const Quatf = quaternion.Quaternion(f32);
pub const Quat = quaternion.Quaternion(f64);
