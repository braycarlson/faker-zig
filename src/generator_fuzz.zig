const std = @import("std");

const address_module = @import("address.zig");
const calendar_module = @import("calendar.zig");
const color_module = @import("color.zig");
const company_module = @import("company.zig");
const corpus_module = @import("corpus.zig");
const date_module = @import("date.zig");
const file_module = @import("file.zig");
const generator_module = @import("generator.zig");
const identifier_module = @import("identifier.zig");
const internet_module = @import("internet.zig");
const locale_module = @import("locale.zig");
const lorem_module = @import("lorem.zig");
const number_module = @import("number.zig");
const pattern_module = @import("pattern.zig");
const payment_module = @import("payment.zig");
const person_module = @import("person.zig");
const phone_module = @import("phone.zig");
const prng_module = @import("prng.zig");
const specification_fuzz = @import("specification_fuzz.zig");
const specification_module = @import("specification.zig");

const assert = std.debug.assert;
const expect = std.testing.expect;

const Corpus = corpus_module.Corpus;
const Date = date_module.Date;
const GeneratorType = generator_module.GeneratorType;
const Locale = locale_module.Locale;
const PRNG = prng_module.PRNG;
const Specification = specification_module.Specification;
const Table = corpus_module.Table;

const Fuzzed = GeneratorType(.{
    .seen_count_max = seen_count_max,
    .text_bytes_max = text_bytes_max,
});

const Tight = GeneratorType(.{ .seen_count_max = 2, .text_bytes_max = 48 });
const pattern_bytes_max: u32 = 64;
const seen_count_max: u32 = 64;
const value_bytes_max: u32 = 512;
const tag_count = specification_module.tag_count;
const text_bytes_max: u32 = 64 * 1024;

pub const State = struct {
    first: Fuzzed,
    matches: Matches,
    second: Fuzzed,
    strings: [4][48]u8,
    tight: Tight,
    weights: [tag_count]u32,
    witness: Witness,
};

const Matches = [pattern_bytes_max + 1]std.StaticBitSet(value_bytes_max + 1);

pub const Witness = struct {
    exhausted: u32,
    generated: [tag_count]u32,
    unique_exhausted: u32,
};

pub fn campaign_start(state: *State, prng: *PRNG) void {
    assert(state.weights.len == tag_count);
    assert(prng.state +% 1 != prng.state);

    state.witness = .{ .exhausted = 0, .generated = @splat(0), .unique_exhausted = 0 };

    for (&state.weights) |*weight| {
        const disabled = prng.chance_percent(10);

        weight.* = if (disabled) 0 else 1 + @as(u32, @intCast(prng.int_inclusive(99)));
    }

    state.weights[prng.index(tag_count)] = 100;
}

pub fn event(state: *State, prng: *PRNG) !void {
    assert(state.weights.len == tag_count);
    assert(prng.state +% 1 != prng.state);

    const locale = std.enums.values(Locale)[prng.index(std.enums.values(Locale).len)];
    const seed = prng.next();
    const tag = tag_pick(state, prng);
    const specification = specification_fuzz.specification_random(prng, &state.strings, tag);

    state.first.init(.{ .locale = locale, .seed = seed });
    state.second.init(.{ .locale = locale, .seed = seed });

    const value = try state.first.generate(specification);
    const again = try state.second.generate(specification);

    try std.testing.expectEqualStrings(value, again);
    try value_check(state, locale.corpus(), &specification, value);

    state.witness.generated[@backingInt(tag)] += 1;

    if (prng.chance_percent(10)) try tight_check(state, &specification, seed);
    if (prng.chance_percent(5)) try unique_check(state, &specification, seed);
}

pub fn summary_check(state: *const State, events_max: u32) !void {
    assert(events_max > 0);
    assert(state.witness.generated.len == tag_count);

    if (events_max < 100 * tag_count) return;

    for (state.witness.generated, state.weights) |count, weight| {
        if (weight > 0) {
            if (count == 0) return error.WitnessGeneratorMissing;
        }
    }

    if (state.witness.exhausted == 0) return error.WitnessExhaustedMissing;
}

