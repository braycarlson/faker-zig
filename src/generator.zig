const std = @import("std");

const address_module = @import("address.zig");
const calendar_module = @import("calendar.zig");
const color_module = @import("color.zig");
const company_module = @import("company.zig");
const context_module = @import("context.zig");
const date_module = @import("date.zig");
const file_module = @import("file.zig");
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
const specification_module = @import("specification.zig");
const text_module = @import("text.zig");

const assert = std.debug.assert;

const Context = context_module.Context;
const Date = date_module.Date;
const Locale = locale_module.Locale;
const PRNG = prng_module.PRNG;
const Specification = specification_module.Specification;
const Text = text_module.Text;

pub const CapacityError = error{
    SeenExhausted,
    TextExhausted,
};

pub const UniqueError = error{UniqueExhausted};
pub const Error = CapacityError || UniqueError;

pub const Capacity = struct {
    seen_count_max: u32,
    text_bytes_max: u32,
};

pub const Options = struct {
    locale: Locale,
    seed: u64,
};

pub const Storage = struct {
    seen: []u64,
    text: []u8,
};

pub const unique_attempt_count_max: u32 = 1000;

const generator_modules = .{
    address_module,
    calendar_module,
    color_module,
    company_module,
    file_module,
    identifier_module,
    internet_module,
    lorem_module,
    number_module,
    pattern_module,
    payment_module,
    person_module,
    phone_module,
};

pub fn RangeType(comptime T: type) type {
    return struct {
        min: T,
        max: T,
    };
}

pub fn StorageType(comptime capacity: Capacity) type {
    comptime assert(capacity.text_bytes_max > 0);
    comptime assert(capacity.seen_count_max <= @divFloor(std.math.maxInt(u32), 2));

    return struct {
        seen: [2 * capacity.seen_count_max]u64,
        text: [capacity.text_bytes_max]u8,

        const StorageFixed = @This();

        pub fn slices(fixed: *StorageFixed) Storage {
            assert(fixed.seen.len == 2 * capacity.seen_count_max);
            assert(fixed.text.len == capacity.text_bytes_max);

            return .{ .seen = &fixed.seen, .text = &fixed.text };
        }
    };
}

