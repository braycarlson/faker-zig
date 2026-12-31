# Usage

This page describes how to generate fake values and lists the available generators.

This example generates five records. The output is deterministic for a given locale and seed:

```zig
const Faker = faker.GeneratorType(.{ .seen_count_max = 1024, .text_bytes_max = 4096 });
const salary = faker.Specification{ .integer = .{ .min = 50_000, .max = 150_000 } };

var fake: Faker = undefined;

fake.init(.{ .locale = .en_ca, .seed = 42 });

for (0..5) |_| {
    const name = try fake.generate(.name);
    const email = try fake.unique(.email);
    const pay = try fake.generate(salary);

    std.debug.print("{s} <{s}> {s}\n", .{ name, email, pay });

    fake.reset();
}
```

`unique` does not return the same value twice. `reset` clears the text buffer, which invalidates the values that were returned before. The supported locales are `en_us` and `en_ca`.

To anonymize data consistently, call `seed_key` with the original value before you call `generate`. The same original value is then replaced with the same fake value each time.

## Specifications

A generator can also be specified as text, such as `integer(50000, 150000)`. If the text cannot be parsed, the line and column of the error are reported. `examples/schema.zig` parses the columns of a table from a text file.

| Generator | Example |
|---|---|
| `integer(min=0, max=9999)` | `71840` |
| `decimal(min=0, max=9999, scale=2)` | `1.25` |
| `boolean(chance_percent=50)` | `true` |
| `date(min, max)` | `1961-04-28` |
| `element('red\|green\|blue')` | `green` |
| `numerify('EMP-####')` | `EMP-8362` |
| `lexify('???')` | `zAB` |
| `bothify('??-##')` | `Ik-14` |
| `hexify('^^^^')` | `1bf1` |
| `password(length=10)` | `mqemd73Yl5` |
| `sentence(word_count=6)` | `Non aliquid eveniet numquam voluptates.` |
| `template('{{given_name}}@example.test')` | `Dominique@example.test` |

`date_time`, `iso8601`, `unix_time` and `credit_card_expiry` also require a minimum and a maximum date. `words`, `sentences` and `paragraphs` accept a count, and `text` accepts a maximum length.

The following generators do not accept arguments:

| Topic | Generators |
|---|---|
| Person | `name`, `given_name`, `family_name`, `name_prefix`, `name_suffix`, `job`, `ssn` |
| Address | `address`, `street_address`, `city`, `province`, `state`, `postcode`, `country`, `latitude`, `longitude` |
| Internet | `email`, `user_name`, `url`, `domain_name`, `ipv4`, `ipv6`, `mac_address`, `slug` |
| Business | `company`, `catch_phrase`, `buzzwords`, `currency_code`, `price_tag`, `credit_card_number` |
| Identifiers | `uuid4`, `md5`, `sha1`, `sha256`, `ean13`, `isbn13`, `vin`, `license_plate` |
| Other | `phone_number`, `color_name`, `file_name`, `mime_type`, `month_name`, `time`, `timezone`, `word` |

The complete list is in `src/specification.zig`.
