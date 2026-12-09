//
//  ScreensaverSettingsPanel.swift
//  Aerial Companion
//
//  Choose the macOS screensaver, lock screen behavior and activation delay.
//  Playback options apply when wallpaper mode is Off and the screensaver
//  has its own renderer.
//

import PaperSaverKit
import SwiftUI

struct ScreensaverSettingsPanel: View {
    /// Picker choices for the system idle delay, in seconds; 0 = never.
    private static let idleChoices = [60, 120, 300, 600, 1200, 1800, 3600, 0]

    private typealias SaverChoice = WallpaperControl.SystemScreensaverChoice

    @State private var installedNames: [String] = []
    @State private var systemChoice: SaverChoice?
    @State private var selectedChoice: SaverChoice?
    @State private var settingScreensaver = false
    @State private var screensaverChangeFailed = false
    @State private var screensaverRefresh: Task<Void, Never>?
    @State private var lockScreenMode: LockScreenMode = .desktop
    /// Mirrors `com.apple.screensaver` `idleTime` (current host), in seconds.
    @State private var idleSeconds: Int = 0
    /// Display sleep for the current power source, in minutes; nil = unknown.
    @State private var displaySleepMinutes: Int?
    @State private var advanceAtLaunch: Bool = false
    /// Snapshot of `Preferences.wallpaperMode` at panel-appear time.
    @State private var wallpaperMode: WallpaperMode = .animated
    /// Companion's observed "Aerial is the system wallpaper" bit — what the
    /// extension actually gates on (a stale store entry can keep it true
    /// after the mode was switched to Off).
    @State private var desktopWallpaperActive: Bool = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("Screensaver")
                    .font(.system(size: 24, weight: .bold))
                    .padding(.bottom, 8)

                screensaverSection
                lockScreenSection
                activationSection

                if wallpaperMode == .off {
                    playbackSection
                }

