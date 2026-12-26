import Foundation
import Testing
@testable import TeleprompterCore

@Suite("App info")
struct AppInfoTests {
    @Test("Default save folder is Movies/TeleprompterRecorder (A3)")
    func defaultSaveFolder() {
        let folder = AppInfo.defaultSaveFolder

        #expect(folder.lastPathComponent == "TeleprompterRecorder")
        #expect(folder.deletingLastPathComponent().lastPathComponent == "Movies")
    }
}
