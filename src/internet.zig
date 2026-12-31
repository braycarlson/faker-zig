const std = @import("std");

const company = @import("company.zig").company;
const context_module = @import("context.zig");
const corpus_module = @import("corpus.zig");
const lorem_module = @import("lorem.zig");
const pattern_module = @import("pattern.zig");
const prng_module = @import("prng.zig");
const specification_module = @import("specification.zig");
const text_module = @import("text.zig");

const assert = std.debug.assert;

const Context = context_module.Context;
const PRNG = prng_module.PRNG;
const Specification = specification_module.Specification;
const Text = text_module.Text;

pub const Interval = struct {
    first: u32,
    last: u32,
};

pub const Pool = struct {
    cumulative: []const u64,
    intervals: []const Interval,

    pub fn pick(pool: *const Pool, prng: *PRNG) u32 {
        assert(pool.intervals.len > 0);
        assert(pool.cumulative.len == pool.intervals.len);

        const total = pool.cumulative[pool.cumulative.len - 1];
        const target = prng.int_below(total);
        const position = corpus_module.cumulative_find(pool.cumulative, target);
        const before = if (position == 0) 0 else pool.cumulative[position - 1];
        const interval = pool.intervals[position];
        const result: u32 = @intCast(interval.first + (target - before));

        assert(result >= interval.first);
        assert(result <= interval.last);

        return result;
    }
};

const interval_count_max: u32 = 64;
const slug_character_count_max: u32 = 20;
const status_code_max: u32 = 599;
const status_code_min: u32 = 100;
const networks_class = [_][]const u8{ "0.0.0.0/1", "128.0.0.0/2", "192.0.0.0/3" };
const networks_private = [_][]const u8{ "10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16" };

const networks_excluded = [_][]const u8{
    "0.0.0.0/8",
    "100.64.0.0/10",
    "127.0.0.0/8",
    "169.254.0.0/16",
    "192.0.0.0/24",
    "192.0.2.0/24",
    "192.31.196.0/24",
    "192.52.193.0/24",
    "192.88.99.0/24",
    "192.175.48.0/24",
    "198.18.0.0/15",
    "198.51.100.0/24",
    "203.0.113.0/24",
    "224.0.0.0/4",
    "240.0.0.0/4",
    "255.255.255.255/32",
};

const schemes = [_][]const u8{ "http", "https" };
const intervals_excluded = networks_parse(&networks_excluded);
const intervals_private = networks_parse(&networks_private);
pub const pool_all: Pool = pool_build("0.0.0.0/0", &networks_excluded);

pub const pools_private: [3]Pool = .{
    pool_build(networks_private[0], &networks_excluded),
    pool_build(networks_private[1], &networks_excluded),
    pool_build(networks_private[2], &networks_excluded),
};

pub const pools_public: [3]Pool = .{
    pool_build(networks_class[0], &(networks_excluded ++ networks_private)),
    pool_build(networks_class[1], &(networks_excluded ++ networks_private)),
    pool_build(networks_class[2], &(networks_excluded ++ networks_private)),
};

comptime {
    assert(network_parse(networks_private[0]).first == 0x0a00_0000);
    assert(network_parse("255.255.255.255/32").first == 0xffff_ffff);

    assert(pool_total(&pool_all) == (1 << 32) - 0x0200_0000 - 0x0040_0000 - 0x1000_0000 -
        0x1000_0000 - 0x0001_0000 - 6 * 0x100 - 0x0002_0000 - 2 * 0x100);
}