pub const Generator = struct {
    locale: Locale,
    prng: PRNG,
    seed_value: u64,
    seen: []u64,
    seen_count: u32,
    text: Text,

    const Insertion = enum {
        full,
        inserted,
        present,
    };

    pub fn init(storage: *const Storage, options: Options) Generator {
        comptime assert(@sizeOf(@TypeOf(options)) <= 16);
        assert(storage.text.len <= Text.bytes_max);
        assert(storage.seen.len <= std.math.maxInt(u32));

        @memset(storage.seen, 0);

        const result = Generator{
            .locale = options.locale,
            .prng = .{ .state = options.seed },
            .seed_value = options.seed,
            .seen = storage.seen,
            .seen_count = 0,
            .text = .init(storage.text),
        };

        assert(result.text.used == 0);

        return result;
    }

    pub fn seed(generator: *Generator, value: u64) void {
        assert(std.math.log2_int(u64, value | 1) < 64);
        assert(generator.seen_count <= generator.seen.len);

        generator.prng = .{ .state = value };
        generator.seed_value = value;

        assert(generator.prng.state == generator.seed_value);
    }

    pub fn seed_key(generator: *Generator, key: []const u8) void {
        assert(key.len <= Text.bytes_max);
        assert(generator.seen_count <= generator.seen.len);

        generator.prng = .{ .state = std.hash.Wyhash.hash(generator.seed_value, key) };
    }

    pub fn generate(generator: *Generator, specification: Specification) CapacityError![]const u8 {
        assert(specification.check() == null);
        assert(generator.text.used <= generator.text.buffer.len);

        const mark = generator.text.used;
        const state = generator.prng.state;
        const scope = generator.context();

        specification_write(&scope, &specification) catch |err| {
            generator.text.rewind(mark);
            generator.prng.state = state;

            return err;
        };

        const result = generator.text.since(mark);

        assert(std.unicode.utf8ValidateSlice(result));

        return result;
    }

    pub fn unique(generator: *Generator, specification: Specification) Error![]const u8 {
        assert(specification.check() == null);
        assert(generator.seen_count <= @divFloor(generator.seen.len, 2));

        const mark = generator.text.used;
        const state = generator.prng.state;
        errdefer {
            generator.text.rewind(mark);
            generator.prng.state = state;
        }

        const tag: u64 = @backingInt(std.meta.activeTag(specification));

        for (0..unique_attempt_count_max) |_| {
            const value = try generator.generate(specification);
            const hash = std.hash.Wyhash.hash(tag, value);
            const fingerprint = if (hash == 0) 1 else hash;

            switch (generator.seen_insert(fingerprint)) {
                .inserted => return value,
                .present => generator.text.rewind(mark),
                .full => return error.SeenExhausted,
            }
        }

        return error.UniqueExhausted;
    }

    pub fn unique_clear(generator: *Generator) void {
        assert(generator.seen_count <= @divFloor(generator.seen.len, 2));
        assert(generator.seen.len <= std.math.maxInt(u32));

        @memset(generator.seen, 0);
        generator.seen_count = 0;
    }

    pub fn reset(generator: *Generator) void {
        assert(generator.text.used <= generator.text.buffer.len);
        assert(generator.seen_count <= generator.seen.len);

        generator.text.reset();
    }

    pub fn integer(generator: *Generator, comptime T: type, range: RangeType(T)) T {
        comptime assert(@typeInfo(T) == .int);
        comptime assert(@bitSizeOf(T) <= 64);
        assert(range.min <= range.max);

        const span: u64 = @intCast(@as(i128, range.max) - @as(i128, range.min));

        const offset: u64 = if (span == std.math.maxInt(u64))
            generator.prng.next()
        else
            generator.prng.int_inclusive(span);

        const result: T = @intCast(@as(i128, range.min) + offset);

        assert(result >= range.min);
        assert(result <= range.max);

        return result;
    }

    pub fn float(generator: *Generator, comptime T: type, range: RangeType(T)) T {
        comptime assert(@typeInfo(T) == .float);
        assert(std.math.isFinite(range.min));
        assert(std.math.isFinite(range.max));
        assert(range.min <= range.max);

        const fraction = generator.prng.float();
        const span = @as(f64, range.max) - @as(f64, range.min);
        const result: T = @floatCast(@as(f64, range.min) + span * fraction);

        return std.math.clamp(result, range.min, range.max);
    }

    pub fn boolean(generator: *Generator, chance_percent: u8) bool {
        assert(chance_percent <= 100);
        assert(generator.seen_count <= generator.seen.len);

        return generator.prng.chance_percent(chance_percent);
    }

    pub fn pick(generator: *Generator, comptime T: type, items: []const T) T {
        assert(items.len > 0);
        assert(items.len <= std.math.maxInt(u32));

        return items[generator.prng.index(@intCast(items.len))];
    }

    pub fn shuffle(generator: *Generator, comptime T: type, items: []T) void {
        comptime assert(@sizeOf(T) > 0);
        assert(items.len <= std.math.maxInt(u32));

        generator.prng.shuffle(T, items);
    }

    pub fn date(generator: *Generator, range: Date.Range) Date {
        assert(range.valid());
        assert(generator.seen_count <= generator.seen.len);

        return range.pick(&generator.prng);
    }

    fn context(generator: *Generator) Context {
        assert(generator.text.used <= generator.text.buffer.len);
        assert(@backingInt(generator.locale) < std.enums.values(Locale).len);

        return .{
            .corpus = generator.locale.corpus(),
            .prng = &generator.prng,
            .text = &generator.text,
        };
    }

    fn seen_insert(generator: *Generator, fingerprint: u64) Insertion {
        assert(fingerprint != 0);
        assert(generator.seen_count <= @divFloor(generator.seen.len, 2));

        if (generator.seen.len == 0) return .full;

        const slot_count: u64 = generator.seen.len;

        var slot: u64 = @intCast((@as(u128, fingerprint) * slot_count) >> 64);

        assert(slot < slot_count);

        for (0..generator.seen.len) |_| {
            const index: usize = @intCast(slot);
            if (generator.seen[index] == fingerprint) return .present;

            if (generator.seen[index] == 0) {
                if (generator.seen_count >= @divFloor(generator.seen.len, 2)) return .full;

                generator.seen[index] = fingerprint;
                generator.seen_count += 1;

                return .inserted;
            }

            slot = if (slot + 1 == slot_count) 0 else slot + 1;
        }

        unreachable;
    }
};

