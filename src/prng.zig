const std = @import("std");

const assert = std.debug.assert;

pub const PRNG = struct {
    state: u64,

    const gamma: u64 = 0x9e3779b97f4a7c15;
    const mix_first: u64 = 0xbf58476d1ce4e5b9;
    const mix_second: u64 = 0x94d049bb133111eb;
    const rejection_round_count_max: u32 = 64;

    pub fn next(prng: *PRNG) u64 {
        const state_before = prng.state;

        prng.state +%= gamma;

        var mixed = prng.state;

        mixed = (mixed ^ (mixed >> 30)) *% mix_first;
        mixed = (mixed ^ (mixed >> 27)) *% mix_second;

        assert(prng.state != state_before);

        return mixed ^ (mixed >> 31);
    }

    pub fn int_below(prng: *PRNG, bound: u64) u64 {
        assert(bound > 0);

        var product: u128 = @as(u128, prng.next()) * bound;
        var low: u64 = @truncate(product);

        if (low < bound) {
            const threshold = @rem(0 -% bound, bound);

            for (0..rejection_round_count_max) |_| {
                if (low >= threshold) break;

                product = @as(u128, prng.next()) * bound;
                low = @truncate(product);
            }
        }

        const result: u64 = @intCast(product >> 64);

        assert(result < bound);

        return result;
    }

    pub fn int_inclusive(prng: *PRNG, max: u64) u64 {
        assert(max < std.math.maxInt(u64));

        const result = prng.int_below(max + 1);

        assert(result <= max);

        return result;
    }

    pub fn index(prng: *PRNG, count: u32) u32 {
        assert(count > 0);

        const result: u32 = @intCast(prng.int_below(count));

        assert(result < count);

        return result;
    }

    pub fn boolean(prng: *PRNG) bool {
        const state_before = prng.state;
        const result = (prng.next() >> 63) == 1;

        assert(prng.state != state_before);

        return result;
    }

    pub fn chance_percent(prng: *PRNG, percent: u8) bool {
        assert(percent <= 100);

        const roll = prng.int_below(100);

        assert(roll < 100);

        return roll < percent;
    }

    pub fn float(prng: *PRNG) f64 {
        const bits = prng.next() >> 11;
        const result = @as(f64, @floatFromInt(bits)) * 0x1.0p-53;

        assert(result >= 0.0);
        assert(result < 1.0);

        return result;
    }

    pub fn fill(prng: *PRNG, bytes: []u8) void {
        assert(bytes.len <= std.math.maxInt(u32));

        var cursor: u32 = 0;

        for (0..bytes.len) |_| {
            if (cursor == bytes.len) break;

            const word = prng.next();
            const chunk: u32 = @intCast(@min(bytes.len - cursor, @sizeOf(u64)));

            for (0..chunk) |offset| {
                const shift: u6 = @intCast(offset * 8);

                bytes[cursor + offset] = @truncate(word >> shift);
            }

            cursor += chunk;
        }

        assert(cursor == bytes.len);
    }

    pub fn shuffle(prng: *PRNG, comptime T: type, items: []T) void {
        comptime assert(@sizeOf(T) > 0);
        assert(items.len <= std.math.maxInt(u32));

        if (items.len < 2) return;

        var position: u32 = @intCast(items.len - 1);

        for (0..items.len - 1) |_| {
            const other: u32 = @intCast(prng.int_inclusive(position));

            assert(other <= position);

            std.mem.swap(T, &items[position], &items[other]);
            position -= 1;
        }

        assert(position == 0);
    }
};

const testing = std.testing;

test "the stream matches the reference SplitMix64 for several seeds" {
    const seeds = [_]u64{ 0, 1, 0x5eed, 0xffff_ffff_ffff_ffff, 0x0123_4567_89ab_cdef };

    for (seeds) |seed| {
        var prng = PRNG{ .state = seed };
        var reference = std.Random.SplitMix64.init(seed);

        for (0..256) |_| {
            const expected = reference.next();
            const actual = prng.next();

            try testing.expectEqual(expected, actual);
        }
    }
}

