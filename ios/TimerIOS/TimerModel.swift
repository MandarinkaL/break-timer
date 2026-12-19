import AVFoundation
import Combine
import Foundation
@preconcurrency import UserNotifications

#if canImport(UIKit)
import UIKit
#endif

/// Логика iPhone-версии «Таймера»: таймер перерыва и секундомер.
/// При уходе приложения в фон отсчёт продолжается по Date,
/// а на окончание таймера ставится локальное уведомление со звонком.
@MainActor
final class TimerModel: ObservableObject {
    enum Mode: String, CaseIterable, Identifiable {
        case timer = "Таймер"
        case stopwatch = "Секундомер"

        var id: String { rawValue }
    }

    enum TimerState: Equatable {
        case idle
        case running
        case paused
        case finished
    }

    static let presets = [1, 2, 5, 30, 60]

    @Published var mode: Mode = .timer
    @Published private(set) var selectedMinutes: Int
    @Published private(set) var remaining: TimeInterval
    @Published private(set) var timerState: TimerState = .idle
    @Published private(set) var elapsed: TimeInterval = 0
    @Published private(set) var stopwatchRunning = false
    @Published var soundEnabled: Bool {
        didSet { defaults.set(soundEnabled, forKey: Keys.sound) }
    }
    @Published var showBreakOverlay = false
    @Published var finishToken = 0

    private enum Keys {
        static let minutes = "timerMinutes"
        static let sound = "timerSound"
    }

    private let defaults = UserDefaults.standard
    private let notificationCenter = UNUserNotificationCenter.current()
    private let notificationID = "break-timer-finished"

    private var endDate: Date?
    private var stopwatchStart: Date?
    private var stopwatchBase: TimeInterval = 0
    private var ticker: AnyCancellable?
    private var bellPlayer: AVAudioPlayer?

    init() {
        let savedMinutes = Self.presets.contains(defaults.integer(forKey: Keys.minutes))
            ? defaults.integer(forKey: Keys.minutes)
            : 5
        selectedMinutes = savedMinutes
        remaining = TimeInterval(savedMinutes * 60)
        soundEnabled = defaults.object(forKey: Keys.sound) == nil
            ? true
            : defaults.bool(forKey: Keys.sound)

        ticker = Timer.publish(every: 0.2, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] date in
                self?.tick(now: date)
            }
    }

    // MARK: - Табло

    func tick(now: Date = Date()) {
        if timerState == .running, let end = endDate {
            let left = end.timeIntervalSince(now)
            if left <= 0 {
                finishTimer()
            } else {
                remaining = left
            }
        }
        if stopwatchRunning, let start = stopwatchStart {
            elapsed = stopwatchBase + now.timeIntervalSince(start)
        }
    }

    func appBecameActive() {
        tick()
    }

    func setMode(_ newMode: Mode) {
        mode = newMode
    }

    // MARK: - Таймер перерыва

    func startTimer(minutes: Int? = nil) {
        if let minutes, Self.presets.contains(minutes) {
            selectedMinutes = minutes
            defaults.set(minutes, forKey: Keys.minutes)
        }
        stopBell()
        showBreakOverlay = false
        let total = TimeInterval(selectedMinutes * 60)
        remaining = total
        endDate = Date().addingTimeInterval(total)
        timerState = .running
        scheduleFinishNotification(after: total)
    }

    func pauseTimer() {
        guard timerState == .running, let end = endDate else { return }
        remaining = max(0, end.timeIntervalSinceNow)
        endDate = nil
        timerState = .paused
        cancelFinishNotification()
    }

    func resumeTimer() {
        guard timerState == .paused, remaining > 0 else { return }
        endDate = Date().addingTimeInterval(remaining)
        timerState = .running
        scheduleFinishNotification(after: remaining)
    }

    func resetTimer() {
        endDate = nil
        timerState = .idle
        remaining = TimeInterval(selectedMinutes * 60)
        showBreakOverlay = false
        cancelFinishNotification()
        stopBell()
    }

    func dismissBreak() {
        resetTimer()
    }

    func repeatBreak() {
        startTimer(minutes: selectedMinutes)
    }

    private func finishTimer() {
        endDate = nil
        remaining = 0
        timerState = .finished
        showBreakOverlay = true
        finishToken += 1
        cancelFinishNotification()
        playBell()
        #if canImport(UIKit)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
    }

    var timerProgress: Double {
        let total = Double(selectedMinutes * 60)
        guard total > 0 else { return 0 }
        switch timerState {
        case .idle:
            return 0
        case .finished:
            return 1
        case .running, .paused:
            return min(1, max(0, 1 - remaining / total))
        }
    }

    var timerStatusText: String {
        switch timerState {
        case .idle:
            return "Перерыв на \(selectedMinutes) мин"
        case .running:
            return "Перерыв через"
        case .paused:
            return "Пауза"
        case .finished:
            return "Пора отдохнуть"
        }
    }

    var timerDisplay: String {
        Self.formatTime(Int(ceil(max(0, remaining))))
    }

    // MARK: - Секундомер

    func toggleStopwatch() {
        if stopwatchRunning {
            pauseStopwatch()
        } else {
            startStopwatch()
        }
    }

    func startStopwatch() {
        stopwatchBase = elapsed
        stopwatchStart = Date()
        stopwatchRunning = true
    }

    func pauseStopwatch() {
        if let start = stopwatchStart {
            elapsed = stopwatchBase + Date().timeIntervalSince(start)
        }
        stopwatchStart = nil
        stopwatchRunning = false
    }

    func resetStopwatch() {
        stopwatchStart = nil
        stopwatchRunning = false
        stopwatchBase = 0
        elapsed = 0
    }

    var stopwatchDisplay: String {
        Self.formatTime(Int(elapsed))
    }

    var stopwatchStatusText: String {
        if stopwatchRunning { return "Идёт отсчёт" }
        if elapsed > 0 { return "Пауза" }
        return "Готов"
    }

    var stopwatchProgress: Double {
        elapsed.truncatingRemainder(dividingBy: 60) / 60
    }

    // MARK: - Звук колокола

    private func playBell() {
        guard soundEnabled else { return }
        guard let url = Bundle.main.url(forResource: "bell", withExtension: "wav") else { return }
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.duckOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
        do {
            let player = try AVAudioPlayer(contentsOf: url)
            player.numberOfLoops = 1
            player.prepareToPlay()
            player.play()
            bellPlayer = player
        } catch {
            bellPlayer = nil
        }
    }

    private func stopBell() {
        bellPlayer?.stop()
        bellPlayer = nil
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
    }

    // MARK: - Уведомления

    private func scheduleFinishNotification(after seconds: TimeInterval) {
        let center = notificationCenter
        center.removePendingNotificationRequests(withIdentifiers: [notificationID])
        let content = UNMutableNotificationContent()
        content.title = "Пора сделать перерыв"
        content.body = "Таймер на \(selectedMinutes) мин закончился. Разомнись и дай глазам отдохнуть."
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, seconds), repeats: false)
        let request = UNNotificationRequest(identifier: notificationID, content: content, trigger: trigger)
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            center.add(request)
        }
    }

    private func cancelFinishNotification() {
        notificationCenter.removePendingNotificationRequests(withIdentifiers: [notificationID])
    }

    // MARK: - Форматирование

    static func formatTime(_ totalSeconds: Int) -> String {
        let seconds = max(0, totalSeconds)
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        let secs = seconds % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%02d:%02d", minutes, secs)
    }
}