                Spacer()
            }
            .padding(.horizontal, 24).padding(.bottom, 24).padding(.top, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(NSColor.controlBackgroundColor))
        .onAppear {
            loadSettings()
            refreshScreensavers()
        }
        .onDisappear { screensaverRefresh?.cancel() }
        .task { await loadDisplaySleep() }
        .onReceive(NotificationCenter.default.publisher(for: .screensaverHandledDidChange)) { _ in
            refreshScreensavers()
        }
        .onReceive(NotificationCenter.default.publisher(for: .systemScreensaverDidChange)) { _ in
            refreshScreensavers()
        }
        .onReceive(NotificationCenter.default.publisher(for: .lockScreenModeDidChange)) { _ in
            lockScreenMode = WallpaperControl.shared.currentLockScreenMode
        }
        // The idle and sleep delays can be changed in System Settings › Lock
        // Screen; pick those and the latest screensaver choice up on return.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshScreensavers()
            idleSeconds = WallpaperControl.screensaverIdleSeconds
            Task { await loadDisplaySleep() }
        }
    }

    // MARK: - Screensaver

    private var screensaverSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("Screensaver")
                        .font(.system(size: 14, weight: .medium))
                    Spacer()
                    if settingScreensaver {
                        ProgressView().controlSize(.small)
                    }
                    Picker("Screensaver", selection: $selectedChoice) {
                        Text("Aerial").tag(Optional(SaverChoice.aerial))
                        Divider()
                        ForEach(installedNames, id: \.self) { name in
                            Text(name).tag(Optional(SaverChoice.module(name: name)))
                        }
                        if case let .module(name)? = systemChoice, !installedNames.contains(name) {
                            Text(name).tag(Optional(SaverChoice.module(name: name)))
                        }
                        if case let .other(name)? = systemChoice {
                            Text("\(name) (set in macOS)").tag(Optional(SaverChoice.other(name: name)))
                        }
                        if systemChoice == nil {
                            Text("Choose a screensaver").tag(SaverChoice?.none).disabled(true)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 220, alignment: .trailing)
                    .disabled(settingScreensaver)
                    .onChange(of: selectedChoice) { newValue in
                        guard let newValue, newValue != systemChoice else { return }
                        changeScreensaver(to: newValue)
                    }
                }

                Text("Aerial sets the macOS screensaver for you. With another screensaver selected, Aerial stays the wallpaper and does not play behind it. Changing this reloads the wallpaper for a moment.")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if screensaverChangeFailed {
                    Text("macOS did not accept the change. Try again, or choose it in System Settings.")
                        .font(.system(size: 12))
                        .foregroundColor(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
        } label: {
            Label("Screensaver", systemImage: "sparkles.tv")
                .font(Font.title3.bold())
                .padding(4)
        }
    }

    private func refreshScreensavers() {
        guard !settingScreensaver else { return } // The write reloads the choices when it finishes.
        screensaverRefresh?.cancel()
        screensaverRefresh = Task { await loadScreensavers() }
    }

    private func loadScreensavers() async {
        let names = await WallpaperControl.installedScreensavers().map(\.name)
        let choice = await Task.detached(priority: .userInitiated) {
            WallpaperControl.currentSystemScreensaver()
        }.value
        guard !Task.isCancelled else { return }
        installedNames = names
        systemChoice = choice
        selectedChoice = choice
    }

    private func changeScreensaver(to choice: SaverChoice) {
        guard !settingScreensaver else { return }
        if case .other = choice { return }
        screensaverRefresh?.cancel()
        screensaverChangeFailed = false
        settingScreensaver = true
        Task { @MainActor in
            let current = await Task.detached(priority: .userInitiated) {
                WallpaperControl.currentSystemScreensaver()
            }.value
            if choice != current {
                switch choice {
                case .aerial:
                    screensaverChangeFailed = !(await WallpaperControl.setAerialAsScreensaver())
                case .module(let name):
                    screensaverChangeFailed = !(await WallpaperControl.setSystemScreensaver(module: name))
                case .other:
                    break
                }
            }
            await loadScreensavers()
            settingScreensaver = false
        }
    }

    // MARK: - Lock screen

    private var lockScreenSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("On the lock screen, show")
                        .font(.system(size: 14, weight: .medium))
                    Spacer()
                    Picker("On the lock screen, show", selection: $lockScreenMode) {
                        Text("The screensaver").tag(LockScreenMode.screensaver)
                        Text("The wallpaper, as it was").tag(LockScreenMode.desktop)
                        Text("The wallpaper, still").tag(LockScreenMode.still)
                        Text("The wallpaper, playing").tag(LockScreenMode.playing)
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 220, alignment: .trailing)
                    .onChange(of: lockScreenMode) { newValue in
                        guard newValue != WallpaperControl.shared.currentLockScreenMode else { return }
                        WallpaperControl.shared.setLockScreenMode(newValue)
                    }
                }

                lockScreenCaption
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
        } label: {
            Label("Lock screen", systemImage: "lock")
                .font(Font.title3.bold())
                .padding(4)
        }
    }

    private var lockScreenCaption: Text {
        switch lockScreenMode {
        case .screensaver:
            return Text("Aerial starts your screensaver as the Mac goes to sleep, so it is what you see when you open it again. A screen you lock while it is awake still shows the wallpaper. Aerial has to be running.")
        case .desktop:
            return Text("The wallpaper keeps the speed it had on the desktop and stays paused if it was paused.")
        case .still:
            return Text("The wallpaper stops moving until you unlock.")
        case .playing:
            return Text("The wallpaper plays at full speed, like a screensaver.")
        }
    }

    // MARK: - Activation

    private var activationSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("Start screensaver after")
                        .font(.system(size: 14, weight: .medium))
                    Spacer()
                    Picker("", selection: $idleSeconds) {
                        ForEach(Self.idleChoices, id: \.self) { seconds in
                            Text(Self.idleTitle(seconds)).tag(seconds)
                        }
                        if !Self.idleChoices.contains(idleSeconds) {
                            Text("Custom (\(Self.idleTitle(idleSeconds)))").tag(idleSeconds)
                        }
                    }
                    .pickerStyle(.menu)
                    .frame(width: 220, alignment: .trailing)
                    .onChange(of: idleSeconds) { newValue in
                        // Only a user pick — loads set it to the system value.
                        guard newValue != WallpaperControl.screensaverIdleSeconds else { return }
                        WallpaperControl.setScreensaverIdleSeconds(newValue)
                    }
                }

                HStack {
                    Text("Turn display off after")
                        .font(.system(size: 14, weight: .medium))
                    Spacer()
                    Text(displaySleepMinutes.map { Self.idleTitle($0 * 60) } ?? String(localized: "Unknown"))
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                    Button("Open Lock Screen Settings…") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.Lock-Screen-Settings.extension") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                }

                Text("The display must stay on longer than the screensaver delay, or the screensaver never shows. Change when the display turns off in System Settings.")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if let displaySleepMinutes {
                    Divider()
                    ScreensaverTimelineView(
                        // Round a sub-minute delay up so it doesn't read as "disabled".
                        activationMinutes: idleSeconds == 0 ? 0 : max(1, idleSeconds / 60),
                        displaySleepMinutes: displaySleepMinutes
                    )
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
        } label: {
            Label("Activation", systemImage: "clock")
                .font(Font.title3.bold())
                .padding(4)
        }
    }

    private static func idleTitle(_ seconds: Int) -> String {
        if seconds == 0 { return String(localized: "Never") }
        if seconds < 60 { return String(localized: "\(seconds) seconds") }
        if seconds % 3600 == 0 { let h = seconds / 3600; return h == 1 ? String(localized: "1 hour") : String(localized: "\(h) hours") }
        let m = seconds / 60
        return m == 1 ? String(localized: "1 minute") : String(localized: "\(m) minutes")
    }

    // MARK: - Playback

    private var playbackSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 16) {
                Toggle("Don't resume video at launch", isOn: $advanceAtLaunch)
                    .font(.system(size: 14))
                    .onChange(of: advanceAtLaunch) { newValue in
                        // Only a user flip — loadSettings sets it to the pref value.
                        guard newValue != PrefsVideos.saverAdvanceAtLaunch else { return }
                        PrefsVideos.saverAdvanceAtLaunch = newValue
                        // The extension's settings cache is load-once; the
                        // generation bump makes a running one re-read.
                        WallpaperControl.shared.displaysConfigDidChange()
                    }

                Text("When the screensaver starts, play the next video in the playlist instead of resuming the last one where it stopped.")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if desktopWallpaperActive {
                    Text("Aerial still appears to be set as the desktop wallpaper; this option takes effect once it isn't.")
                        .font(.system(size: 12))
                        .foregroundColor(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
        } label: {
            Label("Playback", systemImage: "play.circle")
                .font(Font.title3.bold())
                .padding(4)
        }
    }

    // MARK: - Private Methods

    private func loadSettings() {
        lockScreenMode = WallpaperControl.shared.currentLockScreenMode
        idleSeconds = WallpaperControl.screensaverIdleSeconds
        wallpaperMode = Preferences.wallpaperMode
        advanceAtLaunch = PrefsVideos.saverAdvanceAtLaunch
        desktopWallpaperActive = WallpaperControl.shared.desktopWallpaperActive
    }

    private func loadDisplaySleep() async {
        displaySleepMinutes = await WallpaperControl.displaySleepMinutes()
    }
}
