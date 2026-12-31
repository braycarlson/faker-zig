const std = @import("std");

const date_module = @import("date.zig");

const assert = std.debug.assert;

const Date = date_module.Date;

pub const SyntaxError = error{
    ArgumentDuplicate,
    ArgumentExtra,
    ArgumentInvalid,
    ArgumentMissing,
    ArgumentOrder,
    ArgumentUnknown,
    BoundExceeded,
    NameMissing,
    NameUnknown,
    ParenthesisUnclosed,
    RangeEmpty,
    RangeInverted,
    SpecificationTooLong,
    StringUnclosed,
    TemplateNested,
    TemplateUnclosed,
    TextTrailing,
};

pub const Position = struct {
    column: u32,
    line: u32,
};

pub const ParseOptions = struct {
    diagnostic: ?*Position = null,
};

pub const argument_count_max: u32 = 8;
pub const character_count_max: u32 = 1 << 16;
pub const character_count_min: u32 = 5;
pub const count_max: u32 = 1024;
pub const decimal_units_max: u64 = 1 << 53;
pub const depth_max: u8 = 16;
pub const length_max: u32 = 4096;
pub const scale_max: u8 = 9;
pub const bytes_max: u32 = 4096;
pub const letters_ascii = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ";

comptime {
    assert(argument_count_max >= 5);
    assert(character_count_min < character_count_max);
    assert(std.math.pow(u64, 10, scale_max) < decimal_units_max);
}

