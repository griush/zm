const vec = @import("zlg").vec;

pub fn Ray(d: comptime_int, comptime T: type) type {
    const type_info = @typeInfo(T);
    comptime switch (type_info) {
        .float => {},
        else => @compileError("Ray is not implemented for type " ++ @typeName(T)),
    };

    if (d <= 0) {
        @compileError("Ray dimension must be > 0");
    }

    return extern struct {
        const Self = @This();

        const V = vec.Vec(d, T);

        origin: V,
        direction: V,

        pub fn init(origin: V, direction: V) Self {
            return Self{
                .origin = origin,
                .direction = direction,
            };
        }

        pub fn at(self: *const Self, t: T) V {
            return self.origin.add(self.direction.scale(t));
        }
    };
}
