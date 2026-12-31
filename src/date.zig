const std = @import("std");

const prng_module = @import("prng.zig");

const assert = std.debug.assert;

const PRNG = prng_module.PRNG;

pub const Date = struct {
    year: u16,
    month: u8,
    day: u8,

    pub const Range = struct {
        min: Date,
        max: Date,

        pub fn valid(range: *const Range) bool {
            if (!range.min.valid()) return false;
            if (!range.max.valid()) return false;
            return range.min.days() <= range.max.days();
        }

        pub fn pick(range: *const Range, prng: *PRNG) Date {
            assert(range.valid());
            assert(prng.state +% 1 != prng.state);

            const first = range.min.days();
            const span: u64 = @intCast(range.max.days() - first);
            const offset: i64 = @intCast(prng.int_inclusive(span));
            const result = Date.from_days(first + offset);

            assert(result.days() >= first);
            assert(result.days() <= range.max.days());

            return result;
        }
    };

    pub const day_count_cycle: u32 = 146_097;
    pub const days_epoch_offset: i64 = 719_468;
    pub const year_max: u16 = 9999;
    pub const year_min: u16 = 1;

    pub fn valid(date: Date) bool {
        assert(year_min < year_max);
        assert(date.month <= 0xff);

        if (date.year < year_min) return false;
        if (date.year > year_max) return false;
        if (date.month < 1) return false;
        if (date.month > 12) return false;
        if (date.day < 1) return false;
        return date.day <= days_in_month(date.year, date.month);
    }

    pub fn parse(text: []const u8) ?Date {
        assert(text.len <= std.math.maxInt(u32));
        assert(year_min <= year_max);

        if (text.len != 10) return null;
        if (text[4] != '-') return null;
        if (text[7] != '-') return null;

        const year = digits_parse(text[0..4]) orelse return null;
        const month = digits_parse(text[5..7]) orelse return null;
        const day = digits_parse(text[8..10]) orelse return null;

        const result = Date{
            .year = @intCast(year),
            .month = @intCast(month),
            .day = @intCast(day),
        };

        if (!result.valid()) return null;
        return result;
    }

    pub fn days(date: Date) i64 {
        assert(date.valid());
        assert(date.year >= year_min);

        const year: i64 = if (date.month <= 2) @as(i64, date.year) - 1 else date.year;
        const era = @divFloor(year, 400);
        const year_of_era = year - era * 400;
        const month_shifted: i64 = if (date.month > 2) date.month - 3 else @as(i64, date.month) + 9;
        const day_of_year = @divFloor(153 * month_shifted + 2, 5) + date.day - 1;

        const day_of_era = year_of_era * 365 + @divFloor(year_of_era, 4) -
            @divFloor(year_of_era, 100) + day_of_year;

        assert(day_of_era >= 0);
        assert(day_of_era < day_count_cycle);

        return era * day_count_cycle + day_of_era - days_epoch_offset;
    }

    pub fn from_days(day_number: i64) Date {
        assert(day_number >= days_first);
        assert(day_number <= days_last);

        const shifted = day_number + days_epoch_offset;
        const era = @divFloor(shifted, day_count_cycle);
        const day_of_era = shifted - era * day_count_cycle;

        const year_of_era = @divFloor(
            day_of_era - @divFloor(day_of_era, 1460) + @divFloor(day_of_era, 36524) -
                @divFloor(day_of_era, 146096),
            365,
        );

        const day_of_year = day_of_era -
            (365 * year_of_era + @divFloor(year_of_era, 4) - @divFloor(year_of_era, 100));

        const month_shifted = @divFloor(5 * day_of_year + 2, 153);
        const day = day_of_year - @divFloor(153 * month_shifted + 2, 5) + 1;
        const month = if (month_shifted < 10) month_shifted + 3 else month_shifted - 9;
        const year = year_of_era + era * 400 + @as(i64, @intFromBool(month <= 2));

        const result = Date{
            .year = @intCast(year),
            .month = @intCast(month),
            .day = @intCast(day),
        };

        assert(result.valid());

        return result;
    }

    pub fn weekday(date: Date) u8 {
        assert(date.valid());
        assert(date.month >= 1);

        const result: u8 = @intCast(@mod(date.days() + 3, 7));

        assert(result < 7);

        return result;
    }

    pub fn format(date: Date, writer: *std.Io.Writer) std.Io.Writer.Error!void {
        assert(date.valid());
        assert(writer.end <= writer.buffer.len);

        try writer.print("{d:0>4}-{d:0>2}-{d:0>2}", .{ date.year, date.month, date.day });
    }

    fn digits_parse(text: []const u8) ?u32 {
        assert(text.len > 0);
        assert(text.len <= 4);

        var result: u32 = 0;

        for (text) |byte| {
            if (byte < '0') return null;
            if (byte > '9') return null;

            result = result * 10 + (byte - '0');
        }

        assert(result <= year_max);

        return result;
    }
};