fn tag_pick(state: *const State, prng: *PRNG) Specification.Tag {
    assert(state.weights.len == tag_count);
    assert(prng.state +% 1 != prng.state);

    var total: u64 = 0;

    for (state.weights) |weight| total += weight;

    assert(total > 0);

    var target = prng.int_below(total);

    for (state.weights, 0..) |weight, index| {
        if (target < weight) return std.enums.values(Specification.Tag)[index];

        target -= weight;
    }

    unreachable;
}

fn tight_check(state: *State, specification: *const Specification, seed: u64) !void {
    assert(std.math.log2_int(u64, seed | 1) < 64);
    assert(specification.check() == null);
    assert(state.tight.storage.text.len == 48);

    state.tight.init(.{ .locale = .en_us, .seed = seed });

    _ = try state.tight.generate(.{ .numerify = .{ .pattern = "##" } });

    const used = state.tight.base.text.used;
    const stream = state.tight.base.prng.state;

    _ = state.tight.generate(specification.*) catch |err| {
        switch (err) {
            error.TextExhausted => {
                try expect(state.tight.base.text.used == used);
                try expect(state.tight.base.prng.state == stream);

                state.witness.exhausted += 1;
            },
            error.SeenExhausted => return error.SeenUnexpected,
        }
    };
}

fn unique_check(state: *State, specification: *const Specification, seed: u64) !void {
    assert(std.math.log2_int(u64, seed | 1) < 64);
    assert(specification.check() == null);
    assert(state.first.storage.seen.len == 2 * seen_count_max);

    state.first.init(.{ .locale = .en_ca, .seed = seed });

    var fingerprints: [seen_count_max]u64 = undefined;
    var count: u32 = 0;

    for (0..seen_count_max) |_| {
        state.first.reset();

        const value = state.first.unique(specification.*) catch |err| switch (err) {
            error.UniqueExhausted => {
                state.witness.unique_exhausted += 1;

                break;
            },
            error.SeenExhausted => break,
            error.TextExhausted => return error.TextUnexpected,
        };

        const fingerprint = std.hash.Wyhash.hash(0, value);

        try expect(std.mem.findScalar(u64, fingerprints[0..count], fingerprint) == null);

        fingerprints[count] = fingerprint;
        count += 1;
    }

    try expect(count > 0);
}

fn value_check(
    state: *State,
    corpus: *const Corpus,
    specification: *const Specification,
    value: []const u8,
) !void {
    assert(specification.check() == null);
    assert(std.unicode.utf8ValidateSlice(value));

    if (table_of(corpus, std.meta.activeTag(specification.*))) |table| {
        return expect(table_holds(table, value));
    }

    switch (specification.*) {
        .template => {},
        inline else => |payload, tag| {
            const module = comptime generator_module.module_of(@tagName(tag));
            const Payload = @TypeOf(payload);

            if (module == address_module) return address_check(corpus, tag, value);

            if (module == calendar_module) {
                return calendar_check(corpus, Payload, payload, tag, value);
            }

            if (module == internet_module) return internet_check(corpus, tag, value);
            if (module == identifier_module) return identifier_check(corpus, tag, value);
            if (module == lorem_module) return lorem_check(Payload, payload, tag, value);
            if (module == number_module) return number_check(Payload, payload, tag, value);
            if (module == pattern_module) return pattern_check(state, Payload, payload, tag, value);
            return other_check(corpus, tag, value);
        },
    }
}

