const std = @import("std");

const context_module = @import("context.zig");
const specification_module = @import("specification.zig");
const text_module = @import("text.zig");

const assert = std.debug.assert;

const Context = context_module.Context;
const Specification = specification_module.Specification;
const Text = text_module.Text;

pub fn file_extension(context: *const Context) Text.Error!void {
    assert(context.corpus.file_extensions.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    const category = context.corpus.file_extensions.pick(context.prng);

    try context.write_pick(&category);
}

pub fn file_name(context: *const Context) Text.Error!void {
    assert(context.corpus.words.items.len > 0);
    assert(context.corpus.file_extensions.items.len > 0);

    const mark = context.mark();
    errdefer context.truncate(mark);

    try context.write_pick(&context.corpus.words);
    try context.write_byte('.');
    try file_extension(context);
}

pub fn file_path(context: *const Context, payload: Specification.FilePath) Text.Error!void {
    assert(payload.check() == null);
    assert(context.corpus.words.items.len > 0);

    const mark = context.mark();
    errdefer context.truncate(mark);

    try context.write_byte('/');

    for (0..payload.depth) |_| {
        try context.write_pick(&context.corpus.words);
        try context.write_byte('/');
    }

    try file_name(context);
}

pub fn mime_type(context: *const Context) Text.Error!void {
    assert(context.corpus.mime_types.items.len > 0);
    assert(context.text.used <= context.text.buffer.len);

    const category = context.corpus.mime_types.pick(context.prng);

    try context.write_pick(&category);
}

const testing = std.testing;

const Fixture = @import("fixture.zig").Fixture;

test "a file path has its depth in directories and ends in a file name" {
    var fixture: Fixture = undefined;

    const context = fixture.context(.en_ca, 131);

    for (0..500) |round| {
        const depth: u8 = @intCast(round % 5);

        fixture.reset();
        try file_path(&context, .{ .depth = depth });

        const written = fixture.written();
        const slash = std.mem.findScalarLast(u8, written, '/') orelse return error.SlashMissing;

        try testing.expect(std.mem.startsWith(u8, written, "/"));
        try testing.expectEqual(@as(usize, depth + 1), std.mem.countScalar(u8, written, '/'));
        try testing.expect(std.mem.findScalar(u8, written[slash..], '.') != null);
    }
}

test "a MIME type is a category, a slash, and a subtype" {
    var fixture: Fixture = undefined;

    const context = fixture.context(.en_us, 133);

    for (0..500) |_| {
        fixture.reset();
        try mime_type(&context);

        try testing.expectEqual(@as(usize, 1), std.mem.countScalar(u8, fixture.written(), '/'));
    }
}
