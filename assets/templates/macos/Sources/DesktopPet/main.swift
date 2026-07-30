import AppKit
import QuartzCore

private struct ActionSpec: Decodable {
    let id: String
    let title: String
    let role: String
    let frameDuration: TimeInterval
    let loops: Bool
    let showInMenu: Bool
}

private struct WindowSpec: Decodable {
    let width: CGFloat
    let height: CGFloat
}

private struct DesktopPetConfig: Decodable {
    let displayName: String
    let menuIcon: String
    let characterFile: String
    let startupPhrase: String
    let phrases: [String]
    let window: WindowSpec
    let defaultSize: String
    let defaultMischiefLevel: String
    let enabledScripts: [String]
    let actions: [ActionSpec]

    static let shared: DesktopPetConfig = {
        guard
            let url = Bundle.main.url(
                forResource: "pet-config",
                withExtension: "json"
            ),
            let data = try? Data(contentsOf: url),
            let config = try? JSONDecoder().decode(DesktopPetConfig.self, from: data)
        else {
            fatalError("Unable to load Resources/pet-config.json")
        }
        return config
    }()

    func action(for pose: PetPose) -> ActionSpec? {
        actions.first { $0.role == pose.rawValue }
            ?? actions.first { $0.role == PetPose.idle.rawValue }
    }
}

private enum PetSize: String, CaseIterable {
    case small
    case normal
    case large

    var windowSize: NSSize {
        let base = DesktopPetConfig.shared.window
        switch self {
        case .small:
            return NSSize(width: base.width * 0.79, height: base.height * 0.79)
        case .normal:
            return NSSize(width: base.width, height: base.height)
        case .large:
            return NSSize(width: base.width * 1.25, height: base.height * 1.25)
        }
    }

    var title: String {
        switch self {
        case .small: return "小小只"
        case .normal: return "刚刚好"
        case .large: return "大大只"
        }
    }
}

private enum PetPose: String, CaseIterable {
    case idle
    case run
    case sneak
    case crawl
    case pounce
    case sleep
    case custom

    var title: String {
        DesktopPetConfig.shared.action(for: self)?.title ?? rawValue
    }

    var frameDuration: TimeInterval {
        DesktopPetConfig.shared.action(for: self)?.frameDuration ?? 0.16
    }
}

private enum MischiefLevel: String, CaseIterable {
    case gentle
    case playful
    case wild

    var title: String {
        switch self {
        case .gentle: return "乖巧"
        case .playful: return "调皮"
        case .wild: return "疯狂"
        }
    }

    var nextDelay: TimeInterval {
        switch self {
        case .gentle: return Double.random(in: 22...38)
        case .playful: return Double.random(in: 10...20)
        case .wild: return Double.random(in: 5...10)
        }
    }
}

private enum ScriptKind: String, CaseIterable {
    case edgePeek
    case mouseHunt
    case construction
    case iconHeist
    case snackSpill
    case windowSit
    case windowHide
    case screenSmudge
    case nap
    case boss

    var title: String {
        switch self {
        case .edgePeek: return "屏幕边缘探头"
        case .mouseHunt: return "追鼠标失败"
        case .construction: return "桌面施工队"
        case .iconHeist: return "偷文件图标"
        case .snackSpill: return "撒了一地零食"
        case .windowSit: return "坐在窗口上"
        case .windowHide: return "窗口后捉迷藏"
        case .screenSmudge: return "屏幕越擦越花"
        case .nap: return "装睡碰瓷"
        case .boss: return "桌宠 Boss 战"
        }
    }
}

private enum PropMode: Equatable {
    case none
    case construction
    case zzz
    case boss(Int)
    case confetti
    case stolenFile
    case snackBag
    case cleaningCloth
}

private enum SceneMode: Equatable {
    case none
    case crumbs
    case smudges
}

private protocol PetViewDelegate: AnyObject {
    func petViewDidClick(_ petView: PetView, clickCount: Int)
    func petViewDidBeginDragging(_ petView: PetView)
    func petViewDidEndDragging(_ petView: PetView)
    func petViewDidRequestMenu(_ petView: PetView, event: NSEvent)
}

private final class SpeechBubbleView: NSView {
    private let label = NSTextField(labelWithString: "")

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.white.withAlphaComponent(0.95).cgColor
        layer?.cornerRadius = 16
        layer?.borderWidth = 1
        layer?.borderColor = NSColor.black.withAlphaComponent(0.12).cgColor
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.18
        layer?.shadowRadius = 6
        layer?.shadowOffset = CGSize(width: 0, height: -2)

        label.alignment = .center
        label.font = .systemFont(ofSize: 15, weight: .semibold)
        label.textColor = NSColor(calibratedRed: 0.13, green: 0.13, blue: 0.15, alpha: 1)
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)

        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            label.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])

        alphaValue = 0
        isHidden = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show(_ text: String) {
        label.stringValue = text
        isHidden = false
        layer?.removeAllAnimations()

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.16
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            animator().alphaValue = 1
        }
    }

    func hide() {
        guard !isHidden else { return }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.25
            animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            self?.isHidden = true
        })
    }
}

private final class PropOverlayView: NSView {
    var mode: PropMode = .none {
        didSet {
            needsDisplay = true
        }
    }

