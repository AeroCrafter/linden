# Linden

**A free, open-source file organizer for macOS, with on-device AI.**

Linden watches the folders you choose and keeps them tidy. You write rules
for the things you know ("PDFs with *invoice* in them go to Finance"), and an
on-device model suggests homes for everything else. Nothing leaves your Mac.

> Early development. Nothing is usable yet. See [docs/OBJECTIVES.md](docs/OBJECTIVES.md)
> for what we're building and the rules we hold ourselves to.

## Principles

- **Everything free.** No Pro tier, no quotas, no license keys.
- **Private.** Matching, OCR, and AI run on your Mac.
- **Safe.** Preview before acting, full history, Undo, Trash instead of delete.
- **A real app.** A main window to manage folders, rules, and suggestions,
  plus a menu bar item and a `linden` command-line tool.

## Building

Requires macOS 26 or later and Xcode 26 (Swift 6.2+).

```sh
swift build
swift test
swift run LindenApp
swift run linden dry-run ~/Downloads docs/examples/downloads.rules.json   # preview only, changes nothing
```

## Contributing

Tests come first: add a failing test, then the code. Read
[docs/OBJECTIVES.md](docs/OBJECTIVES.md) before contributing, especially the
section on reusing code from other GPL projects.

Security issues: see [SECURITY.md](SECURITY.md).

## License

GPL-3.0-or-later. See [LICENSE](LICENSE). Code adapted from other projects
is listed in [docs/THIRD_PARTY.md](docs/THIRD_PARTY.md).
