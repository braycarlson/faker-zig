const std = @import("std");

const context_module = @import("context.zig");
const specification_module = @import("specification.zig");
const text_module = @import("text.zig");

const assert = std.debug.assert;

const Context = context_module.Context;
const Specification = specification_module.Specification;
const Text = text_module.Text;

pub const Placeholders = enum {
    digits,
    digits_and_letters,
    letters,
};

pub const letters_ascii = specification_module.letters_ascii;
pub const letters_upper = "ABCDEFGHIJKLMNOPQRSTUVWXYZ";
const characters_digit = "0123456789";
const characters_special = "!@#$%^&*()_+";
const letters_lower = "abcdefghijklmnopqrstuvwxyz";

pub fn numerify(context: *const Context, payload: Specification.Numerify) Text.Error!void {
    assert(payload.check() == null);
    assert(context.text.used <= context.text.buffer.len);

    try write(context, &.{ .pattern = payload.pattern }, .digits);
}

pub fn lexify(context: *const Context, payload: Specification.Lexify) Text.Error!void {
    assert(payload.check() == null);
    assert(context.text.used <= context.text.buffer.len);

    const source = Specification.Bothify{ .pattern = payload.pattern, .letters = payload.letters };

    try write(context, &source, .letters);
}

pub fn bothify(context: *const Context, payload: Specification.Bothify) Text.Error!void {
    assert(payload.check() == null);
    assert(context.text.used <= context.text.buffer.len);

    try write(context, &payload, .digits_and_letters);
}

pub fn hexify(context: *const Context, payload: Specification.Hexify) Text.Error!void {
    assert(payload.check() == null);
    assert(context.text.used <= context.text.buffer.len);

    const digits = if (payload.upper) context_module.hex_upper else context_module.hex_lower;
    const mark = context.mark();
    errdefer context.truncate(mark);

    var cursor: u32 = 0;

    for (0..payload.pattern.len + 1) |_| {
        const caret = std.mem.findScalarPos(u8, payload.pattern, cursor, '^') orelse
            payload.pattern.len;

        try context.write(payload.pattern[cursor..caret]);

        if (caret == payload.pattern.len) break;

        try context.write_byte(digits[context.prng.index(16)]);
        cursor = @intCast(caret + 1);
    }
}

pub fn element(context: *const Context, payload: Specification.Element) Text.Error!void {
    assert(payload.check() == null);
    assert(payload.separator.len == 1);

    const separator = payload.separator[0];
    const choice_count: u32 = @intCast(std.mem.countScalar(u8, payload.choices, separator) + 1);
    const chosen = context.prng.index(choice_count);

    var pieces = std.mem.splitScalar(u8, payload.choices, separator);
    var choice: ?[]const u8 = null;

    for (0..choice_count) |position| {
        const piece = pieces.next() orelse break;

        if (position == chosen) choice = piece;
    }

    assert(choice != null);

    try context.write(choice orelse "");
}

pub fn string(context: *const Context, payload: Specification.Length) Text.Error!void {
    assert(payload.check() == null);
    assert(letters_ascii.len == 52);

    const mark = context.mark();
    errdefer context.truncate(mark);

    for (0..payload.length) |_| {
        try context.write_byte(letters_ascii[context.prng.index(letters_ascii.len)]);
    }

    assert(context.mark() - mark == payload.length);
}

pub fn password(context: *const Context, payload: Specification.Password) Text.Error!void {
    assert(payload.check() == null);
    assert(payload.length >= payload.category_count());

    var alphabet_buffer: [characters_special.len + 10 + 26 + 26]u8 = undefined;
    var required_buffer: [4]u8 = undefined;

    const categories = [_]struct { enabled: bool, characters: []const u8 }{
        .{ .enabled = payload.special, .characters = characters_special },
        .{ .enabled = payload.digits, .characters = characters_digit },
        .{ .enabled = payload.upper, .characters = letters_upper },
        .{ .enabled = payload.lower, .characters = letters_lower },
    };

    var alphabet_count: u32 = 0;
    var required_count: u32 = 0;

    for (categories) |category| {
        if (category.enabled) {
            const characters = category.characters;
            const pick = context.prng.index(@intCast(characters.len));

            required_buffer[required_count] = characters[pick];
            required_count += 1;

            @memcpy(alphabet_buffer[alphabet_count..][0..characters.len], characters);
            alphabet_count += @intCast(characters.len);
        }
    }

    assert(required_count == payload.category_count());

    const alphabet = alphabet_buffer[0..alphabet_count];
    const required = required_buffer[0..required_count];

    try password_write(context, alphabet, required, payload.length);
}

