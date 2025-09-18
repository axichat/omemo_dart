# Repository Guidelines

## Project Structure & Module Organization
- `lib/` exposes the public OMEMO API through `omemo_dart.dart`; module code lives under `lib/src/` (e.g., `crypto/`, `protocol/`, `managers/`, `services/`) and should mirror feature boundaries.
- `protobuf/` holds XEP-0384 proto sources; regenerate derived Dart code before committing changes.
- `example/omemo_dart_example.dart` demonstrates library usage and doubles as a manual integration check.
- Tests sit in `test/` with mirrors of the runtime modules plus `test/fixtures/` for sample bundles; keep new specs aligned with the directory they exercise.
- Build artefacts and collected coverage output belong in `build/` and `coverage/`; keep generated files out of git unless explicitly required.

## Build, Test, and Development Commands
- `dart pub get` — install dependencies from both pub.dev and the custom Moxxy host.
- `dart analyze` — enforce `very_good_analysis` rules and catch API regressions early.
- `dart format lib test example` — apply standard 2-space Dart formatting before reviews.
- `dart test` — run the full suite; add `--coverage=coverage` to refresh coverage data.
- `dart run example/omemo_dart_example.dart` — smoke-test high-level encryption flows.

## Coding Style & Naming Conventions
Follow the defaults from `package:very_good_analysis`. Use 2-space indentation, `UpperCamelCase` for types, `lowerCamelCase` for members, and `snake_case` filenames. Prefer explicit imports and keep public surfaces in `lib/omemo_dart.dart`. Lints relax doc comments and positional bool checks; respect that trade-off by writing clear method names and using enum-like classes for multi-state values.

## Testing Guidelines
Use `package:test` with the Given/When/Then pattern as seen in existing specs. Group tests under the same path as their target module (`test/core/...`). Name files `<feature>_test.dart` and test cases with intent-revealing strings. Integration flows belong in `test/integration/` and may reuse fixtures from `test/fixtures/`. Update coverage by running `dart test --coverage=coverage` and review the LCOV output before shipping.

## Commit & Pull Request Guidelines
Keep commit subjects under 72 characters, in the imperative mood (`Add ratchet key rotation`). Squash noisy work-in-progress commits locally. Every PR should include a concise summary, reference relevant issues, list new commands or migrations, and confirm local `dart analyze` and `dart test` passes. Attach coverage or example output when behaviour changes or new protocol messages are introduced.

## Agent Instructions
Always read every `CLAUDE.md` in your current directory and each parent directory before making changes so you inherit upstream guidance.