fn table_of(corpus: *const Corpus, tag: Specification.Tag) ?*const Table {
    assert(@backingInt(tag) < tag_count);
    assert(corpus.given_names.items.len > 0);

    return switch (tag) {
        .century => &corpus.centuries,
        .city_prefix => &corpus.city_prefixes,
        .city_suffix => &corpus.city_suffixes,
        .color_name => &corpus.color_names,
        .color_name_safe => &corpus.color_names_safe,
        .company_suffix => &corpus.company_suffixes,
        .country => &corpus.countries,
        .country_calling_code => &corpus.country_calling_codes,
        .family_name => &corpus.family_names,
        .given_name => &corpus.given_names,
        .given_name_female => &corpus.given_names_female,
        .given_name_male => &corpus.given_names_male,
        .given_name_nonbinary => &corpus.given_names_nonbinary,
        .http_method => &corpus.http_methods,
        .job => &corpus.jobs,
        .language_name => &corpus.language_names,
        .name_prefix => &corpus.name_prefixes,
        .name_prefix_female => &corpus.name_prefixes_female,
        .name_prefix_male => &corpus.name_prefixes_male,
        .name_prefix_nonbinary => &corpus.name_prefixes_nonbinary,
        .name_suffix => &corpus.name_suffixes,
        .name_suffix_female => &corpus.name_suffixes_female,
        .name_suffix_male => &corpus.name_suffixes_male,
        .name_suffix_nonbinary => &corpus.name_suffixes_nonbinary,
        .province, .state => &corpus.regions,
        .province_code, .state_code => &corpus.region_codes,
        .street_suffix => &corpus.street_suffixes,
        .top_level_domain => &corpus.top_level_domains,
        .word => &corpus.words,
        else => null,
    };
}

fn table_holds(table: *const Table, value: []const u8) bool {
    assert(table.items.len > 0);
    assert(value.len <= text_bytes_max);

    for (table.items) |item| {
        if (std.mem.eql(u8, item, value)) return true;
    }

    return false;
}

fn address_check(corpus: *const Corpus, comptime tag: Specification.Tag, value: []const u8) !void {
    comptime assert(@backingInt(tag) < tag_count);
    assert(value.len > 0);

    switch (tag) {
        .postcode => try postcode_check(corpus, value),
        .building_number => {
            try expect(value.len >= 3);
            try expect(value.len <= 5);
            try expect(digits_only(value));
        },
        .country_code => try expect(country_code_holds(corpus, value, 2)),
        .country_code_alpha3 => try expect(country_code_holds(corpus, value, 3)),
        .address => try expect(std.mem.countScalar(u8, value, '\n') == 1),
        .address_secondary, .city, .street_address, .street_name => {
            try expect(std.mem.findScalar(u8, value, '\n') == null);
            try expect(std.mem.findAny(u8, value, "#?{}") == null);
        },
        else => unreachable,
    }
}

fn postcode_check(corpus: *const Corpus, value: []const u8) !void {
    assert(value.len > 0);
    assert(@typeInfo(Corpus.Postcode).@"union".field_names.len == 2);

    switch (corpus.postcode) {
        .padded => |padded| {
            try expect(value.len == padded.digit_count);

            const number = try std.fmt.parseInt(u32, value, 10);

            try expect(number >= padded.min);
            try expect(number <= padded.max);
        },
        .lettered => |lettered| {
            var letters: u32 = 0;

            for (value) |byte| {
                if (std.mem.findScalar(u8, lettered.letters, byte) != null) letters += 1;
            }

            try expect(letters == 3);
        },
    }
}

fn country_code_holds(corpus: *const Corpus, value: []const u8, length: u32) bool {
    assert(value.len <= text_bytes_max);
    assert(length >= 2);
    assert(length <= 3);

    if (value.len != length) return false;

    for (corpus.country_records.items) |record| {
        const code = if (length == 2) record.code_alpha2 else record.code_alpha3;
        if (std.mem.eql(u8, code, value)) return true;
    }

    return false;
}

