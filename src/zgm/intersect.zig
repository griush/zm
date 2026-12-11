//! Intersection tests between geometric primitives.
//! Ray tests return the ray parameter `t` of the nearest hit in `[t_min, t_max]`,
//! or `null` on a miss. Use `ray.at(t)` to get the hit point.

const std = @import("std");
const math = std.math;

const Ray = @import("ray.zig").Ray;
const shapes = @import("shapes.zig");
const Sphere = shapes.Sphere;
const AABB = shapes.AABB;

/// Intersection tests for `d`-dimensional primitives with scalar type `T`.
pub fn Intersect(d: comptime_int, T: type) type {
    const type_info = @typeInfo(T);
    comptime switch (type_info) {
        .float => {},
        else => @compileError("Intersect is not implemented for type " ++ @typeName(T)),
    };

    return struct {
        /// Ray vs. sphere. Returns the nearest `t` in `[t_min, t_max]`, or `null`.
        /// If the ray starts inside the sphere, the exit point is returned.
        /// `direction` does not need to be normalized.
        pub fn raySphere(r: Ray(d, T), s: Sphere(d, T), t_min: T, t_max: T) ?T {
            const oc = s.center.sub(r.origin);
            const a = r.direction.dot(r.direction);
            const h = r.direction.dot(oc);
            const c = oc.dot(oc) - s.radius * s.radius;
            const dis = h * h - a * c;
            if (dis < 0) return null;

            const sq = @sqrt(dis);
            var t = (h - sq) / a;
            if (t < t_min or t > t_max) {
                t = (h + sq) / a;
                if (t < t_min or t > t_max) return null;
            }
            return t;
        }

        /// Ray vs. AABB (slab method). Returns the nearest `t` in `[t_min, t_max]`, or `null`.
        /// If the ray starts inside the box, the exit point is returned.
        /// Touching an edge or face counts as a hit.
        pub fn rayAABB(r: Ray(d, T), b: AABB(d, T), t_min: T, t_max: T) ?T {
            var enter = -math.inf(T);
            var exit = math.inf(T);
            inline for (0..d) |i| {
                const o = r.origin.data[i];
                const dir = r.direction.data[i];
                const lo = b.min.data[i];
                const hi = b.max.data[i];
                if (dir == 0) {
                    if (o < lo or o > hi) return null;
                } else {
                    const inv = 1 / dir;
                    var t0 = (lo - o) * inv;
                    var t1 = (hi - o) * inv;
                    if (t0 > t1) std.mem.swap(T, &t0, &t1);
                    enter = @max(enter, t0);
                    exit = @min(exit, t1);
                    if (enter > exit) return null;
                }
            }
            if (enter >= t_min and enter <= t_max) return enter;
            if (exit >= t_min and exit <= t_max) return exit;
            return null;
        }

        /// AABB vs. AABB. Touching boxes count as intersecting.
        pub fn aabbAABB(a: AABB(d, T), b: AABB(d, T)) bool {
            inline for (0..d) |i| {
                if (a.max.data[i] < b.min.data[i] or a.min.data[i] > b.max.data[i]) return false;
            }
            return true;
        }

        /// Sphere vs. sphere. Touching spheres count as intersecting.
        pub fn sphereSphere(a: Sphere(d, T), b: Sphere(d, T)) bool {
            const diff = b.center.sub(a.center);
            const r = a.radius + b.radius;
            return diff.dot(diff) <= r * r;
        }

        /// Sphere vs. AABB. Touching counts as intersecting.
        pub fn sphereAABB(s: Sphere(d, T), b: AABB(d, T)) bool {
            // squared distance from the sphere center to the closest point of the box
            var dist2: T = 0;
            inline for (0..d) |i| {
                const c = s.center.data[i];
                const closest = math.clamp(c, b.min.data[i], b.max.data[i]);
                dist2 += (c - closest) * (c - closest);
            }
            return dist2 <= s.radius * s.radius;
        }
    };
}
