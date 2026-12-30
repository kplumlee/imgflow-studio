import SwiftUI
import AppKit
import ImgFlowCore

final class ImgFlowAppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillTerminate(_ notification: Notification) {
        ProcessRegistry.shared.terminateAllNow()
    }
}

@main
struct ImgFlowStudioApp: App {
    @NSApplicationDelegateAdaptor(ImgFlowAppDelegate.self) private var appDelegate
    @State private var state = AppState()

    init() {
        NSApplication.shared.setActivationPolicy(.regular)
    }

    var body: some Scene {
        WindowGroup("ImgFlow Studio") {
            ContentView()
                .environment(state)
                .frame(minWidth: 1180, minHeight: 760)
        }
        .windowStyle(.titleBar)
        .defaultSize(width: 1460, height: 900)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("Studio") {
                Button("Generate Tab") { state.selectedTab = .generate }
                    .keyboardShortcut("1", modifiers: .command)
                Button("Edit & Compose Tab") { state.selectedTab = .edit }
                    .keyboardShortcut("2", modifiers: .command)
                Button("Inpaint (Brush) Tab") { state.selectedTab = .inpaint }
                    .keyboardShortcut("3", modifiers: .command)
                Button("Upscale Tab") { state.selectedTab = .upscale }
                    .keyboardShortcut("4", modifiers: .command)
                Button("24H Wallpaper Tab") { state.selectedTab = .wallpaper }
                    .keyboardShortcut("5", modifiers: .command)
                Button("Video Studio Tab") { state.selectedTab = .video }
                    .keyboardShortcut("6", modifiers: .command)
                Button("Gallery Tab") { state.selectedTab = .gallery }
                    .keyboardShortcut("7", modifiers: .command)
                Button("Queue & Models Tab") { state.selectedTab = .queueAndModels }
                    .keyboardShortcut("8", modifiers: .command)
                Divider()
                Button("Refresh Gallery & Models") {
                    state.refreshEnvironment()
                    state.refreshGallery()
                }
                .keyboardShortcut("r", modifiers: .command)
                Button("Sync Wallpapers to System Settings") {
                    state.syncSystemWallpapers(reopen: true)
                }
                .keyboardShortcut("s", modifiers: [.command, .shift])
                Divider()
                Button("First-Run Engine Setup…") {
                    state.showOnboarding = true
                }
            }
        }
    }
}
