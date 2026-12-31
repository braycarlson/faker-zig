const std = @import("std");

const faker = @import("faker");

const assert = std.debug.assert;

const Faker = faker.GeneratorType(.{ .seen_count_max = 0, .text_bytes_max = 64 * 1024 });

const Column = struct {
    name: []const u8,
    specification: faker.Specification,
};

const column_count_max: u32 = 32;
const row_count: u32 = 3;

const schema =
    \\auth_user.first_name = given_name
    \\auth_user.last_name = family_name
    \\auth_user.email = template('{{user_name}}@example.test')
    \\partner.postal_or_zip_code = postcode
    \\partner.phone_number = phone_number
    \\human_resource_employee.birthday = date("1960-01-01", "2000-12-31")
    \\human_resource_employment.compensation = integer(50000, 150000)
    \\partner_contact.notes = sentence(word_count=8)
    \\
;

pub fn main() !void {
    assert(schema.len > 0);
    assert(row_count > 0);

    var columns: [column_count_max]Column = undefined;

    const count = try schema_parse(schema, &columns);

    var fake: Faker = undefined;

    fake.init(.{ .locale = .en_ca, .seed = 7 });

    for (0..row_count) |row| {
        std.debug.print("row {d}\n", .{row + 1});

        for (columns[0..count]) |*column| {
            const value = try fake.generate(column.specification);

            std.debug.print("  {s} = {s}\n", .{ column.name, value });
        }

        fake.reset();
    }
}

fn schema_parse(source: []const u8, columns: *[column_count_max]Column) !u32 {
    assert(source.len > 0);
    assert(columns.len == column_count_max);

    var lines = std.mem.splitScalar(u8, source, '\n');
    var count: u32 = 0;
    var line_number: u32 = 0;

    for (0..source.len + 1) |_| {
        const line = lines.next() orelse break;

        line_number += 1;

        if (std.mem.trim(u8, line, " ").len == 0) continue;
        if (count == column_count_max) return error.ColumnsTooMany;

        columns[count] = try column_parse(line, line_number);
        count += 1;
    }

    assert(count <= column_count_max);

    return count;
}

fn column_parse(line: []const u8, line_number: u32) !Column {
    assert(line.len > 0);
    assert(line_number > 0);

    const equals = std.mem.findScalar(u8, line, '=') orelse return error.EqualsMissing;
    const name = std.mem.trim(u8, line[0..equals], " ");
    const text = line[equals + 1 ..];

    var diagnostic: faker.Position = .{ .column = 0, .line = 0 };

    const options: faker.ParseOptions = .{ .diagnostic = &diagnostic };

    const specification = faker.Specification.parse(text, options) catch |err| {
        const column = equals + diagnostic.column;

        std.debug.print("{d}:{d}: {s}\n", .{ line_number, column, faker.message(err) });

        return err;
    };

    return .{ .name = name, .specification = specification };
}
