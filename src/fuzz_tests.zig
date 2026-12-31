const std = @import("std");

const generator_fuzz = @import("generator_fuzz.zig");
const prng_module = @import("prng.zig");
const specification_fuzz = @import("specification_fuzz.zig");

const assert = std.debug.assert;

const PRNG = prng_module.PRNG;

const Fuzzer = enum {
    generator,
    smoke,
    specification,
};

const Campaign = struct {
    events_max: u32,
    seed: u64,
};

const State = struct {
    generator: generator_fuzz.State,
    prng: PRNG,
    specification: specification_fuzz.State,
};

const arguments_bytes_max: u32 = 4096;
const events_max_default: u32 = 200_000;
const events_max_smoke: u32 = 2048;
const seed_smoke: u64 = 0x5eed;
const usage_text = "usage: fuzz <generator|specification|smoke> [seed]\n";

comptime {
    assert(events_max_smoke < events_max_default);
    assert(usage_text.len > 0);
}

pub fn main(init: std.process.Init) !void {
    assert(init.minimal.args.vector.len < std.math.maxInt(u32));
    assert(arguments_bytes_max > 0);

    const arguments = try init.minimal.args.toSlice(init.arena.allocator());
    if (arguments.len < 2) return usage();
    if (arguments.len > 3) return usage();

    const fuzzer = std.meta.stringToEnum(Fuzzer, arguments[1]) orelse return usage();
    const seed_text = if (arguments.len == 3) arguments[2] else "";
    const state = try init.gpa.create(State);
    defer init.gpa.destroy(state);

    if (fuzzer == .smoke) {
        if (seed_text.len > 0) return usage();

        for (std.enums.values(Fuzzer)) |each| {
            if (each == .smoke) continue;

            try run(state, each, &.{ .events_max = events_max_smoke, .seed = seed_smoke });
        }

        return;
    }

    const seed = if (seed_text.len == 0) seed_random(init.io) else try seed_parse(seed_text);

    try run(state, fuzzer, &.{ .events_max = events_max_default, .seed = seed });
}

fn usage() error{ArgumentsInvalid} {
    assert(usage_text.len > 0);
    assert(arguments_bytes_max > 0);

    std.debug.print("{s}", .{usage_text});

    return error.ArgumentsInvalid;
}

fn seed_parse(text: []const u8) error{ArgumentsInvalid}!u64 {
    assert(text.len > 0);
    assert(text.len <= arguments_bytes_max);

    const result = std.fmt.parseInt(u64, text, 10) catch return usage();
    return result;
}

fn seed_random(io: std.Io) u64 {
    var result: u64 = 0;

    io.random(std.mem.asBytes(&result));

    assert(@sizeOf(u64) == 8);

    return result;
}

fn run(state: *State, fuzzer: Fuzzer, campaign: *const Campaign) !void {
    assert(fuzzer != .smoke);
    assert(campaign.events_max > 0);

    std.debug.print("fuzz {t}: seed={d} events_max={d}\n", .{
        fuzzer,
        campaign.seed,
        campaign.events_max,
    });

    state.prng = .{ .state = campaign.seed };

    generator_fuzz.campaign_start(&state.generator, &state.prng);
    specification_fuzz.witness_reset(&state.specification);

    for (0..campaign.events_max) |_| {
        switch (fuzzer) {
            .generator => try generator_fuzz.event(&state.generator, &state.prng),
            .smoke => unreachable,
            .specification => try specification_fuzz.event(&state.specification, &state.prng),
        }
    }

    switch (fuzzer) {
        .generator => try generator_fuzz.summary_check(&state.generator, campaign.events_max),
        .smoke => unreachable,
        .specification => {
            try specification_fuzz.summary_check(&state.specification, campaign.events_max);
        },
    }
}