fn calendar_check(
    corpus: *const Corpus,
    comptime Payload: type,
    payload: Payload,
    comptime tag: Specification.Tag,
    value: []const u8,
) !void {
    comptime assert(@backingInt(tag) < tag_count);
    assert(value.len > 0);
    if (Payload == Date.Range) assert(payload.valid());

    switch (tag) {
        .date => {
            const day = Date.parse(value) orelse return error.DateInvalid;

            try expect(range_holds(payload, day));
        },
        .date_time, .iso8601 => {
            try expect(value.len == 19);
            try expect(value[10] == if (tag == .date_time) ' ' else 'T');
            const day = Date.parse(value[0..10]) orelse return error.DateInvalid;

            try expect(range_holds(payload, day));
            try clock_check(value[11..19]);
        },
        .unix_time => {
            const seconds = try std.fmt.parseInt(i64, value, 10);
            const day = Date.from_days(@divFloor(seconds, calendar_module.seconds_per_day));

            try expect(range_holds(payload, day));
        },
        .time => try clock_check(value),
        .am_pm => try expect(strings_hold(&.{ "AM", "PM" }, value)),
        .month, .day_of_month => try two_digits_check(value, if (tag == .month) 12 else 31),
        .month_name => try expect(strings_hold(&corpus.month_names, value)),
        .day_of_week => try expect(strings_hold(&corpus.day_names, value)),
        .timezone => try expect(timezone_holds(corpus, value)),
        else => unreachable,
    }
}

fn range_holds(range: Date.Range, day: Date) bool {
    assert(range.valid());
    assert(day.valid());

    if (day.days() < range.min.days()) return false;
    return day.days() <= range.max.days();
}

fn clock_check(value: []const u8) !void {
    assert(value.len <= text_bytes_max);
    assert(text_bytes_max > 0);

    try expect(value.len == 8);
    try expect(try std.fmt.parseInt(u32, value[0..2], 10) < 24);
    try expect(try std.fmt.parseInt(u32, value[3..5], 10) < 60);
    try expect(try std.fmt.parseInt(u32, value[6..8], 10) < 60);
}

fn two_digits_check(value: []const u8, max: u32) !void {
    assert(max > 0);
    assert(max <= 99);

    try expect(value.len == 2);

    const number = try std.fmt.parseInt(u32, value, 10);

    try expect(number >= 1);
    try expect(number <= max);
}

fn strings_hold(strings: []const []const u8, value: []const u8) bool {
    assert(strings.len > 0);
    assert(value.len <= text_bytes_max);

    for (strings) |item| {
        if (std.mem.eql(u8, item, value)) return true;
    }

    return false;
}

fn timezone_holds(corpus: *const Corpus, value: []const u8) bool {
    assert(corpus.country_records.items.len > 0);
    assert(value.len > 0);

    for (corpus.country_records.items) |record| {
        if (table_holds(&record.timezones, value)) return true;
    }

    return false;
}

fn internet_check(corpus: *const Corpus, comptime tag: Specification.Tag, value: []const u8) !void {
    comptime assert(@backingInt(tag) < tag_count);
    assert(value.len > 0);

    switch (tag) {
        .email, .email_free, .email_company => try email_check(corpus, value),
        .user_name, .domain_word, .slug => try expect(slug_only(value)),
        .domain_name, .hostname => try expect(std.mem.findScalar(u8, value, '.') != null),
        .url, .uri => try expect(std.mem.startsWith(u8, value, "http")),
        .ipv4, .ipv4_private, .ipv4_public => _ = try std.Io.net.Ip4Address.parse(value, 0),
        .ipv6 => _ = try std.Io.net.Ip6Address.parse(value, 0),
        .mac_address => try expect(value.len == 17),
        .port_number => _ = try std.fmt.parseInt(u16, value, 10),
        .http_status_code => {
            const code = try std.fmt.parseInt(u32, value, 10);

            try expect(code >= 100);
            try expect(code <= 599);
        },
        else => unreachable,
    }
}

