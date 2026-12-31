const std = @import("std");

const context_module = @import("context.zig");
const date_module = @import("date.zig");
const prng_module = @import("prng.zig");
const text_module = @import("text.zig");

const assert = std.debug.assert;

const Context = context_module.Context;
const Date = date_module.Date;
const PRNG = prng_module.PRNG;
const Text = text_module.Text;

pub const seconds_per_day: u32 = 86_400;
const cycle_start: Date = .{ .year = 2000, .month = 1, .day = 1 };

pub fn date(context: *const Context, range: Date.Range) Text.Error!void {
    assert(range.valid());
    assert(context.text.used <= context.text.buffer.len);

    try date_write(context, range.pick(context.prng));
}

pub fn date_time(context: *const Context, range: Date.Range) Text.Error!void {
    assert(range.valid());
    assert(context.text.used <= context.text.buffer.len);

    try moment_write(context, moment_pick(context.prng, &range), ' ');
}

pub fn iso8601(context: *const Context, range: Date.Range) Text.Error!void {
    assert(range.valid());
    assert(context.text.used <= context.text.buffer.len);

    try moment_write(context, moment_pick(context.prng, &range), 'T');
}

pub fn unix_time(context: *const Context, range: Date.Range) Text.Error!void {
    assert(range.valid());
    assert(context.text.used <= context.text.buffer.len);

    try context.write_signed(moment_pick(context.prng, &range));
}

pub fn time(context: *const Context) Text.Error!void {
    assert(context.text.used <= context.text.buffer.len);
    assert(seconds_per_day == 24 * 60 * 60);

    const second: u32 = @intCast(context.prng.int_below(seconds_per_day));

    try clock_write(context, second);
}

pub fn am_pm(context: *const Context) Text.Error!void {
    assert(context.text.used <= context.text.buffer.len);
    assert(context.text.unused_bytes() <= context.text.buffer.len);

    const morning = context.prng.boolean();

    try context.write(if (morning) "AM" else "PM");
}

pub fn month(context: *const Context) Text.Error!void {
    assert(context.text.used <= context.text.buffer.len);
    assert(cycle_start.valid());

    try context.write_integer(cycle_pick(context.prng).month, 2);
}

pub fn month_name(context: *const Context) Text.Error!void {
    assert(context.text.used <= context.text.buffer.len);
    assert(context.corpus.month_names.len == 12);

    const picked = cycle_pick(context.prng);

    try context.write(context.corpus.month_names[picked.month - 1]);
}

pub fn day_of_week(context: *const Context) Text.Error!void {
    assert(context.text.used <= context.text.buffer.len);
    assert(context.corpus.day_names.len == 7);

    const picked = cycle_pick(context.prng);

    try context.write(context.corpus.day_names[picked.weekday()]);
}

pub fn day_of_month(context: *const Context) Text.Error!void {
    assert(context.text.used <= context.text.buffer.len);
    assert(cycle_start.valid());

    try context.write_integer(cycle_pick(context.prng).day, 2);
}

pub fn century(context: *const Context) Text.Error!void {
    assert(context.text.used <= context.text.buffer.len);
    assert(context.corpus.centuries.items.len > 0);

    try context.write_pick(&context.corpus.centuries);
}

pub fn timezone(context: *const Context) Text.Error!void {
    assert(context.text.used <= context.text.buffer.len);
    assert(context.corpus.country_records.items.len > 0);

    const country = context.corpus.country_records.pick(context.prng);

    try context.write_pick(&country.timezones);
}

pub fn date_write(context: *const Context, value: Date) Text.Error!void {
    assert(value.valid());
    assert(context.text.used <= context.text.buffer.len);

    const mark = context.mark();
    errdefer context.truncate(mark);

    try context.write_integer(value.year, 4);
    try context.write_byte('-');
    try context.write_integer(value.month, 2);
    try context.write_byte('-');
    try context.write_integer(value.day, 2);

    assert(context.mark() - mark == 10);
}

fn cycle_pick(prng: *PRNG) Date {
    assert(cycle_start.valid());
    assert(prng.state +% 1 != prng.state);

    const offset: i64 = @intCast(prng.int_below(Date.day_count_cycle));
    const result = Date.from_days(cycle_start.days() + offset);

    assert(result.year >= cycle_start.year);
    assert(result.year < cycle_start.year + 400);

    return result;
}

fn moment_pick(prng: *PRNG, range: *const Date.Range) i64 {
    assert(range.valid());
    assert(prng.state +% 1 != prng.state);

    const first = range.min.days() * seconds_per_day;
    const last = range.max.days() * seconds_per_day + (seconds_per_day - 1);
    const span: u64 = @intCast(last - first);
    const result = first + @as(i64, @intCast(prng.int_inclusive(span)));

    assert(result >= first);
    assert(result <= last);

    return result;
}

