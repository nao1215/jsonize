---
title: Testing
description: "How jsonize is tested: the techniques, the bugs each one is there to catch, the commands that run them and where CI runs them."
toc: true
---

Each technique below is here because it catches a kind of bug the others miss. The commands run from the root of a checkout.

## Golden fixtures of real output

Every definition in `registry/parsers/` has captured output of the real command next to it, with the JSON it must become. `make registry-test` reads each fixture through detection and through the named parser and compares the JSON. `make registry-update-golden` rewrites the expected JSON, and `git diff` then shows every change a definition made. CI: `unit_test.yml`, every pull request.

## Conformance relations

`internal/conformance` checks relations every fixture must keep, without an expected file of their own: the same JSON with a byte order mark, with CRLF line ends, without the final newline and with blank lines after it, and the records of an array definition twice when its output is given twice. The same checks run as `jz test` on a registry of one's own. CI: `unit_test.yml`.

## Decoys

`registry/testdata/decoys/` holds text that resembles a command's output but is not it, and detection must refuse each. CI: `unit_test.yml`.

## Generated properties

`internal/proptest` runs a property on generated inputs with the standard library alone, from a seed it prints when the property fails (`JSONIZE_PROPERTY_SEED` replays it, `JSONIZE_PROPERTY_RUNS` sets the number of inputs). `go test` checks each property on 200 inputs; the nightly `properties` job of `fuzz.yml` checks a million.

| Property | Where |
|---|---|
| A whitespace or aligned table of any shape reads back as the cells it was written from, with wide characters counted as two columns, and streaming it gives the records reading it whole gives | `pkg/engine/engine_test.go`, `TestTableReadsBackTheCellsItWasWritten` |
| Any integer grouped in threes with any separator comes back through `Ungroup` as the number, and a group of two digits is refused | `pkg/convert/convert_test.go`, `TestUngroupRoundTrip` |
| The JSON jz writes, compact and indented, is byte for byte what encoding/json writes for the same value with HTML escaping off | `pkg/jsonutil/object_test.go`, `TestEncodeMatchesEncodingJSON` |

## Independent schema validator

jz validates its output against the schemas it publishes with its own validator. `scripts/check_schemas.py` checks every fixture against its schema with the Python `jsonschema` package as well, so the two agreeing is evidence rather than one implementation agreeing with itself. CI: `schema.yml`, which also refuses a schema change that breaks the published contract.

## Fuzzing

Fifteen fuzz targets cover the definition loader, the engine, detection, the conversions, the data readers, the YAML reader, `jz new` and the schema generator. Run one with `go test -run '^$' -fuzz '^FuzzParse$' -fuzztime 1m ./pkg/engine`. CI: `fuzz.yml` runs each for five minutes every night and fails when a target is missing from its matrix.

## Mutation testing

[gomagi](https://github.com/nao1215/gomagi) changes one expression at a time and checks that a test fails. Every pull request that changes Go code mutates each package that computes whole, and the lines it changes elsewhere; the same packages are mutated every Sunday (`mutation.yml`). Run them with `gomagi run --workers 4 ./pkg/engine` from the root (`go install github.com/nao1215/gomagi/cmd/gomagi@latest`).

The score is killed / (killed + lived). Mutants no test reaches are counted apart as not covered. The values below are the first gomagi run, and a later run is compared with them rather than with a fixed threshold, since some surviving mutants change nothing observable. gomagi applies eleven kinds of mutant where gremlins v0.6.0, used before 2026-12-01, applied five, so its scores are lower for the same tests.

<!-- mutation-scores:start -->
First gomagi run on 2026-12-01:

| Package | Killed | Lived | Not covered | Timed out | Score |
|---|---|---|---|---|---|
| `pkg/convert` | 245 | 52 | 4 | 0 | 82.49% |
| `pkg/definition` | 369 | 80 | 19 | 5 | 82.18% |
| `pkg/engine` | 654 | 112 | 11 | 11 | 85.38% |
| `pkg/jsonutil` | 78 | 7 | 0 | 3 | 91.76% |
| `pkg/registry` | 41 | 9 | 7 | 2 | 82.00% |
| `pkg/selector` | 195 | 53 | 6 | 3 | 78.63% |
| `internal/datafile` | 164 | 41 | 3 | 6 | 80.00% |
| `internal/jsonbuild` | 151 | 36 | 4 | 1 | 80.75% |
| `internal/schema` | 188 | 58 | 10 | 0 | 76.42% |
| `internal/yaml` | 418 | 65 | 2 | 24 | 86.54% |
| all | 2503 | 513 | 66 | 55 | 82.99% |
<!-- mutation-scores:end -->

## atago end-to-end scenarios

`e2e/atago/` runs the built binary on Linux, macOS, Windows and FreeBSD, on fixtures and on the real commands of the machine, with [atago](https://github.com/nao1215/atago). `make e2e` runs them locally. CI: `e2e.yml`.

## himorime benchmarks

`bench/` measures jz end to end with [himorime](https://github.com/nao1215/himorime). On a pull request `bench.yml` builds the base and the head and measures them in alternating rounds on one runner, and fails when the head is slower or uses more memory beyond the tolerance of the suite. `make bench-compare` does the same locally against main.
