#if canImport(UIKit)
import UIKit
import XCTest
@testable import Itadaki

/// Runs the real scan queue against a slow fake analyzer to check how the concurrency
/// limit shapes waiting, and that the timing report sees it.
@MainActor
final class ScanQueueTests: XCTestCase {
    private struct SlowAnalyzer: MenuAnalyzer {
        func analyze(_ requests: [PageRequest]) async throws -> [PageAnalysis] {
            try await Task.sleep(for: .milliseconds(600))
            return try requests.map { _ in try MockMenuAnalyzer.fixturePage() }
        }
    }

    /// Two pages large enough to be cut into two strips each: four requests.
    private func pages() -> [UIImage] {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 2400, height: 1800), format: format).image {
            UIColor.white.setFill()
            $0.fill(CGRect(x: 0, y: 0, width: 2400, height: 1800))
        }
        return [image, image]
    }

    private func scan(concurrency: Int) async throws -> ScanMetrics {
        let model = ScanViewModel(
            images: pages(), strips: 2, effort: .low, concurrency: concurrency, modelName: "fake",
            makeAnalyzer: { _, _ in SlowAnalyzer() })
        await model.start()
        XCTAssertEqual(model.phase, .done)
        return try XCTUnwrap(model.metrics)
    }

    func testThreeSlotsMakeTheFourthRequestWait() async throws {
        let metrics = try await scan(concurrency: 3)
        XCTAssertEqual(metrics.jobs.count, 4)
        XCTAssertEqual(Set(metrics.jobs.map(\.label)), ["p1s1", "p1s2", "p2s1", "p2s2"])
        let waits = metrics.jobs.map(\.wait).sorted()
        XCTAssertLessThan(waits[2], 0.3, "three requests start at once")
        XCTAssertGreaterThan(waits[3], 0.45, "the fourth waits for a slot")
        XCTAssertNotNil(metrics.firstDish)
        XCTAssertEqual(metrics.concurrency, 3)
        XCTAssertTrue(metrics.report.contains("concurrency 3"))
    }

    func testFourSlotsStartEveryRequestAtOnce() async throws {
        let metrics = try await scan(concurrency: 4)
        XCTAssertEqual(metrics.jobs.count, 4)
        XCTAssertLessThan(metrics.jobs.map(\.wait).max() ?? 9, 0.3)
    }
}
#endif
