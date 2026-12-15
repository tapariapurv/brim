import XCTest
@testable import OpenUsage

/// Field names follow claude.ai's usage response. The amounts are made up.
final class ClaudeDuetCreditTests: XCTestCase {
    private let reset = OpenUsageISO8601.date(from: "2026-12-12T14:00:00Z")!
    private let end = OpenUsageISO8601.date(from: "2027-01-09T07:59:59Z")!

    func testReadsTheWeeksCreditAndDropsItAtTheReset() throws {
        let lines = try duetLines(#"{"started":true,"limit_dollars":500,"remaining_dollars":375.25,"resets_at":"2026-12-12T14:00:00+00:00","ends_at":"2027-01-09T07:59:59+00:00"}"#)

        XCTAssertEqual(lines, [.progress(label: "Duet credit spent", used: 124.75, limit: 500, format: .currency(code: "USD"),
                                         resetsAt: reset, periodDurationMs: MetricPeriod.weekMs)])
        XCTAssertEqual(ClaudeUsageMapper.droppingExpiredDuetCredit(lines, now: reset.addingTimeInterval(-1)), lines)
        XCTAssertEqual(ClaudeUsageMapper.droppingExpiredDuetCredit(lines, now: reset), [])
    }

    func testASpentCreditStaysUntilAnOfferThatEndsBeforeTheReset() throws {
        let lines = try duetLines(#"{"started":true,"limit_dollars":500,"remaining_dollars":0,"resets_at":"2027-01-12T14:00:00Z","ends_at":"2027-01-09T07:59:59Z"}"#)

        XCTAssertEqual(lines, [.progress(label: "Duet credit spent", used: 500, limit: 500, format: .currency(code: "USD"), resetsAt: end)])
    }

    func testAMissingInactiveOrInvalidCreditShowsNothing() throws {
        let dates = #""resets_at":"2026-12-12T14:00:00Z","ends_at":"2027-01-09T07:59:59Z""#
        for credit in [
            "null", "{}",
            #"{"started":false,"limit_dollars":500,"remaining_dollars":500,\#(dates)}"#,
            #"{"started":true,"limit_dollars":0,"remaining_dollars":0,\#(dates)}"#,
            #"{"started":true,"limit_dollars":500,"remaining_dollars":501,\#(dates)}"#,
            #"{"started":true,"limit_dollars":500,"remaining_dollars":100}"#
        ] {
            XCTAssertEqual(try duetLines(credit), [], credit)
        }
    }

    /// Every row but Weekly, which each response also carries.
    private func duetLines(_ credit: String) throws -> [MetricLine] {
        let body = #"{"seven_day":{"utilization":34},"maple_sundial":\#(credit)}"#
        let lines = try ClaudeUsageMapper.mapUsageResponse(HTTPResponse(statusCode: 200, headers: [:], body: Data(body.utf8)))
        XCTAssertEqual(lines.first?.label, "Weekly")
        return Array(lines.dropFirst())
    }
}
