import AppKit
import ApplicationServices
import CoreGraphics
import Foundation
import QuartzCore
import SQLite3

// MARK: - Data Models

struct ActiveCall: Codable {
    let id: String
    let conversationId: String?
    let channel: String
    let label: String
    let fullName: String
    let detail: String
    let projectName: String?
    let threadTitle: String?
    let userTopic: String?
    let toolName: String?
    let t3ThreadId: String?
    let t3EnvironmentId: String?
    let startedAt: Double

    init(
        id: String,
        conversationId: String?,
        channel: String,
        label: String,
        fullName: String,
        detail: String,
        projectName: String? = nil,
        threadTitle: String? = nil,
        userTopic: String? = nil,
        toolName: String?,
        t3ThreadId: String? = nil,
        t3EnvironmentId: String? = nil,
        startedAt: Double
    ) {
        self.id = id
        self.conversationId = conversationId
        self.channel = channel
        self.label = label
        self.fullName = fullName
        self.detail = detail
        self.projectName = projectName
        self.threadTitle = threadTitle
        self.userTopic = userTopic
        self.toolName = toolName
        self.t3ThreadId = t3ThreadId
        self.t3EnvironmentId = t3EnvironmentId
        self.startedAt = startedAt
    }
}

struct HistoryCall: Codable {
    let id: String?
    let conversationId: String?
    let channel: String
    let label: String
    let fullName: String
    let detail: String
    let toolName: String?
    let t3ThreadId: String?
    let t3EnvironmentId: String?
    let startedAt: Double?
    let finishedAt: Double?
    let durationMs: Int?
    let status: String?

    init(
        id: String?,
        conversationId: String?,
        channel: String,
        label: String,
        fullName: String,
        detail: String,
        toolName: String?,
        t3ThreadId: String? = nil,
        t3EnvironmentId: String? = nil,
        startedAt: Double?,
        finishedAt: Double?,
        durationMs: Int?,
        status: String?
    ) {
        self.id = id
        self.conversationId = conversationId
        self.channel = channel
        self.label = label
        self.fullName = fullName
        self.detail = detail
        self.toolName = toolName
        self.t3ThreadId = t3ThreadId
        self.t3EnvironmentId = t3EnvironmentId
        self.startedAt = startedAt
        self.finishedAt = finishedAt
        self.durationMs = durationMs
        self.status = status
    }
}

struct LastTurnChannel: Codable {
    let channel: String
    let label: String
    let fullName: String
    let detail: String?
    let t3ThreadId: String?
    let t3EnvironmentId: String?
    let finishedAt: Double
    let channels: [String]?

    init(
        channel: String,
        label: String,
        fullName: String,
        detail: String?,
        t3ThreadId: String? = nil,
        t3EnvironmentId: String? = nil,
        finishedAt: Double,
        channels: [String]?
    ) {
        self.channel = channel
        self.label = label
        self.fullName = fullName
        self.detail = detail
        self.t3ThreadId = t3ThreadId
        self.t3EnvironmentId = t3EnvironmentId
        self.finishedAt = finishedAt
        self.channels = channels
    }
}


// MARK: - T3 Code Accounts, SQLite Sync & Codex Quota Models

struct CodexQuotaWindow: Equatable {
    let usedPercent: Double
    let windowMinutes: Int
    let resetsAt: Double?

    var remainingPercent: Int {
        max(0, min(100, Int(round(100.0 - usedPercent))))
    }

    var shortLabel: String {
        if windowMinutes >= 1440 { return "周" }
        if windowMinutes <= 360 { return "5h" }
        return "\(max(1, windowMinutes / 60))h"
    }
}

struct CodexQuotaInfo: Equatable {
    let instanceId: String
    let planType: String?
    let primary: CodexQuotaWindow?
    let secondary: CodexQuotaWindow?
    let fetchedAt: Double
    let source: String // "online" or "local"

    var summaryText: String {
        var parts: [String] = []
        if let p = primary {
            parts.append("\(p.shortLabel) \(p.remainingPercent)%")
        }
        if let s = secondary {
            parts.append("\(s.shortLabel) \(s.remainingPercent)%")
        }
        return parts.joined(separator: " · ")
    }
}

struct T3ProviderAccount: Equatable {
    let instanceId: String
    let driver: String
    let displayName: String
    let enabled: Bool
    let email: String?
    let planType: String?
    let accountId: String?
    let accessToken: String?
    let codexHomePath: String?
    let hasCredentials: Bool
}

struct T3SQLiteRun: Equatable {
    let runId: String
    let threadId: String
    let environmentId: String?
    let provider: String
    let providerInstanceId: String?
    let status: String
    let requestedAt: Double
    let completedAt: Double?
    let model: String?
    let threadTitle: String?
    let projectTitle: String?
    let groupName: String?
    let lastStep: String?
}

struct T3SyncSnapshot: Equatable {
    let activeRuns: [T3SQLiteRun]
    let terminalThreadLatestAt: [String: Double]
    let recentCompleted: [T3SQLiteRun]
    let standaloneCodexTurns: [ActiveTurn]
    let accounts: [T3ProviderAccount]
    let localCodexQuota: [String: CodexQuotaInfo]
    let prefersChinese: Bool
    let fetchedAt: Double

    static let empty = T3SyncSnapshot(
        activeRuns: [],
        terminalThreadLatestAt: [:],
        recentCompleted: [],
        standaloneCodexTurns: [],
        accounts: [],
        localCodexQuota: [:],
        prefersChinese: true,
        fetchedAt: 0
    )
}

struct ActiveTurn: Codable, Equatable {
    let conversationId: String?
    let channel: String
    let label: String
    let fullName: String
    let detail: String?
    let projectName: String?
    let threadTitle: String?
    let userTopic: String?
    let lastStep: String?
    let t3ThreadId: String?
    let t3EnvironmentId: String?
    let invocationNum: Int?
    let startedAt: Double
    let updatedAt: Double

    init(
        conversationId: String?,
        channel: String,
        label: String,
        fullName: String,
        detail: String?,
        projectName: String? = nil,
        threadTitle: String? = nil,
        userTopic: String? = nil,
        lastStep: String? = nil,
        t3ThreadId: String? = nil,
        t3EnvironmentId: String? = nil,
        invocationNum: Int?,
        startedAt: Double,
        updatedAt: Double
    ) {
        self.conversationId = conversationId
        self.channel = channel
        self.label = label
        self.fullName = fullName
        self.detail = detail
        self.projectName = projectName
        self.threadTitle = threadTitle
        self.userTopic = userTopic
        self.lastStep = lastStep
        self.t3ThreadId = t3ThreadId
        self.t3EnvironmentId = t3EnvironmentId
        self.invocationNum = invocationNum
        self.startedAt = startedAt
        self.updatedAt = updatedAt
    }
}

struct ExpandedLiveTask: Equatable {
    let id: String
    let channel: String
    let title: String
    let subtitle: String
    let trailing: String
    let isQueued: Bool
    let t3ThreadId: String?
    let t3EnvironmentId: String?

    init(
        id: String,
        channel: String,
        title: String,
        subtitle: String,
        trailing: String,
        isQueued: Bool,
        t3ThreadId: String? = nil,
        t3EnvironmentId: String? = nil
    ) {
        self.id = id
        self.channel = channel
        self.title = title
        self.subtitle = subtitle
        self.trailing = trailing
        self.isQueued = isQueued
        self.t3ThreadId = t3ThreadId
        self.t3EnvironmentId = t3EnvironmentId
    }
}

struct TopOverlayWindow {
    let boundsCG: CGRect
    let layer: Int
    let ownerPID: pid_t
}

struct MonitorState: Codable {
    let updatedAt: Double?
    let activeCalls: [String: ActiveCall]?
    let activeTurns: [String: ActiveTurn]?
    let lastCall: HistoryCall?
    let lastTurnChannel: LastTurnChannel?
    let history: [HistoryCall]?
}

// MARK: - Pure Notch Geometry & State Machine

struct ScreenMetrics: Equatable {
    let frame: NSRect
    let visibleFrame: NSRect
    let safeAreaTop: CGFloat
    let auxTopLeft: NSRect?
    let auxTopRight: NSRect?
    let menuBarVisible: Bool

    static func from(screen: NSScreen, menuBarVisible: Bool = NSMenu.menuBarVisible()) -> ScreenMetrics {
        let safeTop: CGFloat
        let auxL: NSRect?
        let auxR: NSRect?
        if #available(macOS 12.0, *) {
            safeTop = screen.safeAreaInsets.top
            auxL = screen.auxiliaryTopLeftArea
            auxR = screen.auxiliaryTopRightArea
        } else {
            safeTop = 0
            auxL = nil
            auxR = nil
        }
        return ScreenMetrics(
            frame: screen.frame,
            visibleFrame: screen.visibleFrame,
            safeAreaTop: safeTop,
            auxTopLeft: auxL,
            auxTopRight: auxR,
            menuBarVisible: menuBarVisible
        )
    }
}

struct NotchGeometry: Equatable {
    let hasNotch: Bool
    let screenFrame: NSRect
    let physicalNotchRect: NSRect
    let idleFrame: NSRect
    let activeFrame: NSRect
    let expandedFrame: NSRect
    /// Local-coordinate (flipped: origin at top-left) content area strictly below the physical notch.
    let expandedSafeContentRect: NSRect

    static let idleChinHeight: CGFloat = 0.0
    static let idleEarWidth: CGFloat = 18.0
    static let expandedWidth: CGFloat = 336.0
    static let minExpandedContentHeight: CGFloat = 240.0
    static let maxExpandedContentHeight: CGFloat = 820.0

    static func compute(
        metrics: ScreenMetrics,
        expandedContentHeight: CGFloat = 380.0
    ) -> NotchGeometry {
        let frame = metrics.frame
        let isFullScreenHidden = !metrics.menuBarVisible
            || (metrics.safeAreaTop > 0 && metrics.visibleFrame.maxY >= frame.maxY - 1.0)

        guard metrics.safeAreaTop > 0,
              !isFullScreenHidden,
              let auxL = metrics.auxTopLeft,
              let auxR = metrics.auxTopRight,
              auxR.minX > auxL.maxX + 40.0 else {
            return NotchGeometry(
                hasNotch: false,
                screenFrame: frame,
                physicalNotchRect: .zero,
                idleFrame: .zero,
                activeFrame: .zero,
                expandedFrame: .zero,
                expandedSafeContentRect: .zero
            )
        }

        let notchX = auxL.maxX
        let notchW = auxR.minX - auxL.maxX
        let notchH = metrics.safeAreaTop
        let notchY = frame.maxY - notchH
        let physicalRect = NSRect(x: notchX, y: notchY, width: notchW, height: notchH)

        // Idle: 221x32pt compact bezel (0pt chin below menu bar, 18pt ears incl. 6pt concave flare)
        let earW = min(idleEarWidth, max(0, min(auxL.width, auxR.width)))
        let idleW = notchW + earW * 2.0
        let idleH = notchH + idleChinHeight
        let idleRect = NSRect(x: notchX - earW, y: frame.maxY - idleH, width: idleW, height: idleH)

        // Expanded: compact 336pt width wrapping physical notch cleanly with concave top shoulders
        let clampedContentH = min(
            max(expandedContentHeight, minExpandedContentHeight),
            min(maxExpandedContentHeight, max(minExpandedContentHeight, frame.height - notchH - 80.0))
        )
        let expW = min(expandedWidth, frame.width - 24.0)
        let expH = notchH + clampedContentH
        let rawExpX = physicalRect.midX - expW / 2.0
        let expX = min(max(rawExpX, frame.minX + 12.0), frame.maxX - expW - 12.0)
        let expRect = NSRect(x: expX, y: frame.maxY - expH, width: expW, height: expH)

        // Active: strictly matches Expanded width (336x32pt) and flush 32pt height for high-signal wings
        let activeRect = NSRect(x: expX, y: frame.maxY - idleH, width: expW, height: idleH)

        // Local flipped rect strictly below the physical notch camera area
        let safeContent = NSRect(x: 0, y: notchH, width: expW, height: clampedContentH)

        return NotchGeometry(
            hasNotch: true,
            screenFrame: frame,
            physicalNotchRect: physicalRect,
            idleFrame: idleRect,
            activeFrame: activeRect,
            expandedFrame: expRect,
            expandedSafeContentRect: safeContent
        )
    }

    static func compute(
        for screen: NSScreen,
        menuBarVisible: Bool = NSMenu.menuBarVisible(),
        expandedContentHeight: CGFloat = 380.0
    ) -> NotchGeometry {
        compute(
            metrics: ScreenMetrics.from(screen: screen, menuBarVisible: menuBarVisible),
            expandedContentHeight: expandedContentHeight
        )
    }

    /// Global screen rect of the expanded safe content area (for camera zero-overlap verification).
    var expandedSafeContentGlobalRect: NSRect {
        guard hasNotch else { return .zero }
        return NSRect(
            x: expandedFrame.minX,
            y: expandedFrame.minY,
            width: expandedFrame.width,
            height: expandedFrame.height - physicalNotchRect.height
        )
    }
}

enum NotchHUDState: String, Equatable {
    case idle
    case active
    case expanded
}

final class NotchStateMachine {
    private(set) var state: NotchHUDState = .idle
    private(set) var isActivityPresent: Bool = false
    private(set) var isNotchOccupiedByOtherApp: Bool = false
    var isPinned: Bool = false
    var isBusy: Bool = false

    let hoverExpandDelay: TimeInterval = 0.16
    let hoverCollapseDelay: TimeInterval = 0.32

    private var pendingExpandToken: Int = 0
    private var pendingCollapseToken: Int = 0

    var onStateChange: ((NotchHUDState, NotchHUDState) -> Void)?

    var effectiveActivityPresent: Bool {
        isActivityPresent && !isNotchOccupiedByOtherApp
    }

    func setActivityPresent(_ active: Bool) {
        isActivityPresent = active
        if state != .expanded {
            transition(to: effectiveActivityPresent ? .active : .idle)
        }
    }

    func setNotchOccupiedByOtherApp(_ occupied: Bool) {
        guard occupied != isNotchOccupiedByOtherApp else { return }
        isNotchOccupiedByOtherApp = occupied
        if occupied {
            if state == .expanded && !isPinned && !isBusy {
                transition(to: .idle)
            } else if state == .active {
                transition(to: .idle)
            }
        } else if state != .expanded {
            transition(to: effectiveActivityPresent ? .active : .idle)
        }
    }

    func hoverEntered(schedule: (TimeInterval, @escaping () -> Void) -> Void) {
        pendingCollapseToken += 1
        guard state != .expanded else { return }
        pendingExpandToken += 1
        let token = pendingExpandToken
        schedule(hoverExpandDelay) { [weak self] in
            guard let self = self, self.pendingExpandToken == token else { return }
            self.transition(to: .expanded)
        }
    }

    func hoverExited(schedule: (TimeInterval, @escaping () -> Void) -> Void) {
        pendingExpandToken += 1
        guard state == .expanded, !isPinned, !isBusy else { return }
        pendingCollapseToken += 1
        let token = pendingCollapseToken
        schedule(hoverCollapseDelay) { [weak self] in
            guard let self = self, self.pendingCollapseToken == token else { return }
            guard !self.isPinned, !self.isBusy else { return }
            self.transition(to: self.effectiveActivityPresent ? .active : .idle)
        }
    }

    func clickExpand() {
        pendingExpandToken += 1
        pendingCollapseToken += 1
        transition(to: .expanded)
    }

    func collapseImmediately(force: Bool = false) {
        pendingExpandToken += 1
        pendingCollapseToken += 1
        if force {
            isPinned = false
        }
        guard force || (!isPinned && !isBusy) else { return }
        transition(to: effectiveActivityPresent ? .active : .idle)
    }

    private func transition(to next: NotchHUDState) {
        guard next != state else { return }
        let prev = state
        state = next
        onStateChange?(prev, next)
    }
}

// MARK: - Non-Activating Notch Panel & Interactive AppKit Controls

final class NotchPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }

    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = false
        hidesOnDeactivate = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        animationBehavior = .none
        ignoresMouseEvents = false
    }
}

final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

final class NonActivatingActionView: NSView {
    override var isFlipped: Bool { true }
    var isEnabled: Bool = true {
        didSet {
            alphaValue = isEnabled ? 1.0 : 0.48
            needsDisplay = true
        }
    }
    var normalBackground: NSColor = .clear {
        didSet { updateBackground() }
    }
    var hoverBackground: NSColor = NSColor(white: 1.0, alpha: 0.08)
    var cornerRadius: CGFloat = 8.0 {
        didSet { layer?.cornerRadius = cornerRadius }
    }
    var hoverCursor: NSCursor?
    var onClick: (() -> Void)?

    private var isHovered = false
    private var trackingAreaRef: NSTrackingArea?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = cornerRadius
        layer?.cornerCurve = .continuous
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        super.resetCursorRects()
        if isEnabled, let cursor = hoverCursor {
            addCursorRect(bounds, cursor: cursor)
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let old = trackingAreaRef { removeTrackingArea(old) }
        let ta = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(ta)
        trackingAreaRef = ta
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        updateBackground()
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        updateBackground()
    }

    override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        layer?.backgroundColor = hoverBackground.withAlphaComponent(min(0.22, hoverBackground.alphaComponent + 0.08)).cgColor
    }

    override func mouseUp(with event: NSEvent) {
        updateBackground()
        guard isEnabled else { return }
        let loc = convert(event.locationInWindow, from: nil)
        if bounds.contains(loc) {
            onClick?()
        }
    }

    private func updateBackground() {
        let color = (isHovered && isEnabled) ? hoverBackground : normalBackground
        layer?.backgroundColor = color.cgColor
    }
}

