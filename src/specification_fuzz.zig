const std = @import("std");

const date_module = @import("date.zig");
const prng_module = @import("prng.zig");
const specification_module = @import("specification.zig");

const assert = std.debug.assert;

const Date = date_module.Date;
const PRNG = prng_module.PRNG;
const Position = specification_module.Position;
const Specification = specification_module.Specification;

pub const State = struct {
    formatted: [specification_module.bytes_max]u8,
    mutated: [specification_module.bytes_max]u8,
    reformatted: [specification_module.bytes_max]u8,
    strings: [string_count_max][string_bytes_max]u8,
    witness: Witness,
};

pub const Witness = struct {
    accepted: u32,
    refused: u32,
};

const mutation_alphabet = "(),= \"'_-.{}#?abcz019\t";
const mutation_count_max: u32 = 6;
const string_alphabet = "abcXYZ019 -_.#%$!@?^|/";
const string_bytes_max: u32 = 48;
const string_count_max: u32 = 4;
const template_piece_count_max: u32 = 6;

const template_tokens = [_][]const u8{
    "{{given_name}}",
    "{{family_name}}",
    "{{city}}",
    "{{integer(1, 9)}}",
    "{{numerify(\"##\")}}",
    "{{words(2)}}",
    "{{am_pm}}",
};

comptime {
    assert(string_bytes_max * 2 < specification_module.bytes_max);
    assert(template_piece_count_max * 32 < specification_module.bytes_max);
}

pub fn witness_reset(state: *State) void {
    assert(state.formatted.len == specification_module.bytes_max);
    assert(state.strings.len == string_count_max);

    state.witness = .{ .accepted = 0, .refused = 0 };
}

pub fn event(state: *State, prng: *PRNG) !void {
    assert(state.formatted.len == specification_module.bytes_max);
    assert(prng.state +% 1 != prng.state);

    const tag = tag_random(prng);
    const specification = specification_random(prng, &state.strings, tag);

    assert(specification.check() == null);

    var writer: std.Io.Writer = .fixed(&state.formatted);

    try writer.print("{f}", .{specification});

    const formatted = writer.buffered();
    const parsed = try Specification.parse(formatted, .{ .diagnostic = null });

    try round_trip_check(state, &parsed, formatted);
    try mutation_check(state, prng, formatted);
}

pub fn summary_check(state: *const State, events_max: u32) !void {
    assert(events_max > 0);
    assert(state.witness.accepted + state.witness.refused <= events_max);

    if (state.witness.accepted == 0) return error.WitnessAcceptedMissing;
    if (state.witness.refused == 0) return error.WitnessRefusedMissing;
}

pub fn tag_random(prng: *PRNG) Specification.Tag {
    assert(specification_module.tag_count > 0);
    assert(prng.state +% 1 != prng.state);

    const index = prng.index(specification_module.tag_count);
    const result = std.enums.values(Specification.Tag)[index];

    assert(@backingInt(result) < specification_module.tag_count);

    return result;
}

pub fn specification_random(
    prng: *PRNG,
    strings: *[string_count_max][string_bytes_max]u8,
    tag: Specification.Tag,
) Specification {
    assert(@backingInt(tag) < specification_module.tag_count);
    assert(strings.len == string_count_max);

    switch (tag) {
        inline else => |known| {
            const Payload = @FieldType(Specification, @tagName(known));
            const payload = payload_random(Payload, prng, strings, known);
            const result = @unionInit(Specification, @tagName(known), payload);

            assert(result.check() == null);

            return result;
        },
    }
}

fn payload_random(
    comptime Payload: type,
    prng: *PRNG,
    strings: *[string_count_max][string_bytes_max]u8,
    comptime tag: Specification.Tag,
) Payload {
    comptime assert(@backingInt(tag) < specification_module.tag_count);
    assert(strings.len == string_count_max);

    return switch (Payload) {
        void => {},
        Date.Range => range_random(prng),
        Specification.Boolean => .{ .chance_percent = @intCast(prng.int_inclusive(100)) },
        Specification.Bothify => .{
            .pattern = string_random(prng, &strings[0], string_alphabet),
            .letters = letters_random(prng, &strings[1]),
        },
        Specification.Count => .{ .count = count_random(prng, 24) },
        Specification.Decimal => decimal_random(prng),
        Specification.Element => element_random(prng, &strings[0]),
        Specification.FilePath => .{ .depth = @intCast(prng.int_inclusive(4)) },
        Specification.Hexify => .{
            .pattern = string_random(prng, &strings[0], string_alphabet),
            .upper = prng.boolean(),
        },
        Specification.Integer => integer_random(prng),
        Specification.Length => .{ .length = count_random(prng, 64) },
        Specification.Lexify => .{
            .pattern = string_random(prng, &strings[0], string_alphabet),
            .letters = letters_random(prng, &strings[1]),
        },
        Specification.Numerify => .{ .pattern = string_random(prng, &strings[0], string_alphabet) },
        Specification.Paragraph => .{
            .sentence_count = count_random(prng, 8),
            .variable = prng.boolean(),
        },
        Specification.Password => password_random(prng),
        Specification.Sentence => .{
            .word_count = count_random(prng, 16),
            .variable = prng.boolean(),
        },
        Specification.Template => .{ .text = template_random(prng, &strings[2]) },
        Specification.Text => .{ .character_count_max = text_limit_random(prng) },
        else => @compileError("no random payload for " ++ @typeName(Payload)),
    };
}