pub fn GeneratorType(comptime capacity: Capacity) type {
    comptime assert(capacity.text_bytes_max > 0);
    comptime assert(capacity.seen_count_max <= @divFloor(std.math.maxInt(u32), 2));

    return struct {
        base: Generator,
        storage: StorageType(capacity),

        const Fixed = @This();

        pub fn init(fixed: *Fixed, options: Options) void {
            comptime assert(@sizeOf(@TypeOf(options)) <= 16);
            assert(fixed.storage.text.len == capacity.text_bytes_max);

            fixed.base = .init(&fixed.storage.slices(), options);
        }

        pub fn seed(fixed: *Fixed, value: u64) void {
            assert(std.math.log2_int(u64, value | 1) < 64);
            assert(fixed.base.text.buffer.ptr == &fixed.storage.text);

            fixed.base.seed(value);
        }

        pub fn seed_key(fixed: *Fixed, key: []const u8) void {
            assert(key.len <= Text.bytes_max);
            assert(fixed.base.text.buffer.ptr == &fixed.storage.text);

            fixed.base.seed_key(key);
        }

        pub fn generate(fixed: *Fixed, specification: Specification) CapacityError![]const u8 {
            assert(specification.check() == null);
            assert(fixed.base.text.buffer.ptr == &fixed.storage.text);

            return fixed.base.generate(specification);
        }

        pub fn unique(fixed: *Fixed, specification: Specification) Error![]const u8 {
            assert(specification.check() == null);
            assert(fixed.base.text.buffer.ptr == &fixed.storage.text);

            return fixed.base.unique(specification);
        }

        pub fn unique_clear(fixed: *Fixed) void {
            assert(fixed.base.seen.len == 2 * capacity.seen_count_max);

            fixed.base.unique_clear();
        }

        pub fn reset(fixed: *Fixed) void {
            assert(fixed.base.text.buffer.ptr == &fixed.storage.text);

            fixed.base.reset();
        }

        pub fn integer(fixed: *Fixed, comptime T: type, range: RangeType(T)) T {
            assert(range.min <= range.max);

            return fixed.base.integer(T, range);
        }

        pub fn float(fixed: *Fixed, comptime T: type, range: RangeType(T)) T {
            assert(range.min <= range.max);

            return fixed.base.float(T, range);
        }

        pub fn boolean(fixed: *Fixed, chance_percent: u8) bool {
            assert(chance_percent <= 100);

            return fixed.base.boolean(chance_percent);
        }

        pub fn pick(fixed: *Fixed, comptime T: type, items: []const T) T {
            assert(items.len > 0);

            return fixed.base.pick(T, items);
        }

        pub fn shuffle(fixed: *Fixed, comptime T: type, items: []T) void {
            assert(items.len <= std.math.maxInt(u32));

            fixed.base.shuffle(T, items);
        }

        pub fn date(fixed: *Fixed, range: Date.Range) Date {
            assert(range.valid());

            return fixed.base.date(range);
        }
    };
}

fn specification_write(
    context: *const Context,
    specification: *const Specification,
) Text.Error!void {
    assert(specification.check() == null);
    assert(context.text.used <= context.text.buffer.len);

    switch (specification.*) {
        .template => |payload| try template_write(context, &payload),
        else => try value_write(context, specification),
    }
}