fn password_write(
    context: *const Context,
    alphabet: []const u8,
    required: []u8,
    length: u32,
) Text.Error!void {
    assert(alphabet.len > 0);
    assert(required.len <= length);

    const mark = context.mark();
    errdefer context.truncate(mark);

    for (0..length) |_| {
        try context.write_byte(alphabet[context.prng.index(@intCast(alphabet.len))]);
    }

    const written = context.since_mutable(mark);

    context.prng.shuffle(u8, required);

    var chosen: [4]u32 = undefined;
    var chosen_count: u32 = 0;
    var candidate_last: u32 = length - @as(u32, @intCast(required.len));

    for (0..required.len) |_| {
        const candidate: u32 = @intCast(context.prng.int_inclusive(candidate_last));
        const taken = std.mem.findScalar(u32, chosen[0..chosen_count], candidate) != null;

        chosen[chosen_count] = if (taken) candidate_last else candidate;
        chosen_count += 1;
        candidate_last += 1;
    }

    for (chosen[0..chosen_count], required) |position, character| {
        written[position] = character;
    }

    assert(written.len == length);
}

pub fn numerify_write(context: *const Context, pattern: []const u8) Text.Error!void {
    assert(pattern.len <= Text.bytes_max);
    assert(context.text.used <= context.text.buffer.len);

    try write(context, &.{ .pattern = pattern }, .digits);
}

pub fn write(
    context: *const Context,
    source: *const Specification.Bothify,
    comptime placeholders: Placeholders,
) Text.Error!void {
    assert(source.pattern.len <= Text.bytes_max);
    assert(source.letters.len > 0);

    const pattern = source.pattern;
    const letters = source.letters;

    const letter_count: u32 = if (letters_default(letters))
        letters_ascii.len
    else
        codepoint_count(letters);

    const mark = context.mark();
    errdefer context.truncate(mark);

    var cursor: u32 = 0;

    for (0..pattern.len + 1) |_| {
        const found = placeholder_find(pattern, cursor, placeholders);

        if (found > cursor) try context.write(pattern[cursor..found]);

        if (found == pattern.len) break;

        try placeholder_write(context, pattern[found], letters, letter_count);
        cursor = found + 1;
    }
}

fn placeholder_find(pattern: []const u8, start: u32, comptime placeholders: Placeholders) u32 {
    assert(pattern.len <= Text.bytes_max);
    assert(start <= pattern.len);

    const members = comptime placeholder_members(placeholders);

    var result: u32 = @intCast(pattern.len);

    for (pattern[start..], start..) |byte, position| {
        if (members[byte]) {
            result = @intCast(position);
            break;
        }
    }

    assert(result >= start);
    assert(result <= pattern.len);

    return result;
}

fn placeholder_members(comptime placeholders: Placeholders) [256]bool {
    const set = switch (placeholders) {
        .digits => "#%$!@",
        .digits_and_letters => "#%$!@?",
        .letters => "?",
    };

    comptime assert(set.len > 0);
    comptime assert(std.mem.findScalar(u8, set, '?') != null or placeholders == .digits);

    var result: [256]bool = @splat(false);

    for (set) |byte| result[byte] = true;

    return result;
}

fn placeholder_write(
    context: *const Context,
    placeholder: u8,
    letters: []const u8,
    letter_count: u32,
) Text.Error!void {
    assert(std.mem.findScalar(u8, "#%$!@?", placeholder) != null);
    assert(letters.len >= letter_count);
    assert(letter_count > 0);

    switch (placeholder) {
        '#' => try context.write_digit(0),
        '%' => try context.write_digit(1),
        '$' => try context.write_digit(2),
        '!' => if (context.prng.boolean()) try context.write_digit(0),
        '@' => if (context.prng.boolean()) try context.write_digit(1),
        '?' => try context.write(letter_pick(context, letters, letter_count)),
        else => unreachable,
    }
}

