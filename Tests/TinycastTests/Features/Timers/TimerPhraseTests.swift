import Foundation
import Testing

@testable import Tinycast

@Suite struct TimerPhraseTests {
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Australia/Sydney")!
        return calendar
    }()

    /// A Thursday, 2:20:30 in the afternoon.
    private static let now = calendar.date(
        from: DateComponents(year: 2026, month: 12, day: 24, hour: 14, minute: 20, second: 30))!

    private static func read(_ text: String) -> TimerRequest? {
        TimerPhrase.request(in: text, now: now, calendar: calendar)
    }

    private static func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    // MARK: Timers

    @Test(arguments: [
        ("5 min timer", 300), ("5min timer", 300), ("timer 5", 300), ("Timer for 5 minutes", 300),
        ("set a 5 minute timer", 300), ("5-minute timer", 300), ("five minute timer", 300),
        ("twenty five min timer", 1500), ("5 min countdown", 300), ("count down from 10 minutes", 600),
        ("timer 90s", 90), ("a minute timer", 60), ("timer 1h30", 5400), ("1 hour 30 timer", 5400),
        ("timer 1 hour and 30 minutes", 5400), ("timer 5m30s", 330), ("timer 1:30", 90),
        ("timer 1:30:00", 5400), ("half an hour timer", 1800), ("a quarter of an hour timer", 900),
        ("an hour and a half timer", 5400), ("one and a half hour timer", 5400), ("1½ hour timer", 5400),
        ("timer 2,5 min", 150), ("a couple of minutes timer", 120)
    ] as [(String, TimeInterval)])
    func aTimerIsReadHoweverItIsAskedFor(_ text: String, _ seconds: TimeInterval) {
        #expect(Self.read(text) == .timer(seconds: seconds, label: nil))
    }

    @Test(arguments: ["timmer 5 min", "5 min tiemr", "5 minuts timer", "timer 5 minuets"])
    func aSlipOfTheFingerStillReads(_ text: String) {
        #expect(Self.read(text) == .timer(seconds: 300, label: nil))
    }

    @Test(arguments: [
        ("10 min tea timer", "tea"), ("timer 10 min for pasta", "pasta"), ("timer 10 pasta", "pasta"),
        ("10 minute timer called Laundry Day", "Laundry Day"), ("timer 10 min for chapter 3", "chapter 3"),
        ("remind me in 10 minutes to call Mum", "call Mum")
    ])
    func whatIsLeftIsItsName(_ text: String, _ label: String) {
        #expect(Self.read(text) == .timer(seconds: 600, label: label))
    }

    @Test(arguments: ["timer until 3pm", "timer till 3 pm", "timer 3pm"])
    func aTimerCanRunUntilATimeOfDay(_ text: String) {
        #expect(Self.read(text) == .timer(seconds: 2370, label: nil))
    }

    @Test(arguments: [
        "timer", "set timer", "stop timer", "cancel 5 min timer", "5 min 10 min timer", "timer 0",
        "timer 999 hours", "5 min", "5 times 3", "time 5 min", "tier 5"
    ])
    func aPhraseThatAsksForNoTimerGetsNone(_ text: String) {
        #expect(Self.read(text) == nil)
    }

    // MARK: Stopwatches

    @Test(arguments: ["stopwatch", "stop watch", "start a stopwatch please", "stopwach", "stopwtach"])
    func aStopwatchNeedsNothingMore(_ text: String) {
        #expect(Self.read(text) == .stopwatch(label: nil))
    }

    @Test func aStopwatchTakesANameButNotAnAppsName() {
        #expect(Self.read("stopwatch for laps") == .stopwatch(label: "laps"))
        #expect(Self.read("stopwatch pro") == nil)
        #expect(Self.read("reset stopwatch") == nil)
    }

    // MARK: Alarms

    @Test(arguments: [
        ("alarm 7am", 25, 7, 0), ("7 a.m. alarm", 25, 7, 0), ("set an alarm for 7:30 am", 25, 7, 30),
        ("set alarm for 7 30 am", 25, 7, 30), ("alarm 7.30am", 25, 7, 30), ("alarm 0730", 25, 7, 30),
        ("alarm 1930", 24, 19, 30), ("alarm 7 in the morning", 25, 7, 0), ("alarm 8 tonight", 24, 20, 0),
        ("alarm seven thirty am", 25, 7, 30), ("alarm quarter to 8 am", 25, 7, 45),
        ("alarm ten past 6", 24, 18, 10), ("alarm noon", 25, 12, 0), ("alarm at midnight", 25, 0, 0),
        ("alarm tomorrow 7", 25, 7, 0), ("alarm monday 7am", 28, 7, 0), ("alram 7am", 25, 7, 0),
        ("wake me up at 6:45", 25, 6, 45), ("alarm 7 o'clock", 24, 19, 0)
    ])
    func anAlarmIsReadHoweverItIsAskedFor(_ text: String, _ day: Int, _ hour: Int, _ minute: Int) {
        #expect(Self.read(text) == .alarm(at: Self.date(day, hour, minute), label: nil))
    }

    /// Nothing said which half of the day, so the next one to come is meant.
    @Test func aBareHourIsTheNextOne() {
        #expect(Self.read("alarm 7") == .alarm(at: Self.date(24, 19), label: nil))
        #expect(Self.read("alarm 2") == .alarm(at: Self.date(25, 2), label: nil))
    }

    @Test func anAlarmTakesAnOffsetAndAName() {
        #expect(Self.read("alarm in 20 min") == .alarm(at: Self.now.addingTimeInterval(1200), label: nil))
        #expect(Self.read("Gym alarm 6am") == .alarm(at: Self.date(25, 6), label: "Gym"))
        #expect(
            Self.read("remind me at 5:30pm to call the doctor")
                == .alarm(at: Self.date(24, 17, 30), label: "call the doctor"))
    }

    @Test(arguments: [
        "alarm", "alarm clock", "alarm 25", "alarm 7:75", "alarm today 7am", "alarm 7am every day",
        "remind me 5"
    ])
    func anAlarmThatCannotBeKeptIsNotOffered(_ text: String) {
        #expect(Self.read(text) == nil)
    }

    // MARK: The Timers screen

    @Test func onItsOwnScreenThePhraseMayBeBare() {
        func loose(_ text: String) -> TimerRequest? {
            TimerPhrase.looseRequest(in: text, now: Self.now, calendar: Self.calendar)
        }
        #expect(loose("5") == .timer(seconds: 300, label: nil))
        #expect(loose("10 tea") == .timer(seconds: 600, label: "tea"))
        #expect(loose("7am") == .alarm(at: Self.date(25, 7), label: nil))
        #expect(loose("tomorrow 7") == .alarm(at: Self.date(25, 7), label: nil))
        #expect(loose("tea") == nil)
    }
}
