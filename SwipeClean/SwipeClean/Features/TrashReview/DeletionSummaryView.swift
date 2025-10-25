import SwiftUI

struct DeletionSummaryView: View {
    let summary: AssetDeletionSummary
    @Environment(\.dismiss) private var dismiss
    @State private var showingShare = false

    private var byteFormatter: ByteCountFormatter {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useKB, .useMB, .useGB]
        formatter.countStyle = .file
        return formatter
    }

    private var shareMessage: String {
        let sizeText = byteFormatter.string(fromByteCount: summary.totalBytes)
        return String(format: String(localized: "summary_share_message"), summary.count, sizeText)
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 24) {
                Image(systemName: "sparkles")
                    .font(.system(size: 64))
                    .foregroundStyle(.orange)

                Text(String(localized: "summary_deleted_title"))
                    .font(.title.bold())
                    .accessibilityIdentifier("summary.title")

                VStack(spacing: 8) {
                    Text(String(format: String(localized: "summary_deleted_count"), summary.count))
                        .font(.title2)
                    Text(String(format: String(localized: "summary_reclaimed_size"), byteFormatter.string(fromByteCount: summary.totalBytes)))
                        .font(.headline)
                        .foregroundStyle(.secondary)
                }

                Text(String(localized: "summary_note_recently_deleted"))
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)

                Button(String(localized: "summary_share_button")) {
                    showingShare = true
                }
                .buttonStyle(.bordered)

                Button(String(localized: "action_done")) {
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("summary.done")
            }
            .padding()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "action_close")) { dismiss() }
                }
            }
            .onAppear {
                Haptics.playSuccess(enabled: true)
            }
            .sheet(isPresented: $showingShare) {
                ActivityView(activityItems: [shareMessage])
            }
        }
    }
}

private struct ActivityView: UIViewControllerRepresentable {
    let activityItems: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) { }
}
