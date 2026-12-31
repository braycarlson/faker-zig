const std = @import("std");

const assert = std.debug.assert;

pub const Text = struct {
    buffer: []u8,
    used: u32,

    pub const Error = error{TextExhausted};
    pub const bytes_max: u32 = std.math.maxInt(u32);
    const integer_digit_count_max: u32 = 20;

    pub fn init(buffer: []u8) Text {
        assert(buffer.len <= bytes_max);

        const result = Text{ .buffer = buffer, .used = 0 };

        assert(result.unused_bytes() == buffer.len);

        return result;
    }

    pub fn reset(text: *Text) void {
        assert(text.used <= text.buffer.len);

        text.used = 0;

        assert(text.unused_bytes() == text.buffer.len);
    }

    pub fn rewind(text: *Text, mark: u32) void {
        assert(mark <= text.used);
        assert(text.used <= text.buffer.len);

        text.used = mark;
    }

    pub fn since(text: *const Text, mark: u32) []const u8 {
        assert(mark <= text.used);
        assert(text.used <= text.buffer.len);

        return text.buffer[mark..text.used];
    }

    pub fn since_mutable(text: *Text, mark: u32) []u8 {
        assert(mark <= text.used);
        assert(text.used <= text.buffer.len);

        return text.buffer[mark..text.used];
    }

    pub fn unused_bytes(text: *const Text) u32 {
        assert(text.used <= text.buffer.len);

        const result: u32 = @intCast(text.buffer.len - text.used);

        assert(result <= text.buffer.len);

        return result;
    }

    pub fn write(text: *Text, bytes: []const u8) Error!void {
        assert(bytes.len <= std.math.maxInt(u32));
        assert(text.used <= text.buffer.len);

        if (bytes.len > text.unused_bytes()) return error.TextExhausted;

        @memcpy(text.buffer[text.used..][0..bytes.len], bytes);
        text.used += @intCast(bytes.len);

        assert(text.used <= text.buffer.len);
    }

    pub fn write_byte(text: *Text, byte: u8) Error!void {
        assert(byte < 0x80);
        assert(text.used <= text.buffer.len);

        if (text.unused_bytes() == 0) return error.TextExhausted;

        text.buffer[text.used] = byte;
        text.used += 1;
    }

    pub fn write_integer(text: *Text, value: u64, digit_count_min: u32) Error!void {
        assert(std.math.log10_int(value | 1) < integer_digit_count_max);
        assert(digit_count_min <= integer_digit_count_max);
        assert(text.used <= text.buffer.len);

        var digits: [integer_digit_count_max]u8 = undefined;
        var remaining = value;
        var count: u32 = 0;

        for (0..integer_digit_count_max) |_| {
            const digit: u8 = @intCast(@rem(remaining, 10));

            digits[integer_digit_count_max - 1 - count] = '0' + digit;
            remaining = @divTrunc(remaining, 10);
            count += 1;

            if (remaining == 0) {
                if (count >= digit_count_min) break;
            }
        }

        assert(remaining == 0);
        assert(count >= digit_count_min);

        try text.write(digits[integer_digit_count_max - count ..]);
    }

    pub fn write_signed(text: *Text, value: i64) Error!void {
        assert(std.math.log10_int(@abs(value) | 1) < integer_digit_count_max);
        assert(text.used <= text.buffer.len);

        const mark = text.used;
        errdefer text.rewind(mark);

        if (value < 0) try text.write_byte('-');

        try text.write_integer(@abs(value), 1);
    }
};

const testing = std.testing;

test "writes append and refuse past the end without changing what was written" {
    var buffer: [8]u8 = undefined;
    var text: Text = .init(&buffer);

    try text.write("abc");
    try text.write_byte('d');

    const refused = text.write("efghi");

    try testing.expectError(error.TextExhausted, refused);
    try testing.expectEqualStrings("abcd", text.since(0));

    try text.write("efgh");

    const full = text.write_byte('i');

    try testing.expectError(error.TextExhausted, full);
    try testing.expectEqualStrings("abcdefgh", text.since(0));
}

test "integers are written in decimal with the requested zero padding" {
    var buffer: [64]u8 = undefined;
    var text: Text = .init(&buffer);

    try text.write_integer(0, 1);
    try text.write_byte(' ');
    try text.write_integer(42, 5);
    try text.write_byte(' ');
    try text.write_integer(std.math.maxInt(u64), 1);
    try text.write_byte(' ');
    try text.write_signed(-9);
    try text.write_byte(' ');
    try text.write_signed(std.math.minInt(i64));

    const expected = "0 00042 18446744073709551615 -9 -9223372036854775808";

    try testing.expectEqualStrings(expected, text.since(0));
}

test "a failed signed write leaves nothing behind" {
    var buffer: [3]u8 = undefined;
    var text: Text = .init(&buffer);

    const refused = text.write_signed(-1234);

    try testing.expectError(error.TextExhausted, refused);
    try testing.expectEqual(@as(u32, 0), text.used);
}

test Text {
    var buffer: [32]u8 = undefined;
    var text: Text = .init(&buffer);

    try text.write("keep");

    const mark = text.used;

    try text.write(" discard");
    text.rewind(mark);
    try text.write("!");

    try testing.expectEqualStrings("keep!", text.since(0));

    text.reset();

    try testing.expectEqual(@as(u32, 32), text.unused_bytes());
}
