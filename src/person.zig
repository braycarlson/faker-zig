const std = @import("std");

const context_module = @import("context.zig");
const corpus_module = @import("corpus.zig");
const text_module = @import("text.zig");

const assert = std.debug.assert;

const Context = context_module.Context;
const Corpus = corpus_module.Corpus;
const Table = corpus_module.Table;
const Text = text_module.Text;

pub fn name(context: *const Context) Text.Error!void {
    assert(context.corpus.name_formats.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    try name_write(context, &context.corpus.name_formats);
}

pub fn name_female(context: *const Context) Text.Error!void {
    assert(context.corpus.name_formats_female.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    try name_write(context, &context.corpus.name_formats_female);
}

pub fn name_male(context: *const Context) Text.Error!void {
    assert(context.corpus.name_formats_male.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    try name_write(context, &context.corpus.name_formats_male);
}

pub fn name_nonbinary(context: *const Context) Text.Error!void {
    assert(context.corpus.name_formats_nonbinary.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    try name_write(context, &context.corpus.name_formats_nonbinary);
}

pub fn given_name(context: *const Context) Text.Error!void {
    assert(context.corpus.given_names.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    try context.write_pick(&context.corpus.given_names);
}

pub fn given_name_female(context: *const Context) Text.Error!void {
    assert(context.corpus.given_names_female.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    try context.write_pick(&context.corpus.given_names_female);
}

pub fn given_name_male(context: *const Context) Text.Error!void {
    assert(context.corpus.given_names_male.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    try context.write_pick(&context.corpus.given_names_male);
}

pub fn given_name_nonbinary(context: *const Context) Text.Error!void {
    assert(context.corpus.given_names_nonbinary.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    try context.write_pick(&context.corpus.given_names_nonbinary);
}

pub fn family_name(context: *const Context) Text.Error!void {
    assert(context.corpus.family_names.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    try context.write_pick(&context.corpus.family_names);
}

pub fn name_prefix(context: *const Context) Text.Error!void {
    assert(context.corpus.name_prefixes.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    try context.write_pick(&context.corpus.name_prefixes);
}

pub fn name_prefix_female(context: *const Context) Text.Error!void {
    assert(context.corpus.name_prefixes_female.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    try context.write_pick(&context.corpus.name_prefixes_female);
}

pub fn name_prefix_male(context: *const Context) Text.Error!void {
    assert(context.corpus.name_prefixes_male.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    try context.write_pick(&context.corpus.name_prefixes_male);
}

pub fn name_prefix_nonbinary(context: *const Context) Text.Error!void {
    assert(context.corpus.name_prefixes_nonbinary.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    try context.write_pick(&context.corpus.name_prefixes_nonbinary);
}

pub fn name_suffix(context: *const Context) Text.Error!void {
    assert(context.corpus.name_suffixes.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    try context.write_pick(&context.corpus.name_suffixes);
}

pub fn name_suffix_female(context: *const Context) Text.Error!void {
    assert(context.corpus.name_suffixes_female.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    try context.write_pick(&context.corpus.name_suffixes_female);
}

pub fn name_suffix_male(context: *const Context) Text.Error!void {
    assert(context.corpus.name_suffixes_male.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    try context.write_pick(&context.corpus.name_suffixes_male);
}

pub fn name_suffix_nonbinary(context: *const Context) Text.Error!void {
    assert(context.corpus.name_suffixes_nonbinary.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    try context.write_pick(&context.corpus.name_suffixes_nonbinary);
}

pub fn language_name(context: *const Context) Text.Error!void {
    assert(context.corpus.language_names.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    try context.write_pick(&context.corpus.language_names);
}

fn name_write(context: *const Context, formats: *const Corpus.NameFormats) Text.Error!void {
    assert(formats.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    const format = formats.pick(context.prng);
    const mark = context.mark();
    errdefer context.truncate(mark);

    for (format.pieces) |piece| {
        switch (piece) {
            .literal => |literal| try context.write(literal),
            .token => |token| try context.write_pick(name_table(context.corpus, token)),
        }
    }

    assert(context.mark() > mark);
}

fn name_table(corpus: *const Corpus, token: Corpus.NameToken) *const Table {
    assert(corpus.given_names.items.len > 0);
    assert(@backingInt(token) < @typeInfo(Corpus.NameToken).@"enum".field_names.len);

    return switch (token) {
        .family => &corpus.family_names,
        .given => &corpus.given_names,
        .given_female => &corpus.given_names_female,
        .given_male => &corpus.given_names_male,
        .given_nonbinary => &corpus.given_names_nonbinary,
        .prefix => &corpus.name_prefixes,
        .prefix_female => &corpus.name_prefixes_female,
        .prefix_male => &corpus.name_prefixes_male,
        .prefix_nonbinary => &corpus.name_prefixes_nonbinary,
        .suffix => &corpus.name_suffixes,
        .suffix_female => &corpus.name_suffixes_female,
        .suffix_male => &corpus.name_suffixes_male,
        .suffix_nonbinary => &corpus.name_suffixes_nonbinary,
    };
}

const testing = std.testing;

const fixture_module = @import("fixture.zig");

const Fixture = fixture_module.Fixture;

test "a name is a given name and a family name, with an occasional prefix or suffix" {
    var fixture: Fixture = undefined;

    const context = fixture.context(.en_us, 21);
    const corpus = context.corpus;

    var affixed: u32 = 0;

    for (0..2000) |_| {
        fixture.reset();
        try name(&context);

        var words = std.mem.tokenizeScalar(u8, fixture.written(), ' ');
        var word_count: u32 = 0;
        var family_seen = false;

        for (0..8) |_| {
            const word = words.next() orelse break;

            word_count += 1;

            if (fixture_module.table_contains(corpus.family_names.items, word)) family_seen = true;
        }

        try testing.expect(word_count >= 2);
        try testing.expect(word_count <= 4);
        try testing.expect(family_seen);

        if (word_count > 2) affixed += 1;
    }

    try testing.expect(affixed > 20);
    try testing.expect(affixed < 200);
}

test "the gendered given names come from their own tables" {
    var fixture: Fixture = undefined;

    const context = fixture.context(.en_ca, 23);
    const corpus = context.corpus;

    for (0..512) |_| {
        fixture.reset();
        try given_name_female(&context);

        try testing.expect(fixture_module.table_contains(
            corpus.given_names_female.items,
            fixture.written(),
        ));

        fixture.reset();
        try name_suffix_male(&context);

        try testing.expect(fixture_module.table_contains(
            corpus.name_suffixes_male.items,
            fixture.written(),
        ));
    }
}

test "the weighted given names favour the common ones" {
    var fixture: Fixture = undefined;

    const context = fixture.context(.en_us, 25);

    var michael: u32 = 0;
    var bianca: u32 = 0;

    for (0..20_000) |_| {
        fixture.reset();
        try given_name_male(&context);

        if (std.mem.eql(u8, fixture.written(), "Michael")) michael += 1;

        fixture.reset();
        try given_name_female(&context);

        if (std.mem.eql(u8, fixture.written(), "Bianca")) bianca += 1;
    }

    try testing.expect(michael > 10 * (bianca + 1));
}