fn email_check(corpus: *const Corpus, value: []const u8) !void {
    assert(value.len > 0);
    assert(corpus.domain_names_safe.items.len > 0);

    const at = std.mem.findScalar(u8, value, '@') orelse return error.AtMissing;

    try expect(at > 0);
    try expect(slug_only(value[0..at]));
    try expect(std.mem.findScalar(u8, value[at + 1 ..], '.') != null);
}

fn slug_only(value: []const u8) bool {
    assert(value.len <= text_bytes_max);
    assert(text_bytes_max > 0);

    if (value.len == 0) return false;

    for (value) |byte| {
        if (std.ascii.isUpper(byte)) return false;
        if (std.mem.findScalar(u8, " .@'\t\n", byte) != null) return false;
    }

    return true;
}

fn digits_only(value: []const u8) bool {
    assert(value.len <= text_bytes_max);
    assert(text_bytes_max > 0);

    for (value) |byte| {
        if (!std.ascii.isDigit(byte)) return false;
    }

    return value.len > 0;
}

fn identifier_check(
    corpus: *const Corpus,
    comptime tag: Specification.Tag,
    value: []const u8,
) !void {
    comptime assert(@backingInt(tag) < tag_count);
    assert(corpus.given_names.items.len > 0);
    assert(value.len > 0);

    switch (tag) {
        .uuid4 => {
            try expect(value.len == 36);
            try expect(value[14] == '4');
        },
        .md5 => try expect(value.len == 32),
        .sha1 => try expect(value.len == 40),
        .sha256 => try expect(value.len == 64),
        .ean8 => try expect(ean_valid(value, 8)),
        .ean13 => try expect(ean_valid(value, 13)),
        .vin => try expect(value.len == 17),
        .isbn10, .isbn13 => try expect(std.mem.countScalar(u8, value, '-') >= 3),
        .ssn => try expect(value.len == 11),
        .license_plate => try expect(std.mem.findAny(u8, value, "?#") == null),
        else => unreachable,
    }
}

fn ean_valid(value: []const u8, length: u32) bool {
    assert(value.len <= text_bytes_max);
    assert(length >= 8);
    assert(length <= 13);

    if (value.len != length) return false;
    if (!digits_only(value)) return false;

    var total: u32 = 0;

    for (value, 0..) |digit, position| {
        const heavy = (position % 2 == 0) == (length == 8);

        total += (if (heavy) @as(u32, 3) else 1) * (digit - '0');
    }

    return @rem(total, 10) == 0;
}

fn lorem_check(
    comptime Payload: type,
    payload: Payload,
    comptime tag: Specification.Tag,
    value: []const u8,
) !void {
    comptime assert(@backingInt(tag) < tag_count);
    assert(value.len <= text_bytes_max);
    if (Payload != void) assert(payload.check() == null);

    switch (tag) {
        .words => try expect(word_count(value) == payload.count),
        .sentences => try expect(std.mem.countScalar(u8, value, '.') == payload.count),
        .paragraphs => {
            const breaks = std.mem.countScalar(u8, value, '\n');

            try expect(breaks == if (payload.count == 0) 0 else payload.count - 1);
        },
        .sentence => {
            if (payload.word_count == 0) return expect(value.len == 0);

            if (!payload.variable) try expect(word_count(value) == payload.word_count);

            try expect(std.mem.endsWith(u8, value, "."));
        },
        .paragraph => if (payload.sentence_count == 0) try expect(value.len == 0),
        .text => try expect(value.len <= payload.character_count_max),
        else => unreachable,
    }
}

fn word_count(value: []const u8) u32 {
    assert(value.len <= text_bytes_max);
    assert(text_bytes_max > 0);

    var result: u32 = 0;
    var words = std.mem.tokenizeAny(u8, value, " \n");

    for (0..value.len) |_| {
        _ = words.next() orelse break;

        result += 1;
    }

    assert(result <= value.len);

    return result;
}

