import Foundation

/// Manages retry logic with exponential backoff and jittered delays
actor RetryManager {
    private let maxRetries: Int
    private let baseDelay: TimeInterval
    private let maxDelay: TimeInterval
    private let jitterRange: Double
    
    init(maxRetries: Int = 3, baseDelay: TimeInterval = 1.0, maxDelay: TimeInterval = 60.0, jitterRange: Double = 0.1) {
        self.maxRetries = maxRetries
        self.baseDelay = baseDelay
        self.maxDelay = maxDelay
        self.jitterRange = jitterRange
    }
    
    /// Execute a task with retry logic
    func execute<T: Sendable>(
        _ task: @Sendable () async throws -> T,
        for request: TranslationRequest
    ) async throws -> T {
        var lastError: Error?
        
        for attempt in 0...maxRetries {
            do {
                return try await task()
            } catch let error as TranslationError {
                lastError = error
                
                // Don't retry if error is not retryable
                guard error.isRetryable else {
                    throw error
                }
                
                // Don't retry on final attempt
                guard attempt < maxRetries else {
                    throw error
                }
                
                // Calculate delay for this attempt
                let delay = calculateDelay(for: attempt, error: error)
                
                // Wait before retrying
                try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                
            } catch {
                // For non-TranslationError types, treat as retryable network errors
                lastError = error
                
                guard attempt < maxRetries else {
                    throw TranslationError.networkError(underlying: error)
                }
                
                let delay = calculateDelay(for: attempt, error: nil)
                try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            }
        }
        
        // This shouldn't be reached, but provide fallback
        throw lastError ?? TranslationError.unknownError(underlying: NSError(domain: "RetryManager", code: -1))
    }
    
    /// Calculate delay with exponential backoff and jitter
    private func calculateDelay(for attempt: Int, error: TranslationError?) -> TimeInterval {
        // Start with error-specific delay if available
        var delay: TimeInterval
        
        if let error = error, let errorDelay = error.retryDelay {
            delay = errorDelay
        } else {
            // Exponential backoff: baseDelay * 2^attempt
            delay = baseDelay * pow(2.0, Double(attempt))
        }
        
        // Cap at maximum delay
        delay = min(delay, maxDelay)
        
        // Add jitter to prevent thundering herd
        let jitter = delay * jitterRange * (Double.random(in: -1.0...1.0))
        delay += jitter
        
        // Ensure minimum delay
        return max(delay, 0.1)
    }
    
    /// Get retry configuration for a specific error type
    func getRetryInfo(for error: TranslationError) -> RetryInfo {
        RetryInfo(
            shouldRetry: error.isRetryable,
            suggestedDelay: error.retryDelay,
            maxRetries: maxRetries
        )
    }
}

/// Information about retry behavior for an error
struct RetryInfo: Sendable {
    let shouldRetry: Bool
    let suggestedDelay: TimeInterval?
    let maxRetries: Int
}

/// Enhanced retry manager with more sophisticated strategies
actor AdvancedRetryManager {
    private let strategy: RetryStrategy
    private let circuitBreaker: CircuitBreaker
    
    init(strategy: RetryStrategy = .exponentialBackoff(), circuitBreaker: CircuitBreaker = CircuitBreaker()) {
        self.strategy = strategy
        self.circuitBreaker = circuitBreaker
    }
    
    func execute<T: Sendable>(
        _ task: @Sendable () async throws -> T,
        context: RetryContext
    ) async throws -> T {
        // Check circuit breaker
        guard await circuitBreaker.canExecute() else {
            throw TranslationError.serverError(statusCode: 503, message: "Circuit breaker is open")
        }
        
        var lastError: Error?
        let maxAttempts = strategy.maxRetries + 1
        
        for attempt in 0..<maxAttempts {
            do {
                let result = try await task()
                
                // Record success for circuit breaker
                await circuitBreaker.recordSuccess()
                
                return result
                
            } catch let error as TranslationError {
                lastError = error
                
                // Record failure for circuit breaker
                await circuitBreaker.recordFailure()
                
                // Check if we should retry
                guard attempt < strategy.maxRetries && error.isRetryable else {
                    throw error
                }
                
                // Calculate delay
                let delay = await strategy.calculateDelay(attempt: attempt, error: error, context: context)
                
                // Wait before retrying
                try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                
            } catch {
                lastError = error
                await circuitBreaker.recordFailure()
                
                guard attempt < strategy.maxRetries else {
                    throw TranslationError.networkError(underlying: error)
                }
                
                let delay = await strategy.calculateDelay(attempt: attempt, error: nil, context: context)
                try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            }
        }
        
        throw lastError ?? TranslationError.unknownError(underlying: NSError(domain: "AdvancedRetryManager", code: -1))
    }
}