fn count_random(prng: *PRNG, max: u32) u32 {
    assert(max > 0);
    assert(max <= specification_module.count_max);

    const result: u32 = @intCast(prng.int_inclusive(max));

    assert(result <= max);

    return result;
}

fn text_limit_random(prng: *PRNG) u32 {
    assert(specification_module.character_count_min == 5);
    assert(prng.state +% 1 != prng.state);

    const limits = [_]u32{ 5, 24, 25, 99, 100, 300, 2000 };

    const result = if (prng.boolean())
        limits[prng.index(limits.len)]
    else
        5 + @as(u32, @intCast(prng.int_inclusive(500)));

    assert(result >= specification_module.character_count_min);

    return result;
}

fn string_random(prng: *PRNG, buffer: *[string_bytes_max]u8, alphabet: []const u8) []const u8 {
    assert(alphabet.len > 0);
    assert(std.mem.findAny(u8, alphabet, "\"'") == null);

    const length: u32 = @intCast(prng.int_inclusive(string_bytes_max - 8));

    for (buffer[0..length]) |*byte| byte.* = alphabet[prng.index(@intCast(alphabet.len))];

    var result_length = length;

    if (prng.chance_percent(20)) {
        const quote: u8 = if (prng.boolean()) '"' else '\'';

        buffer[result_length] = quote;
        result_length += 1;
    }

    if (prng.chance_percent(20)) {
        @memcpy(buffer[result_length..][0..2], "\u{e9}");
        result_length += 2;
    }

    assert(result_length <= string_bytes_max);

    return buffer[0..result_length];
}

fn letters_random(prng: *PRNG, buffer: *[string_bytes_max]u8) []const u8 {
    assert(buffer.len == string_bytes_max);
    assert(prng.state +% 1 != prng.state);

    const choices = [_][]const u8{ "AB", "xyz", "\u{e9}\u{1f600}a", "ABCEGHJKLMNPRSTVXY", "Q" };
    const chosen = choices[prng.index(choices.len)];

    @memcpy(buffer[0..chosen.len], chosen);

    return buffer[0..chosen.len];
}

fn element_random(prng: *PRNG, buffer: *[string_bytes_max]u8) Specification.Element {
    assert(buffer.len == string_bytes_max);
    assert(prng.state +% 1 != prng.state);

    const separators = [_][]const u8{ "|", ",", ";", "/" };
    const separator = separators[prng.index(separators.len)];
    const choices = string_random(prng, buffer, "abc |,;/xyz");

    return .{ .choices = choices, .separator = separator };
}

fn integer_random(prng: *PRNG) Specification.Integer {
    assert(prng.state +% 1 != prng.state);
    assert(@sizeOf(Specification.Integer) == 16);

    const first: i64 = @bitCast(prng.next() >> @intCast(prng.int_inclusive(63)));
    const second: i64 = if (prng.boolean()) first else @bitCast(prng.next());

    if (prng.boolean()) return .{ .min = std.math.minInt(i64), .max = std.math.maxInt(i64) };
    return .{ .min = @min(first, second), .max = @max(first, second) };
}

fn decimal_random(prng: *PRNG) Specification.Decimal {
    assert(prng.state +% 1 != prng.state);
    assert(specification_module.scale_max == 9);

    const scale: u8 = @intCast(prng.int_inclusive(specification_module.scale_max));
    const magnitude: f64 = @floatFromInt(std.math.pow(u64, 10, 15 - @as(u64, scale)));
    const first = (prng.float() * 2.0 - 1.0) * magnitude;
    const second = if (prng.boolean()) first + 1.0 else (prng.float() * 2.0 - 1.0) * magnitude;
    const min = @min(first, second);

    const result = Specification.Decimal{
        .min = min,
        .max = @max(first, second) + 1.0,
        .scale = scale,
    };

    assert(result.check() == null);

    return result;
}

