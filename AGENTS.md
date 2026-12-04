# AGENTS.md

## Project

MacRemote makes an iPhone into a presenter remote for a Mac. The user moves the iPhone to move a pointer on the Mac. The project has two apps and one shared package:

- The iOS app (SwiftUI) reads device motion and touch input. It sends events to the Mac.
- The macOS app (AppKit, menu bar only) receives events. It moves the cursor or draws a pointer overlay.
- `MacRemoteKit` holds code that both apps use, for example the protocol and the motion math.

The connection is local only (Bonjour, same network). The project uses no cloud service.

## Layout

```
Apps/iOS/                 iOS app sources and resources
Apps/macOS/               macOS menu-bar app sources and resources
Packages/MacRemoteKit/    Shared Swift package and its tests
Configs/                  Shared xcconfig files
docs/                     Public documentation (architecture, guides)
project.yml               XcodeGen project spec
Brewfile                  Homebrew dependencies
justfile                  Project commands
```

## Commands

Run all commands with `just`. On a new machine, run `just bootstrap` first.

- `just bootstrap`: install the Homebrew dependencies and generate the Xcode project.
- `just generate`: generate `MacRemote.xcodeproj` from `project.yml`.
- `just open`: generate and open the Xcode project.
- `just build-ios`: build the iOS app for the simulator.
- `just build-mac`: build the macOS app.
- `just test`: run the `MacRemoteKit` tests.
- `just format`: format all Swift files.
- `just lint`: check the format of all Swift files.
- `just clean`: remove generated and build files.

The `justfile` sets `DEVELOPER_DIR` to `/Applications/Xcode.app/Contents/Developer`. Thus the recipes use the full Xcode toolchain. Do not change `xcode-select`. To use a different Xcode, set `DEVELOPER_DIR` in the environment.

For code signing, copy `Local.xcconfig.example` to `Local.xcconfig`. Then set your Team ID in it. Git ignores `Local.xcconfig`.

## Project rules

The Conventions section below has the general rules: commits, branches, merges, pull requests, writing style, and dependencies. The rules in this section are only for this project.

### Code

- Put shared logic in `MacRemoteKit`. Write tests for it. Keep the app targets thin.
- Use Swift Testing (`import Testing`) for new tests.
- Run `just format` before you commit.
- Run `just lint` before you commit.

### Xcode project

- XcodeGen generates `MacRemote.xcodeproj`. Do not commit it. Do not edit it.
- To change targets or build settings, edit `project.yml`. Then run `just generate`.

### Documentation

- `docs/` is public. Put architecture and user guides there.
- `docs/superpowers/` is local only. Do not commit it.
- Git does not copy `.git/info/exclude` to a new clone. On a new clone, add `docs/superpowers/` to `.git/info/exclude`.

<!-- dotptr:conventions -->

## Conventions

Follow these rules. A rule that names a skill has more detail in that skill.

- Commits use Conventional Commits. Keep the body empty, or write one or two
  short sentences when necessary. Git hooks (pre-commit) check each commit
  message and each pushed branch name. Do not skip them with `--no-verify`.
- Branch names use Conventional Branch, for example `feat/add-parser`.
- A PR title uses Conventional Commits. The PR body follows the PR template:
  Problem, Changes, and Test, each short. Do not repeat the technical detail of
  the diff. CI checks the title and the body.
- Merge only with squash merge. The squash commit uses the PR title, so the
  title must be a valid Conventional Commit.
- Releases use release-please. Rust projects also use cargo-dist. Do not
  change versions by hand.
- Write documentation, commit messages, and PR text in ASD-STE100. Use the
  `technical-writing` skill.
- Change dependencies only with tools: `brew bundle add` or `brew bundle remove`
  for the `Brewfile`, `uv add` or `uv remove`, `cargo add` or `cargo remove`. Do
  not edit these manifests or lockfiles by hand. Use the `project-tooling`
  skill.
- Use a `justfile` to run commands. Install `just` with Homebrew.
- Hooks format each file that you edit: `cargo fmt`, `ruff`, and `prettier`
  for JSON, YAML, and Markdown. `just lint` runs the linters, for example
  `cargo clippy` and `ty`.
- For GitHub merge settings and branch rules, use the `github-repo-setup`
  skill.

<!-- /dotptr:conventions -->