final class ProgressBarView: NSView {
    var progress: CGFloat = 0 {
        didSet { needsDisplay = true }
    }
    var fillColor: NSColor = NSColor(srgbRed: 0.19, green: 0.82, blue: 0.35, alpha: 1.0) {
        didSet { needsDisplay = true }
    }
    var trackColor: NSColor = NSColor(white: 1.0, alpha: 0.10)

    override func draw(_ dirtyRect: NSRect) {
        let r = bounds.height / 2.0
        trackColor.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: r, yRadius: r).fill()

        let clamped = max(0, min(1, progress))
        if clamped > 0 {
            let fillW = max(bounds.height, bounds.width * clamped)
            let fillRect = NSRect(x: 0, y: 0, width: min(bounds.width, fillW), height: bounds.height)
            fillColor.setFill()
            NSBezierPath(roundedRect: fillRect, xRadius: r, yRadius: r).fill()
        }
    }
}

final class DotView: NSView {
    var dotColor: NSColor = NSColor(white: 0.42, alpha: 1.0) {
        didSet { needsDisplay = true }
    }
    var haloAlpha: CGFloat = 0 {
        didSet { needsDisplay = true }
    }
    var coreDiameter: CGFloat = 6.0 {
        didSet { needsDisplay = true }
    }

    override func draw(_ dirtyRect: NSRect) {
        if haloAlpha > 0.01 {
            dotColor.withAlphaComponent(haloAlpha).setFill()
            NSBezierPath(ovalIn: bounds).fill()
        }
        let d = min(coreDiameter, min(bounds.width, bounds.height))
        let rect = NSRect(x: (bounds.width - d) / 2.0, y: (bounds.height - d) / 2.0, width: d, height: d)
        dotColor.setFill()
        NSBezierPath(ovalIn: rect).fill()
    }
}

// MARK: - Notch HUD View Snapshot

struct NotchRenderSnapshot {
    let hudState: NotchHUDState
    let geometry: NotchGeometry
    let activeChannel: String
    let isActive: Bool
    let activeTitle: String
    let wingLeftTop: String
    let wingLeftBottom: String
    let wingRightTopStatus: String
    let wingRightTopTimer: String
    let wingRightBottomDotChannel: String?
    let wingRightBottomText: String
    let haloAlpha: CGFloat
    let activeCalls: [ActiveCall]
    let activeTurns: [ActiveTurn]
    let idleSummary: String
    let idleChannel: String
    let idleThreadId: String?
    let idleEnvironmentId: String?
    let defaultT3EnvironmentId: String?
    let recentHistory: [HistoryCall]
    let isPinned: Bool
    let now: TimeInterval
    let isAccessibilityTrusted: Bool
}

final class NotchContentView: NSView {
    override var isFlipped: Bool { true }

    var onHoverEnter: (() -> Void)?
    var onHoverExit: (() -> Void)?
    var onLeftClickCompact: (() -> Void)?
    var onRightClick: ((NSEvent) -> Void)?
    var onTogglePin: (() -> Void)?
    var onOpenThread: ((String?, String?) -> Void)?
    var onSelectProfile: ((String) -> Void)?
    var onRefreshQuota: (() -> Void)?
    var onClearHistory: (() -> Void)?
    var onRevealStateFile: (() -> Void)?
    var onRequestAccessibility: (() -> Void)?
    var onQuit: (() -> Void)?

    static let topBleed: CGFloat = 2.0
    var topBleed: CGFloat = 0.0
    private var trackingAreaRef: NSTrackingArea?
    private var currentState: NotchHUDState = .idle
    private var currentNotchHeight: CGFloat = 32.0
    private var currentNotchWidth: CGFloat = 185.0
    private var currentIdleWidth: CGFloat = 221.0
    private var currentActiveWidth: CGFloat = 336.0

    // Background shell layer
    private let bgLayer = CAShapeLayer()
    private let borderLayer = CAShapeLayer()
    private let wingsMaskLayer = CAShapeLayer()
    private let expandedMaskLayer = CAShapeLayer()

    // Compact notch-edge dot (Idle dim micro-dot)
    private let notchDot = DotView(frame: .zero)

    // Strictly symmetric 32pt dual-line horizontal notch wings (Active)
    private let activeWingsContainer = FlippedView(frame: .zero)
    private let activeWingDot = DotView(frame: .zero)
    private let activeWingLeftTopLabel = NSTextField(labelWithString: "")
    private let activeWingLeftBottomLabel = NSTextField(labelWithString: "")
    private let activeWingRightTopLabel = NSTextField(labelWithString: "")
    private let activeWingRightBottomLabel = NSTextField(labelWithString: "")

    // Expanded view
    private let expandedContainer = FlippedView(frame: .zero)
    private let topLeftBadge = NSTextField(labelWithString: "AI 通道")
    private let pinButton = NonActivatingActionView(frame: .zero)
    private let pinLabel = NSTextField(labelWithString: "钉住")
    private let contentStack = FlippedView(frame: .zero)
    private var lastExpandedSignature: String = ""
    private var liveHaloDots: [DotView] = []

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = false

        bgLayer.fillColor = NSColor(srgbRed: 0.03, green: 0.035, blue: 0.045, alpha: 0.98).cgColor
        borderLayer.fillColor = NSColor.clear.cgColor
        borderLayer.strokeColor = NSColor(white: 1.0, alpha: 0.08).cgColor
        borderLayer.lineWidth = 1.0
        layer?.addSublayer(bgLayer)
        layer?.addSublayer(borderLayer)

        // Compact notch-edge indicator dot
        notchDot.dotColor = NSColor(white: 0.42, alpha: 0.72)
        notchDot.coreDiameter = 4.2
        notchDot.haloAlpha = 0
        addSubview(notchDot)

        // Symmetric 32pt dual-line horizontal notch wings (336pt)
        activeWingsContainer.wantsLayer = true
        activeWingsContainer.layer?.mask = wingsMaskLayer
        activeWingDot.coreDiameter = 5.4
        activeWingsContainer.addSubview(activeWingDot)

        activeWingLeftTopLabel.font = NSFont.systemFont(ofSize: 9.0, weight: .semibold)
        activeWingLeftTopLabel.textColor = NSColor(white: 0.64, alpha: 1.0)
        activeWingLeftTopLabel.lineBreakMode = .byTruncatingTail
        activeWingLeftTopLabel.maximumNumberOfLines = 1
        activeWingsContainer.addSubview(activeWingLeftTopLabel)

        activeWingLeftBottomLabel.font = NSFont.systemFont(ofSize: 10.5, weight: .medium)
        activeWingLeftBottomLabel.textColor = NSColor(white: 0.96, alpha: 1.0)
        activeWingLeftBottomLabel.lineBreakMode = .byTruncatingTail
        activeWingLeftBottomLabel.maximumNumberOfLines = 1
        activeWingsContainer.addSubview(activeWingLeftBottomLabel)

        activeWingRightTopLabel.font = NSFont.systemFont(ofSize: 9.0, weight: .medium)
        activeWingRightTopLabel.textColor = NSColor(white: 0.64, alpha: 1.0)
        activeWingRightTopLabel.alignment = .right
        activeWingRightTopLabel.lineBreakMode = .byTruncatingTail
        activeWingRightTopLabel.maximumNumberOfLines = 1
        activeWingsContainer.addSubview(activeWingRightTopLabel)

        activeWingRightBottomLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .bold)
        activeWingRightBottomLabel.alignment = .right
        activeWingRightBottomLabel.lineBreakMode = .byTruncatingTail
        activeWingRightBottomLabel.maximumNumberOfLines = 1
        activeWingsContainer.addSubview(activeWingRightBottomLabel)
        addSubview(activeWingsContainer)

        // Expanded header flanks (strictly outside physical camera notch)
        topLeftBadge.font = NSFont.systemFont(ofSize: 11, weight: .semibold)
        topLeftBadge.textColor = NSColor(white: 0.62, alpha: 1.0)
        expandedContainer.addSubview(topLeftBadge)

        pinButton.cornerRadius = 6
        pinButton.normalBackground = NSColor(white: 1.0, alpha: 0.06)
        pinButton.hoverBackground = NSColor(white: 1.0, alpha: 0.14)
        pinButton.onClick = { [weak self] in self?.onTogglePin?() }
        pinLabel.font = NSFont.systemFont(ofSize: 10.5, weight: .medium)
        pinLabel.textColor = NSColor(white: 0.78, alpha: 1.0)
        pinLabel.alignment = .center
        pinButton.addSubview(pinLabel)
        expandedContainer.addSubview(pinButton)

        expandedContainer.wantsLayer = true
        expandedContainer.layer?.mask = expandedMaskLayer
        expandedContainer.addSubview(contentStack)
        addSubview(expandedContainer)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        if let path = bgLayer.path, !path.contains(local) {
            return nil
        }
        return super.hitTest(point)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let old = trackingAreaRef { removeTrackingArea(old) }
        let ta = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(ta)
        trackingAreaRef = ta
    }

    override func mouseEntered(with event: NSEvent) {
        onHoverEnter?()
    }

    override func mouseExited(with event: NSEvent) {
        onHoverExit?()
    }

    override func mouseUp(with event: NSEvent) {
        if currentState != .expanded {
            onLeftClickCompact?()
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        onRightClick?(event)
    }

    private func currentOpenRatio(width: CGFloat, state: NotchHUDState) -> CGFloat {
        if state == .expanded { return 1.0 }
        let span = max(1.0, currentActiveWidth - currentIdleWidth)
        return min(1.0, max(0.0, (width - currentIdleWidth) / span))
    }

    private func smoothstep(_ edge0: CGFloat, _ edge1: CGFloat, _ x: CGFloat) -> CGFloat {
        let t = min(1.0, max(0.0, (x - edge0) / max(0.0001, edge1 - edge0)))
        return t * t * (3.0 - 2.0 * t)
    }

    private func bezelTopFlare(width: CGFloat, height: CGFloat, state: NotchHUDState) -> CGFloat {
        let openRatio = currentOpenRatio(width: width, state: state)
        let rawFlare: CGFloat = 6.0 + 2.0 * openRatio
        return min(rawFlare, min(width * 0.08, height * 0.35))
    }

    override func layout() {
        super.layout()
        updateBezelShape()

        let bleed = topBleed
        let openRatio = currentOpenRatio(width: bounds.width, state: currentState)
        let flare = bezelTopFlare(width: bounds.width, height: max(24, bounds.height - bleed), state: currentState)
        let isCompactAnimating = (currentState != .expanded) && (bounds.width > currentIdleWidth + 0.5)

        if currentState == .expanded {
            notchDot.isHidden = true
            activeWingsContainer.isHidden = true
            expandedContainer.isHidden = false
            expandedContainer.alphaValue = min(1.0, max(0.0, (bounds.height - bleed - currentNotchHeight) / 36.0))
        } else if currentState == .active || isCompactAnimating {
            expandedContainer.isHidden = true
            notchDot.isHidden = (openRatio >= 0.42)
            notchDot.alphaValue = max(0.0, 1.0 - openRatio / 0.38)
            activeWingsContainer.isHidden = false
            activeWingsContainer.alphaValue = 1.0

            let dotAlpha = min(1.0, openRatio / 0.30)
            let textAlpha = smoothstep(0.24, 0.90, openRatio)
            activeWingDot.alphaValue = dotAlpha
            activeWingLeftTopLabel.alphaValue = textAlpha
            activeWingLeftBottomLabel.alphaValue = textAlpha
            activeWingRightTopLabel.alphaValue = textAlpha
            activeWingRightBottomLabel.alphaValue = textAlpha
        } else {
            expandedContainer.isHidden = true
            activeWingsContainer.isHidden = true
            notchDot.isHidden = false
            notchDot.alphaValue = 1.0
        }

        // Indicator dot centered inside left visible ear body (x in [flare, earW]) at flush 32pt height
        let dotBox: CGFloat = 10
        let earW = max(0, (bounds.width - currentNotchWidth) / 2.0)
        if earW - flare >= dotBox {
            notchDot.frame = NSRect(
                x: flare + (earW - flare - dotBox) / 2.0 + 0.5,
                y: bleed + (currentNotchHeight - dotBox) / 2.0,
                width: dotBox,
                height: dotBox
            )
        } else if earW >= dotBox {
            notchDot.frame = NSRect(
                x: (earW - dotBox) / 2.0 + 0.5,
                y: bleed + (currentNotchHeight - dotBox) / 2.0,
                width: dotBox,
                height: dotBox
            )
        } else {
            let rimH = max(NotchGeometry.idleChinHeight, bounds.height - bleed - currentNotchHeight)
            notchDot.frame = NSRect(
                x: (bounds.width - dotBox) / 2.0,
                y: bleed + currentNotchHeight + (rimH - dotBox) / 2.0,
                width: dotBox,
                height: dotBox
            )
        }

        // Concave-flared 336x32pt dual-line horizontal notch wings flanking physical hardware notch (Active)
        activeWingsContainer.frame = bounds
        let wDotSize: CGFloat = 9
        let slideOffset = (1.0 - smoothstep(0.12, 1.0, openRatio)) * 8.0
        activeWingDot.frame = NSRect(x: flare + 4, y: bleed + (currentNotchHeight - wDotSize) / 2.0, width: wDotSize, height: wDotSize)
        let leftTextX = flare + 16 + slideOffset
        let fullWingW = max(0, (currentActiveWidth - currentNotchWidth) / 2.0)
        let leftTextW = max(0, fullWingW - (flare + 16) - 3)
        activeWingLeftTopLabel.frame = NSRect(x: leftTextX, y: bleed + 4, width: leftTextW, height: 11)
        activeWingLeftBottomLabel.frame = NSRect(x: leftTextX, y: bleed + 15, width: leftTextW, height: 13)
        let rightW = max(0, fullWingW - 3 - flare - 4)
        let rightX = bounds.width - flare - 4 - rightW - slideOffset
        activeWingRightTopLabel.frame = NSRect(x: rightX, y: bleed + 4, width: rightW, height: 11)
        if activeWingRightTopLabel.isHidden {
            activeWingRightBottomLabel.frame = NSRect(x: rightX, y: bleed + (currentNotchHeight - 16) / 2.0, width: rightW, height: 16)
        } else {
            activeWingRightBottomLabel.frame = NSRect(x: rightX, y: bleed + 15, width: rightW, height: 13)
        }

        // Expanded flanks & safe content below physical notch (respecting concave top flare)
        expandedContainer.frame = bounds
        let flankW = max(0, (bounds.width - currentNotchWidth) / 2.0)
        topLeftBadge.frame = NSRect(x: flare + 10, y: bleed + (currentNotchHeight - 15) / 2.0, width: max(0, flankW - flare - 14), height: 15)
        let pinW: CGFloat = 42
        let pinH: CGFloat = 20
        pinButton.frame = NSRect(x: bounds.width - flare - 10 - pinW, y: bleed + (currentNotchHeight - pinH) / 2.0, width: pinW, height: pinH)
        pinLabel.frame = NSRect(x: 0, y: 2, width: pinW, height: 15)

        contentStack.frame = NSRect(
            x: 0,
            y: bleed + currentNotchHeight,
            width: bounds.width,
            height: max(0, bounds.height - bleed - currentNotchHeight)
        )
    }

    private func updateBezelShape() {
        let w = bounds.width
        let h = bounds.height
        let bleed = topBleed
        let logicalH = max(24.0, h - bleed)
        let openRatio = currentOpenRatio(width: w, state: currentState)
        let flare = bezelTopFlare(width: w, height: logicalH, state: currentState)
        let targetRadius: CGFloat
        if currentState == .expanded {
            targetRadius = 18.0
        } else {
            targetRadius = 9.0 + 1.0 * openRatio
        }
        let bodyW = max(2.0, w - flare * 2.0)
        let r = min(targetRadius, min(bodyW / 2.0, max(2.0, logicalH - flare)))

        // Apple physical notch silhouette with topBleed offscreen overfill (zero 0.5-1px top gap)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: 0))
        if bleed > 0 {
            path.addLine(to: CGPoint(x: 0, y: bleed))
        }
        path.addQuadCurve(to: CGPoint(x: flare, y: bleed + flare), control: CGPoint(x: flare, y: bleed))
        path.addLine(to: CGPoint(x: flare, y: h - r))
        path.addQuadCurve(to: CGPoint(x: flare + r, y: h), control: CGPoint(x: flare, y: h))
        path.addLine(to: CGPoint(x: w - flare - r, y: h))
        path.addQuadCurve(to: CGPoint(x: w - flare, y: h - r), control: CGPoint(x: w - flare, y: h))
        path.addLine(to: CGPoint(x: w - flare, y: bleed + flare))
        path.addQuadCurve(to: CGPoint(x: w, y: bleed), control: CGPoint(x: w - flare, y: bleed))
        if bleed > 0 {
            path.addLine(to: CGPoint(x: w, y: 0))
        }
        path.closeSubpath()

        // Open border path starting below y_screen = 1pt, never closing across screen top
        let borderPath = CGMutablePath()
        let borderStartY = bleed + 0.16 * flare
        let borderStartX = 0.64 * flare
        let borderCtrlY = bleed + 0.40 * flare
        borderPath.move(to: CGPoint(x: borderStartX, y: borderStartY))
        borderPath.addQuadCurve(to: CGPoint(x: flare, y: bleed + flare), control: CGPoint(x: flare, y: borderCtrlY))
        borderPath.addLine(to: CGPoint(x: flare, y: h - r))
        borderPath.addQuadCurve(to: CGPoint(x: flare + r, y: h), control: CGPoint(x: flare, y: h))
        borderPath.addLine(to: CGPoint(x: w - flare - r, y: h))
        borderPath.addQuadCurve(to: CGPoint(x: w - flare, y: h - r), control: CGPoint(x: w - flare, y: h))
        borderPath.addLine(to: CGPoint(x: w - flare, y: bleed + flare))
        borderPath.addQuadCurve(to: CGPoint(x: w - borderStartX, y: borderStartY), control: CGPoint(x: w - flare, y: borderCtrlY))

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        bgLayer.path = path
        // Pure opaque #000000 across all states so Expanded blends seamlessly with physical notch bezel
        bgLayer.fillColor = NSColor.black.cgColor
        wingsMaskLayer.path = path
        expandedMaskLayer.path = path

        borderLayer.path = borderPath
        borderLayer.strokeColor = (currentState == .expanded)
            ? NSColor(white: 1.0, alpha: 0.12).cgColor
            : NSColor.clear.cgColor
        CATransaction.commit()
    }

    static func shortT3AccountChipTitle(
        account: T3ProviderAccount,
        isRunning: Bool
    ) -> String {
        var name = account.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.hasPrefix("Antigravity "), name.count > "Antigravity ".count {
            let suffix = String(name.dropFirst("Antigravity ".count)).trimmingCharacters(in: .whitespacesAndNewlines)
            if !suffix.isEmpty { name = "AG·\(suffix)" }
        }
        let status = isRunning ? "运行中" : (account.hasCredentials ? "就绪" : "未登录")
        return "\(name) · \(status)"
    }

    static func layoutOtherAccountChipRows(
        otherAccounts: [T3ProviderAccount],
        activeIds: Set<String>,
        innerW: CGFloat
    ) -> [[(account: T3ProviderAccount, title: String, isRunning: Bool, width: CGFloat)]] {
        guard !otherAccounts.isEmpty else { return [] }
        let font = NSFont.systemFont(ofSize: 10, weight: .medium)
        let attrs: [NSAttributedString.Key: Any] = [.font: font]
        var rows: [[(account: T3ProviderAccount, title: String, isRunning: Bool, width: CGFloat)]] = [[]]
        var curX: CGFloat = 0

        for acc in otherAccounts {
            let isRunning = activeIds.contains(acc.instanceId)
            let title = shortT3AccountChipTitle(account: acc, isRunning: isRunning)
            let textW = (title as NSString).size(withAttributes: attrs).width
            let chipW = min(innerW, max(62, ceil(textW) + 22))
            if !rows[rows.count - 1].isEmpty && (curX + chipW > innerW) {
                rows.append([])
                curX = 0
            }
            rows[rows.count - 1].append((acc, title, isRunning, chipW))
            curX += chipW + 6
        }
        return rows.filter { !$0.isEmpty }
    }

    func computeExpandedContentHeight(for snapshot: NotchRenderSnapshot) -> CGFloat {
        var h: CGFloat = 8
        h += 18
        let liveTasks = ChannelMonitorApp.buildExpandedLiveTasks(
            activeCalls: snapshot.activeCalls,
            activeTurns: snapshot.activeTurns,
            now: snapshot.now
        )
        if liveTasks.isEmpty {
            h += 33 + 5
        } else {
            let activeRows = min(4, liveTasks.count)
            h += CGFloat(activeRows) * 46 + 5
        }

        h += 18
        let histCount = max(1, min(5, snapshot.recentHistory.count))
        h += CGFloat(histCount) * 20 + 8

        if !snapshot.isAccessibilityTrusted {
            h += 30
        }

        h += 9 + 22 + 12
        return h
    }

    static func compactIndicatorStyle(
        activeChannel: String,
        isActive: Bool,
        hasBannerStatus: Bool,
        haloAlpha: CGFloat,
        colorProvider: (String) -> NSColor
    ) -> (color: NSColor, coreDiameter: CGFloat, haloAlpha: CGFloat) {
        if !isActive && !hasBannerStatus && activeChannel == "idle" {
            return (NSColor(white: 0.48, alpha: 0.78), 4.4, 0)
        }
        return (colorProvider(activeChannel), 5.2, isActive ? haloAlpha : 0)
    }

    func apply(
        snapshot: NotchRenderSnapshot,
        colorProvider: (String) -> NSColor,
        formatClock: (Double) -> String,
        formatDuration: (Int?) -> String,
        truncateFn: (String, Int) -> String
    ) {
        currentState = snapshot.hudState
        currentNotchHeight = max(24, snapshot.geometry.physicalNotchRect.height)
        currentNotchWidth = max(140, snapshot.geometry.physicalNotchRect.width)
        if snapshot.geometry.idleFrame.width > 0 {
            currentIdleWidth = snapshot.geometry.idleFrame.width
        }
        if snapshot.geometry.activeFrame.width > 0 {
            currentActiveWidth = snapshot.geometry.activeFrame.width
        }

        if snapshot.hudState == .idle {
            let style = Self.compactIndicatorStyle(
                activeChannel: snapshot.activeChannel,
                isActive: snapshot.isActive,
                hasBannerStatus: !snapshot.wingRightTopStatus.isEmpty,
                haloAlpha: snapshot.haloAlpha,
                colorProvider: colorProvider
            )
            notchDot.dotColor = style.color
            notchDot.coreDiameter = style.coreDiameter
            notchDot.haloAlpha = style.haloAlpha
        } else if snapshot.hudState == .active {
            let chColor = colorProvider(snapshot.activeChannel)
            activeWingDot.dotColor = chColor
            activeWingDot.coreDiameter = 5.4
            activeWingDot.haloAlpha = snapshot.isActive ? snapshot.haloAlpha : 0
            activeWingLeftTopLabel.stringValue = snapshot.wingLeftTop
            activeWingLeftBottomLabel.stringValue = snapshot.wingLeftBottom
            let showRightTop = !snapshot.wingRightTopStatus.isEmpty
            activeWingRightTopLabel.isHidden = !showRightTop
            activeWingRightTopLabel.stringValue = snapshot.wingRightTopStatus
            activeWingRightBottomLabel.font = NSFont.monospacedDigitSystemFont(
                ofSize: showRightTop ? 10.5 : 12.0,
                weight: .bold
            )
            activeWingRightBottomLabel.textColor = (snapshot.wingRightTopStatus == "完成")
                ? NSColor(white: 0.90, alpha: 1.0)
                : chColor
            activeWingRightBottomLabel.stringValue = snapshot.wingRightBottomText.isEmpty
                ? snapshot.wingRightTopTimer
                : snapshot.wingRightBottomText
        }

        if snapshot.hudState == .expanded {
            pinLabel.stringValue = snapshot.isPinned ? "已钉住" : "钉住"
            pinLabel.textColor = snapshot.isPinned
                ? NSColor(srgbRed: 0.75, green: 0.45, blue: 0.98, alpha: 1.0)
                : NSColor(white: 0.74, alpha: 1.0)
            pinButton.normalBackground = snapshot.isPinned
                ? NSColor(srgbRed: 0.75, green: 0.35, blue: 0.95, alpha: 0.18)
                : NSColor(white: 1.0, alpha: 0.06)

            let sig = expandedRenderSignature(for: snapshot)
            if sig != lastExpandedSignature {
                lastExpandedSignature = sig
                rebuildExpandedBody(
                    snapshot: snapshot,
                    colorProvider: colorProvider,
                    formatClock: formatClock,
                    formatDuration: formatDuration,
                    truncateFn: truncateFn
                )
            } else {
                let alpha = snapshot.isActive ? snapshot.haloAlpha : 0
                for d in liveHaloDots {
                    d.haloAlpha = alpha
                }
            }
        } else {
            lastExpandedSignature = ""
            liveHaloDots.removeAll()
        }

        needsLayout = true
        layoutSubtreeIfNeeded()
    }

    private func expandedRenderSignature(for s: NotchRenderSnapshot) -> String {
        let liveTasks = ChannelMonitorApp.buildExpandedLiveTasks(
            activeCalls: s.activeCalls,
            activeTurns: s.activeTurns,
            now: s.now,
            defaultEnvId: s.defaultT3EnvironmentId
        )
        let liveSig = liveTasks.prefix(4).map {
            "\($0.id)|\($0.title)|\($0.subtitle)|\($0.trailing)|\($0.t3ThreadId ?? "")|\($0.t3EnvironmentId ?? "")"
        }.joined(separator: ";")
        let histSig = s.recentHistory.prefix(5).map { "\($0.channel)|\($0.finishedAt ?? 0)|\($0.detail)|\($0.status ?? "")" }.joined(separator: ";")
        return [
            "\(Int(s.geometry.expandedFrame.width))x\(Int(s.geometry.expandedFrame.height))",
            liveSig,
            liveTasks.isEmpty ? "\(s.idleChannel)|\(s.idleSummary)|\(s.idleThreadId ?? "")|\(s.idleEnvironmentId ?? "")" : "",
            histSig,
            "\(s.isPinned)|\(s.isAccessibilityTrusted)"
        ].joined(separator: "||")
    }

    private func rebuildExpandedBody(
        snapshot: NotchRenderSnapshot,
        colorProvider: (String) -> NSColor,
        formatClock: (Double) -> String,
        formatDuration: (Int?) -> String,
        truncateFn: (String, Int) -> String
    ) {
        liveHaloDots.removeAll()
        contentStack.subviews.forEach { $0.removeFromSuperview() }
        let width = snapshot.geometry.expandedFrame.width
        // Unified left/right margin rail aligned flush with top flanks (`AI 通道` & `钉住` at x=18..318)
        let padX: CGFloat = 18
        let innerW = max(120, width - padX * 2)
        var y: CGFloat = 8

        func addSectionHeader(_ title: String, rightText: String? = nil) {
            let lbl = NSTextField(labelWithString: title)
            lbl.font = NSFont.systemFont(ofSize: 11, weight: .semibold)
            lbl.textColor = NSColor(white: 0.56, alpha: 1.0)
            lbl.frame = NSRect(x: padX, y: y, width: innerW - 84, height: 15)
            contentStack.addSubview(lbl)
            if let rt = rightText, !rt.isEmpty {
                let rLbl = NSTextField(labelWithString: rt)
                rLbl.font = NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .regular)
                rLbl.textColor = NSColor(white: 0.48, alpha: 1.0)
                rLbl.alignment = .right
                rLbl.frame = NSRect(x: padX + innerW - 84, y: y, width: 84, height: 15)
                contentStack.addSubview(rLbl)
            }
            y += 18
        }

        func addDivider() {
            let line = NSView(frame: NSRect(x: padX, y: y, width: innerW, height: 1))
            line.wantsLayer = true
            line.layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.08).cgColor
            contentStack.addSubview(line)
            y += 9
        }

        // MARK: Section 1 — G-Slot Parallel Tasks & Live Channels (First-Screen Core)
        let liveTasks = ChannelMonitorApp.buildExpandedLiveTasks(
            activeCalls: snapshot.activeCalls,
            activeTurns: snapshot.activeTurns,
            now: snapshot.now,
            defaultEnvId: snapshot.defaultT3EnvironmentId
        )
        let activeCount = liveTasks.count
        addSectionHeader(
            activeCount > 0 ? "实时 Agent 并发任务（\(activeCount)）" : "实时通道状态",
            rightText: activeCount > 0 ? "进行中" : "空闲"
        )

        if liveTasks.isEmpty {
            let tid = (snapshot.idleThreadId ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let eid = ((snapshot.idleEnvironmentId ?? "").isEmpty ? (snapshot.defaultT3EnvironmentId ?? "") : (snapshot.idleEnvironmentId ?? ""))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let canJump = !tid.isEmpty && !eid.isEmpty
            let baseBg = NSColor(white: 1.0, alpha: 0.05)

            let row = NonActivatingActionView(frame: NSRect(x: padX, y: y, width: innerW, height: 28))
            row.isEnabled = true
            row.cornerRadius = 8
            row.normalBackground = baseBg
            row.hoverBackground = canJump ? NSColor(white: 1.0, alpha: 0.11) : baseBg
            row.hoverCursor = canJump ? .pointingHand : nil
            row.toolTip = canJump ? "点击跳回对应的 T3 会话" : nil
            if canJump {
                row.onClick = { [weak self] in
                    self?.onOpenThread?(tid, eid)
                }
            }

            let dot = DotView(frame: NSRect(x: 10, y: 9, width: 10, height: 10))
            dot.dotColor = (snapshot.idleChannel == "idle") ? NSColor(white: 0.45, alpha: 1.0) : colorProvider(snapshot.idleChannel)
            dot.coreDiameter = 6.0
            row.addSubview(dot)

            let text = NSTextField(labelWithString: snapshot.idleSummary)
            text.font = NSFont.systemFont(ofSize: 11.5, weight: .regular)
            text.textColor = NSColor(white: 0.80, alpha: 1.0)
            text.lineBreakMode = .byTruncatingTail
            text.frame = NSRect(x: 26, y: 6, width: innerW - 36, height: 16)
            row.addSubview(text)

            contentStack.addSubview(row)
            y += 33 + 5
        } else {
            for task in liveTasks.prefix(4) {
                y = addLiveTaskRow(
                    in: contentStack,
                    x: padX, y: y, width: innerW,
                    color: colorProvider(task.channel),
                    haloAlpha: task.isQueued ? 0 : snapshot.haloAlpha,
                    title: truncateFn(task.title, 36),
                    subtitle: truncateFn(task.subtitle, 42),
                    trailing: task.trailing,
                    threadId: task.t3ThreadId,
                    environmentId: task.t3EnvironmentId
                )
            }
            y += 5
        }

        // Compact Recent Channel Stream (5 rows)
        addSectionHeader("最近通道流")
        let stream = Array(snapshot.recentHistory.prefix(5))
        if stream.isEmpty {
            let empty = NSTextField(labelWithString: "暂无调用记录")
            empty.font = NSFont.systemFont(ofSize: 11.0, weight: .regular)
            empty.textColor = NSColor(white: 0.45, alpha: 1.0)
            empty.frame = NSRect(x: padX, y: y, width: innerW, height: 18)
            contentStack.addSubview(empty)
            y += 20
        } else {
            for entry in stream {
                let row = FlippedView(frame: NSRect(x: padX, y: y, width: innerW, height: 20))
                let dot = DotView(frame: NSRect(x: 2, y: 5.5, width: 9, height: 9))
                dot.dotColor = colorProvider(entry.channel)
                dot.coreDiameter = 5.0
                row.addSubview(dot)

                let clock = entry.finishedAt.map(formatClock) ?? "--:--:--"
                let dur = formatDuration(entry.durationMs)
                let errMark = (entry.status == "error") ? " ✗" : ""
                let left = NSTextField(labelWithString: "\(clock)  \(entry.label) · \(truncateFn(entry.detail, 36))")
                left.font = NSFont.monospacedDigitSystemFont(ofSize: 11.0, weight: .regular)
                left.textColor = NSColor(white: 0.84, alpha: 1.0)
                left.lineBreakMode = .byTruncatingTail
                left.frame = NSRect(x: 15, y: 2, width: innerW - 60, height: 16)
                row.addSubview(left)

                let right = NSTextField(labelWithString: "\(dur)\(errMark)")
                right.font = NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .regular)
                right.textColor = (entry.status == "error") ? NSColor.systemRed : NSColor(white: 0.48, alpha: 1.0)
                right.alignment = .right
                right.frame = NSRect(x: innerW - 45, y: 2.5, width: 45, height: 15)
                row.addSubview(right)

                contentStack.addSubview(row)
                y += 20
            }
        }
        y += 8


        if !snapshot.isAccessibilityTrusted {
            let axCard = NonActivatingActionView(frame: NSRect(x: padX, y: y, width: innerW, height: 24))
            axCard.cornerRadius = 7
            axCard.isEnabled = true
            axCard.hoverCursor = .pointingHand
            axCard.normalBackground = NSColor(srgbRed: 1.0, green: 0.68, blue: 0.22, alpha: 0.14)
            axCard.hoverBackground = NSColor(srgbRed: 1.0, green: 0.68, blue: 0.22, alpha: 0.24)
            axCard.onClick = { [weak self] in self?.onRequestAccessibility?() }

            let dot = DotView(frame: NSRect(x: 8, y: 7, width: 10, height: 10))
            dot.dotColor = NSColor(srgbRed: 1.0, green: 0.68, blue: 0.22, alpha: 1.0)
            dot.coreDiameter = 5.5
            axCard.addSubview(dot)

            let lbl = NSTextField(labelWithString: "未开启「辅助功能」：点此授权通用菜单避让（已勾过请取消重勾）")
            lbl.font = NSFont.systemFont(ofSize: 10.5, weight: .medium)
            lbl.textColor = NSColor(srgbRed: 1.0, green: 0.84, blue: 0.56, alpha: 1.0)
            lbl.lineBreakMode = .byTruncatingTail
            lbl.frame = NSRect(x: 22, y: 4.5, width: innerW - 30, height: 15)
            axCard.addSubview(lbl)

            contentStack.addSubview(axCard)
            y += 30
        }

        addDivider()

        // MARK: Footer Compact Action Strip + 4-Channel Legend
        let footer = FlippedView(frame: NSRect(x: padX, y: y, width: innerW, height: 22))
        var lx: CGFloat = 0
        for (ch, name) in [("gemini_app", "后台"), ("2api", "2api"), ("t3_delegate", "派发"), ("t3_main", "T3")] {
            let d = DotView(frame: NSRect(x: lx, y: 7, width: 8, height: 8))
            d.dotColor = colorProvider(ch)
            d.coreDiameter = 5.0
            footer.addSubview(d)

            let t = NSTextField(labelWithString: name)
            t.font = NSFont.systemFont(ofSize: 10, weight: .regular)
            t.textColor = NSColor(white: 0.52, alpha: 1.0)
            t.sizeToFit()
            t.frame = NSRect(x: lx + 9, y: 4, width: t.frame.width, height: 14)
            footer.addSubview(t)
            lx += 9 + t.frame.width + 5
        }

        let actions: [(String, CGFloat, () -> Void)] = [
            ("清空", 36, { [weak self] in self?.onClearHistory?() }),
            ("状态", 36, { [weak self] in self?.onRevealStateFile?() }),
            ("退出", 36, { [weak self] in self?.onQuit?() })
        ]
        var rx = innerW
        for (title, btnW, handler) in actions.reversed() {
            rx -= btnW
            let b = NonActivatingActionView(frame: NSRect(x: rx, y: 1, width: btnW, height: 20))
            b.cornerRadius = 6
            b.normalBackground = NSColor(white: 1.0, alpha: 0.06)
            b.hoverBackground = NSColor(white: 1.0, alpha: 0.14)
            b.onClick = handler
            let l = NSTextField(labelWithString: title)
            l.font = NSFont.systemFont(ofSize: 10.5, weight: .medium)
            l.textColor = (title == "退出") ? NSColor(srgbRed: 1.0, green: 0.45, blue: 0.42, alpha: 0.95) : NSColor(white: 0.78, alpha: 1.0)
            l.alignment = .center
            l.frame = NSRect(x: 0, y: 2.5, width: btnW, height: 15)
            b.addSubview(l)
            footer.addSubview(b)
            rx -= 5
        }

        contentStack.addSubview(footer)
    }

    private func addLiveTaskRow(
        in container: NSView,
        x: CGFloat, y: CGFloat, width: CGFloat,
        color: NSColor, haloAlpha: CGFloat,
        title: String, subtitle: String, trailing: String,
        threadId: String? = nil, environmentId: String? = nil
    ) -> CGFloat {
        let tid = (threadId ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let eid = (environmentId ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let canJump = !tid.isEmpty && !eid.isEmpty
        let baseBg = NSColor(white: 1.0, alpha: 0.06)

        let row = NonActivatingActionView(frame: NSRect(x: x, y: y, width: width, height: 41))
        row.isEnabled = true
        row.cornerRadius = 8
        row.normalBackground = baseBg
        row.hoverBackground = canJump ? NSColor(white: 1.0, alpha: 0.12) : baseBg
        row.hoverCursor = canJump ? .pointingHand : nil
        row.toolTip = canJump ? "点击跳回发起该任务的 T3 会话" : nil
        if canJump {
            row.onClick = { [weak self] in
                self?.onOpenThread?(tid, eid)
            }
        }

        let dot = DotView(frame: NSRect(x: 10, y: 7.5, width: 12, height: 12))
        dot.dotColor = color
        dot.coreDiameter = 6.0
        dot.haloAlpha = haloAlpha
        row.addSubview(dot)
        if !trailing.contains("排队") {
            liveHaloDots.append(dot)
        }

        let lbl = NSTextField(labelWithString: title)
        lbl.font = NSFont.systemFont(ofSize: 11.5, weight: .semibold)
        lbl.textColor = NSColor(white: 0.94, alpha: 1.0)
        lbl.lineBreakMode = .byTruncatingTail
        lbl.frame = NSRect(x: 26, y: 6, width: width - 78, height: 15)
        row.addSubview(lbl)

        let timeLbl = NSTextField(labelWithString: trailing)
        timeLbl.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        timeLbl.textColor = color.withAlphaComponent(0.95)
        timeLbl.alignment = .right
        timeLbl.frame = NSRect(x: width - 50, y: 6, width: 40, height: 15)
        row.addSubview(timeLbl)

        let subLbl = NSTextField(labelWithString: subtitle)
        subLbl.font = NSFont.systemFont(ofSize: 10.5, weight: .regular)
        subLbl.textColor = NSColor(white: 0.62, alpha: 1.0)
        subLbl.lineBreakMode = .byTruncatingTail
        subLbl.frame = NSRect(x: 26, y: 22, width: width - 36, height: 14)
        row.addSubview(subLbl)

        container.addSubview(row)
        return y + 46
    }

}

// MARK: - Main Application Delegate

final class ChannelMonitorApp: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var fallbackMenu: NSMenu!
    private var notchPanel: NotchPanel?
    private var notchView: NotchContentView?
    private var currentGeometry: NotchGeometry?
    private var isUsingNotchMode: Bool = false
    private var isReloadingUI: Bool = false
    private let notchSM = NotchStateMachine()
    private var globalClickMonitor: Any?
    private var globalKeyMonitor: Any?

    private var dirFD: Int32 = -1
    private var dirSource: DispatchSourceFileSystemObject?
    private var t3UserdataDirFD: Int32 = -1
    private var t3UserdataDirSource: DispatchSourceFileSystemObject?
    private let t3SyncQueue = DispatchQueue(label: "com.agent-workflow.notch-hud.t3-sync", qos: .utility)
    private var isSyncingT3: Bool = false
    private var needsAnotherT3Sync: Bool = false
    private var cachedT3Snapshot: T3SyncSnapshot = .empty
    private var refreshTimer: Timer?
    private var notchProbeTimer: Timer?
    private var animTimer: Timer?
    private var animStep: Int = 0
    private var hasAppliedInitialNotchFrame: Bool = false
    private var notchAnimTimer: Timer?
    private var notchAnimStartFrame: NSRect = .zero
    private var notchAnimTargetFrame: NSRect = .zero
    private var notchAnimStartTime: CFTimeInterval = 0
    private var notchAnimDuration: TimeInterval = 0.24
    private var notchAnimTopMaxY: CGFloat = 0
    private var notchAnimInvalidateShadow: Bool = false
    private var currentState: MonitorState?
    private var cachedT3EnvironmentId: String?
    private let notchProbeQueue = DispatchQueue(label: "com.agent-workflow.notch-hud.notch-probe", qos: .utility)
    private var isNotchOccupiedByOtherApp: Bool = false
    private var isProbingNotchOccupation: Bool = false
    private var needsAnotherNotchProbe: Bool = false
    private var lastAXTrusted: Bool = AXIsProcessTrusted()
    private var knownExtrasPids: [pid_t] = []
    private var lastExtrasScanAt: TimeInterval = 0
    private var lastRenderedKey: String = ""
    private var activeHoldUntil: TimeInterval = 0
    private var heldChannel: String?
    private var heldTitle: String?
    private var dwellWorkItem: DispatchWorkItem?

    private let homeDir: URL
    private let stateDir: URL
    private let stateFile: URL
    private let t3UserdataDir: URL
    private let localT3EnvIdFile: URL
    private let idleFadeSeconds: TimeInterval = 60
    private let minActiveDwellSeconds: TimeInterval = 0.45
    private let breathAlphas: [CGFloat] = [0.14, 0.22, 0.32, 0.42, 0.48, 0.42, 0.32, 0.22]

    private let priorityMap: [String: Int] = [
        "gemini_app": 40,
        "2api": 30,
        "t3_delegate": 20,
        "t3_main": 10
    ]

    override init() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        self.homeDir = home
        self.stateDir = home
            .appendingPathComponent(".local", isDirectory: true)
            .appendingPathComponent("state", isDirectory: true)
            .appendingPathComponent("ai-channel-monitor", isDirectory: true)
        self.stateFile = stateDir.appendingPathComponent("state.json")
        self.t3UserdataDir = home
            .appendingPathComponent(".t3", isDirectory: true)
            .appendingPathComponent("userdata", isDirectory: true)
        self.localT3EnvIdFile = t3UserdataDir.appendingPathComponent("environment-id")
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        try? FileManager.default.createDirectory(at: stateDir, withIntermediateDirectories: true)

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.autosaveName = "AIChannelHUDStatusItem"
        if let btn = statusItem.button {
            btn.imagePosition = .imageOnly
            btn.title = ""
        }
        fallbackMenu = NSMenu()
        fallbackMenu.delegate = self
        statusItem.menu = fallbackMenu

        setupNotchHUD()
        observeScreenAndSpaceChanges()
        installDismissMonitors()
        startWatchingDirectories()

        reconcileDisplayMode()
        probeNotchOccupationAsync()
        triggerT3SyncAsync()
        reloadStateAndUpdateUI()

        let timer = Timer(timeInterval: 2.0, repeats: true) { [weak self] _ in
            self?.reconcileDisplayMode()
            self?.probeNotchOccupationAsync()
            self?.triggerT3SyncAsync()
            self?.reloadStateAndUpdateUI()
        }
        RunLoop.main.add(timer, forMode: .common)
        refreshTimer = timer

        let pTimer = Timer(timeInterval: 0.9, repeats: true) { [weak self] _ in
            self?.probeNotchOccupationAsync()
        }
        RunLoop.main.add(pTimer, forMode: .common)
        notchProbeTimer = pTimer
    }

    func applicationWillTerminate(_ notification: Notification) {
        dwellWorkItem?.cancel()
        animTimer?.invalidate()
        notchAnimTimer?.invalidate()
        refreshTimer?.invalidate()
        notchProbeTimer?.invalidate()
        dirSource?.cancel()
        t3UserdataDirSource?.cancel()
        if let m = globalClickMonitor { NSEvent.removeMonitor(m) }
        if let k = globalKeyMonitor { NSEvent.removeMonitor(k) }
    }

    private func setupNotchHUD() {
        let panel = NotchPanel(contentRect: NSRect(x: 0, y: 0, width: 185, height: 38))
        let view = NotchContentView(frame: NSRect(x: 0, y: 0, width: 185, height: 38))
        panel.contentView = view

        view.onHoverEnter = { [weak self] in
            guard let self = self else { return }
            self.notchSM.hoverEntered { delay, work in
                DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
            }
        }
        view.onHoverExit = { [weak self] in
            guard let self = self else { return }
            self.notchSM.hoverExited { delay, work in
                DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
            }
        }
        view.onLeftClickCompact = { [weak self] in
            self?.notchSM.clickExpand()
        }
        view.onRightClick = { [weak self] event in
            self?.showNotchContextMenu(event: event)
        }
        view.onTogglePin = { [weak self] in
            guard let self = self else { return }
            self.notchSM.isPinned.toggle()
            self.reloadStateAndUpdateUI()
        }
        view.onOpenThread = { [weak self] threadId, envId in
            self?.openT3Thread(threadId: threadId, environmentId: envId)
        }
        view.onClearHistory = { [weak self] in
            self?.clearHistory()
        }
        view.onRevealStateFile = { [weak self] in
            self?.revealStateFile()
        }
        view.onRequestAccessibility = { [weak self] in
            self?.requestAccessibilityPermission()
        }
        view.onQuit = { [weak self] in
            self?.quitApp()
        }

        notchSM.onStateChange = { [weak self] prev, next in
            guard let self = self else { return }
            if !self.isReloadingUI {
                self.reloadStateAndUpdateUI(animateNotchFrame: (prev == .expanded || next == .expanded))
            }
        }

        self.notchPanel = panel
        self.notchView = view
    }

    private func observeScreenAndSpaceChanges() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleScreenChange),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
        let wsCenter = NSWorkspace.shared.notificationCenter
        wsCenter.addObserver(
            self,
            selector: #selector(handleScreenChange),
            name: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil
        )
        wsCenter.addObserver(
            self,
            selector: #selector(handleWorkspaceAppChange),
            name: NSWorkspace.didActivateApplicationNotification,
            object: nil
        )
        wsCenter.addObserver(
            self,
            selector: #selector(handleWorkspaceAppChange),
            name: NSWorkspace.didLaunchApplicationNotification,
            object: nil
        )
        wsCenter.addObserver(
            self,
            selector: #selector(handleWorkspaceAppChange),
            name: NSWorkspace.didTerminateApplicationNotification,
            object: nil
        )
    }

    @objc private func handleWorkspaceAppChange() {
        lastExtrasScanAt = 0
        probeNotchOccupationAsync()
    }

    private func installDismissMonitors() {
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self = self, self.isUsingNotchMode, self.notchSM.state == .expanded else { return }
            let loc = NSEvent.mouseLocation
            if let frame = self.notchPanel?.frame, !frame.contains(loc) {
                self.notchSM.collapseImmediately(force: true)
            }
        }
        globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self, self.isUsingNotchMode, self.notchSM.state == .expanded else { return }
            if event.keyCode == 53 { // Esc
                self.notchSM.collapseImmediately(force: true)
            }
        }
    }

    @objc private func handleScreenChange() {
        reconcileDisplayMode()
        reloadStateAndUpdateUI(animateNotchFrame: false)
    }

    private func resolveTargetNotchGeometry() -> NotchGeometry? {
        let menuVisible = NSMenu.menuBarVisible()
        for screen in NSScreen.screens {
            let geom = NotchGeometry.compute(for: screen, menuBarVisible: menuVisible)
            if geom.hasNotch {
                return geom
            }
        }
        return nil
    }

    private func reconcileDisplayMode() {
        let geom = resolveTargetNotchGeometry()
        if let geom = geom {
            currentGeometry = geom
            if !isUsingNotchMode {
                isUsingNotchMode = true
                statusItem?.isVisible = false
                if let panel = notchPanel, let view = notchView {
                    let bleed = NotchContentView.topBleed
                    view.topBleed = bleed
                    let initRect = NSRect(
                        x: geom.idleFrame.minX,
                        y: geom.idleFrame.minY,
                        width: geom.idleFrame.width,
                        height: geom.idleFrame.height + bleed
                    )
                    panel.setFrame(initRect, display: false)
                    view.layoutSubtreeIfNeeded()
                    panel.orderFrontRegardless()
                }
            }
        } else {
            currentGeometry = nil
            notchAnimTimer?.invalidate()
            notchAnimTimer = nil
            hasAppliedInitialNotchFrame = false
            if isUsingNotchMode || (notchPanel?.isVisible == true) {
                isUsingNotchMode = false
                notchSM.collapseImmediately(force: true)
                notchPanel?.orderOut(nil)
            }
            statusItem?.isVisible = true
        }
    }

    private func showNotchContextMenu(event: NSEvent) {
        guard let view = notchView else { return }
        let m = NSMenu()
        let clear = NSMenuItem(title: "清空历史记录", action: #selector(clearHistory), keyEquivalent: "")
        clear.target = self
        m.addItem(clear)

        let reveal = NSMenuItem(title: "打开状态文件", action: #selector(revealStateFile), keyEquivalent: "")
        reveal.target = self
        m.addItem(reveal)

        if !AXIsProcessTrusted() {
            let axItem = NSMenuItem(title: "开启菜单栏自动避让（授权辅助功能）", action: #selector(requestAccessibilityPermission), keyEquivalent: "")
            axItem.target = self
            m.addItem(axItem)
        }

        m.addItem(.separator())

        let quit = NSMenuItem(title: "退出 AI 通道监控", action: #selector(quitApp), keyEquivalent: "q")
        quit.target = self
        m.addItem(quit)

        NSMenu.popUpContextMenu(m, with: event, for: view)
    }

    // MARK: - Animation & Directory Watching

    private func setAnimationRunning(_ running: Bool) {
        if running {
            if animTimer == nil {
                let t = Timer(timeInterval: 0.18, repeats: true) { [weak self] _ in
                    guard let self = self else { return }
                    self.animStep = (self.animStep + 1) % self.breathAlphas.count
                    self.reloadStateAndUpdateUI()
                }
                RunLoop.main.add(t, forMode: .common)
                animTimer = t
            }
        } else {
            animTimer?.invalidate()
            animTimer = nil
            animStep = 0
        }
    }

    private func startNotchFrameAnimation(
        panel: NotchPanel,
        view: NotchContentView,
        to targetFrame: NSRect,
        duration: TimeInterval,
        invalidateShadowAtEnd: Bool
    ) {
        notchAnimTimer?.invalidate()
        notchAnimStartFrame = panel.frame
        notchAnimTargetFrame = targetFrame
        notchAnimStartTime = CACurrentMediaTime()
        notchAnimDuration = max(0.08, duration)
        notchAnimTopMaxY = targetFrame.maxY
        notchAnimInvalidateShadow = invalidateShadowAtEnd

        let t = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self, weak panel, weak view] timer in
            guard let self = self, let panel = panel, let view = view else {
                timer.invalidate()
                return
            }
            let elapsed = CACurrentMediaTime() - self.notchAnimStartTime
            let rawProgress = min(1.0, max(0.0, elapsed / self.notchAnimDuration))
            // Smooth Apple-style cubic/quintic ease-out keeping top edge strictly anchored
            let eased = 1.0 - pow(1.0 - rawProgress, 3.2)

            if rawProgress >= 1.0 {
                timer.invalidate()
                self.notchAnimTimer = nil
                panel.setFrame(self.notchAnimTargetFrame, display: true)
                view.needsLayout = true
                view.layoutSubtreeIfNeeded()
                if self.notchAnimInvalidateShadow {
                    panel.invalidateShadow()
                }
                return
            }

            let curW = self.notchAnimStartFrame.width + (self.notchAnimTargetFrame.width - self.notchAnimStartFrame.width) * eased
            let curH = self.notchAnimStartFrame.height + (self.notchAnimTargetFrame.height - self.notchAnimStartFrame.height) * eased
            let curX = self.notchAnimStartFrame.midX + (self.notchAnimTargetFrame.midX - self.notchAnimStartFrame.midX) * eased - curW / 2.0
            let curY = self.notchAnimTopMaxY - curH
            let curRect = NSRect(x: curX, y: curY, width: curW, height: curH)

            panel.setFrame(curRect, display: true)
            view.needsLayout = true
            view.layoutSubtreeIfNeeded()
        }
        RunLoop.main.add(t, forMode: .common)
        notchAnimTimer = t
    }

    private func startWatchingDirectories() {
        startWatchingDirectory(at: stateDir, fd: &dirFD, source: &dirSource)
        if FileManager.default.fileExists(atPath: t3UserdataDir.path) {
            startWatchingDirectory(at: t3UserdataDir, fd: &t3UserdataDirFD, source: &t3UserdataDirSource) { [weak self] in
                self?.triggerT3SyncAsync()
            }
        }
    }

    private func startWatchingDirectory(
        at url: URL,
        fd: inout Int32,
        source: inout DispatchSourceFileSystemObject?,
        onEvent: (() -> Void)? = nil
    ) {
        let openedFD = open(url.path, O_EVTONLY)
        guard openedFD >= 0 else { return }
        fd = openedFD

        let watchSource = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: openedFD,
            eventMask: [.write, .rename, .delete, .extend],
            queue: DispatchQueue.main
        )
        watchSource.setEventHandler { [weak self] in
            if let onEvent = onEvent {
                onEvent()
            } else {
                self?.reloadStateAndUpdateUI()
            }
        }
        watchSource.setCancelHandler {
            close(openedFD)
        }
        watchSource.resume()
        source = watchSource
    }

    // MARK: - Channel Colors & Badges (Strictly 4 Real Channels)

    private func color(for channel: String) -> NSColor {
        switch channel {
        case "2api":
            return NSColor(srgbRed: 0.04, green: 0.52, blue: 1.0, alpha: 1.0) // Blue
        case "gemini_app":
            return NSColor(srgbRed: 0.75, green: 0.35, blue: 0.95, alpha: 1.0) // Purple
        case "t3_delegate":
            return NSColor(srgbRed: 1.0, green: 0.62, blue: 0.04, alpha: 1.0) // Orange
        case "t3_main":
            return NSColor(srgbRed: 0.19, green: 0.82, blue: 0.35, alpha: 1.0) // Green
        default:
            return NSColor.labelColor
        }
    }

    private func drawIndicator(in rect: NSRect, channel: String, active: Bool, step: Int) {
        let c = self.color(for: channel)
        let size = rect.width
        let ox = rect.origin.x
        let oy = rect.origin.y
        if active {
            let haloAlpha = breathAlphas[step % breathAlphas.count]
            c.withAlphaComponent(haloAlpha).setFill()
            NSBezierPath(ovalIn: NSRect(x: ox, y: oy, width: size, height: size)).fill()

            let inner: CGFloat = 6.5
            let offset = (size - inner) / 2.0
            c.setFill()
            NSBezierPath(ovalIn: NSRect(x: ox + offset, y: oy + offset, width: inner, height: inner)).fill()
        } else {
            let dot: CGFloat = 7.5
            let offset = (size - dot) / 2.0
            c.setFill()
            NSBezierPath(ovalIn: NSRect(x: ox + offset, y: oy + offset, width: dot, height: dot)).fill()
        }
    }

    private func dotImage(channel: String, active: Bool, step: Int = 0, size: CGFloat = 12) -> NSImage {
        let img = NSImage(size: NSSize(width: size, height: size), flipped: false) { _ in
            self.drawIndicator(in: NSRect(x: 0, y: 0, width: size, height: size), channel: channel, active: active, step: step)
            return true
        }
        img.isTemplate = false
        return img
    }

    private func badgeImage(channel: String, text: String, active: Bool, step: Int, appearance: NSAppearance) -> NSImage {
        let height: CGFloat = 22
        let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        let textColor: NSColor = .labelColor
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: textColor,
            .paragraphStyle: paragraph
        ]
        let attrStr = NSAttributedString(string: text, attributes: attrs)
        let measured = attrStr.size()
        let textX: CGFloat = 19
        let totalWidth = ceil(textX + min(measured.width, 108) + 2)

        let img = NSImage(size: NSSize(width: totalWidth, height: height), flipped: false) { _ in
            appearance.performAsCurrentDrawingAppearance {
                self.drawIndicator(in: NSRect(x: 2, y: (height - 12) / 2.0, width: 12, height: 12), channel: channel, active: active, step: step)

                let textY = floor((height - measured.height) / 2.0) + 0.5
                let textRect = NSRect(x: textX, y: textY, width: totalWidth - textX - 2, height: measured.height + 1)
                attrStr.draw(with: textRect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
            }
            return true
        }
        img.isTemplate = false
        return img
    }

    static func t3ToolAction(_ toolName: String?) -> String {
        switch (toolName ?? "").lowercased() {
        case "run_command", "mcp_agy-fast_fast_run_checks":
            return "终端"
        case "read_file", "view_file", "mcp_agy-fast_fast_quick_outline", "mcp_agy-fast_fast_read_slices":
            return "读文件"
        case "edit_file", "write_file", "replace_file_content", "multi_replace_file_content", "mcp_agy-fast_fast_apply_edits":
            return "改文件"
        case "invoke_subagent":
            return "子代理"
        case "search_web", "mcp_agy-fast_fast_batch_search":
            return "检索"
        default:
            return "工具"
        }
    }

    private func t3ToolBadge(_ toolName: String?) -> String {
        return "T3 · \(Self.t3ToolAction(toolName))"
    }

    private func validActiveCalls(from state: MonitorState?, now: TimeInterval) -> [ActiveCall] {
        guard let map = state?.activeCalls else { return [] }
        return map.values.filter { call in
            guard priorityMap[call.channel] != nil else { return false }
            let ttl: TimeInterval = (call.channel == "gemini_app") ? 1800 : 300
            return (now - call.startedAt) < ttl
        }.sorted { lhs, rhs in
            let lp = priorityMap[lhs.channel] ?? 0
            let rp = priorityMap[rhs.channel] ?? 0
            if lp != rp { return lp > rp }
            return lhs.startedAt > rhs.startedAt
        }
    }

    private func validActiveTurns(from state: MonitorState?, now: TimeInterval) -> [ActiveTurn] {
        guard let map = state?.activeTurns else { return [] }
        return map.values.filter { turn in
            guard priorityMap[turn.channel] != nil else { return false }
            let ttl: TimeInterval = (turn.channel == "gemini_app") ? 1800 : 300
            return (now - turn.updatedAt) < ttl
        }.sorted { lhs, rhs in
            let lp = priorityMap[lhs.channel] ?? 0
            let rp = priorityMap[rhs.channel] ?? 0
            if lp != rp { return lp > rp }
            return lhs.updatedAt > rhs.updatedAt
        }
    }

    private func scheduleDwellExpiry(at deadline: TimeInterval, now: TimeInterval) {
        dwellWorkItem?.cancel()
        let delay = max(0.05, deadline - now)
        let work = DispatchWorkItem { [weak self] in
            self?.reloadStateAndUpdateUI()
        }
        dwellWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func truncate(_ s: String, maxLen: Int) -> String {
        if s.count <= maxLen { return s }
        return String(s.prefix(maxLen - 1)) + "…"
    }

    private func resolvedT3EnvironmentId() -> String? {
        if let cached = cachedT3EnvironmentId, !cached.isEmpty {
            return cached
        }
        if let raw = try? String(contentsOf: localT3EnvIdFile, encoding: .utf8) {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                cachedT3EnvironmentId = trimmed
                return trimmed
            }
        }
        return nil
    }

    static func buildT3ThreadURL(threadId: String?, environmentId: String?) -> URL? {
        let tid = (threadId ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let eid = (environmentId ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !tid.isEmpty, !eid.isEmpty else { return nil }
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/")
        guard let encEnv = eid.addingPercentEncoding(withAllowedCharacters: allowed),
              let encThread = tid.addingPercentEncoding(withAllowedCharacters: allowed) else {
            return nil
        }
        return URL(string: "t3code://threads/\(encEnv)/\(encThread)")
    }

    private func openT3Thread(threadId: String?, environmentId: String?) {
        let fallbackEnv = (environmentId ?? "").isEmpty ? resolvedT3EnvironmentId() : environmentId
        guard let url = Self.buildT3ThreadURL(threadId: threadId, environmentId: fallbackEnv) else { return }
        if !notchSM.isPinned && notchSM.state == .expanded {
            notchSM.collapseImmediately(force: false)
        }
        NSWorkspace.shared.open(url)
        if let t3App = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == "com.t3tools.t3code" }) {
            t3App.activate(options: [.activateIgnoringOtherApps])
        }
    }

    static func isNotchOccupiedByOtherApp(
        geometry: NotchGeometry,
        selfPID: pid_t,
        frontMenuItemRects: [CGRect],
        extrasItemRects: [CGRect],
        overlayWindows: [TopOverlayWindow],
        primaryScreenMaxY: CGFloat
    ) -> Bool {
        guard geometry.hasNotch, geometry.activeFrame.width > 0 else { return false }

        let cgActiveMinY = primaryScreenMaxY - geometry.activeFrame.maxY
        let cgActiveMaxY = primaryScreenMaxY - geometry.activeFrame.minY
        let guardMinX = geometry.activeFrame.minX - 6.0
        let guardMaxX = geometry.activeFrame.maxX + 6.0
        let guardBandCG = CGRect(
            x: guardMinX,
            y: cgActiveMinY - 6.0,
            width: guardMaxX - guardMinX,
            height: geometry.activeFrame.height + 14.0
        )

        // 1. Frontmost app menu bar items extending into active left/right wings (e.g. Chrome Window/Help)
        for rect in frontMenuItemRects {
            guard rect.width > 0.5, rect.height > 0.5 else { continue }
            guard rect.maxY >= cgActiveMinY - 8.0, rect.minY <= cgActiveMaxY + 12.0 else { continue }
            guard rect.minX >= geometry.screenFrame.minX - 4.0,
                  rect.maxX <= geometry.screenFrame.maxX + 4.0 else { continue }
            if rect.minX < guardMaxX && rect.maxX > guardMinX {
                return true
            }
        }

        // 2. Right-side status bar extras (e.g. expanded Thaw icons) entering active right wing
        for rect in extrasItemRects {
            guard rect.width > 0.5, rect.height > 0.5 else { continue }
            guard rect.maxY >= cgActiveMinY - 8.0, rect.minY <= cgActiveMaxY + 12.0 else { continue }
            guard rect.minX >= geometry.screenFrame.minX - 4.0,
                  rect.maxX <= geometry.screenFrame.maxX + 4.0 else { continue }
            if rect.minX < guardMaxX && rect.maxX > geometry.physicalNotchRect.minX - 6.0 {
                return true
            }
        }

        // 3. Another app's notch widget / floating overlay / menu popup intersecting active band
        let backdropThresholdW = geometry.screenFrame.width * 0.72
        for win in overlayWindows {
            if win.ownerPID == selfPID { continue }
            if win.layer < 3 { continue }
            if win.boundsCG.width < 12.0 || win.boundsCG.height < 10.0 { continue }
            if win.boundsCG.width >= backdropThresholdW { continue }
            if win.boundsCG.intersects(guardBandCG) {
                return true
            }
        }

        return false
    }

    private func readAXRects(element: AXUIElement) -> [CGRect] {
        var kidsRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &kidsRef) == .success,
              let kids = kidsRef as? [AXUIElement] else {
            return []
        }
        var rects: [CGRect] = []
        rects.reserveCapacity(kids.count)
        for child in kids {
            var posRef: CFTypeRef?
            var sizeRef: CFTypeRef?
            AXUIElementCopyAttributeValue(child, kAXPositionAttribute as CFString, &posRef)
            AXUIElementCopyAttributeValue(child, kAXSizeAttribute as CFString, &sizeRef)
            var pos = CGPoint.zero
            var size = CGSize.zero
            if let p = posRef { AXValueGetValue(p as! AXValue, .cgPoint, &pos) }
            if let s = sizeRef { AXValueGetValue(s as! AXValue, .cgSize, &size) }
            if size.width > 0.5 && size.height > 0.5 {
                rects.append(CGRect(origin: pos, size: size))
            }
        }
        return rects
    }

    private func probeNotchOccupationAsync() {
        guard isUsingNotchMode, let geom = currentGeometry, geom.hasNotch else {
            if isNotchOccupiedByOtherApp {
                isNotchOccupiedByOtherApp = false
            }
            return
        }
        if isProbingNotchOccupation {
            needsAnotherNotchProbe = true
            return
        }
        isProbingNotchOccupation = true

        let selfPID = ProcessInfo.processInfo.processIdentifier
        let primaryMaxY = NSScreen.screens.first?.frame.maxY ?? geom.screenFrame.maxY
        let frontApp = NSWorkspace.shared.frontmostApplication
        let frontPID = frontApp?.processIdentifier
        let now = Date().timeIntervalSince1970
        let shouldRescanExtras = (now - lastExtrasScanAt) > 15.0 || knownExtrasPids.isEmpty
        if shouldRescanExtras {
            lastExtrasScanAt = now
        }
        let cachedExtrasPids = knownExtrasPids
        let runningAppsSnapshot: [(pid_t, String)] = shouldRescanExtras
            ? NSWorkspace.shared.runningApplications
                .filter { $0.activationPolicy != .prohibited && $0.processIdentifier != selfPID }
                .map { ($0.processIdentifier, $0.bundleIdentifier ?? "") }
            : []

        notchProbeQueue.async { [weak self] in
            guard let self = self else { return }

            // Collect on-screen top overlay windows (works without Accessibility permission)
            var overlayWindows: [TopOverlayWindow] = []
            let cgActiveMinY = primaryMaxY - geom.activeFrame.maxY
            let cgActiveMaxY = primaryMaxY - geom.activeFrame.minY
            if let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] {
                for w in list {
                    guard let b = w[kCGWindowBounds as String] as? [String: Any],
                          let x = b["X"] as? Double, let y = b["Y"] as? Double,
                          let width = b["Width"] as? Double, let height = b["Height"] as? Double,
                          let layer = w[kCGWindowLayer as String] as? Int,
                          let pid = w[kCGWindowOwnerPID as String] as? pid_t else { continue }
                    if (y + height) >= cgActiveMinY - 10.0 && y <= cgActiveMaxY + 18.0 && height >= 10.0 {
                        overlayWindows.append(TopOverlayWindow(
                            boundsCG: CGRect(x: x, y: y, width: width, height: height),
                            layer: layer,
                            ownerPID: pid
                        ))
                    }
                }
            }

            var frontMenuRects: [CGRect] = []
            var extrasRects: [CGRect] = []
            var updatedExtrasPids: [pid_t]? = nil
            let axTrusted = AXIsProcessTrusted()

            if axTrusted {
                if let fpid = frontPID, fpid != selfPID {
                    let axFront = AXUIElementCreateApplication(fpid)
                    AXUIElementSetMessagingTimeout(axFront, 0.08)
                    var mbRef: CFTypeRef?
                    if AXUIElementCopyAttributeValue(axFront, kAXMenuBarAttribute as CFString, &mbRef) == .success,
                       let mb = mbRef {
                        frontMenuRects = self.readAXRects(element: mb as! AXUIElement)
                    }
                }

                let pidsToCheck: [pid_t]
                if shouldRescanExtras {
                    pidsToCheck = runningAppsSnapshot.map { $0.0 }
                } else {
                    pidsToCheck = cachedExtrasPids
                }

                var foundExtrasPids: [pid_t] = []
                for pid in pidsToCheck where pid != selfPID {
                    let axApp = AXUIElementCreateApplication(pid)
                    AXUIElementSetMessagingTimeout(axApp, 0.06)
                    var exRef: CFTypeRef?
                    if AXUIElementCopyAttributeValue(axApp, kAXExtrasMenuBarAttribute as CFString, &exRef) == .success,
                       let ex = exRef {
                        let rects = self.readAXRects(element: ex as! AXUIElement)
                        if !rects.isEmpty {
                            extrasRects.append(contentsOf: rects)
                            foundExtrasPids.append(pid)
                        }
                    }
                }
                if shouldRescanExtras {
                    updatedExtrasPids = foundExtrasPids
                }
            }

            let occupied = Self.isNotchOccupiedByOtherApp(
                geometry: geom,
                selfPID: selfPID,
                frontMenuItemRects: frontMenuRects,
                extrasItemRects: extrasRects,
                overlayWindows: overlayWindows,
                primaryScreenMaxY: primaryMaxY
            )

            DispatchQueue.main.async {
                self.isProbingNotchOccupation = false
                if let newPids = updatedExtrasPids {
                    self.knownExtrasPids = newPids
                }
                let axChanged = (self.lastAXTrusted != axTrusted)
                self.lastAXTrusted = axTrusted
                let occChanged = (self.isNotchOccupiedByOtherApp != occupied)
                self.isNotchOccupiedByOtherApp = occupied
                if axChanged || occChanged {
                    self.reloadStateAndUpdateUI()
                }
                if self.needsAnotherNotchProbe {
                    self.needsAnotherNotchProbe = false
                    self.probeNotchOccupationAsync()
                }
            }
        }
    }

    private func promptAccessibilityIfNeededOnce() {
        guard !AXIsProcessTrusted() else { return }
        let stamp: String
        if let exe = Bundle.main.executableURL,
           let attrs = try? FileManager.default.attributesOfItem(atPath: exe.path),
           let mtime = attrs[.modificationDate] as? Date {
            stamp = String(Int(mtime.timeIntervalSince1970))
        } else {
            stamp = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        }
        let key = "AXPromptedExeMtime"
        if UserDefaults.standard.string(forKey: key) == stamp {
            return
        }
        UserDefaults.standard.set(stamp, forKey: key)
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
    }

    @objc private func requestAccessibilityPermission() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        if !AXIsProcessTrustedWithOptions(opts) {
            if !notchSM.isPinned && notchSM.state == .expanded {
                notchSM.collapseImmediately(force: false)
            }
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                NSWorkspace.shared.open(url)
            }
        }
    }

    private func mergedActiveCalls(from state: MonitorState?, now: TimeInterval) -> [ActiveCall] {
        return validActiveCalls(from: state, now: now)
    }

    static func formatWingTimer(_ elapsedSeconds: Int) -> String {
        let s = max(0, elapsedSeconds)
        if s >= 60 {
            return String(format: "%02d:%02d", s / 60, s % 60)
        }
        return "\(s)s"
    }

    static func formatRelativeStatic(_ ts: Double, now: Double) -> String {
        let diff = max(0, Int(now - ts))
        if diff < 5 { return "刚刚" }
        if diff < 60 { return "\(diff)秒前" }
        if diff < 3600 { return "\(diff / 60)分钟前" }
        return "\(diff / 3600)小时前"
    }

    static func channelShortLabel(_ channel: String) -> String {
        switch channel {
        case "gemini_app": return "后台"
        case "2api": return "2api"
        case "t3_delegate": return "派发"
        case "t3_main": return "T3"
        default: return channel
        }
    }

    static func compactProjectTitle(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        s = s.replacingOccurrences(of: #"^\[[^\]]+\]\s*"#, with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: #"^(任务书|任务|追问修正|追问)\s*[:：]\s*"#, with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: #"^\d{4}-\d{2}-\d{2}[_-]+"#, with: "", options: .regularExpression)
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func formatLiveTitle(
        fullName: String,
        channel: String,
        projectName: String,
        threadTitle: String
    ) -> String {
        let proj = projectName.trimmingCharacters(in: .whitespacesAndNewlines)
        let thread = threadTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if !proj.isEmpty && !thread.isEmpty && proj != thread {
            return "\(channelShortLabel(channel)) · \(proj)-\(thread)"
        }
        if !thread.isEmpty {
            return "\(fullName) · \(thread)"
        }
        if !proj.isEmpty {
            return "\(fullName) · \(proj)"
        }
        return fullName
    }

    static func buildExpandedLiveTasks(
        activeCalls: [ActiveCall],
        activeTurns: [ActiveTurn],
        now: TimeInterval,
        defaultEnvId: String? = nil
    ) -> [ExpandedLiveTask] {
        func nonEmpty(_ raw: String?) -> String? {
            guard let s = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
            return s
        }

        var turnsByConv: [String: ActiveTurn] = [:]
        for turn in activeTurns {
            if let cid = turn.conversationId, !cid.isEmpty, turnsByConv[cid] == nil {
                turnsByConv[cid] = turn
            }
        }

        var result: [ExpandedLiveTask] = []
        var seenConvIds: Set<String> = []

        for call in activeCalls {
            let matchingTurn = call.conversationId.flatMap { !$0.isEmpty ? turnsByConv[$0] : nil }
            if let cid = call.conversationId, !cid.isEmpty {
                seenConvIds.insert(cid)
            }
            let elapsed = max(0, Int(now - call.startedAt))
            let isQueued = call.fullName.contains("排队")
            let trailing = isQueued ? "排队" : formatWingTimer(elapsed)
            let effThreadId = nonEmpty(call.t3ThreadId) ?? nonEmpty(matchingTurn?.t3ThreadId)
            let effEnvId = nonEmpty(call.t3EnvironmentId) ?? nonEmpty(matchingTurn?.t3EnvironmentId) ?? nonEmpty(defaultEnvId)

            if call.channel == "gemini_app", let range = call.detail.range(of: " · ") {
                let rawProj = compactProjectTitle(String(call.detail[..<range.lowerBound]))
                let body = String(call.detail[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
                let title = rawProj.isEmpty ? call.fullName : "\(call.fullName) · \(rawProj)"
                let subtitle = body.isEmpty ? "后台运行中" : body
                result.append(ExpandedLiveTask(
                    id: "call:\(call.id)",
                    channel: call.channel,
                    title: title,
                    subtitle: subtitle,
                    trailing: trailing,
                    isQueued: isQueued,
                    t3ThreadId: effThreadId,
                    t3EnvironmentId: effEnvId
                ))
                continue
            }

            let proj = compactProjectTitle(call.projectName ?? matchingTurn?.projectName ?? "")
            let thread = (call.threadTitle ?? matchingTurn?.threadTitle ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let topic = (call.userTopic ?? matchingTurn?.userTopic ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let detail = call.detail.trimmingCharacters(in: .whitespacesAndNewlines)
            let title = formatLiveTitle(fullName: call.fullName, channel: call.channel, projectName: proj, threadTitle: thread)
            let subtitle: String
            if !topic.isEmpty && !detail.isEmpty && topic != detail {
                subtitle = "\(detail) · \(topic)"
            } else if !detail.isEmpty {
                subtitle = detail
            } else if !topic.isEmpty {
                subtitle = topic
            } else {
                subtitle = "执行中"
            }

            result.append(ExpandedLiveTask(
                id: "call:\(call.id)",
                channel: call.channel,
                title: title,
                subtitle: subtitle,
                trailing: trailing,
                isQueued: isQueued,
                t3ThreadId: effThreadId,
                t3EnvironmentId: effEnvId
            ))
        }

        for turn in activeTurns {
            if let cid = turn.conversationId, !cid.isEmpty, seenConvIds.contains(cid) {
                continue
            }
            if let cid = turn.conversationId, !cid.isEmpty {
                seenConvIds.insert(cid)
            }
            let elapsed = max(0, Int(now - turn.startedAt))
            let trailing = formatWingTimer(elapsed)
            let proj = compactProjectTitle(turn.projectName ?? "")
            let thread = (turn.threadTitle ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let topic = (turn.userTopic ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let last = (turn.lastStep ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let rawDetail = (turn.detail ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

            let title = formatLiveTitle(fullName: turn.fullName, channel: turn.channel, projectName: proj, threadTitle: thread)
            let subtitle: String
            if !topic.isEmpty && !last.isEmpty && topic != last {
                subtitle = "\(topic) · 刚完成 \(last)"
            } else if !topic.isEmpty {
                subtitle = topic
            } else if !last.isEmpty {
                subtitle = "刚完成 \(last) · 思考中"
            } else if !rawDetail.isEmpty && rawDetail != "思考中" {
                subtitle = rawDetail
            } else {
                subtitle = "推理中"
            }

            result.append(ExpandedLiveTask(
                id: "turn:\(turn.conversationId ?? turn.channel)",
                channel: turn.channel,
                title: title,
                subtitle: subtitle,
                trailing: trailing,
                isQueued: false,
                t3ThreadId: nonEmpty(turn.t3ThreadId),
                t3EnvironmentId: nonEmpty(turn.t3EnvironmentId) ?? nonEmpty(defaultEnvId)
            ))
        }

        return result
    }

    static func conciseLeftWingTop(channel: String, label: String) -> String {
        if channel == "t3_main" {
            let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix("GPT · ") {
                let suffix = String(trimmed.dropFirst("GPT · ".count)).trimmingCharacters(in: .whitespacesAndNewlines)
                let cleaned = suffix.replacingOccurrences(of: #"^(?i)codex[-_\s]*"#, with: "", options: .regularExpression)
                if !cleaned.isEmpty {
                    let combined = "GPT·\(cleaned)"
                    return combined.count > 10 ? String(combined.prefix(10)) : combined
                }
                return "GPT"
            }
            if trimmed == "AGY" || trimmed.hasPrefix("AGY ") || trimmed.hasPrefix("AGY·") {
                return "AGY"
            }
            if trimmed == "GPT" || trimmed == "Claude" {
                return trimmed
            }
            let low = trimmed.lowercased()
            if low.hasPrefix("codex") { return "GPT" }
            if low.hasPrefix("antigravity") || low == "agy" { return "AGY" }
            if low.hasPrefix("claude") { return "Claude" }
        }
        return channelShortLabel(channel)
    }

    static func splitLeftWingLines(
        channel: String,
        label: String,
        detail: String,
        toolName: String? = nil,
        isTurn: Bool = false,
        projectName: String? = nil
    ) -> (top: String, bottom: String) {
        let top = conciseLeftWingTop(channel: channel, label: label)
        var clean = compactProjectTitle(detail)

        if channel == "t3_main" {
            clean = clean.replacingOccurrences(of: #"^(?:T3|AGY|GPT|Claude)\s*[·•]\s*"#, with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if isTurn {
                let proj = compactProjectTitle(projectName ?? "")
                if !proj.isEmpty { return (top, proj) }
                let bottom = (!clean.isEmpty && clean != "思考中") ? clean : "思考中"
                return (top, bottom)
            } else {
                let action = t3ToolAction(toolName)
                if clean.isEmpty || clean == "run" || clean == (toolName ?? "") {
                    return (top, action)
                }
                return (top, action == "工具" ? clean : action)
            }
        }

        let effectiveLabel = label.isEmpty ? top : label
        if clean.hasPrefix(effectiveLabel) {
            let rest = String(clean.dropFirst(effectiveLabel.count))
            let stripped = rest.replacingOccurrences(of: #"^\s*[·•:]\s*"#, with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !stripped.isEmpty {
                clean = compactProjectTitle(stripped)
            }
        }

        if let range = clean.range(of: " · ") {
            let proj = compactProjectTitle(String(clean[..<range.lowerBound]))
            let action = compactProjectTitle(String(clean[range.upperBound...]))
            if !proj.isEmpty { return (top, proj) }
            if !action.isEmpty { return (top, action) }
        }

        let fallbackBottom = !clean.isEmpty ? clean : (isTurn ? "响应中" : "运行中")
        return (top, fallbackBottom)
    }

    static func summarizeDistinctActive(
        active: [ActiveCall],
        turns: [ActiveTurn],
        primaryChannel: String,
        primaryConvId: String?
    ) -> (count: Int, secondaryChannel: String?, secondaryText: String) {
        var seenConvs: Set<String> = []
        var orderedOthers: [(channel: String, text: String)] = []

        func register(id: String?, fallbackKey: String, channel: String, text: String) {
            let key: String
            if let cid = id, !cid.isEmpty {
                key = "conv:\(cid)"
            } else {
                key = fallbackKey
            }
            guard !seenConvs.contains(key) else { return }
            seenConvs.insert(key)
            if seenConvs.count > 1 {
                orderedOthers.append((channel, text))
            }
        }

        if let pc = primaryConvId, !pc.isEmpty {
            seenConvs.insert("conv:\(pc)")
        } else if let firstCall = active.first {
            seenConvs.insert("call:\(firstCall.id)")
        } else if let firstTurn = turns.first {
            let key = firstTurn.conversationId.map { "conv:\($0)" } ?? "turn:\(firstTurn.channel)"
            seenConvs.insert(key)
        }

        for c in active {
            let rawDetail = compactProjectTitle(c.detail)
            let snippet: String
            if let range = rawDetail.range(of: " · ") {
                snippet = compactProjectTitle(String(rawDetail[..<range.lowerBound]))
            } else if c.channel == "t3_main" && (rawDetail.isEmpty || rawDetail == "run" || rawDetail == c.toolName) {
                snippet = t3ToolAction(c.toolName)
            } else {
                snippet = rawDetail
            }
            let chTag = conciseLeftWingTop(channel: c.channel, label: c.label)
            let text = snippet.isEmpty ? chTag : "\(chTag) \(snippet)"
            register(id: c.conversationId, fallbackKey: "call:\(c.id)", channel: c.channel, text: text)
        }
        for t in turns {
            let d = compactProjectTitle(t.detail ?? "")
            let snippet = d.isEmpty ? (t.channel == "t3_main" ? "思考中" : "响应中") : d
            let chTag = conciseLeftWingTop(channel: t.channel, label: t.label)
            register(id: t.conversationId, fallbackKey: "turn:\(t.channel)", channel: t.channel, text: "\(chTag) \(snippet)")
        }

        let total = seenConvs.count
        guard total > 1 else { return (total, nil, "") }
        if let diff = orderedOthers.first(where: { $0.channel != primaryChannel }) {
            return (total, diff.channel, diff.text)
        }
        if let firstOther = orderedOthers.first {
            return (total, firstOther.channel, firstOther.text)
        }
        return (total, nil, "\(total)路并行")
    }

    static func buildRightWingContent(
        distinctCount: Int,
        secondaryChannel: String?,
        secondaryText: String,
        statusOverride: String?,
        elapsedSeconds: Int?
    ) -> (topStatus: String, topTimer: String, bottomDotChannel: String?, bottomText: String) {
        let topStatus: String
        if distinctCount > 1 {
            topStatus = "\(distinctCount)路并行"
        } else if let ov = statusOverride, !ov.isEmpty {
            topStatus = ov
        } else {
            topStatus = ""
        }
        let topTimer = elapsedSeconds.map(formatWingTimer) ?? ""

        if distinctCount > 1, let secCh = secondaryChannel {
            let secTag = secCh == "gemini_app" ? "后台" : channelShortLabel(secCh)
            let bottom = topTimer.isEmpty ? secondaryText : "\(secTag)·\(topTimer)"
            return (topStatus, topTimer, secCh, bottom)
        }

        return (topStatus, topTimer, nil, topTimer.isEmpty ? (topStatus.isEmpty ? "运行" : topStatus) : topTimer)
    }

    // MARK: - T3 Code Local SQLite Sync (Read-Only, Zero Credentials)

    static func parseISO8601Timestamp(_ raw: String?) -> Double? {
        guard let s = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
        let f1 = ISO8601DateFormatter()
        f1.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f1.date(from: s) { return d.timeIntervalSince1970 }
        let f2 = ISO8601DateFormatter()
        f2.formatOptions = [.withInternetDateTime]
        if let d = f2.date(from: s) { return d.timeIntervalSince1970 }
        return nil
    }

    static func loadT3ProviderAccounts(homeDir: URL) -> [T3ProviderAccount] {
        let settingsFile = homeDir
            .appendingPathComponent(".t3", isDirectory: true)
            .appendingPathComponent("userdata", isDirectory: true)
            .appendingPathComponent("settings.json")
        guard let data = try? Data(contentsOf: settingsFile),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let instances = root["providerInstances"] as? [String: [String: Any]] else {
            return []
        }
        var list: [T3ProviderAccount] = []
        for (instanceId, info) in instances {
            let driver = (info["driver"] as? String) ?? ""
            let enabled = (info["enabled"] as? Bool) ?? true
            let rawName = (info["displayName"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let defaultName: String = {
                switch driver {
                case "codex": return "GPT"
                case "antigravity": return "Antigravity"
                case "claudeAgent": return "Claude"
                default: return instanceId
                }
            }()
            let displayName = rawName.isEmpty ? defaultName : rawName
            list.append(T3ProviderAccount(
                instanceId: instanceId,
                driver: driver,
                displayName: displayName,
                enabled: enabled,
                email: nil,
                planType: nil,
                accountId: nil,
                accessToken: nil,
                codexHomePath: nil,
                hasCredentials: enabled
            ))
        }
        return list
    }

    static func engineLabelForT3Run(
        provider: String,
        providerInstanceId: String?,
        accounts: [T3ProviderAccount]
    ) -> (label: String, fullName: String) {
        // Every run in T3's statev2.sqlite was initiated by the T3 Code host client.
        return ("T3", "T3 主会话")
    }

    static func readStandaloneCodexTurns(
        homeDir: URL,
        accounts: [T3ProviderAccount],
        now: TimeInterval
    ) -> [ActiveTurn] {
        var sessionRoots: [URL] = [
            homeDir.appendingPathComponent(".codex", isDirectory: true).appendingPathComponent("sessions", isDirectory: true),
            homeDir.appendingPathComponent(".codex-alt", isDirectory: true).appendingPathComponent("sessions", isDirectory: true),
        ]
        for acc in accounts where acc.driver == "codex" {
            if let path = acc.codexHomePath, !path.isEmpty {
                sessionRoots.append(URL(fileURLWithPath: path, isDirectory: true).appendingPathComponent("sessions", isDirectory: true))
            }
        }
        var seenRootPaths: Set<String> = []
        var uniqueRoots: [URL] = []
        for r in sessionRoots {
            let norm = r.standardizedFileURL.path
            if !seenRootPaths.contains(norm) && FileManager.default.fileExists(atPath: norm) {
                seenRootPaths.insert(norm)
                uniqueRoots.append(r)
            }
        }

        let fm = FileManager.default
        var candidates: [(url: URL, mtime: TimeInterval)] = []
        for root in uniqueRoots {
            guard let enumerator = fm.enumerator(
                at: root,
                includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey],
                options: [.skipsHiddenFiles]
            ) else { continue }
            for case let fileURL as URL in enumerator {
                guard fileURL.pathExtension == "jsonl" else { continue }
                let vals = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey])
                guard vals?.isRegularFile == true else { continue }
                let mtime = vals?.contentModificationDate?.timeIntervalSince1970 ?? 0
                if mtime > 0 && (now - mtime) < 1800 {
                    candidates.append((fileURL, mtime))
                }
            }
        }
        candidates.sort { $0.mtime > $1.mtime }

        var turns: [ActiveTurn] = []
        var seenSessionIds: Set<String> = []

        for item in candidates.prefix(12) {
            guard let fh = try? FileHandle(forReadingFrom: item.url) else { continue }
            defer { try? fh.close() }
            let fileSize = (try? fh.seekToEnd()) ?? 0
            guard fileSize > 0 else { continue }

            // Read first line (session_meta)
            try? fh.seek(toOffset: 0)
            let headData = fh.readData(ofLength: min(Int(fileSize), 8192))
            guard let headStr = String(data: headData, encoding: .utf8),
                  let firstLine = headStr.split(separator: "\n", maxSplits: 1).first,
                  let metaData = firstLine.data(using: .utf8),
                  let metaObj = try? JSONSerialization.jsonObject(with: metaData) as? [String: Any],
                  let metaPayload = metaObj["payload"] as? [String: Any] else {
                continue
            }

            let originator = (metaPayload["originator"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if originator == "T3 Code" {
                continue
            }
            let sessionId = (metaPayload["session_id"] as? String)
                ?? (metaPayload["id"] as? String)
                ?? item.url.lastPathComponent
            guard !seenSessionIds.contains(sessionId) else { continue }

            let cwd = (metaPayload["cwd"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            var projName = ""
            if !cwd.isEmpty && !cwd.contains("/.t3/scratch/") && !cwd.hasPrefix("/private/var/") && !cwd.hasPrefix("/tmp") {
                projName = compactProjectTitle(URL(fileURLWithPath: cwd).lastPathComponent)
            }

            // Read tail (last 64KB) to inspect live task_started vs task_complete/turn_aborted
            let tailOffset = fileSize > 65536 ? (fileSize - 65536) : 0
            try? fh.seek(toOffset: tailOffset)
            let tailData = fh.readDataToEndOfFile()
            guard let tailStr = String(data: tailData, encoding: .utf8) else { continue }

            var latestStartTs: TimeInterval = 0
            var latestEndTs: TimeInterval = 0
            var lastUserMsg: String? = nil
            var lastToolName: String? = nil

            for rawLine in tailStr.split(separator: "\n") {
                guard let lData = rawLine.data(using: .utf8),
                      let obj = try? JSONSerialization.jsonObject(with: lData) as? [String: Any] else {
                    continue
                }
                let ts = parseISO8601Timestamp(obj["timestamp"] as? String) ?? item.mtime
                let topType = obj["type"] as? String ?? ""
                let pl = obj["payload"] as? [String: Any]
                if topType == "event_msg", let pl = pl {
                    let sub = pl["type"] as? String ?? ""
                    if sub == "task_started" {
                        if ts >= latestStartTs { latestStartTs = ts }
                    } else if sub == "task_complete" || sub == "turn_aborted" {
                        if ts >= latestEndTs { latestEndTs = ts }
                    } else if sub == "user_message" {
                        let msg = (pl["message"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                        if !msg.isEmpty { lastUserMsg = msg }
                    }
                } else if topType == "response_item", let pl = pl {
                    let sub = pl["type"] as? String ?? ""
                    if sub == "function_call" || sub == "custom_tool_call" {
                        if let name = pl["name"] as? String, !name.isEmpty {
                            lastToolName = name
                        }
                    }
                }
            }

            if latestStartTs > 0 && latestStartTs > latestEndTs && (now - latestStartTs) < 1800 {
                seenSessionIds.insert(sessionId)
                turns.append(ActiveTurn(
                    conversationId: "codex-client:\(sessionId)",
                    channel: "t3_main",
                    label: "GPT",
                    fullName: "GPT (Codex)",
                    detail: lastToolName ?? lastUserMsg ?? "运行中",
                    projectName: projName.isEmpty ? nil : projName,
                    threadTitle: nil,
                    userTopic: lastUserMsg,
                    lastStep: lastToolName,
                    t3ThreadId: nil,
                    t3EnvironmentId: nil,
                    invocationNum: nil,
                    startedAt: latestStartTs,
                    updatedAt: item.mtime
                ))
            }
        }
        return turns
    }

    static func readT3SQLiteSnapshot(homeDir: URL, now: TimeInterval) -> T3SyncSnapshot {
        let accounts = loadT3ProviderAccounts(homeDir: homeDir)
        let standaloneCodex = readStandaloneCodexTurns(homeDir: homeDir, accounts: accounts, now: now)
        let localQuotas: [String: CodexQuotaInfo] = [:]

        let userdataDir = homeDir
            .appendingPathComponent(".t3", isDirectory: true)
            .appendingPathComponent("userdata", isDirectory: true)

        var prefersChinese = true
        let clientSettingsURL = userdataDir.appendingPathComponent("client-settings.json")
        if let csData = try? Data(contentsOf: clientSettingsURL),
           let csObj = try? JSONSerialization.jsonObject(with: csData) as? [String: Any],
           let lang = csObj["language"] as? String, !lang.isEmpty {
            prefersChinese = lang.lowercased().hasPrefix("zh")
        }

        let dbURL = userdataDir.appendingPathComponent("statev2.sqlite")
        guard FileManager.default.fileExists(atPath: dbURL.path) else {
            return T3SyncSnapshot(
                activeRuns: [],
                terminalThreadLatestAt: [:],
                recentCompleted: [],
                standaloneCodexTurns: standaloneCodex,
                accounts: accounts,
                localCodexQuota: localQuotas,
                prefersChinese: prefersChinese,
                fetchedAt: now
            )
        }

        var db: OpaquePointer?
        guard sqlite3_open_v2(dbURL.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK, let conn = db else {
            if db != nil { sqlite3_close(db) }
            return T3SyncSnapshot(
                activeRuns: [],
                terminalThreadLatestAt: [:],
                recentCompleted: [],
                standaloneCodexTurns: standaloneCodex,
                accounts: accounts,
                localCodexQuota: localQuotas,
                prefersChinese: prefersChinese,
                fetchedAt: now
            )
        }
        defer { sqlite3_close(conn) }
        sqlite3_busy_timeout(conn, 30)

        func colText(_ stmt: OpaquePointer?, _ idx: Int32) -> String? {
            guard let ptr = sqlite3_column_text(stmt, idx) else { return nil }
            let s = String(cString: ptr)
            return s.isEmpty ? nil : s
        }

        let sql = """
        SELECT
            r.run_id,
            r.thread_id,
            r.provider,
            r.provider_instance_id,
            r.status,
            r.requested_at,
            r.completed_at,
            json_extract(r.payload_json, '$.modelSelection.model'),
            t.title,
            p.title,
            json_extract(t.payload_json, '$.group.name'),
            json_extract(t.payload_json, '$.environmentId')
        FROM orchestration_v2_projection_runs r
        LEFT JOIN orchestration_v2_projection_threads t
            ON t.thread_id = r.thread_id AND t.deleted_at IS NULL
        LEFT JOIN projection_projects p
            ON p.project_id = t.project_id AND p.deleted_at IS NULL
        ORDER BY COALESCE(r.completed_at, r.requested_at) DESC
        LIMIT 50
        """

        var stmt: OpaquePointer?
        var activeRuns: [T3SQLiteRun] = []
        var terminalLatest: [String: Double] = [:]
        var recentCompleted: [T3SQLiteRun] = []

        if sqlite3_prepare_v2(conn, sql, -1, &stmt, nil) == SQLITE_OK {
            defer { sqlite3_finalize(stmt) }
            while sqlite3_step(stmt) == SQLITE_ROW {
                guard let runId = colText(stmt, 0),
                      let threadId = colText(stmt, 1) else { continue }
                let provider = colText(stmt, 2) ?? ""
                let instId = colText(stmt, 3)
                let status = (colText(stmt, 4) ?? "").lowercased()
                let reqAt = parseISO8601Timestamp(colText(stmt, 5)) ?? now
                let compAt = parseISO8601Timestamp(colText(stmt, 6))
                let model = colText(stmt, 7)
                let threadTitle = colText(stmt, 8)
                var projTitle = colText(stmt, 9)
                var groupName = colText(stmt, 10)
                let envId = colText(stmt, 11)

                if prefersChinese {
                    if projTitle == "No project" { projTitle = "无项目" }
                    if groupName == "No project" { groupName = "无项目" }
                }

                let run = T3SQLiteRun(
                    runId: runId,
                    threadId: threadId,
                    environmentId: envId,
                    provider: provider,
                    providerInstanceId: instId,
                    status: status,
                    requestedAt: reqAt,
                    completedAt: compAt,
                    model: model,
                    threadTitle: threadTitle,
                    projectTitle: projTitle,
                    groupName: groupName,
                    lastStep: nil
                )

                if status == "running" || status == "queued" || status == "starting" {
                    if (now - reqAt) < 3600 {
                        activeRuns.append(run)
                    }
                } else if status == "completed" || status == "interrupted" || status == "error" || status == "cancelled" || status == "failed" {
                    let ts = compAt ?? reqAt
                    if let prev = terminalLatest[threadId] {
                        if ts > prev { terminalLatest[threadId] = ts }
                    } else {
                        terminalLatest[threadId] = ts
                    }
                    if recentCompleted.count < 12 {
                        recentCompleted.append(run)
                    }
                }
            }
        }

        // Enrich active runs with latest turn item step (best-effort)
        if !activeRuns.isEmpty {
            let itemSql = "SELECT type, json_extract(payload_json, '$.title'), json_extract(payload_json, '$.toolName') FROM orchestration_v2_projection_turn_items WHERE run_id = ? ORDER BY updated_at DESC LIMIT 1"
            var itemStmt: OpaquePointer?
            if sqlite3_prepare_v2(conn, itemSql, -1, &itemStmt, nil) == SQLITE_OK {
                defer { sqlite3_finalize(itemStmt) }
                for i in 0..<activeRuns.count {
                    sqlite3_reset(itemStmt)
                    sqlite3_clear_bindings(itemStmt)
                    let rid = activeRuns[i].runId
                    _ = rid.withCString { cstr in
                        sqlite3_bind_text(itemStmt, 1, cstr, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
                    }
                    if sqlite3_step(itemStmt) == SQLITE_ROW {
                        let iType = colText(itemStmt, 0)
                        let iTitle = colText(itemStmt, 1)
                        let iTool = colText(itemStmt, 2)
                        let step = iTitle ?? iTool ?? iType
                        if let s = step, !s.isEmpty {
                            let r = activeRuns[i]
                            activeRuns[i] = T3SQLiteRun(
                                runId: r.runId,
                                threadId: r.threadId,
                                environmentId: r.environmentId,
                                provider: r.provider,
                                providerInstanceId: r.providerInstanceId,
                                status: r.status,
                                requestedAt: r.requestedAt,
                                completedAt: r.completedAt,
                                model: r.model,
                                threadTitle: r.threadTitle,
                                projectTitle: r.projectTitle,
                                groupName: r.groupName,
                                lastStep: s
                            )
                        }
                    }
                }
            }
        }

        return T3SyncSnapshot(
            activeRuns: activeRuns,
            terminalThreadLatestAt: terminalLatest,
            recentCompleted: recentCompleted,
            standaloneCodexTurns: standaloneCodex,
            accounts: accounts,
            localCodexQuota: localQuotas,
            prefersChinese: prefersChinese,
            fetchedAt: now
        )
    }

    static func mergeHookAndSQLiteTurns(
        hookTurns: [ActiveTurn],
        sqliteSnapshot: T3SyncSnapshot,
        now: TimeInterval
    ) -> [ActiveTurn] {
        let activeSQLiteThreadIds = Set(sqliteSnapshot.activeRuns.map { $0.threadId })

        // (a) Purge ghost Hook activeTurns whose thread has a terminal run in SQLite (and no active SQLite run)
        var merged: [ActiveTurn] = hookTurns.filter { turn in
            guard let tid = turn.t3ThreadId, !tid.isEmpty else { return true }
            if activeSQLiteThreadIds.contains(tid) { return true }
            if let termAt = sqliteSnapshot.terminalThreadLatestAt[tid], termAt >= turn.updatedAt - 2.0 {
                return false
            }
            return true
        }

        let coveredThreadIds = Set(merged.compactMap { $0.t3ThreadId }.filter { !$0.isEmpty })

        // (b) Synthesize ActiveTurn for active SQLite runs not covered by Hook
        for run in sqliteSnapshot.activeRuns {
            if coveredThreadIds.contains(run.threadId) { continue }
            let eng = engineLabelForT3Run(
                provider: run.provider,
                providerInstanceId: run.providerInstanceId,
                accounts: sqliteSnapshot.accounts
            )
            let proj = (run.groupName?.isEmpty == false) ? run.groupName : run.projectTitle
            let turn = ActiveTurn(
                conversationId: "sqlite:\(run.runId)",
                channel: "t3_main",
                label: eng.label,
                fullName: eng.fullName,
                detail: run.model,
                projectName: proj,
                threadTitle: run.threadTitle,
                userTopic: nil,
                lastStep: run.lastStep ?? (run.status == "queued" ? "排队中" : nil),
                t3ThreadId: run.threadId,
                t3EnvironmentId: run.environmentId,
                invocationNum: nil,
                startedAt: run.requestedAt,
                updatedAt: max(run.requestedAt, now)
            )
            merged.append(turn)
        }

        // (c) Append standalone Codex Desktop / CLI turns (originator != T3 Code)
        for cTurn in sqliteSnapshot.standaloneCodexTurns {
            if let cid = cTurn.conversationId, merged.contains(where: { $0.conversationId == cid }) {
                continue
            }
            merged.append(cTurn)
        }

        let prio: [String: Int] = ["gemini_app": 40, "2api": 30, "t3_delegate": 20, "t3_main": 10]
        merged.sort { lhs, rhs in
            let lp = prio[lhs.channel] ?? 0
            let rp = prio[rhs.channel] ?? 0
            if lp != rp { return lp > rp }
            return lhs.startedAt > rhs.startedAt
        }
        return merged
    }

    static func mergeHistoryWithSQLite(
        hookHistory: [HistoryCall],
        sqliteSnapshot: T3SyncSnapshot
    ) -> [HistoryCall] {
        var combined = hookHistory
        for run in sqliteSnapshot.recentCompleted {
            let fin = run.completedAt ?? run.requestedAt
            let dup = combined.contains { item in
                guard let tid = item.t3ThreadId, tid == run.threadId else { return false }
                let itemTs = item.finishedAt ?? item.startedAt ?? 0
                return abs(itemTs - fin) <= 20.0
            }
            if dup { continue }
            let eng = engineLabelForT3Run(
                provider: run.provider,
                providerInstanceId: run.providerInstanceId,
                accounts: sqliteSnapshot.accounts
            )
            let durMs: Int? = run.completedAt.map { max(0, Int(($0 - run.requestedAt) * 1000.0)) }
            let detail = run.model ?? run.threadTitle ?? (run.provider.isEmpty ? "T3" : run.provider)
            combined.append(HistoryCall(
                id: "sqlite:\(run.runId)",
                conversationId: "sqlite:\(run.runId)",
                channel: "t3_main",
                label: eng.label,
                fullName: eng.fullName,
                detail: detail,
                toolName: run.provider.isEmpty ? "t3_run" : run.provider,
                t3ThreadId: run.threadId,
                t3EnvironmentId: run.environmentId,
                startedAt: run.requestedAt,
                finishedAt: fin,
                durationMs: durMs,
                status: run.status
            ))
        }
        combined.sort { ($0.finishedAt ?? $0.startedAt ?? 0) > ($1.finishedAt ?? $1.startedAt ?? 0) }
        return combined
    }

    private func triggerT3SyncAsync() {
        if isSyncingT3 {
            needsAnotherT3Sync = true
            return
        }
        isSyncingT3 = true
        let home = homeDir
        let now = Date().timeIntervalSince1970
        t3SyncQueue.async { [weak self] in
            guard let self = self else { return }
            let snap = Self.readT3SQLiteSnapshot(homeDir: home, now: now)
            DispatchQueue.main.async {
                self.isSyncingT3 = false
                let changed = (self.cachedT3Snapshot != snap)
                self.cachedT3Snapshot = snap
                if changed {
                    self.reloadStateAndUpdateUI()
                }
                if self.needsAnotherT3Sync {
                    self.needsAnotherT3Sync = false
                    self.triggerT3SyncAsync()
                }
            }
        }
    }

    private func reloadStateAndUpdateUI(animateNotchFrame: Bool = false) {
        if let data = try? Data(contentsOf: stateFile),
           let decoded = try? JSONDecoder().decode(MonitorState.self, from: data) {
            currentState = decoded
        }

        let now = Date().timeIntervalSince1970
        let active = mergedActiveCalls(from: currentState, now: now)
        let hookTurns = validActiveTurns(from: currentState, now: now)
        let turns = Self.mergeHookAndSQLiteTurns(hookTurns: hookTurns, sqliteSnapshot: cachedT3Snapshot, now: now)

        let targetChannel: String
        let targetActive: Bool
        let targetTitle: String
        var wingLeftTop = ""
        var wingLeftBottom = ""
        var wingDistinctCount = 1
        var wingSecondaryChannel: String? = nil
        var wingSecondaryText = ""
        var wingStatusOverride: String? = nil
        var wingElapsedSeconds: Int? = nil
        var hasLiveOrBannerActivity = false

        if let top = active.first {
            targetChannel = top.channel
            targetActive = true
            hasLiveOrBannerActivity = true
            if top.channel == "2api" || top.channel == "gemini_app" || top.channel == "t3_delegate" {
                targetTitle = "\(top.label) · \(top.detail)"
            } else {
                targetTitle = t3ToolBadge(top.toolName)
            }
            let split = Self.splitLeftWingLines(
                channel: top.channel,
                label: top.label,
                detail: top.detail,
                toolName: top.toolName,
                isTurn: false
            )
            wingLeftTop = split.top
            wingLeftBottom = split.bottom
            let summary = Self.summarizeDistinctActive(active: active, turns: turns, primaryChannel: top.channel, primaryConvId: top.conversationId)
            wingDistinctCount = summary.count
            wingSecondaryChannel = summary.secondaryChannel
            wingSecondaryText = summary.secondaryText
            wingStatusOverride = top.fullName.contains("排队") ? "排队" : nil
            wingElapsedSeconds = max(0, Int(now - top.startedAt))
            activeHoldUntil = now + minActiveDwellSeconds
            heldChannel = targetChannel
            heldTitle = targetTitle
        } else if let turn = turns.first {
            targetChannel = turn.channel
            targetActive = true
            hasLiveOrBannerActivity = true
            let d = (turn.detail ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !d.isEmpty && d != "思考中" {
                targetTitle = "\(turn.label) · \(d)"
            } else {
                targetTitle = "\(turn.label) · 思考中"
            }
            let split = Self.splitLeftWingLines(
                channel: turn.channel,
                label: turn.label,
                detail: d,
                toolName: nil,
                isTurn: true,
                projectName: turn.projectName
            )
            wingLeftTop = split.top
            wingLeftBottom = split.bottom
            let summary = Self.summarizeDistinctActive(active: active, turns: turns, primaryChannel: turn.channel, primaryConvId: turn.conversationId)
            wingDistinctCount = summary.count
            wingSecondaryChannel = summary.secondaryChannel
            wingSecondaryText = summary.secondaryText
            wingElapsedSeconds = max(0, Int(now - turn.startedAt))
            activeHoldUntil = now + minActiveDwellSeconds
            heldChannel = targetChannel
            heldTitle = targetTitle
        } else if let last = currentState?.lastCall, let fin = last.finishedAt,
                  priorityMap[last.channel] != nil,
                  (now - fin) >= 0, (now - fin) < minActiveDwellSeconds {
            let holdDeadline = fin + minActiveDwellSeconds
            targetChannel = last.channel
            targetActive = true
            hasLiveOrBannerActivity = true
            if last.channel != "t3_main" {
                targetTitle = "\(last.label) · \(last.detail)"
            } else {
                let d = last.detail.trimmingCharacters(in: .whitespacesAndNewlines)
                targetTitle = (!d.isEmpty && d != "run") ? "T3 · \(d)" : t3ToolBadge(last.toolName)
            }
            let split = Self.splitLeftWingLines(
                channel: last.channel,
                label: last.label,
                detail: last.detail,
                toolName: last.toolName,
                isTurn: false
            )
            wingLeftTop = split.top
            wingLeftBottom = split.bottom
            if holdDeadline > activeHoldUntil {
                activeHoldUntil = holdDeadline
            }
            heldChannel = targetChannel
            heldTitle = targetTitle
            scheduleDwellExpiry(at: activeHoldUntil, now: now)
        } else if now < activeHoldUntil, let hc = heldChannel, let ht = heldTitle {
            targetChannel = hc
            targetActive = true
            hasLiveOrBannerActivity = true
            targetTitle = ht
            let split = Self.splitLeftWingLines(
                channel: hc,
                label: Self.channelShortLabel(hc),
                detail: ht,
                toolName: nil,
                isTurn: false
            )
            wingLeftTop = split.top
            wingLeftBottom = split.bottom
            scheduleDwellExpiry(at: activeHoldUntil, now: now)
        } else {
            let turnTs = currentState?.lastTurnChannel?.finishedAt ?? 0
            let lastTs = currentState?.lastCall?.finishedAt ?? 0

            if turnTs >= lastTs, let turn = currentState?.lastTurnChannel,
               priorityMap[turn.channel] != nil, (now - turn.finishedAt) < idleFadeSeconds {
                targetChannel = turn.channel
                targetActive = false
                if let d = turn.detail, !d.isEmpty, turn.channel != "t3_main" {
                    targetTitle = "\(turn.label) · \(truncate(d, maxLen: 12))"
                } else {
                    targetTitle = turn.label
                }
            } else if let last = currentState?.lastCall, let fin = last.finishedAt,
                      priorityMap[last.channel] != nil, (now - fin) < idleFadeSeconds {
                targetChannel = last.channel
                targetActive = false
                if last.channel != "t3_main" {
                    targetTitle = "\(last.label) · \(truncate(last.detail, maxLen: 12))"
                } else {
                    targetTitle = last.label
                }
            } else {
                targetChannel = "idle"
                targetActive = false
                targetTitle = "AI"
            }
        }

        if isUsingNotchMode, let baseGeom = currentGeometry, let panel = notchPanel, let view = notchView {
            let prevNotchState = notchSM.state
            isReloadingUI = true
            notchSM.isBusy = false
            notchSM.setActivityPresent(hasLiveOrBannerActivity)
            notchSM.setNotchOccupiedByOtherApp(isNotchOccupiedByOtherApp)
            isReloadingUI = false

            let showPulseAnim = targetActive
            setAnimationRunning(showPulseAnim)
            let activeStep = showPulseAnim ? animStep : 0

            let (idleSummary, idleCh, idleTid, idleEid) = idleSummaryLine(now: now)
            let defaultEnv = resolvedT3EnvironmentId()
            let hookHistory = (currentState?.history ?? []).filter { priorityMap[$0.channel] != nil }
            let filteredHistory = Self.mergeHistoryWithSQLite(hookHistory: hookHistory, sqliteSnapshot: cachedT3Snapshot)

            let rightWing = Self.buildRightWingContent(
                distinctCount: wingDistinctCount,
                secondaryChannel: wingSecondaryChannel,
                secondaryText: wingSecondaryText,
                statusOverride: wingStatusOverride,
                elapsedSeconds: wingElapsedSeconds
            )

            let prelimSnapshot = NotchRenderSnapshot(
                hudState: notchSM.state,
                geometry: baseGeom,
                activeChannel: targetChannel,
                isActive: targetActive,
                activeTitle: targetTitle,
                wingLeftTop: wingLeftTop,
                wingLeftBottom: wingLeftBottom,
                wingRightTopStatus: rightWing.topStatus,
                wingRightTopTimer: rightWing.topTimer,
                wingRightBottomDotChannel: rightWing.bottomDotChannel,
                wingRightBottomText: rightWing.bottomText,
                haloAlpha: breathAlphas[activeStep % breathAlphas.count],
                activeCalls: active,
                activeTurns: turns,
                idleSummary: idleSummary,
                idleChannel: idleCh,
                idleThreadId: idleTid,
                idleEnvironmentId: idleEid ?? defaultEnv,
                defaultT3EnvironmentId: defaultEnv,
                recentHistory: filteredHistory,
                isPinned: notchSM.isPinned,
                now: now,
                isAccessibilityTrusted: lastAXTrusted
            )

            let desiredContentH = view.computeExpandedContentHeight(for: prelimSnapshot)
            let refinedGeom = NotchGeometry.compute(
                metrics: ScreenMetrics(
                    frame: baseGeom.screenFrame,
                    visibleFrame: NSRect(x: baseGeom.screenFrame.minX, y: baseGeom.screenFrame.minY, width: baseGeom.screenFrame.width, height: baseGeom.screenFrame.height - baseGeom.physicalNotchRect.height),
                    safeAreaTop: baseGeom.physicalNotchRect.height,
                    auxTopLeft: NSRect(x: baseGeom.screenFrame.minX, y: baseGeom.physicalNotchRect.minY, width: baseGeom.physicalNotchRect.minX - baseGeom.screenFrame.minX, height: baseGeom.physicalNotchRect.height),
                    auxTopRight: NSRect(x: baseGeom.physicalNotchRect.maxX, y: baseGeom.physicalNotchRect.minY, width: baseGeom.screenFrame.maxX - baseGeom.physicalNotchRect.maxX, height: baseGeom.physicalNotchRect.height),
                    menuBarVisible: true
                ),
                expandedContentHeight: desiredContentH
            )

            let finalSnapshot = NotchRenderSnapshot(
                hudState: prelimSnapshot.hudState,
                geometry: refinedGeom,
                activeChannel: prelimSnapshot.activeChannel,
                isActive: prelimSnapshot.isActive,
                activeTitle: prelimSnapshot.activeTitle,
                wingLeftTop: prelimSnapshot.wingLeftTop,
                wingLeftBottom: prelimSnapshot.wingLeftBottom,
                wingRightTopStatus: prelimSnapshot.wingRightTopStatus,
                wingRightTopTimer: prelimSnapshot.wingRightTopTimer,
                wingRightBottomDotChannel: prelimSnapshot.wingRightBottomDotChannel,
                wingRightBottomText: prelimSnapshot.wingRightBottomText,
                haloAlpha: prelimSnapshot.haloAlpha,
                activeCalls: prelimSnapshot.activeCalls,
                activeTurns: prelimSnapshot.activeTurns,
                idleSummary: prelimSnapshot.idleSummary,
                idleChannel: prelimSnapshot.idleChannel,
                idleThreadId: prelimSnapshot.idleThreadId,
                idleEnvironmentId: prelimSnapshot.idleEnvironmentId,
                defaultT3EnvironmentId: prelimSnapshot.defaultT3EnvironmentId,
                recentHistory: prelimSnapshot.recentHistory,
                isPinned: prelimSnapshot.isPinned,
                now: prelimSnapshot.now,
                isAccessibilityTrusted: prelimSnapshot.isAccessibilityTrusted
            )

            let targetFrame: NSRect
            switch notchSM.state {
            case .idle: targetFrame = refinedGeom.idleFrame
            case .active: targetFrame = refinedGeom.activeFrame
            case .expanded: targetFrame = refinedGeom.expandedFrame
            }

            let bleed = NotchContentView.topBleed
            view.topBleed = bleed
            let panelTargetFrame = NSRect(
                x: targetFrame.minX,
                y: targetFrame.minY,
                width: targetFrame.width,
                height: targetFrame.height + bleed
            )

            let anchoredAtTop = abs(panel.frame.maxY - panelTargetFrame.maxY) < 1.0 && panel.frame.width > 0
            let isStateTransition = (prevNotchState != notchSM.state)
            let isAlreadyAnimatingToOtherTarget = (notchAnimTimer != nil && notchAnimTargetFrame != panelTargetFrame)
            let shouldAnimate = hasAppliedInitialNotchFrame && anchoredAtTop && (
                animateNotchFrame || isStateTransition || isAlreadyAnimatingToOtherTarget
            )

            panel.hasShadow = (notchSM.state == .expanded)
            if notchAnimTimer != nil && notchAnimTargetFrame == panelTargetFrame {
                // keep animation uninterrupted
            } else if panel.frame != panelTargetFrame {
                if shouldAnimate {
                    let duration: TimeInterval = (notchSM.state == .active && prevNotchState == .idle) ? 0.26 : 0.22
                    startNotchFrameAnimation(
                        panel: panel,
                        view: view,
                        to: panelTargetFrame,
                        duration: duration,
                        invalidateShadowAtEnd: (notchSM.state == .expanded)
                    )
                } else {
                    notchAnimTimer?.invalidate()
                    notchAnimTimer = nil
                    panel.setFrame(panelTargetFrame, display: true)
                    panel.invalidateShadow()
                }
            } else if notchSM.state == .expanded {
                panel.invalidateShadow()
            }
            hasAppliedInitialNotchFrame = true

            view.apply(
                snapshot: finalSnapshot,
                colorProvider: { [weak self] ch in self?.color(for: ch) ?? .labelColor },
                formatClock: { [weak self] ts in self?.formatClock(ts) ?? "--:--:--" },
                formatDuration: { [weak self] ms in self?.formatDuration(ms) ?? "" },
                truncateFn: { [weak self] s, n in self?.truncate(s, maxLen: n) ?? s }
            )
            return
        }

        setAnimationRunning(targetActive)
        let step = targetActive ? animStep : 0
        guard let button = statusItem?.button else { return }
        let appName = button.effectiveAppearance.name.rawValue
        let renderKey = "\(targetChannel)|\(targetActive)|\(step)|\(targetTitle)|\(appName)"
        if renderKey != lastRenderedKey {
            lastRenderedKey = renderKey
            button.image = badgeImage(channel: targetChannel, text: targetTitle, active: targetActive, step: step, appearance: button.effectiveAppearance)
            if !button.title.isEmpty {
                button.title = ""
            }
        }
    }

    private func idleSummaryLine(now: TimeInterval) -> (String, String, String?, String?) {
        let hookTurnTs = currentState?.lastTurnChannel?.finishedAt ?? 0
        let hookCallTs = currentState?.lastCall?.finishedAt ?? 0
        let sqliteLatest = cachedT3Snapshot.recentCompleted.first
        let sqliteTs = sqliteLatest.map { $0.completedAt ?? $0.requestedAt } ?? 0

        if sqliteTs > max(hookTurnTs, hookCallTs), let run = sqliteLatest {
            let eng = Self.engineLabelForT3Run(
                provider: run.provider,
                providerInstanceId: run.providerInstanceId,
                accounts: cachedT3Snapshot.accounts
            )
            return ("当前空闲 · 上轮：\(eng.fullName)（\(formatRelative(sqliteTs, now: now))）", "t3_main", run.threadId, run.environmentId)
        }
        if let turn = currentState?.lastTurnChannel, priorityMap[turn.channel] != nil {
            return ("当前空闲 · 上轮：\(turn.fullName)（\(formatRelative(turn.finishedAt, now: now))）", turn.channel, turn.t3ThreadId, turn.t3EnvironmentId)
        }
        if let last = currentState?.lastCall, let fin = last.finishedAt, priorityMap[last.channel] != nil {
            return ("当前空闲 · 上次：\(last.fullName)（\(formatRelative(fin, now: now))）", last.channel, last.t3ThreadId, last.t3EnvironmentId)
        }
        return ("当前空闲 · 等待首次工具调用", "idle", nil, nil)
    }

    private func formatRelative(_ ts: Double, now: Double) -> String {
        let diff = max(0, Int(now - ts))
        if diff < 5 { return "刚刚" }
        if diff < 60 { return "\(diff)秒前" }
        if diff < 3600 { return "\(diff / 60)分钟前" }
        return "\(diff / 3600)小时前"
    }

    private func formatClock(_ ts: Double) -> String {
        let df = DateFormatter()
        df.dateFormat = "HH:mm:ss"
        return df.string(from: Date(timeIntervalSince1970: ts))
    }

    private func formatDuration(_ ms: Int?) -> String {
        guard let ms = ms else { return "" }
        if ms < 1000 { return "\(ms)ms" }
        let sec = Double(ms) / 1000.0
        if sec < 60 { return String(format: "%.1fs", sec) }
        return String(format: "%dm%02ds", Int(sec) / 60, Int(sec) % 60)
    }

    // MARK: - Fallback NSMenuDelegate (Non-Notched / Fullscreen Mode)

    func menuWillOpen(_ menu: NSMenu) {
        reloadStateAndUpdateUI()
        menu.removeAllItems()

        let now = Date().timeIntervalSince1970
        let active = mergedActiveCalls(from: currentState, now: now)
        let hookTurns = validActiveTurns(from: currentState, now: now)
        let turns = Self.mergeHookAndSQLiteTurns(hookTurns: hookTurns, sqliteSnapshot: cachedT3Snapshot, now: now)

        if !active.isEmpty {
            let titleItem = NSMenuItem(title: "正在执行工具（\(active.count)）", action: nil, keyEquivalent: "")
            titleItem.isEnabled = false
            menu.addItem(titleItem)

            for call in active {
                let elapsed = max(0, Int(now - call.startedAt))
                let text = "\(call.fullName) · \(truncate(call.detail, maxLen: 24))  (\(elapsed)s)"
                let item = NSMenuItem(title: text, action: nil, keyEquivalent: "")
                item.image = dotImage(channel: call.channel, active: true, size: 11)
                item.isEnabled = false
                menu.addItem(item)
            }
        } else if !turns.isEmpty {
            let titleItem = NSMenuItem(title: "正在推理响应（\(turns.count)）", action: nil, keyEquivalent: "")
            titleItem.isEnabled = false
            menu.addItem(titleItem)

            for turn in turns {
                let elapsed = max(0, Int(now - turn.startedAt))
                let detail = (turn.detail ?? "").isEmpty ? "响应中" : (turn.detail ?? "")
                let text = "\(turn.fullName) · \(truncate(detail, maxLen: 24))  (\(elapsed)s)"
                let item = NSMenuItem(title: text, action: nil, keyEquivalent: "")
                item.image = dotImage(channel: turn.channel, active: true, size: 11)
                item.isEnabled = false
                menu.addItem(item)
            }
        } else {
            let (statusText, dotChannel, _, _) = idleSummaryLine(now: now)
            let item = NSMenuItem(title: statusText, action: nil, keyEquivalent: "")
            item.image = dotImage(channel: dotChannel, active: false, size: 11)
            item.isEnabled = false
            menu.addItem(item)
        }

        menu.addItem(.separator())

        let history = Array((currentState?.history ?? []).filter { priorityMap[$0.channel] != nil }.prefix(10))
        if history.isEmpty {
            let empty = NSMenuItem(title: "暂无调用记录", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            menu.addItem(empty)
        } else {
            let hTitle = NSMenuItem(title: "最近通道调用", action: nil, keyEquivalent: "")
            hTitle.isEnabled = false
            menu.addItem(hTitle)

            for entry in history {
                let clock = entry.finishedAt.map(formatClock) ?? "--:--:--"
                let dur = formatDuration(entry.durationMs)
                let errMark = (entry.status == "error") ? " ✗" : ""
                let detailStr = truncate(entry.detail, maxLen: 22)
                let line = "\(clock)  \(entry.label) · \(detailStr)\(dur.isEmpty ? "" : "  (\(dur))")\(errMark)"
                let item = NSMenuItem(title: line, action: nil, keyEquivalent: "")
                item.image = dotImage(channel: entry.channel, active: false, size: 10)
                item.isEnabled = false
                menu.addItem(item)
            }
        }

        menu.addItem(.separator())

        let legendItem = NSMenuItem(title: "通道色标说明", action: nil, keyEquivalent: "")
        let legendMenu = NSMenu()
        for (ch, desc) in [
            ("gemini_app", "紫色 — Gemini App（G 槽 / MCP）"),
            ("2api", "蓝色 — gemini-app2api（轻量 MCP）"),
            ("t3_delegate", "橙色 — T3 Code 派发（delegate_task）"),
            ("t3_main", "绿色 — T3 主会话（本机工具/读写）")
        ] {
            let li = NSMenuItem(title: desc, action: nil, keyEquivalent: "")
            li.image = dotImage(channel: ch, active: false, size: 10)
            li.isEnabled = false
            legendMenu.addItem(li)
        }
        legendItem.submenu = legendMenu
        menu.addItem(legendItem)

        let clearItem = NSMenuItem(title: "清空历史记录", action: #selector(clearHistory), keyEquivalent: "")
        clearItem.target = self
        menu.addItem(clearItem)

        let openItem = NSMenuItem(title: "在访达中显示状态文件", action: #selector(revealStateFile), keyEquivalent: "")
        openItem.target = self
        menu.addItem(openItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "退出 AI 通道监控", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
    }

    func menuDidClose(_ menu: NSMenu) {}

    @objc private func clearHistory() {
        let empty = """
        {
          "updatedAt": \(Date().timeIntervalSince1970),
          "activeCalls": {},
          "activeTurns": {},
          "turnChannels": {},
          "lastCall": null,
          "lastTurnChannel": null,
          "history": []
        }
        """
        try? empty.write(to: stateFile, atomically: true, encoding: .utf8)
        reloadStateAndUpdateUI()
    }

    @objc private func revealStateFile() {
        if FileManager.default.fileExists(atPath: stateFile.path) {
            NSWorkspace.shared.activateFileViewerSelecting([stateFile])
        } else {
            NSWorkspace.shared.open(stateDir)
        }
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = ChannelMonitorApp()
app.delegate = delegate
app.run()