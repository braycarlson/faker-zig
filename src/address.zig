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

pub fn address(context: *const Context) Text.Error!void {
    assert(context.corpus.address_formats.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    const format = context.corpus.address_formats.pick(context.prng);
    const mark = context.mark();
    errdefer context.truncate(mark);

    for (format.pieces) |piece| {
        switch (piece) {
            .literal => |literal| try context.write(literal),
            .token => |token| try address_token_write(context, token),
        }
    }

    assert(context.mark() > mark);
}

pub fn address_secondary(context: *const Context) Text.Error!void {
    assert(context.corpus.address_secondary_formats.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    const format = context.pick(&context.corpus.address_secondary_formats);

    try pattern_module.numerify_write(context, format);
}

pub fn building_number(context: *const Context) Text.Error!void {
    assert(context.corpus.building_number_formats.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    const format = context.pick(&context.corpus.building_number_formats);

    try pattern_module.numerify_write(context, format);
}

pub fn city(context: *const Context) Text.Error!void {
    assert(context.corpus.city_formats.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    const format = context.corpus.city_formats.pick(context.prng);
    const mark = context.mark();
    errdefer context.truncate(mark);

    for (format.pieces) |piece| {
        switch (piece) {
            .literal => |literal| try context.write(literal),
            .token => |token| switch (token) {
                .family => try context.write_pick(&context.corpus.family_names),
                .given => try context.write_pick(&context.corpus.given_names),
                .prefix => try context.write_pick(&context.corpus.city_prefixes),
                .suffix => try context.write_pick(&context.corpus.city_suffixes),
            },
        }
    }

    assert(context.mark() > mark);
}

pub fn city_prefix(context: *const Context) Text.Error!void {
    assert(context.corpus.city_prefixes.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    try context.write_pick(&context.corpus.city_prefixes);
}

pub fn city_suffix(context: *const Context) Text.Error!void {
    assert(context.corpus.city_suffixes.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    try context.write_pick(&context.corpus.city_suffixes);
}

pub fn country(context: *const Context) Text.Error!void {
    assert(context.corpus.countries.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    try context.write_pick(&context.corpus.countries);
}

pub fn country_code(context: *const Context) Text.Error!void {
    assert(context.corpus.country_records.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    const record = context.corpus.country_records.pick(context.prng);

    try context.write(record.code_alpha2);
}

pub fn country_code_alpha3(context: *const Context) Text.Error!void {
    assert(context.corpus.country_records.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    const record = context.corpus.country_records.pick(context.prng);

    try context.write(record.code_alpha3);
}

pub fn postcode(context: *const Context) Text.Error!void {
    assert(@typeInfo(Corpus.Postcode).@"union".field_names.len == 2);
    assert(context.text.used <= context.text.buffer.len);

    switch (context.corpus.postcode) {
        .lettered => |lettered| {
            const format = context.pick(&lettered.formats);
            const source = Specification.Bothify{ .pattern = format, .letters = lettered.letters };

            try pattern_module.write(context, &source, .digits_and_letters);
        },
        .padded => |padded| {
            const offset = context.prng.int_inclusive(padded.max - padded.min);

            try context.write_integer(padded.min + offset, padded.digit_count);
        },
    }
}

pub fn province(context: *const Context) Text.Error!void {
    assert(context.corpus.regions.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    try context.write_pick(&context.corpus.regions);
}

pub fn province_code(context: *const Context) Text.Error!void {
    assert(context.corpus.region_codes.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    try context.write_pick(&context.corpus.region_codes);
}

pub fn state(context: *const Context) Text.Error!void {
    assert(context.corpus.regions.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    try context.write_pick(&context.corpus.regions);
}

pub fn state_code(context: *const Context) Text.Error!void {
    assert(context.corpus.region_codes.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    try context.write_pick(&context.corpus.region_codes);
}

pub fn street_address(context: *const Context) Text.Error!void {
    assert(context.corpus.street_address_formats.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    const format = context.corpus.street_address_formats.pick(context.prng);
    const mark = context.mark();
    errdefer context.truncate(mark);

    for (format.pieces) |piece| {
        switch (piece) {
            .literal => |literal| try context.write(literal),
            .token => |token| switch (token) {
                .building_number => try building_number(context),
                .secondary => try address_secondary(context),
                .street_name => try street_name(context),
            },
        }
    }

    assert(context.mark() > mark);
}

pub fn street_name(context: *const Context) Text.Error!void {
    assert(context.corpus.street_name_formats.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    const format = context.corpus.street_name_formats.pick(context.prng);
    const mark = context.mark();
    errdefer context.truncate(mark);

    for (format.pieces) |piece| {
        switch (piece) {
            .literal => |literal| try context.write(literal),
            .token => |token| switch (token) {
                .family => try context.write_pick(&context.corpus.family_names),
                .given => try context.write_pick(&context.corpus.given_names),
                .suffix => try context.write_pick(&context.corpus.street_suffixes),
            },
        }
    }

    assert(context.mark() > mark);
}

pub fn street_suffix(context: *const Context) Text.Error!void {
    assert(context.corpus.street_suffixes.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    try context.write_pick(&context.corpus.street_suffixes);
}

fn address_token_write(context: *const Context, token: Corpus.AddressToken) Text.Error!void {
    assert(@backingInt(token) < @typeInfo(Corpus.AddressToken).@"enum".field_names.len);
    assert(context.text.used <= context.text.buffer.len);

    const corpus = context.corpus;

    switch (token) {
        .city => try city(context),
        .family => try context.write_pick(&corpus.family_names),
        .military_apo => try pattern_module.numerify_write(context, corpus.military_apo_format),
        .military_dpo => try pattern_module.numerify_write(context, corpus.military_dpo_format),
        .military_ship => try context.write_pick(&corpus.military_ship_prefixes),
        .military_state => try context.write_pick(&corpus.military_state_codes),
        .postcode => try postcode(context),
        .region_code => try context.write_pick(&corpus.region_codes),
        .street_address => try street_address(context),
    }
}

const testing = std.testing;

const fixture_module = @import("fixture.zig");

const Fixture = fixture_module.Fixture;

fn test_digits_only(text: []const u8) bool {
    assert(text.len > 0);
    assert(text.len <= 16);

    for (text) |byte| {
        if (!std.ascii.isDigit(byte)) return false;
    }

    return true;
}

test "a United States postcode is five digits from 00501 to 99950" {
    var fixture: Fixture = undefined;

    const context = fixture.context(.en_us, 31);

    for (0..2000) |_| {
        fixture.reset();
        try postcode(&context);

        const written = fixture.written();

        try testing.expectEqual(@as(usize, 5), written.len);
        try testing.expect(test_digits_only(written));

        const value = try std.fmt.parseInt(u32, written, 10);

        try testing.expect(value >= 501);
        try testing.expect(value <= 99950);
    }
}

test "a Canadian postcode alternates postal letters and non-zero digits" {
    var fixture: Fixture = undefined;

    const context = fixture.context(.en_ca, 33);
    const letters = context.corpus.postcode.lettered.letters;

    for (0..2000) |_| {
        fixture.reset();
        try postcode(&context);

        var compact: [6]u8 = undefined;
        var count: u32 = 0;

        for (fixture.written()) |byte| {
            if (byte == ' ') continue;

            compact[count] = byte;
            count += 1;
        }

        try testing.expectEqual(@as(u32, 6), count);

        for (compact, 0..) |byte, position| {
            if (position % 2 == 0) {
                try testing.expect(std.mem.findScalar(u8, letters, byte) != null);
            } else {
                try testing.expect(byte >= '1');
                try testing.expect(byte <= '9');
            }
        }
    }
}

test "a Canadian address names a province code and ends in a postcode" {
    var fixture: Fixture = undefined;

    const context = fixture.context(.en_ca, 35);
    const codes = context.corpus.region_codes.items;

    for (0..500) |_| {
        fixture.reset();
        try address(&context);

        const written = fixture.written();
        const newline = std.mem.findScalar(u8, written, '\n') orelse return error.NewlineMissing;
        const second = written[newline + 1 ..];
        const comma = std.mem.findScalarLast(u8, second, ',') orelse return error.CommaMissing;
        const tail = second[comma + 2 ..];

        try testing.expect(fixture_module.table_contains(codes, tail[0..2]));
        try testing.expect(tail.len >= 3 + 6);
    }
}

test "a United States address is civilian most of the time and military otherwise" {
    var fixture: Fixture = undefined;

    const context = fixture.context(.en_us, 37);

    var military: u32 = 0;

    for (0..2800) |_| {
        fixture.reset();
        try address(&context);

        const written = fixture.written();

        try testing.expectEqual(@as(usize, 1), std.mem.countScalar(u8, written, '\n'));

        const newline = std.mem.findScalar(u8, written, '\n') orelse return error.NewlineMissing;
        const second = written[newline + 1 ..];

        if (std.mem.startsWith(u8, second, "APO ")) military += 1;
        if (std.mem.startsWith(u8, second, "FPO ")) military += 1;
        if (std.mem.startsWith(u8, second, "DPO ")) military += 1;

        try testing.expect(test_digits_only(second[second.len - 5 ..]));
    }

    try testing.expect(military > 150);
    try testing.expect(military < 450);
}

test "a street address starts with a building number of three to five digits" {
    var fixture: Fixture = undefined;

    const context = fixture.context(.en_us, 39);

    for (0..1000) |_| {
        fixture.reset();
        try street_address(&context);

        const written = fixture.written();
        const space = std.mem.findScalar(u8, written, ' ') orelse return error.SpaceMissing;

        try testing.expect(space >= 3);
        try testing.expect(space <= 5);
        try testing.expect(test_digits_only(written[0..space]));
    }
}

test "state and province read the same regions under either name" {
    var fixture: Fixture = undefined;

    const context = fixture.context(.en_ca, 41);
    const regions = context.corpus.regions.items;

    for (0..200) |_| {
        fixture.reset();
        try state(&context);

        try testing.expect(fixture_module.table_contains(regions, fixture.written()));

        fixture.reset();
        try province(&context);

        try testing.expect(fixture_module.table_contains(regions, fixture.written()));
    }
}
