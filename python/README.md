# faker-zig for Python

A Python package for generating fake data with faker-zig.

```python
>>> import datetime
>>> from faker_zig import Faker
>>> fake = Faker('en_ca', seed=42)
>>> fake.generate('name')
'Denise Baker'
>>> fake.generate('integer(50000, 150000)')
'71840'
>>> fake.date(datetime.date(1960, 1, 1), datetime.date(2000, 12, 31))
datetime.date(1992, 10, 29)
```

The locale is `en_us` or `en_ca`, and the output is deterministic for a given locale and seed. The generators are listed in the [documentation](../docs/usage.md) of the Zig library.

| Method | Description |
|---|---|
| `generate(specification)` | A method that returns a value as a string. |
| `unique(specification)` | A method that returns a value that has not been returned before. |
| `unique_clear()` | A method that allows the previous values to be returned again. |
| `seed(value)` | A method that changes the seed. |
| `seed_key(key)` | A method that changes the seed based on a key. The same key produces the same value. |
| `integer(min, max)` | A method that returns a random integer. The maximum is included. |
| `date(min, max)` | A method that returns a random date. The maximum is included. |

`unique` can return up to 4096 values. After that, it raises `faker_zig.SeenExhausted` until you call `unique_clear`.

The exceptions are subclasses of `faker_zig.Error`. If a specification is invalid, the message contains the line and column of the error:

```python
>>> fake.generate('integer(150000, 50000)')
Traceback (most recent call last):
faker_zig.RangeInverted: 1:17: the minimum is greater than the maximum
```

## Building

| Command | Description |
|---|---|
| `zig build develop:faker_zig` | The package is built in `zig-out/python`. |
| `zig build example` | The scripts in `examples` are run. |
| `zig build test` | The tests are run with pytest. |
| `zig build wheel:faker_zig` | The wheels are built in `zig-out/dist`. |
