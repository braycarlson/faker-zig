from __future__ import annotations

import calendar
import functools
import math
import re

import faker

from dataclasses import dataclass
from fractions import Fraction
from pathlib import Path
from types import MappingProxyType
from typing_extensions import TYPE_CHECKING

from faker import Factory
from faker.providers.lorem.en_US import Provider as LoremEnglish
from faker.utils.datasets import add_ordereddicts

if TYPE_CHECKING:
    from typing_extensions import Callable, Sequence


ASCII_PRINTABLE_MAX = 0x7E
ASCII_PRINTABLE_MIN = 0x20
COLUMN_COUNT_MAX = 100
FAKER_VERSION = '40.43.0'
INDENT_WIDTH = 4
LOCALE_DIRECTORY = Path(__file__).resolve().parent.parent / 'src' / 'locale'
LOCALE_ROOT = LOCALE_DIRECTORY.parent / 'locale.zig'
LOCALES = ('en_CA', 'en_US')
PROVIDER_PACKAGE = 'faker.providers'
STEP_COUNT_MAX = 1_000_000
WEIGHT_MAX = 2**32 - 1
WEIGHT_SCALE = 10**9

AFFIX_FIELDS = (
    ('name_prefixes', 'prefix', ''),
    ('name_prefixes_female', 'prefix', 'female'),
    ('name_prefixes_male', 'prefix', 'male'),
    ('name_prefixes_nonbinary', 'prefix', 'nonbinary'),
    ('name_suffixes', 'suffix', ''),
    ('name_suffixes_female', 'suffix', 'female'),
    ('name_suffixes_male', 'suffix', 'male'),
    ('name_suffixes_nonbinary', 'suffix', 'nonbinary'),
)

ARRAY_FIELDS = (
    ('buzzwords', 'company', 'bsWords'),
    ('catch_phrase_words', 'company', 'catch_phrase_words'),
)

CATEGORY_FIELDS = (
    ('file_extensions', 'file', 'file_extensions'),
    ('mime_types', 'file', 'mime_types'),
)

MILITARY_FIELDS = (
    ('military_apo_format', 'military_apo_format', 'string'),
    ('military_dpo_format', 'military_dpo_format', 'string'),
    ('military_ship_prefixes', 'military_ship_prefix', 'Table'),
    ('military_state_codes', 'military_state_abbr', 'Table'),
)

PRICE_PREFIXES = MappingProxyType(
    {
        'en_CA': '$\N{NO-BREAK SPACE}',
        'en_US': '$',
    },
)

SIMPLE_FIELDS = (
    ('address_formats', 'address', 'address_formats', 'AddressFormats'),
    ('address_secondary_formats', 'address', 'secondary_address_formats', 'Table'),
    ('building_number_formats', 'address', 'building_number_formats', 'Table'),
    ('centuries', 'date_time', 'centuries', 'Table'),
    ('city_formats', 'address', 'city_formats', 'CityFormats'),
    ('city_prefixes', 'address', 'city_prefixes', 'Table'),
    ('city_suffixes', 'address', 'city_suffixes', 'Table'),
    ('color_names_safe', 'color', 'safe_colors', 'Table'),
    ('company_formats', 'company', 'formats', 'CompanyFormats'),
    ('company_suffixes', 'company', 'company_suffixes', 'Table'),
    ('countries', 'address', 'countries', 'Table'),
    ('country_calling_codes', 'phone_number', 'country_calling_codes', 'Table'),
    ('domain_names_safe', 'internet', 'safe_domain_names', 'Table'),
    ('email_domains_free', 'internet', 'free_email_domains', 'Table'),
    ('family_names', 'person', 'last_names', 'Table'),
    ('given_names', 'person', 'first_names', 'Table'),
    ('given_names_female', 'person', 'first_names_female', 'Table'),
    ('given_names_male', 'person', 'first_names_male', 'Table'),
    ('given_names_nonbinary', 'person', 'first_names_nonbinary', 'Table'),
    ('hostname_prefixes', 'internet', 'hostname_prefixes', 'Table'),
    ('http_methods', 'internet', 'http_methods', 'Table'),
    ('jobs', 'job', 'jobs', 'Table'),
    ('language_names', 'person', 'language_names', 'Table'),
    ('license_plate_formats', 'automotive', 'license_formats', 'Table'),
    ('msisdn_formats', 'phone_number', 'msisdn_formats', 'Table'),
    ('name_formats', 'person', 'formats', 'NameFormats'),
    ('name_formats_female', 'person', 'formats_female', 'NameFormats'),
    ('name_formats_male', 'person', 'formats_male', 'NameFormats'),
    ('name_formats_nonbinary', 'person', 'formats_nonbinary', 'NameFormats'),
    ('phone_number_formats', 'phone_number', 'formats', 'Table'),
    ('price_formats', 'currency', 'price_formats', 'Table'),
    ('street_address_formats', 'address', 'street_address_formats', 'StreetAddressFormats'),
    ('street_name_formats', 'address', 'street_name_formats', 'StreetNameFormats'),
    ('street_suffixes', 'address', 'street_suffixes', 'Table'),
    ('top_level_domains', 'internet', 'tlds', 'Table'),
    ('uri_extensions', 'internet', 'uri_extensions', 'Table'),
    ('uri_pages', 'internet', 'uri_pages', 'Table'),
    ('uri_paths', 'internet', 'uri_paths', 'Table'),
    ('url_formats', 'internet', 'url_formats', 'URLFormats'),
    ('user_name_formats', 'internet', 'user_name_formats', 'UserNameFormats'),
    ('words', 'lorem', 'word_list', 'Table'),
)

