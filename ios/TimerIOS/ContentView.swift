import SwiftUI

private extension Color {
    static let timerBackgroundTop = Color(red: 0.14, green: 0.17, blue: 0.24)
    static let timerBackgroundBottom = Color(red: 0.055, green: 0.065, blue: 0.10)
    static let timerOrange = Color(red: 1.0, green: 0.624, blue: 0.039)
    static let timerTeal = Color(red: 0.39, green: 0.82, blue: 0.78)
    static let timerCard = Color(red: 0.12, green: 0.14, blue: 0.20)
}

struct ContentView: View {
    @StateObject private var model = TimerModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            background

            VStack(spacing: 0) {
                header
                modePicker
                    .padding(.top, 14)

                Spacer(minLength: 8)

                dial
                    .padding(.vertical, 4)

                Spacer(minLength: 8)

                if model.mode == .timer {
                    presets
                        .padding(.bottom, 16)
                    timerControls
                } else {
                    stopwatchControls
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 10)
            .padding(.bottom, 14)

            if model.showBreakOverlay {
                BreakOverlay(model: model)
                    .transition(.opacity)
                    .zIndex(10)
            }
        }
        .preferredColorScheme(.dark)
        .animation(.easeInOut(duration: 0.2), value: model.showBreakOverlay)
        .sensoryFeedback(.success, trigger: model.finishToken)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                model.appBecameActive()
            }
        }
    }

    private var background: some View {
        LinearGradient(
            colors: [.timerBackgroundTop, .timerBackgroundBottom],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .ignoresSafeArea()
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Text("ТАЙМЕР · СЕКУНДОМЕР · ЧАСЫ")
                    .font(.system(size: 11, weight: .bold))
                    .tracking(1.2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .foregroundStyle(Color.timerTeal)
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(Self.dateLine(context.date))
                        .font(.system(size: 13, weight: .regular))
                        .foregroundStyle(.white.opacity(0.62))
                        .monospacedDigit()
                }
            }
            Spacer()
            Button {
                model.soundEnabled.toggle()
            } label: {
                Image(systemName: model.soundEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(model.soundEnabled ? Color.timerTeal : .white.opacity(0.5))
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Color.white.opacity(0.08)))
                    .overlay(Circle().stroke(Color.white.opacity(0.08), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(model.soundEnabled ? "Звук включён" : "Звук выключен")
        }
    }

    private var modePicker: some View {
        HStack(spacing: 4) {
            ForEach(TimerModel.Mode.allCases) { item in
                let selected = model.mode == item
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        model.setMode(item)
                    }
                } label: {
                    Text(item.rawValue)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(selected ? Color.white : .white.opacity(0.55))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(
                            Capsule().fill(selected ? Color.white.opacity(0.14) : Color.clear)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Capsule().fill(Color.white.opacity(0.06)))
        .overlay(Capsule().stroke(Color.white.opacity(0.07), lineWidth: 1))
    }

    private var dial: some View {
        let progress: Double
        let time: String
        let status: String
        let accent: Color

        switch model.mode {
        case .timer:
            progress = model.timerProgress
            time = model.timerDisplay
            status = model.timerStatusText
            accent = model.timerState == .finished ? .timerTeal : .timerOrange
        case .stopwatch:
            progress = model.stopwatchProgress
            time = model.stopwatchDisplay
            status = model.stopwatchStatusText
            accent = .timerTeal
        }

        return GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let lineWidth = max(11, side * 0.045)
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.09), lineWidth: lineWidth)

                Circle()
                    .trim(from: 0, to: max(0.0001, progress))
                    .stroke(
                        accent,
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.2), value: progress)
                    .shadow(color: accent.opacity(0.35), radius: 10, x: 0, y: 0)

                VStack(spacing: 8) {
                    Text(time)
                        .font(.system(size: side * 0.22, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .minimumScaleFactor(0.55)
                        .lineLimit(1)
                        .contentTransition(.numericText())
                    Text(status)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .padding(.horizontal, lineWidth + 8)
            }
            .frame(width: side, height: side)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: 330)
        .frame(maxWidth: .infinity)
    }

    private var presets: some View {
        HStack(spacing: 7) {
            ForEach(TimerModel.presets, id: \.self) { minutes in
                let selected = model.selectedMinutes == minutes
                Button {
                    model.startTimer(minutes: minutes)
                } label: {
                    VStack(spacing: 1) {
                        Text("\(minutes)")
                            .font(.system(size: 16, weight: .bold))
                            .monospacedDigit()
                        Text("мин")
                            .font(.system(size: 10, weight: .medium))
                            .opacity(0.7)
                    }
                    .foregroundStyle(selected ? Color.black.opacity(0.88) : Color.white.opacity(0.88))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(selected ? Color.timerOrange : Color.white.opacity(0.08))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(
                                selected ? Color.clear : Color.white.opacity(0.08),
                                lineWidth: 1
                            )
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(minutes) мин")
                .accessibilityIdentifier("preset-\(minutes)")
            }
        }
    }

    private var timerControls: some View {
        HStack(spacing: 12) {
            RoundIconButton(systemName: "arrow.counterclockwise", hint: "Сброс") {
                model.resetTimer()
            }
            .opacity(model.timerState == .idle ? 0.35 : 1)
            .disabled(model.timerState == .idle)

            Button {
                switch model.timerState {
                case .idle:
                    model.startTimer()
                case .running:
                    model.pauseTimer()
                case .paused:
                    model.resumeTimer()
                case .finished:
                    model.repeatBreak()
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: primaryTimerIcon)
                    Text(primaryTimerTitle)
                }
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(Color.black.opacity(0.88))
                .frame(maxWidth: .infinity)
                .frame(height: 58)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color.timerOrange)
                )
            }
            .buttonStyle(.plain)
        }
    }

    private var primaryTimerTitle: String {
        switch model.timerState {
        case .idle: return "Старт"
        case .running: return "Пауза"
        case .paused: return "Продолжить"
        case .finished: return "Ещё раз"
        }
    }

    private var primaryTimerIcon: String {
        switch model.timerState {
        case .idle: return "play.fill"
        case .running: return "pause.fill"
        case .paused: return "play.fill"
        case .finished: return "arrow.clockwise"
        }
    }

    private var stopwatchControls: some View {
        HStack(spacing: 12) {
            RoundIconButton(systemName: "arrow.counterclockwise", hint: "Сброс") {
                model.resetStopwatch()
            }
            .opacity(model.elapsed == 0 && !model.stopwatchRunning ? 0.35 : 1)
            .disabled(model.elapsed == 0 && !model.stopwatchRunning)

            Button {
                model.toggleStopwatch()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: model.stopwatchRunning ? "pause.fill" : "play.fill")
                    Text(model.stopwatchRunning ? "Пауза" : (model.elapsed > 0 ? "Продолжить" : "Старт"))
                }
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(Color.black.opacity(0.88))
                .frame(maxWidth: .infinity)
                .frame(height: 58)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color.timerTeal)
                )
            }
            .buttonStyle(.plain)
        }
    }

    private static func dateLine(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.dateFormat = "d MMMM, EEEE, HH:mm"
        return formatter.string(from: date)
    }
}

