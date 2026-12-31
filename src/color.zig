const std = @import("std");

const context_module = @import("context.zig");
const text_module = @import("text.zig");

const assert = std.debug.assert;

const Context = context_module.Context;
const Text = text_module.Text;

const color_max: u64 = 0xff_ffff;

pub fn color_name(context: *const Context) Text.Error!void {
    assert(context.corpus.color_names.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    try context.write_pick(&context.corpus.color_names);
}

pub fn color_name_safe(context: *const Context) Text.Error!void {
    assert(context.corpus.color_names_safe.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    try context.write_pick(&context.corpus.color_names_safe);
}

pub fn color_hex(context: *const Context) Text.Error!void {
    assert(color_max == (1 << 24) - 1);
    assert(context.text.used <= context.text.buffer.len);

    const mark = context.mark();
    errdefer context.truncate(mark);

    try context.write_byte('#');
    try context.write_hex(1 + context.prng.int_inclusive(color_max - 1), 6);
}

pub fn color_hex_safe(context: *const Context) Text.Error!void {
    assert(context.text.used <= context.text.buffer.len);
    assert(15 * 17 == 0xff);

    const mark = context.mark();
    errdefer context.truncate(mark);

    try context.write_byte('#');

    for (0..3) |_| try context.write_hex(context.prng.int_inclusive(15) * 17, 2);
}

pub fn color_rgb(context: *const Context) Text.Error!void {
    assert(context.text.used <= context.text.buffer.len);
    assert(context.text.buffer.len <= Text.bytes_max);

    try channels_write(context);
}

pub fn color_rgb_css(context: *const Context) Text.Error!void {
    assert(context.text.used <= context.text.buffer.len);
    assert(context.text.buffer.len <= Text.bytes_max);

    const mark = context.mark();
    errdefer context.truncate(mark);

    try context.write("rgb(");
    try channels_write(context);
    try context.write_byte(')');
}

fn channels_write(context: *const Context) Text.Error!void {
    assert(context.text.used <= context.text.buffer.len);
    assert(context.text.buffer.len <= Text.bytes_max);

    const mark = context.mark();
    errdefer context.truncate(mark);

    for (0..3) |position| {
        if (position > 0) try context.write_byte(',');

        try context.write_integer(context.prng.int_inclusive(255), 1);
    }
}

const testing = std.testing;

const Fixture = @import("fixture.zig").Fixture;

test "the hex colors are six hex digits, and the safe ones repeat each digit" {
    var fixture: Fixture = undefined;

    const context = fixture.context(.en_us, 121);

    for (0..1000) |_| {
        fixture.reset();
        try color_hex(&context);

        const hex = fixture.written();
        const value = try std.fmt.parseInt(u32, hex[1..], 16);

        try testing.expectEqual(@as(usize, 7), hex.len);
        try testing.expect(value >= 1);

        fixture.reset();
        try color_hex_safe(&context);

        const safe = fixture.written();

        try testing.expectEqual(safe[1], safe[2]);
        try testing.expectEqual(safe[3], safe[4]);
        try testing.expectEqual(safe[5], safe[6]);
    }
}

test "an RGB color is three channels from zero to 255" {
    var fixture: Fixture = undefined;

    const context = fixture.context(.en_us, 123);

    for (0..1000) |_| {
        fixture.reset();
        try color_rgb_css(&context);

        const written = fixture.written();

        try testing.expect(std.mem.startsWith(u8, written, "rgb("));
        try testing.expect(std.mem.endsWith(u8, written, ")"));

        var channels = std.mem.splitScalar(u8, written[4 .. written.len - 1], ',');

        for (0..3) |_| {
            const channel = channels.next() orelse return error.ChannelMissing;

            _ = try std.fmt.parseInt(u8, channel, 10);
        }

        const extra = channels.next();

        try testing.expectEqual(@as(?[]const u8, null), extra);
    }
}