    override var isFlipped: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        switch mode {
        case .none:
            break
        case .construction:
            drawConstruction()
        case .zzz:
            drawZZZ()
        case .boss(let hits):
            drawBoss(hits: hits)
        case .confetti:
            drawConfetti()
        case .stolenFile:
            drawStolenFile()
        case .snackBag:
            drawSnackBag()
        case .cleaningCloth:
            drawCleaningCloth()
        }
    }

    private func drawConstruction() {
        let colors: [NSColor] = [
            .systemYellow, .systemOrange, .systemGreen, .systemBlue, .systemPink
        ]
        let blockWidth = max(18, bounds.width / 10)
        for index in 0..<5 {
            let x = bounds.midX + CGFloat(index - 2) * (blockWidth * 0.86)
            let height = CGFloat(18 + (index % 3) * 9)
            let rect = NSRect(
                x: x - blockWidth / 2,
                y: 8,
                width: blockWidth,
                height: height
            )
            colors[index].setFill()
            NSBezierPath(roundedRect: rect, xRadius: 4, yRadius: 4).fill()
            NSColor.white.withAlphaComponent(0.5).setStroke()
            NSBezierPath(roundedRect: rect.insetBy(dx: 2, dy: 2), xRadius: 3, yRadius: 3).stroke()
        }

        let signRect = NSRect(x: bounds.midX - 52, y: 48, width: 104, height: 30)
        NSColor(calibratedRed: 1, green: 0.80, blue: 0.08, alpha: 0.96).setFill()
        NSBezierPath(roundedRect: signRect, xRadius: 8, yRadius: 8).fill()
        drawText(
            "🚧 施工中",
            in: signRect,
            font: .systemFont(ofSize: 14, weight: .bold),
            color: .black
        )
    }

    private func drawZZZ() {
        let baseX = bounds.maxX - 72
        let baseY = bounds.maxY * 0.58
        for index in 0..<3 {
            let size = CGFloat(17 + index * 6)
            let rect = NSRect(
                x: baseX + CGFloat(index * 14),
                y: baseY + CGFloat(index * 24),
                width: 34,
                height: 34
            )
            drawText(
                "Z",
                in: rect,
                font: .systemFont(ofSize: size, weight: .bold),
                color: NSColor.systemBlue.withAlphaComponent(0.85)
            )
        }
    }

    private func drawBoss(hits: Int) {
        let ringRect = bounds.insetBy(dx: 10, dy: 58)
        NSColor.systemRed.withAlphaComponent(0.22).setFill()
        NSBezierPath(ovalIn: ringRect).fill()
        NSColor.systemOrange.withAlphaComponent(0.8).setStroke()
        let ring = NSBezierPath(ovalIn: ringRect.insetBy(dx: 4, dy: 4))
        ring.lineWidth = 4
        ring.stroke()

        let badgeRect = NSRect(x: bounds.midX - 58, y: bounds.maxY - 88, width: 116, height: 32)
        NSColor.systemRed.withAlphaComponent(0.94).setFill()
        NSBezierPath(roundedRect: badgeRect, xRadius: 12, yRadius: 12).fill()
        drawText(
            "BOSS 还剩 \(hits) 格",
            in: badgeRect,
            font: .systemFont(ofSize: 14, weight: .bold),
            color: .white
        )
    }

    private func drawConfetti() {
        let colors: [NSColor] = [
            .systemPink, .systemYellow, .systemGreen, .systemBlue, .systemOrange
        ]
        for index in 0..<28 {
            let x = CGFloat((index * 47) % 257) / 257 * bounds.width
            let y = CGFloat((index * 83) % 211) / 211 * bounds.height
            let rect = NSRect(x: x, y: y, width: 7, height: 12)
            colors[index % colors.count].setFill()
            let piece = NSBezierPath(roundedRect: rect, xRadius: 2, yRadius: 2)
            let transform = AffineTransform(
                translationByX: rect.midX,
                byY: rect.midY
            )
            var rotated = transform
            rotated.rotate(byDegrees: CGFloat((index * 31) % 90))
            rotated.translate(x: -rect.midX, y: -rect.midY)
            piece.transform(using: rotated)
            piece.fill()
        }
    }

    private func drawStolenFile() {
        let folderRect = NSRect(
            x: bounds.midX + 28,
            y: bounds.height * 0.22,
            width: 68,
            height: 54
        )
        let tabRect = NSRect(
            x: folderRect.minX + 6,
            y: folderRect.maxY - 4,
            width: 28,
            height: 12
        )

        NSColor.systemBlue.withAlphaComponent(0.96).setFill()
        NSBezierPath(roundedRect: tabRect, xRadius: 4, yRadius: 4).fill()
        NSColor(calibratedRed: 0.18, green: 0.58, blue: 0.96, alpha: 0.98).setFill()
        NSBezierPath(roundedRect: folderRect, xRadius: 9, yRadius: 9).fill()

        let pageRect = NSRect(
            x: folderRect.minX - 26,
            y: folderRect.minY + 8,
            width: 38,
            height: 48
        )
        NSColor.white.withAlphaComponent(0.96).setFill()
        NSBezierPath(roundedRect: pageRect, xRadius: 5, yRadius: 5).fill()
        NSColor.systemGray.withAlphaComponent(0.5).setStroke()
        for row in 0..<3 {
            let line = NSBezierPath()
            let y = pageRect.maxY - 14 - CGFloat(row * 9)
            line.move(to: NSPoint(x: pageRect.minX + 7, y: y))
            line.line(to: NSPoint(x: pageRect.maxX - 7, y: y))
            line.lineWidth = 2
            line.stroke()
        }

        drawText(
            "借走啦",
            in: NSRect(x: folderRect.minX - 10, y: folderRect.minY - 24, width: 96, height: 22),
            font: .systemFont(ofSize: 13, weight: .bold),
            color: .systemBlue
        )
    }

    private func drawSnackBag() {
        let bagRect = NSRect(
            x: bounds.midX + 32,
            y: bounds.height * 0.18,
            width: 58,
            height: 72
        )
        NSColor.systemOrange.withAlphaComponent(0.96).setFill()
        NSBezierPath(roundedRect: bagRect, xRadius: 10, yRadius: 10).fill()
        NSColor.systemYellow.withAlphaComponent(0.94).setFill()
        NSBezierPath(
            roundedRect: bagRect.insetBy(dx: 8, dy: 18),
            xRadius: 8,
            yRadius: 8
        ).fill()
        drawText(
            "🍪",
            in: bagRect,
            font: .systemFont(ofSize: 26),
            color: .black
        )
    }

    private func drawCleaningCloth() {
        let clothRect = NSRect(
            x: bounds.midX + 26,
            y: bounds.height * 0.23,
            width: 72,
            height: 52
        )
        NSColor.systemTeal.withAlphaComponent(0.88).setFill()
        let cloth = NSBezierPath(roundedRect: clothRect, xRadius: 12, yRadius: 12)
        cloth.fill()
        NSColor.white.withAlphaComponent(0.55).setStroke()
        cloth.lineWidth = 3
        cloth.stroke()
        drawText(
            "擦擦",
            in: clothRect,
            font: .systemFont(ofSize: 15, weight: .bold),
            color: .white
        )
    }

    private func drawText(
        _ text: String,
        in rect: NSRect,
        font: NSFont,
        color: NSColor
    ) {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: style
        ]
        let size = (text as NSString).size(withAttributes: attributes)
        let drawRect = NSRect(
            x: rect.minX,
            y: rect.midY - size.height / 2,
            width: rect.width,
            height: size.height
        )
        (text as NSString).draw(in: drawRect, withAttributes: attributes)
    }
}

private final class SceneOverlayView: NSView {
    var mode: SceneMode = .none {
        didSet {
            needsDisplay = true
        }
    }

    override var isFlipped: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        switch mode {
        case .none:
            break
        case .crumbs:
            drawCrumbs()
        case .smudges:
            drawSmudges()
        }
    }

    private func drawCrumbs() {
        let cookieColor = NSColor(
            calibratedRed: 0.72,
            green: 0.42,
            blue: 0.17,
            alpha: 0.96
        )
        let chipColor = NSColor(
            calibratedRed: 0.20,
            green: 0.11,
            blue: 0.06,
            alpha: 0.90
        )

        for index in 0..<17 {
            let x = bounds.width * (0.08 + CGFloat((index * 43) % 89) / 100)
            let y = bounds.height * (0.04 + CGFloat((index * 17) % 31) / 100)
            let radius = CGFloat(8 + (index % 4) * 3)
            let cookieRect = NSRect(
                x: x - radius,
                y: y - radius,
                width: radius * 2,
                height: radius * 2
            )
            cookieColor.setFill()
            NSBezierPath(ovalIn: cookieRect).fill()

            for chip in 0..<3 {
                let dx = CGFloat((chip * 7 + index * 3) % 11) - 5
                let dy = CGFloat((chip * 5 + index * 2) % 9) - 4
                chipColor.setFill()
                NSBezierPath(
                    ovalIn: NSRect(
                        x: cookieRect.midX + dx,
                        y: cookieRect.midY + dy,
                        width: 3,
                        height: 3
                    )
                ).fill()
            }
        }

        NSColor.systemOrange.withAlphaComponent(0.88).setFill()
        for index in 0..<30 {
            let x = bounds.width * (0.04 + CGFloat((index * 29) % 94) / 100)
            let y = bounds.height * (0.03 + CGFloat((index * 13) % 25) / 100)
            let size = CGFloat(3 + index % 4)
            NSBezierPath(
                ovalIn: NSRect(x: x, y: y, width: size, height: size)
            ).fill()
        }
    }

    private func drawSmudges() {
        let positions = [
            NSPoint(x: bounds.width * 0.18, y: bounds.height * 0.68),
            NSPoint(x: bounds.width * 0.46, y: bounds.height * 0.38),
            NSPoint(x: bounds.width * 0.78, y: bounds.height * 0.62)
        ]
        let scales: [CGFloat] = [1.0, 0.82, 1.12]
        for (index, point) in positions.enumerated() {
            drawHandprint(at: point, scale: scales[index])
        }

        let streaks = [
            NSRect(x: bounds.width * 0.08, y: bounds.height * 0.21, width: bounds.width * 0.34, height: 54),
            NSRect(x: bounds.width * 0.52, y: bounds.height * 0.76, width: bounds.width * 0.32, height: 44)
        ]
        for streakRect in streaks {
            NSColor.white.withAlphaComponent(0.10).setFill()
            NSBezierPath(
                roundedRect: streakRect,
                xRadius: streakRect.height / 2,
                yRadius: streakRect.height / 2
            ).fill()
            NSColor.black.withAlphaComponent(0.055).setStroke()
            let outline = NSBezierPath(
                roundedRect: streakRect.insetBy(dx: 3, dy: 3),
                xRadius: streakRect.height / 2,
                yRadius: streakRect.height / 2
            )
            outline.lineWidth = 3
            outline.stroke()
        }
    }

    private func drawHandprint(at point: NSPoint, scale: CGFloat) {
        let shadowColor = NSColor.black.withAlphaComponent(0.10)
        let shineColor = NSColor.white.withAlphaComponent(0.14)
        let palmRect = NSRect(
            x: point.x - 34 * scale,
            y: point.y - 42 * scale,
            width: 68 * scale,
            height: 82 * scale
        )
        shadowColor.setFill()
        NSBezierPath(ovalIn: palmRect).fill()
        shineColor.setStroke()
        let palmOutline = NSBezierPath(ovalIn: palmRect.insetBy(dx: 3, dy: 3))
        palmOutline.lineWidth = 3
        palmOutline.stroke()

        let fingerOffsets: [(CGFloat, CGFloat, CGFloat)] = [
            (-35, 34, 48),
            (-18, 50, 64),
            (0, 56, 70),
            (19, 48, 62),
            (36, 30, 48)
        ]
        for (xOffset, yOffset, height) in fingerOffsets {
            let fingerRect = NSRect(
                x: point.x + xOffset * scale - 8 * scale,
                y: point.y + yOffset * scale,
                width: 16 * scale,
                height: height * scale
            )
            shadowColor.setFill()
            NSBezierPath(
                roundedRect: fingerRect,
                xRadius: 8 * scale,
                yRadius: 8 * scale
            ).fill()
        }
    }
}