pub const Specification = union(enum) {
    address,
    address_secondary,
    am_pm,
    boolean: Boolean,
    bothify: Bothify,
    building_number,
    buzzwords,
    catch_phrase,
    century,
    city,
    city_prefix,
    city_suffix,
    color_hex,
    color_hex_safe,
    color_name,
    color_name_safe,
    color_rgb,
    color_rgb_css,
    company,
    company_suffix,
    country,
    country_calling_code,
    country_code,
    country_code_alpha3,
    credit_card_expiry: Date.Range,
    credit_card_number,
    credit_card_provider,
    credit_card_security_code,
    currency_code,
    currency_name,
    date: Date.Range,
    date_time: Date.Range,
    day_of_month,
    day_of_week,
    decimal: Decimal,
    domain_name,
    domain_word,
    ean13,
    ean8,
    element: Element,
    email,
    email_company,
    email_free,
    family_name,
    file_extension,
    file_name,
    file_path: FilePath,
    given_name,
    given_name_female,
    given_name_male,
    given_name_nonbinary,
    hexify: Hexify,
    hostname,
    http_method,
    http_status_code,
    integer: Integer,
    ipv4,
    ipv4_private,
    ipv4_public,
    ipv6,
    isbn10,
    isbn13,
    iso8601: Date.Range,
    job,
    language_name,
    latitude,
    lexify: Lexify,
    license_plate,
    longitude,
    mac_address,
    md5,
    mime_type,
    month,
    month_name,
    msisdn,
    name,
    name_female,
    name_male,
    name_nonbinary,
    name_prefix,
    name_prefix_female,
    name_prefix_male,
    name_prefix_nonbinary,
    name_suffix,
    name_suffix_female,
    name_suffix_male,
    name_suffix_nonbinary,
    numerify: Numerify,
    paragraph: Paragraph,
    paragraphs: Count,
    password: Password,
    phone_number,
    port_number,
    postcode,
    price_tag,
    province,
    province_code,
    sentence: Sentence,
    sentences: Count,
    sha1,
    sha256,
    slug,
    ssn,
    state,
    state_code,
    street_address,
    street_name,
    street_suffix,
    string: Length,
    template: Template,
    text: Text,
    time,
    timezone,
    top_level_domain,
    unix_time: Date.Range,
    uri,
    url,
    user_name,
    uuid4,
    vin,
    word,
    words: Count,

    pub const Tag = std.meta.Tag(Specification);

    pub const Problem = struct {
        field: []const u8,
        reason: SyntaxError,
    };

    pub const Boolean = struct {
        chance_percent: u8 = 50,

        pub fn check(boolean: *const Boolean) ?Problem {
            assert(@sizeOf(Boolean) == 1);
            assert(boolean.chance_percent <= 0xff);

            if (boolean.chance_percent > 100) return problem("chance_percent", error.BoundExceeded);
            return null;
        }
    };

    pub const Bothify = struct {
        pattern: []const u8,
        letters: []const u8 = letters_ascii,

        pub fn check(bothify: *const Bothify) ?Problem {
            assert(bothify.pattern.len <= std.math.maxInt(u32));
            assert(bothify.letters.len <= std.math.maxInt(u32));

            if (!text_valid(bothify.pattern)) return problem("pattern", error.BoundExceeded);
            if (!letters_valid(bothify.letters)) return problem("letters", error.ArgumentInvalid);
            return null;
        }
    };

    pub const Count = struct {
        count: u32 = 3,

        pub fn check(payload: *const Count) ?Problem {
            assert(@sizeOf(Count) == 4);
            assert(count_max > 0);

            if (payload.count > count_max) return problem("count", error.BoundExceeded);
            return null;
        }
    };

    pub const Decimal = struct {
        min: f64 = 0,
        max: f64 = 9999,
        scale: u8 = 2,

        pub fn check(decimal: *const Decimal) ?Problem {
            assert(scale_max < 20);
            assert(decimal_units_max > 0);

            if (decimal.scale > scale_max) return problem("scale", error.BoundExceeded);

            const magnitude_max = decimal_magnitude_max(decimal.scale);

            if (!std.math.isFinite(decimal.min)) return problem("min", error.ArgumentInvalid);
            if (!std.math.isFinite(decimal.max)) return problem("max", error.ArgumentInvalid);
            if (@abs(decimal.min) > magnitude_max) return problem("min", error.BoundExceeded);
            if (@abs(decimal.max) > magnitude_max) return problem("max", error.BoundExceeded);
            if (decimal.min > decimal.max) return problem("max", error.RangeInverted);

            const bounds = decimal.units();
            if (bounds.min > bounds.max) return problem("max", error.RangeEmpty);
            return null;
        }

        pub fn units(decimal: *const Decimal) struct { max: i64, min: i64 } {
            assert(decimal.scale <= scale_max);
            assert(decimal.min <= decimal.max);

            const factor: f64 = @floatFromInt(std.math.pow(u64, 10, decimal.scale));
            const min: i64 = @intFromFloat(@ceil(decimal.min * factor));
            const max: i64 = @intFromFloat(@floor(decimal.max * factor));

            return .{ .max = max, .min = min };
        }
    };

    pub const Element = struct {
        choices: []const u8,
        separator: []const u8 = "|",

        pub fn check(element: *const Element) ?Problem {
            assert(element.choices.len <= std.math.maxInt(u32));
            assert(element.separator.len <= std.math.maxInt(u32));

            if (!text_valid(element.choices)) return problem("choices", error.BoundExceeded);
            if (element.separator.len != 1) return problem("separator", error.ArgumentInvalid);
            if (element.separator[0] >= 0x80) return problem("separator", error.ArgumentInvalid);
            return null;
        }
    };

    pub const FilePath = struct {
        depth: u8 = 1,

        pub fn check(file_path: *const FilePath) ?Problem {
            assert(@sizeOf(FilePath) == 1);
            assert(depth_max > 0);

            if (file_path.depth > depth_max) return problem("depth", error.BoundExceeded);
            return null;
        }
    };

    pub const Hexify = struct {
        pattern: []const u8,
        upper: bool = false,

        pub fn check(hexify: *const Hexify) ?Problem {
            assert(hexify.pattern.len <= std.math.maxInt(u32));
            assert(@intFromBool(hexify.upper) <= 1);

            if (!text_valid(hexify.pattern)) return problem("pattern", error.BoundExceeded);
            return null;
        }
    };

    pub const Integer = struct {
        min: i64 = 0,
        max: i64 = 9999,

        pub fn check(integer: *const Integer) ?Problem {
            assert(@sizeOf(Integer) == 16);
            assert(integer.min >= std.math.minInt(i64));

            if (integer.min > integer.max) return problem("max", error.RangeInverted);
            return null;
        }
    };

    pub const Length = struct {
        length: u32 = 20,

        pub fn check(payload: *const Length) ?Problem {
            assert(@sizeOf(Length) == 4);
            assert(length_max > 0);

            if (payload.length > length_max) return problem("length", error.BoundExceeded);
            return null;
        }
    };

    pub const Lexify = struct {
        pattern: []const u8,
        letters: []const u8 = letters_ascii,

        pub fn check(lexify: *const Lexify) ?Problem {
            assert(lexify.pattern.len <= std.math.maxInt(u32));
            assert(lexify.letters.len <= std.math.maxInt(u32));

            if (!text_valid(lexify.pattern)) return problem("pattern", error.BoundExceeded);
            if (!letters_valid(lexify.letters)) return problem("letters", error.ArgumentInvalid);
            return null;
        }
    };

    pub const Numerify = struct {
        pattern: []const u8,

        pub fn check(numerify: *const Numerify) ?Problem {
            assert(numerify.pattern.len <= std.math.maxInt(u32));
            assert(bytes_max > 0);

            if (!text_valid(numerify.pattern)) return problem("pattern", error.BoundExceeded);
            return null;
        }
    };

    pub const Paragraph = struct {
        sentence_count: u32 = 3,
        variable: bool = true,

        pub fn check(paragraph: *const Paragraph) ?Problem {
            assert(@intFromBool(paragraph.variable) <= 1);
            assert(count_max > 0);

            if (paragraph.sentence_count > count_max) {
                return problem("sentence_count", error.BoundExceeded);
            }

            return null;
        }
    };

    pub const Password = struct {
        length: u32 = 10,
        special: bool = true,
        digits: bool = true,
        upper: bool = true,
        lower: bool = true,

        pub fn check(password: *const Password) ?Problem {
            assert(length_max > 0);
            assert(password.category_count() <= 4);

            if (password.length > length_max) return problem("length", error.BoundExceeded);
            if (password.category_count() == 0) return problem("lower", error.ArgumentInvalid);

            if (password.length < password.category_count()) {
                return problem("length", error.BoundExceeded);
            }

            return null;
        }

        pub fn category_count(password: *const Password) u32 {
            assert(@sizeOf(Password) <= 8);
            assert(password.length <= std.math.maxInt(u32));

            var result: u32 = 0;

            result += @intFromBool(password.special);
            result += @intFromBool(password.digits);
            result += @intFromBool(password.upper);
            result += @intFromBool(password.lower);

            assert(result <= 4);

            return result;
        }
    };

    pub const Sentence = struct {
        word_count: u32 = 6,
        variable: bool = true,

        pub fn check(sentence: *const Sentence) ?Problem {
            assert(@intFromBool(sentence.variable) <= 1);
            assert(count_max > 0);

            if (sentence.word_count > count_max) return problem("word_count", error.BoundExceeded);
            return null;
        }
    };

    pub const Template = struct {
        text: []const u8,

        pub fn check(template_payload: *const Template) ?Problem {
            assert(template_payload.text.len <= std.math.maxInt(u32));
            assert(bytes_max > 0);

            if (!text_valid(template_payload.text)) return problem("text", error.BoundExceeded);
            return null;
        }
    };

    pub const Text = struct {
        character_count_max: u32 = 200,

        pub fn check(text: *const Text) ?Problem {
            assert(@sizeOf(Text) == 4);
            assert(character_count_min > 0);

            if (text.character_count_max < character_count_min) {
                return problem("character_count_max", error.BoundExceeded);
            }

            if (text.character_count_max > character_count_max) {
                return problem("character_count_max", error.BoundExceeded);
            }

            return null;
        }
    };

    pub fn check(specification: *const Specification) ?Problem {
        assert(@typeInfo(Specification).@"union".field_names.len > 0);
        assert(@backingInt(std.meta.activeTag(specification.*)) < tag_count);

        switch (specification.*) {
            inline else => |*payload| {
                const Payload = @TypeOf(payload.*);
                if (Payload == void) return null;
                if (Payload == Date.Range) return range_check(payload);
                return payload.check();
            },
        }
    }

    pub fn parse(source: []const u8, options: ParseOptions) SyntaxError!Specification {
        comptime assert(@sizeOf(@TypeOf(options)) <= 16);
        assert(source.len <= std.math.maxInt(u32));

        var parser: Parser = .{ .failure = 0, .offset = 0, .source = source };

        const result = parser.specification_read() catch |err| {
            if (options.diagnostic) |diagnostic| {
                diagnostic.* = position_of(source, parser.failure);
            }

            return err;
        };

        assert(result.check() == null);

        return result;
    }

    pub fn format(
        specification: *const Specification,
        writer: *std.Io.Writer,
    ) std.Io.Writer.Error!void {
        assert(specification.check() == null);
        assert(writer.end <= writer.buffer.len);

        switch (specification.*) {
            inline else => |payload, tag| {
                try writer.writeAll(@tagName(tag));

                if (@TypeOf(payload) != void) {
                    try payload_format(@TypeOf(payload), &payload, writer);
                }
            },
        }
    }
};

