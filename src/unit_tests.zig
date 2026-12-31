const std = @import("std");

const assert = std.debug.assert;

comptime {
    _ = @import("address.zig");
    _ = @import("calendar.zig");
    _ = @import("color.zig");
    _ = @import("company.zig");
    _ = @import("context.zig");
    _ = @import("corpus.zig");
    _ = @import("date.zig");
    _ = @import("faker.zig");
    _ = @import("file.zig");
    _ = @import("fixture.zig");
    _ = @import("fuzz_tests.zig");
    _ = @import("generator.zig");
    _ = @import("generator_fuzz.zig");
    _ = @import("identifier.zig");
    _ = @import("internet.zig");
    _ = @import("locale.zig");
    _ = @import("lorem.zig");
    _ = @import("number.zig");
    _ = @import("pattern.zig");
    _ = @import("payment.zig");
    _ = @import("person.zig");
    _ = @import("phone.zig");
    _ = @import("prng.zig");
    _ = @import("specification.zig");
    _ = @import("specification_fuzz.zig");
    _ = @import("text.zig");
    _ = @import("tidy.zig");
}

test "every public declaration compiles" {
    const faker = @import("faker.zig");
    const capacity = faker.Capacity{ .seen_count_max = 8, .text_bytes_max = 64 };

    comptime assert(@hasDecl(faker, "GeneratorType"));
    comptime assert(@hasDecl(faker, "Specification"));

    std.testing.refAllDecls(faker);
    std.testing.refAllDecls(faker.Date);
    std.testing.refAllDecls(faker.Generator);
    std.testing.refAllDecls(faker.GeneratorType(capacity));
    std.testing.refAllDecls(faker.Specification);
    std.testing.refAllDecls(faker.StorageType(capacity));
    std.testing.refAllDecls(faker.limits);
}
