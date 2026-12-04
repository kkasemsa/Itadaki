import SwiftUI

/// Timing reports of one or more scans as plain text, to read here or share for
/// comparison. Newest first.
struct ScanTimingView: View {
    let reports: [String]
    /// Shown when set: clears the stored log.
    var onClear: (() -> Void)?
    @Environment(\.dismiss) private var dismiss

    private var text: String { reports.reversed().joined(separator: "\n\n———\n\n") }

    var body: some View {
        NavigationStack {
            Group {
                if reports.isEmpty {
                    ContentUnavailableView(
                        "ยังไม่มีบันทึกเวลา", systemImage: "stopwatch",
                        description: Text("สแกนเมนูแล้วกลับมาดูที่นี่"))
                } else {
                    ScrollView([.vertical, .horizontal]) {
                        Text(text)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(Theme.ink)
                            .textSelection(.enabled)
                            .padding(16)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .paperBackground()
            .navigationTitle(reports.count > 1 ? "บันทึกเวลา \(reports.count) ครั้ง" : "เวลาที่ใช้")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if let onClear, !reports.isEmpty {
                        Button("ล้าง", role: .destructive) {
                            onClear()
                            dismiss()
                        }
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    if !reports.isEmpty {
                        ShareLink(item: text) {
                            Label("แชร์", systemImage: "square.and.arrow.up")
                        }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("ปิด") { dismiss() }
                }
            }
        }
    }
}

#Preview {
    ScanTimingView(reports: ["Itadaki scan 2026-12-04T10:00:00Z\nmodel claude-sonnet-5-5 · effort low"])
}
