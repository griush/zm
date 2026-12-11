const vec = @import("zlg").vec;

/// Axis-aligned bounding box in `dimensions`-dimensional space.
pub fn AABB(d: comptime_int, T: type) type {
    const type_info = @typeInfo(T);
    comptime switch (type_info) {
        .float => {},
        else => @compileError("AABB is not implemented for type " ++ @typeName(T)),
    };

    return extern struct {
        const V: type = vec.Vec(d, T);

        const Self = @This();

        min: V,
        max: V,

        pub fn init(min: V, max: V) Self {
            return Self{
                .min = min,
                .max = max,
            };
        }

        /// Returns `true` if `p` is in the AABB.
        /// If `p` is at the edge, returns `true`.
        pub fn containsPoint(self: Self, p: V) bool {
            inline for (0..d) |i| {
                if (p.data[i] < self.min.data[i] or p.data[i] > self.max.data[i]) return false;
            }
            return true;
        }

        /// Returns `true` if `other` is fully contained inside `self`.
        pub fn containsAABB(self: Self, other: Self) bool {
            return self.containsPoint(other.min) and self.containsPoint(other.max);
        }

        /// Returns the center of the AABB.
        pub fn center(self: Self) V {
            return self.min.add(self.max).scale(0.5);
        }

        /// Returns a vector with the size of the AABB.
        pub fn size(self: Self) V {
            return self.max.sub(self.min);
        }
    };
}

/// Sphere in `d`-dimensional space (a circle when `d == 2`).
pub fn Sphere(d: comptime_int, T: type) type {
    const type_info = @typeInfo(T);
    comptime switch (type_info) {
        .float => {},
        else => @compileError("Sphere is not implemented for type " ++ @typeName(T)),
    };

    return extern struct {
        const Self = @This();

        const V = vec.Vec(d, T);

        center: V,
        radius: T,

        pub fn init(center: V, radius: T) Self {
            return Self{
                .center = center,
                .radius = radius,
            };
        }
    };
}