pub const tag_count: u32 = @typeInfo(Specification).@"union".field_names.len;

pub fn template(comptime text: []const u8) Specification {
    comptime assert(text.len <= bytes_max);
    comptime template_check_comptime(text);

    return .{ .template = .{ .text = text } };
}

fn template_check_comptime(comptime text: []const u8) void {
    comptime assert(text.len <= bytes_max);
    comptime assert(std.unicode.utf8ValidateSlice(text));

    @setEvalBranchQuota(1 << 24);

    var parser: Parser = .{ .failure = 0, .offset = 0, .source = text };

    parser.template_check(text, 0) catch |err| {
        const position = position_of(text, parser.failure);

        @compileError(std.fmt.comptimePrint("the template is invalid at column {d}: {t}", .{
            position.column,
            err,
        }));
    };
}

pub fn token_parse(text: []const u8) SyntaxError!Specification {
    assert(text.len <= bytes_max);
    assert(std.unicode.utf8ValidateSlice(text));

    var parser: Parser = .{ .failure = 0, .offset = 0, .source = text };

    const result = try parser.token_read();

    assert(result != .template);

    return result;
}

pub const TemplatePiece = union(enum) {
    end,
    literal: []const u8,
    token: Token,

    pub const Token = struct {
        offset: u32,
        text: []const u8,
    };
};

pub fn template_piece_next(text: []const u8, cursor: *u32) SyntaxError!TemplatePiece {
    assert(cursor.* <= text.len);
    assert(text.len <= bytes_max);

    if (cursor.* == text.len) return .end;

    const open = std.mem.findPos(u8, text, cursor.*, "{{") orelse text.len;

    if (open > cursor.*) {
        const literal = text[cursor.*..open];

        cursor.* = @intCast(open);

        return .{ .literal = literal };
    }

    const start: u32 = @intCast(open + 2);
    const close = token_close(text, start) orelse return error.TemplateUnclosed;

    cursor.* = close + 2;

    assert(cursor.* <= text.len);

    return .{ .token = .{ .offset = start, .text = text[start..close] } };
}

fn token_close(text: []const u8, start: u32) ?u32 {
    assert(start <= text.len);
    assert(text.len <= bytes_max);

    var quote: u8 = 0;
    var cursor = start;

    for (0..text.len + 1) |_| {
        if (cursor + 1 >= text.len) return null;

        const byte = text[cursor];

        if (quote == 0) {
            if (byte == '}') {
                if (text[cursor + 1] == '}') return cursor;
            }

            if (std.mem.findScalar(u8, "\"'", byte) != null) quote = byte;
        } else {
            if (byte == quote) quote = 0;
        }

        cursor += 1;
    }

    unreachable;
}

const Value = union(enum) {
    boolean: bool,
    number: []const u8,
    string: []const u8,
};

const Argument = struct {
    key: []const u8,
    offset: u32,
    start: u32,
    value: Value,
};

const Arguments = struct {
    count: u32,
    items: [argument_count_max]Argument,

    fn slice(arguments: *const Arguments) []const Argument {
        assert(arguments.count <= argument_count_max);
        assert(arguments.items.len == argument_count_max);

        return arguments.items[0..arguments.count];
    }
};