SSN_SCHEMES = MappingProxyType(
    {
        'en_CA': 'canada',
        'en_US': 'united_states',
    },
)

TABLE_SHARED = MappingProxyType(
    {
        'words_slug': 'words',
    },
)

TOKENS = MappingProxyType(
    {
        'AddressFormats': MappingProxyType(
            {
                'city': 'city',
                'last_name': 'family',
                'military_apo': 'military_apo',
                'military_dpo': 'military_dpo',
                'military_ship': 'military_ship',
                'military_state': 'military_state',
                'postalcode': 'postcode',
                'postcode': 'postcode',
                'province_abbr': 'region_code',
                'state_abbr': 'region_code',
                'street_address': 'street_address',
            },
        ),
        'CityFormats': MappingProxyType(
            {
                'city_prefix': 'prefix',
                'city_suffix': 'suffix',
                'first_name': 'given',
                'last_name': 'family',
            },
        ),
        'CompanyFormats': MappingProxyType(
            {
                'company_suffix': 'suffix',
                'last_name': 'family',
            },
        ),
        'NameFormats': MappingProxyType(
            {
                'first_name': 'given',
                'first_name_female': 'given_female',
                'first_name_male': 'given_male',
                'first_name_nonbinary': 'given_nonbinary',
                'last_name': 'family',
                'prefix': 'prefix',
                'prefix_female': 'prefix_female',
                'prefix_male': 'prefix_male',
                'prefix_nonbinary': 'prefix_nonbinary',
                'suffix': 'suffix',
                'suffix_female': 'suffix_female',
                'suffix_male': 'suffix_male',
                'suffix_nonbinary': 'suffix_nonbinary',
            },
        ),
        'StreetAddressFormats': MappingProxyType(
            {
                'building_number': 'building_number',
                'secondary_address': 'secondary',
                'street_name': 'street_name',
            },
        ),
        'StreetNameFormats': MappingProxyType(
            {
                'first_name': 'given',
                'last_name': 'family',
                'street_suffix': 'suffix',
            },
        ),
        'URLFormats': MappingProxyType(
            {
                'domain_name': 'domain_name',
            },
        ),
        'UserNameFormats': MappingProxyType(
            {
                'first_name': 'given',
                'last_name': 'family',
            },
        ),
    },
)

TOKEN_PATTERN = re.compile(r'\{\{\s*(\w+)\s*\}\}')
ZIG_ESCAPES = MappingProxyType({'"': '\\"', '\\': '\\\\', '\n': '\\n'})

type Resolution = tuple[str, str, Node]
type Resolver = Callable[[Locale], Resolution]
type Step = str | LineBreak | Placement


def main() -> None:
    outputs = generate()

    LOCALE_DIRECTORY.mkdir(parents=True, exist_ok=True)

    for stale in LOCALE_DIRECTORY.glob('*.zig'):
        if stale not in outputs:
            stale.unlink()

    for path, content in outputs.items():
        for number, line in enumerate(content.splitlines(), start=1):
            if len(line) > COLUMN_COUNT_MAX:
                message = f'{path.name}:{number} is {len(line)} columns'
                raise ValueError(message)

        path.write_text(content, encoding='utf-8', newline='\n')