fn letter_pick(context: *const Context, letters: []const u8, letter_count: u32) []const u8 {
    assert(letters.len >= letter_count);
    assert(letter_count > 0);

    const chosen = context.prng.index(letter_count);
    if (letters.len == letter_count) return letters[chosen..][0..1];

    var view = std.unicode.Utf8View.initUnchecked(letters);
    var iterator = view.iterator();
    var result: []const u8 = "";

    for (0..letter_count) |position| {
        const codepoint = iterator.nextCodepointSlice() orelse break;

        if (position == chosen) result = codepoint;
    }

    assert(result.len > 0);
    assert(result.len <= 4);

    return result;
}

fn letters_default(letters: []const u8) bool {
    comptime assert(codepoint_count(letters_ascii) == letters_ascii.len);
    assert(letters.len > 0);

    return letters.ptr == letters_ascii.ptr and letters.len == letters_ascii.len;
}

fn codepoint_count(text: []const u8) u32 {
    assert(text.len <= Text.bytes_max);
    assert(std.unicode.utf8ValidateSlice(text));

    var result: u32 = 0;

    for (text) |byte| {
        if (byte & 0xc0 != 0x80) result += 1;
    }

    assert(result <= text.len);

    return result;
}

const testing = std.testing;

const TestHarness = struct {
    buffer: [512]u8,
    prng: PRNG,
    text: Text,

    fn context(harness: *TestHarness, seed: u64) Context {
        assert(harness.buffer.len == 512);
        assert(seed > 0);

        harness.prng = .{ .state = seed };
        harness.text = .init(&harness.buffer);

        const corpus = @import("locale.zig").Locale.en_us.corpus();
        return .{ .corpus = corpus, .prng = &harness.prng, .text = &harness.text };
    }
};

const PRNG = @import("prng.zig").PRNG;

test "numerify replaces each placeholder with a digit from its range" {
    var harness: TestHarness = undefined;

    const context = harness.context(3);

    for (0..512) |_| {
        harness.text.reset();
        try numerify(&context, .{ .pattern = "EMP-#%$ ?" });

        const written = harness.text.since(0);

        try testing.expectEqual(@as(usize, 9), written.len);
        try testing.expectEqualStrings("EMP-", written[0..4]);
        try testing.expect(std.ascii.isDigit(written[4]));
        try testing.expect(written[5] >= '1');
        try testing.expect(written[6] >= '2');
        try testing.expectEqualStrings(" ?", written[7..9]);
    }
}

test "the optional placeholders sometimes write a digit and sometimes nothing" {
    var harness: TestHarness = undefined;

    const context = harness.context(5);

    var lengths: [3]u32 = .{ 0, 0, 0 };

    for (0..512) |_| {
        harness.text.reset();
        try numerify(&context, .{ .pattern = "!@" });

        const written = harness.text.since(0);

        lengths[written.len] += 1;

        if (written.len == 2) try testing.expect(written[1] != '0');
    }

    try testing.expect(lengths[0] > 0);
    try testing.expect(lengths[1] > 0);
    try testing.expect(lengths[2] > 0);
}

test "lexify draws whole code points from a multi-byte alphabet" {
    var harness: TestHarness = undefined;

    const context = harness.context(7);

    for (0..256) |_| {
        harness.text.reset();
        try lexify(&context, .{ .pattern = "??-#", .letters = "\u{e9}a\u{1f600}" });

        const written = harness.text.since(0);

        try testing.expect(std.unicode.utf8ValidateSlice(written));
        try testing.expect(std.mem.endsWith(u8, written, "-#"));
    }
}

test "bothify and hexify fill their own placeholders only" {
    var harness: TestHarness = undefined;

    const context = harness.context(9);

    try bothify(&context, .{ .pattern = "??##", .letters = "XY" });

    const both = harness.text.since(0);

    try testing.expect(std.mem.findScalar(u8, "XY", both[0]) != null);
    try testing.expect(std.mem.findScalar(u8, "XY", both[1]) != null);
    try testing.expect(std.ascii.isDigit(both[2]));
    try testing.expect(std.ascii.isDigit(both[3]));

    harness.text.reset();
    try hexify(&context, .{ .pattern = "^^:^^ #?", .upper = true });

    const hex = harness.text.since(0);

    try testing.expectEqual(@as(usize, 8), hex.len);
    try testing.expect(std.ascii.isHex(hex[0]));
    try testing.expect(!std.ascii.isLower(hex[0]));
    try testing.expectEqualStrings(" #?", hex[5..8]);
}