private struct RoundIconButton: View {
    let systemName: String
    let hint: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
                .frame(width: 58, height: 58)
                .background(
                    Circle().fill(Color.white.opacity(0.08))
                )
                .overlay(
                    Circle().stroke(Color.white.opacity(0.09), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(hint)
    }
}

private struct BreakOverlay: View {
    @ObservedObject var model: TimerModel

    var body: some View {
        ZStack {
            Color.black.opacity(0.62)
                .ignoresSafeArea()

            VStack(spacing: 16) {
                ZStack {
                    Circle()
                        .fill(Color.timerOrange.opacity(0.16))
                        .frame(width: 74, height: 74)
                    Image(systemName: "bell.fill")
                        .font(.system(size: 30, weight: .semibold))
                        .foregroundStyle(Color.timerOrange)
                }

                Text("Пора сделать перерыв")
                    .font(.system(size: 23, weight: .bold))
                    .multilineTextAlignment(.center)

                Text("Таймер на \(model.selectedMinutes) мин закончился.\nВстань, разомнись и дай глазам отдохнуть.")
                    .font(.system(size: 15))
                    .foregroundStyle(.white.opacity(0.72))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 12) {
                    Button {
                        model.dismissBreak()
                    } label: {
                        Text("Готово")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                            .background(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(Color.white.opacity(0.10))
                            )
                    }
                    .buttonStyle(.plain)

                    Button {
                        model.repeatBreak()
                    } label: {
                        Text("Ещё раз")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(Color.black.opacity(0.88))
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                            .background(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(Color.timerOrange)
                            )
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 4)
            }
            .padding(24)
            .background(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(Color.timerCard)
                    .shadow(color: .black.opacity(0.55), radius: 30, x: 0, y: 16)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .stroke(Color.white.opacity(0.10), lineWidth: 1)
            )
            .padding(.horizontal, 26)
        }
    }
}

#Preview {
    ContentView()
}