class Node:
    def flatten(self) -> str:
        pieces = []
        pending = [self]

        for _ in range(STEP_COUNT_MAX):
            if not pending:
                break

            item = pending.pop()

            if isinstance(item, str):
                pieces.append(item)
            else:
                parts = item.parts()

                pending.extend(reversed(parts))
        else:
            message = f'a {type(self).__name__} takes over {STEP_COUNT_MAX} steps to flatten'
            raise ValueError(message)

        return ''.join(pieces)

    def parts(self) -> list[str | Node]:
        raise NotImplementedError

    def render(self, *, head: str, tail_width: int) -> list[str]:
        assert head
        assert '\n' not in head
        assert tail_width >= 0

        lines = [head]
        pending = [Placement(self, 0, tail_width)]

        for _ in range(STEP_COUNT_MAX):
            if not pending:
                break

            step = pending.pop()

            if isinstance(step, str):
                lines[-1] += step
            elif isinstance(step, LineBreak):
                lines.append(' ' * step.indent)
            else:
                steps = placement_steps(step, start=len(lines[-1]))

                pending.extend(reversed(steps))
        else:
            message = f'a {type(self).__name__} takes over {STEP_COUNT_MAX} steps to render'
            raise ValueError(message)

        return lines


@dataclass(frozen=True)
class Raw(Node):
    text: str

    def parts(self) -> list[str | Node]:
        return [self.text]


@dataclass(frozen=True)
class String(Node):
    value: str

    def parts(self) -> list[str | Node]:
        pieces = [zig_character(character) for character in self.value]
        return ['"' + ''.join(pieces) + '"']


@dataclass(frozen=True)
class Field(Node):
    name: str
    value: Node

    def parts(self) -> list[str | Node]:
        return [f'.{self.name} = ', self.value]


@dataclass(frozen=True)
class Literal(Node):
    items: tuple[Node, ...]

    def parts(self) -> list[str | Node]:
        if not self.items:
            return ['.{}']

        if len(self.items) == 1:
            if not isinstance(self.items[0], Field):
                return ['.{', self.items[0], '}']

        parts = ['.{ ']

        for index, item in enumerate(self.items):
            if index > 0:
                parts.append(', ')

            parts.append(item)

        parts.append(' }')

        return parts


@dataclass(frozen=True)
class Call(Node):
    head: str
    argument: Node
    tail: str

    def parts(self) -> list[str | Node]:
        return [self.head, self.argument, self.tail]


@dataclass(frozen=True)
class Declaration:
    kind: str
    module: str
    name: str
    value: Node


@dataclass(frozen=True)
class LineBreak:
    indent: int


@dataclass(frozen=True)
class Placement:
    node: Node
    indent: int
    tail_width: int


class Locale:
    def __init__(self, code: str) -> None:
        assert code in LOCALES

        self.code = code
        self.generator = Factory.create(code)

    def provider(self, name: str) -> object:
        assert name
        assert '.' not in name

        path = f'{PROVIDER_PACKAGE}.{name}'

        for provider in self.generator.get_providers():
            if provider.__provider__ == path:
                return provider

        message = f'{self.code} has no {name} provider'
        raise LookupError(message)

    def language(self, name: str) -> str:
        assert name
        assert '.' not in name

        provider = self.provider(name)
        language = provider.__lang__

        if language is None:
            message = f'{self.code} {name} provider has no language'
            raise LookupError(message)

        return language


def module_of(provider: object, attribute: str) -> str:
    assert provider.__provider__.startswith(PROVIDER_PACKAGE)
    assert attribute.isidentifier()

    for provider_class in type(provider).__mro__:
        if attribute in vars(provider_class):
            return module_key(provider_class.__module__)

    message = f'{type(provider).__module__} does not define {attribute}'
    raise AttributeError(message)


def module_key(module: str) -> str:
    assert module.startswith(PROVIDER_PACKAGE)

    last = module.rsplit('.', 1)[-1]

    if re.fullmatch(r'[a-z]{2}(_[A-Z]{2})?', last):
        return last.lower()

    return 'base'


def table_name(field: str) -> str:
    assert field.isidentifier()

    return TABLE_SHARED.get(field, field)


def zig_character(character: str) -> str:
    assert len(character) == 1

    if character in ZIG_ESCAPES:
        return ZIG_ESCAPES[character]

    code = ord(character)

    if code in range(ASCII_PRINTABLE_MIN, ASCII_PRINTABLE_MAX + 1):
        return character

    return f'\\u{{{code:x}}}'