test "element returns one of its choices, empty ones included" {
    var harness: TestHarness = undefined;

    const context = harness.context(11);

    var seen: [4]bool = .{ false, false, false, false };
    const choices = [_][]const u8{ "active", "", "pending", "closed" };

    for (0..512) |_| {
        harness.text.reset();
        try element(&context, .{ .choices = "active||pending|closed" });

        const written = harness.text.since(0);

        for (choices, 0..) |choice, position| {
            if (std.mem.eql(u8, choice, written)) seen[position] = true;
        }
    }

    try testing.expectEqual([4]bool{ true, true, true, true }, seen);
}

test "a password holds one character of each enabled category" {
    var harness: TestHarness = undefined;

    const context = harness.context(13);

    for (0..512) |round| {
        const length: u32 = @intCast(4 + round % 12);

        harness.text.reset();
        try password(&context, .{ .length = length });

        const written = harness.text.since(0);

        try testing.expectEqual(@as(usize, length), written.len);
        try testing.expect(std.mem.findAny(u8, written, characters_special) != null);
        try testing.expect(std.mem.findAny(u8, written, characters_digit) != null);
        try testing.expect(std.mem.findAny(u8, written, letters_upper) != null);
        try testing.expect(std.mem.findAny(u8, written, letters_lower) != null);
    }

    harness.text.reset();

    try password(&context, .{
        .length = 6,
        .special = false,
        .digits = true,
        .upper = false,
        .lower = false,
    });

    for (harness.text.since(0)) |byte| {
        try testing.expect(std.ascii.isDigit(byte));
    }
}

test "string writes exactly its length in ASCII letters" {
    var harness: TestHarness = undefined;

    const context = harness.context(15);

    try string(&context, .{ .length = 40 });

    const written = harness.text.since(0);

    try testing.expectEqual(@as(usize, 40), written.len);

    for (written) |byte| {
        try testing.expect(std.ascii.isAlphabetic(byte));
    }
}

test "placeholder_find agrees with findAnyPos from every start" {
    var prng = PRNG{ .state = 17 };
    var pattern: [24]u8 = undefined;

    const alphabet = "#%$!@?-ab ";

    for (0..2048) |_| {
        for (&pattern) |*byte| byte.* = alphabet[prng.index(alphabet.len)];

        for (0..pattern.len + 1) |start| {
            const cursor: u32 = @intCast(start);
            const digits = std.mem.findAnyPos(u8, &pattern, start, "#%$!@") orelse pattern.len;
            const both = std.mem.findAnyPos(u8, &pattern, start, "#%$!@?") orelse pattern.len;
            const letters = std.mem.findAnyPos(u8, &pattern, start, "?") orelse pattern.len;

            try testing.expectEqual(digits, placeholder_find(&pattern, cursor, .digits));
            try testing.expectEqual(both, placeholder_find(&pattern, cursor, .digits_and_letters));
            try testing.expectEqual(letters, placeholder_find(&pattern, cursor, .letters));
        }
    }
}

test "only the default alphabet itself takes the counted fast path" {
    const copy: [letters_ascii.len]u8 = letters_ascii.*;

    try testing.expect(letters_default(letters_ascii));
    try testing.expect(!letters_default(letters_ascii[0..26]));
    try testing.expect(!letters_default(&copy));
    try testing.expectEqual(codepoint_count(&copy), letters_ascii.len);
}

test "a pattern that does not fit leaves the text as it was" {
    var buffer: [6]u8 = undefined;
    var text: Text = .init(&buffer);
    var prng = PRNG{ .state = 1 };

    const corpus = @import("locale.zig").Locale.en_us.corpus();
    const context = Context{ .corpus = corpus, .prng = &prng, .text = &text };

    try text.write("ab");

    const refused = numerify(&context, .{ .pattern = "#####" });

    try testing.expectError(error.TextExhausted, refused);
    try testing.expectEqualStrings("ab", text.since(0));
}