test "int_below stays below its bound and reaches every value of a small bound" {
    var prng = PRNG{ .state = 7 };

    const bounds = [_]u64{ 1, 2, 3, 7, 10, 64, 1000 };

    for (bounds) |bound| {
        var seen: std.StaticBitSet(1000) = .empty;

        for (0..bound * 64) |_| {
            const value = prng.int_below(bound);

            try testing.expect(value < bound);

            seen.set(@intCast(value));
        }

        try testing.expectEqual(@as(usize, @intCast(bound)), seen.count());
    }

    const huge: u64 = (1 << 63) + 12345;

    for (0..1024) |_| {
        const value = prng.int_below(huge);

        try testing.expect(value < huge);
    }
}

test "int_inclusive reaches its bound and never passes it" {
    var prng = PRNG{ .state = 11 };
    var seen_bound = false;

    for (0..4096) |_| {
        const value = prng.int_inclusive(3);

        try testing.expect(value <= 3);

        if (value == 3) seen_bound = true;
    }

    try testing.expect(seen_bound);

    const widest = std.math.maxInt(u64) - 1;
    var seen_high_bit = false;

    for (0..64) |_| {
        const value = prng.int_inclusive(widest);

        if (value >> 63 == 1) seen_high_bit = true;
    }

    try testing.expect(seen_high_bit);
}

test "chance_percent never fires at zero and always fires at one hundred" {
    var prng = PRNG{ .state = 13 };
    var hits: u32 = 0;

    for (0..1000) |_| {
        const never = prng.chance_percent(0);
        const always = prng.chance_percent(100);

        try testing.expect(!never);
        try testing.expect(always);

        if (prng.chance_percent(50)) hits += 1;
    }

    try testing.expect(hits > 400);
    try testing.expect(hits < 600);
}

test "float stays in the unit interval and averages one half" {
    var prng = PRNG{ .state = 17 };
    var total: f64 = 0.0;

    for (0..10_000) |_| {
        const value = prng.float();

        try testing.expect(value >= 0.0);
        try testing.expect(value < 1.0);

        total += value;
    }

    try testing.expect(total > 4800.0);
    try testing.expect(total < 5200.0);
}

test "fill writes the little-endian bytes of each draw" {
    var prng = PRNG{ .state = 19 };
    var reference = std.Random.SplitMix64.init(19);
    var bytes: [13]u8 = undefined;

    prng.fill(&bytes);

    const first = reference.next();
    const second: u40 = @truncate(reference.next());
    const head = std.mem.readInt(u64, bytes[0..8], .little);
    const tail = std.mem.readInt(u40, bytes[8..13], .little);

    try testing.expectEqual(first, head);
    try testing.expectEqual(second, tail);
}

test "shuffle keeps every element and moves some of them" {
    var prng = PRNG{ .state = 23 };
    var items: [32]u32 = undefined;

    for (&items, 0..) |*item, position| item.* = @intCast(position);

    prng.shuffle(u32, &items);

    var sorted = items;

    std.mem.sort(u32, &sorted, {}, std.sort.asc(u32));

    for (sorted, 0..) |item, position| {
        try testing.expectEqual(@as(u32, @intCast(position)), item);
    }

    var moved: u32 = 0;

    for (items, 0..) |item, position| {
        if (item != position) moved += 1;
    }

    try testing.expect(moved > 0);
}

test PRNG {
    var first = PRNG{ .state = 42 };
    var second = PRNG{ .state = 42 };

    for (0..100) |_| {
        const left = first.int_below(1000);
        const right = second.int_below(1000);

        try testing.expectEqual(left, right);
    }

    var other = PRNG{ .state = 43 };

    const mine = first.next();
    const theirs = other.next();

    try testing.expect(mine != theirs);
}