private final class SceneOverlayController {
    private var window: NSWindow?
    private var overlayView: SceneOverlayView?

    func show(_ mode: SceneMode, on screen: NSScreen) {
        let overlayWindow: NSWindow
        let view: SceneOverlayView

        if let window, let overlayView {
            overlayWindow = window
            view = overlayView
            overlayWindow.setFrame(screen.frame, display: true)
        } else {
            overlayWindow = NSWindow(
                contentRect: screen.frame,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            overlayWindow.backgroundColor = .clear
            overlayWindow.isOpaque = false
            overlayWindow.hasShadow = false
            overlayWindow.ignoresMouseEvents = true
            overlayWindow.level = NSWindow.Level(
                rawValue: NSWindow.Level.floating.rawValue - 1
            )
            overlayWindow.collectionBehavior = [
                .canJoinAllSpaces,
                .fullScreenAuxiliary,
                .ignoresCycle
            ]
            overlayWindow.isReleasedWhenClosed = false

            view = SceneOverlayView(frame: NSRect(origin: .zero, size: screen.frame.size))
            overlayWindow.contentView = view
            window = overlayWindow
            overlayView = view
        }

        view.mode = mode
        view.setAccessibilityElement(true)
        view.setAccessibilityRole(.image)
        switch mode {
        case .none:
            view.setAccessibilityLabel("桌面场景已清理")
        case .crumbs:
            view.setAccessibilityLabel("桌面场景：零食和饼干碎屑")
        case .smudges:
            view.setAccessibilityLabel("桌面场景：半透明手印和擦拭痕迹")
        }
        overlayWindow.orderFrontRegardless()
    }

    func clear() {
        overlayView?.mode = .none
        window?.orderOut(nil)
    }
}

private final class SpriteContainerView: NSView {
    let imageViews = [NSImageView(), NSImageView()]
    private var isFacingRight = true

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = false

        for imageView in imageViews {
            imageView.imageScaling = .scaleProportionallyUpOrDown
            imageView.imageAlignment = .alignBottom
            imageView.wantsLayer = true
            addSubview(imageView)
        }
        imageViews[1].alphaValue = 0
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        for imageView in imageViews {
            imageView.frame = bounds
        }
    }

    func setFacingRight(_ facingRight: Bool, animated: Bool = true) {
        guard facingRight != isFacingRight else { return }
        isFacingRight = facingRight
        let transform = CATransform3DMakeScale(facingRight ? 1 : -1, 1, 1)

        if animated {
            let turn = CABasicAnimation(keyPath: "transform")
            turn.fromValue = layer?.presentation()?.transform ?? layer?.transform
            turn.toValue = transform
            turn.duration = 0.12
            turn.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            layer?.add(turn, forKey: "turn")
        }
        layer?.transform = transform
    }
}

private final class PetView: NSView {
    weak var delegate: PetViewDelegate?

    private let spriteContainer = SpriteContainerView(frame: .zero)
    private let propsView = PropOverlayView(frame: .zero)
    private let bubbleView = SpeechBubbleView(frame: .zero)
    private var frameSets: [String: [NSImage]] = [:]
    private(set) var currentPose: PetPose = .idle
    private var currentActionID = ""
    private var currentAction: ActionSpec?
    private var currentFrameIndex = 0
    private var frameTimer: Timer?
    private var bubbleWorkItem: DispatchWorkItem?
    private var dragStartMouse = NSPoint.zero
    private var dragStartWindow = NSPoint.zero
    private var hasDragged = false
    private var reportedDragging = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor

        addSubview(spriteContainer)
        addSubview(propsView)
        addSubview(bubbleView)
        loadImages()
        layoutPetSubviews()
        showFrame(index: 0)
        restartFrameTimer()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var acceptsFirstResponder: Bool { true }

    override func layout() {
        super.layout()
        layoutPetSubviews()
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        bounds.contains(point) ? self : nil
    }

    private func layoutPetSubviews() {
        let bubbleWidth = min(250, max(178, bounds.width - 24))
        let spriteFrame = NSRect(
            x: 2,
            y: 0,
            width: max(1, bounds.width - 4),
            height: max(1, bounds.height - 42)
        )
        spriteContainer.frame = spriteFrame
        propsView.frame = bounds
        bubbleView.frame = NSRect(
            x: (bounds.width - bubbleWidth) / 2,
            y: bounds.height - 46,
            width: bubbleWidth,
            height: 42
        )
    }

    private func loadImages() {
        let config = DesktopPetConfig.shared
        for action in config.actions {
            var frames: [NSImage] = []
            for index in 1...240 {
                let resourceName = String(format: "frame-%02d", index)
                guard let url = Bundle.main.url(
                    forResource: resourceName,
                    withExtension: "png",
                    subdirectory: "Actions/Animated/\(action.id)"
                ) else {
                    break
                }
                if let image = NSImage(contentsOf: url) {
                    frames.append(image)
                }
            }

            if frames.isEmpty {
                let fallbackURL = Bundle.main.url(
                    forResource: action.id,
                    withExtension: "png",
                    subdirectory: "Actions"
                )
                if let fallbackURL, let image = NSImage(contentsOf: fallbackURL) {
                    frames = [image]
                }
            }

            if !frames.isEmpty {
                frameSets[action.id] = frames
            }
        }

        if let idle = config.action(for: .idle),
           frameSets[idle.id] == nil,
           let fallback = Bundle.main.url(
               forResource: (config.characterFile as NSString).deletingPathExtension,
               withExtension: (config.characterFile as NSString).pathExtension
           ),
           let image = NSImage(contentsOf: fallback) {
            frameSets[idle.id] = [image]
        }

        if let idle = config.action(for: .idle) {
            currentAction = idle
            currentActionID = idle.id
            currentPose = .idle
        }
    }

    func setPose(_ pose: PetPose, animated: Bool = true) {
        guard let action = DesktopPetConfig.shared.action(for: pose) else { return }
        setAction(action.id, animated: animated)
    }

    func setAction(_ actionID: String, animated: Bool = true) {
        guard
            let action = DesktopPetConfig.shared.actions.first(where: { $0.id == actionID }),
            frameSets[action.id] != nil
        else { return }
        guard action.id != currentActionID else { return }

        let imageView = spriteContainer.imageViews[0]
        imageView.layer?.removeAnimation(forKey: "poseFade")
        if animated {
            let transition = CATransition()
            transition.type = .fade
            transition.duration = 0.18
            transition.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            imageView.layer?.add(transition, forKey: "poseFade")
        }
        currentPose = PetPose(rawValue: action.role) ?? .custom
        currentAction = action
        currentActionID = action.id
        currentFrameIndex = 0
        showFrame(index: 0)
        restartFrameTimer()
    }

    func setFacingRight(_ facingRight: Bool, animated: Bool = true) {
        spriteContainer.setFacingRight(facingRight, animated: animated)
    }

    private func showFrame(index: Int) {
        guard let frames = frameSets[currentActionID], !frames.isEmpty else { return }
        currentFrameIndex = index % frames.count
        spriteContainer.imageViews[0].image = frames[currentFrameIndex]
        spriteContainer.imageViews[0].alphaValue = 1
        spriteContainer.imageViews[1].alphaValue = 0
        spriteContainer.setAccessibilityLabel(
            "逐帧动画：\(currentAction?.title ?? currentPose.title)，第 \(currentFrameIndex + 1)/\(frames.count) 帧"
        )
    }

