import datetime as dt
import re
import uuid

import pytest

import faker_zig

from collections.abc import Callable

from faker_zig import Faker


DATE_MAX = dt.date(2000, 12, 31)
DATE_MIN = dt.date(1960, 1, 1)
DRAW_COUNT = 200

SPECIFICATIONS = (
    'name',
    'email',
    'address',
    'integer(1, 9)',
    'decimal(0, 100, scale = 2)',
    'date("1960-01-01", "2000-12-31")',
    'paragraph',
    "template('{{given_name}}.{{family_name}}@example.test')",
)


def luhn_valid(digits: str) -> bool:
    assert digits.isascii()
    assert digits.isdigit()

    total = 0

    for index, character in enumerate(reversed(digits)):
        value = int(character)

        if index % 2 == 1:
            value = value * 2 - 9 if value > 4 else value * 2

        total += value

    return total % 10 == 0


def isbn13_valid(isbn: str) -> bool:
    assert isbn.isascii()

    digits = [int(character) for character in isbn if character.isdigit()]
    weighted = sum(digit * (3 if index % 2 else 1) for index, digit in enumerate(digits))

    return len(digits) == 13 and weighted % 10 == 0


def draws(generate: Callable[[str], str]) -> list[str]:
    return [generate(specification) for specification in SPECIFICATIONS * 5]


def test_seed_determines_every_value() -> None:
    first = draws(Faker('en_ca', seed=42).generate)
    second = draws(Faker('en_ca', seed=42).generate)
    other = draws(Faker('en_ca', seed=43).generate)

    assert first == second
    assert first != other


def test_seed_restarts_the_stream() -> None:
    fake = Faker(seed=9)
    before = draws(fake.generate)

    fake.seed(9)

    assert draws(fake.generate) == before


def test_seed_key_ignores_earlier_calls() -> None:
    fake = Faker(seed=5)

    fake.seed_key('ada@analytical.org')
    first = fake.generate('email')

    assert len(draws(fake.generate)) == len(SPECIFICATIONS) * 5

    fake.seed_key('grace@cobol.mil')
    other = fake.generate('email')

    fake.seed_key('ada@analytical.org')

    assert fake.generate('email') == first
    assert other != first


def test_locale_changes_the_postcode() -> None:
    canada = Faker('en_ca', seed=1)
    united_states = Faker('en_us', seed=1)

    for _ in range(DRAW_COUNT):
        assert re.fullmatch(r'[A-Z]\d[A-Z] ?\d[A-Z]\d', canada.generate('postcode'))
        assert re.fullmatch(r'\d{5}', united_states.generate('postcode'))


def test_locale_unknown_is_refused() -> None:
    with pytest.raises(ValueError, match='locale'):
        Faker('fr_fr')


def test_unique_never_repeats() -> None:
    fake = Faker(seed=3)
    emails = [fake.unique('email') for _ in range(DRAW_COUNT)]

    assert len(set(emails)) == DRAW_COUNT


def test_unique_exhausts_and_clears() -> None:
    fake = Faker(seed=3)

    assert {fake.unique('am_pm'), fake.unique('am_pm')} == {'AM', 'PM'}

    with pytest.raises(faker_zig.UniqueExhausted):
        fake.unique('am_pm')

    fake.unique_clear()

    assert fake.unique('am_pm') in {'AM', 'PM'}


def test_syntax_error_reports_its_position() -> None:
    with pytest.raises(faker_zig.RangeInverted) as caught:
        Faker().generate('integer(150000, 50000)')

    assert isinstance(caught.value, faker_zig.Error)
    assert caught.value.line == 1
    assert caught.value.column == 17
    assert str(caught.value) == '1:17: the minimum is greater than the maximum'


@pytest.mark.parametrize(
    ('specification', 'error'),
    [
        ('', faker_zig.NameMissing),
        ('nonsense', faker_zig.NameUnknown),
        ('integer(1, 2', faker_zig.ParenthesisUnclosed),
        ('integer(1, 2, 3)', faker_zig.ArgumentExtra),
        ('integer(min = 1, 2)', faker_zig.ArgumentOrder),
        ('numerify("###)', faker_zig.StringUnclosed),
        ('name trailing', faker_zig.TextTrailing),
    ],
)
def test_syntax_error_is_named(specification: str, error: type[faker_zig.Error]) -> None:
    assert specification not in SPECIFICATIONS
    assert error is not faker_zig.Error

    with pytest.raises(error):
        Faker().generate(specification)


def test_text_exhausted_leaves_the_stream_unchanged() -> None:
    fake = Faker(seed=11)
    control = Faker(seed=11)

    with pytest.raises(faker_zig.TextExhausted) as caught:
        fake.generate('paragraphs(1024)')

    assert caught.value.line is None
    assert fake.generate('name') == control.generate('name')


def test_generated_values_pass_their_checks() -> None:
    fake = Faker('en_us', seed=21)

    for _ in range(DRAW_COUNT):
        card = fake.generate('credit_card_number')
        identifier = uuid.UUID(fake.generate('uuid4'))
        number = int(fake.generate('integer(-5, 5)'))

        assert luhn_valid(card)
        assert identifier.version == 4
        assert isbn13_valid(fake.generate('isbn13'))
        assert -5 <= number <= 5


def test_integer_stays_in_range() -> None:
    fake = Faker(seed=8)
    values = {fake.integer(-3, 3) for _ in range(DRAW_COUNT)}

    assert values == set(range(-3, 4))
    assert fake.integer(-(2**63), 2**63 - 1) in range(-(2**63), 2**63)

    with pytest.raises(faker_zig.RangeInverted):
        fake.integer(5, 1)

    with pytest.raises(OverflowError):
        fake.integer(0, 2**63)


def test_date_stays_in_range() -> None:
    fake = Faker(seed=8)

    for _ in range(DRAW_COUNT):
        value = fake.date(DATE_MIN, DATE_MAX)

        assert type(value) is dt.date
        assert DATE_MIN <= value <= DATE_MAX

    assert fake.date(DATE_MIN, DATE_MIN) == DATE_MIN

    with pytest.raises(faker_zig.RangeInverted):
        fake.date(DATE_MAX, DATE_MIN)