const Head = struct {
    arguments: Arguments,
    name_offset: u32,
    tag: Specification.Tag,
};

const Parser = struct {
    failure: u32,
    offset: u32,
    source: []const u8,

    fn fail(parser: *Parser, offset: u32, err: SyntaxError) SyntaxError {
        assert(offset <= parser.source.len);
        assert(@errorName(err).len > 0);

        parser.failure = offset;

        return err;
    }

    fn specification_read(parser: *Parser) SyntaxError!Specification {
        assert(parser.offset == 0);
        assert(parser.source.len <= std.math.maxInt(u32));

        var head: Head = undefined;

        try parser.head_read(&head);

        if (head.tag == .template) return parser.template_build(&head);
        return parser.plain_build(&head);
    }

    fn token_read(parser: *Parser) SyntaxError!Specification {
        assert(parser.offset == 0);
        assert(parser.source.len <= bytes_max);

        var head: Head = undefined;

        try parser.head_read(&head);

        return parser.plain_build(&head);
    }

    fn head_read(parser: *Parser, head: *Head) SyntaxError!void {
        assert(parser.offset == 0);
        assert(parser.source.len <= std.math.maxInt(u32));

        if (parser.source.len > bytes_max) {
            return parser.fail(0, error.SpecificationTooLong);
        }

        parser.blank_skip();

        const name_offset = parser.offset;
        const name = parser.name_read();
        if (name.len == 0) return parser.fail(name_offset, error.NameMissing);

        const tag = std.meta.stringToEnum(Specification.Tag, name) orelse {
            return parser.fail(name_offset, error.NameUnknown);
        };

        head.arguments.count = 0;
        head.name_offset = name_offset;
        head.tag = tag;

        parser.blank_skip();

        if (parser.peek() == '(') try parser.arguments_read(&head.arguments);

        parser.blank_skip();

        if (parser.offset < parser.source.len) {
            return parser.fail(parser.offset, error.TextTrailing);
        }
    }

    fn plain_build(parser: *Parser, head: *const Head) SyntaxError!Specification {
        assert(head.arguments.count <= argument_count_max);
        assert(head.name_offset < parser.source.len);

        switch (head.tag) {
            .template => return parser.fail(head.name_offset, error.TemplateNested),
            inline else => |known| {
                const Payload = @FieldType(Specification, @tagName(known));
                const arguments = &head.arguments;
                const payload = try parser.payload_build(Payload, arguments, head.name_offset);

                return @unionInit(Specification, @tagName(known), payload);
            },
        }
    }

    fn template_build(parser: *Parser, head: *const Head) SyntaxError!Specification {
        assert(head.tag == .template);
        assert(head.name_offset < parser.source.len);

        const Template = Specification.Template;
        const payload = try parser.payload_build(Template, &head.arguments, head.name_offset);
        const text_offset = head.arguments.items[0].offset + 1;

        try parser.template_check(payload.text, text_offset);

        return .{ .template = payload };
    }

    fn template_check(parser: *Parser, text: []const u8, text_offset: u32) SyntaxError!void {
        assert(text.len <= bytes_max);
        assert(text_offset <= parser.source.len);

        var cursor: u32 = 0;

        for (0..text.len + 1) |_| {
            const piece = template_piece_next(text, &cursor) catch |err| {
                return parser.fail(text_offset + cursor, err);
            };

            switch (piece) {
                .end => return,
                .literal => {},
                .token => |token| {
                    var inner: Parser = .{ .failure = 0, .offset = 0, .source = token.text };

                    _ = inner.token_read() catch |err| {
                        return parser.fail(text_offset + token.offset + inner.failure, err);
                    };
                },
            }
        }

        unreachable;
    }

    fn payload_build(
        parser: *Parser,
        comptime Payload: type,
        arguments: *const Arguments,
        name_offset: u32,
    ) SyntaxError!Payload {
        assert(arguments.count <= argument_count_max);
        assert(name_offset < parser.source.len);

        if (Payload == void) {
            if (arguments.count > 0) {
                return parser.fail(arguments.items[0].offset, error.ArgumentExtra);
            }

            return {};
        }

        const information = @typeInfo(Payload).@"struct";
        const field_count = information.field_names.len;

        if (arguments.count > field_count) {
            return parser.fail(arguments.items[field_count].offset, error.ArgumentExtra);
        }

        var assigned: [field_count]?u32 = @splat(null);

        for (arguments.slice(), 0..) |*argument, position| {
            const index = try parser.field_index(Payload, argument, @intCast(position));

            if (assigned[index] != null) {
                return parser.fail(argument.start, error.ArgumentDuplicate);
            }

            assigned[index] = @intCast(position);
        }

        const payload = try parser.payload_fill(Payload, arguments, &assigned, name_offset);
        const found_problem = if (Payload == Date.Range) range_check(&payload) else payload.check();

        if (found_problem) |found| {
            const offset = problem_offset(Payload, arguments, &assigned, found.field) orelse
                name_offset;

            return parser.fail(offset, found.reason);
        }

        return payload;
    }

    fn payload_fill(
        parser: *Parser,
        comptime Payload: type,
        arguments: *const Arguments,
        assigned: []const ?u32,
        name_offset: u32,
    ) SyntaxError!Payload {
        assert(arguments.count <= argument_count_max);
        assert(assigned.len == @typeInfo(Payload).@"struct".field_names.len);
        assert(name_offset < parser.source.len);

        const information = @typeInfo(Payload).@"struct";

        var payload: Payload = undefined;

        inline for (information.field_names, information.field_types, 0..) |name, Field, index| {
            if (assigned[index]) |position| {
                const argument = &arguments.items[position];

                @field(payload, name) = try parser.value_convert(Field, argument);
            } else if (information.field_attrs[index].defaultValue(Field)) |default| {
                @field(payload, name) = default;
            } else {
                return parser.fail(name_offset, error.ArgumentMissing);
            }
        }

        return payload;
    }

    fn field_index(
        parser: *Parser,
        comptime Payload: type,
        argument: *const Argument,
        position: u32,
    ) SyntaxError!u32 {
        assert(position < argument_count_max);
        assert(argument.offset < parser.source.len);

        if (argument.key.len == 0) return position;

        const information = @typeInfo(Payload).@"struct";

        inline for (information.field_names, 0..) |name, index| {
            if (std.mem.eql(u8, name, argument.key)) return index;
        }

        return parser.fail(argument.start, error.ArgumentUnknown);
    }

    fn value_convert(
        parser: *Parser,
        comptime Field: type,
        argument: *const Argument,
    ) SyntaxError!Field {
        assert(argument.offset < parser.source.len);
        assert(@sizeOf(Field) > 0);

        const offset = argument.offset;

        switch (Field) {
            bool => switch (argument.value) {
                .boolean => |boolean| return boolean,
                .number, .string => return parser.fail(offset, error.ArgumentInvalid),
            },
            u8, u16, u32, i64 => switch (argument.value) {
                .number => |text| return std.fmt.parseInt(Field, text, 10) catch {
                    return parser.fail(offset, error.ArgumentInvalid);
                },
                .boolean, .string => return parser.fail(offset, error.ArgumentInvalid),
            },
            f64 => switch (argument.value) {
                .number => |text| return std.fmt.parseFloat(f64, text) catch {
                    return parser.fail(offset, error.ArgumentInvalid);
                },
                .boolean, .string => return parser.fail(offset, error.ArgumentInvalid),
            },
            []const u8, ?[]const u8 => switch (argument.value) {
                .string => |text| return text,
                .boolean, .number => return parser.fail(offset, error.ArgumentInvalid),
            },
            Date => switch (argument.value) {
                .string => |text| return Date.parse(text) orelse {
                    return parser.fail(offset, error.ArgumentInvalid);
                },
                .boolean, .number => return parser.fail(offset, error.ArgumentInvalid),
            },
            else => @compileError("a payload field of type " ++ @typeName(Field) ++
                " cannot be parsed"),
        }
    }

    fn arguments_read(parser: *Parser, arguments: *Arguments) SyntaxError!void {
        assert(parser.peek() == '(');
        assert(arguments.count == 0);

        const open = parser.offset;

        parser.offset += 1;

        parser.blank_skip();

        if (parser.peek() == ')') {
            parser.offset += 1;

            return;
        }

        var named_seen = false;

        for (0..argument_count_max + 1) |_| {
            if (parser.peek() == 0) return parser.fail(open, error.ParenthesisUnclosed);

            if (arguments.count == argument_count_max) {
                return parser.fail(parser.offset, error.ArgumentExtra);
            }

            const argument = try parser.argument_read();

            if (argument.key.len > 0) named_seen = true;

            if (argument.key.len == 0) {
                if (named_seen) return parser.fail(argument.offset, error.ArgumentOrder);
            }

            arguments.items[arguments.count] = argument;
            arguments.count += 1;

            parser.blank_skip();

            const done = try parser.separator_read(open);
            if (done) return;
        }

        unreachable;
    }

    fn separator_read(parser: *Parser, open: u32) SyntaxError!bool {
        assert(open < parser.offset);
        assert(parser.source[open] == '(');

        switch (parser.peek()) {
            ')' => {
                parser.offset += 1;

                return true;
            },
            ',' => {
                parser.offset += 1;

                parser.blank_skip();

                if (parser.peek() != ')') return false;

                parser.offset += 1;

                return true;
            },
            0 => return parser.fail(open, error.ParenthesisUnclosed),
            else => return parser.fail(parser.offset, error.TextTrailing),
        }
    }

    fn argument_read(parser: *Parser) SyntaxError!Argument {
        assert(parser.offset <= parser.source.len);
        assert(parser.source.len <= bytes_max);

        const start = parser.offset;
        const word = parser.name_read();

        parser.blank_skip();

        if (word.len > 0) {
            if (parser.peek() == '=') {
                parser.offset += 1;

                parser.blank_skip();

                const offset = parser.offset;
                const value = try parser.value_read();

                return .{ .key = word, .offset = offset, .start = start, .value = value };
            }
        }

        parser.offset = start;

        const value = try parser.value_read();
        return .{ .key = "", .offset = start, .start = start, .value = value };
    }

    fn value_read(parser: *Parser) SyntaxError!Value {
        assert(parser.offset <= parser.source.len);
        assert(parser.source.len <= bytes_max);

        const byte = parser.peek();
        if (byte == '"') return .{ .string = try parser.string_read() };
        if (byte == '\'') return .{ .string = try parser.string_read() };
        if (byte == '-') return .{ .number = try parser.number_read() };
        if (std.ascii.isDigit(byte)) return .{ .number = try parser.number_read() };

        const start = parser.offset;
        const word = parser.name_read();
        if (std.mem.eql(u8, word, "true")) return .{ .boolean = true };
        if (std.mem.eql(u8, word, "false")) return .{ .boolean = false };
        return parser.fail(start, error.ArgumentInvalid);
    }

    fn string_read(parser: *Parser) SyntaxError![]const u8 {
        assert(parser.offset < parser.source.len);

        const quote = parser.source[parser.offset];

        assert(std.mem.findScalar(u8, "\"'", quote) != null);

        const start = parser.offset + 1;

        const close = std.mem.findScalarPos(u8, parser.source, start, quote) orelse {
            return parser.fail(parser.offset, error.StringUnclosed);
        };

        parser.offset = @intCast(close + 1);

        return parser.source[start..close];
    }

    fn number_read(parser: *Parser) SyntaxError![]const u8 {
        assert(parser.offset < parser.source.len);
        assert(parser.source.len <= bytes_max);

        const start = parser.offset;

        if (parser.peek() == '-') parser.offset += 1;

        const integer_digits = parser.digits_skip();
        if (integer_digits == 0) return parser.fail(start, error.ArgumentInvalid);

        if (parser.peek() == '.') {
            parser.offset += 1;

            const fraction_digits = parser.digits_skip();
            if (fraction_digits == 0) return parser.fail(start, error.ArgumentInvalid);
        }

        return parser.source[start..parser.offset];
    }

    fn digits_skip(parser: *Parser) u32 {
        assert(parser.offset <= parser.source.len);
        assert(parser.source.len <= bytes_max);

        const start = parser.offset;

        for (0..parser.source.len + 1) |_| {
            if (!std.ascii.isDigit(parser.peek())) break;

            parser.offset += 1;
        }

        const result = parser.offset - start;

        assert(result <= parser.source.len);

        return result;
    }

    fn name_read(parser: *Parser) []const u8 {
        assert(parser.offset <= parser.source.len);
        assert(parser.source.len <= bytes_max);

        const start = parser.offset;
        if (!std.ascii.isLower(parser.peek())) return parser.source[start..start];

        for (0..parser.source.len + 1) |_| {
            const byte = parser.peek();

            if (std.ascii.isLower(byte)) {
                parser.offset += 1;
            } else if (std.ascii.isDigit(byte)) {
                parser.offset += 1;
            } else if (byte == '_') {
                parser.offset += 1;
            } else {
                break;
            }
        }

        return parser.source[start..parser.offset];
    }

    fn blank_skip(parser: *Parser) void {
        assert(parser.offset <= parser.source.len);
        assert(parser.source.len <= bytes_max);

        for (0..parser.source.len + 1) |_| {
            const byte = parser.peek();

            if (byte != ' ') {
                if (byte != '\t') break;
            }

            parser.offset += 1;
        }
    }

    fn peek(parser: *const Parser) u8 {
        assert(parser.offset <= parser.source.len);
        assert(parser.source.len <= bytes_max);

        if (parser.offset == parser.source.len) return 0;
        return parser.source[parser.offset];
    }
};

