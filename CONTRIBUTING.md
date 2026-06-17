# Contributing to ScrollCap

Thanks for your interest in ScrollCap!

## Development setup

1. Xcode 16+ and macOS 15+
2. Clone the repo and open `ScrollCap.xcodeproj`
3. Run `swift test` in each Swift package under `Packages/`

## Pull requests

1. Fork and branch from `main`
2. Ensure CI passes (`build.yml`: SwiftLint strict, swift test, xcodebuild)
3. Update `CHANGELOG.md` under **Unreleased**
4. Open a PR with screenshots for UI changes

## Code style

- SwiftLint `--strict` (see `.swiftlint.yml`)
- SwiftFormat (CI checks formatting)

## Security

See [SECURITY.md](./SECURITY.md). Do not file public issues for vulnerabilities.
