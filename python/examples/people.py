import datetime as dt

from typing import NamedTuple

from faker_zig import Faker


BIRTHDAY_MAX = dt.date(2000, 12, 31)
BIRTHDAY_MIN = dt.date(1960, 1, 1)
PERSON_COUNT = 5
SALARY_MAX = 150_000
SALARY_MIN = 50_000
SEED = 42
TODAY = dt.date(2026, 10, 24)


class Person(NamedTuple):
    name: str
    email: str
    phone: str
    job: str
    address: str
    birthday: dt.date
    salary: int


def main() -> None:
    fake = Faker('en_ca', seed=SEED)

    people = tuple(
        Person(
            name=fake.generate('name'),
            email=fake.unique('email'),
            phone=fake.generate('phone_number'),
            job=fake.generate('job'),
            address=fake.generate('address').replace('\n', ', '),
            birthday=fake.date(BIRTHDAY_MIN, BIRTHDAY_MAX),
            salary=fake.integer(SALARY_MIN, SALARY_MAX),
        )
        for _ in range(PERSON_COUNT)
    )

    texts = tuple(person_text(number, person) for number, person in enumerate(people, start=1))

    print(*texts, sep='\n')


def person_text(number: int, person: Person) -> str:
    assert number >= 1
    assert number <= PERSON_COUNT
    assert person.salary >= SALARY_MIN
    assert person.salary <= SALARY_MAX

    lines = (
        f'person {number}: {person.name}',
        f'  email    {person.email}',
        f'  phone    {person.phone}',
        f'  job      {person.job}',
        f'  address  {person.address}',
        f'  born     {person.birthday.isoformat()} (age {age_of(person.birthday)})',
        f'  salary   ${person.salary:,}',
    )

    return '\n'.join(lines)


def age_of(birthday: dt.date) -> int:
    assert birthday <= TODAY

    before_birthday = (TODAY.month, TODAY.day) < (birthday.month, birthday.day)
    result = TODAY.year - birthday.year - before_birthday

    assert result >= 0

    return result


if __name__ == '__main__':
    main()