def placement_steps(placement: Placement, *, start: int) -> list[Step]:
    assert placement.indent >= 0
    assert placement.tail_width >= 0
    assert start >= 0

    node = placement.node
    flat = node.flatten()

    if start + len(flat) + placement.tail_width <= COLUMN_COUNT_MAX:
        return [flat]

    if isinstance(node, Field):
        value = Placement(node.value, placement.indent, placement.tail_width)
        return [f'.{node.name} = ', value]

    if isinstance(node, Call):
        tail_width = len(node.tail) + placement.tail_width
        argument = Placement(node.argument, placement.indent, tail_width)

        return [node.head, argument, node.tail]

    if isinstance(node, Literal):
        return literal_steps(node, indent=placement.indent)

    message = f'{flat} does not fit in {COLUMN_COUNT_MAX} columns'
    raise ValueError(message)


def literal_steps(node: Literal, *, indent: int) -> list[Step]:
    assert node.items
    assert indent >= 0
    assert indent % INDENT_WIDTH == 0

    inner = indent + INDENT_WIDTH
    steps = ['.{']

    for item in node.items:
        line_break = LineBreak(inner)
        placement = Placement(item, inner, 1)
        item_steps = (line_break, placement, ',')

        steps.extend(item_steps)

    closing = LineBreak(indent)
    closing_steps = (closing, '}')

    steps.extend(closing_steps)

    return steps


