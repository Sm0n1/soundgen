const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const app = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
        .link_libc = true,
    });

    const sdl = b.dependency("sdl", .{
        .target = target,
        .optimize = optimize,
    });

    app.linkLibrary(sdl.artifact("SDL3"));

    const exe = b.addExecutable(.{
        .name = "soundgen",
        .root_module = app,
    });

    b.installArtifact(exe);

    const run = b.addRunArtifact(exe);
    run.step.dependOn(b.getInstallStep());

    if (b.args) |args| {
        run.addArgs(args);
    }

    b.step("run", "Run the app").dependOn(&run.step);
}