fn problem(field: []const u8, reason: SyntaxError) Specification.Problem {
    assert(field.len > 0);
    assert(@errorName(reason).len > 0);

    return .{ .field = field, .reason = reason };
}

fn range_check(range: *const Date.Range) ?Specification.Problem {
    assert(range.min.month <= 0xff);
    assert(range.max.month <= 0xff);

    if (!range.min.valid()) return problem("min", error.ArgumentInvalid);
    if (!range.max.valid()) return problem("max", error.ArgumentInvalid);
    if (range.min.days() > range.max.days()) return problem("max", error.RangeInverted);
    return null;
}

fn problem_offset(
    comptime Payload: type,
    arguments: *const Arguments,
    assigned: []const ?u32,
    field: []const u8,
) ?u32 {
    assert(arguments.count <= argument_count_max);
    assert(assigned.len == @typeInfo(Payload).@"struct".field_names.len);
    assert(field.len > 0);

    const information = @typeInfo(Payload).@"struct";

    inline for (information.field_names, 0..) |name, index| {
        if (std.mem.eql(u8, name, field)) {
            const position = assigned[index] orelse return null;
            return arguments.items[position].offset;
        }
    }

    return null;
}

fn text_valid(text: []const u8) bool {
    assert(text.len <= std.math.maxInt(u32));
    assert(bytes_max > 0);

    if (text.len > bytes_max) return false;
    return std.unicode.utf8ValidateSlice(text);
}

