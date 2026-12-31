const std = @import("std");

const alias = @import("alias");
const prng_module = @import("prng.zig");

const assert = std.debug.assert;

const PRNG = prng_module.PRNG;

pub const item_count_max: u32 = 1 << 16;
pub const piece_count_max: u32 = 64;
pub const Table = TableType([]const u8);

pub const Corpus = struct {
    address_formats: AddressFormats,
    address_secondary_formats: Table,
    building_number_formats: Table,
    buzzwords: [3]Table,
    catch_phrase_words: [3]Table,
    centuries: Table,
    city_formats: CityFormats,
    city_prefixes: Table,
    city_suffixes: Table,
    color_names: Table,
    color_names_safe: Table,
    company_formats: CompanyFormats,
    company_suffixes: Table,
    countries: Table,
    country_calling_codes: Table,
    country_records: TableType(CountryRecord),
    credit_cards: TableType(CreditCard),
    currencies: TableType(Currency),
    day_names: [7][]const u8,
    domain_names_safe: Table,
    email_domains_free: Table,
    family_names: Table,
    file_extensions: TableType(Table),
    given_names: Table,
    given_names_female: Table,
    given_names_male: Table,
    given_names_nonbinary: Table,
    hostname_prefixes: Table,
    http_methods: Table,
    isbn_prefixes: TableType(ISBNPrefix),
    jobs: Table,
    language_names: Table,
    license_plate_formats: Table,
    military_apo_format: []const u8,
    military_dpo_format: []const u8,
    military_ship_prefixes: Table,
    military_state_codes: Table,
    mime_types: TableType(Table),
    month_names: [12][]const u8,
    msisdn_formats: Table,
    name_formats: NameFormats,
    name_formats_female: NameFormats,
    name_formats_male: NameFormats,
    name_formats_nonbinary: NameFormats,
    name_prefixes: Table,
    name_prefixes_female: Table,
    name_prefixes_male: Table,
    name_prefixes_nonbinary: Table,
    name_suffixes: Table,
    name_suffixes_female: Table,
    name_suffixes_male: Table,
    name_suffixes_nonbinary: Table,
    phone_number_formats: Table,
    postcode: Postcode,
    price_formats: Table,
    price_prefix: []const u8,
    region_codes: Table,
    regions: Table,
    ssn: SSNScheme,
    street_address_formats: StreetAddressFormats,
    street_name_formats: StreetNameFormats,
    street_suffixes: Table,
    top_level_domains: Table,
    uri_extensions: Table,
    uri_pages: Table,
    uri_paths: Table,
    url_formats: URLFormats,
    user_name_formats: UserNameFormats,
    words: Table,
    words_slug: Table,

    pub const AddressFormats = TableType(FormatType(AddressToken));
    pub const CityFormats = TableType(FormatType(CityToken));
    pub const CompanyFormats = TableType(FormatType(CompanyToken));
    pub const NameFormats = TableType(FormatType(NameToken));
    pub const StreetAddressFormats = TableType(FormatType(StreetAddressToken));
    pub const StreetNameFormats = TableType(FormatType(StreetNameToken));
    pub const URLFormats = TableType(FormatType(URLToken));
    pub const UserNameFormats = TableType(FormatType(UserNameToken));

    pub const AddressToken = enum {
        city,
        family,
        military_apo,
        military_dpo,
        military_ship,
        military_state,
        postcode,
        region_code,
        street_address,
    };

    pub const CityToken = enum {
        family,
        given,
        prefix,
        suffix,
    };

    pub const CompanyToken = enum {
        family,
        suffix,
    };

    pub const NameToken = enum {
        family,
        given,
        given_female,
        given_male,
        given_nonbinary,
        prefix,
        prefix_female,
        prefix_male,
        prefix_nonbinary,
        suffix,
        suffix_female,
        suffix_male,
        suffix_nonbinary,
    };

    pub const StreetAddressToken = enum {
        building_number,
        secondary,
        street_name,
    };

    pub const StreetNameToken = enum {
        family,
        given,
        suffix,
    };

    pub const URLToken = enum {
        domain_name,
    };

    pub const UserNameToken = enum {
        family,
        given,
    };

    pub const CountryRecord = struct {
        code_alpha2: []const u8,
        code_alpha3: []const u8,
        timezones: Table,
    };

    pub const CreditCard = struct {
        length: u8,
        name: []const u8,
        prefixes: Table,
        security_code_length: u8,
    };

    pub const Currency = struct {
        code: []const u8,
        name: []const u8,
    };

    pub const ISBNGroup = struct {
        element: []const u8,
        rules: []const ISBNRule,
    };

    pub const ISBNPrefix = struct {
        ean: []const u8,
        groups: TableType(ISBNGroup),
    };

    pub const ISBNRule = struct {
        max: []const u8,
        min: []const u8,
        registrant_length: u8,
    };

    pub const Postcode = union(enum) {
        lettered: Lettered,
        padded: Padded,

        pub const Lettered = struct {
            formats: Table,
            letters: []const u8,
        };

        pub const Padded = struct {
            digit_count: u8,
            max: u32,
            min: u32,
        };
    };

    pub const SSNScheme = enum {
        canada,
        united_states,
    };

    pub fn validate(comptime corpus: *const Corpus) void {
        comptime assert(corpus.month_names.len == 12);
        comptime assert(corpus.day_names.len == 7);

        @setEvalBranchQuota(1 << 20);

        const information = @typeInfo(Corpus).@"struct";

        inline for (information.field_names, information.field_types) |name, Field| {
            if (Field == Table) table_validate(corpus, name);
        }

        inline for (corpus.month_names ++ corpus.day_names) |label| {
            if (label.len == 0) @compileError("a month or day name is empty");
        }

        if (!std.unicode.utf8ValidateSlice(corpus.price_prefix)) {
            @compileError("the price prefix is not valid UTF-8");
        }

        postcode_validate(&corpus.postcode);
        military_validate(corpus);
    }

    fn table_validate(comptime corpus: *const Corpus, comptime name: []const u8) void {
        comptime assert(name.len > 0);
        comptime assert(@hasField(Corpus, name));

        const table = @field(corpus, name);

        if (table.items.len == 0) {
            const military = std.mem.startsWith(u8, name, "military_");

            if (!military) @compileError("the corpus table " ++ name ++ " is empty");
        }

        inline for (table.items) |item| {
            if (!std.unicode.utf8ValidateSlice(item)) {
                @compileError("the corpus table " ++ name ++ " holds invalid UTF-8");
            }
        }
    }

    fn postcode_validate(comptime postcode: *const Postcode) void {
        comptime assert(@typeInfo(Postcode).@"union".field_names.len == 2);
        comptime assert(@sizeOf(Postcode) > 0);

        switch (postcode.*) {
            .lettered => |lettered| {
                comptime assert(lettered.formats.items.len > 0);
                comptime assert(lettered.letters.len > 0);

                inline for (lettered.letters) |letter| {
                    if (!std.ascii.isUpper(letter)) {
                        @compileError("a postcode letter is not A to Z");
                    }
                }
            },
            .padded => |padded| {
                comptime assert(padded.min <= padded.max);
                comptime assert(std.math.log10_int(padded.max | 1) < padded.digit_count);
            },
        }
    }

    fn military_validate(comptime corpus: *const Corpus) void {
        comptime assert(corpus.address_formats.items.len > 0);
        comptime assert(corpus.address_formats.items.len <= item_count_max);

        inline for (corpus.address_formats.items) |format| {
            inline for (format.pieces) |piece| {
                switch (piece) {
                    .literal => {},
                    .token => |token| military_token_validate(corpus, token),
                }
            }
        }
    }

    fn military_token_validate(comptime corpus: *const Corpus, comptime token: AddressToken) void {
        comptime assert(corpus.address_formats.items.len > 0);
        comptime assert(@backingInt(token) < @typeInfo(AddressToken).@"enum".field_names.len);

        const missing = switch (token) {
            .military_apo => corpus.military_apo_format.len == 0,
            .military_dpo => corpus.military_dpo_format.len == 0,
            .military_ship => corpus.military_ship_prefixes.items.len == 0,
            .military_state => corpus.military_state_codes.items.len == 0,
            .city, .family, .postcode, .region_code, .street_address => false,
        };

        if (missing) @compileError("an address format names military data the corpus lacks");
    }
};

