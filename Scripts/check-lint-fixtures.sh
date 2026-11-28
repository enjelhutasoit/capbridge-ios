#!/bin/sh
set -eu

cd "$(dirname "$0")/.."

for tool in swiftlint swiftc; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "$tool is required to verify lint and actor-isolation fixtures." >&2
        exit 127
    fi
done

fixtures=$(pwd)/Tooling/LintFixtures
scratch=$(mktemp -d "${TMPDIR:-/tmp}/capbridge-lint-fixtures.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

cp .swiftlint.yml "$scratch/"
mkdir -p "$scratch/Packages/Accepted" "$scratch/Packages/Rejected"
cp "$fixtures/accepted/"*.swift "$scratch/Packages/Accepted/"
cp "$fixtures/rejected/UnsafeOperations.swift" "$scratch/Packages/Rejected/"

cd "$scratch"
swiftlint lint --config .swiftlint.yml --no-cache --strict Packages/Accepted
if swiftlint lint --config .swiftlint.yml --no-cache --strict --reporter xcode Packages/Rejected >lint.log 2>&1; then
    echo "SwiftLint accepted the rejected fixture." >&2
    exit 1
fi

for rule in force_unwrapping force_cast force_try no_main_queue_sync; do
    if ! grep -Eq "error: .*\\($rule\\)[[:space:]]*$" lint.log; then
        cat lint.log >&2
        echo "Missing SwiftLint error for $rule." >&2
        exit 1
    fi
done

swiftc -swift-version 6 -typecheck "$fixtures/accepted/ActorBoundary.swift"
if swiftc -swift-version 6 -typecheck "$fixtures/rejected/ActorBoundary.swift" >swiftc.log 2>&1; then
    echo "The compiler accepted the synchronous cross-actor call." >&2
    exit 1
fi

if ! grep -Eq "error: .*main actor[- ]isolated.*renderStatus" swiftc.log; then
    cat swiftc.log >&2
    echo "Missing Swift 6 actor-isolation diagnostic for renderStatus." >&2
    exit 1
fi

echo "SwiftLint rules and Swift 6 main-actor isolation verified."
