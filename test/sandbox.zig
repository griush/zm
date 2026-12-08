// file to play around with stuff
const std = @import("std");
const zlg = @import("zlg");

pub fn main() !void {
    const a = zlg.Mat3.fromRows(.{
        .{ 2, -1, 0 },
        .{ -1, 3, -1 },
        .{ 0, -1, 2 },
    });

    // one-off: a single right-hand side, factor and solve in one go
    var y = zlg.Vec3.zero();
    y.data[0] = 10;
    const x = try a.solve(y);
    std.debug.print("x      = {any}\n", .{x.data});
    std.debug.print("a * x  = {any}  (should be y)\n", .{a.mulVec(x).data});

    // same matrix, many right-hand sides: factor once, solve each in O(n²)
    const f = try a.lu();
    const rhs = [_]zlg.Vec3{
        .{ .data = .{ 1, 0, 0 } },
        .{ .data = .{ 0, 1, 0 } },
        .{ .data = .{ 0, 0, 1 } },
    };
    for (rhs) |b| {
        std.debug.print("solve {any} -> {any}\n", .{ b.data, f.solve(b).data });
    }

    // the factorization also gives the determinant for free
    std.debug.print("det LU = {d}, det Laplace = {d}\n", .{ f.determinant(), a.determinant() });

    // singular: row 2 is 2 * row 1
    const s = zlg.Mat3.fromRows(.{
        .{ 1, 2, 3 },
        .{ 2, 4, 6 },
        .{ 0, 0, 1 },
    });
    if (s.solve(y)) |sx| {
        std.debug.print("singular solved?! {any}\n", .{sx.data});
    } else |err| {
        std.debug.print("singular matrix: {s}\n", .{@errorName(err)});
    }
}
