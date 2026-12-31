const std = @import("std");

const lacuna = @import("lacuna");
const faker = @import("faker");

const assert = std.debug.assert;

pub const module: lacuna.Module = .{
    .name = "faker_zig",
    .doc = "Deterministic fake data from the faker Zig library.",
    .bases = &.{
        .{ .base = .{ .builtin = .value_error }, .raised = error.LocaleUnknown },
    },
    .classes = &.{Faker},
    .diagnostic = Diagnostic,
    .messages = Messages,
    .thread_safe = true,
};

pub const Diagnostic = lacuna.DiagnosticType(struct { line: u32, column: u32 });
const Generator = faker.GeneratorType(.{ .seen_count_max = 4096, .text_bytes_max = 64 * 1024 });

const Messages = struct {
    pub fn message(err: (faker.Error || error{LocaleUnknown})) []const u8 {
        assert(@errorName(err).len > 0);

        const result: []const u8 = switch (err) {
            error.LocaleUnknown => "unknown locale name",
            else => |other| faker.message(other),
        };

        assert(result.len > 0);

        return result;
    }
};

pub const Faker = struct {
    generator: Generator,

    pub const doc = "A fake data generator that gives the same values for the same seed.";

    pub const docs = .{
        .date = "A date in the range, both ends included.",
        .generate = "The value of a specification such as 'name' or 'integer(1, 9)'.",
        .integer = "A whole number in the range, both ends included.",
        .seed = "Restart the stream from a new seed.",
        .seed_key = "Derive the stream from the seed and a key, so one key gives one value.",
        .unique = "The value of a specification that no earlier unique call returned.",
        .unique_clear = "Forget every value that unique returned.",
    };

    pub fn init(
        fake: *Faker,
        arguments: *const struct { locale: []const u8 = "en_us", seed: u64 = 0 },
    ) error{LocaleUnknown}!void {
        assert(std.unicode.utf8ValidateSlice(arguments.locale));

        const locale = std.meta.stringToEnum(faker.Locale, arguments.locale) orelse
            return error.LocaleUnknown;

        assert(@backingInt(locale) < std.enums.values(faker.Locale).len);

        fake.generator.init(.{ .locale = locale, .seed = arguments.seed });

        assert(fake.generator.base.locale == locale);
        assert(fake.generator.base.seed_value == arguments.seed);
    }

    pub fn generate(
        fake: *Faker,
        arguments: struct { specification: []const u8 },
        diagnostic: *Diagnostic,
    ) (faker.SyntaxError || faker.CapacityError)![]const u8 {
        assert(std.unicode.utf8ValidateSlice(arguments.specification));

        const specification = try specification_parse(arguments.specification, diagnostic);

        fake.generator.reset();

        const result = try fake.generator.generate(specification);

        assert(std.unicode.utf8ValidateSlice(result));

        return result;
    }

    pub fn unique(
        fake: *Faker,
        arguments: struct { specification: []const u8 },
        diagnostic: *Diagnostic,
    ) faker.Error![]const u8 {
        assert(std.unicode.utf8ValidateSlice(arguments.specification));

        const specification = try specification_parse(arguments.specification, diagnostic);

        fake.generator.reset();

        const result = try fake.generator.unique(specification);

        assert(std.unicode.utf8ValidateSlice(result));

        return result;
    }

    pub fn seed(fake: *Faker, arguments: struct { value: u64 }) void {
        assert(std.math.log2_int(u64, arguments.value | 1) < 64);

        fake.generator.seed(arguments.value);

        assert(fake.generator.base.seed_value == arguments.value);
        assert(fake.generator.base.prng.state == arguments.value);
    }

    pub fn seed_key(fake: *Faker, arguments: struct { key: []const u8 }) error{ValueError}!void {
        assert(std.unicode.utf8ValidateSlice(arguments.key));

        if (arguments.key.len > std.math.maxInt(u32)) return error.ValueError;

        const seed_value = fake.generator.base.seed_value;

        fake.generator.seed_key(arguments.key);

        assert(fake.generator.base.seed_value == seed_value);
    }

    pub fn unique_clear(fake: *Faker) void {
        fake.generator.unique_clear();

        assert(fake.generator.base.seen_count == 0);
    }

    pub fn integer(
        fake: *Faker,
        arguments: struct { min: i64, max: i64 },
    ) error{RangeInverted}!i64 {
        if (arguments.min > arguments.max) return error.RangeInverted;

        assert(arguments.min <= arguments.max);

        const result = fake.generator.integer(i64, .{ .min = arguments.min, .max = arguments.max });

        assert(result >= arguments.min);
        assert(result <= arguments.max);

        return result;
    }

    pub fn date(
        fake: *Faker,
        arguments: struct { min: lacuna.Date, max: lacuna.Date },
    ) error{RangeInverted}!lacuna.Date {
        assert(arguments.min.day >= 1);
        assert(arguments.max.day >= 1);

        const range: faker.Date.Range = .{
            .min = date_from(arguments.min),
            .max = date_from(arguments.max),
        };

        assert(range.min.valid());
        assert(range.max.valid());

        if (!range.valid()) return error.RangeInverted;

        const result = fake.generator.date(range);

        assert(result.days() >= range.min.days());
        assert(result.days() <= range.max.days());

        return .{ .year = result.year, .month = result.month, .day = result.day };
    }
};

fn date_from(value: lacuna.Date) faker.Date {
    assert(value.month >= 1);
    assert(value.month <= 12);

    return .{ .year = value.year, .month = value.month, .day = value.day };
}

fn specification_parse(
    text: []const u8,
    diagnostic: *Diagnostic,
) faker.SyntaxError!faker.Specification {
    assert(std.unicode.utf8ValidateSlice(text));

    if (text.len > faker.limits.specification_bytes_max) return error.SpecificationTooLong;

    var position: faker.Position = .{ .column = 0, .line = 0 };

    const result = faker.Specification.parse(text, .{ .diagnostic = &position }) catch |err| {
        assert(position.line > 0);

        diagnostic.print("{d}:{d}: {s}", .{ position.line, position.column, faker.message(err) });
        diagnostic.details = .{ .line = position.line, .column = position.column };

        return err;
    };

    assert(result.check() == null);

    return result;
}
