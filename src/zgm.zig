//! zgm - Zig geometry module, part of zm.
//! For all types, the default is f64. Type names ending with `f` are f32.

// ray namespace
pub const ray = @import("zgm/ray.zig");
pub const Ray = ray.Ray;

// ray builtins
pub const Ray2f = ray.Ray(2, f32);
pub const Ray2 = ray.Ray(2, f64);

pub const Ray3f = ray.Ray(3, f32);
pub const Ray3 = ray.Ray(3, f64);

// aabb namespace
pub const aabb = @import("zgm/aabb.zig");
pub const AABB = aabb.AABB;

// aabb builtins
pub const AABB2f = aabb.AABB(2, f32);
pub const AABB2 = aabb.AABB(2, f64);

pub const AABB3f = aabb.AABB(3, f32);
pub const AABB3 = aabb.AABB(3, f64);