fn letters_valid(letters: []const u8) bool {
    assert(letters.len <= std.math.maxInt(u32));
    assert(bytes_max > 0);

    if (letters.len == 0) return false;
    return text_valid(letters);
}

fn decimal_magnitude_max(scale: u8) f64 {
    assert(scale <= scale_max);
    assert(decimal_units_max > 0);

    const factor: f64 = @floatFromInt(std.math.pow(u64, 10, scale));
    const units_max: f64 = @floatFromInt(decimal_units_max);
    const result = units_max / factor;

    assert(result >= 1.0);

    return result;
}

pub fn position_of(source: []const u8, offset: u32) Position {
    assert(offset <= source.len);
    assert(source.len <= std.math.maxInt(u32));

    const before = source[0..offset];
    const line_count: u32 = @intCast(std.mem.countScalar(u8, before, '\n'));

    const line_start: u32 = if (std.mem.findScalarLast(u8, before, '\n')) |newline|
        @intCast(newline + 1)
    else
        0;

    const result = Position{ .column = offset - line_start + 1, .line = line_count + 1 };

    assert(result.column > 0);
    assert(result.line > 0);

    return result;
}

fn payload_format(
    comptime Payload: type,
    payload: *const Payload,
    writer: *std.Io.Writer,
) std.Io.Writer.Error!void {
    comptime assert(@sizeOf(Payload) > 0);
    assert(writer.end <= writer.buffer.len);

    const information = @typeInfo(Payload).@"struct";

    var first = true;

    try writer.writeByte('(');

    inline for (information.field_names) |name| {
        const value = @field(payload.*, name);
        const present = if (@TypeOf(value) == ?[]const u8) value != null else true;

        if (present) {
            if (!first) try writer.writeAll(", ");

            first = false;

            try writer.writeAll(name ++ "=");
            try value_format(@TypeOf(value), value, writer);
        }
    }

    try writer.writeByte(')');
}

