import Foundation

/// Countdown arithmetic on a persisted `TimerState`. A running timer stores its end time and a paused one its
/// seconds left, so the value is right after the app was suspended or relaunched (SPEC §5.2).
enum Countdown {
    static func start(_ kind: TimerState.Kind, item: UUID, setIndex: Int, seconds: Int, now: Date) -> TimerState {
        TimerState(kind: kind, plannedItemID: item, setIndex: setIndex, targetEndAt: now.addingTimeInterval(TimeInterval(seconds)), pausedRemainingSeconds: nil)
    }

    /// Whole seconds left, rounded up so the display reaches 0 only when time is up.
    static func remaining(_ state: TimerState, now: Date) -> Int {
        if let paused = state.pausedRemainingSeconds { return max(paused, 0) }
        guard let end = state.targetEndAt else { return 0 }
        return max(Int(end.timeIntervalSince(now).rounded(.up)), 0)
    }

    static func isPaused(_ state: TimerState) -> Bool {
        state.pausedRemainingSeconds != nil
    }

    static func pause(_ state: TimerState, now: Date) -> TimerState {
        guard !isPaused(state) else { return state }
        var paused = state
        paused.pausedRemainingSeconds = remaining(state, now: now)
        paused.targetEndAt = nil
        return paused
    }

    static func resume(_ state: TimerState, now: Date) -> TimerState {
        guard let paused = state.pausedRemainingSeconds else { return state }
        var running = state
        running.targetEndAt = now.addingTimeInterval(TimeInterval(paused))
        running.pausedRemainingSeconds = nil
        return running
    }

    static func extend(_ state: TimerState, by seconds: Int, now: Date) -> TimerState {
        var extended = state
        if let paused = state.pausedRemainingSeconds {
            extended.pausedRemainingSeconds = paused + seconds
        } else {
            extended.targetEndAt = now.addingTimeInterval(TimeInterval(remaining(state, now: now) + seconds))
        }
        return extended
    }
}
