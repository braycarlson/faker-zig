const std = @import("std");

const context_module = @import("context.zig");
const locale_module = @import("locale.zig");
const prng_module = @import("prng.zig");
const text_module = @import("text.zig");

const assert = std.debug.assert;

const Context = context_module.Context;
const Locale = locale_module.Locale;
const PRNG = prng_module.PRNG;
const Text = text_module.Text;

pub const Fixture = struct {
    buffer: [text_bytes_max]u8,
    prng: PRNG,
    text: Text,

    pub const text_bytes_max: u32 = 64 * 1024;

    pub fn context(fixture: *Fixture, locale: Locale, seed: u64) Context {
        assert(fixture.buffer.len == text_bytes_max);
        assert(@backingInt(locale) < std.enums.values(Locale).len);
        assert(seed > 0);

        fixture.prng = .{ .state = seed };
        fixture.text = .init(&fixture.buffer);

        const result = Context{
            .corpus = locale.corpus(),
            .prng = &fixture.prng,
            .text = &fixture.text,
        };

        assert(result.text.used == 0);

        return result;
    }

    pub fn written(fixture: *const Fixture) []const u8 {
        assert(fixture.text.used <= fixture.buffer.len);
        assert(fixture.text.buffer.len == fixture.buffer.len);

        return fixture.text.since(0);
    }

    pub fn reset(fixture: *Fixture) void {
        assert(fixture.text.used <= fixture.buffer.len);
        assert(fixture.text.buffer.len == fixture.buffer.len);

        fixture.text.reset();
    }
};

pub fn table_contains(items: []const []const u8, value: []const u8) bool {
    assert(items.len > 0);
    assert(value.len <= Text.bytes_max);

    for (items) |item| {
        if (std.mem.eql(u8, item, value)) return true;
    }

    return false;
}
