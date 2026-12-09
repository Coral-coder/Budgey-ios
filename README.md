# Budget

A cute, gamified budgeting app for iPhone, by Lightwave Studios. Budgey the budgie cheers you on
while you stick to a monthly budget.

- **Safe to spend today**: your monthly budget, spread over the days left, minus what you've spent.
- **Envelopes**: one per kind of spending, each with its own monthly limit.
- **Jars**: savings goals that fill up as you drop money in.
- **Levels, XP, streaks and badges** for logging spends, no-spend days, staying on pace and filling jars.

Everything stays on the device (SwiftData). No accounts, no bank logins, no sample data.

## Build

The Xcode project is generated with [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```sh
brew install xcodegen
xcodegen generate
open Budget.xcodeproj
```

Bundle ID `com.lightwave.budget`, iOS 17+, iPhone.

## CI

- `.github/workflows/screenshots.yml` builds for the simulator, runs the screenshot tour in
  `BudgetUITests/ScreenshotTour.swift` (it types real entries through the UI) and pushes the
  screenshots to the `ci-shots` branch.
- `.github/workflows/ios-testflight.yml` is the shared Dev_deploy_setup TestFlight workflow: a push
  to `main` with `*b` in the commit subject archives, `*u` archives and uploads to TestFlight. It
  needs the secrets from Dev_deploy_setup's *Set up app repo* workflow.
