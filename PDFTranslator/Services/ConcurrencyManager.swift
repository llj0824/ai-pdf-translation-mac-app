import Foundation

/// Manages concurrent translation requests with configurable limits
actor ConcurrencyManager {
    private let maxConcurrentRequests: Int
    private let semaphore: AsyncSemaphore
    private var activeTasks: Set<UUID> = []
    private var cancelledTasks: Set<UUID> = []
    
    init(maxConcurrentRequests: Int = 5) {
        self.maxConcurrentRequests = maxConcurrentRequests
        self.semaphore = AsyncSemaphore(value: maxConcurrentRequests)
    }
    
    /// Perform multiple async tasks with concurrency control
    func perform<T: Sendable>(
        _ tasks: [(id: UUID, task: @Sendable () async throws -> T)]
    ) async throws -> [T] {
        return try await withThrowingTaskGroup(of: (UUID, T).self) { group in
            var results: [T] = []
            results.reserveCapacity(tasks.count)
            
            // Add all tasks to the group
            for (id, task) in tasks {
                group.addTask { [weak self] in
                    try await self?.performSingleTask(id: id, task: task) ?? (id, try await task())
                }
            }
            
            // Collect results in order
            var resultMap: [UUID: T] = [:]
            for try await (id, result) in group {
                resultMap[id] = result
            }
            
            // Return results in original order
            for (id, _) in tasks {
                if let result = resultMap[id] {
                    results.append(result)
                }
            }
            
            return results
        }
    }
    
    /// Perform a batch of translation requests with progress reporting
    func performTranslations(
        _ requests: [TranslationRequest],
        apiKey: String,
        openAIClient: OpenAIClient,
        progressHandler: @Sendable @escaping (TranslationProgress) -> Void
    ) async throws -> [TranslationResult] {
        let startTime = Date()
        var completedCount = 0
        let totalCount = requests.count
        
        // Report initial progress
        await MainActor.run {
            progressHandler(TranslationProgress(completed: 0, total: totalCount))
        }
        
        let tasks = requests.map { request in
            (
                id: request.chunk.id,
                task: { @Sendable () async throws -> TranslationResult in
                    let result = try await openAIClient.translateChunk(request, apiKey: apiKey)
                    
                    // Update progress
                    completedCount += 1
                    let elapsed = Date().timeIntervalSince(startTime)
                    let estimatedTotal = totalCount > 0 ? elapsed * Double(totalCount) / Double(completedCount) : 0
                    let remaining = max(0, estimatedTotal - elapsed)
                    
                    await MainActor.run {
                        progressHandler(TranslationProgress(
                            completed: completedCount,
                            total: totalCount,
                            currentChunkIndex: request.chunk.chunkIndex,
                            estimatedTimeRemaining: remaining
                        ))
                    }
                    
                    return result
                }
            )
        }
        
        return try await perform(tasks)
    }
    
    private func performSingleTask<T: Sendable>(
        id: UUID,
        task: @Sendable () async throws -> T
    ) async throws -> (UUID, T) {
        // Check if task was cancelled before starting
        if cancelledTasks.contains(id) {
            throw TranslationError.translationCancelled
        }
        
        // Acquire semaphore to limit concurrency
        await semaphore.wait()
        
        defer {
            semaphore.signal()
            activeTasks.remove(id)
        }
        
        // Check again after acquiring semaphore
        if cancelledTasks.contains(id) {
            throw TranslationError.translationCancelled
        }
        
        activeTasks.insert(id)
        
        do {
            let result = try await task()
            return (id, result)
        } catch {
            // If this specific task was cancelled, throw cancellation error
            if cancelledTasks.contains(id) {
                throw TranslationError.translationCancelled
            }
            throw error
        }
    }
    
    /// Cancel all active and pending tasks
    func cancelAll() {
        cancelledTasks.formUnion(activeTasks)
    }
    
    /// Cancel specific task by ID
    func cancel(taskId: UUID) {
        cancelledTasks.insert(taskId)
    }
    
    /// Get current status
    func getStatus() -> ConcurrencyStatus {
        ConcurrencyStatus(
            activeTaskCount: activeTasks.count,
            maxConcurrentRequests: maxConcurrentRequests,
            cancelledTaskCount: cancelledTasks.count
        )
    }
    
    /// Reset cancellation state (call when starting new batch)
    func reset() {
        cancelledTasks.removeAll()
        activeTasks.removeAll()
    }
}

/// Thread-safe semaphore implementation for async/await
actor AsyncSemaphore {
    private var value: Int
    private var waiters: [CheckedContinuation<Void, Never>] = []
    
    init(value: Int) {
        self.value = value
    }
    
    func wait() async {
        if value > 0 {
            value -= 1
            return
        }
        
        await withCheckedContinuation { continuation in
            waiters.append(continuation)
        }
    }
    
    func signal() {
        if let waiter = waiters.first {
            waiters.removeFirst()
            waiter.resume()
        } else {
            value += 1
        }
    }
}

/// Status information for concurrency manager
struct ConcurrencyStatus: Sendable {
    let activeTaskCount: Int
    let maxConcurrentRequests: Int
    let cancelledTaskCount: Int
    
    var availableSlots: Int {
        maxConcurrentRequests - activeTaskCount
    }
    
    var isAtCapacity: Bool {
        activeTaskCount >= maxConcurrentRequests
    }
}