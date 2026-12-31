const std = @import("std");

const context_module = @import("context.zig");
const corpus_module = @import("corpus.zig");
const pattern_module = @import("pattern.zig");
const specification_module = @import("specification.zig");
const text_module = @import("text.zig");

const assert = std.debug.assert;

const Context = context_module.Context;
const Corpus = corpus_module.Corpus;
const Specification = specification_module.Specification;
const Text = text_module.Text;

const isbn_length: u32 = 13;
const vin_characters = "1234567890ABCDEFGHJKLMNPRSTUVWXYZ";
const vin_weights = [16]u8{ 8, 7, 6, 5, 4, 3, 2, 10, 9, 8, 7, 6, 5, 4, 3, 2 };

pub fn ssn(context: *const Context) Text.Error!void {
    assert(@typeInfo(@TypeOf(context.corpus.ssn)).@"enum".field_names.len == 2);
    assert(context.text.used <= context.text.buffer.len);

    switch (context.corpus.ssn) {
        .canada => try insurance_number_write(context),
        .united_states => try social_security_number_write(context),
    }
}

pub fn isbn10(context: *const Context) Text.Error!void {
    assert(context.corpus.isbn_prefixes.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    const parts = isbn_parts_pick(context);
    const pieces = [_][]const u8{ parts.group, parts.registrant(), parts.publication() };
    const mark = context.mark();
    errdefer context.truncate(mark);

    var total: u32 = 0;
    var weight: u32 = 1;

    for (pieces) |part| {
        for (part) |digit| {
            total += weight * (digit - '0');
            weight += 1;
        }

        try context.write(part);
        try context.write_byte('-');
    }

    assert(weight == 10);

    const remainder = @rem(total, 11);

    try context.write_byte(if (remainder == 10) 'X' else '0' + @as(u8, @intCast(remainder)));
}

pub fn isbn13(context: *const Context) Text.Error!void {
    assert(context.corpus.isbn_prefixes.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    const parts = isbn_parts_pick(context);
    const pieces = [_][]const u8{ parts.ean, parts.group, parts.registrant(), parts.publication() };
    const mark = context.mark();
    errdefer context.truncate(mark);

    var total: u32 = 0;
    var position: u32 = 0;

    for (pieces) |part| {
        for (part) |digit| {
            total += (if (position % 2 == 0) @as(u32, 1) else 3) * (digit - '0');
            position += 1;
        }

        try context.write(part);
        try context.write_byte('-');
    }

    assert(position == isbn_length - 1);

    try context.write_byte('0' + @as(u8, @intCast(@rem(10 - @rem(total, 10), 10))));
}

pub fn ean8(context: *const Context) Text.Error!void {
    assert(context.text.used <= context.text.buffer.len);
    assert(context.text.buffer.len <= Text.bytes_max);

    try ean_write(context, 8);
}

pub fn ean13(context: *const Context) Text.Error!void {
    assert(context.text.used <= context.text.buffer.len);
    assert(context.text.buffer.len <= Text.bytes_max);

    try ean_write(context, 13);
}

pub fn vin(context: *const Context) Text.Error!void {
    assert(vin_characters.len == 33);
    assert(context.text.used <= context.text.buffer.len);

    var characters: [16]u8 = undefined;

    for (characters[0..12]) |*character| {
        character.* = vin_characters[context.prng.index(vin_characters.len)];
    }

    for (characters[12..16]) |*character| {
        character.* = '0' + @as(u8, @intCast(context.prng.int_inclusive(9)));
    }

    const check = @rem(vin_weight(&characters), 11);
    const mark = context.mark();
    errdefer context.truncate(mark);

    try context.write(characters[0..8]);
    try context.write_byte(if (check == 10) 'X' else '0' + @as(u8, @intCast(check)));
    try context.write(characters[8..16]);

    assert(context.mark() - mark == 17);
}

pub fn uuid4(context: *const Context) Text.Error!void {
    assert(context.text.used <= context.text.buffer.len);
    assert(context.text.buffer.len <= Text.bytes_max);

    var bytes: [16]u8 = undefined;

    context.prng.fill(&bytes);

    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;

    const mark = context.mark();
    errdefer context.truncate(mark);

    for (bytes, 0..) |byte, position| {
        if (position == 4) try context.write_byte('-');
        if (position == 6) try context.write_byte('-');
        if (position == 8) try context.write_byte('-');
        if (position == 10) try context.write_byte('-');

        try context.write_hex(byte, 2);
    }

    assert(context.mark() - mark == 36);
}

pub fn md5(context: *const Context) Text.Error!void {
    assert(context.text.used <= context.text.buffer.len);
    assert(context.text.buffer.len <= Text.bytes_max);

    try hex_write(context, 32);
}

pub fn sha1(context: *const Context) Text.Error!void {
    assert(context.text.used <= context.text.buffer.len);
    assert(context.text.buffer.len <= Text.bytes_max);

    try hex_write(context, 40);
}

pub fn sha256(context: *const Context) Text.Error!void {
    assert(context.text.used <= context.text.buffer.len);
    assert(context.text.buffer.len <= Text.bytes_max);

    try hex_write(context, 64);
}

pub fn license_plate(context: *const Context) Text.Error!void {
    assert(context.corpus.license_plate_formats.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    const format = context.pick(&context.corpus.license_plate_formats);

    const source = Specification.Bothify{
        .pattern = format,
        .letters = pattern_module.letters_upper,
    };

    try pattern_module.write(context, &source, .digits_and_letters);
}

pub fn luhn_digit(digits: []const u8) u8 {
    assert(digits.len > 0);
    assert(digits.len <= 64);

    var total: u32 = 0;

    for (0..digits.len) |offset| {
        const digit: u32 = digits[digits.len - 1 - offset] - '0';

        assert(digit <= 9);

        if (offset % 2 == 0) {
            const doubled = digit * 2;

            total += if (doubled > 9) doubled - 9 else doubled;
        } else {
            total += digit;
        }
    }

    const result: u8 = @intCast(@rem(10 - @rem(total, 10), 10));

    assert(result <= 9);

    return result;
}

fn social_security_number_write(context: *const Context) Text.Error!void {
    assert(context.corpus.ssn == .united_states);
    assert(context.text.used <= context.text.buffer.len);

    var area = 1 + context.prng.int_inclusive(898);

    if (area == 666) area += 1;

    const mark = context.mark();
    errdefer context.truncate(mark);

    try context.write_integer(area, 3);
    try context.write_byte('-');
    try context.write_integer(1 + context.prng.int_inclusive(98), 2);
    try context.write_byte('-');
    try context.write_integer(1 + context.prng.int_inclusive(9998), 4);
}

fn insurance_number_write(context: *const Context) Text.Error!void {
    assert(context.corpus.ssn == .canada);
    assert(context.text.used <= context.text.buffer.len);

    var digits = [9]u8{ 0, 1, 2, 3, 4, 5, 6, 7, 8 };

    context.prng.shuffle(u8, &digits);

    var total: u32 = 0;

    for (digits[0..8]) |digit| total += digit;

    digits[8] = @intCast(@rem(10 - @rem(total, 10), 10));

    for ([_]u32{ 1, 3, 5, 7 }) |position| {
        const digit = digits[position];

        digits[position] = if (digit % 2 == 0) @divExact(digit, 2) else @divExact(digit + 9, 2);
    }

    const mark = context.mark();
    errdefer context.truncate(mark);

    for (digits, 0..) |digit, position| {
        if (position == 3) try context.write_byte(' ');
        if (position == 6) try context.write_byte(' ');

        try context.write_byte('0' + digit);
    }

    assert(context.mark() - mark == 11);
}

const ISBNParts = struct {
    body: [isbn_length]u8,
    body_length: u32,
    ean: []const u8,
    group: []const u8,
    registrant_length: u32,

    fn registrant(parts: *const ISBNParts) []const u8 {
        assert(parts.registrant_length < parts.body_length);
        assert(parts.body_length < isbn_length);

        return parts.body[0..parts.registrant_length];
    }

    fn publication(parts: *const ISBNParts) []const u8 {
        assert(parts.registrant_length < parts.body_length);
        assert(parts.body_length < isbn_length);

        return parts.body[parts.registrant_length..parts.body_length];
    }
};

fn isbn_parts_pick(context: *const Context) ISBNParts {
    assert(context.corpus.isbn_prefixes.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    const prefix = context.corpus.isbn_prefixes.pick(context.prng);
    const group = prefix.groups.pick(context.prng);
    const fixed_length: u32 = @intCast(prefix.ean.len + group.element.len);
    const body_length: u32 = isbn_length - fixed_length - 1;

    var result: ISBNParts = .{
        .body = undefined,
        .body_length = body_length,
        .ean = prefix.ean,
        .group = group.element,
        .registrant_length = 0,
    };

    for (result.body[0..body_length]) |*digit| {
        digit.* = '0' + @as(u8, @intCast(context.prng.int_inclusive(9)));
    }

    const key = result.body[0 .. body_length - 1];

    result.registrant_length = isbn_registrant_length(group.rules, key);

    assert(result.registrant_length < body_length);

    return result;
}

fn isbn_registrant_length(rules: []const Corpus.ISBNRule, key: []const u8) u32 {
    assert(rules.len > 0);
    assert(key.len > 0);

    for (rules) |rule| {
        assert(rule.min.len == key.len);

        if (std.mem.order(u8, rule.min, key) != .gt) {
            if (std.mem.order(u8, key, rule.max) != .gt) return rule.registrant_length;
        }
    }

    unreachable;
}

fn ean_write(context: *const Context, length: u32) Text.Error!void {
    assert(switch (length) {
        8, 13 => true,
        else => false,
    });

    assert(context.text.used <= context.text.buffer.len);

    var digits: [13]u8 = undefined;
    var total: u32 = 0;

    for (0..length - 1) |position| {
        const digit: u8 = @intCast(context.prng.int_inclusive(9));
        const weight: u32 = if ((position % 2 == 0) == (length == 8)) 3 else 1;

        digits[position] = '0' + digit;
        total += weight * digit;
    }

    digits[length - 1] = '0' + @as(u8, @intCast(@rem(10 - @rem(total, 10), 10)));

    try context.write(digits[0..length]);
}

fn hex_write(context: *const Context, digit_count: u32) Text.Error!void {
    assert(switch (digit_count) {
        32, 40, 64 => true,
        else => false,
    });

    assert(context.text.used <= context.text.buffer.len);

    const mark = context.mark();
    errdefer context.truncate(mark);

    var remaining = digit_count;

    for (0..digit_count) |_| {
        if (remaining == 0) break;

        const chunk: u32 = @min(remaining, 16);
        const value = context.prng.next() >> @intCast(64 - 4 * chunk);

        try context.write_hex(value, chunk);
        remaining -= chunk;
    }

    assert(context.mark() - mark == digit_count);
}

fn vin_weight(characters: *const [16]u8) u32 {
    assert(characters.len == vin_weights.len);
    assert(std.mem.findAny(u8, characters, "IOQ") == null);

    var result: u32 = 0;

    for (characters, vin_weights) |character, weight| {
        result += vin_value(character) * weight;
    }

    assert(result <= 9 * 16 * 10);

    return result;
}

fn vin_value(character: u8) u32 {
    assert(std.ascii.isAlphanumeric(character));
    assert(!std.ascii.isLower(character));

    const result: u32 = if (std.ascii.isDigit(character))
        character - '0'
    else if (character <= 'I')
        character - 'A' + 1
    else if (character <= 'R')
        character - 'J' + 1
    else
        character - 'S' + 2;

    assert(result <= 9);

    return result;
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

fn test_digits_strip(text: []const u8, target: []u8) []const u8 {
    assert(target.len >= text.len);
    assert(text.len > 0);

    var count: u32 = 0;

    for (text) |byte| {
        if (byte == '-') continue;
        if (byte == ' ') continue;

        target[count] = byte;
        count += 1;
    }

    return target[0..count];
}

test "the Luhn digit matches the published example" {
    try testing.expectEqual(@as(u8, 3), luhn_digit("7992739871"));
    try testing.expect(test_luhn_valid("79927398713"));
    try testing.expect(!test_luhn_valid("79927398710"));
}

test "a Canadian insurance number passes the Luhn check" {
    var fixture: Fixture = undefined;

    const context = fixture.context(.en_ca, 91);

    for (0..5000) |_| {
        fixture.reset();
        try ssn(&context);

        const written = fixture.written();
        var digits: [16]u8 = undefined;

        try testing.expectEqual(@as(usize, 11), written.len);
        try testing.expectEqual(@as(u8, ' '), written[3]);
        try testing.expectEqual(@as(u8, ' '), written[7]);
        try testing.expect(test_luhn_valid(test_digits_strip(written, &digits)));
    }
}

test "a United States social security number avoids the reserved areas" {
    var fixture: Fixture = undefined;

    const context = fixture.context(.en_us, 93);

    for (0..5000) |_| {
        fixture.reset();
        try ssn(&context);

        const written = fixture.written();

        try testing.expectEqual(@as(usize, 11), written.len);

        const area = try std.fmt.parseInt(u32, written[0..3], 10);

        try testing.expect(area >= 1);
        try testing.expect(area <= 899);
        try testing.expect(area != 666);

        const group = try std.fmt.parseInt(u32, written[4..6], 10);
        const serial = try std.fmt.parseInt(u32, written[7..11], 10);

        try testing.expect(group >= 1);
        try testing.expect(serial >= 1);
    }
}

test "ISBN check digits satisfy the published validation sums" {
    var fixture: Fixture = undefined;

    const context = fixture.context(.en_us, 95);

    for (0..5000) |_| {
        fixture.reset();
        try isbn13(&context);

        var digits: [32]u8 = undefined;
        const thirteen = test_digits_strip(fixture.written(), &digits);
        var total: u32 = 0;

        try testing.expectEqual(@as(usize, 13), thirteen.len);
        try testing.expectEqual(@as(usize, 4), std.mem.countScalar(u8, fixture.written(), '-'));

        for (thirteen, 0..) |digit, position| {
            total += (if (position % 2 == 0) @as(u32, 1) else 3) * (digit - '0');
        }

        try testing.expectEqual(@as(u32, 0), @rem(total, 10));

        fixture.reset();
        try isbn10(&context);

        const ten = test_digits_strip(fixture.written(), &digits);
        var weighted: u32 = 0;

        try testing.expectEqual(@as(usize, 10), ten.len);

        for (ten, 0..) |digit, position| {
            const value: u32 = if (digit == 'X') 10 else digit - '0';

            weighted += value * @as(u32, @intCast(10 - position));
        }

        try testing.expectEqual(@as(u32, 0), @rem(weighted, 11));
    }
}

test "EAN check digits satisfy the published validation sums" {
    var fixture: Fixture = undefined;

    const context = fixture.context(.en_us, 97);

    for (0..5000) |_| {
        fixture.reset();
        try ean13(&context);

        var total: u32 = 0;

        for (fixture.written(), 0..) |digit, position| {
            total += (if (position % 2 == 0) @as(u32, 1) else 3) * (digit - '0');
        }

        try testing.expectEqual(@as(u32, 0), @rem(total, 10));

        fixture.reset();
        try ean8(&context);

        total = 0;

        for (fixture.written(), 0..) |digit, position| {
            total += (if (position % 2 == 0) @as(u32, 3) else 1) * (digit - '0');
        }

        try testing.expectEqual(@as(u32, 0), @rem(total, 10));
    }
}

test "a VIN carries the check digit the standard computes" {
    var fixture: Fixture = undefined;

    const context = fixture.context(.en_us, 99);
    const weights = [17]u32{ 8, 7, 6, 5, 4, 3, 2, 10, 0, 9, 8, 7, 6, 5, 4, 3, 2 };
    const values = "0123456789.ABCDEFGH.JKLMN.P.R..STUVWXYZ";

    const transliteration = [_]u32{
        0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 0,
        1, 2, 3, 4, 5, 6, 7, 8, 0, 1, 2,
        3, 4, 5, 0, 7, 0, 9, 0, 0, 2, 3,
        4, 5, 6, 7, 8, 9,
    };

    for (0..5000) |_| {
        fixture.reset();
        try vin(&context);

        const written = fixture.written();
        var total: u32 = 0;

        try testing.expectEqual(@as(usize, 17), written.len);

        for (written, weights) |character, weight| {
            const index = std.mem.findScalar(u8, values, character) orelse return error.Character;

            total += transliteration[index] * weight;
        }

        const remainder: u8 = @intCast(@rem(total, 11));
        const check: u8 = if (remainder == 10) 'X' else '0' + remainder;

        try testing.expectEqual(check, written[8]);
        try testing.expect(std.mem.findAny(u8, written, "IOQ") == null);
    }
}

test "a UUID carries version four and the RFC 4122 variant" {
    var fixture: Fixture = undefined;

    const context = fixture.context(.en_us, 101);

    for (0..1000) |_| {
        fixture.reset();
        try uuid4(&context);

        const written = fixture.written();

        try testing.expectEqual(@as(usize, 36), written.len);
        try testing.expectEqual(@as(u8, '4'), written[14]);
        try testing.expect(std.mem.findScalar(u8, "89ab", written[19]) != null);

        for (written, 0..) |byte, position| {
            const hyphen = switch (position) {
                8, 13, 18, 23 => true,
                else => false,
            };

            if (hyphen) {
                try testing.expectEqual(@as(u8, '-'), byte);
            } else {
                try testing.expect(std.ascii.isHex(byte));
                try testing.expect(!std.ascii.isUpper(byte));
            }
        }
    }
}

test "the hash generators write hex of the digest's length" {
    var fixture: Fixture = undefined;

    const context = fixture.context(.en_us, 103);

    try md5(&context);
    try testing.expectEqual(@as(usize, 32), fixture.written().len);

    fixture.reset();
    try sha1(&context);
    try testing.expectEqual(@as(usize, 40), fixture.written().len);

    fixture.reset();
    try sha256(&context);
    try testing.expectEqual(@as(usize, 64), fixture.written().len);

    for (fixture.written()) |byte| try testing.expect(std.ascii.isHex(byte));
}

test "a license plate holds only capitals, digits, and its format's punctuation" {
    var fixture: Fixture = undefined;

    for ([_]@import("locale.zig").Locale{ .en_ca, .en_us }) |locale| {
        const context = fixture.context(locale, 105);

        for (0..1000) |_| {
            fixture.reset();
            try license_plate(&context);

            const written = fixture.written();

            try testing.expect(std.unicode.utf8ValidateSlice(written));

            for (written) |byte| {
                try testing.expect(!std.ascii.isLower(byte));
                try testing.expect(byte != '?');
                try testing.expect(byte != '#');
            }
        }
    }
}