fn template_write(context: *const Context, payload: *const Specification.Template) Text.Error!void {
    assert(payload.check() == null);
    assert(context.text.used <= context.text.buffer.len);

    var cursor: u32 = 0;

    for (0..payload.text.len + 1) |_| {
        const piece = specification_module.template_piece_next(payload.text, &cursor) catch {
            @panic("a template is malformed; build it with Specification.parse or faker.template");
        };

        switch (piece) {
            .end => return,
            .literal => |literal| try context.write(literal),
            .token => |token| {
                const value = specification_module.token_parse(token.text) catch {
                    @panic("a template token is malformed; build it with Specification.parse");
                };

                try value_write(context, &value);
            },
        }
    }

    unreachable;
}

fn value_write(context: *const Context, specification: *const Specification) Text.Error!void {
    assert(specification.check() == null);
    assert(specification.* != .template);

    switch (specification.*) {
        .template => unreachable,
        inline else => |payload, tag| {
            const module = comptime module_of(@tagName(tag));
            const function = @field(module, @tagName(tag));

            if (@TypeOf(payload) == void) {
                try function(context);
            } else {
                try function(context, payload);
            }
        },
    }
}

pub fn module_of(comptime name: []const u8) type {
    comptime assert(name.len > 0);
    comptime assert(@typeInfo(@TypeOf(generator_modules)).@"struct".is_tuple);

    @setEvalBranchQuota(1 << 16);

    var found: ?type = null;

    for (generator_modules) |module| {
        if (@hasDecl(module, name)) {
            if (found != null) @compileError("two modules generate " ++ name);

            found = module;
        }
    }

    return found orelse @compileError("no module generates " ++ name);
}

comptime {
    @setEvalBranchQuota(1 << 20);

    for (@typeInfo(Specification).@"union".field_names) |name| {
        if (!std.mem.eql(u8, name, "template")) _ = module_of(name);
    }
}

const testing = std.testing;

const test_range = Date.Range{
    .min = .{ .year = 1960, .month = 1, .day = 1 },
    .max = .{ .year = 2025, .month = 12, .day = 31 },
};

const TestGenerator = GeneratorType(.{ .seen_count_max = 4096, .text_bytes_max = 64 * 1024 });

fn test_specification(comptime tag: Specification.Tag) Specification {
    comptime assert(@backingInt(tag) < specification_module.tag_count);

    const Payload = @FieldType(Specification, @tagName(tag));
    if (Payload == void) return @unionInit(Specification, @tagName(tag), {});
    if (Payload == Date.Range) return @unionInit(Specification, @tagName(tag), test_range);

    const payload: Payload = switch (tag) {
        .bothify => .{ .pattern = "??-##" },
        .element => .{ .choices = "red|green|blue" },
        .hexify => .{ .pattern = "^^^^" },
        .lexify => .{ .pattern = "????" },
        .numerify => .{ .pattern = "EMP-####" },
        .template => .{ .text = "{{given_name}}.{{family_name}}@example.test" },
        else => .{},
    };

    return @unionInit(Specification, @tagName(tag), payload);
}

test "every specification writes valid UTF-8 under every locale" {
    const fixed = try testing.allocator.create(TestGenerator);
    defer testing.allocator.destroy(fixed);

    for (std.enums.values(Locale)) |locale| {
        fixed.init(.{ .locale = locale, .seed = 0x5eed });

        inline for (comptime std.enums.values(Specification.Tag)) |tag| {
            const specification = test_specification(tag);

            for (0..64) |_| {
                const value = try fixed.generate(specification);

                try testing.expect(std.unicode.utf8ValidateSlice(value));
                try testing.expect(value.len > 0);
            }

            fixed.reset();
        }
    }
}

test "the same seed gives the same values and another seed gives others" {
    const first = try testing.allocator.create(TestGenerator);
    defer testing.allocator.destroy(first);

    const second = try testing.allocator.create(TestGenerator);
    defer testing.allocator.destroy(second);

    first.init(.{ .locale = .en_ca, .seed = 7 });
    second.init(.{ .locale = .en_ca, .seed = 7 });

    var differences: u32 = 0;

    inline for (comptime std.enums.values(Specification.Tag)) |tag| {
        const specification = test_specification(tag);
        const left = try first.generate(specification);
        const right = try second.generate(specification);

        try testing.expectEqualStrings(left, right);
    }

    second.seed(8);

    inline for (comptime std.enums.values(Specification.Tag)) |tag| {
        const specification = test_specification(tag);
        const left = try first.generate(specification);
        const right = try second.generate(specification);

        if (!std.mem.eql(u8, left, right)) differences += 1;
    }

    try testing.expect(differences > 100);
}

