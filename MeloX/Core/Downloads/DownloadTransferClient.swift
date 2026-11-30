import Foundation

/// The request UUID is persisted before resume(), so delegate events can be
/// matched to the same database entry after a system relaunch.
@MainActor
final class DownloadTransferClient: NSObject, @preconcurrency URLSessionDownloadDelegate {
    static let identifier = (Bundle.main.bundleIdentifier ?? "MeloX") + ".song-downloads"
    static let shared = DownloadTransferClient()
    private var backgroundCompletion: (() -> Void)?
    private let configuration: URLSessionConfiguration
    private lazy var session = URLSession(configuration: configuration, delegate: self, delegateQueue: .main)
    private var running: [UUID: URLSessionTask] = [:]
    weak var store: DownloadStore?

    init(configuration: URLSessionConfiguration? = nil) {
        let config = configuration ?? .background(withIdentifier: Self.identifier)
        config.httpMaximumConnectionsPerHost = 3
        self.configuration = config
        super.init()
    }

    func handleEvents(completion: @escaping () -> Void) {
        backgroundCompletion = completion
        _ = session
    }

    func reconnect() async -> Set<UUID> {
        for task in await session.allTasks {
            guard let description = task.taskDescription, let id = UUID(uuidString: description),
                  store?.isPending(id) == true else {
                task.cancel()
                continue
            }
            running[id] = task
            store?.updateProgress(id: id, received: task.countOfBytesReceived, expected: task.countOfBytesExpectedToReceive)
            if task.state == .suspended { task.resume() }
        }
        return Set(running.keys)
    }

    func start(id: UUID, url: URL) {
        let task = session.downloadTask(with: url)
        task.taskDescription = id.uuidString
        running[id] = task
        task.resume()
    }

    func cancel(id: UUID) {
        running.removeValue(forKey: id)?.cancel()
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
                    totalBytesExpectedToWrite: Int64) {
        guard let id = downloadTask.taskDescription.flatMap(UUID.init(uuidString:)) else { return }
        store?.updateProgress(id: id, received: totalBytesWritten, expected: totalBytesExpectedToWrite)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {
        guard let id = downloadTask.taskDescription.flatMap(UUID.init(uuidString:)) else { return }
        store?.finish(id: id, file: location, response: downloadTask.response)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let id = task.taskDescription.flatMap(UUID.init(uuidString:)) else { return }
        if running[id]?.taskIdentifier == task.taskIdentifier { running[id] = nil }
        if let error { store?.fail(id: id, error: error) }
    }

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        let completion = backgroundCompletion
        backgroundCompletion = nil
        completion?()
    }
}