fn value_format(
    comptime Field: type,
    value: Field,
    writer: *std.Io.Writer,
) std.Io.Writer.Error!void {
    comptime assert(@sizeOf(Field) > 0);
    assert(value_valid(Field, value));

    switch (Field) {
        bool => try writer.writeAll(if (value) "true" else "false"),
        u8, u16, u32, i64 => try writer.print("{d}", .{value}),
        f64 => try writer.print("{d}", .{value}),
        []const u8 => try string_format(value, writer),
        ?[]const u8 => try string_format(value.?, writer),
        Date => try writer.print("\"{f}\"", .{value}),
        else => @compileError("a payload field of type " ++ @typeName(Field) ++
            " cannot be written"),
    }
}

fn value_valid(comptime Field: type, value: Field) bool {
    comptime assert(@sizeOf(Field) > 0);
    assert(@sizeOf(@TypeOf(value)) == @sizeOf(Field));

    return switch (Field) {
        f64 => std.math.isFinite(value),
        []const u8 => value.len <= bytes_max,
        ?[]const u8 => value != null,
        Date => value.valid(),
        else => true,
    };
}

fn string_format(text: []const u8, writer: *std.Io.Writer) std.Io.Writer.Error!void {
    assert(text.len <= bytes_max);
    assert(writer.end <= writer.buffer.len);

    const quote: u8 = if (std.mem.findScalar(u8, text, '"') == null) '"' else '\'';

    try writer.writeByte(quote);
    try writer.writeAll(text);
    try writer.writeByte(quote);
}

const testing = std.testing;

fn test_parse(source: []const u8) !Specification {
    assert(source.len <= bytes_max);
    assert(source.len > 0);

    var diagnostic: Position = .{ .column = 0, .line = 0 };
    return Specification.parse(source, .{ .diagnostic = &diagnostic });
}

fn test_refuse(source: []const u8, expected: SyntaxError, column: u32) !void {
    assert(source.len <= bytes_max);
    assert(column <= source.len + 1);

    var diagnostic: Position = .{ .column = 0, .line = 0 };

    const result = Specification.parse(source, .{ .diagnostic = &diagnostic });

    try testing.expectError(expected, result);
    try testing.expectEqual(Position{ .column = column, .line = 1 }, diagnostic);
}

fn test_round_trip(specification: *const Specification) !void {
    assert(specification.check() == null);
    assert(tag_count > 0);

    var buffer: [512]u8 = undefined;
    var writer: std.Io.Writer = .fixed(&buffer);

    try writer.print("{f}", .{specification.*});

    const written = writer.buffered();
    const parsed = try test_parse(written);
    var again_buffer: [512]u8 = undefined;
    var again: std.Io.Writer = .fixed(&again_buffer);

    try again.print("{f}", .{parsed});
    try testing.expectEqualStrings(written, again.buffered());
    try testing.expectEqual(std.meta.activeTag(specification.*), std.meta.activeTag(parsed));
}

test "names, positional arguments, and named arguments parse into the payload" {
    const city = try test_parse("city");

    try testing.expect(city == .city);

    const positional = try test_parse("  integer(50000, 150000)  ");

    try testing.expectEqual(
        Specification.Integer{ .min = 50000, .max = 150000 },
        positional.integer,
    );

    const named = try test_parse("integer(max = 9, min = -3)");

    try testing.expectEqual(Specification.Integer{ .min = -3, .max = 9 }, named.integer);

    const defaulted = try test_parse("sentence(word_count=10)");

    try testing.expectEqual(@as(u32, 10), defaulted.sentence.word_count);
    try testing.expect(defaulted.sentence.variable);

    const fractional = try test_parse("decimal(0, 100.5, 3)");

    try testing.expectEqual(@as(f64, 100.5), fractional.decimal.max);
    try testing.expectEqual(@as(u8, 3), fractional.decimal.scale);

    const quoted = try test_parse("numerify('EMP-####')");

    try testing.expectEqualStrings("EMP-####", quoted.numerify.pattern);

    const empty = try test_parse("words()");

    try testing.expectEqual(@as(u32, 3), empty.words.count);
}

test "dates, booleans, optional strings, and trailing commas parse" {
    const range = try test_parse("date(\"1960-01-01\", \"2000-12-31\",)");

    try testing.expectEqual(Date{ .year = 1960, .month = 1, .day = 1 }, range.date.min);
    try testing.expectEqual(Date{ .year = 2000, .month = 12, .day = 31 }, range.date.max);

    const booleans = try test_parse("password(16, special=false)");

    try testing.expectEqual(@as(u32, 16), booleans.password.length);
    try testing.expect(!booleans.password.special);
    try testing.expect(booleans.password.digits);

    const email = try test_parse("email");

    try testing.expect(email == .email);
    try test_refuse("email(\"example.test\")", error.ArgumentExtra, 7);
}