test "a failed generate leaves the text and the stream as they were" {
    var seen: [0]u64 = .{};
    var text: [24]u8 = undefined;
    var replay_text: [24]u8 = undefined;

    const options = Options{ .locale = .en_us, .seed = 11 };
    const digits = Specification{ .numerify = .{ .pattern = "##########" } };
    const short = Specification{ .numerify = .{ .pattern = "####" } };

    var generator: Generator = .init(&.{ .seen = &seen, .text = &text }, options);

    _ = try generator.generate(digits);

    const refused = generator.generate(.{ .text = .{ .character_count_max = 200 } });

    try testing.expectError(error.TextExhausted, refused);
    try testing.expectEqual(@as(u32, 10), generator.text.used);

    const after = try generator.generate(short);

    var replay: Generator = .init(&.{ .seen = &seen, .text = &replay_text }, options);

    _ = try replay.generate(digits);

    const expected = try replay.generate(short);

    try testing.expectEqualStrings(expected, after);
}

test "unique returns each value once and reports when none are left" {
    const fixed = try testing.allocator.create(TestGenerator);
    defer testing.allocator.destroy(fixed);

    fixed.init(.{ .locale = .en_us, .seed = 13 });

    const first = try fixed.unique(.am_pm);
    const second = try fixed.unique(.am_pm);

    try testing.expect(!std.mem.eql(u8, first, second));
    try testing.expectError(error.UniqueExhausted, fixed.unique(.am_pm));

    fixed.unique_clear();

    _ = try fixed.unique(.am_pm);

    var emails: [2000][]const u8 = undefined;

    for (&emails) |*email| email.* = try fixed.unique(.email_free);

    std.mem.sort([]const u8, &emails, {}, test_less);

    for (emails[1..], emails[0 .. emails.len - 1]) |current, previous| {
        try testing.expect(!std.mem.eql(u8, current, previous));
    }
}

fn test_less(_: void, left: []const u8, right: []const u8) bool {
    assert(left.len > 0);
    assert(right.len > 0);

    return std.mem.lessThan(u8, left, right);
}

test "the seen set refuses a value past its capacity" {
    var seen: [4]u64 = undefined;
    var text: [256]u8 = undefined;

    var generator: Generator = .init(&.{ .seen = &seen, .text = &text }, .{
        .locale = .en_us,
        .seed = 17,
    });

    _ = try generator.unique(.uuid4);
    _ = try generator.unique(.uuid4);

    const used = generator.text.used;

    try testing.expectError(error.SeenExhausted, generator.unique(.uuid4));
    try testing.expectEqual(used, generator.text.used);

    var none: [0]u64 = .{};

    var empty: Generator = .init(&.{ .seen = &none, .text = &text }, .{
        .locale = .en_us,
        .seed = 1,
    });

    try testing.expectError(error.SeenExhausted, empty.unique(.uuid4));
}

test "the seen set agrees with a linear scan of every fingerprint inserted" {
    var seen: [64]u64 = undefined;
    var text: [256]u8 = undefined;
    var inserted: [32]u64 = undefined;
    var prng = PRNG{ .state = 23 };

    for (0..256) |_| {
        var generator: Generator = .init(&.{ .seen = &seen, .text = &text }, .{
            .locale = .en_us,
            .seed = 1,
        });

        var inserted_count: u32 = 0;

        for (0..128) |_| {
            const fingerprint = (prng.next() & 0xf800_0000_0000_0002) | 1;
            const known = std.mem.findScalar(u64, inserted[0..inserted_count], fingerprint) != null;
            const insertion = generator.seen_insert(fingerprint);

            if (known) {
                try testing.expectEqual(Generator.Insertion.present, insertion);
            } else if (inserted_count == inserted.len) {
                try testing.expectEqual(Generator.Insertion.full, insertion);
            } else {
                try testing.expectEqual(Generator.Insertion.inserted, insertion);

                inserted[inserted_count] = fingerprint;
                inserted_count += 1;
            }
        }

        try testing.expectEqual(inserted_count, generator.seen_count);
    }
}

