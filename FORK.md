# Personal Aerial build

GitHub Actions builds Aerial 4.2.0 and its wallpaper extension for Apple silicon. The fork build disables Sparkle update checks, so install future fork builds from Actions. The app and extension keep their upstream bundle identifiers and use the existing data in `/Users/Shared/Aerial`.

## What this build changes

- **Cache limit is a hard limit.** Downloads are budgeted against the limit, a finished download evicts old videos or is discarded, and an over-limit cache is trimmed on the hourly check. The download part is upstream pull request #216.
- **The screensaver and the lock screen are chosen in Aerial** (Settings › Screensaver).
  - **Screensaver** lists Aerial and every screensaver installed on the Mac and sets the macOS choice for you. With another screensaver selected, Aerial stays the wallpaper and does not switch to screensaver playback behind it. Aerial re-reads the macOS choice at launch, when it becomes active and when a screensaver starts.
  - **On the lock screen, show** has four choices: the screensaver, the wallpaper as it was, the wallpaper stopped, or the wallpaper playing at full speed (upstream's behaviour and the default). For the screensaver, Aerial starts it as the Mac goes to sleep, so it is already showing when the Mac wakes.
  - Limits: a screen locked while the Mac is awake shows the wallpaper, because macOS does not present a screensaver started after the lock screen is up. If the Mac is opened again before the macOS password delay has passed, it goes straight to the desktop.
- **No Sparkle update checks.**

## Build and install

1. Enable Actions on the fork if prompted. A push to `fork/build` starts a build. Once the workflow is also on the fork's default branch, you can select it in **Actions**, click **Run workflow**, and choose `fork/build`. [GitHub manual runs](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/manually-run-a-workflow)
2. Sign in to GitHub and open the run for your commit. Under **Artifacts**, download `Aerial-fork-<commit SHA>`. Expand the downloaded archive, then open the inner `Aerial-fork.zip` to extract `Aerial.app`. [GitHub artifact downloads](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/download-workflow-artifacts)
3. Quit Aerial. In Finder, drag the extracted app into **Applications** and choose **Replace**. Launch `/Applications/Aerial.app` once to register its extension. Check your existing settings and wallpaper playback. If prompted, select **Aerial 4** again in **System Settings → Wallpaper**.

The build uses an ad hoc signature and has no Apple notarization. If Gatekeeper blocks your own build on first launch, confirm the artifact came from your fork and expected commit, then use **System Settings → Privacy & Security → Open Anyway** if offered. macOS can ask for permissions again after each new build. The weather overlay needs an OpenWeather key, which is blank in the public source. [Apple’s instructions](https://support.apple.com/en-us/102445) · [Aerial build notes](README.md#build-from-source)

## Return to the official release

Quit Aerial and replace `/Applications/Aerial.app` with the official app. Keep `/Users/Shared/Aerial` in place. Launch the official app, reselect the wallpaper if needed, and review your update preferences. [Official Aerial releases](https://github.com/AerialScreensaver/Aerial/releases)
