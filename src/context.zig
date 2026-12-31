const std = @import("std");

const corpus_module = @import("corpus.zig");
const prng_module = @import("prng.zig");
const text_module = @import("text.zig");

const assert = std.debug.assert;

const Corpus = corpus_module.Corpus;
const PRNG = prng_module.PRNG;
const Table = corpus_module.Table;
const Text = text_module.Text;

pub const Context = struct {
    corpus: *const Corpus,
    prng: *PRNG,
    text: *Text,

    pub fn mark(context: *const Context) u32 {
        assert(context.text.used <= context.text.buffer.len);
        assert(context.text.buffer.len <= std.math.maxInt(u32));

        return context.text.used;
    }

    pub fn since_mutable(context: *const Context, start: u32) []u8 {
        assert(start <= context.text.used);
        assert(context.text.used <= context.text.buffer.len);

        return context.text.since_mutable(start);
    }

    pub fn truncate(context: *const Context, end: u32) void {
        assert(end <= context.text.used);
        assert(context.text.used <= context.text.buffer.len);

        context.text.rewind(end);
    }

    pub fn pick(context: *const Context, table: *const Table) []const u8 {
        assert(table.items.len > 0);
        assert(context.text.used <= context.text.buffer.len);

        const result = table.pick(context.prng);

        assert(result.len <= Text.bytes_max);

        return result;
    }

    pub fn write(context: *const Context, bytes: []const u8) Text.Error!void {
        assert(bytes.len <= Text.bytes_max);
        assert(context.text.used <= context.text.buffer.len);

        try context.text.write(bytes);
    }

    pub fn write_byte(context: *const Context, byte: u8) Text.Error!void {
        assert(byte < 0x80);
        assert(context.text.used <= context.text.buffer.len);

        try context.text.write_byte(byte);
    }

    pub fn write_pick(context: *const Context, table: *const Table) Text.Error!void {
        assert(table.items.len > 0);
        assert(context.text.used <= context.text.buffer.len);

        try context.text.write(context.pick(table));
    }

    pub fn write_integer(
        context: *const Context,
        value: u64,
        digit_count_min: u32,
    ) Text.Error!void {
        assert(std.math.log10_int(value | 1) < 20);
        assert(digit_count_min <= 20);

        try context.text.write_integer(value, digit_count_min);
    }

    pub fn write_signed(context: *const Context, value: i64) Text.Error!void {
        assert(std.math.log10_int(@abs(value) | 1) < 20);
        assert(context.text.used <= context.text.buffer.len);

        try context.text.write_signed(value);
    }

    pub fn write_digit(context: *const Context, digit_min: u8) Text.Error!void {
        assert(digit_min <= 9);
        assert(context.text.used <= context.text.buffer.len);

        const digit: u8 = @intCast(context.prng.int_inclusive(9 - digit_min));

        try context.text.write_byte('0' + digit_min + digit);
    }

    pub fn write_hex(context: *const Context, value: u64, digit_count: u32) Text.Error!void {
        assert(digit_count > 0);
        assert(digit_count <= 16);
        if (digit_count < 16) assert(value >> @intCast(4 * digit_count) == 0);

        var digits: [16]u8 = undefined;

        for (0..digit_count) |position| {
            const shift: u6 = @intCast(4 * (digit_count - 1 - position));
            const nibble: u4 = @truncate(value >> shift);

            digits[position] = hex_lower[nibble];
        }

        try context.text.write(digits[0..digit_count]);
    }
};

pub const hex_lower = "0123456789abcdef";
pub const hex_upper = "0123456789ABCDEF";

const testing = std.testing;

test Context {
    const corpus = @import("locale.zig").Locale.en_us.corpus();

    var prng = PRNG{ .state = 1 };
    var buffer: [64]u8 = undefined;
    var text: Text = .init(&buffer);

    const context = Context{ .corpus = corpus, .prng = &prng, .text = &text };

    try context.write("id-");
    try context.write_hex(0xbeef, 6);
    try context.write_byte(' ');
    try context.write_integer(7, 3);
    try context.write_byte(' ');
    try context.write_digit(1);

    const written = text.since(0);

    try testing.expectEqualStrings("id-00beef 007 ", written[0..14]);
    try testing.expect(written[14] >= '1');
    try testing.expect(written[14] <= '9');
}