fn moment_write(context: *const Context, moment: i64, separator: u8) Text.Error!void {
    assert(separator < 0x80);
    assert(moment >= date_module.days_first * seconds_per_day);

    const day_number = @divFloor(moment, seconds_per_day);
    const second: u32 = @intCast(moment - day_number * seconds_per_day);
    const mark = context.mark();
    errdefer context.truncate(mark);

    try date_write(context, Date.from_days(day_number));
    try context.write_byte(separator);
    try clock_write(context, second);
}

fn clock_write(context: *const Context, second: u32) Text.Error!void {
    assert(second < seconds_per_day);
    assert(context.text.used <= context.text.buffer.len);

    const hour = @divFloor(second, 3600);
    const minute = @divFloor(@rem(second, 3600), 60);
    const mark = context.mark();
    errdefer context.truncate(mark);

    try context.write_integer(hour, 2);
    try context.write_byte(':');
    try context.write_integer(minute, 2);
    try context.write_byte(':');
    try context.write_integer(@rem(second, 60), 2);
}

const testing = std.testing;

const test_range = Date.Range{
    .min = .{ .year = 1960, .month = 1, .day = 1 },
    .max = .{ .year = 2000, .month = 12, .day = 31 },
};

const TestHarness = struct {
    buffer: [256]u8,
    prng: PRNG,
    text: Text,

    fn init(harness: *TestHarness, seed: u64) void {
        assert(harness.buffer.len == 256);
        assert(seed != 0);

        harness.prng = .{ .state = seed };
        harness.text = .init(&harness.buffer);
    }

    fn context(harness: *TestHarness) Context {
        assert(harness.text.buffer.len == harness.buffer.len);
        assert(harness.text.used <= harness.buffer.len);

        const corpus = @import("locale.zig").Locale.en_us.corpus();
        return .{ .corpus = corpus, .prng = &harness.prng, .text = &harness.text };
    }
};

fn test_digits(text: []const u8) !u32 {
    assert(text.len > 0);
    assert(text.len <= 4);

    return std.fmt.parseInt(u32, text, 10);
}

test "date and date_time stay inside the range and keep their layout" {
    var harness: TestHarness = undefined;

    harness.init(7);

    const context = harness.context();

    for (0..512) |_| {
        harness.text.reset();
        try date_time(&context, test_range);

        const written = harness.text.since(0);

        try testing.expectEqual(@as(usize, 19), written.len);
        try testing.expectEqual(@as(u8, ' '), written[10]);

        const day = Date.parse(written[0..10]) orelse return error.TestUnexpectedResult;

        try testing.expect(day.days() >= test_range.min.days());
        try testing.expect(day.days() <= test_range.max.days());
        try testing.expect(try test_digits(written[11..13]) < 24);
        try testing.expect(try test_digits(written[14..16]) < 60);
        try testing.expect(try test_digits(written[17..19]) < 60);
    }
}

test "unix_time agrees with the date it encodes" {
    var harness: TestHarness = undefined;

    harness.init(11);

    const context = harness.context();

    for (0..256) |_| {
        harness.text.reset();
        try unix_time(&context, test_range);

        const seconds = try std.fmt.parseInt(i64, harness.text.since(0), 10);
        const day = Date.from_days(@divFloor(seconds, seconds_per_day));

        try testing.expect(day.days() >= test_range.min.days());
        try testing.expect(day.days() <= test_range.max.days());
    }
}

test "the calendar pickers write values from their tables" {
    var harness: TestHarness = undefined;

    harness.init(13);

    const context = harness.context();

    for (0..256) |_| {
        harness.text.reset();
        try month(&context);

        const month_number = try test_digits(harness.text.since(0));

        try testing.expect(month_number >= 1);
        try testing.expect(month_number <= 12);

        harness.text.reset();
        try day_of_month(&context);

        const day_number = try test_digits(harness.text.since(0));

        try testing.expect(day_number >= 1);
        try testing.expect(day_number <= 31);

        harness.text.reset();
        try time(&context);
        try testing.expectEqual(@as(usize, 8), harness.text.since(0).len);
    }
}

test "a full text storage refuses a date and keeps what was written" {
    var buffer: [9]u8 = undefined;
    var text: Text = .init(&buffer);
    var prng = PRNG{ .state = 5 };

    const corpus = @import("locale.zig").Locale.en_us.corpus();
    const context = Context{ .corpus = corpus, .prng = &prng, .text = &text };

    try text.write("x");

    const refused = date(&context, test_range);

    try testing.expectError(error.TextExhausted, refused);
    try testing.expectEqualStrings("x", text.since(0));
}
