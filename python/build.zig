const std = @import("std");

const lacuna = @import("lacuna");

const assert = std.debug.assert;

const dependency_options: struct {} = .{};

const examples = [_][]const u8{
    "examples/people.py",
    "examples/schema.py",
    "examples/anonymize.py",
};

const python_example = [_][]const u8{ "uv", "run", "--no-project", "python" };
const python_test = [_][]const u8{ "uv", "run", "--no-project", "--with", "pytest", "python" };

comptime {
    assert(examples.len == 3);
}

pub fn build(builder: *std.Build) void {
    assert(builder.graph.zig_exe.len > 0);

    const faker = builder.dependency("faker", dependency_options);

    const license_files = [_]lacuna.LicenseFile{
        .{ .name = "LICENSE", .path = faker.path("LICENSE") },
    };

    const module = builder.createModule(.{
        .root_source_file = builder.path("src/faker_zig.zig"),
        .imports = &.{.{ .name = "faker", .module = faker.module("faker") }},
    });

    const extension = lacuna.add_extension(builder, .{
        .module = module,
        .name = "faker_zig",
        .optimize = builder.standardOptimizeOption(.{ .preferred_optimize_mode = null }),
        .package = .{
            .description = .{ .content_type = "text/markdown", .path = builder.path("README.md") },
            .license = .{ .expression = "MIT", .files = &license_files },
            .name = "faker-zig",
            .summary = "Deterministic fake data from the faker Zig library.",
            .version = "0.1.0",
        },
        .platforms = &lacuna.platforms,
        .strip = false,
        .target = builder.standardTargetOptions(.{ .whitelist = null, .default_target = .{} }),
    });

    assert(extension.platforms.len == lacuna.platforms.len);

    const example_step = builder.step("example", "Run every Python example against the package");
    const test_step = builder.step("test", "Run the pytest suite against the package");

    const suite = lacuna.add_python_test(builder, &extension, .{
        .python = &python_test,
        .script = builder.path("tests/test_faker_zig.py"),
    });

    test_step.dependOn(&suite.step);

    var previous: ?*std.Build.Step = null;

    for (examples) |script| {
        const run = example_run(builder, &extension, script);

        if (previous) |step| run.step.dependOn(step);

        example_step.dependOn(&run.step);
        previous = &run.step;
    }
}

fn example_run(
    builder: *std.Build,
    extension: *const lacuna.Extension,
    script: []const u8,
) *std.Build.Step.Run {
    assert(std.mem.startsWith(u8, script, "examples/"));
    assert(std.mem.endsWith(u8, script, ".py"));

    const files = builder.addWriteFiles();
    const copied = files.addCopyFile(builder.path(script), std.Io.Dir.path.basename(script));

    _ = files.addCopyDirectory(extension.package, "", .{
        .exclude_extensions = &.{},
        .include_extensions = null,
    });

    const run = builder.addSystemCommand(&python_example);

    run.addFileArg(copied);
    run.has_side_effects = true;

    return run;
}
