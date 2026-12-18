import Foundation
import Testing

@testable import Tinycast

struct ScreenshotLibraryTests {
    private static let home = URL(filePath: "/Users/someone", directoryHint: .isDirectory)
    private static let folder = URL(filePath: "/Users/someone/Shots", directoryHint: .isDirectory)

    private static func shot(_ name: String, _ seconds: TimeInterval = 0) -> Screenshot? {
        ScreenshotLibrary.screenshot(
            at: folder.appending(path: name), modified: Date(timeIntervalSince1970: seconds),
            requiresCaptureName: false)
    }

    @Test func anUnsetLocationIsTheDesktop() {
        #expect(ScreenshotLibrary.folder(location: nil, home: Self.home).path() == "/Users/someone/Desktop/")
        #expect(ScreenshotLibrary.folder(location: "  ", home: Self.home).path() == "/Users/someone/Desktop/")
    }

    @Test func aTildeLocationExpandsAgainstHome() {
        let folder = ScreenshotLibrary.folder(
            location: "~/Library/Mobile Documents/com~apple~CloudDocs/Screenshots", home: Self.home)
        #expect(
            folder.path(percentEncoded: false)
                == "/Users/someone/Library/Mobile Documents/com~apple~CloudDocs/Screenshots/")
        #expect(ScreenshotLibrary.folder(location: "/Volumes/Shots", home: Self.home).path() == "/Volumes/Shots/")
    }

    @Test func onlyTheDesktopNeedsCaptureNames() {
        let desktop = ScreenshotLibrary.folder(location: nil, home: Self.home)
        #expect(ScreenshotLibrary.requiresCaptureName(in: desktop, home: Self.home))
        #expect(ScreenshotLibrary.requiresCaptureName(in: URL(filePath: "/Users/someone/Desktop"), home: Self.home))
        #expect(!ScreenshotLibrary.requiresCaptureName(in: Self.folder, home: Self.home))
    }

    @Test func imagesAndRecordingsAreCapturesAndNothingElseIs() {
        #expect(Self.shot("Screenshot 2026-12-18 at 11.00.31.png")?.isRecording == false)
        #expect(Self.shot("Screen Recording 2026-12-18 at 11.00.31.MOV")?.isRecording == true)
        #expect(Self.shot("CleanShot 2026-12-15 at 7.35.16 PM.mp4")?.isRecording == true)
        #expect(Self.shot("notes.txt") == nil)
        #expect(Self.shot(".Screenshot.png") == nil)
    }

    @Test func onTheDesktopAnUnnamedPictureIsSkipped() {
        let desktop = Self.home.appending(path: "Desktop")
        func capture(_ name: String) -> Screenshot? {
            ScreenshotLibrary.screenshot(
                at: desktop.appending(path: name), modified: .now, requiresCaptureName: true)
        }
        #expect(capture("holiday.png") == nil)
        #expect(capture("Screenshot 2026-12-18 at 11.00.31.png") != nil)
        #expect(capture("CleanShot 2026-12-18 at 11.00.31.png") != nil)
    }

    @Test func newestComesFirst() {
        let shots = [Self.shot("a.png", 10), Self.shot("b.png", 30), Self.shot("c.png", 20)].compactMap(\.self)
        #expect(ScreenshotLibrary.sorted(shots).map(\.name) == ["b.png", "c.png", "a.png"])
    }

    @Test func everyTypedWordMustMatchTheName() {
        let shots = [
            Self.shot("Screenshot 2026-12-18 at 11.00.31.png"), Self.shot("Screenshot 2026-11-02 at 9.15.00.png"),
            Self.shot("Screen Recording 2026-12-18 at 12.00.00.mov")
        ].compactMap(\.self)
        #expect(ScreenshotLibrary.visible(shots, query: "", filter: .all).count == 3)
        #expect(ScreenshotLibrary.visible(shots, query: "12-18", filter: .all).count == 2)
        #expect(ScreenshotLibrary.visible(shots, query: "12-18 recording", filter: .all).count == 1)
        #expect(ScreenshotLibrary.visible(shots, query: "12-18", filter: .screenshots).count == 1)
        #expect(ScreenshotLibrary.visible(shots, query: "", filter: .recordings).map(\.isRecording) == [true])
    }

    @Test func theCaptionSaysTodayAndYesterday() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Australia/Sydney"))
        let locale = Locale(identifier: "en_US")
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 15)))
        let today = try #require(calendar.date(byAdding: .hour, value: -2, to: now))
        let yesterday = try #require(calendar.date(byAdding: .day, value: -1, to: now))
        let older = try #require(calendar.date(byAdding: .day, value: -9, to: now))
        func caption(_ date: Date) -> String {
            ScreenshotLibrary.caption(for: date, now: now, calendar: calendar, locale: locale)
        }
        #expect(caption(today).hasPrefix("Today at "))
        #expect(caption(yesterday).hasPrefix("Yesterday at "))
        #expect(caption(older).contains("Dec 9"))
    }
}
