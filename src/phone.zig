const std = @import("std");

const context_module = @import("context.zig");
const pattern_module = @import("pattern.zig");
const text_module = @import("text.zig");

const assert = std.debug.assert;

const Context = context_module.Context;
const Text = text_module.Text;

pub fn phone_number(context: *const Context) Text.Error!void {
    assert(context.corpus.phone_number_formats.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    const format = context.pick(&context.corpus.phone_number_formats);

    try pattern_module.numerify_write(context, format);
}

pub fn msisdn(context: *const Context) Text.Error!void {
    assert(context.corpus.msisdn_formats.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    const format = context.pick(&context.corpus.msisdn_formats);

    try pattern_module.numerify_write(context, format);
}

pub fn country_calling_code(context: *const Context) Text.Error!void {
    assert(context.corpus.country_calling_codes.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    try context.write_pick(&context.corpus.country_calling_codes);
}

const testing = std.testing;

const fixture_module = @import("fixture.zig");

const Fixture = fixture_module.Fixture;

test "a phone number keeps its format's punctuation and has ten or more digits" {
    var fixture: Fixture = undefined;

    for ([_]@import("locale.zig").Locale{ .en_ca, .en_us }) |locale| {
        const context = fixture.context(locale, 47);

        for (0..1000) |_| {
            fixture.reset();
            try phone_number(&context);

            var digit_count: u32 = 0;

            for (fixture.written()) |byte| {
                if (std.ascii.isDigit(byte)) {
                    digit_count += 1;
                } else {
                    try testing.expect(std.mem.findScalar(u8, "()-+. x", byte) != null);
                }
            }

            try testing.expect(digit_count >= 10);
        }
    }
}

test "an msisdn is thirteen digits" {
    var fixture: Fixture = undefined;

    const context = fixture.context(.en_us, 49);

    try msisdn(&context);

    const written = fixture.written();

    try testing.expectEqual(@as(usize, 13), written.len);

    for (written) |byte| try testing.expect(std.ascii.isDigit(byte));
}
