// file to play around with stuff
const std = @import("std");
const zlg = @import("zlg");
const zgm = @import("zgm");

const Color = zlg.Vec3f;

const aspect_ratio = 16.0 / 9.0;
const image_width: u32 = 400;
const image_widthf: comptime_float = @floatFromInt(image_width);

const sky_top = Color.splat(1.0);
const sky_bot = Color{ .data = .{ 0.5, 0.7, 1.0 } };

const sphere: zgm.Sphere3f = .init(zlg.Vec3f{ .data = .{ -1, 0, -2 } }, 0.5);
const box: zgm.AABB3f = .init(zlg.Vec3f{ .data = .{ 1, -1, -1 } }, zlg.Vec3f{ .data = .{ 1.5, 0, -2 } });

fn ray_color(r: *const zgm.Ray3f) Color {
    if (zgm.Intersect3f.raySphere(r.*, sphere, 0, std.math.inf(f32)) != null) {
        return Color{ .data = .{ 1, 0, 0 } };
    }

    if (zgm.Intersect3f.rayAABB(r.*, box, 0, std.math.inf(f32)) != null) {
        return Color{ .data = .{ 1, 0, 1 } };
    }

    const dir = r.direction.normalize();
    const a = 0.5 * (dir.y() + 1.0);
    return Color.lerp(sky_top, sky_bot, a);
}

fn write_color(writer: *std.Io.Writer, col: Color) !void {
    const ir: i32 = @trunc(col.x() * 255.999);
    const ig: i32 = @trunc(col.y() * 255.999);
    const ib: i32 = @trunc(col.z() * 255.999);
    try writer.print("{} {} {}\n", .{ ir, ig, ib });
}

fn render(writer: *std.Io.Writer, width: u32, height: u32) !void {
    try writer.print("P3\n", .{});
    try writer.print("{} {}\n255\n", .{ width, height });

    const widthf: f32 = @floatFromInt(width);
    const heightf: f32 = @floatFromInt(height);

    const focal_length: f32 = 1.0;
    const viewport_height: f32 = 2.0;
    const viewport_width: f32 = viewport_height * (widthf / heightf);
    const camera_center = zlg.Vec3f.zero();

    const viewport_u = zlg.Vec3f{ .data = .{ viewport_width, 0, 0 } };
    const viewport_v = zlg.Vec3f{ .data = .{ 0, -viewport_height, 0 } };

    const pixel_delta_u = viewport_u.scale(1.0 / widthf);
    const pixel_delta_v = viewport_v.scale(1.0 / heightf);

    const viewport_upper_left = camera_center
        .sub(zlg.Vec3f{ .data = .{ 0, 0, focal_length } })
        .sub(viewport_u.scale(0.5))
        .sub(viewport_v.scale(0.5));
    const pixel00_loc = viewport_upper_left.add(pixel_delta_u.add(pixel_delta_v).scale(0.5));

    for (0..height) |j| {
        std.debug.print("\rScanlines remaining: {} ", .{height - j});
        const jf: f32 = @floatFromInt(j);
        for (0..width) |i| {
            const if_: f32 = @floatFromInt(i);
            const pixel_center = pixel00_loc
                .add(pixel_delta_u.scale(if_))
                .add(pixel_delta_v.scale(jf));
            const ray_direction = pixel_center.sub(camera_center);
            const r = zgm.Ray3f.init(camera_center, ray_direction);

            const pixel_color = ray_color(&r);
            try write_color(writer, pixel_color);
        }
    }

    try writer.flush();
    std.debug.print("\rDone.                                                \n", .{});
}

pub fn main(init: std.process.Init) !void {
    var stdout_buffer: [1024]u8 = undefined;
    var stdout_file_writer: std.Io.File.Writer = .init(.stdout(), init.io, &stdout_buffer);
    const stdout_writer = &stdout_file_writer.interface;

    var image_height: u32 = @trunc(image_widthf / aspect_ratio);
    image_height = if (image_height < 1) 1 else image_height;

    try render(stdout_writer, image_width, image_height);
}
