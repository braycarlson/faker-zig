import csv
import sys

import faker_zig

from collections.abc import Callable

from faker_zig import Faker


ROW_COUNT = 3
SEED = 7

SCHEMA = """
auth_user.first_name = given_name
auth_user.last_name = family_name
auth_user.email = template('{{user_name}}@example.test')
partner.postal_or_zip_code = postcode
partner.phone_number = phone_number
human_resource_employee.birthday = date("1960-01-01", "2000-12-31")
human_resource_employment.compensation = integer(50000, 150000)
partner_contact.notes = sentence(word_count=8)
"""

SCHEMA_BROKEN = """
auth_user.first_name = given_name
human_resource_employment.compensation = integer(150000, 50000)
"""

SCHEMA_DUPLICATE = """
auth_user.first_name = given_name
auth_user.first_name = family_name
"""

SCHEMA_UNNAMED = """
auth_user.first_name = given_name
 = family_name
"""

SCHEMAS_BROKEN = (SCHEMA_BROKEN, SCHEMA_DUPLICATE, SCHEMA_UNNAMED)


class Schema:
    def __init__(self, source: str, generate: Callable[[str], str]) -> None:
        assert source

        columns = {}

        for line_number, line in enumerate(source.splitlines(), start=1):
            if not line.strip():
                continue

            name, separator, specification = line.partition('=')

            if not separator:
                message = f'{line_number}: no "=" between a column and its specification'
                raise SchemaError(message)

            column_name = name.strip()

            if not column_name:
                message = f'{line_number}: no column name before "="'
                raise SchemaError(message)

            if column_name in columns:
                message = f'{line_number}: the column "{column_name}" is defined twice'
                raise SchemaError(message)

            try:
                generate(specification)
            except faker_zig.Error as error:
                column = len(name) + len(separator) + (error.column or 0)
                message = f'{line_number}:{column}: {error.__doc__}'

                raise SchemaError(message) from error

            columns[column_name] = specification.strip()

        self.columns = columns


class SchemaError(Exception):
    pass


def main() -> None:
    fake = Faker('en_ca', seed=SEED)
    schema = Schema(SCHEMA, fake.generate)

    fake.seed(SEED)
    rows_write(schema.columns, fake.generate)

    refusals = tuple(refusal_of(source, fake.generate) for source in SCHEMAS_BROKEN)

    print(*refusals, sep='\n')


def refusal_of(source: str, generate: Callable[[str], str]) -> str:
    assert source in SCHEMAS_BROKEN

    try:
        schema = Schema(source, generate)
    except SchemaError as error:
        return f'\nthe broken schema is refused at {error}'
    else:
        message = f'the broken schema was accepted as {schema.columns}'
        raise AssertionError(message)


def rows_write(columns: dict[str, str], generate: Callable[[str], str]) -> None:
    assert columns

    rows = (
        {name: generate(specification) for name, specification in columns.items()}
        for _ in range(ROW_COUNT)
    )

    writer = csv.DictWriter(sys.stdout, fieldnames=list(columns))

    writer.writeheader()
    writer.writerows(rows)


if __name__ == '__main__':
    main()