    private func restartFrameTimer() {
        frameTimer?.invalidate()
        guard
            let action = currentAction,
            let frames = frameSets[action.id],
            frames.count > 1
        else { return }

        let timer = Timer(timeInterval: action.frameDuration, repeats: true) {
            [weak self] _ in
            guard
                let self,
                let activeAction = self.currentAction,
                let activeFrames = self.frameSets[activeAction.id]
            else {
                return
            }
            let nextIndex = self.currentFrameIndex + 1
            if activeAction.loops {
                self.showFrame(index: nextIndex % activeFrames.count)
            } else if nextIndex < activeFrames.count {
                self.showFrame(index: nextIndex)
            } else {
                self.frameTimer?.invalidate()
            }
        }
        frameTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func setProps(_ mode: PropMode) {
        propsView.mode = mode
    }

    func say(_ text: String, duration: TimeInterval = 2.2) {
        bubbleWorkItem?.cancel()
        bubbleView.show(text)

        let work = DispatchWorkItem { [weak self] in
            self?.bubbleView.hide()
        }
        bubbleWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
    }

    func startWalking() {
        guard let layer = spriteContainer.layer else { return }
        guard layer.animation(forKey: "walkHop") == nil else { return }

        let hop = CAKeyframeAnimation(keyPath: "transform.translation.y")
        hop.values = [0, 2.5, 0, 1.5, 0]
        hop.keyTimes = [0, 0.20, 0.48, 0.72, 1]
        hop.duration = currentPose == .crawl ? 0.78 : 0.63
        hop.repeatCount = .greatestFiniteMagnitude
        hop.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        layer.add(hop, forKey: "walkHop")

        let tilt = CAKeyframeAnimation(keyPath: "transform.rotation.z")
        tilt.values = [-0.006, 0.006, -0.006]
        tilt.duration = currentPose == .crawl ? 0.78 : 0.63
        tilt.repeatCount = .greatestFiniteMagnitude
        layer.add(tilt, forKey: "walkTilt")
    }

    func stopWalking() {
        spriteContainer.layer?.removeAnimation(forKey: "walkHop")
        spriteContainer.layer?.removeAnimation(forKey: "walkTilt")
    }

    func wiggle() {
        guard let layer = spriteContainer.layer else { return }
        layer.removeAnimation(forKey: "walkTilt")
        layer.removeAnimation(forKey: "wiggle")

        let animation = CAKeyframeAnimation(keyPath: "transform.rotation.z")
        animation.values = [0, -0.075, 0.075, -0.045, 0.045, 0]
        animation.keyTimes = [0, 0.17, 0.36, 0.55, 0.74, 1]
        animation.duration = 0.62
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        layer.add(animation, forKey: "wiggle")
    }

    func bounce(height: CGFloat = 18) {
        guard let layer = spriteContainer.layer else { return }
        layer.removeAnimation(forKey: "walkHop")
        layer.removeAnimation(forKey: "bounce")

        let animation = CAKeyframeAnimation(keyPath: "transform.translation.y")
        animation.values = [0, height, 0, height * 0.38, 0]
        animation.keyTimes = [0, 0.30, 0.56, 0.78, 1]
        animation.duration = 0.58
        animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer.add(animation, forKey: "bounce")
    }

    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        dragStartMouse = NSEvent.mouseLocation
        dragStartWindow = window.frame.origin
        hasDragged = false
        reportedDragging = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard let window else { return }
        let current = NSEvent.mouseLocation
        let delta = NSPoint(
            x: current.x - dragStartMouse.x,
            y: current.y - dragStartMouse.y
        )
        hasDragged = hasDragged || hypot(delta.x, delta.y) > 4
        if hasDragged && !reportedDragging {
            reportedDragging = true
            delegate?.petViewDidBeginDragging(self)
        }
        window.setFrameOrigin(NSPoint(
            x: dragStartWindow.x + delta.x,
            y: dragStartWindow.y + delta.y
        ))
    }

    override func mouseUp(with event: NSEvent) {
        if !hasDragged {
            delegate?.petViewDidClick(self, clickCount: max(1, event.clickCount))
        }
        if reportedDragging {
            delegate?.petViewDidEndDragging(self)
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        delegate?.petViewDidRequestMenu(self, event: event)
    }
}

private final class PetPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

private struct FrontWindowInfo {
    let number: Int
    let frame: NSRect
    let screen: NSScreen
}

private final class PetController: NSObject, PetViewDelegate, NSMenuDelegate {
    private let config = DesktopPetConfig.shared
    private var phrases: [String] { config.phrases }

    private var panel: PetPanel!
    private var petView: PetView!
    private var statusItem: NSStatusItem!
    private var movementTimer: Timer?
    private var pauseMenuItem: NSMenuItem!
    private let sceneOverlay = SceneOverlayController()

    private var lastTick = Date()
    private var nextMischiefAt = Date().addingTimeInterval(5)
    private var horizontalSpeed: CGFloat = -68
    private var verticalSpeed: CGFloat = 0
    private var poseLockUntil = Date.distantPast
    private var isPaused = false
    private var isDragging = false
    private var isMenuOpen = false
    private var activeScript: ScriptKind?
    private var previousScript: ScriptKind?
    private var sequenceToken = 0
    private var bossHits = 0
    private var bossOriginalSize: NSSize?
    private var scriptOriginalSize: NSSize?
    private var sceneClickCount = 0

    private var currentSize: PetSize
    private var mischiefLevel: MischiefLevel

    override init() {
        let defaults = UserDefaults.standard
        currentSize = PetSize(
            rawValue: defaults.string(forKey: "petSize")
                ?? DesktopPetConfig.shared.defaultSize
        ) ?? .normal
        mischiefLevel = MischiefLevel(
            rawValue: defaults.string(forKey: "mischiefLevel")
                ?? DesktopPetConfig.shared.defaultMischiefLevel
        ) ?? .playful
        super.init()
    }

