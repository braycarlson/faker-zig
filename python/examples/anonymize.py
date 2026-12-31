from dataclasses import dataclass
from typing import NamedTuple

from faker_zig import Faker


@dataclass(frozen=True)
class Anonymizer:
    fake: Faker

    def replacement(self, *, original: str, specification: str) -> str:
        assert original
        assert specification

        self.fake.seed_key(original)

        return self.fake.generate(specification)


class Order(NamedTuple):
    identifier: int
    email: str
    total: int


class User(NamedTuple):
    identifier: int
    name: str
    email: str


SEED = 2026

ORDERS = (
    Order(100, 'grace@cobol.mil', 42),
    Order(101, 'ada@analytical.org', 17),
    Order(102, 'grace@cobol.mil', 99),
)

USERS = (
    User(1, 'Ada Lovelace', 'ada@analytical.org'),
    User(2, 'Grace Hopper', 'grace@cobol.mil'),
    User(3, 'Alan Turing', 'alan@bletchley.uk'),
)


def main() -> None:
    fake = Faker('en_us', seed=SEED)
    anonymizer = Anonymizer(fake)

    users = tuple(
        User(
            user.identifier,
            anonymizer.replacement(original=user.name, specification='name'),
            anonymizer.replacement(original=user.email, specification='email'),
        )
        for user in USERS
    )

    orders = tuple(
        Order(
            order.identifier,
            anonymizer.replacement(original=order.email, specification='email'),
            order.total,
        )
        for order in ORDERS
    )

    user_lines = tuple(f'user  {user.identifier}  {user.name:<20} {user.email}' for user in users)

    order_lines = tuple(
        f'order {order.identifier}  {order.email:<28} total {order.total}' for order in orders
    )

    print(*user_lines, *order_lines, sep='\n')

    anonymous = join(users=users, orders=orders)
    original = join(users=USERS, orders=ORDERS)

    if anonymous != original:
        message = f'the anonymized join {anonymous} differs from the original {original}'
        raise AssertionError(message)

    names = {user.identifier: user.name for user in users}

    owner_lines = tuple(
        f'order {order_identifier} still belongs to user {owner}, now {names[owner]}'
        for order_identifier, owner in anonymous
    )

    print()
    print(*owner_lines, sep='\n')


def join(*, users: tuple[User, ...], orders: tuple[Order, ...]) -> list[tuple[int, int]]:
    assert len({user.email for user in users}) == len(users)
    assert {order.email for order in orders} <= {user.email for user in users}

    owners = {user.email: user.identifier for user in users}
    return [(order.identifier, owners[order.email]) for order in orders]


if __name__ == '__main__':
    main()
