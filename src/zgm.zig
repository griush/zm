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

// shapes namespace
pub const shapes = @import("zgm/shapes.zig");

// shapes builtins
pub const AABB2f = shapes.AABB(2, f32);
pub const AABB2 = shapes.AABB(2, f64);

pub const AABB3f = shapes.AABB(3, f32);
pub const AABB3 = shapes.AABB(3, f64);

pub const Sphere2f = shapes.Sphere(2, f32);
pub const Sphere2 = shapes.Sphere(2, f64);

pub const Sphere3f = shapes.Sphere(3, f32);
pub const Sphere3 = shapes.Sphere(3, f64);

// intersect namespace
pub const intersect = @import("zgm/intersect.zig");
pub const Intersect = intersect.Intersect;

// intersect builtins
pub const Intersect2f = intersect.Intersect(2, f32);
pub const Intersect2 = intersect.Intersect(2, f64);

pub const Intersect3f = intersect.Intersect(3, f32);
pub const Intersect3 = intersect.Intersect(3, f64);
