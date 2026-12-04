import Foundation

/// One HTTP call to the analyzer, as measured inside the analyzer.
struct CallMetric: Equatable, Sendable {
    /// Which strip this was for, e.g. "p1s2" (page 1, strip 2).
    var label: String
    /// Effort level the call was sent at.
    var effort: String
    /// 1 for the first call; 2 for the follow-up asking the model to repair its JSON.
    var attempt: Int
    /// Seconds from sending the request to having the whole response.
    var duration: Double = 0
    var status: Int?
    var inputTokens: Int?
    var outputTokens: Int?
    var stopReason: String?
    /// Size of the request body, mostly the base64 images.
    var requestBytes: Int = 0
    var error: String?
}

/// Collects `CallMetric`s from analyzer calls running concurrently.
final class CallRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var calls: [CallMetric] = []

    func record(_ call: CallMetric) {
        lock.lock()
        calls.append(call)
        lock.unlock()
    }

    var all: [CallMetric] {
        lock.lock()
        defer { lock.unlock() }
        return calls
    }
}

/// One queued strip, as seen by the scan queue. Times are seconds since the scan began.
struct JobMetric: Equatable, Sendable {
    var label: String
    var effort: String
    /// When the strip was ready and waiting for a free slot.
    var queuedAt: Double
    /// When a slot opened and its request was started.
    var startedAt: Double
    /// When its result (decoded) came back to the queue.
    var endedAt: Double
    var dishes: Int
    var error: String?

    var wait: Double { startedAt - queuedAt }
    var run: Double { endedAt - startedAt }
}

/// Timings of one whole scan, for finding where the wait goes.
struct ScanMetrics: Equatable, Sendable {
    var date: Date
    var model: String
    var effort: String
    var strips: Int
    var concurrency: Int
    var pages: Int
    var dishes: Int
    /// Seconds spent resizing, cutting and encoding images before the first request.
    var prepare: Double
    /// Seconds until the first dish could be shown; nil when none was found.
    var firstDish: Double?
    /// Seconds until every page was finished.
    var complete: Double
    /// Pages re-read one effort level up because their first read found nothing.
    var effortRetryPages: Int
    var jobs: [JobMetric]
    var calls: [CallMetric]

    var jsonRetries: Int { calls.filter { $0.attempt > 1 }.count }
    var truncated: Int { calls.filter { $0.stopReason == "max_tokens" }.count }
    var failedCalls: Int { calls.filter { $0.error != nil }.count }
    var outputTokens: Int { calls.compactMap(\.outputTokens).reduce(0, +) }
    var inputTokens: Int { calls.compactMap(\.inputTokens).reduce(0, +) }

    /// Plain-text report, one line per call, meant to be pasted somewhere and compared.
    var report: String {
        var lines: [String] = []
        let stamp = ISO8601DateFormatter().string(from: date)
        lines.append("Itadaki scan \(stamp)")
        lines.append("model \(model) · effort \(effort) · strips \(strips) · concurrency \(concurrency)")
        lines.append("pages \(pages) · requests \(calls.count) · dishes \(dishes)")
        lines.append(
            "prepare \(Self.seconds(prepare)) · first dish \(firstDish.map(Self.seconds) ?? "-")"
                + " · complete \(Self.seconds(complete))")
        lines.append(
            "tokens in \(inputTokens) out \(outputTokens) · json retries \(jsonRetries)"
                + " · effort-retry pages \(effortRetryPages) · truncated \(truncated) · failed \(failedCalls)")
        lines.append("")
        lines.append(
            Self.row(["job", "effort", "try", "wait", "start", "call", "end", "in", "out", "KB", "dishes", "result"]))
        for call in calls.sorted(by: Self.order) {
            let job = jobs.first { $0.label == call.label && $0.effort == call.effort }
            let result = call.error ?? call.stopReason ?? call.status.map(String.init) ?? "-"
            lines.append(
                Self.row([
                    call.label, call.effort, String(call.attempt),
                    job.map { Self.plain($0.wait) } ?? "-",
                    job.map { Self.plain($0.startedAt) } ?? "-",
                    Self.plain(call.duration),
                    job.map { Self.plain($0.endedAt) } ?? "-",
                    call.inputTokens.map(String.init) ?? "-",
                    call.outputTokens.map(String.init) ?? "-",
                    String(call.requestBytes / 1024),
                    job.map { String($0.dishes) } ?? "-",
                    result,
                ]))
        }
        return lines.joined(separator: "\n")
    }

    private static func order(_ a: CallMetric, _ b: CallMetric) -> Bool {
        (a.label, a.effort, a.attempt) < (b.label, b.effort, b.attempt)
    }

    private static let widths = [5, 7, 4, 6, 6, 6, 6, 6, 6, 5, 7, 0]

    private static func row(_ cells: [String]) -> String {
        zip(cells, widths).map { cell, width in
            cell.count >= width ? cell : cell + String(repeating: " ", count: width - cell.count)
        }.joined(separator: " ")
    }

    /// "12.3" — one decimal, formatted by hand so it does not depend on locale.
    static func plain(_ value: Double) -> String {
        let tenths = Int((value * 10).rounded())
        return "\(tenths / 10).\(abs(tenths % 10))"
    }

    static func seconds(_ value: Double) -> String { plain(value) + "s" }
}

extension Duration {
    /// The duration in seconds, as a floating-point number.
    var seconds: Double {
        Double(components.seconds) + Double(components.attoseconds) / 1e18
    }
}