test "each malformed specification fails with its error at its position" {
    try test_refuse("", error.NameMissing, 1);
    try test_refuse("  Email", error.NameMissing, 3);
    try test_refuse("e_mail", error.NameUnknown, 1);
    try test_refuse("city(1)", error.ArgumentExtra, 6);
    try test_refuse("integer(1, 2, 3)", error.ArgumentExtra, 15);
    try test_refuse("integer(9, 1)", error.RangeInverted, 12);
    try test_refuse("integer(min=1, 2)", error.ArgumentOrder, 16);
    try test_refuse("integer(1, min=2)", error.ArgumentDuplicate, 12);
    try test_refuse("integer(low=2)", error.ArgumentUnknown, 9);
    try test_refuse("integer(\"2\")", error.ArgumentInvalid, 9);
    try test_refuse("integer(1.5)", error.ArgumentInvalid, 9);
    try test_refuse("integer(1", error.ParenthesisUnclosed, 8);
    try test_refuse("integer(1,", error.ParenthesisUnclosed, 8);
    try test_refuse("integer(1, ", error.ParenthesisUnclosed, 8);
    try test_refuse("sentence(", error.ParenthesisUnclosed, 9);
    try test_refuse("sentence(  ", error.ParenthesisUnclosed, 9);
    try test_refuse("numerify(\"###)", error.StringUnclosed, 10);
    try test_refuse("numerify", error.ArgumentMissing, 1);
    try test_refuse("city x", error.TextTrailing, 6);
    try test_refuse("words(5000)", error.BoundExceeded, 7);
    try test_refuse("date(\"2000-02-30\", \"2001-01-01\")", error.ArgumentInvalid, 6);
    try test_refuse("decimal(0.001, 0.002, 2)", error.RangeEmpty, 16);
    try test_refuse("boolean(nope)", error.ArgumentInvalid, 9);
    try test_refuse("text(4)", error.BoundExceeded, 6);
    try test_refuse("password(2)", error.BoundExceeded, 10);
}

test "a template validates every token and reports a failure inside it" {
    const valid = try test_parse("template('{{given_name}}.{{family_name}}@example.test')");
    const expected = "{{given_name}}.{{family_name}}@example.test";

    try testing.expectEqualStrings(expected, valid.template.text);

    try test_refuse("template('{{nickname}}')", error.NameUnknown, 13);
    try test_refuse("template('x {{city')", error.TemplateUnclosed, 13);
    try test_refuse("template('{{template(\"a\")}}')", error.TemplateNested, 13);
    try test_refuse("template('{{integer(2, 1)}}')", error.RangeInverted, 24);
}

test "a token may hold braces inside a quoted string" {
    const parsed = try test_parse("template('{{numerify(\"}}#\")}}-x')");
    var cursor: u32 = 0;

    const first = try template_piece_next(parsed.template.text, &cursor);
    const second = try template_piece_next(parsed.template.text, &cursor);
    const after = try template_piece_next(parsed.template.text, &cursor);

    try testing.expectEqualStrings("numerify(\"}}#\")", first.token.text);
    try testing.expectEqualStrings("-x", second.literal);
    try testing.expect(after == .end);
}

test "formatting a specification and parsing it back gives the same specification" {
    try test_round_trip(&.city);
    try test_round_trip(&.{ .integer = .{ .min = -5, .max = 5 } });
    try test_round_trip(&.{ .decimal = .{ .min = -0.25, .max = 1e6, .scale = 4 } });
    try test_round_trip(&.{ .numerify = .{ .pattern = "say \"#\"" } });
    try test_round_trip(&.email);

    try test_round_trip(&.{ .date = .{
        .min = .{ .year = 1, .month = 1, .day = 1 },
        .max = .{ .year = 9999, .month = 12, .day = 31 },
    } });

    try test_round_trip(&.{ .password = .{
        .length = 12,
        .special = false,
        .digits = true,
        .upper = false,
        .lower = true,
    } });

    try test_round_trip(&template("{{given_name}} {{integer(1, 9)}}"));
}

test "every generator name parses on its own when its payload has defaults" {
    const information = @typeInfo(Specification).@"union";

    inline for (information.field_names, information.field_types) |name, Payload| {
        const required = comptime payload_required(Payload);

        if (!required) {
            const parsed = try test_parse(name);

            try testing.expectEqualStrings(name, @tagName(parsed));
        }
    }
}

fn payload_required(comptime Payload: type) bool {
    comptime assert(@sizeOf(Payload) >= 0);

    if (Payload == void) return false;
    if (Payload == Date.Range) return true;

    const information = @typeInfo(Payload).@"struct";

    inline for (information.field_attrs) |attributes| {
        if (attributes.default_value_ptr == null) return true;
    }

    return false;
}

test template {
    const specification = template("{{given_name}}.{{family_name}}@example.test");

    try testing.expectEqualStrings(
        "{{given_name}}.{{family_name}}@example.test",
        specification.template.text,
    );
}

test Specification {
    var diagnostic: Position = .{ .column = 0, .line = 0 };

    const options: ParseOptions = .{ .diagnostic = &diagnostic };
    const compensation = try Specification.parse("integer(50000, 150000)", options);

    try testing.expectEqual(@as(i64, 150000), compensation.integer.max);

    const refused = Specification.parse("integer(150000, 50000)", options);

    try testing.expectError(error.RangeInverted, refused);
    try testing.expectEqual(Position{ .column = 17, .line = 1 }, diagnostic);
}
