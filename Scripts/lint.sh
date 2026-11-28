#!/bin/sh
set -eu

cd "$(dirname "$0")/.."

if ! command -v swiftlint >/dev/null 2>&1; then
    echo "SwiftLint is required. Install it locally with: brew install swiftlint" >&2
    exit 127
fi

exec swiftlint lint --config .swiftlint.yml --strict
