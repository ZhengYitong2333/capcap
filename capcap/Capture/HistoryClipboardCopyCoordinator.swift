import AppKit

/// Main-thread ownership of history copy requests. File decoding/encoding runs elsewhere.
final class HistoryClipboardCopyCoordinator {
    enum Outcome: Equatable { case copied, failed, superseded }
    struct Attempt {
        fileprivate let generation: UInt64
        fileprivate let changeCount: Int
    }
    typealias Encoder = (URL, @escaping (Result<EncodedClipboardImageOutput, Error>) -> Void) -> Void
    static let shared = HistoryClipboardCopyCoordinator()
    private let pasteboard: NSPasteboard
    private let encode: Encoder
    private var generation: UInt64 = 0

    init(pasteboard: NSPasteboard = .general, encode: @escaping Encoder = { url, completion in
        ImageOutputEncoder.encodeClipboardAsync(fileURL: url, completion: completion)
    }) {
        self.pasteboard = pasteboard
        self.encode = encode
    }

    @discardableResult
    func begin() -> Attempt {
        generation &+= 1
        return Attempt(generation: generation, changeCount: pasteboard.changeCount)
    }

    func isCurrent(_ attempt: Attempt) -> Bool {
        attempt.generation == generation && attempt.changeCount == pasteboard.changeCount
    }

    func copyImage(at url: URL, completion: @escaping (Outcome) -> Void) {
        let attempt = begin()
        encode(url) { [self] result in
            guard isCurrent(attempt) else { completion(.superseded); return }
            switch result {
            case .failure:
                completion(.failed)
            case .success(let output):
                completion(ClipboardManager.copyToClipboard(imageOutput: output, pasteboard: pasteboard) ? .copied : .failed)
            }
        }
    }
}