const Alias = struct {
    alias: u32,
    threshold: u64,
};

pub fn TableType(comptime Item: type) type {
    return struct {
        aliases: []const Alias,
        items: []const Item,
        weight_total: u64,

        const TableOfItems = @This();

        pub const Entry = struct {
            item: Item,
            weight: u32,
        };

        pub const empty: TableOfItems = .{ .aliases = &.{}, .items = &.{}, .weight_total = 0 };

        pub fn uniform(comptime items: []const Item) TableOfItems {
            comptime assert(items.len > 0);
            comptime assert(items.len <= item_count_max);

            return .{ .aliases = &.{}, .items = items, .weight_total = 0 };
        }

        pub fn weighted(comptime entries: []const Entry) TableOfItems {
            comptime assert(entries.len > 0);
            comptime assert(entries.len <= item_count_max);

            return comptime weighted_build(entries);
        }

        fn weighted_build(comptime entries: []const Entry) TableOfItems {
            comptime assert(entries.len > 0);
            comptime assert(entries.len <= item_count_max);

            @setEvalBranchQuota(entries.len * 64 + 1024);

            var items: [entries.len]Item = undefined;
            var weights: [entries.len]u32 = undefined;

            for (entries, 0..) |entry, position| {
                if (entry.weight == 0) @compileError("a weighted table holds a zero weight");

                items[position] = entry.item;
                weights[position] = entry.weight;
            }

            var table: alias.TableType(entries.len) = undefined;

            table.init(&weights) catch @compileError("a weighted table has no alias table");

            var aliases: [entries.len]Alias = undefined;

            for (table.entries, 0..) |entry, position| {
                aliases[position] = .{ .alias = entry.alias, .threshold = entry.threshold };
            }

            const aliases_frozen = aliases;
            const items_frozen = items;

            return .{
                .aliases = &aliases_frozen,
                .items = &items_frozen,
                .weight_total = table.total,
            };
        }

        pub fn count(table: *const TableOfItems) u32 {
            assert(table.items.len <= item_count_max);

            if (table.aliases.len > 0) {
                assert(table.aliases.len == table.items.len);
                assert(table.weight_total >= table.items.len);
            }

            return @intCast(table.items.len);
        }

        pub fn pick(table: *const TableOfItems, prng: *PRNG) Item {
            assert(table.items.len > 0);
            assert(table.items.len <= item_count_max);

            const column = prng.index(@intCast(table.items.len));
            if (table.aliases.len == 0) return table.items[column];

            const threshold = prng.int_below(table.weight_total);
            return table.items[table.position_of(column, threshold)];
        }

        fn position_of(table: *const TableOfItems, column: u32, threshold: u64) u32 {
            assert(table.aliases.len == table.items.len);
            assert(column < table.aliases.len);
            assert(threshold < table.weight_total);

            const entry = table.aliases[column];
            const result = if (threshold < entry.threshold) column else entry.alias;

            assert(result < table.items.len);

            return result;
        }
    };
}

