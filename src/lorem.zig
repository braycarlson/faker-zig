const std = @import("std");

const context_module = @import("context.zig");
const corpus_module = @import("corpus.zig");
const prng_module = @import("prng.zig");
const specification_module = @import("specification.zig");
const text_module = @import("text.zig");

const assert = std.debug.assert;

const Context = context_module.Context;
const PRNG = prng_module.PRNG;
const Specification = specification_module.Specification;
const Table = corpus_module.Table;
const Text = text_module.Text;

pub const text_attempt_count_max: u32 = 1024;
const paragraph_sentence_count_default: u32 = 3;
const sentence_word_count_default: u32 = 6;
const text_paragraphs_from: u32 = 100;
const text_sentences_from: u32 = 25;

const Mode = enum {
    paragraphs,
    sentences,
    words,
};

const Tally = struct {
    count: u32,

    const Error = error{};

    fn write(tally: *Tally, bytes: []const u8) Error!void {
        assert(bytes.len <= Text.bytes_max);
        assert(tally.count <= Text.bytes_max - bytes.len);

        tally.count += @intCast(bytes.len);
    }

    fn write_capitalized(tally: *Tally, bytes: []const u8) Error!void {
        assert(bytes.len > 0);
        assert(tally.count <= Text.bytes_max - bytes.len);

        tally.count += @intCast(bytes.len);
    }
};

const Output = struct {
    context: *const Context,

    const Error = Text.Error;

    fn write(output: *const Output, bytes: []const u8) Error!void {
        assert(bytes.len <= Text.bytes_max);
        assert(output.context.text.used <= output.context.text.buffer.len);

        try output.context.write(bytes);
    }

    fn write_capitalized(output: *const Output, bytes: []const u8) Error!void {
        assert(bytes.len > 0);
        assert(output.context.text.used <= output.context.text.buffer.len);

        const mark = output.context.mark();

        try output.context.write(bytes);

        const written = output.context.since_mutable(mark);

        written[0] = std.ascii.toUpper(written[0]);
    }
};

