import Cocoa

final class BreakWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

final class PillButton: NSButton {
    init(title: String, target: AnyObject?, action: Selector?) {
        super.init(frame: .zero)
        self.title = title
        self.target = target
        self.action = action
        isBordered = false
        bezelStyle = .inline
        setButtonType(.momentaryPushIn)
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        attributedTitle = NSAttributedString(string: title, attributes: [
            .font: NSFont.systemFont(ofSize: 11, weight: .medium),
            .foregroundColor: NSColor.white.withAlphaComponent(0.95),
            .paragraphStyle: paragraph
        ])
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    // У кнопки только с иконкой AppKit закладывает поля ячейки в alignment-rect,
    // и в стеке она выходила 30 px вместо 22 — правая колонка съезжала вверх.
    // Ровный alignment-rect держит все кнопки одной высоты 22 px.
    override var alignmentRectInsets: NSEdgeInsets { NSEdgeInsetsZero }

    override func draw(_ dirtyRect: NSRect) {
        let highlighted = cell?.isHighlighted ?? false
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 7, yRadius: 7)
        NSColor.black.withAlphaComponent(highlighted ? 0.6 : 0.3).setFill()
        path.fill()
        NSColor.white.withAlphaComponent(highlighted ? 0.5 : 0.22).setStroke()
        path.lineWidth = 1
        path.stroke()
        super.draw(dirtyRect)
    }
}

final class DragContainerView: NSView {
    var canDrag: () -> Bool = { true }
    var onTap: (() -> Void)?          // одиночный клик
    var onDoubleClick: (() -> Void)?  // двойной клик

    private var startMouse = NSPoint.zero
    private var startOrigin = NSPoint.zero
    private var dragging = false
    private var moved = false
    private var pendingTap: DispatchWorkItem?

    // Кнопки получают клики сами, всё остальное (цифры, подписи, фон) — тащим/нажимаем окно
    override func hitTest(_ point: NSPoint) -> NSView? {
        if let hit = super.hitTest(point), hit is NSButton { return hit }
        return self
    }

    override func mouseDown(with event: NSEvent) {
        guard canDrag(), let window = window else { return }
        if event.clickCount >= 2 {
            pendingTap?.cancel()
            pendingTap = nil
            dragging = false
            onDoubleClick?()
            return
        }
        dragging = true
        moved = false
        startMouse = NSEvent.mouseLocation
        startOrigin = window.frame.origin
    }

    override func mouseDragged(with event: NSEvent) {
        guard dragging, let window = window else { return }
        let current = NSEvent.mouseLocation
        let dx = current.x - startMouse.x
        let dy = current.y - startMouse.y
        if abs(dx) > 3 || abs(dy) > 3 { moved = true }
        if moved {
            window.setFrameOrigin(NSPoint(x: startOrigin.x + dx, y: startOrigin.y + dy))
        }
    }

    override func mouseUp(with event: NSEvent) {
        guard dragging else { return }
        dragging = false
        if moved { return }
        // одиночный клик ждёт: если это начало двойного — его отменит mouseDown с clickCount == 2
        let work = DispatchWorkItem { [weak self] in self?.onTap?() }
        pendingTap = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
    }
}

