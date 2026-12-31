set shell := ["sh", "-c"]
set windows-shell := ["powershell.exe", "-c"]

[doc('Compile every artifact for Linux and Windows')]
check:
    zig build check

[doc('Run the continuous integration pipeline')]
ci:
    zig build ci
    zig build test:unit -Doptimize=safe

[doc('Build and run every example')]
example:
    zig build example

[doc('Format every Zig source file and every Python file')]
fmt:
    zig fmt build.zig examples python/build.zig python/src src
    uvx ruff format python tools

[doc('Run a fuzzer: just fuzz <fuzzer> [seed]')]
fuzz *arguments:
    zig build fuzz -- {{ arguments }}

[doc('Lint every Zig file with tigerstyle-lsp, and the Python files with ruff')]
lint:
    tigerstyle-lsp check build.zig examples python/build.zig python/src src --format concise
    uvx ruff check python tools
    uvx ruff format --check python tools

[default]
[doc('List every recipe')]
list:
    @just --list

[doc('Regenerate src/locale.zig and src/locale/ from Faker 40.43.0')]
locale:
    uv run --no-project --with faker==40.43.0 --with typing-extensions python tools/generate.py
    zig fmt --check src/locale.zig src/locale

[doc('Run every test suite and the format check')]
test:
    zig build test

[doc('Run the unit tests and the tidy check: just test-unit [filter]')]
test-unit filter="":
    zig build test:unit {{ if filter == "" { "" } else { "-Dtest-filter=" + filter } }}