/// Retry strategy configuration
enum RetryStrategy: Sendable {
    case exponentialBackoff(baseDelay: TimeInterval = 1.0, maxDelay: TimeInterval = 60.0, multiplier: Double = 2.0, jitter: Double = 0.1)
    case linearBackoff(baseDelay: TimeInterval = 1.0, maxDelay: TimeInterval = 30.0, increment: TimeInterval = 1.0)
    case fixedDelay(delay: TimeInterval = 2.0)
    
    var maxRetries: Int {
        switch self {
        case .exponentialBackoff: return 3
        case .linearBackoff: return 5
        case .fixedDelay: return 3
        }
    }
    
    func calculateDelay(attempt: Int, error: TranslationError?, context: RetryContext) async -> TimeInterval {
        let baseDelay: TimeInterval
        
        switch self {
        case .exponentialBackoff(let base, let max, let multiplier, let jitter):
            baseDelay = min(base * pow(multiplier, Double(attempt)), max)
            let jitterAmount = baseDelay * jitter * Double.random(in: -1.0...1.0)
            return max(0.1, baseDelay + jitterAmount)
            
        case .linearBackoff(let base, let max, let increment):
            baseDelay = min(base + (increment * Double(attempt)), max)
            return baseDelay
            
        case .fixedDelay(let delay):
            return delay
        }
    }
}

/// Context information for retry decisions
struct RetryContext: Sendable {
    let chunkId: UUID
    let chunkIndex: Int
    let startTime: Date
    let totalChunks: Int
    
    var elapsedTime: TimeInterval {
        Date().timeIntervalSince(startTime)
    }
}

/// Circuit breaker to prevent cascading failures
actor CircuitBreaker {
    private let failureThreshold: Int
    private let timeout: TimeInterval
    private let monitoringPeriod: TimeInterval
    
    private var state: CircuitBreakerState = .closed
    private var failureCount: Int = 0
    private var lastFailureTime: Date?
    private var nextAttemptTime: Date?
    
    init(failureThreshold: Int = 5, timeout: TimeInterval = 60.0, monitoringPeriod: TimeInterval = 30.0) {
        self.failureThreshold = failureThreshold
        self.timeout = timeout
        self.monitoringPeriod = monitoringPeriod
    }
    
    func canExecute() -> Bool {
        let now = Date()
        
        switch state {
        case .closed:
            return true
            
        case .open:
            // Check if timeout period has elapsed
            if let nextAttempt = nextAttemptTime, now >= nextAttempt {
                state = .halfOpen
                return true
            }
            return false
            
        case .halfOpen:
            return true
        }
    }
    
    func recordSuccess() {
        state = .closed
        failureCount = 0
        lastFailureTime = nil
        nextAttemptTime = nil
    }
    
    func recordFailure() {
        failureCount += 1
        lastFailureTime = Date()
        
        if failureCount >= failureThreshold {
            state = .open
            nextAttemptTime = Date().addingTimeInterval(timeout)
        }
    }
    
    func getState() -> CircuitBreakerState {
        return state
    }
}

enum CircuitBreakerState: Sendable {
    case closed   // Normal operation
    case open     // Blocking requests
    case halfOpen // Testing if service recovered
}