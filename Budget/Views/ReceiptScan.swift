import SwiftUI
import UIKit
#if !targetEnvironment(macCatalyst)
import VisionKit
#endif

/// Where a receipt scan stands on the add-spend screen.
enum ScanState: Equatable {
    case idle
    case reading
    case done(ScannedReceipt, suggested: String?)
    case failed(String)
}

#if !targetEnvironment(macCatalyst)
/// The receipt camera: VisionKit's document scanner, which finds the paper edges and flattens it.
struct DocumentCamera: UIViewControllerRepresentable {
    var onImage: (UIImage) -> Void
    var onCancel: () -> Void

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controller = VNDocumentCameraViewController()
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: VNDocumentCameraViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let parent: DocumentCamera
        init(_ parent: DocumentCamera) { self.parent = parent }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController,
                                          didFinishWith scan: VNDocumentCameraScan) {
            if scan.pageCount > 0 { parent.onImage(scan.imageOfPage(at: 0)) } else { parent.onCancel() }
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            parent.onCancel()
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController,
                                          didFailWithError error: Error) {
            parent.onCancel()
        }
    }
}

#endif

extension UIImage {
    /// Upright and no bigger than `maxSide`, so text recognition is quick and reads the right way up.
    func preparedForReading(maxSide: CGFloat = 2400) -> UIImage {
        let scale = min(1, maxSide / max(size.width, size.height))
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
    }
}

/// The little card that shows what Budgey read off the receipt.
struct ScanResultCard: View {
    let state: ScanState
    let image: UIImage?
    let categoryLabel: String?
    var onClear: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 44, height: 56)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Theme.ink.opacity(0.1)))
            }
            VStack(alignment: .leading, spacing: 3) {
                switch state {
                case .reading:
                    HStack(spacing: 6) {
                        ProgressView()
                        Text("Budgey is reading your receipt…")
                    }
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                case .done(let receipt, _):
                    Text(receipt.merchant ?? "Receipt read")
                        .font(.system(size: 16, weight: .heavy, design: .rounded))
                        .lineLimit(1)
                    Text(detail(receipt))
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.ink.opacity(0.6))
                        .lineLimit(2)
                case .failed(let message):
                    Text(message)
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.ink.opacity(0.7))
                case .idle:
                    EmptyView()
                }
            }
            Spacer(minLength: 0)
            if state != .reading {
                Button(action: onClear) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(Theme.ink.opacity(0.3))
                }
                .accessibilityLabel("Clear receipt")
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Theme.sky.opacity(0.6), lineWidth: 2))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("scan.result")
    }

    private func detail(_ receipt: ScannedReceipt) -> String {
        var parts: [String] = []
        if let total = receipt.total { parts.append(Money.string(total)) } else { parts.append("Type in the total") }
        if let date = receipt.date { parts.append(date.formatted(.dateTime.month(.abbreviated).day())) }
        if let categoryLabel { parts.append("into \(categoryLabel)") } else { parts.append("pick an envelope") }
        return parts.joined(separator: " · ")
    }
}
