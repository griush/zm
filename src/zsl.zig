//! zsl - Zig scalar library, part of zm.

const std = @import("std");

pub const EaseType = enum {
    linear,
    ease_in,
    ease_out,
    ease_in_out,
};

/// Eases from `a` to `b`. `a`, `b` and `t` must be floats (or comptime numbers)
/// and resolve to a common type. `t` should be between 0 and 1.
pub fn ease(a: anytype, b: anytype, t: anytype, ease_type: EaseType) @TypeOf(a, b, t) {
    return switch (ease_type) {
        .linear => std.math.lerp(a, b, t),
        .ease_in => std.math.lerp(a, b, t * t),
        .ease_out => std.math.lerp(a, b, 1 - (1 - t) * (1 - t)),
        .ease_in_out => std.math.lerp(a, b, -(std.math.cos(std.math.pi * t) - 1.0) / 2.0),
    };
}

/// Logistic sigmoid. `x` must be a float or a `@Vector` of floats.
pub fn sigmoid(x: anytype) @TypeOf(x) {
    const T = @TypeOf(x);
    const one: T = if (@typeInfo(T) == .vector) @splat(1) else 1;
    return one / (one + @exp(-x));
}