def integer_weights(weights: Sequence[float]) -> list[int]:
    assert weights

    fractions = [Fraction(repr(weight)) for weight in weights]
    denominators = [fraction.denominator for fraction in fractions]
    denominator = math.lcm(*denominators)
    integers = [int(fraction * denominator) for fraction in fractions]
    divisor = math.gcd(*integers)
    result = [integer // divisor for integer in integers]

    if max(result) > WEIGHT_MAX:
        result = [round(weight * WEIGHT_SCALE) for weight in weights]

    if min(result) <= 0:
        message = f'a weight rounds to zero in {weights}'
        raise ValueError(message)

    return result


def weighted_entry(item: Node, weight: int) -> Node:
    assert not isinstance(item, Field)
    assert weight > 0

    item_field = Field('item', item)
    weight_raw = Raw(str(weight))
    weight_field = Field('weight', weight_raw)
    fields = (item_field, weight_field)

    return Literal(fields)


def table_call(kind: str, items: Sequence[Node]) -> Node:
    assert kind in ('uniform', 'weighted')
    assert items

    elements = tuple(items)
    argument = Literal(elements)

    return Call(f'.{kind}(&', argument, ')')


def text_table(values: object) -> Node:
    assert values
    assert not isinstance(values, str)

    if isinstance(values, dict):
        weights = integer_weights(list(values.values()))
        keys = [String(key) for key in values]
        entries = [weighted_entry(key, weight) for key, weight in zip(keys, weights, strict=True)]

        return table_call('weighted', entries)

    items = [String(value) for value in values]
    return table_call('uniform', items)


def format_rewrite(*, source: str, kind: str) -> str:
    assert source
    assert kind in TOKENS

    replace = functools.partial(format_rewrite_token, source=source, kind=kind)
    result = TOKEN_PATTERN.sub(replace, source)

    if result.count('{{') != result.count('}}'):
        message = f'{source!r} holds a token the pattern did not read'
        raise ValueError(message)

    return result


def format_rewrite_token(match: re.Match[str], *, source: str, kind: str) -> str:
    assert match.re is TOKEN_PATTERN
    assert match.string == source
    assert kind in TOKENS

    tokens = TOKENS[kind]
    name = match.group(1)

    if name not in tokens:
        message = f'{kind} has no token for {name} in {source!r}'
        raise KeyError(message)

    return '{{' + tokens[name] + '}}'


def format_parse(*, source: str, kind: str) -> Node:
    assert source
    assert kind in TOKENS

    rewritten = format_rewrite(source=source, kind=kind)
    string = String(rewritten)

    return Call('.parse(', string, ')')


def format_table(values: object, kind: str) -> Node:
    assert values
    assert not isinstance(values, str)
    assert kind in TOKENS

    if isinstance(values, dict):
        weights = integer_weights(list(values.values()))
        formats = [format_parse(source=key, kind=kind) for key in values]

        entries = [
            weighted_entry(format_node, weight)
            for format_node, weight in zip(formats, weights, strict=True)
        ]

        return table_call('weighted', entries)

    formats = [format_parse(source=value, kind=kind) for value in values]
    return table_call('uniform', formats)


def table_of_tables(categories: dict[str, Sequence[str]]) -> Node:
    assert categories

    tables = [text_table(values) for values in categories.values()]
    return table_call('uniform', tables)


def strings(values: Sequence[str]) -> Node:
    assert values
    assert all(values)

    items = tuple(String(value) for value in values)
    return Literal(items)


def record(fields: Sequence[tuple[str, Node]]) -> Node:
    assert fields
    assert len({name for name, _ in fields}) == len(fields)

    nodes = tuple(Field(name, value) for name, value in fields)
    return Literal(nodes)


def affixes_effective(person: object, kind: str) -> object:
    assert person.__provider__ == f'{PROVIDER_PACKAGE}.person'
    assert kind in ('prefix', 'suffix')

    plural = f'{kind}es'

    if hasattr(person, plural):
        return getattr(person, plural)

    genders = [f'{plural}_male', f'{plural}_female', f'{plural}_nonbinary']

    if all(hasattr(person, gender) for gender in genders):
        tables = [getattr(person, gender) for gender in genders]
        return add_ordereddicts(*tables)

    message = f'{type(person).__module__} has no single {kind} distribution'
    raise LookupError(message)


def affixes_gendered(person: object, *, kind: str, gender: str) -> object:
    assert person.__provider__ == f'{PROVIDER_PACKAGE}.person'
    assert kind in ('prefix', 'suffix')
    assert gender in ('female', 'male', 'nonbinary')

    attribute = f'{kind}es_{gender}'

    if hasattr(person, attribute):
        return getattr(person, attribute)

    return affixes_effective(person, kind)


def postcode_scheme(locale: Locale) -> Node:
    assert locale.code in LOCALES

    language = locale.language('address')

    if language == 'en_CA':
        address = locale.provider('address')
        formats = text_table(address.postal_code_formats)
        alphabet = ''.join(address.postal_code_letters)
        letters = String(alphabet)
        lettered_fields = [('formats', formats), ('letters', letters)]
        lettered = record(lettered_fields)
        scheme_fields = [('lettered', lettered)]

        return record(scheme_fields)

    if language == 'en_US':
        padded_fields = [
            ('digit_count', Raw('5')),
            ('max', Raw('99950')),
            ('min', Raw('501')),
        ]

        padded = record(padded_fields)
        scheme_fields = [('padded', padded)]

        return record(scheme_fields)

    message = f'no postcode scheme is known for {language}'
    raise LookupError(message)


def region_codes(address: object) -> tuple[str, list[str]]:
    assert address.__provider__ == f'{PROVIDER_PACKAGE}.address'

    if hasattr(address, 'states_abbr'):
        codes = [
            *address.states_abbr,
            *address.territories_abbr,
            *address.freely_associated_states_abbr,
        ]

        return module_of(address, 'states_abbr'), codes

    return module_of(address, 'provinces_abbr'), list(address.provinces_abbr)


def regions(address: object) -> tuple[str, list[str]]:
    assert address.__provider__ == f'{PROVIDER_PACKAGE}.address'

    if hasattr(address, 'states'):
        return module_of(address, 'states'), list(address.states)

    return module_of(address, 'provinces'), list(address.provinces)


def country_records(date_time: object) -> Node:
    assert date_time.__provider__ == f'{PROVIDER_PACKAGE}.date_time'

    records = []

    for country in date_time.countries:
        timezones = text_table(country.timezones)

        fields = [
            ('code_alpha2', String(country.alpha_2_code)),
            ('code_alpha3', String(country.alpha_3_code)),
            ('timezones', timezones),
        ]

        records.append(record(fields))

    return table_call('uniform', records)


def credit_cards(credit_card: object) -> Node:
    assert credit_card.__provider__ == f'{PROVIDER_PACKAGE}.credit_card'

    records = []

    for card in credit_card.credit_card_types.values():
        prefixes = text_table(card.prefixes)

        fields = [
            ('length', Raw(str(card.length))),
            ('name', String(card.name)),
            ('prefixes', prefixes),
            ('security_code_length', Raw(str(card.security_code_length))),
        ]

        records.append(record(fields))

    return table_call('uniform', records)


def currencies(currency: object) -> Node:
    assert currency.__provider__ == f'{PROVIDER_PACKAGE}.currency'

    records = []

    for code, name in currency.currencies:
        fields = [('code', String(code)), ('name', String(name))]

        records.append(record(fields))

    return table_call('uniform', records)


def isbn_group(group: str, rules: Sequence[tuple[str, str, int]]) -> Node:
    assert group.isdigit()
    assert rules

    rule_nodes = []

    for minimum, maximum, length in rules:
        fields = [
            ('max', String(maximum)),
            ('min', String(minimum)),
            ('registrant_length', Raw(str(length))),
        ]

        rule_nodes.append(record(fields))

    rule_literal = Literal(tuple(rule_nodes))
    rules_pointer = Call('&', rule_literal, '')
    fields = [('element', String(group)), ('rules', rules_pointer)]

    return record(fields)


def isbn_prefixes(isbn: object) -> Node:
    assert isbn.__provider__ == f'{PROVIDER_PACKAGE}.isbn'

    prefixes = []

    for ean, groups in isbn.rules.items():
        group_nodes = [isbn_group(group, rules) for group, rules in groups.items()]
        groups_table = table_call('uniform', group_nodes)
        fields = [('ean', String(ean)), ('groups', groups_table)]

        prefixes.append(record(fields))

    return table_call('uniform', prefixes)


def military(address: object, *, attribute: str, kind: str) -> tuple[str, Node]:
    assert address.__provider__ == f'{PROVIDER_PACKAGE}.address'
    assert attribute.startswith('military_')
    assert kind in ('string', 'Table')

    if hasattr(address, attribute):
        value = getattr(address, attribute)
        module = module_of(address, attribute)

        if kind == 'string':
            return module, String(value)

        return module, text_table(value)

    module = module_key(type(address).__module__)

    if kind == 'string':
        return module, String('')

    return module, Raw('.empty')


def simple(*, provider: str, attribute: str, kind: str) -> Resolver:
    assert provider.isidentifier()
    assert attribute.isidentifier()
    assert kind in {'Table', *TOKENS}

    def resolve(locale: Locale) -> Resolution:
        assert locale.code in LOCALES

        source = locale.provider(provider)
        values = getattr(source, attribute)
        module = module_of(source, attribute)

        if kind == 'Table':
            return module, kind, text_table(values)

        return module, f'Corpus.{kind}', format_table(values, kind)

    return resolve


def array_resolver(*, provider: str, attribute: str) -> Resolver:
    assert provider.isidentifier()
    assert attribute.isidentifier()

    def resolve(locale: Locale) -> Resolution:
        assert locale.code in LOCALES

        source = locale.provider(provider)
        lists = getattr(source, attribute)
        tables = tuple(text_table(values) for values in lists)
        node = Literal(tables)
        kind = f'[{len(lists)}]Table'

        return module_of(source, attribute), kind, node

    return resolve


def calendar_resolver(kind: str, values: list[str]) -> Resolver:
    assert kind == f'[{len(values)}][]const u8'

    def resolve(locale: Locale) -> Resolution:
        assert locale.code in LOCALES

        return 'base', kind, strings(values)

    return resolve


def categories_resolver(*, provider: str, attribute: str) -> Resolver:
    assert provider.isidentifier()
    assert attribute.isidentifier()

    def resolve(locale: Locale) -> Resolution:
        assert locale.code in LOCALES

        source = locale.provider(provider)
        categories = getattr(source, attribute)
        node = table_of_tables(categories)

        return module_of(source, attribute), 'TableType(Table)', node

    return resolve


def record_resolver(
    *,
    provider: str,
    attribute: str,
    kind: str,
    build: Callable[[object], Node],
) -> Resolver:
    assert provider.isidentifier()
    assert attribute.isidentifier()
    assert kind.startswith('TableType(Corpus.')

    def resolve(locale: Locale) -> Resolution:
        assert locale.code in LOCALES

        source = locale.provider(provider)
        return module_of(source, attribute), kind, build(source)

    return resolve


def affix_resolver(*, kind: str, gender: str) -> Resolver:
    assert kind in ('prefix', 'suffix')
    assert gender in ('', 'female', 'male', 'nonbinary')

    def resolve(locale: Locale) -> Resolution:
        assert locale.code in LOCALES

        person = locale.provider('person')
        source = f'{kind}es_male'

        if gender:
            values = affixes_gendered(person, kind=kind, gender=gender)
        else:
            values = affixes_effective(person, kind)

        return module_of(person, source), 'Table', text_table(values)

    return resolve


def military_resolver(*, attribute: str, kind: str) -> Resolver:
    assert attribute.startswith('military_')
    assert kind in ('string', 'Table')

    def resolve(locale: Locale) -> Resolution:
        assert locale.code in LOCALES

        address = locale.provider('address')
        module, node = military(address, attribute=attribute, kind=kind)
        zig_kind = '[]const u8' if kind == 'string' else 'Table'

        return module, zig_kind, node

    return resolve


def color_names(locale: Locale) -> Resolution:
    assert locale.code in LOCALES

    color = locale.provider('color')
    names = list(color.all_colors.keys())

    return module_of(color, 'all_colors'), 'Table', text_table(names)


def postcode_resolver(locale: Locale) -> Resolution:
    assert locale.code in LOCALES

    address = locale.provider('address')
    module = module_key(type(address).__module__)

    return module, 'Corpus.Postcode', postcode_scheme(locale)


def price_prefix_resolver(locale: Locale) -> Resolution:
    assert locale.code in LOCALES

    currency = locale.provider('currency')
    language = locale.language('currency')
    module = module_key(type(currency).__module__)

    return module, '[]const u8', String(PRICE_PREFIXES[language])


def region_codes_resolver(locale: Locale) -> Resolution:
    assert locale.code in LOCALES

    module, codes = region_codes(locale.provider('address'))
    return module, 'Table', text_table(codes)


def regions_resolver(locale: Locale) -> Resolution:
    assert locale.code in LOCALES

    module, names = regions(locale.provider('address'))
    return module, 'Table', text_table(names)


def ssn_resolver(locale: Locale) -> Resolution:
    assert locale.code in LOCALES

    ssn = locale.provider('ssn')
    language = locale.language('ssn')
    module = module_key(type(ssn).__module__)

    return module, 'Corpus.SSNScheme', Raw(f'.{SSN_SCHEMES[language]}')


def words_slug(locale: Locale) -> Resolution:
    assert locale.code in LOCALES

    return 'en_us', 'Table', text_table(LoremEnglish.word_list)


def resolvers() -> dict[str, Resolver]:
    affix = {
        field: affix_resolver(kind=kind, gender=gender) for field, kind, gender in AFFIX_FIELDS
    }

    array = {
        field: array_resolver(provider=provider, attribute=attribute)
        for field, provider, attribute in ARRAY_FIELDS
    }

    category = {
        field: categories_resolver(provider=provider, attribute=attribute)
        for field, provider, attribute in CATEGORY_FIELDS
    }

    military_by_field = {
        field: military_resolver(attribute=attribute, kind=kind)
        for field, attribute, kind in MILITARY_FIELDS
    }

    simple_by_field = {
        field: simple(provider=provider, attribute=attribute, kind=kind)
        for field, provider, attribute, kind in SIMPLE_FIELDS
    }

    custom = resolvers_custom()
    groups = (affix, array, category, military_by_field, simple_by_field, custom)
    result = {}

    for group in groups:
        result |= group

    return result


def resolvers_custom() -> dict[str, Resolver]:
    return {
        'color_names': color_names,
        'country_records': record_resolver(
            provider='date_time',
            attribute='countries',
            kind='TableType(Corpus.CountryRecord)',
            build=country_records,
        ),
        'credit_cards': record_resolver(
            provider='credit_card',
            attribute='credit_card_types',
            kind='TableType(Corpus.CreditCard)',
            build=credit_cards,
        ),
        'currencies': record_resolver(
            provider='currency',
            attribute='currencies',
            kind='TableType(Corpus.Currency)',
            build=currencies,
        ),
        'day_names': calendar_resolver('[7][]const u8', list(calendar.day_name)),
        'isbn_prefixes': record_resolver(
            provider='isbn',
            attribute='rules',
            kind='TableType(Corpus.ISBNPrefix)',
            build=isbn_prefixes,
        ),
        'month_names': calendar_resolver('[12][]const u8', list(calendar.month_name)[1:]),
        'postcode': postcode_resolver,
        'price_prefix': price_prefix_resolver,
        'region_codes': region_codes_resolver,
        'regions': regions_resolver,
        'ssn': ssn_resolver,
        'words_slug': words_slug,
    }


def declaration_render(declaration: Declaration) -> list[str]:
    assert declaration.name.isidentifier()
    assert declaration.kind

    head = f'pub const {declaration.name}: {declaration.kind} = '
    lines = declaration.value.render(head=head, tail_width=1)
    lines[-1] = lines[-1] + ';'

    return lines


def aliases_of(declarations: Sequence[Declaration]) -> list[str]:
    assert declarations

    kinds = ' '.join(declaration.kind for declaration in declarations)
    values = ' '.join(declaration.value.flatten() for declaration in declarations)
    aliases = []

    if 'Corpus.' in kinds:
        aliases.append('const Corpus = corpus_module.Corpus;')

    if re.search(r'(?<![A-Za-z.(])Table(?![A-Za-z])', kinds + ' ' + values):
        aliases.append('const Table = corpus_module.Table;')

    if 'TableType(' in kinds:
        aliases.append('const TableType = corpus_module.TableType;')

    return aliases


def module_render(declarations: Sequence[Declaration]) -> str:
    assert declarations
    assert len({declaration.name for declaration in declarations}) == len(declarations)

    rendered = [declaration_render(declaration) for declaration in declarations]
    lines = ['const corpus_module = @import("../corpus.zig");']
    aliases = aliases_of(declarations)

    if aliases:
        lines.append('')
        lines.extend(aliases)

    blank_pending = True

    for declaration_lines in rendered:
        multiline = len(declaration_lines) > 1

        if multiline:
            blank_pending = True

        if blank_pending:
            lines.append('')

        lines.extend(declaration_lines)
        blank_pending = multiline

    return '\n'.join(lines) + '\n'


def corpus_render(code: str, fields: dict[str, tuple[str, str]]) -> list[str]:
    assert code in LOCALES
    assert fields

    name = code.lower()
    lines = [f'const corpus_{name}: Corpus = .{{']

    for field, (module, table) in sorted(fields.items()):
        line = f'    .{field} = {module}.{table},'

        lines.append(line)

    lines.append('};')

    return lines


def locale_render(names: Sequence[str]) -> list[str]:
    assert names
    assert all(name.isidentifier() for name in names)

    lines = ['pub const Locale = enum {']

    lines.extend(f'    {name},' for name in names)

    header = [
        '',
        '    pub fn corpus(locale: Locale) *const Corpus {',
        '        assert(@backingInt(locale) < std.enums.values(Locale).len);',
        '',
        '        const result: *const Corpus = switch (locale) {',
    ]

    lines.extend(header)
    lines.extend(f'            .{name} => &corpus_{name},' for name in names)

    footer = [
        '        };',
        '',
        '        assert(result.given_names.items.len > 0);',
        '',
        '        return result;',
        '    }',
        '};',
    ]

    lines.extend(footer)

    return lines


def root_render(modules: Sequence[str], corpora: dict[str, dict[str, tuple[str, str]]]) -> str:
    assert modules
    assert set(corpora) == set(LOCALES)

    codes = sorted(corpora)
    names = [code.lower() for code in codes]
    lines = ['const std = @import("std");', '', 'const corpus_module = @import("corpus.zig");']

    lines.extend(f'const {module} = @import("locale/{module}.zig");' for module in sorted(modules))

    aliases = [
        '',
        'const assert = std.debug.assert;',
        '',
        'const Corpus = corpus_module.Corpus;',
        '',
    ]

    lines.extend(aliases)
    lines.extend(locale_render(names))

    for code in codes:
        lines.append('')
        lines.extend(corpus_render(code, corpora[code]))

    lines.extend(['', 'comptime {'])
    lines.extend(f'    Corpus.validate(&corpus_{name});' for name in names)
    lines.append('}')

    return '\n'.join(lines) + '\n'


def generate() -> dict[Path, str]:
    if faker.VERSION != FAKER_VERSION:
        message = f'faker {faker.VERSION} is installed; the tables come from {FAKER_VERSION}'
        raise RuntimeError(message)

    declarations: dict[tuple[str, str], Declaration] = {}
    corpora: dict[str, dict[str, tuple[str, str]]] = {}

    for code in LOCALES:
        locale = Locale(code)
        resolved = locale_resolve(locale)

        corpora[code] = {
            field: (declaration.module, declaration.name) for field, declaration in resolved.items()
        }

        for declaration in resolved.values():
            key = (declaration.module, declaration.name)
            existing = declarations.setdefault(key, declaration)

            if existing != declaration:
                message = f'{declaration.module}.{declaration.name} differs between locales'
                raise ValueError(message)

    modules: dict[str, list[Declaration]] = {}

    for (module, _), declaration in sorted(declarations.items()):
        modules.setdefault(module, []).append(declaration)

    outputs = {
        LOCALE_DIRECTORY / f'{module}.zig': module_render(entries)
        for module, entries in modules.items()
    }

    outputs[LOCALE_ROOT] = root_render(list(modules), corpora)
    return outputs


def locale_resolve(locale: Locale) -> dict[str, Declaration]:
    assert locale.code in LOCALES

    declarations = {}

    for field, resolve in resolvers().items():
        module, kind, value = resolve(locale)

        declarations[field] = Declaration(kind, module, table_name(field), value)

    return declarations


if __name__ == '__main__':
    main()