final class BreakAppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var window: BreakWindow!
    private var container: DragContainerView!
    private var effectView: NSVisualEffectView!
    private var backingView: NSView!
    private var stack: NSStackView!
    private var titleLabel: NSTextField!
    private var timeLabel: NSTextField!
    private var infoLabel: NSTextField!
    private var leftButtonsStack: NSStackView!
    private var rightButtonsStack: NSStackView!
    private var miniButton: NSButton!
    private var stackBottomConstraint: NSLayoutConstraint!
    private var statusItem: NSStatusItem!

    private var presetButtons: [NSButton] = []

    // Настройки
    private var lastMinutes = 5
    private var soundEnabled = true
    private var clearBackground = false
    /// Плотность тёмной подложки в режиме «только цифры» (0 — нет совсем, 1 — чёрная панель)
    private var clearBackingAlpha: CGFloat = 0.57
    private var isMovable = true
    private var isVisible = true
    private var miniMode = false
    private var ignoreTapUntil = Date.distantPast

    // Состояние
    private var remaining: TimeInterval = 0
    private var running = false
    private var finished = false
    private var started = false
    private var ticker: Timer?
    private var lastBeepSecond = -1

    // Секундомер (шестая кнопка): пуск/стоп, автосброс на ноль через 5 с после стопа
    private var stopwatchMode = false
    private var stopwatchRunning = false
    private var stopwatchElapsed: TimeInterval = 0
    private var stopwatchResetAt: Date?
    private var stopwatchItem: NSMenuItem!
    private let stopwatchResetDelay: TimeInterval =
        ProcessInfo.processInfo.environment["BREAK_SW_RESET"].flatMap { Double($0) } ?? 5

    // Сигнал окончания
    private var chime: NSSound?
    private var alarmTimer: Timer?
    private var alarmOn = false
    private var alarmCount = 0

    // Перетаскивание
    private var hasPositioned = false

    // Меню
    private var startItem: NSMenuItem!
    private var stopItem: NSMenuItem!
    private var moveItem: NSMenuItem!
    private var backgroundItem: NSMenuItem!
    private var soundItem: NSMenuItem!
    private var launchItem: NSMenuItem!
    private var toggleItem: NSMenuItem!
    private var collapseItem: NSMenuItem!

    private let presets = [1, 2, 5, 30, 60]

    // Часы под таймером
    private var clockLabel: NSTextField!
    private var dateLabel: NSTextField!
    private var clockTimer: Timer?
    private var showClock = true
    private var clockItem: NSMenuItem!

    private let clockTimeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    private let clockDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.dateFormat = "EEEE, d MMMM"
        return f
    }()

    private func strongShadow() -> NSShadow {
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.9)
        shadow.shadowBlurRadius = 7
        shadow.shadowOffset = NSSize(width: 0, height: -1)
        return shadow
    }

    // MARK: - Жизненный цикл

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        loadSettings()
        let env = ProcessInfo.processInfo.environment
        if env["BREAK_MUTE"] == "1" { soundEnabled = false }
        buildWindow()
        buildStatusItem()
        applyBackground()
        applyClockVisibility()
        reset(to: lastMinutes)
        if miniMode { setMini(true) }
        positionWindow()
        window.orderFrontRegardless()
        if env["BREAK_MINI"] == "1" { setMini(true) }

        let t = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(t, forMode: .common)
        ticker = t

        let c = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.updateClock()
        }
        RunLoop.main.add(c, forMode: .common)
        clockTimer = c
        updateClock()

        if let raw = env["BREAK_TEST_SECONDS"], let sec = Double(raw), sec > 0 {
            remaining = sec
            started = true
            running = true
            finished = false
            updateDisplay()
        }

        // Тест секундомера: запуск, остановка через N секунд (автосброс — BREAK_SW_RESET)
        if let raw = env["BREAK_SW_TEST"], let sec = Double(raw), sec > 0 {
            toggleStopwatch()
            DispatchQueue.main.asyncAfter(deadline: .now() + sec) { [weak self] in
                self?.toggleStopwatch()
            }
        }
    }

    private func loadSettings() {
        let d = UserDefaults.standard
        lastMinutes = d.object(forKey: "BTMinutes") == nil ? 5 : max(1, d.integer(forKey: "BTMinutes"))
        soundEnabled = d.object(forKey: "BTSound") == nil ? true : d.bool(forKey: "BTSound")
        clearBackground = d.object(forKey: "BTClearBackground") == nil ? true : d.bool(forKey: "BTClearBackground")
        miniMode = d.object(forKey: "BTMini") == nil ? false : d.bool(forKey: "BTMini")
        showClock = d.object(forKey: "BTShowClock") == nil ? true : d.bool(forKey: "BTShowClock")
        if let raw = ProcessInfo.processInfo.environment["BREAK_BACKING"], let v = Double(raw) {
            clearBackingAlpha = CGFloat(max(0, min(1, v)))
        }
        chime = makeChime()
        chime?.volume = 1.0
    }

    /// Колокол лежит в ресурсах приложения (resources/bell.wav).
    /// Если файла нет — откат на системный «Glass», чтобы звук был в любом случае.
    private func makeChime() -> NSSound? {
        if let url = Bundle.main.url(forResource: "bell", withExtension: "wav"),
           let bell = NSSound(contentsOf: url, byReference: false) {
            if ProcessInfo.processInfo.environment["BREAK_DEBUG"] == "1" {
                fputs("chime: bell.wav, \(bell.duration) с\n", stderr)
            }
            return bell
        }
        if ProcessInfo.processInfo.environment["BREAK_DEBUG"] == "1" {
            fputs("chime: bell.wav не найден, беру Glass\n", stderr)
        }
        return NSSound(named: NSSound.Name("Glass"))
    }

    // MARK: - Интерфейс

    private func buildWindow() {
        window = BreakWindow(contentRect: NSRect(x: 0, y: 0, width: 380, height: 190),
                             styleMask: [.borderless],
                             backing: .buffered,
                             defer: false)
        window.level = .statusBar
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.ignoresMouseEvents = false
        window.isMovableByWindowBackground = false
        window.isReleasedWhenClosed = false
        window.delegate = self

        container = DragContainerView()
        container.wantsLayer = true
        container.canDrag = { [weak self] in self?.isMovable ?? false }
        container.onTap = { [weak self] in self?.handleTap() }
        container.onDoubleClick = { [weak self] in self?.toggleMiniMode() }
        window.contentView = container

        backingView = NSView()
        backingView.wantsLayer = true
        backingView.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.8).cgColor
        backingView.layer?.cornerRadius = 16
        backingView.layer?.masksToBounds = true
        backingView.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(backingView)

        effectView = NSVisualEffectView()
        effectView.material = .hudWindow
        effectView.blendingMode = .behindWindow
        effectView.state = .active
        effectView.wantsLayer = true
        effectView.alphaValue = 0.2
        effectView.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(effectView)

        NSLayoutConstraint.activate([
            backingView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            backingView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            backingView.topAnchor.constraint(equalTo: container.topAnchor),
            backingView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            effectView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            effectView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            effectView.topAnchor.constraint(equalTo: container.topAnchor),
            effectView.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])

        titleLabel = NSTextField(labelWithString: "ТАЙМЕР")
        titleLabel.font = NSFont.systemFont(ofSize: 12, weight: .bold)
        titleLabel.textColor = NSColor.systemTeal
        titleLabel.alignment = .center
        titleLabel.maximumNumberOfLines = 1
        titleLabel.shadow = strongShadow()

        timeLabel = NSTextField(labelWithString: "05:00")
        timeLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 22, weight: .bold)
        timeLabel.textColor = .white
        timeLabel.alignment = .center
        timeLabel.maximumNumberOfLines = 1
        timeLabel.shadow = strongShadow()

        infoLabel = NSTextField(labelWithString: "выбери время отдыха")
        infoLabel.font = NSFont.systemFont(ofSize: 10, weight: .medium)
        infoLabel.textColor = NSColor.white.withAlphaComponent(0.85)
        infoLabel.alignment = .center
        infoLabel.maximumNumberOfLines = 1
        infoLabel.shadow = strongShadow()

        // Часы под таймером (перенесены из «Больших часов»)
        clockLabel = NSTextField(labelWithString: "00:00:00")
        clockLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 30, weight: .semibold)
        clockLabel.textColor = .white
        clockLabel.alignment = .center
        clockLabel.maximumNumberOfLines = 1
        clockLabel.shadow = strongShadow()

        dateLabel = NSTextField(labelWithString: "")
        dateLabel.font = NSFont.systemFont(ofSize: 9, weight: .medium)
        dateLabel.textColor = NSColor.white.withAlphaComponent(0.9)
        dateLabel.alignment = .center
        dateLabel.maximumNumberOfLines = 1
        dateLabel.shadow = strongShadow()

        leftButtonsStack = NSStackView()
        leftButtonsStack.orientation = .vertical
        leftButtonsStack.spacing = 4
        leftButtonsStack.alignment = .centerX
        leftButtonsStack.translatesAutoresizingMaskIntoConstraints = false

        rightButtonsStack = NSStackView()
        rightButtonsStack.orientation = .vertical
        rightButtonsStack.spacing = 4
        rightButtonsStack.alignment = .centerX
        rightButtonsStack.translatesAutoresizingMaskIntoConstraints = false

        for minutes in presets {
            let b = PillButton(title: "\(minutes)", target: self,
                               action: #selector(presetPressed(_:)))
            b.controlSize = .small
            b.tag = minutes
            if minutes <= 5 {
                leftButtonsStack.addArrangedSubview(b)
            } else {
                rightButtonsStack.addArrangedSubview(b)
            }
            presetButtons.append(b)
        }

        // Одинаковая ширина кнопок в обеих колонках
        let buttonWidth = (presetButtons.map { $0.intrinsicContentSize.width }.max() ?? 52) + 10
        for b in presetButtons {
            b.widthAnchor.constraint(equalToConstant: buttonWidth).isActive = true
            b.heightAnchor.constraint(equalToConstant: 22).isActive = true
        }

        // Шестая кнопка — секундомер
        let swButton = PillButton(title: "", target: self, action: #selector(stopwatchPressed(_:)))
        swButton.controlSize = .small
        swButton.image = NSImage(systemSymbolName: "stopwatch", accessibilityDescription: "Секундомер")
        swButton.imagePosition = .imageOnly
        swButton.contentTintColor = NSColor.white.withAlphaComponent(0.9)
        swButton.toolTip = "Секундомер: нажми — пуск, ещё раз — стоп, через 5 с сброс"
        if let img = swButton.image {
            swButton.image = img.withSymbolConfiguration(.init(pointSize: 12, weight: .semibold))
        }
        swButton.translatesAutoresizingMaskIntoConstraints = false
        rightButtonsStack.addArrangedSubview(swButton)
        swButton.widthAnchor.constraint(equalToConstant: buttonWidth).isActive = true
        swButton.heightAnchor.constraint(equalToConstant: 22).isActive = true

        let centerStack = NSStackView(views: [titleLabel, timeLabel, infoLabel, clockLabel, dateLabel])
        centerStack.orientation = .vertical
        centerStack.alignment = .centerX
        centerStack.spacing = 4
        centerStack.setCustomSpacing(0, after: titleLabel)
        centerStack.setCustomSpacing(8, after: infoLabel)
        centerStack.setCustomSpacing(0, after: clockLabel)

        stack = NSStackView(views: [leftButtonsStack, centerStack, rightButtonsStack])
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 8),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -8),
            stack.topAnchor.constraint(equalTo: container.topAnchor, constant: 8)
        ])
        stackBottomConstraint = stack.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -8)
        stackBottomConstraint.isActive = true

        miniButton = NSButton()
        miniButton.image = NSImage(systemSymbolName: "chevron.up", accessibilityDescription: "Свернуть")
        miniButton.imagePosition = .imageOnly
        miniButton.isBordered = false
        miniButton.bezelStyle = .inline
        miniButton.contentTintColor = NSColor.white.withAlphaComponent(0.75)
        miniButton.target = self
        miniButton.action = #selector(toggleMiniMode)
        miniButton.toolTip = "Свернуть в маленькое окно"
        miniButton.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(miniButton)

        NSLayoutConstraint.activate([
            miniButton.topAnchor.constraint(equalTo: container.topAnchor, constant: 6),
            miniButton.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -8),
            miniButton.widthAnchor.constraint(equalToConstant: 20),
            miniButton.heightAnchor.constraint(equalToConstant: 20)
        ])

        resizeWindow()
    }

    private func applyBackground() {
        guard effectView != nil, window != nil else { return }
        effectView.isHidden = clearBackground
        backingView?.isHidden = false
        backingView?.layer?.backgroundColor =
            NSColor.black.withAlphaComponent(clearBackground ? clearBackingAlpha : 0.8).cgColor
        window.hasShadow = !clearBackground
        if ProcessInfo.processInfo.environment["BREAK_DEBUG"] == "1" {
            let a = backingView?.layer?.backgroundColor.flatMap { NSColor(cgColor: $0)?.alphaComponent } ?? -1
            FileHandle.standardError.write("bg: clear=\(clearBackground) effHidden=\(effectView.isHidden) effAlpha=\(effectView.alphaValue) backAlpha=\(a) backHidden=\(backingView?.isHidden ?? true) backAlphaVal=\(backingView?.alphaValue ?? -1) containerAlpha=\(container.alphaValue) windowAlpha=\(window.alphaValue)\n".data(using: .utf8)!)
        }
        miniButton?.contentTintColor = NSColor.white.withAlphaComponent(clearBackground ? 0.5 : 0.75)
        backgroundItem?.state = clearBackground ? .on : .off
        resizeWindow()
    }

    private func resizeWindow() {
        guard window != nil, stack != nil else { return }
        let topLeft = hasPositioned ? NSPoint(x: window.frame.minX, y: window.frame.maxY) : nil

        // Меряем натуральную высоту содержимого: снимаем нижнюю привязку, чтобы стек не сжимался окном
        stackBottomConstraint?.isActive = false
        container.layoutSubtreeIfNeeded()
        let fitting = stack.fittingSize
        stackBottomConstraint?.isActive = true

        let padding: CGFloat = miniMode ? 24 : 12
        let height = fitting.height + padding
        let timeW = timeLabel.intrinsicContentSize.width
        let clockW = (showClock && clockLabel != nil) ? clockLabel.intrinsicContentSize.width : 0
        var width: CGFloat
        if miniMode {
            let dateW = dateLabel?.intrinsicContentSize.width ?? 0
            width = max(max(clockW, dateW) + 40, 170)
        } else {
            let infoFont = infoLabel.font ?? NSFont.systemFont(ofSize: 10)
            let infoW = ["нажми — выключить", "можно дальше",
                         "идёт · нажми — стоп",
                         "стоп · сброс через 5 с"]
                .map { ($0 as NSString).size(withAttributes: [.font: infoFont]).width }
                .max() ?? 0
            let centerW = max(max(max(timeW, infoW), clockW), titleLabel.intrinsicContentSize.width)
            let buttonsW = leftButtonsStack.fittingSize.width + 4 + rightButtonsStack.fittingSize.width
            if ProcessInfo.processInfo.environment["BREAK_DEBUG"] == "1" {
                fputs("widths: time=\(timeW) info=\(infoW) clock=\(clockW) title=\(titleLabel.intrinsicContentSize.width) buttons=\(buttonsW)\n", stderr)
            }
            width = max(buttonsW + centerW + 12, 190)
        }

        window.setContentSize(NSSize(width: width, height: height))
        if ProcessInfo.processInfo.environment["BREAK_DEBUG"] == "1" {
            fputs("fit=\(fitting) mini=\(miniMode) -> \(width)x\(height)\n", stderr)
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                fputs("after: win=\(self.window.frame.size) stack=\(self.stack.frame) title=\(self.titleLabel.frame) time=\(self.timeLabel.frame) info=\(self.infoLabel.frame) left=\(self.leftButtonsStack.frame) btn0=\(self.presetButtons.first?.frame ?? .zero)\n", stderr)
            }
        }
        if let topLeft = topLeft {
            window.setFrameOrigin(NSPoint(x: topLeft.x, y: topLeft.y - window.frame.height))
        }
        clampToScreen()
    }

    private func clampToScreen() {
        guard window != nil else { return }
        let frame = window.frame
        let screen = NSScreen.screens.first { $0.visibleFrame.intersects(frame) }
            ?? NSScreen.main
            ?? NSScreen.screens.first
        guard let vf = screen?.visibleFrame else { return }
        var origin = frame.origin
        origin.x = min(max(origin.x, vf.minX + 8), vf.maxX - frame.width - 8)
        origin.y = min(max(origin.y, vf.minY + 8), vf.maxY - frame.height - 8)
        if origin != frame.origin { window.setFrameOrigin(origin) }
    }

    private func setMini(_ mini: Bool) {
        guard window != nil else { return }
        miniMode = mini
        UserDefaults.standard.set(mini, forKey: "BTMini")
        miniButton?.isHidden = mini
        titleLabel?.isHidden = mini
        infoLabel?.isHidden = mini
        leftButtonsStack?.isHidden = mini
        rightButtonsStack?.isHidden = mini
        // В мини-режиме остаются только время и дата — цифры таймера прячем
        timeLabel?.isHidden = mini
        timeLabel?.font = NSFont.monospacedDigitSystemFont(ofSize: 22, weight: .bold)
        timeLabel?.alignment = .center
        clockLabel?.font = NSFont.monospacedDigitSystemFont(ofSize: mini ? 32 : 30, weight: .semibold)
        clockLabel?.alignment = .center
        dateLabel?.font = NSFont.systemFont(ofSize: mini ? 12 : 9, weight: .medium)
        collapseItem?.title = mini ? "Развернуть таймер" : "Свернуть в маленькое окно"
        updateDisplay()
        applyClockVisibility()
        resizeWindow()
        window.orderFrontRegardless()
    }

    @objc private func toggleMiniMode() {
        if ProcessInfo.processInfo.environment["BREAK_DEBUG"] == "1" { fputs("double-click -> mini=\(!miniMode)\n", stderr) }
        setMini(!miniMode)
    }

    private func handleTap() {
        if ProcessInfo.processInfo.environment["BREAK_DEBUG"] == "1" { fputs("tap mini=\(miniMode)\n", stderr) }
        if stopwatchMode {
            toggleStopwatch()
            return
        }
        if miniMode {
            // в мини-режиме любой клик разворачивает таймер: двойной клик,
            // распознанный как два одиночных (медленный), раньше не делал ничего
            setMini(false)
            ignoreTapUntil = Date().addingTimeInterval(0.6)
            return
        }
        if Date() < ignoreTapUntil { return }
        if finished {
            if alarmOn { stopAlarm() } else { reset(to: lastMinutes) }
            return
        }
        togglePause()
    }

    private func positionWindow() {
        guard window != nil else { return }
        let size = window.frame.size
        if let saved = savedOrigin(), isVisibleOnAnyScreen(saved, size: size) {
            window.setFrameOrigin(saved)
        } else if let screen = NSScreen.main ?? NSScreen.screens.first {
            let vf = screen.visibleFrame
            window.setFrameOrigin(NSPoint(x: vf.minX + 18, y: vf.maxY - size.height - 180))
        }
        hasPositioned = true
        clampToScreen()
    }

    private func savedOrigin() -> NSPoint? {
        let d = UserDefaults.standard
        guard d.object(forKey: "BTX") != nil, d.object(forKey: "BTY") != nil else { return nil }
        return NSPoint(x: d.double(forKey: "BTX"), y: d.double(forKey: "BTY"))
    }

    private func isVisibleOnAnyScreen(_ origin: NSPoint, size: NSSize) -> Bool {
        let rect = NSRect(origin: origin, size: size)
        return NSScreen.screens.contains { $0.visibleFrame.intersects(rect) }
    }

    func windowDidMove(_ notification: Notification) {
        guard hasPositioned else { return }
        UserDefaults.standard.set(window.frame.origin.x, forKey: "BTX")
        UserDefaults.standard.set(window.frame.origin.y, forKey: "BTY")
    }

    // MARK: - Логика

    private func reset(to minutes: Int) {
        lastMinutes = max(1, minutes)
        UserDefaults.standard.set(lastMinutes, forKey: "BTMinutes")
        leaveStopwatch()
        remaining = Double(lastMinutes * 60)
        running = false
        finished = false
        started = false
        lastBeepSecond = -1
        stopAlarm()
        updateDisplay()
    }

    private func start(minutes: Int) {
        lastMinutes = max(1, minutes)
        UserDefaults.standard.set(lastMinutes, forKey: "BTMinutes")
        leaveStopwatch()
        remaining = Double(lastMinutes * 60)
        running = true
        finished = false
        started = true
        lastBeepSecond = -1
        stopAlarm()
        play("Glass")
        updateDisplay()
    }

    private func togglePause() {
        guard started, !finished else { return }
        running.toggle()
        updateDisplay()
    }

    private func stop() {
        reset(to: lastMinutes)
    }

    private func tick() {
        if stopwatchMode {
            tickStopwatch()
            return
        }
        guard running else { return }
        remaining -= 0.1
        if remaining <= 0 {
            remaining = 0
            running = false
            finished = true
            lastBeepSecond = -1
            if miniMode { setMini(false) }
            isVisible = true
            toggleItem?.title = "Скрыть таймер"
            window.orderFrontRegardless()
            startAlarm()
            updateDisplay()
            return
        }
        let whole = Int(ceil(remaining))
        if whole <= 3 && whole > 0 && whole != lastBeepSecond {
            lastBeepSecond = whole
            play("Tink")
        }
        updateDisplay()
    }

    private func timeString(_ value: TimeInterval) -> String {
        let total = max(0, Int(ceil(value)))
        if total >= 3600 {
            return String(format: "%d:%02d:%02d", total / 3600, (total % 3600) / 60, total % 60)
        }
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    // MARK: - Секундомер

    private func stopwatchString(_ value: TimeInterval) -> String {
        let total = max(0, Int(value))
        if total >= 3600 {
            return String(format: "%d:%02d:%02d", total / 3600, (total % 3600) / 60, total % 60)
        }
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    @objc private func stopwatchPressed(_ sender: NSButton) {
        toggleStopwatch()
    }

    private func toggleStopwatch() {
        stopAlarm()
        if !stopwatchMode {
            stopwatchMode = true
            stopwatchElapsed = 0
            stopwatchRunning = true
            stopwatchResetAt = nil
        } else if stopwatchRunning {
            stopwatchRunning = false
            stopwatchResetAt = Date().addingTimeInterval(stopwatchResetDelay)
        } else {
            // нажали во время паузы до автосброса — продолжаем с того же места
            stopwatchRunning = true
            stopwatchResetAt = nil
        }
        play("Tink")
        updateDisplay()
    }

    private func tickStopwatch() {
        if stopwatchRunning {
            stopwatchElapsed += 0.1
            updateDisplay()
            return
        }
        if let at = stopwatchResetAt {
            if Date() >= at {
                stopwatchElapsed = 0
                stopwatchResetAt = nil
            }
            updateDisplay()   // обновляем счётчик «сброс через N с»
        }
    }

    private func stopStopwatch() {
        stopwatchRunning = false
        stopwatchResetAt = nil
        stopwatchElapsed = 0
        updateDisplay()
    }

    private func leaveStopwatch() {
        stopwatchMode = false
        stopwatchRunning = false
        stopwatchResetAt = nil
        stopwatchElapsed = 0
    }

    private func updateDisplay() {
        guard timeLabel != nil else { return }

        if stopwatchMode {
            let secondsLeft = stopwatchResetAt.map { max(0, Int(ceil($0.timeIntervalSinceNow))) }
            let titleText: String
            let titleColor: NSColor
            let infoText: String
            let infoColor: NSColor
            if stopwatchRunning {
                titleText = "СЕКУНДОМЕР"
                titleColor = .systemOrange
                infoText = "идёт · нажми — стоп"
                infoColor = .white.withAlphaComponent(0.9)
            } else if let left = secondsLeft {
                titleText = "СЕКУНДОМЕР"
                titleColor = .systemYellow
                infoText = left > 0 ? "стоп · сброс через \(left) с" : "стоп"
                infoColor = .white.withAlphaComponent(0.9)
            } else {
                titleText = "СЕКУНДОМЕР"
                titleColor = .systemTeal
                infoText = ""                   // подсказку «нажми — запустить» убрали
                infoColor = .systemTeal
            }
            titleLabel.attributedStringValue = styled(titleText, font: titleLabel.font!, color: titleColor)
            timeLabel.attributedStringValue = styled(stopwatchString(stopwatchElapsed),
                                                     font: timeLabel.font!, color: .white)
            infoLabel.attributedStringValue = styled(infoText, font: infoLabel.font!, color: infoColor)
            syncInfoVisibility(infoText.isEmpty)
            startItem?.title = stopwatchRunning ? "Пауза" : "Продолжить"
            startItem?.isEnabled = true
            stopItem?.isEnabled = true
            stopwatchItem?.title = stopwatchRunning ? "Остановить секундомер" : "Запустить секундомер"
            return
        }

        let timeText = timeString(remaining)
        let titleColor: NSColor
        let titleText: String
        let infoText: String
        let infoColor: NSColor

        if finished {
            titleText = "ТАЙМЕР ОКОНЧЕН"
            titleColor = NSColor.systemGreen
            infoText = alarmOn ? "нажми — выключить" : "можно дальше"
            infoColor = NSColor.white.withAlphaComponent(0.9)
        } else if running {
            titleText = "ТАЙМЕР"
            titleColor = NSColor.systemOrange
            infoText = ""                       // «отдых N мин» убрали — место экономит
            infoColor = NSColor.white.withAlphaComponent(0.9)
        } else if started {
            titleText = "ТАЙМЕР"               // было «ПАУЗА» — надпись убрали
            titleColor = NSColor.systemOrange
            infoText = ""
            infoColor = NSColor.white.withAlphaComponent(0.9)
        } else {
            titleText = "ТАЙМЕР"
            titleColor = NSColor.systemOrange
            infoText = ""                       // подсказку убрали — нечего выбирать на словах
            infoColor = NSColor.systemOrange
        }

        titleLabel.attributedStringValue = styled(titleText, font: titleLabel.font!, color: titleColor)
        timeLabel.attributedStringValue = styled(timeText, font: timeLabel.font!, color: .white)
        infoLabel.attributedStringValue = styled(infoText, font: infoLabel.font!, color: infoColor)
        syncInfoVisibility(infoText.isEmpty)

        startItem?.title = running ? "Пауза" : "Продолжить"
        startItem?.isEnabled = started && !finished
        stopItem?.isEnabled = started
        stopwatchItem?.title = "Секундомер"
    }

    /// Белый текст с тёмной обводкой и тенью — читается и на тёмном, и на светлом фоне
    private func styled(_ text: String, font: NSFont, color: NSColor) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        return NSAttributedString(string: text, attributes: [
            .font: font,
            .foregroundColor: color,
            .strokeColor: NSColor.black.withAlphaComponent(0.65),
            .strokeWidth: -3.0,
            .shadow: strongShadow(),
            .paragraphStyle: paragraph
        ])
    }

    private func play(_ name: String) {
        guard soundEnabled else { return }
        NSSound(named: NSSound.Name(name))?.play()
    }

    // MARK: - Часы под таймером

    private func updateClock() {
        guard clockLabel != nil else { return }
        let now = Date()
        clockLabel.stringValue = clockTimeFormatter.string(from: now)
        let raw = clockDateFormatter.string(from: now)
        let pretty = raw.isEmpty ? "" : String(raw.prefix(1)).uppercased() + String(raw.dropFirst())
        dateLabel.stringValue = pretty
    }

    /// Строка статуса: пустая подсказка не должна занимать место — прячем её целиком,
    /// чтобы часы и дата поднялись выше и окно стало ниже.
    private func syncInfoVisibility(_ empty: Bool) {
        guard infoLabel != nil else { return }
        let shouldHide = empty || miniMode
        guard infoLabel.isHidden != shouldHide else { return }
        infoLabel.isHidden = shouldHide
        resizeWindow()
    }

    private func applyClockVisibility() {
        guard clockLabel != nil else { return }
        // в мини-режиме время и дата видны всегда — они там единственное содержимое
        clockLabel.isHidden = miniMode ? false : !showClock
        dateLabel.isHidden = miniMode ? false : !showClock
        clockItem?.state = showClock ? .on : .off
        resizeWindow()
    }

    @objc private func toggleClock() {
        showClock.toggle()
        UserDefaults.standard.set(showClock, forKey: "BTShowClock")
        applyClockVisibility()
    }

    // MARK: - Сигнал окончания

    private func startAlarm() {
        stopAlarm()
        updateDisplay()
        guard soundEnabled else { return }
        alarmOn = true
        alarmCount = 0
        ringOnce()
        let t = Timer(timeInterval: 2.6, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            self.alarmCount += 1
            if self.alarmCount > 10 { self.stopAlarm(); return }
            self.ringOnce()
        }
        RunLoop.main.add(t, forMode: .common)
        alarmTimer = t
    }

    private func ringOnce() {
        if chime == nil { chime = makeChime() }
        chime?.volume = 1.0
        chime?.stop()
        chime?.play()
    }

    private func stopAlarm() {
        let wasOn = alarmOn || alarmTimer != nil
        alarmOn = false
        alarmTimer?.invalidate()
        alarmTimer = nil
        chime?.stop()
        if wasOn { updateDisplay() }
    }

    // MARK: - Меню

    private func buildStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "cup.and.saucer", accessibilityDescription: "Таймер")
            button.image?.isTemplate = true
        }

        let menu = NSMenu()

        startItem = NSMenuItem(title: "Продолжить", action: #selector(menuToggle), keyEquivalent: "")
        startItem.target = self
        menu.addItem(startItem)

        stopItem = NSMenuItem(title: "Стоп", action: #selector(menuStop), keyEquivalent: "")
        stopItem.target = self
        menu.addItem(stopItem)

        collapseItem = NSMenuItem(title: "Свернуть в маленькое окно", action: #selector(toggleMiniMode), keyEquivalent: "")
        collapseItem.target = self
        menu.addItem(collapseItem)

        clockItem = NSMenuItem(title: "Часы и дата под таймером", action: #selector(toggleClock), keyEquivalent: "")
        clockItem.target = self
        clockItem.state = showClock ? .on : .off
        menu.addItem(clockItem)

        menu.addItem(.separator())

        let presetsMenu = NSMenu()
        for minutes in presets {
            let item = NSMenuItem(title: "\(minutes) мин", action: #selector(menuPreset(_:)), keyEquivalent: "")
            item.target = self
            item.tag = minutes
            presetsMenu.addItem(item)
        }
        let presetsItem = NSMenuItem(title: "Отдых", action: nil, keyEquivalent: "")
        presetsItem.submenu = presetsMenu
        menu.addItem(presetsItem)

        stopwatchItem = NSMenuItem(title: "Секундомер", action: #selector(menuStopwatch), keyEquivalent: "")
        stopwatchItem.target = self
        menu.addItem(stopwatchItem)

        menu.addItem(.separator())

        toggleItem = NSMenuItem(title: "Скрыть таймер", action: #selector(toggleWindow), keyEquivalent: "")
        toggleItem.target = self
        menu.addItem(toggleItem)

        moveItem = NSMenuItem(title: "Перемещать таймер", action: #selector(toggleMovable), keyEquivalent: "")
        moveItem.target = self
        moveItem.state = .on
        menu.addItem(moveItem)

        let resetPos = NSMenuItem(title: "Сбросить позицию", action: #selector(resetPosition), keyEquivalent: "")
        resetPos.target = self
        menu.addItem(resetPos)

        backgroundItem = NSMenuItem(title: "Прозрачный фон (только цифры)", action: #selector(toggleBackground), keyEquivalent: "")
        backgroundItem.target = self
        backgroundItem.state = clearBackground ? .on : .off
        menu.addItem(backgroundItem)

        soundItem = NSMenuItem(title: "Звуковые сигналы", action: #selector(toggleSound), keyEquivalent: "")
        soundItem.target = self
        soundItem.state = soundEnabled ? .on : .off
        menu.addItem(soundItem)

        menu.addItem(.separator())

        launchItem = NSMenuItem(title: "Запускать при входе", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        launchItem.target = self
        launchItem.state = launchAgentExists() ? .on : .off
        menu.addItem(launchItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Выход", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    @objc private func presetPressed(_ sender: NSButton) {
        start(minutes: sender.tag)
    }

    @objc private func menuPreset(_ sender: NSMenuItem) {
        start(minutes: sender.tag)
    }

    @objc private func menuToggle() {
        if stopwatchMode { toggleStopwatch(); return }
        togglePause()
    }

    @objc private func menuStop() {
        if stopwatchMode { stopStopwatch(); return }
        stop()
    }

    @objc private func menuStopwatch() {
        toggleStopwatch()
    }

    @objc private func toggleWindow() {
        isVisible.toggle()
        if isVisible {
            window.orderFrontRegardless()
            toggleItem.title = "Скрыть таймер"
        } else {
            window.orderOut(nil)
            toggleItem.title = "Показать таймер"
        }
    }

    @objc private func toggleMovable() {
        isMovable.toggle()
        window.ignoresMouseEvents = !isMovable
        moveItem.state = isMovable ? .on : .off
    }

    @objc private func resetPosition() {
        UserDefaults.standard.removeObject(forKey: "BTX")
        UserDefaults.standard.removeObject(forKey: "BTY")
        hasPositioned = false
        positionWindow()
    }

    @objc private func toggleBackground() {
        clearBackground.toggle()
        UserDefaults.standard.set(clearBackground, forKey: "BTClearBackground")
        applyBackground()
    }

    @objc private func toggleSound() {
        soundEnabled.toggle()
        UserDefaults.standard.set(soundEnabled, forKey: "BTSound")
        soundItem.state = soundEnabled ? .on : .off
        if !soundEnabled { stopAlarm() }
    }

    @objc private func toggleLaunchAtLogin() {
        if launchAgentExists() {
            removeLaunchAgent()
            launchItem.state = .off
        } else {
            installLaunchAgent()
            launchItem.state = .on
        }
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    // MARK: - Автозапуск

    private var launchAgentURL: URL {
        URL(fileURLWithPath: NSHomeDirectory())
            .appendingPathComponent("Library/LaunchAgents/com.local.breaktimer.plist")
    }

    private func launchAgentExists() -> Bool {
        FileManager.default.fileExists(atPath: launchAgentURL.path)
    }

    private func installLaunchAgent() {
        let exec = Bundle.main.executablePath ?? "/Applications/BreakTimer.app/Contents/MacOS/BreakTimer"
        let plist: [String: Any] = [
            "Label": "com.local.breaktimer",
            "ProgramArguments": [exec],
            "RunAtLoad": true,
            "KeepAlive": false,
            "ProcessType": "Interactive"
        ]
        do {
            try FileManager.default.createDirectory(at: launchAgentURL.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            try data.write(to: launchAgentURL)
            runLaunchctl(["load", launchAgentURL.path])
        } catch {
            // молча игнорируем
        }
    }

    private func removeLaunchAgent() {
        runLaunchctl(["unload", launchAgentURL.path])
        try? FileManager.default.removeItem(at: launchAgentURL)
    }

    private func runLaunchctl(_ args: [String]) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        p.arguments = args
        try? p.run()
        p.waitUntilExit()
    }
}

let app = NSApplication.shared
let delegate = BreakAppDelegate()
app.delegate = delegate
app.run()
