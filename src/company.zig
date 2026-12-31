const std = @import("std");

const context_module = @import("context.zig");
const corpus_module = @import("corpus.zig");
const text_module = @import("text.zig");

const assert = std.debug.assert;

const Context = context_module.Context;
const Table = corpus_module.Table;
const Text = text_module.Text;

pub fn company(context: *const Context) Text.Error!void {
    assert(context.corpus.company_formats.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    const format = context.corpus.company_formats.pick(context.prng);
    const mark = context.mark();
    errdefer context.truncate(mark);

    for (format.pieces) |piece| {
        switch (piece) {
            .literal => |literal| try context.write(literal),
            .token => |token| switch (token) {
                .family => try context.write_pick(&context.corpus.family_names),
                .suffix => try context.write_pick(&context.corpus.company_suffixes),
            },
        }
    }

    assert(context.mark() > mark);
}

pub fn company_suffix(context: *const Context) Text.Error!void {
    assert(context.corpus.company_suffixes.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    try context.write_pick(&context.corpus.company_suffixes);
}

pub fn catch_phrase(context: *const Context) Text.Error!void {
    assert(context.corpus.catch_phrase_words.len == 3);
    assert(context.text.used <= context.text.buffer.len);

    try phrase_write(context, &context.corpus.catch_phrase_words);
}

pub fn buzzwords(context: *const Context) Text.Error!void {
    assert(context.corpus.buzzwords.len == 3);
    assert(context.text.used <= context.text.buffer.len);

    try phrase_write(context, &context.corpus.buzzwords);
}

pub fn job(context: *const Context) Text.Error!void {
    assert(context.corpus.jobs.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    try context.write_pick(&context.corpus.jobs);
}

fn phrase_write(context: *const Context, tables: []const Table) Text.Error!void {
    assert(tables.len > 0);
    assert(tables.len <= 8);

    const mark = context.mark();
    errdefer context.truncate(mark);

    for (tables, 0..) |*table, position| {
        if (position > 0) try context.write_byte(' ');

        try context.write_pick(table);
    }

    assert(context.mark() > mark);
}

const testing = std.testing;

const fixture_module = @import("fixture.zig");

const Fixture = fixture_module.Fixture;

test "a company is a family name with a suffix, two family names, or three" {
    var fixture: Fixture = undefined;

    const context = fixture.context(.en_us, 43);

    var shapes: [3]u32 = .{ 0, 0, 0 };

    for (0..900) |_| {
        fixture.reset();
        try company(&context);

        const written = fixture.written();

        if (std.mem.find(u8, written, " and ")) |_| {
            shapes[2] += 1;
        } else if (std.mem.findScalar(u8, written, ' ')) |_| {
            shapes[0] += 1;
        } else {
            try testing.expect(std.mem.findScalar(u8, written, '-') != null);

            shapes[1] += 1;
        }
    }

    for (shapes) |shape| try testing.expect(shape > 200);
}

test "a catch phrase takes one word from each of its three lists" {
    var fixture: Fixture = undefined;

    const context = fixture.context(.en_us, 45);
    const lists = context.corpus.catch_phrase_words;

    for (0..300) |_| {
        fixture.reset();
        try catch_phrase(&context);

        const written = fixture.written();
        const space = std.mem.findScalar(u8, written, ' ') orelse return error.SpaceMissing;
        const leading = written[0..space];

        try testing.expect(fixture_module.table_contains(lists[0].items, leading));

        var matched = false;

        for (lists[2].items) |last| {
            if (std.mem.endsWith(u8, written, last)) matched = true;
        }

        try testing.expect(matched);
    }
}