pub fn cumulative_find(cumulative: []const u64, target: u64) u32 {
    assert(cumulative.len > 0);
    assert(target < cumulative[cumulative.len - 1]);

    var low: u32 = 0;
    var high: u32 = @intCast(cumulative.len - 1);

    for (0..64) |_| {
        if (low == high) break;

        const middle = low + @divFloor(high - low, 2);

        if (cumulative[middle] > target) {
            high = middle;
        } else {
            low = middle + 1;
        }
    }

    assert(low == high);
    assert(cumulative[low] > target);
    if (low > 0) assert(cumulative[low - 1] <= target);

    return low;
}

pub fn FormatType(comptime Token: type) type {
    return struct {
        pieces: []const Piece,

        const Format = @This();

        pub const Piece = union(enum) {
            literal: []const u8,
            token: Token,
        };

        pub fn parse(comptime source: []const u8) Format {
            comptime assert(source.len > 0);
            comptime assert(source.len <= 4096);

            return comptime parse_build(source);
        }

        fn parse_build(comptime source: []const u8) Format {
            comptime assert(source.len > 0);
            comptime assert(source.len <= 4096);

            @setEvalBranchQuota(source.len * 256 + 4096);

            var pieces: [piece_count_max]Piece = undefined;
            var count: u32 = 0;
            var cursor: u32 = 0;

            for (0..source.len + 1) |_| {
                if (cursor == source.len) break;

                if (count + 2 > piece_count_max) @compileError("too many pieces: " ++ source);

                const open: u32 = @intCast(std.mem.findPos(u8, source, cursor, "{{") orelse
                    source.len);

                if (open > cursor) {
                    pieces[count] = .{ .literal = source[cursor..open] };
                    count += 1;
                }

                if (open == source.len) break;

                const close: u32 = @intCast(std.mem.findPos(u8, source, open + 2, "}}") orelse
                    @compileError("a token is not closed: " ++ source));

                const name = source[open + 2 .. close];

                const token = std.meta.stringToEnum(Token, name) orelse
                    @compileError("the token '" ++ name ++ "' is unknown: " ++ source);

                pieces[count] = .{ .token = token };
                count += 1;
                cursor = close + 2;
            }

            assert(count > 0);

            const frozen: [count]Piece = pieces[0..count].*;
            return .{ .pieces = &frozen };
        }
    };
}