pub fn word(context: *const Context) Text.Error!void {
    assert(context.corpus.words.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    try context.write_pick(&context.corpus.words);
}

pub fn words(context: *const Context, payload: Specification.Count) Text.Error!void {
    assert(payload.check() == null);
    assert(context.corpus.words.items.len > 0);

    var output = Output{ .context = context };

    const mark = context.mark();
    errdefer context.truncate(mark);

    try words_emit(Output, &output, context.prng, &context.corpus.words, payload.count, false);
}

pub fn sentence(context: *const Context, payload: Specification.Sentence) Text.Error!void {
    assert(payload.check() == null);
    assert(context.corpus.words.items.len > 0);

    var output = Output{ .context = context };

    const mark = context.mark();
    errdefer context.truncate(mark);

    try sentence_emit(Output, &output, context.prng, &context.corpus.words, &payload);
}

pub fn sentences(context: *const Context, payload: Specification.Count) Text.Error!void {
    assert(payload.check() == null);
    assert(context.corpus.words.items.len > 0);

    var output = Output{ .context = context };
    const shape = Specification.Sentence{ .word_count = sentence_word_count_default };
    const mark = context.mark();
    errdefer context.truncate(mark);

    for (0..payload.count) |position| {
        if (position > 0) try output.write(" ");

        try sentence_emit(Output, &output, context.prng, &context.corpus.words, &shape);
    }
}

pub fn paragraph(context: *const Context, payload: Specification.Paragraph) Text.Error!void {
    assert(payload.check() == null);
    assert(context.corpus.words.items.len > 0);

    var output = Output{ .context = context };

    const mark = context.mark();
    errdefer context.truncate(mark);

    try paragraph_emit(Output, &output, context.prng, &context.corpus.words, &payload);
}

pub fn paragraphs(context: *const Context, payload: Specification.Count) Text.Error!void {
    assert(payload.check() == null);
    assert(context.corpus.words.items.len > 0);

    var output = Output{ .context = context };
    const shape = Specification.Paragraph{ .sentence_count = paragraph_sentence_count_default };
    const mark = context.mark();
    errdefer context.truncate(mark);

    for (0..payload.count) |position| {
        if (position > 0) try output.write("\n");

        try paragraph_emit(Output, &output, context.prng, &context.corpus.words, &shape);
    }
}

pub fn text(context: *const Context, payload: Specification.Text) Text.Error!void {
    assert(payload.check() == null);
    assert(context.corpus.words.items.len > 0);

    try text_emit(context, &context.corpus.words, payload.character_count_max);
}

pub fn text_emit(context: *const Context, table: *const Table, limit: u32) Text.Error!void {
    assert(table.items.len > 0);
    assert(limit >= specification_module.character_count_min);

    const mode: Mode = if (limit < text_sentences_from)
        .words
    else if (limit < text_paragraphs_from)
        .sentences
    else
        .paragraphs;

    for (0..text_attempt_count_max) |_| {
        const unit_count = try text_units_write(context, table, limit, mode);

        if (unit_count > 0) {
            if (mode == .words) try context.write(".");

            return;
        }
    }
}

fn text_units_write(
    context: *const Context,
    table: *const Table,
    limit: u32,
    mode: Mode,
) Text.Error!u32 {
    assert(table.items.len > 0);
    assert(limit >= specification_module.character_count_min);

    const mark = context.mark();
    errdefer context.truncate(mark);

    var output = Output{ .context = context };
    var size: u32 = 0;
    var unit_count: u32 = 0;

    for (0..limit + 1) |_| {
        const saved = context.prng.state;

        var tally = Tally{ .count = 0 };

        try unit_emit(Tally, &tally, context.prng, table, mode, unit_count == 0);

        if (size + tally.count >= limit) break;

        context.prng.state = saved;

        try unit_emit(Output, &output, context.prng, table, mode, unit_count == 0);

        size += tally.count;
        unit_count += 1;
    }

    assert(size < limit);
    assert(context.mark() - mark == size);
    assert(unit_count <= size);

    return unit_count;
}

fn unit_emit(
    comptime Sink: type,
    sink: *Sink,
    prng: *PRNG,
    table: *const Table,
    mode: Mode,
    leading: bool,
) Sink.Error!void {
    assert(table.items.len > 0);
    assert(@backingInt(mode) < @typeInfo(Mode).@"enum".field_names.len);

    switch (mode) {
        .words => {
            if (leading) {
                try sink.write_capitalized(table.pick(prng));
            } else {
                try sink.write(" ");
                try sink.write(table.pick(prng));
            }
        },
        .sentences => {
            if (!leading) try sink.write(" ");

            const shape = Specification.Sentence{ .word_count = sentence_word_count_default };

            try sentence_emit(Sink, sink, prng, table, &shape);
        },
        .paragraphs => {
            if (!leading) try sink.write("\n");

            const shape = Specification.Paragraph{
                .sentence_count = paragraph_sentence_count_default,
            };

            try paragraph_emit(Sink, sink, prng, table, &shape);
        },
    }
}

fn words_emit(
    comptime Sink: type,
    sink: *Sink,
    prng: *PRNG,
    table: *const Table,
    count: u32,
    capitalized: bool,
) Sink.Error!void {
    assert(table.items.len > 0);
    assert(count <= specification_module.count_max);

    for (0..count) |position| {
        const picked = table.pick(prng);

        if (position == 0) {
            if (capitalized) {
                try sink.write_capitalized(picked);
            } else {
                try sink.write(picked);
            }
        } else {
            try sink.write(" ");
            try sink.write(picked);
        }
    }
}

fn sentence_emit(
    comptime Sink: type,
    sink: *Sink,
    prng: *PRNG,
    table: *const Table,
    shape: *const Specification.Sentence,
) Sink.Error!void {
    assert(table.items.len > 0);
    assert(shape.check() == null);

    if (shape.word_count == 0) return;

    const count = if (shape.variable) count_vary(prng, shape.word_count) else shape.word_count;

    try words_emit(Sink, sink, prng, table, count, true);
    try sink.write(".");
}

fn paragraph_emit(
    comptime Sink: type,
    sink: *Sink,
    prng: *PRNG,
    table: *const Table,
    shape: *const Specification.Paragraph,
) Sink.Error!void {
    assert(table.items.len > 0);
    assert(shape.check() == null);

    if (shape.sentence_count == 0) return;

    const count = if (shape.variable)
        count_vary(prng, shape.sentence_count)
    else
        shape.sentence_count;

    const sentence_shape = Specification.Sentence{ .word_count = sentence_word_count_default };

    for (0..count) |position| {
        if (position > 0) try sink.write(" ");

        try sentence_emit(Sink, sink, prng, table, &sentence_shape);
    }
}

fn count_vary(prng: *PRNG, count: u32) u32 {
    assert(count > 0);
    assert(count <= specification_module.count_max);

    const percent: u32 = @intCast(60 + prng.int_inclusive(80));
    const result = @max(1, @divFloor(count * percent, 100));

    assert(result >= 1);
    assert(result <= @divFloor(count * 140, 100) + 1);

    return result;
}

const testing = std.testing;

const fixture_module = @import("fixture.zig");

const Fixture = fixture_module.Fixture;

fn test_words_count(written: []const u8) u32 {
    assert(written.len > 0);
    assert(written.len <= Fixture.text_bytes_max);

    var result: u32 = 0;
    var pieces = std.mem.tokenizeAny(u8, written, " \n");

    for (0..written.len) |_| {
        _ = pieces.next() orelse break;

        result += 1;
    }

    assert(result <= written.len);

    return result;
}

test "a sentence is capitalized, ends in a period, and varies its length by forty percent" {
    var fixture: Fixture = undefined;

    const context = fixture.context(.en_us, 51);

    for (0..1000) |_| {
        fixture.reset();
        try sentence(&context, .{ .word_count = 10 });

        const written = fixture.written();
        const count = test_words_count(written);

        try testing.expect(std.ascii.isUpper(written[0]));
        try testing.expect(std.mem.endsWith(u8, written, "."));
        try testing.expect(count >= 6);
        try testing.expect(count <= 14);
    }

    fixture.reset();
    try sentence(&context, .{ .word_count = 7, .variable = false });

    try testing.expectEqual(@as(u32, 7), test_words_count(fixture.written()));

    fixture.reset();
    try sentence(&context, .{ .word_count = 0 });

    try testing.expectEqual(@as(usize, 0), fixture.written().len);
}

test "text never reaches its limit and switches units by its size" {
    var fixture: Fixture = undefined;

    const limits = [_]u32{ 5, 9, 20, 24, 25, 60, 99, 100, 200, 1000, 5000 };

    for ([_]@import("locale.zig").Locale{ .en_ca, .en_us }) |locale| {
        const context = fixture.context(locale, 53);

        for (limits) |limit| {
            for (0..100) |_| {
                fixture.reset();
                try text(&context, .{ .character_count_max = limit });

                const written = fixture.written();

                try testing.expect(written.len > 0);
                try testing.expect(written.len <= limit);
                try testing.expect(std.ascii.isUpper(written[0]));
                try testing.expect(std.mem.endsWith(u8, written, "."));

                const newlines = std.mem.countScalar(u8, written, '\n');

                if (limit < text_paragraphs_from) try testing.expectEqual(@as(usize, 0), newlines);
            }
        }
    }
}

test "the measured text matches the written text regardless of storage" {
    var fixture: Fixture = undefined;
    var buffer: [256]u8 = undefined;

    const context = fixture.context(.en_us, 55);

    try text(&context, .{ .character_count_max = 200 });

    var prng = PRNG{ .state = 55 };
    var small: Text = .init(&buffer);
    const tight = Context{ .corpus = context.corpus, .prng = &prng, .text = &small };

    try text(&tight, .{ .character_count_max = 200 });
    try testing.expectEqualStrings(fixture.written(), small.since(0));
}

test "words, sentences, and paragraphs write exactly their counts" {
    var fixture: Fixture = undefined;

    const context = fixture.context(.en_ca, 57);

    try words(&context, .{ .count = 9 });
    try testing.expectEqual(@as(u32, 9), test_words_count(fixture.written()));

    fixture.reset();
    try sentences(&context, .{ .count = 4 });
    try testing.expectEqual(@as(usize, 4), std.mem.countScalar(u8, fixture.written(), '.'));

    fixture.reset();
    try paragraphs(&context, .{ .count = 3 });
    try testing.expectEqual(@as(usize, 2), std.mem.countScalar(u8, fixture.written(), '\n'));
}
