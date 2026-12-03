# CLAUDE.md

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

## Rules

### Code

- Put shared logic in `MacRemoteKit`. Write tests for it. Keep the app targets thin.
- Use Swift Testing (`import Testing`) for new tests.
- Run `just format` before you commit.
- Run `just lint` before you commit.

### Xcode project

- XcodeGen generates `MacRemote.xcodeproj`. Do not commit it. Do not edit it.
- To change targets or build settings, edit `project.yml`. Then run `just generate`.

### Dependencies

- Use `brew bundle add <name>` to add a Homebrew dependency. Use `brew bundle remove <name>` to remove one.
- Do not edit `Brewfile` manually.

### Commits

- Use [Conventional Commits](https://www.conventionalcommits.org/): `<type>(<optional scope>): <description>`.
- Keep the body empty. If a body is necessary, write one or two short sentences.

### Branches

- Use [Conventional Branch](https://conventional-branch.github.io/) names: `feature/`, `bugfix/`, `hotfix/`, `release/`, `chore/`.
- Use lowercase letters, numbers, and hyphens. Release branches can also use dots.
- Examples: `feature/laser-overlay`, `release/v1.2.0`.
- Do not commit directly to `main`.

### Merges

- Always use a squash merge to merge a branch into `main`.
- To merge locally, use `git merge --squash`. Then commit with a Conventional Commits message.
- To merge a PR, use the squash merge on GitHub. The repository settings permit only squash merges.

### Pull requests

- Keep the PR title in Conventional Commits format.
- Keep the PR body short and simple. Say what changes and why. Do not repeat technical details that the diff already shows.

### Writing style

- Write all documentation, commit messages, and PRs in [ASD-STE100](https://www.asd-ste100.org/) Simplified Technical English.
- Use short sentences: 20 words maximum for instructions, 25 words maximum for descriptions.
- Use the active voice. Write one instruction in each sentence.
- Use one word for one meaning. Do not use synonyms for the same thing.

### Documentation

- `docs/` is public. Put architecture and user guides there.
- `docs/superpowers/` is local only. Do not commit it.
- Git does not copy `.git/info/exclude` to a new clone. On a new clone, add `docs/superpowers/` to `.git/info/exclude`.

@AGENTS.md