pub const days_first: i64 = -719_162;
pub const days_last: i64 = 2_932_896;

comptime {
    assert(Date.days(.{ .year = 1, .month = 1, .day = 1 }) == days_first);
    assert(Date.days(.{ .year = 9999, .month = 12, .day = 31 }) == days_last);
    assert(Date.days(.{ .year = 1970, .month = 1, .day = 1 }) == 0);
}

pub fn days_in_month(year: u16, month: u8) u8 {
    assert(year >= Date.year_min);
    assert(month >= 1);
    assert(month <= 12);

    const lengths = [12]u8{ 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 };

    if (month == 2) {
        if (leap(year)) return 29;
    }

    const result = lengths[month - 1];

    assert(result >= 28);
    assert(result <= 31);

    return result;
}

pub fn leap(year: u16) bool {
    assert(year >= Date.year_min);
    assert(year <= Date.year_max);

    if (@rem(year, 400) == 0) return true;
    if (@rem(year, 100) == 0) return false;
    return @rem(year, 4) == 0;
}

const testing = std.testing;

test "day numbers agree with the proleptic Gregorian ordinals Python computes" {
    const cases = [_]struct { date: Date, days: i64 }{
        .{ .date = .{ .year = 1970, .month = 1, .day = 1 }, .days = 0 },
        .{ .date = .{ .year = 2000, .month = 2, .day = 29 }, .days = 11_016 },
        .{ .date = .{ .year = 2000, .month = 3, .day = 1 }, .days = 11_017 },
        .{ .date = .{ .year = 1960, .month = 1, .day = 1 }, .days = -3653 },
        .{ .date = .{ .year = 1900, .month = 3, .day = 1 }, .days = -25_508 },
        .{ .date = .{ .year = 2026, .month = 10, .day = 23 }, .days = 20_749 },
    };

    for (cases) |case| {
        const days = case.date.days();
        const back = Date.from_days(case.days);

        try testing.expectEqual(case.days, days);
        try testing.expectEqual(case.date, back);
    }
}

test "every day from year one to year 9999 converts to a date and back" {
    var previous = Date.from_days(days_first);

    try testing.expectEqual(Date{ .year = 1, .month = 1, .day = 1 }, previous);

    var day_number: i64 = days_first + 1;

    while (day_number <= days_last) : (day_number += 1) {
        const current = Date.from_days(day_number);

        try testing.expectEqual(day_number, current.days());
        try testing.expect(current.valid());

        if (current.day == 1) {
            try testing.expectEqual(days_in_month(previous.year, previous.month), previous.day);
        } else {
            try testing.expectEqual(previous.day + 1, current.day);
        }

        previous = current;
    }

    try testing.expectEqual(Date{ .year = 9999, .month = 12, .day = 31 }, previous);
}

test "weekdays count from Monday and 1970-01-01 is a Thursday" {
    const epoch: Date = .{ .year = 1970, .month = 1, .day = 1 };
    const today: Date = .{ .year = 2026, .month = 10, .day = 23 };

    try testing.expectEqual(@as(u8, 3), epoch.weekday());
    try testing.expectEqual(@as(u8, 4), today.weekday());
}

test "parse accepts exactly a valid ISO calendar date" {
    const valid = Date.parse("2024-02-29") orelse return error.TestUnexpectedResult;

    try testing.expectEqual(Date{ .year = 2024, .month = 2, .day = 29 }, valid);

    const refused = [_][]const u8{
        "2023-02-29",
        "2024-13-01",
        "2024-00-10",
        "0000-01-01",
        "2024-1-01",
        "2024/01/01",
        "2024-01-32",
        "20240101",
        "2024-01-01 ",
    };

    for (refused) |text| {
        try testing.expectEqual(@as(?Date, null), Date.parse(text));
    }
}

test "a picked date stays inside its range and reaches both ends of a short one" {
    const range = Date.Range{
        .min = .{ .year = 1999, .month = 12, .day = 31 },
        .max = .{ .year = 2000, .month = 1, .day = 1 },
    };

    var prng = PRNG{ .state = 3 };
    var seen_min = false;
    var seen_max = false;

    for (0..256) |_| {
        const picked = range.pick(&prng);

        if (std.meta.eql(picked, range.min)) seen_min = true;
        if (std.meta.eql(picked, range.max)) seen_max = true;

        try testing.expect(picked.days() >= range.min.days());
        try testing.expect(picked.days() <= range.max.days());
    }

    try testing.expect(seen_min);
    try testing.expect(seen_max);
}

test Date {
    var buffer: [16]u8 = undefined;
    var writer: std.Io.Writer = .fixed(&buffer);

    const birthday = Date.parse("1988-07-04") orelse return error.DateInvalid;

    try writer.print("{f}", .{birthday});
    try testing.expectEqualStrings("1988-07-04", writer.buffered());
    try testing.expectEqual(@as(i64, 6759), birthday.days());
}
