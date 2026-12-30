import CryptoKit
import Foundation

/// TinyASR's Persian and English model (Apache 2.0), downloaded once when it is first needed.
public enum SpeechModel {
    public struct File: Sendable {
        public let name: String
        public let size: Int64
        public let sha256: String

        /// A fixed revision, so what arrives is what was tested.
        public var url: URL {
            URL(string: "https://huggingface.co/TelegramMessenger/TinyASR/resolve/0b8ad96c026b90e3d47e20fa2b3d7b0c87a68239/models/\(name)")!
        }
    }

    public static let files = [
        File(name: "en-fa.tzf.gz", size: 30_111_631, sha256: "026ec5da9f9eede7619f2c18e1fe2766a389dd6368f998572d2edc7cb9e36411"),
        File(name: "tinylid.bin.gz", size: 3_877_996, sha256: "40237963d6012b31ac8a62a3efe887f0a1a1a07ed6dd99bf0b3e48b739029876"),
        File(name: "silero_vad.onnx.gz", size: 1_936_861, sha256: "4f4fd094f7d05a852d037c5c190c91fd2c0b87047f4f788da63ad7322e7fbc13"),
        File(name: "tinypar.tpar.gz", size: 714_826, sha256: "cc84c450dd4e4fd84932e09f1e4154cced22ce2026a2e949d26ceeca072a4d50"),
    ]

    public static var totalSize: Int64 { files.reduce(0) { $0 + $1.size } }

    /// Files are moved here only after they were checked, so being there with the right size is enough.
    public static func isInstalled(in folder: URL) -> Bool {
        files.allSatisfy { file in
            let attributes = try? FileManager.default.attributesOfItem(atPath: folder.appendingPathComponent(file.name).path)
            return (attributes?[.size] as? NSNumber)?.int64Value == file.size
        }
    }

    public static func isIntact(_ url: URL, _ file: File) -> Bool {
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return false }
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() == file.sha256
    }
}