fn number_check(
    comptime Payload: type,
    payload: Payload,
    comptime tag: Specification.Tag,
    value: []const u8,
) !void {
    comptime assert(@backingInt(tag) < tag_count);
    assert(value.len > 0);
    if (Payload != void) assert(payload.check() == null);

    switch (tag) {
        .integer => {
            const number = try std.fmt.parseInt(i64, value, 10);

            try expect(number >= payload.min);
            try expect(number <= payload.max);
        },
        .decimal => {
            const number = try std.fmt.parseFloat(f64, value);
            const point = std.mem.findScalar(u8, value, '.');
            const places = if (point) |found| value.len - found - 1 else 0;

            try expect(places == payload.scale);
            try expect(number >= payload.min - 1e-6 * @abs(payload.min) - 1e-9);
            try expect(number <= payload.max + 1e-6 * @abs(payload.max) + 1e-9);
        },
        .latitude => try expect(@abs(try std.fmt.parseFloat(f64, value)) <= 90.0),
        .longitude => try expect(@abs(try std.fmt.parseFloat(f64, value)) <= 180.0),
        .boolean => {
            if (payload.chance_percent == 0) try expect(std.mem.eql(u8, value, "false"));
            if (payload.chance_percent == 100) try expect(std.mem.eql(u8, value, "true"));
        },
        else => unreachable,
    }
}

fn pattern_check(
    state: *State,
    comptime Payload: type,
    payload: Payload,
    comptime tag: Specification.Tag,
    value: []const u8,
) !void {
    comptime assert(@backingInt(tag) < tag_count);
    assert(value.len <= text_bytes_max);
    if (Payload != void) assert(payload.check() == null);

    const grammar: ?Grammar = switch (tag) {
        .numerify => .{
            .letters = pattern_module.letters_ascii,
            .pattern = payload.pattern,
            .placeholders = "#%$!@",
        },
        .lexify => .{ .letters = payload.letters, .pattern = payload.pattern, .placeholders = "?" },
        .bothify => .{
            .letters = payload.letters,
            .pattern = payload.pattern,
            .placeholders = "#%$!@?",
        },
        .hexify => .{
            .letters = "0123456789abcdefABCDEF",
            .pattern = payload.pattern,
            .placeholders = "^",
        },
        else => null,
    };

    if (grammar) |rules| return pattern_match(state, &rules, value);

    switch (tag) {
        .element => try expect(choice_holds(&payload, value)),
        .string => try expect(value.len == payload.length),
        .password => try expect(value.len == payload.length),
        else => unreachable,
    }
}

const Grammar = struct {
    letters: []const u8,
    pattern: []const u8,
    placeholders: []const u8,
};

fn pattern_match(state: *State, grammar: *const Grammar, value: []const u8) !void {
    assert(grammar.pattern.len <= pattern_bytes_max);
    assert(value.len <= value_bytes_max);

    const matches = &state.matches;

    for (matches) |*row| row.* = .empty;

    matches[0].set(0);

    for (grammar.pattern, 0..) |byte, position| {
        for (0..value.len + 1) |offset| {
            if (matches[position].isSet(offset)) {
                match_step(grammar, byte, value, offset, &matches[position + 1]);
            }
        }
    }

    try expect(matches[grammar.pattern.len].isSet(value.len));
}