pub fn user_name(context: *const Context) Text.Error!void {
    assert(context.corpus.user_name_formats.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    const format = context.corpus.user_name_formats.pick(context.prng);
    const mark = context.mark();
    errdefer context.truncate(mark);

    for (format.pieces) |piece| {
        switch (piece) {
            .literal => |literal| {
                const source = Specification.Bothify{ .pattern = literal };

                try pattern_module.write(context, &source, .digits_and_letters);
            },
            .token => |token| switch (token) {
                .family => try context.write_pick(&context.corpus.family_names),
                .given => try context.write_pick(&context.corpus.given_names),
            },
        }
    }

    slug_finish(context, mark);

    assert(context.mark() > mark);
}

pub fn email(context: *const Context) Text.Error!void {
    assert(context.corpus.domain_names_safe.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    const mark = context.mark();
    errdefer context.truncate(mark);

    try user_name(context);
    try context.write_byte('@');
    try context.write_pick(&context.corpus.domain_names_safe);
}

pub fn email_free(context: *const Context) Text.Error!void {
    assert(context.corpus.email_domains_free.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    const mark = context.mark();
    errdefer context.truncate(mark);

    try user_name(context);
    try context.write_byte('@');
    try context.write_pick(&context.corpus.email_domains_free);
}

pub fn email_company(context: *const Context) Text.Error!void {
    assert(context.corpus.top_level_domains.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    const mark = context.mark();
    errdefer context.truncate(mark);

    try user_name(context);
    try context.write_byte('@');
    try domain_name(context);
}

pub fn domain_word(context: *const Context) Text.Error!void {
    assert(context.corpus.company_formats.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    const mark = context.mark();
    errdefer context.truncate(mark);

    try company(context);

    const written = context.since_mutable(mark);

    if (std.mem.findScalar(u8, written, ' ')) |space| {
        context.truncate(mark + @as(u32, @intCast(space)));
    }

    slug_finish(context, mark);

    assert(context.mark() > mark);
}

pub fn domain_name(context: *const Context) Text.Error!void {
    assert(context.corpus.top_level_domains.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    const mark = context.mark();
    errdefer context.truncate(mark);

    try domain_word(context);
    try context.write_byte('.');
    try context.write_pick(&context.corpus.top_level_domains);
}

pub fn top_level_domain(context: *const Context) Text.Error!void {
    assert(context.corpus.top_level_domains.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    try context.write_pick(&context.corpus.top_level_domains);
}

pub fn hostname(context: *const Context) Text.Error!void {
    assert(context.corpus.hostname_prefixes.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    const mark = context.mark();
    errdefer context.truncate(mark);

    try context.write_pick(&context.corpus.hostname_prefixes);
    try context.write_byte('-');
    try context.write_digit(0);
    try context.write_digit(0);
    try context.write_byte('.');
    try domain_name(context);
}

pub fn url(context: *const Context) Text.Error!void {
    assert(context.corpus.url_formats.items.len > 0);
    assert(schemes.len == 2);

    const format = context.corpus.url_formats.pick(context.prng);
    const mark = context.mark();
    errdefer context.truncate(mark);

    try context.write(schemes[context.prng.index(schemes.len)]);
    try context.write("://");

    for (format.pieces) |piece| {
        switch (piece) {
            .literal => |literal| try context.write(literal),
            .token => |token| switch (token) {
                .domain_name => try domain_name(context),
            },
        }
    }

    assert(context.mark() > mark);
}

pub fn uri(context: *const Context) Text.Error!void {
    assert(context.corpus.uri_paths.items.len > 0);
    assert(context.corpus.uri_pages.items.len > 0);

    const mark = context.mark();
    errdefer context.truncate(mark);

    try url(context);

    const depth: u32 = @intCast(1 + context.prng.int_inclusive(2));

    for (0..depth) |_| {
        try context.write_pick(&context.corpus.uri_paths);
        try context.write_byte('/');
    }

    try context.write_pick(&context.corpus.uri_pages);
    try context.write_pick(&context.corpus.uri_extensions);
}

pub fn slug(context: *const Context) Text.Error!void {
    assert(context.corpus.words_slug.items.len > 0);
    assert(slug_character_count_max >= specification_module.character_count_min);

    const mark = context.mark();
    errdefer context.truncate(mark);

    try lorem_module.text_emit(context, &context.corpus.words_slug, slug_character_count_max);

    slug_finish(context, mark);
}

pub fn ipv4(context: *const Context) Text.Error!void {
    assert(pool_all.intervals.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    try address_write(context, pool_all.pick(context.prng));
}

pub fn ipv4_private(context: *const Context) Text.Error!void {
    assert(pools_private.len == 3);
    assert(context.text.used <= context.text.buffer.len);

    const pool = &pools_private[context.prng.index(pools_private.len)];

    try address_write(context, pool.pick(context.prng));
}

pub fn ipv4_public(context: *const Context) Text.Error!void {
    assert(pools_public.len == 3);
    assert(context.text.used <= context.text.buffer.len);

    const pool = &pools_public[context.prng.index(pools_public.len)];

    try address_write(context, pool.pick(context.prng));
}

pub fn ipv6(context: *const Context) Text.Error!void {
    assert(context.text.used <= context.text.buffer.len);
    assert(@sizeOf(u128) == 16);

    var value: u128 = 0;

    for (0..4) |_| {
        value = (@as(u128, context.prng.next()) << 64) | context.prng.next();

        if (value >= 1 << 32) break;
    }

    value |= @as(u128, @intFromBool(value < 1 << 32)) << 32;

    try ipv6_write(context, value);
}

pub fn mac_address(context: *const Context) Text.Error!void {
    assert(context.text.used <= context.text.buffer.len);
    assert(context.text.buffer.len <= Text.bytes_max);

    const mark = context.mark();
    errdefer context.truncate(mark);

    try context.write_hex(2 * context.prng.int_inclusive(126), 2);

    for (0..5) |_| {
        try context.write_byte(':');
        try context.write_hex(context.prng.int_inclusive(255), 2);
    }

    assert(context.mark() - mark == 17);
}

pub fn port_number(context: *const Context) Text.Error!void {
    assert(context.text.used <= context.text.buffer.len);
    assert(std.math.maxInt(u16) == 65535);

    try context.write_integer(context.prng.int_inclusive(std.math.maxInt(u16)), 1);
}

pub fn http_method(context: *const Context) Text.Error!void {
    assert(context.corpus.http_methods.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    try context.write_pick(&context.corpus.http_methods);
}

pub fn http_status_code(context: *const Context) Text.Error!void {
    assert(status_code_min < status_code_max);
    assert(context.text.used <= context.text.buffer.len);

    const offset = context.prng.int_inclusive(status_code_max - status_code_min);

    try context.write_integer(status_code_min + offset, 3);
}

pub fn slug_finish(context: *const Context, mark: u32) void {
    assert(mark <= context.text.used);
    assert(context.text.used <= context.text.buffer.len);

    const written = context.since_mutable(mark);
    const length = slugify(written);

    context.truncate(mark + length);
}

pub fn slugify(bytes: []u8) u32 {
    assert(bytes.len <= Text.bytes_max);
    assert(Text.bytes_max > 0);

    var kept: u32 = 0;

    for (bytes) |byte| {
        if (slug_kept(byte)) {
            bytes[kept] = std.ascii.toLower(byte);
            kept += 1;
        }
    }

    const start: u32 = @intCast(std.mem.findNone(u8, bytes[0..kept], &std.ascii.whitespace) orelse
        kept);

    const end: u32 = if (std.mem.findLastNone(u8, bytes[0..kept], &std.ascii.whitespace)) |last|
        @intCast(last + 1)
    else
        start;

    var length: u32 = 0;
    var separator = false;

    for (start..end) |position| {
        const byte = bytes[position];

        assert(position >= length);

        if (separator_byte(byte)) {
            if (!separator) {
                bytes[length] = '-';
                length += 1;
            }

            separator = true;
        } else {
            bytes[length] = byte;
            length += 1;
            separator = false;
        }
    }

    assert(length <= kept);

    return length;
}

fn slug_kept(byte: u8) bool {
    assert(@sizeOf(@TypeOf(byte)) == 1);
    assert(std.ascii.whitespace.len > 0);

    if (byte >= 0x80) return true;
    if (std.ascii.isAlphanumeric(byte)) return true;
    if (byte == '_') return true;
    return separator_byte(byte);
}

fn separator_byte(byte: u8) bool {
    assert(@sizeOf(@TypeOf(byte)) == 1);
    assert(std.ascii.whitespace.len > 0);

    if (byte == '-') return true;
    return std.mem.findScalar(u8, &std.ascii.whitespace, byte) != null;
}

fn address_write(context: *const Context, address: u32) Text.Error!void {
    assert(context.text.used <= context.text.buffer.len);
    assert(@sizeOf(@TypeOf(address)) == 4);

    const mark = context.mark();
    errdefer context.truncate(mark);

    for (0..4) |position| {
        const shift: u5 = @intCast(24 - 8 * position);
        const octet: u8 = @truncate(address >> shift);

        if (position > 0) try context.write_byte('.');

        try context.write_integer(octet, 1);
    }

    assert(context.mark() - mark >= 7);
}

fn ipv6_write(context: *const Context, value: u128) Text.Error!void {
    assert(value >= 1 << 32);
    assert(context.text.used <= context.text.buffer.len);

    var groups: [8]u16 = undefined;

    for (&groups, 0..) |*group, position| {
        const shift: u7 = @intCast(112 - 16 * position);

        group.* = @truncate(value >> shift);
    }

    const run = zero_run_longest(&groups);
    const run_end = run.start + run.length;
    const mark = context.mark();
    errdefer context.truncate(mark);

    var position: u32 = 0;

    for (0..8) |_| {
        if (position == 8) break;

        if (position == run.start) {
            try context.write("::");
            position = run_end;
        } else {
            if (position > 0) {
                if (position != run_end) try context.write_byte(':');
            }

            try group_write(context, groups[position]);
            position += 1;
        }
    }

    assert(position == 8);
}

fn group_write(context: *const Context, group: u16) Text.Error!void {
    assert(context.text.used <= context.text.buffer.len);
    assert(@sizeOf(@TypeOf(group)) == 2);

    const digit_count: u32 = if (group == 0) 1 else @divFloor(std.math.log2_int(u16, group), 4) + 1;

    try context.write_hex(group, digit_count);
}

const Run = struct {
    length: u32,
    start: u32,
};

fn zero_run_longest(groups: *const [8]u16) Run {
    assert(groups.len == 8);
    assert(@sizeOf(Run) == 8);

    var best = Run{ .length = 0, .start = 8 };
    var current = Run{ .length = 0, .start = 0 };

    for (groups, 0..) |group, position| {
        if (group == 0) {
            if (current.length == 0) current.start = @intCast(position);

            current.length += 1;

            if (current.length > best.length) best = current;
        } else {
            current.length = 0;
        }
    }

    if (best.length < 2) best = .{ .length = 0, .start = 8 };

    assert(best.start + best.length <= 8);

    return best;
}

fn network_parse(comptime source: []const u8) Interval {
    comptime assert(source.len >= 9);
    comptime assert(source.len <= 18);

    @setEvalBranchQuota(1 << 16);

    const slash = std.mem.findScalar(u8, source, '/') orelse @compileError("no prefix: " ++ source);
    const prefix = std.fmt.parseInt(u6, source[slash + 1 ..], 10) catch @compileError(source);

    var address: u32 = 0;
    var octets = std.mem.splitScalar(u8, source[0..slash], '.');

    for (0..4) |_| {
        const octet_text = octets.next() orelse @compileError("short address: " ++ source);
        const octet = std.fmt.parseInt(u8, octet_text, 10) catch @compileError(source);

        address = (address << 8) | octet;
    }

    const size: u64 = @as(u64, 1) << @intCast(32 - @as(u32, prefix));

    if (@rem(address, size) != 0) @compileError("host bits are set: " ++ source);

    return .{ .first = address, .last = @intCast(address + (size - 1)) };
}

fn networks_parse(comptime sources: []const []const u8) [sources.len]Interval {
    comptime assert(sources.len > 0);
    comptime assert(sources.len < interval_count_max);

    var result: [sources.len]Interval = undefined;

    inline for (sources, 0..) |source, position| {
        result[position] = comptime network_parse(source);
    }

    return result;
}

fn pool_build(comptime base: []const u8, comptime excluded: []const []const u8) Pool {
    comptime assert(base.len > 0);
    comptime assert(excluded.len < interval_count_max);

    @setEvalBranchQuota(1 << 20);

    var remaining: [interval_count_max]Interval = undefined;
    var remaining_count: u32 = 1;

    remaining[0] = network_parse(base);

    for (excluded) |source| {
        const removed = network_parse(source);
        var survivors: [interval_count_max]Interval = undefined;
        var survivor_count: u32 = 0;

        for (remaining[0..remaining_count]) |interval| {
            const cut = Cut{ .interval = interval, .removed = removed };

            for (cut.pieces()) |piece| {
                if (piece) |kept| {
                    survivors[survivor_count] = kept;
                    survivor_count += 1;
                }
            }
        }

        remaining = survivors;
        remaining_count = survivor_count;
    }

    return pool_frozen(remaining[0..remaining_count]);
}

const Cut = struct {
    interval: Interval,
    removed: Interval,

    fn pieces(cut: *const Cut) [2]?Interval {
        assert(cut.interval.first <= cut.interval.last);
        assert(cut.removed.first <= cut.removed.last);

        const interval = cut.interval;
        const removed = cut.removed;
        if (removed.last < interval.first) return .{ interval, null };
        if (removed.first > interval.last) return .{ interval, null };

        const below: ?Interval = if (removed.first > interval.first)
            .{ .first = interval.first, .last = removed.first - 1 }
        else
            null;

        const above: ?Interval = if (removed.last < interval.last)
            .{ .first = removed.last + 1, .last = interval.last }
        else
            null;

        return .{ below, above };
    }
};

fn pool_frozen(comptime intervals: []const Interval) Pool {
    comptime assert(intervals.len > 0);
    comptime assert(intervals.len <= interval_count_max);

    var sorted: [intervals.len]Interval = intervals[0..intervals.len].*;
    var cumulative: [intervals.len]u64 = undefined;
    var total: u64 = 0;

    std.mem.sort(Interval, &sorted, {}, interval_less);

    for (sorted, 0..) |interval, position| {
        total += @as(u64, interval.last - interval.first) + 1;
        cumulative[position] = total;
    }

    const intervals_frozen = sorted;
    const cumulative_frozen = cumulative;

    return .{ .cumulative = &cumulative_frozen, .intervals = &intervals_frozen };
}

fn interval_less(_: void, left: Interval, right: Interval) bool {
    assert(left.first <= left.last);
    assert(right.first <= right.last);

    return left.first < right.first;
}

fn pool_total(pool: *const Pool) u64 {
    assert(pool.cumulative.len > 0);
    assert(pool.cumulative.len == pool.intervals.len);

    return pool.cumulative[pool.cumulative.len - 1];
}

const testing = std.testing;

const fixture_module = @import("fixture.zig");

const Fixture = fixture_module.Fixture;

fn test_address_parse(written: []const u8) !u32 {
    assert(written.len >= 7);
    assert(written.len <= 15);

    const parsed = try std.Io.net.Ip4Address.parse(written, 0);
    return std.mem.readInt(u32, &parsed.bytes, .big);
}

fn test_excluded(address: u32, intervals: []const Interval) bool {
    assert(intervals.len > 0);
    assert(@sizeOf(@TypeOf(address)) == 4);

    for (intervals) |interval| {
        if (address >= interval.first) {
            if (address <= interval.last) return true;
        }
    }

    return false;
}

test "the address pools exclude every reserved network" {
    var fixture: Fixture = undefined;

    const context = fixture.context(.en_us, 61);

    for (0..20_000) |_| {
        fixture.reset();
        try ipv4(&context);

        const all = try test_address_parse(fixture.written());

        try testing.expect(!test_excluded(all, &intervals_excluded));

        fixture.reset();
        try ipv4_public(&context);

        const public = try test_address_parse(fixture.written());

        try testing.expect(!test_excluded(public, &intervals_excluded));
        try testing.expect(!test_excluded(public, &intervals_private));
        try testing.expect(public < 0xe000_0000);

        fixture.reset();
        try ipv4_private(&context);

        const private = try test_address_parse(fixture.written());

        try testing.expect(test_excluded(private, &intervals_private));
    }
}

test "an IPv6 address reads back as the value it encodes" {
    var fixture: Fixture = undefined;

    const context = fixture.context(.en_us, 63);

    const cases = [_]struct { value: u128, text: []const u8 }{
        .{ .value = 0x2001_0db8_0000_0000_0000_0000_0000_0001, .text = "2001:db8::1" },
        .{ .value = 0x0000_0000_0000_0000_0000_0001_0000_0000, .text = "::1:0:0" },
        .{ .value = 0x0001_0000_0000_0001_0000_0000_0000_0000, .text = "1:0:0:1::" },
        .{ .value = 0x0001_0000_0001_0000_0000_0001_0000_0001, .text = "1:0:1::1:0:1" },
        .{ .value = 0x0001_0002_0003_0004_0005_0006_0007_0008, .text = "1:2:3:4:5:6:7:8" },
        .{ .value = 0x0001_0000_0002_0003_0004_0005_0006_0007, .text = "1:0:2:3:4:5:6:7" },
        .{ .value = 0x0000_0000_0001_0000_0000_0002_0003_0004, .text = "::1:0:0:2:3:4" },
    };

    for (cases) |case| {
        fixture.reset();
        try ipv6_write(&context, case.value);
        try testing.expectEqualStrings(case.text, fixture.written());
    }

    var prng = PRNG{ .state = 63 };

    for (0..20_000) |round| {
        const high = if (round % 3 == 0) prng.next() & 0x0000_ffff_0000_ffff else prng.next();
        const low = if (round % 5 == 0) prng.next() & 0xffff_0000_0000_ffff else prng.next();
        const value = (@as(u128, high) << 64) | low | (1 << 32);

        fixture.reset();
        try ipv6_write(&context, value);

        const parsed = try std.Io.net.Ip6Address.parse(fixture.written(), 0);

        try testing.expectEqual(value, std.mem.readInt(u128, &parsed.bytes, .big));
    }
}

test "a slug keeps word characters, lowers them, and joins words with one hyphen" {
    var buffer = "  O'Brien -- Wave.Rider_9 \t".*;

    const length = slugify(&buffer);

    try testing.expectEqualStrings("obrien-waverider_9", buffer[0..length]);

    var fixture: Fixture = undefined;

    const context = fixture.context(.en_ca, 65);

    for (0..500) |_| {
        fixture.reset();
        try slug(&context);

        const written = fixture.written();

        try testing.expect(written.len > 0);
        try testing.expect(written.len < slug_character_count_max);

        for (written) |byte| {
            try testing.expect(slug_kept(byte));
            try testing.expect(!std.ascii.isUpper(byte));
        }
    }
}

test "an email is a lowercase user name, an at sign, and a safe domain" {
    var fixture: Fixture = undefined;

    const context = fixture.context(.en_us, 67);
    const domains = context.corpus.domain_names_safe.items;

    for (0..2000) |_| {
        fixture.reset();
        try email(&context);

        const written = fixture.written();
        const at = std.mem.findScalar(u8, written, '@') orelse return error.AtMissing;

        try testing.expect(at > 0);
        try testing.expect(fixture_module.table_contains(domains, written[at + 1 ..]));

        for (written[0..at]) |byte| {
            try testing.expect(std.ascii.isLower(byte) or std.ascii.isDigit(byte));
        }
    }
}

test "a URI is a URL, one to three path segments, a page, and an extension" {
    var fixture: Fixture = undefined;

    const context = fixture.context(.en_us, 69);

    for (0..1000) |_| {
        fixture.reset();
        try uri(&context);

        const written = fixture.written();
        const separator = std.mem.find(u8, written, "://") orelse return error.SchemeMissing;
        const rest = written[separator + 3 ..];
        const slash_count = std.mem.countScalar(u8, rest, '/');

        try testing.expect(std.mem.startsWith(u8, written, "http"));
        try testing.expect(slash_count >= 2);
        try testing.expect(slash_count <= 4);
        try testing.expect(std.mem.findScalar(u8, rest, '.') != null);
    }
}

test "a MAC address is six hex pairs whose first octet is even" {
    var fixture: Fixture = undefined;

    const context = fixture.context(.en_us, 71);

    for (0..1000) |_| {
        fixture.reset();
        try mac_address(&context);

        const written = fixture.written();
        const first = try std.fmt.parseInt(u8, written[0..2], 16);

        try testing.expectEqual(@as(usize, 17), written.len);
        try testing.expectEqual(@as(u8, 0), first % 2);
        try testing.expect(first <= 0xfc);
    }
}