fn password_random(prng: *PRNG) Specification.Password {
    assert(prng.state +% 1 != prng.state);
    assert(specification_module.length_max >= 32);

    var result = Specification.Password{
        .length = 0,
        .special = prng.boolean(),
        .digits = prng.boolean(),
        .upper = prng.boolean(),
        .lower = true,
    };

    result.length = result.category_count() + count_random(prng, 28);

    assert(result.check() == null);

    return result;
}

fn range_random(prng: *PRNG) Date.Range {
    assert(prng.state +% 1 != prng.state);
    assert(date_module.days_first < date_module.days_last);

    const span: u64 = @intCast(date_module.days_last - date_module.days_first);
    const first = date_module.days_first + @as(i64, @intCast(prng.int_inclusive(span)));

    const second = if (prng.boolean())
        first
    else
        date_module.days_first + @as(i64, @intCast(prng.int_inclusive(span)));

    return .{
        .min = Date.from_days(@min(first, second)),
        .max = Date.from_days(@max(first, second)),
    };
}

fn template_random(prng: *PRNG, buffer: *[string_bytes_max]u8) []const u8 {
    assert(buffer.len == string_bytes_max);
    assert(template_tokens.len > 0);

    var length: u32 = 0;

    for (0..template_piece_count_max) |_| {
        const piece = if (prng.boolean()) template_tokens[prng.index(template_tokens.len)] else "-";
        if (length + piece.len > string_bytes_max) break;

        @memcpy(buffer[length..][0..piece.len], piece);
        length += @intCast(piece.len);
    }

    return buffer[0..length];
}

fn round_trip_check(state: *State, parsed: *const Specification, formatted: []const u8) !void {
    assert(parsed.check() == null);
    assert(formatted.len <= specification_module.bytes_max);

    var writer: std.Io.Writer = .fixed(&state.reformatted);

    try writer.print("{f}", .{parsed.*});
    try std.testing.expectEqualStrings(formatted, writer.buffered());
}

fn mutation_check(state: *State, prng: *PRNG, formatted: []const u8) !void {
    assert(formatted.len > 0);
    assert(formatted.len + mutation_count_max <= state.mutated.len);

    var length: u32 = @intCast(formatted.len);

    @memcpy(state.mutated[0..length], formatted);

    for (0..1 + prng.int_inclusive(mutation_count_max - 1)) |_| {
        length = mutate(prng, &state.mutated, length);
    }

    const mutated = state.mutated[0..length];
    if (!std.unicode.utf8ValidateSlice(mutated)) return;

    var diagnostic: Position = .{ .column = 0, .line = 0 };

    const parsed = Specification.parse(mutated, .{ .diagnostic = &diagnostic }) catch {
        try std.testing.expect(diagnostic.line >= 1);
        try std.testing.expect(diagnostic.column >= 1);
        try std.testing.expect(diagnostic.column <= mutated.len + 1);

        state.witness.refused += 1;

        return;
    };

    state.witness.accepted += 1;

    try std.testing.expect(parsed.check() == null);
}

fn mutate(prng: *PRNG, buffer: *[specification_module.bytes_max]u8, length: u32) u32 {
    assert(length <= buffer.len);
    assert(mutation_alphabet.len > 0);

    const byte = mutation_alphabet[prng.index(mutation_alphabet.len)];

    if (length == 0) {
        buffer[0] = byte;

        return 1;
    }

    const position = prng.index(length);

    switch (prng.int_inclusive(2)) {
        0 => {
            buffer[position] = byte;

            return length;
        },
        1 => {
            const tail = buffer[position + 1 .. length];
            const shorter = length - 1;

            std.mem.copyForwards(u8, buffer[position..shorter], tail);

            assert(shorter < length);

            return shorter;
        },
        else => {
            if (length == buffer.len) return length;

            const longer = length + 1;

            std.mem.copyBackwards(u8, buffer[position + 1 .. longer], buffer[position..length]);
            buffer[position] = byte;

            assert(longer <= buffer.len);

            return longer;
        },
    }
}

test "the specification fuzzer runs a short campaign" {
    const state = try std.testing.allocator.create(State);
    defer std.testing.allocator.destroy(state);

    var prng = PRNG{ .state = 0x5eed };

    witness_reset(state);

    for (0..2000) |_| try event(state, &prng);

    try summary_check(state, 2000);
}
