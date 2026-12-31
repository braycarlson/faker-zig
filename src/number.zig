const std = @import("std");

const context_module = @import("context.zig");
const specification_module = @import("specification.zig");
const text_module = @import("text.zig");

const assert = std.debug.assert;

const Context = context_module.Context;
const Specification = specification_module.Specification;
const Text = text_module.Text;

const coordinate_units_max: u32 = 180_000_000;

pub fn integer(context: *const Context, payload: Specification.Integer) Text.Error!void {
    assert(payload.check() == null);
    assert(payload.min <= payload.max);

    const span: u64 = @bitCast(payload.max -% payload.min);

    const offset: u64 = if (span == std.math.maxInt(u64))
        context.prng.next()
    else
        context.prng.int_inclusive(span);

    const value = payload.min +% @as(i64, @bitCast(offset));

    assert(value >= payload.min);
    assert(value <= payload.max);

    try context.write_signed(value);
}

pub fn decimal(context: *const Context, payload: Specification.Decimal) Text.Error!void {
    assert(payload.check() == null);
    assert(payload.scale <= specification_module.scale_max);

    const bounds = payload.units();
    const span: u64 = @intCast(bounds.max - bounds.min);
    const units = bounds.min + @as(i64, @intCast(context.prng.int_inclusive(span)));

    assert(units >= bounds.min);
    assert(units <= bounds.max);

    try fixed_write(context, units, payload.scale);
}

pub fn latitude(context: *const Context) Text.Error!void {
    assert(coordinate_units_max == 180 * 1_000_000);
    assert(context.text.used <= context.text.buffer.len);

    const tenths = @as(i64, coordinate_pick(context)) * 5;

    if (@rem(tenths, 10) == 0) {
        try fixed_write(context, @divExact(tenths, 10), 6);
    } else {
        try fixed_write(context, tenths, 7);
    }
}

pub fn longitude(context: *const Context) Text.Error!void {
    assert(coordinate_units_max == 180 * 1_000_000);
    assert(context.text.used <= context.text.buffer.len);

    try fixed_write(context, coordinate_pick(context), 6);
}

pub fn boolean(context: *const Context, payload: Specification.Boolean) Text.Error!void {
    assert(payload.check() == null);
    assert(payload.chance_percent <= 100);

    const truth = context.prng.chance_percent(payload.chance_percent);

    try context.write(if (truth) "true" else "false");
}

pub fn fixed_write(context: *const Context, units: i64, scale: u8) Text.Error!void {
    assert(scale <= specification_module.scale_max);
    assert(@abs(units) < std.math.maxInt(i64));

    const factor = std.math.pow(u64, 10, scale);
    const magnitude = @abs(units);
    const mark = context.mark();
    errdefer context.truncate(mark);

    if (units < 0) try context.write_byte('-');

    try context.write_integer(@divFloor(magnitude, factor), 1);

    if (scale > 0) {
        try context.write_byte('.');
        try context.write_integer(@rem(magnitude, factor), scale);
    }
}

fn coordinate_pick(context: *const Context) i32 {
    assert(coordinate_units_max < std.math.maxInt(i32));
    assert(context.text.used <= context.text.buffer.len);

    const offset: i64 = @intCast(context.prng.int_inclusive(2 * coordinate_units_max));
    const result: i32 = @intCast(offset - coordinate_units_max);

    assert(result >= -@as(i32, coordinate_units_max));
    assert(result <= coordinate_units_max);

    return result;
}

const testing = std.testing;

const Fixture = @import("fixture.zig").Fixture;

test "an integer stays inside its range, both ends included, even across the full width" {
    var fixture: Fixture = undefined;

    const context = fixture.context(.en_us, 81);

    var seen_min = false;
    var seen_max = false;

    for (0..2000) |_| {
        fixture.reset();
        try integer(&context, .{ .min = -3, .max = 3 });

        const value = try std.fmt.parseInt(i64, fixture.written(), 10);

        try testing.expect(value >= -3);
        try testing.expect(value <= 3);

        if (value == -3) seen_min = true;
        if (value == 3) seen_max = true;
    }

    try testing.expect(seen_min);
    try testing.expect(seen_max);

    const widest = Specification.Integer{
        .min = std.math.minInt(i64),
        .max = std.math.maxInt(i64),
    };

    for (0..64) |_| {
        fixture.reset();
        try integer(&context, widest);

        _ = try std.fmt.parseInt(i64, fixture.written(), 10);
    }
}

test "a decimal has exactly its scale in digits and stays inside its range" {
    var fixture: Fixture = undefined;

    const context = fixture.context(.en_us, 83);

    for (0..2000) |_| {
        fixture.reset();
        try decimal(&context, .{ .min = -1.5, .max = 2.25, .scale = 3 });

        const written = fixture.written();
        const point = std.mem.findScalar(u8, written, '.') orelse return error.PointMissing;
        const value = try std.fmt.parseFloat(f64, written);

        try testing.expectEqual(@as(usize, 3), written.len - point - 1);
        try testing.expect(value >= -1.5);
        try testing.expect(value <= 2.25);
    }

    fixture.reset();
    try decimal(&context, .{ .min = 7, .max = 7, .scale = 0 });

    try testing.expectEqualStrings("7", fixture.written());
}

test "a fixed point number writes small negatives with a leading zero" {
    var fixture: Fixture = undefined;

    const context = fixture.context(.en_us, 85);

    try fixed_write(&context, -5, 2);
    try testing.expectEqualStrings("-0.05", fixture.written());

    fixture.reset();
    try fixed_write(&context, 0, 6);
    try testing.expectEqualStrings("0.000000", fixture.written());
}

test "latitude and longitude stay on the globe with Python's decimal places" {
    var fixture: Fixture = undefined;

    const context = fixture.context(.en_us, 87);

    for (0..2000) |_| {
        fixture.reset();
        try latitude(&context);

        const north = fixture.written();
        const north_point = std.mem.findScalar(u8, north, '.') orelse return error.PointMissing;
        const north_places = north.len - north_point - 1;
        const north_value = try std.fmt.parseFloat(f64, north);

        try testing.expect(north_places >= 6);
        try testing.expect(north_places <= 7);
        if (north_places == 7) try testing.expect(north[north.len - 1] == '5');
        try testing.expect(@abs(north_value) <= 90.0);

        fixture.reset();
        try longitude(&context);

        const east_value = try std.fmt.parseFloat(f64, fixture.written());

        try testing.expect(@abs(east_value) <= 180.0);
    }
}

test "a boolean follows its chance" {
    var fixture: Fixture = undefined;

    const context = fixture.context(.en_us, 89);

    var hits: u32 = 0;

    for (0..1000) |_| {
        fixture.reset();
        try boolean(&context, .{ .chance_percent = 25 });

        if (std.mem.eql(u8, fixture.written(), "true")) hits += 1;
    }

    try testing.expect(hits > 180);
    try testing.expect(hits < 320);
}