    func start() {
        createPanel()
        createStatusItem()
        startMovement()
        enterRoam()

        petView.say(config.startupPhrase, duration: 3.0)
        petView.bounce(height: 22)

        let requestedAction = CommandLine.arguments
            .first { $0.hasPrefix("--action=") }
            .map { String($0.dropFirst("--action=".count)) }
        let requestedPose = CommandLine.arguments
            .first { $0.hasPrefix("--pose=") }
            .flatMap { argument in
                PetPose(rawValue: String(argument.dropFirst("--pose=".count)))
            }
        let requestedScript = CommandLine.arguments
            .first { $0.hasPrefix("--script=") }
            .flatMap { argument in
                ScriptKind(rawValue: String(argument.dropFirst("--script=".count)))
            }
        if let requestedAction,
           config.actions.contains(where: { $0.id == requestedAction }) {
            poseLockUntil = .distantFuture
            petView.setAction(requestedAction)
            nextMischiefAt = .distantFuture
            let title = config.actions.first { $0.id == requestedAction }?.title
                ?? requestedAction
            petView.say("动作预览：\(title)", duration: 2.4)
        } else if let requestedPose {
            poseLockUntil = .distantFuture
            petView.setPose(requestedPose)
            if [.run, .sneak, .crawl].contains(requestedPose) {
                petView.startWalking()
            }
            nextMischiefAt = .distantFuture
            petView.say("逐帧动作预览：\(requestedPose.title)", duration: 2.4)
        } else if let requestedScript {
            startScript(requestedScript)
        } else if config.enabledScripts.contains(ScriptKind.edgePeek.rawValue) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.2) { [weak self] in
                guard let self, self.activeScript == nil, !self.isPaused else { return }
                self.startScript(.edgePeek)
            }
        }
    }

    private func createPanel() {
        let size = currentSize.windowSize
        let screen = screenContainingMouse() ?? NSScreen.main
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1200, height: 800)
        let origin = NSPoint(
            x: visible.maxX - size.width - 36,
            y: visible.minY
        )

        panel = PetPanel(
            contentRect: NSRect(origin: origin, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = false
        panel.collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary,
            .ignoresCycle
        ]
        panel.isReleasedWhenClosed = false

        petView = PetView(frame: NSRect(origin: .zero, size: size))
        petView.delegate = self
        panel.contentView = petView
        panel.orderFrontRegardless()
    }

    private func createStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.title = config.menuIcon
            button.toolTip = config.displayName
        }

        let menu = NSMenu()
        menu.delegate = self

        let callItem = NSMenuItem(
            title: "叫他过来",
            action: #selector(callPet),
            keyEquivalent: ""
        )
        callItem.target = self
        menu.addItem(callItem)

        pauseMenuItem = NSMenuItem(
            title: "先歇会儿",
            action: #selector(togglePause),
            keyEquivalent: ""
        )
        pauseMenuItem.target = self
        menu.addItem(pauseMenuItem)

        let scriptMenu = NSMenu(title: "立即捣乱")
        for script in ScriptKind.allCases
        where config.enabledScripts.contains(script.rawValue) {
            let item = NSMenuItem(
                title: script.title,
                action: #selector(runScriptFromMenu(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = script.rawValue
            scriptMenu.addItem(item)
        }
        let scriptRoot = NSMenuItem(title: "立即捣乱", action: nil, keyEquivalent: "")
        scriptRoot.submenu = scriptMenu
        menu.addItem(scriptRoot)

        let actionMenu = NSMenu(title: "播放动作")
        for action in config.actions where action.showInMenu {
            let item = NSMenuItem(
                title: action.title,
                action: #selector(runActionFromMenu(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = action.id
            actionMenu.addItem(item)
        }
        let actionRoot = NSMenuItem(title: "播放动作", action: nil, keyEquivalent: "")
        actionRoot.submenu = actionMenu
        menu.addItem(actionRoot)

        menu.addItem(.separator())

        let levelMenu = NSMenu(title: "捣乱程度")
        for level in MischiefLevel.allCases {
            let item = NSMenuItem(
                title: level.title,
                action: #selector(changeMischiefLevel(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = level.rawValue
            item.state = level == mischiefLevel ? .on : .off
            levelMenu.addItem(item)
        }
        let levelRoot = NSMenuItem(title: "捣乱程度", action: nil, keyEquivalent: "")
        levelRoot.submenu = levelMenu
        menu.addItem(levelRoot)

        let sizeMenu = NSMenu(title: "大小")
        for size in PetSize.allCases {
            let item = NSMenuItem(
                title: size.title,
                action: #selector(changeSize(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = size.rawValue
            item.state = size == currentSize ? .on : .off
            sizeMenu.addItem(item)
        }
        let sizeRoot = NSMenuItem(title: "大小", action: nil, keyEquivalent: "")
        sizeRoot.submenu = sizeMenu
        menu.addItem(sizeRoot)

        let resetItem = NSMenuItem(
            title: "回到右下角",
            action: #selector(resetPosition),
            keyEquivalent: ""
        )
        resetItem.target = self
        menu.addItem(resetItem)

        menu.addItem(.separator())

        let aboutItem = NSMenuItem(
            title: "玩法说明",
            action: #selector(showHelp),
            keyEquivalent: ""
        )
        aboutItem.target = self
        menu.addItem(aboutItem)

        let quitItem = NSMenuItem(
            title: "退出\(config.displayName)",
            action: #selector(quit),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    private func startMovement() {
        lastTick = Date()
        movementTimer?.invalidate()
        movementTimer = Timer.scheduledTimer(
            timeInterval: 1.0 / 30.0,
            target: self,
            selector: #selector(tick),
            userInfo: nil,
            repeats: true
        )
        RunLoop.main.add(movementTimer!, forMode: .common)
    }

    @objc private func tick() {
        let now = Date()
        let delta = min(0.08, now.timeIntervalSince(lastTick))
        lastTick = now
        guard !isPaused, !isDragging, !isMenuOpen, panel != nil else { return }

        if activeScript == nil {
            updateRoaming(delta: delta)
            if now >= nextMischiefAt {
                if NSEvent.pressedMouseButtons == 0 {
                    startRandomScript()
                } else {
                    nextMischiefAt = now.addingTimeInterval(3)
                }
            }
        }
    }

    private func updateRoaming(delta: TimeInterval) {
        let screen = screenContaining(panel.frame) ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { return }

        if Date() >= poseLockUntil {
            petView.setPose(.run)
            petView.startWalking()
        }

        var origin = panel.frame.origin
        origin.x += horizontalSpeed * delta

        let floorY = visible.minY
        if origin.y > floorY || verticalSpeed > 0 {
            verticalSpeed -= 720 * delta
            origin.y += verticalSpeed * delta
            if origin.y <= floorY {
                origin.y = floorY
                verticalSpeed = 0
            }
        } else {
            origin.y = floorY
        }

        if origin.x <= visible.minX {
            origin.x = visible.minX
            horizontalSpeed = abs(horizontalSpeed)
            petView.wiggle()
        } else if origin.x + panel.frame.width >= visible.maxX {
            origin.x = visible.maxX - panel.frame.width
            horizontalSpeed = -abs(horizontalSpeed)
            petView.wiggle()
        }

        petView.setFacingRight(horizontalSpeed >= 0)
        panel.setFrameOrigin(origin)
    }

    private func startRandomScript() {
        var choices: [ScriptKind]
        switch mischiefLevel {
        case .gentle:
            choices = [.edgePeek, .windowSit, .nap]
        case .playful:
            choices = [
                .edgePeek, .mouseHunt, .construction, .iconHeist,
                .snackSpill, .windowSit, .windowHide, .screenSmudge, .nap
            ]
        case .wild:
            choices = [
                .edgePeek, .mouseHunt, .mouseHunt, .construction,
                .iconHeist, .snackSpill, .windowSit, .windowHide,
                .screenSmudge, .screenSmudge, .nap, .boss
            ]
        }
        if let previousScript {
            choices.removeAll { $0 == previousScript }
        }
        choices.removeAll { !config.enabledScripts.contains($0.rawValue) }
        guard let nextScript = choices.randomElement() else {
            nextMischiefAt = Date().addingTimeInterval(mischiefLevel.nextDelay)
            return
        }
        startScript(nextScript)
    }

    private func startScript(_ script: ScriptKind) {
        guard
            !isPaused,
            !isDragging,
            config.enabledScripts.contains(script.rawValue)
        else { return }
        cancelScript(restoreRoam: false)
        activeScript = script
        previousScript = script
        sequenceToken += 1
        let token = sequenceToken

        petView.stopWalking()
        petView.setProps(.none)

        switch script {
        case .edgePeek:
            runEdgePeek(token: token)
        case .mouseHunt:
            runMouseHunt(token: token)
        case .construction:
            runConstruction(token: token)
        case .iconHeist:
            runIconHeist(token: token)
        case .snackSpill:
            runSnackSpill(token: token)
        case .windowSit:
            runWindowSit(token: token)
        case .windowHide:
            runWindowHide(token: token)
        case .screenSmudge:
            runScreenSmudge(token: token)
        case .nap:
            runNap(token: token)
        case .boss:
            runBoss(token: token)
        }
    }

    private func runEdgePeek(token: Int) {
        guard let visible = targetVisibleFrame() else {
            finishScript(token: token)
            return
        }

        let fromLeft = Bool.random()
        let hiddenX = fromLeft
            ? visible.minX - panel.frame.width * 0.76
            : visible.maxX - panel.frame.width * 0.24
        let peekX = fromLeft
            ? visible.minX - panel.frame.width * 0.43
            : visible.maxX - panel.frame.width * 0.57
        let mouse = NSEvent.mouseLocation
        let y = min(
            max(mouse.y - panel.frame.height * 0.52, visible.minY),
            visible.maxY - panel.frame.height
        )

        panel.setFrameOrigin(NSPoint(x: hiddenX, y: y))
        petView.setPose(.sneak)
        petView.say("嘘……别发现我", duration: 2.6)
        panel.orderFrontRegardless()

        after(0.25, token: token) { [weak self] in
            self?.animatePanel(
                to: NSPoint(x: peekX, y: y),
                duration: 0.55
            )
        }
        after(1.5, token: token) { [weak self] in
            self?.petView.wiggle()
            self?.petView.say("你怎么又看见我啦！", duration: 1.8)
        }
        after(3.2, token: token) { [weak self] in
            self?.animatePanel(
                to: NSPoint(x: hiddenX, y: y),
                duration: 0.42
            )
        }
        after(3.75, token: token) { [weak self] in
            guard let self else { return }
            let returnX = fromLeft
                ? visible.minX
                : visible.maxX - self.panel.frame.width
            self.panel.setFrameOrigin(NSPoint(x: returnX, y: visible.minY))
            self.horizontalSpeed = fromLeft ? 70 : -70
            self.finishScript(token: token)
        }
    }

    private func runMouseHunt(token: Int) {
        guard let visible = targetVisibleFrame() else {
            finishScript(token: token)
            return
        }

        petView.setPose(.sneak)
        petView.say("别动……我看到鼠标了", duration: 2.0)

        let firstMouse = NSEvent.mouseLocation
        let approach = NSPoint(
            x: min(
                max(firstMouse.x - panel.frame.width * 0.72, visible.minX),
                visible.maxX - panel.frame.width
            ),
            y: visible.minY
        )
        animatePanel(to: approach, duration: 0.85)

        after(0.92, token: token) { [weak self] in
            guard let self else { return }
            let mouse = NSEvent.mouseLocation
            let pouncePoint = NSPoint(
                x: min(
                    max(mouse.x - self.panel.frame.width * 0.5, visible.minX),
                    visible.maxX - self.panel.frame.width
                ),
                y: min(
                    max(mouse.y - self.panel.frame.height * 0.42, visible.minY),
                    visible.maxY - self.panel.frame.height
                )
            )
            self.petView.setPose(.pounce)
            self.petView.say("抓到你啦！", duration: 1.2)
            self.petView.bounce(height: 28)
            self.animatePanel(to: pouncePoint, duration: 0.32)
        }

        after(1.75, token: token) { [weak self] in
            guard let self else { return }
            self.petView.setPose(.run)
            self.petView.say("咦？又跑掉了！", duration: 1.4)
            let escapeLeft = NSEvent.mouseLocation.x > visible.midX
            let escapeX = escapeLeft
                ? visible.minX
                : visible.maxX - self.panel.frame.width
            self.animatePanel(
                to: NSPoint(x: escapeX, y: visible.minY),
                duration: 0.85
            )
            self.horizontalSpeed = escapeLeft ? 82 : -82
        }

        after(2.8, token: token) { [weak self] in
            self?.finishScript(token: token)
        }
    }

    private func runConstruction(token: Int) {
        guard let visible = targetVisibleFrame() else {
            finishScript(token: token)
            return
        }

        let center = NSPoint(
            x: visible.midX - panel.frame.width / 2,
            y: visible.minY
        )
        animatePanel(to: center, duration: 0.65)
        petView.setPose(.idle)
        petView.setProps(.construction)
        petView.say("停一下，桌面施工中！", duration: 2.4)
        petView.bounce(height: 16)

        after(3.0, token: token) { [weak self] in
            self?.petView.say("马上就修好……大概吧", duration: 2.3)
            self?.petView.wiggle()
        }
        after(5.8, token: token) { [weak self] in
            self?.petView.setProps(.confetti)
            self?.petView.setPose(.run)
            self?.petView.say("完工！我先跑啦！", duration: 1.5)
        }
        after(7.0, token: token) { [weak self] in
            self?.finishScript(token: token)
        }
    }

    private func runIconHeist(token: Int) {
        guard let visible = targetVisibleFrame() else {
            finishScript(token: token)
            return
        }

        sceneClickCount = 0
        panel.setFrameOrigin(NSPoint(
            x: visible.minX,
            y: visible.minY
        ))
        petView.setPose(.sneak)
        petView.setProps(.stolenFile)
        petView.say("这个文件图标借我玩一下！", duration: 2.3)
        petView.wiggle()

        after(1.0, token: token) { [weak self] in
            guard let self else { return }
            self.petView.setPose(.run)
            self.petView.startWalking()
            self.animatePanel(
                to: NSPoint(
                    x: visible.maxX - self.panel.frame.width,
                    y: visible.minY
                ),
                duration: 3.8
            )
        }
        after(4.9, token: token) { [weak self] in
            self?.petView.stopWalking()
            self?.petView.setPose(.idle)
            self?.petView.say("放心，真的文件还在原位～", duration: 2.2)
        }
        after(7.2, token: token) { [weak self] in
            self?.petView.setProps(.none)
            self?.finishScript(token: token)
        }
    }

    private func runSnackSpill(token: Int) {
        guard
            let screen = screenContainingMouse() ?? screenContaining(panel.frame) ?? NSScreen.main
        else {
            finishScript(token: token)
            return
        }
        let visible = screen.visibleFrame

        sceneClickCount = 0
        sceneOverlay.show(.crumbs, on: screen)
        panel.setFrameOrigin(NSPoint(
            x: visible.minX + 24,
            y: visible.minY
        ))
        petView.setPose(.run)
        petView.setProps(.snackBag)
        petView.startWalking()
        petView.say("咦？谁把饼干撒了一地？", duration: 2.5)
        animatePanel(
            to: NSPoint(
                x: visible.maxX - panel.frame.width - 24,
                y: visible.minY
            ),
            duration: 3.4
        )

        after(3.6, token: token) { [weak self] in
            self?.petView.stopWalking()
            self?.petView.setPose(.sneak)
            self?.petView.say("反正肯定不是我……", duration: 2.2)
            self?.petView.wiggle()
        }
        after(9.0, token: token) { [weak self] in
            self?.sceneOverlay.clear()
            self?.petView.setProps(.cleaningCloth)
            self?.petView.setPose(.idle)
            self?.petView.say("好啦好啦，我来收拾！", duration: 1.8)
        }
        after(10.7, token: token) { [weak self] in
            self?.finishScript(token: token)
        }
    }

    private func runWindowSit(token: Int) {
        guard let visible = targetVisibleFrame() else {
            finishScript(token: token)
            return
        }

        sceneClickCount = 0
        scriptOriginalSize = panel.frame.size
        let compactSize = NSSize(
            width: panel.frame.width * 0.72,
            height: panel.frame.height * 0.72
        )
        panel.setContentSize(compactSize)

        let targetFrame = frontWindowInfo()?.frame ?? NSRect(
            x: visible.midX - 240,
            y: visible.midY - 120,
            width: 480,
            height: 300
        )
        let x = min(
            max(targetFrame.maxX - compactSize.width - 18, visible.minX),
            visible.maxX - compactSize.width
        )
        let y = min(
            max(targetFrame.maxY - 30, visible.minY),
            visible.maxY - compactSize.height
        )

        panel.setFrameOrigin(NSPoint(x: x, y: y))
        petView.setPose(.sleep)
        petView.setProps(.zzz)
        petView.say("这个窗口的位置真舒服～", duration: 2.5)
        panel.orderFrontRegardless()

        after(4.0, token: token) { [weak self] in
            self?.petView.setProps(.none)
            self?.petView.setPose(.sneak)
            self?.petView.say("别移动窗口，我会掉下去！", duration: 2.3)
            self?.petView.wiggle()
        }
        after(7.0, token: token) { [weak self] in
            self?.finishScript(token: token)
        }
    }

    private func runWindowHide(token: Int) {
        guard let info = frontWindowInfo() else {
            runEdgePeek(token: token)
            return
        }

        sceneClickCount = 0
        scriptOriginalSize = panel.frame.size
        let compactSize = NSSize(
            width: panel.frame.width * 0.76,
            height: panel.frame.height * 0.76
        )
        panel.setContentSize(compactSize)
        panel.level = .normal

        let visible = info.screen.visibleFrame
        let y = min(
            max(info.frame.midY - compactSize.height / 2, visible.minY),
            visible.maxY - compactSize.height
        )
        let leftPoint = NSPoint(
            x: info.frame.minX - compactSize.width * 0.30,
            y: y
        )
        let rightPoint = NSPoint(
            x: info.frame.maxX - compactSize.width * 0.70,
            y: y
        )

        panel.setFrameOrigin(leftPoint)
        panel.order(.below, relativeTo: info.number)
        petView.setPose(.crawl)
        petView.startWalking()
        petView.setFacingRight(true, animated: false)
        petView.say("我背着牌子爬过去啦！", duration: 2.0)

        after(2.2, token: token) { [weak self] in
            guard let self else { return }
            self.animatePanel(to: rightPoint, duration: 0.72)
            self.panel.order(.below, relativeTo: info.number)
            self.petView.say("这边！", duration: 1.5)
        }
        after(4.2, token: token) { [weak self] in
            guard let self else { return }
            self.animatePanel(to: leftPoint, duration: 0.72)
            self.panel.order(.below, relativeTo: info.number)
            self.petView.say("又爬回去啦～", duration: 1.5)
        }
        after(6.2, token: token) { [weak self] in
            self?.finishScript(token: token)
        }
    }

    private func runScreenSmudge(token: Int) {
        guard
            let screen = screenContainingMouse() ?? screenContaining(panel.frame) ?? NSScreen.main
        else {
            finishScript(token: token)
            return
        }
        let visible = screen.visibleFrame

        sceneClickCount = 0
        sceneOverlay.show(.smudges, on: screen)
        panel.setFrameOrigin(NSPoint(
            x: visible.minX,
            y: visible.minY
        ))
        petView.setPose(.sneak)
        petView.setProps(.cleaningCloth)
        petView.say("我来帮你擦屏幕！", duration: 2.1)
        animatePanel(
            to: NSPoint(
                x: visible.maxX - panel.frame.width,
                y: visible.minY
            ),
            duration: 3.8
        )

        after(4.0, token: token) { [weak self] in
            self?.petView.setPose(.idle)
            self?.petView.say("怎么越擦越花了……", duration: 2.6)
            self?.petView.wiggle()
        }
        after(8.5, token: token) { [weak self] in
            self?.sceneOverlay.clear()
            self?.petView.setProps(.none)
            self?.petView.say("好了！这次真的擦干净了", duration: 1.7)
        }
        after(10.0, token: token) { [weak self] in
            self?.finishScript(token: token)
        }
    }

    private func runNap(token: Int) {
        guard let visible = targetVisibleFrame() else {
            finishScript(token: token)
            return
        }

        let restingPoint = NSPoint(
            x: visible.maxX - panel.frame.width - 26,
            y: visible.minY
        )
        animatePanel(to: restingPoint, duration: 0.7)
        petView.setPose(.sleep)
        petView.setProps(.zzz)
        petView.say("我就睡一下下……", duration: 2.0)

        after(4.6, token: token) { [weak self] in
            self?.petView.say("呼……别踩到我", duration: 2.0)
        }
        after(9.0, token: token) { [weak self] in
            self?.petView.setPose(.idle)
            self?.petView.setProps(.none)
            self?.petView.say("睡醒啦！", duration: 1.4)
        }
        after(10.0, token: token) { [weak self] in
            self?.finishScript(token: token)
        }
    }

    private func runBoss(token: Int) {
        guard let visible = targetVisibleFrame() else {
            finishScript(token: token)
            return
        }

        bossOriginalSize = panel.frame.size
        let bossSize = NSSize(
            width: min(visible.width * 0.46, panel.frame.width * 1.24),
            height: min(visible.height * 0.82, panel.frame.height * 1.24)
        )
        panel.setContentSize(bossSize)
        panel.setFrameOrigin(NSPoint(
            x: visible.midX - bossSize.width / 2,
            y: visible.midY - bossSize.height / 2
        ))

        bossHits = 5
        petView.setPose(.pounce)
        petView.setProps(.boss(bossHits))
        petView.say("今天这个桌面归我啦！", duration: 2.8)
        petView.bounce(height: 30)

        after(15.0, token: token) { [weak self] in
            guard let self, self.activeScript == .boss else { return }
            self.petView.say("算你赢啦！", duration: 1.5)
            self.petView.setProps(.confetti)
            self.petView.setPose(.run)
            self.after(1.6, token: token) { [weak self] in
                self?.finishScript(token: token)
            }
        }
    }

    private func hitBoss() {
        guard activeScript == .boss else { return }
        bossHits -= 1
        petView.wiggle()
        petView.bounce(height: 22)

        if bossHits <= 0 {
            let token = sequenceToken
            petView.setProps(.confetti)
            petView.setPose(.run)
            petView.say("投降！抓不到我～", duration: 1.7)
            after(1.8, token: token) { [weak self] in
                self?.finishScript(token: token)
            }
            return
        }

        petView.setProps(.boss(bossHits))
        petView.say("还差 \(bossHits) 下！", duration: 1.0)
        relocateBoss()
    }

    private func relocateBoss() {
        guard let visible = targetVisibleFrame() else { return }
        let maxX = max(visible.minX, visible.maxX - panel.frame.width)
        let maxY = max(visible.minY, visible.maxY - panel.frame.height)
        let point = NSPoint(
            x: CGFloat.random(in: visible.minX...maxX),
            y: CGFloat.random(in: visible.minY...maxY)
        )
        animatePanel(to: point, duration: 0.22)
    }

    private func finishScript(token: Int) {
        guard token == sequenceToken else { return }
        activeScript = nil

        restoreScenePresentation()

        if let originalSize = bossOriginalSize {
            panel.setContentSize(originalSize)
            bossOriginalSize = nil
        }

        clampPanelToVisibleScreen()
        petView.setProps(.none)
        petView.setPose(.run)
        petView.startWalking()
        horizontalSpeed = horizontalSpeed < 0
            ? -CGFloat.random(in: 58...82)
            : CGFloat.random(in: 58...82)
        nextMischiefAt = Date().addingTimeInterval(mischiefLevel.nextDelay)
    }

    private func cancelScript(restoreRoam: Bool) {
        sequenceToken += 1
        activeScript = nil

        restoreScenePresentation()

        if let originalSize = bossOriginalSize {
            panel?.setContentSize(originalSize)
            bossOriginalSize = nil
        }
        bossHits = 0
        petView?.setProps(.none)

        if restoreRoam {
            enterRoam()
        }
    }

    private func restoreScenePresentation() {
        sceneOverlay.clear()
        sceneClickCount = 0

        if let originalSize = scriptOriginalSize {
            panel?.setContentSize(originalSize)
            scriptOriginalSize = nil
        }

        if panel?.level != .floating {
            panel?.level = .floating
        }
        panel?.orderFrontRegardless()
    }

    private func enterRoam() {
        activeScript = nil
        poseLockUntil = .distantPast
        petView.setProps(.none)
        petView.setPose(.run)
        petView.startWalking()
        nextMischiefAt = Date().addingTimeInterval(mischiefLevel.nextDelay)
    }

    private func after(
        _ delay: TimeInterval,
        token: Int,
        action: @escaping () -> Void
    ) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.sequenceToken == token else { return }
            action()
        }
    }

    private func animatePanel(to point: NSPoint, duration: TimeInterval) {
        if abs(point.x - panel.frame.origin.x) > 2 {
            petView.setFacingRight(point.x >= panel.frame.origin.x)
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            panel.animator().setFrameOrigin(point)
        }
    }

    func petViewDidClick(_ petView: PetView, clickCount: Int) {
        if activeScript == .boss {
            hitBoss()
            return
        }

        if activeScript == .iconHeist {
            let token = sequenceToken
            petView.stopWalking()
            petView.setProps(.none)
            petView.setPose(.idle)
            petView.say("被抓到了！我把图标放回去", duration: 1.6)
            petView.bounce(height: 18)
            after(1.4, token: token) { [weak self] in
                self?.finishScript(token: token)
            }
            return
        }

        if activeScript == .snackSpill {
            sceneClickCount += 1
            if sceneClickCount == 1 {
                petView.setPose(.sneak)
                petView.say("不是我掉的……真的！", duration: 1.6)
                petView.wiggle()
            } else {
                let token = sequenceToken
                sceneOverlay.clear()
                petView.setProps(.cleaningCloth)
                petView.setPose(.idle)
                petView.say("好嘛，我来打扫！", duration: 1.5)
                after(1.4, token: token) { [weak self] in
                    self?.finishScript(token: token)
                }
            }
            return
        }

        if activeScript == .windowSit {
            let token = sequenceToken
            petView.setProps(.none)
            petView.setPose(.pounce)
            petView.say("哎呀，差点掉下去！", duration: 1.5)
            petView.wiggle()
            petView.bounce(height: 24)
            after(1.4, token: token) { [weak self] in
                self?.finishScript(token: token)
            }
            return
        }

        if activeScript == .windowHide {
            let token = sequenceToken
            panel.level = .floating
            panel.orderFrontRegardless()
            petView.setPose(.idle)
            petView.say("找到我啦！这局你赢", duration: 1.6)
            petView.bounce(height: 20)
            after(1.5, token: token) { [weak self] in
                self?.finishScript(token: token)
            }
            return
        }

        if activeScript == .screenSmudge {
            let token = sequenceToken
            sceneOverlay.clear()
            petView.setProps(.cleaningCloth)
            petView.setPose(.idle)
            petView.say("擦干净啦！下次不乱擦了", duration: 1.7)
            petView.bounce(height: 17)
            after(1.5, token: token) { [weak self] in
                self?.finishScript(token: token)
            }
            return
        }

        if activeScript == .nap {
            let token = sequenceToken
            petView.setProps(.none)
            petView.setPose(.idle)
            petView.say("呀！你踩到我啦！", duration: 1.4)
            petView.bounce(height: 24)
            after(1.2, token: token) { [weak self] in
                self?.finishScript(token: token)
            }
            return
        }

        if activeScript == .construction {
            let token = sequenceToken
            petView.setProps(.confetti)
            petView.setPose(.run)
            petView.say("你把工地拆啦！快跑！", duration: 1.5)
            after(1.3, token: token) { [weak self] in
                self?.finishScript(token: token)
            }
            return
        }

        if activeScript != nil {
            cancelScript(restoreRoam: true)
        }

        petView.stopWalking()
        poseLockUntil = Date().addingTimeInterval(2.25)
        petView.setPose(.pounce)
        petView.bounce(height: clickCount >= 2 ? 30 : 20)
        petView.wiggle()

        if clickCount >= 2 {
            horizontalSpeed = horizontalSpeed < 0 ? -150 : 150
            verticalSpeed = 300
            petView.say("呀！被发现了，快跑！", duration: 1.3)
        } else {
            verticalSpeed = max(verticalSpeed, 235)
            petView.say(phrases.randomElement() ?? "被你点到啦！", duration: 1.3)
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 2.25) { [weak self] in
            guard let self, self.activeScript == nil, !self.isDragging else { return }
            self.poseLockUntil = .distantPast
            self.petView.setPose(.run)
            self.petView.startWalking()
        }
    }

    func petViewDidBeginDragging(_ petView: PetView) {
        cancelScript(restoreRoam: false)
        isDragging = true
        petView.stopWalking()
        petView.setPose(.pounce)
        petView.say("放我下来！我要晕啦！", duration: 1.5)
        petView.wiggle()
    }

    func petViewDidEndDragging(_ petView: PetView) {
        isDragging = false
        verticalSpeed = 0
        clampPanelToVisibleScreen()
        petView.setPose(.run)
        petView.startWalking()
        nextMischiefAt = Date().addingTimeInterval(mischiefLevel.nextDelay)
    }

    func petViewDidRequestMenu(_ petView: PetView, event: NSEvent) {
        guard let menu = statusItem.menu else { return }
        menu.popUp(
            positioning: nil,
            at: event.locationInWindow,
            in: petView
        )
    }

    @objc private func callPet() {
        isPaused = false
        pauseMenuItem.title = "先歇会儿"
        cancelScript(restoreRoam: false)
        resetPosition()
        enterRoam()
        petView.setPose(.idle)
        petView.say("我来啦！想看哪个剧本？", duration: 2.4)
        petView.bounce(height: 22)
        panel.orderFrontRegardless()
    }

    @objc private func togglePause() {
        isPaused.toggle()
        pauseMenuItem.title = isPaused ? "继续捣乱" : "先歇会儿"

        if isPaused {
            cancelScript(restoreRoam: false)
            petView.stopWalking()
            petView.setPose(.sleep)
            petView.setProps(.zzz)
            petView.say("好吧，我歇一会儿～")
        } else {
            petView.say("我又来啦！")
            enterRoam()
        }
    }

    @objc private func runScriptFromMenu(_ sender: NSMenuItem) {
        guard
            let raw = sender.representedObject as? String,
            let script = ScriptKind(rawValue: raw)
        else { return }

        sender.menu?.cancelTracking()
        statusItem.menu?.cancelTracking()
        isMenuOpen = false
        isPaused = false
        pauseMenuItem.title = "先歇会儿"
        DispatchQueue.main.async { [weak self] in
            self?.startScript(script)
        }
    }

    @objc private func runActionFromMenu(_ sender: NSMenuItem) {
        guard
            let actionID = sender.representedObject as? String,
            let action = config.actions.first(where: { $0.id == actionID })
        else { return }

        sender.menu?.cancelTracking()
        statusItem.menu?.cancelTracking()
        isMenuOpen = false
        isPaused = false
        pauseMenuItem.title = "先歇会儿"
        cancelScript(restoreRoam: false)
        poseLockUntil = Date().addingTimeInterval(3.0)
        petView.stopWalking()
        petView.setAction(action.id)
        if ["run", "sneak", "crawl"].contains(action.role) {
            petView.startWalking()
        }
        petView.say("正在播放：\(action.title)", duration: 1.8)

        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { [weak self] in
            guard let self, self.activeScript == nil, !self.isPaused else { return }
            self.enterRoam()
        }
    }

    @objc private func changeMischiefLevel(_ sender: NSMenuItem) {
        guard
            let raw = sender.representedObject as? String,
            let level = MischiefLevel(rawValue: raw)
        else { return }

        mischiefLevel = level
        UserDefaults.standard.set(level.rawValue, forKey: "mischiefLevel")
        if let parentMenu = sender.menu {
            for item in parentMenu.items {
                item.state = item == sender ? .on : .off
            }
        }
        nextMischiefAt = Date().addingTimeInterval(level.nextDelay)
        petView.say("现在是「\(level.title)」模式！", duration: 1.8)
    }

    @objc private func changeSize(_ sender: NSMenuItem) {
        guard
            let raw = sender.representedObject as? String,
            let newSize = PetSize(rawValue: raw)
        else { return }

        cancelScript(restoreRoam: false)
        currentSize = newSize
        UserDefaults.standard.set(newSize.rawValue, forKey: "petSize")
        panel.setContentSize(newSize.windowSize)
        clampPanelToVisibleScreen()

        if let parentMenu = sender.menu {
            for item in parentMenu.items {
                item.state = item == sender ? .on : .off
            }
        }
        enterRoam()
        petView.say("这个大小怎么样？")
    }

    @objc private func resetPosition() {
        let screen = screenContainingMouse() ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { return }
        let frame = panel.frame
        panel.setFrameOrigin(NSPoint(
            x: visible.maxX - frame.width - 30,
            y: visible.minY
        ))
        horizontalSpeed = -abs(horizontalSpeed == 0 ? 68 : horizontalSpeed)
        panel.orderFrontRegardless()
    }

    @objc private func showHelp() {
        let alert = NSAlert()
        alert.messageText = config.displayName
        alert.informativeText = """
        • 自动剧本：探头、追鼠标、施工、偷图标、撒零食、坐窗口、捉迷藏、擦屏幕、装睡和 Boss 战
        • 单击：角色会扑过来；双击：角色会加速逃跑
        • 拖动：把角色拎到桌面任意位置
        • “播放动作”菜单来自 pet-config.json，可自由增加动作
        • Boss 战：连续点击五次即可获胜
        • 菜单栏 \(config.menuIcon)：播放动作或剧本、调节捣乱程度、大小或暂停

        图标、零食和手印都只是透明场景层，不会移动文件、修改窗口或控制真实鼠标。
        """
        alert.alertStyle = .informational
        alert.addButton(withTitle: "知道啦")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    func menuWillOpen(_ menu: NSMenu) {
        isMenuOpen = true
        pauseMenuItem.title = isPaused ? "继续捣乱" : "先歇会儿"
    }

    func menuDidClose(_ menu: NSMenu) {
        isMenuOpen = false
    }

    private func frontWindowInfo() -> FrontWindowInfo? {
        guard
            let frontmost = NSWorkspace.shared.frontmostApplication,
            frontmost.processIdentifier != ProcessInfo.processInfo.processIdentifier,
            let windowList = CGWindowListCopyWindowInfo(
                [.optionOnScreenOnly, .excludeDesktopElements],
                kCGNullWindowID
            ) as? [[String: Any]]
        else {
            return nil
        }

        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        for windowInfo in windowList {
            guard
                let ownerPID = windowInfo[kCGWindowOwnerPID as String] as? pid_t,
                ownerPID == frontmost.processIdentifier,
                let layer = windowInfo[kCGWindowLayer as String] as? Int,
                layer == 0,
                let number = windowInfo[kCGWindowNumber as String] as? Int,
                let boundsDictionary = windowInfo[kCGWindowBounds as String] as? NSDictionary
            else {
                continue
            }

            var quartzRect = CGRect.zero
            guard CGRectMakeWithDictionaryRepresentation(
                boundsDictionary as CFDictionary,
                &quartzRect
            ) else {
                continue
            }
            guard quartzRect.width >= 240, quartzRect.height >= 160 else {
                continue
            }

            let appKitRect = NSRect(
                x: quartzRect.minX,
                y: primaryHeight - quartzRect.maxY,
                width: quartzRect.width,
                height: quartzRect.height
            )
            guard let screen = NSScreen.screens.max(by: {
                $0.frame.intersection(appKitRect).area
                    < $1.frame.intersection(appKitRect).area
            }) else {
                continue
            }
            guard screen.frame.intersection(appKitRect).area > 0 else {
                continue
            }

            return FrontWindowInfo(
                number: number,
                frame: appKitRect,
                screen: screen
            )
        }
        return nil
    }

    private func clampPanelToVisibleScreen() {
        let screen = screenContaining(panel.frame) ?? screenContainingMouse() ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { return }
        var origin = panel.frame.origin
        origin.x = min(max(origin.x, visible.minX), visible.maxX - panel.frame.width)
        origin.y = min(max(origin.y, visible.minY), visible.maxY - panel.frame.height)
        panel.setFrameOrigin(origin)
    }

    private func targetVisibleFrame() -> NSRect? {
        let screen = screenContainingMouse() ?? screenContaining(panel.frame) ?? NSScreen.main
        return screen?.visibleFrame
    }

    private func screenContainingMouse() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) }
    }

    private func screenContaining(_ rect: NSRect) -> NSScreen? {
        NSScreen.screens.max {
            $0.frame.intersection(rect).area < $1.frame.intersection(rect).area
        }
    }
}

private extension NSRect {
    var area: CGFloat {
        guard !isNull, !isEmpty else { return 0 }
        return width * height
    }
}

private final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: PetController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        controller = PetController()
        controller?.start()
    }
}

@main
private enum DesktopPetApp {
    static func main() {
        let app = NSApplication.shared
        let appDelegate = AppDelegate()
        app.delegate = appDelegate
        app.setActivationPolicy(.accessory)
        app.run()
        _ = appDelegate
    }
}
