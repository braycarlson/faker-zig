const std = @import("std");

const context_module = @import("context.zig");
const date_module = @import("date.zig");
const identifier_module = @import("identifier.zig");
const pattern_module = @import("pattern.zig");
const text_module = @import("text.zig");

const assert = std.debug.assert;

const Context = context_module.Context;
const Date = date_module.Date;
const Text = text_module.Text;

pub fn credit_card_number(context: *const Context) Text.Error!void {
    assert(context.corpus.credit_cards.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    const card = context.corpus.credit_cards.pick(context.prng);
    const prefix = context.pick(&card.prefixes);

    assert(prefix.len < card.length);

    const mark = context.mark();
    errdefer context.truncate(mark);

    try pattern_module.numerify_write(context, prefix);

    const prefix_length = context.mark() - mark;

    assert(prefix_length == prefix.len);

    for (prefix_length..card.length - 1) |_| try context.write_digit(0);

    const digits = context.since_mutable(mark);

    try context.write_byte('0' + identifier_module.luhn_digit(digits));

    assert(context.mark() - mark == card.length);
}

pub fn credit_card_provider(context: *const Context) Text.Error!void {
    assert(context.corpus.credit_cards.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    const card = context.corpus.credit_cards.pick(context.prng);

    try context.write(card.name);
}

pub fn credit_card_security_code(context: *const Context) Text.Error!void {
    assert(context.corpus.credit_cards.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    const card = context.corpus.credit_cards.pick(context.prng);
    const mark = context.mark();
    errdefer context.truncate(mark);

    for (0..card.security_code_length) |_| try context.write_digit(0);

    assert(context.mark() - mark == card.security_code_length);
}

pub fn credit_card_expiry(context: *const Context, range: Date.Range) Text.Error!void {
    assert(range.valid());
    assert(context.text.used <= context.text.buffer.len);

    const expiry = range.pick(context.prng);
    const mark = context.mark();
    errdefer context.truncate(mark);

    try context.write_integer(expiry.month, 2);
    try context.write_byte('/');
    try context.write_integer(@rem(expiry.year, 100), 2);
}

pub fn currency_code(context: *const Context) Text.Error!void {
    assert(context.corpus.currencies.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    const currency = context.corpus.currencies.pick(context.prng);

    try context.write(currency.code);
}

pub fn currency_name(context: *const Context) Text.Error!void {
    assert(context.corpus.currencies.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    const currency = context.corpus.currencies.pick(context.prng);

    try context.write(currency.name);
}

pub fn price_tag(context: *const Context) Text.Error!void {
    assert(context.corpus.price_formats.items.len > 0);
    assert(context.corpus.price_prefix.len > 0);

    const format = context.pick(&context.corpus.price_formats);
    const mark = context.mark();
    errdefer context.truncate(mark);

    try context.write(context.corpus.price_prefix);
    try pattern_module.numerify_write(context, format);
}

const testing = std.testing;

const Fixture = @import("fixture.zig").Fixture;

fn test_luhn_valid(digits: []const u8) bool {
    assert(digits.len > 1);
    assert(digits.len <= 64);

    var total: u32 = 0;

    for (0..digits.len) |offset| {
        const digit: u32 = digits[digits.len - 1 - offset] - '0';

        if (offset % 2 == 1) {
            total += @divFloor(digit * 2, 10) + @rem(digit * 2, 10);
        } else {
            total += digit;
        }
    }

    return @rem(total, 10) == 0;
}

test "a credit card number passes the Luhn check and has its card's length" {
    var fixture: Fixture = undefined;

    const context = fixture.context(.en_us, 111);

    for (0..5000) |_| {
        fixture.reset();
        try credit_card_number(&context);

        const written = fixture.written();

        try testing.expect(written.len >= 12);
        try testing.expect(written.len <= 19);
        try testing.expect(test_luhn_valid(written));
    }
}

test "an expiry is a two digit month and a two digit year inside its range" {
    var fixture: Fixture = undefined;

    const context = fixture.context(.en_us, 113);

    const range = Date.Range{
        .min = .{ .year = 2026, .month = 1, .day = 1 },
        .max = .{ .year = 2036, .month = 12, .day = 31 },
    };

    for (0..500) |_| {
        fixture.reset();
        try credit_card_expiry(&context, range);

        const written = fixture.written();
        const month = try std.fmt.parseInt(u8, written[0..2], 10);
        const year = try std.fmt.parseInt(u8, written[3..5], 10);

        try testing.expectEqual(@as(usize, 5), written.len);
        try testing.expect(month >= 1);
        try testing.expect(month <= 12);
        try testing.expect(year >= 26);
        try testing.expect(year <= 36);
    }
}

test "a price tag starts with the locale's prefix" {
    var fixture: Fixture = undefined;

    const canada = fixture.context(.en_ca, 115);

    try price_tag(&canada);
    try testing.expect(std.mem.startsWith(u8, fixture.written(), "$\u{a0}"));

    const united_states = fixture.context(.en_us, 115);

    try price_tag(&united_states);
    try testing.expect(std.mem.startsWith(u8, fixture.written(), "$"));
    try testing.expect(std.ascii.isDigit(fixture.written()[1]));
}
