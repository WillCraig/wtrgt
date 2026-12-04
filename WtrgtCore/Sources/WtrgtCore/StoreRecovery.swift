import Foundation

public enum StoreFileLayout {
    public static func sidecarURLs(for storeURL: URL) -> [URL] {
        [
            storeURL,
            URL(fileURLWithPath: storeURL.path + "-wal"),
            URL(fileURLWithPath: storeURL.path + "-shm"),
        ]
    }

    public static func removeStoreFiles(
        at storeURL: URL,
        fileManager: FileManager = .default
    ) throws {
        for url in sidecarURLs(for: storeURL) where fileManager.fileExists(atPath: url.path) {
            try fileManager.removeItem(at: url)
        }
    }
}

public enum StoreOpenOutcome<Store> {
    case ready(Store)
    case failed(String)
}

public enum StoreRecovery {
    public static func attemptOpen<Store>(_ openStore: () throws -> Store) -> StoreOpenOutcome<Store> {
        do {
            return .ready(try openStore())
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    public static func resetAndReopen<Store>(
        storeURL: URL,
        fileManager: FileManager = .default,
        _ openStore: () throws -> Store
    ) -> StoreOpenOutcome<Store> {
        do {
            try StoreFileLayout.removeStoreFiles(at: storeURL, fileManager: fileManager)
            return .ready(try openStore())
        } catch {
            return .failed(error.localizedDescription)
        }
    }
}
