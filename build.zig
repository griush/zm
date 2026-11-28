const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    // zsl module
    const zsl = b.addModule("zsl", .{
        .root_source_file = b.path("src/zsl.zig"),
        .target = target,
    });

    // zlg module
    const zlg = b.addModule("zlg", .{
        .root_source_file = b.path("src/zlg.zig"),
        .target = target,
    });

    // zgm module
    const zgm = b.addModule("zgm", .{
        .root_source_file = b.path("src/zgm.zig"),
        .target = target,
        .imports = &.{
            .{ .name = "zlg", .module = zlg },
        },
    });

    // tests step
    const test_step = b.step("test", "Run zm tests");
    const tests = b.addTest(.{
        .name = "zm-tests",
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/tests.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "zsl", .module = zsl },
                .{ .name = "zlg", .module = zlg },
                .{ .name = "zgm", .module = zgm },
            },
        }),
    });

    b.installArtifact(tests);
    test_step.dependOn(&b.addRunArtifact(tests).step);

    // benchmark step
    const benchmark_step = b.step("benchmark", "Run zm benchmark");
    const benchmark = b.addExecutable(.{
        .name = "zm-benchmark",
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/benchmark.zig"),
            .target = target,
            .optimize = .ReleaseFast,
            .imports = &.{
                .{ .name = "zsl", .module = zsl },
                .{ .name = "zlg", .module = zlg },
                .{ .name = "zgm", .module = zgm },
            },
        }),
    });
    b.installArtifact(benchmark);
    benchmark_step.dependOn(&b.addRunArtifact(benchmark).step);

    // example step
    const example_step = b.step("demo", "Run zm demo example");
    const example = b.addExecutable(.{
        .name = "zm-demo",
        .root_module = b.createModule(.{
            .root_source_file = b.path("examples/demo.zig"),
            .target = target,
            .imports = &.{
                .{ .name = "zsl", .module = zsl },
                .{ .name = "zlg", .module = zlg },
                .{ .name = "zgm", .module = zgm },
            },
        }),
    });
    b.installArtifact(example);
    example_step.dependOn(&b.addRunArtifact(example).step);

    // sandbox executable
    const sandbox_step = b.step("sb", "Run the sandbox");
    const sandbox = b.addExecutable(.{
        .name = "zm-sb",
        .root_module = b.createModule(.{
            .root_source_file = b.path("test/sandbox.zig"),
            .target = target,
            .imports = &.{
                .{ .name = "zsl", .module = zsl },
                .{ .name = "zlg", .module = zlg },
                .{ .name = "zgm", .module = zgm },
            },
        }),
    });
    b.installArtifact(sandbox);
    sandbox_step.dependOn(&b.addRunArtifact(sandbox).step);
}
