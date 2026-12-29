# The software factory

Open an issue on `edkranz/edcast` as `edkranz`, and GitHub Actions builds it, checks it, reviews it, merges it and
releases it. Nobody else's issue or comment starts anything.

```
issue → factory.yml ──────────────→ factory-review.yml ──────────────────────────→ edcast-release.yml
        gate → Claude → push + PR   guard → lint + tests → second Claude → merge   sign, notarize, publish
                  ↑                                  │
                  └── repair (2) or conflict (3) ────┘
```

| File                   | Holds                                                                                    |
| ---------------------- | ---------------------------------------------------------------------------------------- |
| `factory.yml`          | the gate, the build worker on the Xcode 27 runner, and the push                          |
| `factory-review.yml`   | the guard, the checks, the independent review, the merge and the release                 |
| `factory-sweep.yml`    | the hourly retry after a Claude usage limit, and the daily start of issues over the cap  |
| `edcast-checks.yml`    | `check.sh` on the Xcode 27 runner; also runs on your own pull requests                   |
| `build.md`, `review.md`| the two workers' instructions                                                            |
| `check.sh`             | lint and every test suite                                                                |
| `runner-skips.txt`     | tests that cannot pass on GitHub's virtual Mac                                           |
| `brief.sh`             | the issue text a worker reads: yours and the factory's comments only, with screenshots   |
| `guard.sh`             | the paths that only the owner may ship                                                   |

## Using it

- **Start:** open an issue. A plain sentence is enough, and screenshots are read.
- **Answer:** when it stops, the issue gets `factory:needs-human` and a comment that says why. Reply there to resume.
- **Skip one issue:** give it the label `factory:skip` as you create it.
- **More work on a shipped issue:** comment what is missing, then reopen it.
- **Stop everything:** set the repository variable `FACTORY_ENABLED` to anything but `true`. A run in progress
  finishes; cancel it in the Actions tab to stop it.

The version goes up by a minor when the reviewer says that the change adds something a person notices, else by a
patch. A change to docs or tests alone is merged without a release. A release contains all of `main`, so anything
you pushed there goes out with it.

## What keeps it safe

- **Only the owner starts it.** The gate checks the event's author and the issue's author.
- **Claude cannot write to GitHub.** Both workers have a read-only token. The build worker commits locally, and a
  fixed step pushes the commits to `factory/issue-N`.
- **The signing secrets stay in `edcast-release.yml`.** They belong to the `release` environment, which only `main`
  can use. The guard hands a PR to the owner when it touches anything that job runs or anything that makes an update
  trusted: `.github/`, `.software-factory/`, `Scripts/`, `Config/`, `Tinycast.xcodeproj/`, `Package.swift`,
  `Info.plist`, entitlements and `Features/Updates/`.
- **Nothing hides in the Xcode project.** A new source file needs no change there, so any change to it goes to the
  owner.
- **Only the reviewed commit merges**, and only after lint and every suite pass on it merged with `main`.
- **A failed release stops the factory.** It opens a `factory:incident` issue, and nothing is built until you close it.
- **Limits:** one build at a time, 6 a day, 2 repairs and 3 conflict merges for each PR.

Ten tests are skipped on GitHub only: the ones in `runner-skips.txt`. Its virtual Mac has no text recognition, draws no
off-screen text field, and rounds a half-point column to a whole pixel because its display is not Retina. Run the suite
on your Mac after a change to clipboard text recognition, the form inputs or an extension's form. Up to three failed tests get one more try, because a few suites race a clock on a slow runner.

What it cannot do is look at the app. A change to the UI is checked by the tests and by reading the code, so an
installed copy can get something that works and looks wrong. To undo a release, revert its commit on `main` and run
**Edcast Release** with the next version.

## Setup

1. Issues on, under **Settings → General → Features**.
2. **Settings → Actions → General → Allow GitHub Actions to create and approve pull requests** on.
3. The repository secret `CLAUDE_CODE_OAUTH_TOKEN`, from `claude setup-token`. It uses your Claude subscription.
4. The repository variable `FACTORY_ENABLED` set to `true`.
5. `factory-sweep.yml` enabled in the Actions tab: GitHub turns scheduled workflows off in a fork.

The design follows Eddy's factory. The differences are that the workers run without the Claude GitHub App and
without write access, and that the last step is Edcast's own signed release.