const testing = std.testing;

test "a weighted table picks in proportion to its weights" {
    const table: Table = .weighted(&.{
        .{ .item = "rare", .weight = 1 },
        .{ .item = "common", .weight = 9 },
    });

    var prng = PRNG{ .state = 3 };
    var rare: u32 = 0;

    for (0..10_000) |_| {
        const item = table.pick(&prng);

        if (std.mem.eql(u8, item, "rare")) rare += 1;
    }

    try testing.expect(rare > 800);
    try testing.expect(rare < 1200);
    try testing.expectEqual(@as(u64, 10), table.weight_total);
}

test "every column and threshold pair gives each item exactly count times its weight" {
    const weights = [_]u32{ 7, 1, 30, 2, 1, 15, 4 };
    const table: Table = .weighted(&.{
        .{ .item = "a", .weight = weights[0] },
        .{ .item = "b", .weight = weights[1] },
        .{ .item = "c", .weight = weights[2] },
        .{ .item = "d", .weight = weights[3] },
        .{ .item = "e", .weight = weights[4] },
        .{ .item = "f", .weight = weights[5] },
        .{ .item = "g", .weight = weights[6] },
    });

    var mass: [weights.len]u64 = @splat(0);

    for (0..table.count()) |column| {
        for (0..table.weight_total) |threshold| {
            mass[table.position_of(@intCast(column), threshold)] += 1;
        }
    }

    for (weights, mass) |weight, actual| {
        try testing.expectEqual(@as(u64, weight) * weights.len, actual);
    }
}

test "a uniform table reaches every item" {
    const table: Table = .uniform(&.{ "a", "b", "c", "d" });

    var prng = PRNG{ .state = 5 };
    var seen: std.StaticBitSet(4) = .empty;

    for (0..256) |_| {
        const item = table.pick(&prng);

        seen.set(item[0] - 'a');
    }

    try testing.expectEqual(@as(usize, 4), seen.count());
    try testing.expectEqual(@as(u32, 4), table.count());
}

test "the cumulative search lands on the first entry above the target" {
    const cumulative = [_]u64{ 3, 3 + 1, 3 + 1 + 6 };

    var counts = [_]u32{ 0, 0, 0 };

    for (0..cumulative[cumulative.len - 1]) |target| {
        counts[cumulative_find(&cumulative, target)] += 1;
    }

    try testing.expectEqualSlices(u32, &.{ 3, 1, 6 }, &counts);
}

test FormatType {
    const Token = enum { given, family };
    const Format = FormatType(Token);
    const format: Format = .parse("{{given}} {{family}}-{{family}}!");

    try testing.expectEqual(@as(usize, 6), format.pieces.len);
    try testing.expectEqual(Format.Piece{ .token = .given }, format.pieces[0]);
    try testing.expectEqualStrings(" ", format.pieces[1].literal);
    try testing.expectEqual(Format.Piece{ .token = .family }, format.pieces[2]);
    try testing.expectEqualStrings("-", format.pieces[3].literal);
    try testing.expectEqual(Format.Piece{ .token = .family }, format.pieces[4]);
    try testing.expectEqualStrings("!", format.pieces[5].literal);
}

test TableType {
    const Pair = struct { code: u8, name: []const u8 };
    const Pairs = TableType(Pair);

    const pairs: Pairs = .uniform(&.{
        .{ .code = 1, .name = "one" },
        .{ .code = 2, .name = "two" },
    });

    var prng = PRNG{ .state = 1 };
    const pair = pairs.pick(&prng);

    try testing.expect(pair.code >= 1);
    try testing.expect(pair.code <= 2);
}