test "a keyed seed maps the same key to the same value" {
    const fixed = try testing.allocator.create(TestGenerator);
    defer testing.allocator.destroy(fixed);

    fixed.init(.{ .locale = .en_ca, .seed = 19 });

    fixed.seed_key("grace.hopper@navy.mil");

    const first = try fixed.generate(.name);

    fixed.seed_key("alan.turing@example.org");
    _ = try fixed.generate(.name);

    fixed.seed_key("grace.hopper@navy.mil");

    const again = try fixed.generate(.name);

    try testing.expectEqualStrings(first, again);
}

test "a template renders its literals and each token in order" {
    const fixed = try testing.allocator.create(TestGenerator);
    defer testing.allocator.destroy(fixed);

    fixed.init(.{ .locale = .en_us, .seed = 23 });

    const specification = specification_module.template("EMP-{{numerify('####')}}-{{am_pm}}!");

    for (0..200) |_| {
        const value = try fixed.generate(specification);

        try testing.expect(std.mem.startsWith(u8, value, "EMP-"));
        try testing.expect(std.mem.endsWith(u8, value, "M!"));
        try testing.expectEqual(@as(usize, 12), value.len);
    }
}

test "the typed helpers stay inside their ranges" {
    const fixed = try testing.allocator.create(TestGenerator);
    defer testing.allocator.destroy(fixed);

    fixed.init(.{ .locale = .en_us, .seed = 29 });

    const widest = RangeType(i64){ .min = std.math.minInt(i64), .max = std.math.maxInt(i64) };

    for (0..1000) |_| {
        const narrow = fixed.integer(u16, .{ .min = 10, .max = 12 });

        try testing.expect(narrow >= 10);
        try testing.expect(narrow <= 12);

        const small = fixed.integer(i8, .{ .min = -128, .max = 127 });
        const wide = fixed.integer(i64, widest);

        try testing.expect(small >= -128);
        try testing.expect(wide >= widest.min);

        const ratio = fixed.float(f32, .{ .min = -1.0, .max = 1.0 });

        try testing.expect(ratio >= -1.0);
        try testing.expect(ratio <= 1.0);

        const day = fixed.date(test_range);

        try testing.expect(day.days() >= test_range.min.days());
        try testing.expect(day.days() <= test_range.max.days());
    }

    const colours = [_][]const u8{ "red", "green", "blue" };
    const colour = fixed.pick([]const u8, &colours);

    try testing.expect(colour.len >= 3);
    try testing.expect(fixed.boolean(100));
    try testing.expect(!fixed.boolean(0));
}

test GeneratorType {
    const Faker = GeneratorType(.{ .seen_count_max = 1024, .text_bytes_max = 4096 });
    const fake = try testing.allocator.create(Faker);
    defer testing.allocator.destroy(fake);

    fake.init(.{ .locale = .en_ca, .seed = 42 });

    const name = try fake.generate(.name);
    const email = try fake.unique(.email);
    const salary = try fake.generate(.{ .integer = .{ .min = 50_000, .max = 150_000 } });

    try testing.expect(name.len > 0);
    try testing.expect(std.mem.findScalar(u8, email, '@') != null);
    try testing.expect(salary.len >= 5);

    fake.reset();
}

test Generator {
    var seen: [256]u64 = undefined;
    var text: [4096]u8 = undefined;

    const storage = Storage{ .seen = &seen, .text = &text };

    var generator: Generator = .init(&storage, .{ .locale = .en_us, .seed = 42 });

    const city = try generator.generate(.city);
    const postcode = try generator.generate(.postcode);

    try testing.expect(city.len > 0);
    try testing.expectEqual(@as(usize, 5), postcode.len);
}
