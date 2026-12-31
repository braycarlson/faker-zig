const std = @import("std");

const date_module = @import("date.zig");
const generator_module = @import("generator.zig");
const locale_module = @import("locale.zig");
const lorem_module = @import("lorem.zig");
const specification_module = @import("specification.zig");

const assert = std.debug.assert;

pub const Capacity = generator_module.Capacity;
pub const CapacityError = generator_module.CapacityError;
pub const Date = date_module.Date;
pub const Error = generator_module.Error || specification_module.SyntaxError;
pub const Generator = generator_module.Generator;
pub const GeneratorType = generator_module.GeneratorType;
pub const Locale = locale_module.Locale;
pub const Options = generator_module.Options;
pub const ParseOptions = specification_module.ParseOptions;
pub const Position = specification_module.Position;
pub const Specification = specification_module.Specification;
pub const Storage = generator_module.Storage;
pub const StorageType = generator_module.StorageType;
pub const SyntaxError = specification_module.SyntaxError;
pub const UniqueError = generator_module.UniqueError;

pub const template = specification_module.template;

pub fn message(err: Error) []const u8 {
    assert(@errorName(err).len > 0);

    const result: []const u8 = switch (err) {
        error.ArgumentDuplicate => "an argument is given twice",
        error.ArgumentExtra => "the generator takes fewer arguments",
        error.ArgumentInvalid => "an argument holds the wrong kind of value",
        error.ArgumentMissing => "a required argument is missing",
        error.ArgumentOrder => "a positional argument follows a named one",
        error.ArgumentUnknown => "the generator has no argument by that name",
        error.BoundExceeded => "an argument is outside its limit",
        error.NameMissing => "a generator name is missing",
        error.NameUnknown => "unknown generator name",
        error.ParenthesisUnclosed => "the argument list is not closed",
        error.RangeEmpty => "the range holds no value",
        error.RangeInverted => "the minimum is greater than the maximum",
        error.SeenExhausted => "the unique set holds as many values as its capacity",
        error.SpecificationTooLong => "the specification is longer than the limit",
        error.StringUnclosed => "a string is not closed",
        error.TemplateNested => "a template cannot hold another template",
        error.TemplateUnclosed => "a template token is not closed",
        error.TextExhausted => "the generated text does not fit the text storage",
        error.TextTrailing => "unexpected text after the specification",
        error.UniqueExhausted => "every value the generator produced was already returned",
    };

    assert(result.len > 0);

    return result;
}

pub const limits = struct {
    pub const argument_count_max: u32 = specification_module.argument_count_max;
    pub const character_count_max: u32 = specification_module.character_count_max;
    pub const character_count_min: u32 = specification_module.character_count_min;
    pub const count_max: u32 = specification_module.count_max;
    pub const depth_max: u8 = specification_module.depth_max;
    pub const length_max: u32 = specification_module.length_max;
    pub const scale_max: u8 = specification_module.scale_max;
    pub const specification_bytes_max: u32 = specification_module.bytes_max;
    pub const text_attempt_count_max: u32 = lorem_module.text_attempt_count_max;
    pub const unique_attempt_count_max: u32 = generator_module.unique_attempt_count_max;
    pub const year_max: u16 = Date.year_max;
    pub const year_min: u16 = Date.year_min;
};

test message {
    var diagnostic: Position = .{ .column = 0, .line = 0 };
    var line_buffer: [96]u8 = undefined;

    const refused = Specification.parse("integer(10, 1)", .{ .diagnostic = &diagnostic });

    try std.testing.expectError(error.RangeInverted, refused);

    const line = try std.mem.print(&line_buffer, "{d}:{d}: {s}", .{
        diagnostic.line,
        diagnostic.column,
        message(error.RangeInverted),
    });

    try std.testing.expectEqualStrings("1:13: the minimum is greater than the maximum", line);

    const names = @typeInfo(Error).error_set.error_names.?;

    inline for (names, 0..) |left, index| {
        const sentence = message(@field(Error, left));

        try std.testing.expect(sentence.len > 0);

        inline for (names[index + 1 ..]) |right| {
            try std.testing.expect(!std.mem.eql(u8, sentence, message(@field(Error, right))));
        }
    }
}

test Locale {
    const canada = Locale.en_ca.corpus();
    const united_states = Locale.en_us.corpus();

    try std.testing.expect(canada.postcode == .lettered);
    try std.testing.expect(united_states.postcode == .padded);
}
