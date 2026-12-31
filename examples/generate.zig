const std = @import("std");

const faker = @import("faker");

const assert = std.debug.assert;

const Faker = faker.GeneratorType(.{ .seen_count_max = 1024, .text_bytes_max = 4096 });
const salary = faker.Specification{ .integer = .{ .min = 50_000, .max = 150_000 } };

pub fn main() !void {
    assert(@sizeOf(Faker) > 4096);
    assert(salary.check() == null);

    var fake: Faker = undefined;

    fake.init(.{ .locale = .en_ca, .seed = 42 });

    for (0..5) |_| {
        const name = try fake.generate(.name);
        const email = try fake.unique(.email);
        const city = try fake.generate(.city);
        const pay = try fake.generate(salary);

        std.debug.print("{s} <{s}> {s} {s}\n", .{ name, email, city, pay });

        fake.reset();
    }
}
