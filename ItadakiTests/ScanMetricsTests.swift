import XCTest
@testable import Itadaki

final class ScanMetricsTests: XCTestCase {
    private func metrics() -> ScanMetrics {
        ScanMetrics(
            date: Date(timeIntervalSince1970: 1_796_000_000), model: "claude-sonnet-5-5", effort: "low",
            strips: 2, concurrency: 3, pages: 2, dishes: 180, prepare: 1.24, firstDish: 31.06,
            complete: 90.35, effortRetryPages: 0,
            jobs: [
                JobMetric(label: "p1s1", effort: "low", queuedAt: 1.2, startedAt: 1.2, endedAt: 31.0, dishes: 55),
                JobMetric(label: "p2s2", effort: "low", queuedAt: 1.2, startedAt: 31.0, endedAt: 90.3, dishes: 35),
            ],
            calls: [
                CallMetric(
                    label: "p2s2", effort: "low", attempt: 1, duration: 59.2, status: 200, inputTokens: 3300,
                    outputTokens: 9100, stopReason: "end_turn", requestBytes: 820_000),
                CallMetric(
                    label: "p1s1", effort: "low", attempt: 2, duration: 9.5, status: 200, inputTokens: 9000,
                    outputTokens: 700, stopReason: "end_turn", requestBytes: 500_000),
                CallMetric(
                    label: "p1s1", effort: "low", attempt: 1, duration: 20.1, status: 200, inputTokens: 3200,
                    outputTokens: 8000, stopReason: "max_tokens", requestBytes: 410_000, error: "truncated"),
            ])
    }

    func testTotals() {
        let m = metrics()
        XCTAssertEqual(m.jsonRetries, 1)
        XCTAssertEqual(m.truncated, 1)
        XCTAssertEqual(m.failedCalls, 1)
        XCTAssertEqual(m.outputTokens, 17_800)
        XCTAssertEqual(m.jobs[1].wait, 29.8, accuracy: 1e-9, "the fourth strip waited for a free slot")
    }

    func testReport() {
        let lines = metrics().report.components(separatedBy: "\n")
        XCTAssertEqual(lines[1], "model claude-sonnet-5-5 · effort low · strips 2 · concurrency 3")
        XCTAssertEqual(lines[2], "pages 2 · requests 3 · dishes 180")
        XCTAssertEqual(lines[3], "prepare 1.2s · first dish 31.1s · complete 90.4s")
        XCTAssertTrue(lines[4].contains("json retries 1"))
        // Calls are listed by job, then attempt.
        XCTAssertTrue(lines[7].hasPrefix("p1s1  low     1"))
        XCTAssertTrue(lines[7].hasSuffix("truncated"))
        XCTAssertTrue(lines[8].hasPrefix("p1s1  low     2"))
        XCTAssertTrue(lines[9].hasPrefix("p2s2  low     1    29.8   31.0   59.2   90.3"))
        XCTAssertEqual(lines.count, 10)
    }

    func testPlainNumberFormatting() {
        XCTAssertEqual(ScanMetrics.plain(0), "0.0")
        XCTAssertEqual(ScanMetrics.plain(9.96), "10.0")
        XCTAssertEqual(ScanMetrics.plain(12.34), "12.3")
        XCTAssertEqual(Duration.milliseconds(1500).seconds, 1.5, accuracy: 1e-9)
    }
}