fn match_step(
    grammar: *const Grammar,
    byte: u8,
    value: []const u8,
    offset: usize,
    next: *std.StaticBitSet(value_bytes_max + 1),
) void {
    assert(offset <= value.len);
    assert(std.mem.findScalar(u8, grammar.pattern, byte) != null);
    assert(next.count() <= value_bytes_max + 1);

    const placeholder = std.mem.findScalar(u8, grammar.placeholders, byte) != null;

    if (!placeholder) {
        if (offset < value.len) {
            if (value[offset] == byte) next.set(offset + 1);
        }

        return;
    }

    if (byte == '!') next.set(offset);
    if (byte == '@') next.set(offset);
    if (offset == value.len) return;

    const length = std.unicode.utf8ByteSequenceLength(value[offset]) catch |err| switch (err) {
        error.Utf8InvalidStartByte => return,
    };

    if (offset + length > value.len) return;

    const character = value[offset..][0..length];

    const allowed = switch (byte) {
        '#', '!' => "0123456789",
        '%', '@' => "123456789",
        '$' => "23456789",
        else => grammar.letters,
    };

    if (std.mem.find(u8, allowed, character) != null) next.set(offset + length);
}

fn choice_holds(element: *const Specification.Element, value: []const u8) bool {
    assert(element.check() == null);
    assert(value.len <= text_bytes_max);

    var pieces = std.mem.splitScalar(u8, element.choices, element.separator[0]);

    for (0..element.choices.len + 1) |_| {
        const piece = pieces.next() orelse break;
        if (std.mem.eql(u8, piece, value)) return true;
    }

    return false;
}

fn other_check(corpus: *const Corpus, comptime tag: Specification.Tag, value: []const u8) !void {
    comptime assert(@backingInt(tag) < tag_count);
    assert(corpus.credit_cards.items.len > 0);
    assert(value.len > 0);

    switch (tag) {
        .credit_card_number => try expect(luhn_valid(value)),
        .credit_card_security_code => try expect(digits_only(value)),
        .credit_card_expiry => try expect(value.len == 5),
        .credit_card_provider => try expect(card_name_holds(corpus, value)),
        .currency_code, .currency_name => try expect(currency_holds(corpus, value)),
        .price_tag => try expect(std.mem.startsWith(u8, value, corpus.price_prefix)),
        .color_hex, .color_hex_safe => try expect(value.len == 7),
        .color_rgb, .color_rgb_css => try expect(std.mem.countScalar(u8, value, ',') == 2),
        .file_extension => try expect(std.mem.findAny(u8, value, "./") == null),
        .file_name, .file_path, .mime_type => try expect(std.mem.findAny(u8, value, "./") != null),
        .phone_number, .msisdn => try expect(std.mem.countScalar(u8, value, '#') == 0),
        .name, .name_female, .name_male, .name_nonbinary => try expect(word_count(value) >= 2),
        .company, .catch_phrase, .buzzwords => try expect(value.len > 0),
        else => unreachable,
    }
}

fn luhn_valid(value: []const u8) bool {
    assert(value.len <= text_bytes_max);
    assert(text_bytes_max > 0);

    if (!digits_only(value)) return false;

    var total: u32 = 0;

    for (0..value.len) |offset| {
        const digit: u32 = value[value.len - 1 - offset] - '0';

        total += if (offset % 2 == 1) @divFloor(digit * 2, 10) + @rem(digit * 2, 10) else digit;
    }

    return @rem(total, 10) == 0;
}

fn card_name_holds(corpus: *const Corpus, value: []const u8) bool {
    assert(corpus.credit_cards.items.len > 0);
    assert(value.len > 0);

    for (corpus.credit_cards.items) |card| {
        if (std.mem.eql(u8, card.name, value)) return true;
    }

    return false;
}

fn currency_holds(corpus: *const Corpus, value: []const u8) bool {
    assert(corpus.currencies.items.len > 0);
    assert(value.len > 0);

    for (corpus.currencies.items) |currency| {
        if (std.mem.eql(u8, currency.code, value)) return true;
        if (std.mem.eql(u8, currency.name, value)) return true;
    }

    return false;
}

test "the generator fuzzer runs a short campaign" {
    const state = try std.testing.allocator.create(State);
    defer std.testing.allocator.destroy(state);

    var prng = PRNG{ .state = 0x5eed };

    campaign_start(state, &prng);

    for (0..3000) |_| try event(state, &prng);

    try summary_check(state, 3000);
}
