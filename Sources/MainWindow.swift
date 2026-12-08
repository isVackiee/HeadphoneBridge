import Cocoa

/// 状态卡所需的数据，由 AppDelegate 根据 engine/settings 组装
struct StatusModel {
    enum Kind { case ready, recording, needsPermission, paused, noHeadset }
    var kind: Kind
    var title: String
    var message: String
    var actionTitle: String?
    var action: (() -> Void)?
}

// MARK: - 圆角卡片
class CardView: NSView {
    var fillColor: NSColor = .controlBackgroundColor
    var borderColor: NSColor = .separatorColor
    var radius: CGFloat = 12
    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius)
        fillColor.setFill()
        path.fill()
        borderColor.setStroke()
        path.lineWidth = 1
        path.stroke()
    }
}

// MARK: - 呼吸点（录音中）
final class PulsingDotView: NSView {
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor.systemRed.cgColor
        layer?.cornerRadius = frame.size.width / 2
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([widthAnchor.constraint(equalToConstant: frame.size.width),
                                     heightAnchor.constraint(equalToConstant: frame.size.height)])
    }
    required init?(coder: NSCoder) { fatalError() }
    func setPulsing(_ on: Bool) {
        layer?.removeAnimation(forKey: "pulse")
        if on {
            let a = CABasicAnimation(keyPath: "opacity")
            a.fromValue = 1.0
            a.toValue = 0.25
            a.duration = 0.8
            a.autoreverses = true
            a.repeatCount = .infinity
            layer?.add(a, forKey: "pulse")
        } else {
            layer?.opacity = 1
        }
    }
}

// MARK: - 状态卡
final class StatusCard: CardView {
    private let iconView = NSImageView()
    private let dot = PulsingDotView(frame: NSRect(x: 0, y: 0, width: 8, height: 8))
    private let titleLabel = NSTextField(labelWithString: "")
    private let messageLabel = NSTextField(wrappingLabelWithString: "")
    private let actionButton = NSButton(title: "", target: nil, action: nil)
    private var action: (() -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        titleLabel.font = .systemFont(ofSize: 15, weight: .semibold)
        messageLabel.font = .systemFont(ofSize: 12)
        messageLabel.textColor = .secondaryLabelColor
        messageLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        iconView.imageScaling = .scaleProportionallyDown
        actionButton.bezelStyle = .rounded
        actionButton.controlSize = .regular
        actionButton.target = self
        actionButton.action = #selector(runAction)
        actionButton.isHidden = true
        dot.isHidden = true

        iconView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([iconView.widthAnchor.constraint(equalToConstant: 28),
                                     iconView.heightAnchor.constraint(equalToConstant: 28)])
        let text = NSStackView(views: [titleLabel, messageLabel])
        text.orientation = .vertical
        text.alignment = .leading
        text.spacing = 4
        let row = NSStackView(views: [iconView, dot, text, actionButton])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 12
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            row.topAnchor.constraint(equalTo: topAnchor, constant: 16),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -16),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    func update(_ m: StatusModel) {
        titleLabel.stringValue = m.title
        messageLabel.stringValue = m.message
        action = m.action
        actionButton.title = m.actionTitle ?? ""
        actionButton.isHidden = m.actionTitle == nil
        actionButton.keyEquivalent = m.actionTitle == nil ? "" : "\r"
        dot.isHidden = m.kind != .recording
        dot.setPulsing(m.kind == .recording)

        let symbol: String
        var tint: NSColor
        var border: NSColor
        switch m.kind {
        case .ready:
            symbol = "checkmark.circle.fill"; tint = .systemGreen; border = .systemGreen
        case .recording:
            symbol = "waveform"; tint = .systemRed; border = .systemRed
        case .needsPermission:
            symbol = "exclamationmark.triangle.fill"; tint = .systemOrange; border = .systemOrange
        case .paused:
            symbol = "pause.circle.fill"; tint = .systemGray; border = .systemGray
        case .noHeadset:
            symbol = "headphones"; tint = .systemGray; border = .systemGray
        }
        let cfg = NSImage.SymbolConfiguration(pointSize: 24, weight: .medium)
        iconView.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(cfg)
        iconView.contentTintColor = tint
        fillColor = tint.withAlphaComponent(m.kind == .ready || m.kind == .recording ? 0.10 : 0.12)
        borderColor = border.withAlphaComponent(0.28)
        needsDisplay = true
    }

    @objc private func runAction() { action?() }
}

// MARK: - 主窗口
final class MainWindowController: NSWindowController, NSTextFieldDelegate {
    private var settings: AppSettings
    private let onChange: (AppSettings) -> Void
    private let onOpenLog: () -> Void
    private let onOpenPermission: () -> Void

    private var tabControl: NSSegmentedControl!
    private var statusTab: NSStackView!
    private var aboutTab: NSStackView!
    private var statusCard: StatusCard!
    private var pauseButton: NSButton!
    private var advancedToggle: NSButton!
    private var advancedPanel: NSStackView!

    private var modeControl: NSSegmentedControl!
    private var holdField: NSTextField!
    private var minHoldField: NSTextField!
    private var fnTypeControl: NSSegmentedControl!
    private var targetsField: NSTextField!
    private var onlyFrontCheck: NSButton!
    private var launchCheck: NSButton!

    init(settings: AppSettings,
         onChange: @escaping (AppSettings) -> Void,
         onOpenLog: @escaping () -> Void,
         onOpenPermission: @escaping () -> Void) {
        self.settings = settings
        self.onChange = onChange
        self.onOpenLog = onOpenLog
        self.onOpenPermission = onOpenPermission
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 600),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "HeadphoneBridge"
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed = false
        super.init(window: window)
        buildUI(window.contentView!)
        reload(settings)
        window.center()
        resizeToFit(animated: false)
        window.center()
    }

    required init?(coder: NSCoder) { fatalError() }

    func show() {
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func showAbout() {
        tabControl.selectedSegment = 1
        switchTab()
        show()
    }

    func reload(_ s: AppSettings) {
        settings = s
        modeControl.selectedSegment = [AppSettings.TriggerMode.threshold, .toggle, .instant].firstIndex(of: s.triggerMode) ?? 0
        fnTypeControl.selectedSegment = s.fnEventType == .flagsChanged ? 0 : 1
        holdField.stringValue = String(format: "%.2f", s.holdThreshold)
        minHoldField.stringValue = String(format: "%.2f", s.minFnHold)
        targetsField.stringValue = s.targetBundleIDs.joined(separator: ", ")
        onlyFrontCheck.state = s.onlyWhenTargetFrontmost ? .on : .off
        launchCheck.state = s.launchAtLogin ? .on : .off
        holdField.isEnabled = s.triggerMode != .toggle
        pauseButton.title = s.enabled ? "暂停" : "启用"
    }

    func render(_ model: StatusModel) {
        statusCard.update(model)
        if window?.isVisible == true { resizeToFit(animated: true) }
    }

    // MARK: - 布局工具
    private func pin(_ child: NSView, in parent: NSView, insets: NSEdgeInsets) {
        child.translatesAutoresizingMaskIntoConstraints = false
        parent.addSubview(child)
        NSLayoutConstraint.activate([
            child.leadingAnchor.constraint(equalTo: parent.leadingAnchor, constant: insets.left),
            child.trailingAnchor.constraint(equalTo: parent.trailingAnchor, constant: -insets.right),
            child.topAnchor.constraint(equalTo: parent.topAnchor, constant: insets.top),
            child.bottomAnchor.constraint(equalTo: parent.bottomAnchor, constant: -insets.bottom),
        ])
    }

    private func stack(_ views: [NSView], vertical: Bool, spacing: CGFloat, alignment: NSLayoutConstraint.Attribute) -> NSStackView {
        let s = NSStackView(views: views)
        s.orientation = vertical ? .vertical : .horizontal
        s.spacing = spacing
        s.alignment = alignment
        s.translatesAutoresizingMaskIntoConstraints = false
        return s
    }

    private func label(_ text: String, size: CGFloat, weight: NSFont.Weight = .regular, color: NSColor = .labelColor, center: Bool = false) -> NSTextField {
        let l = NSTextField(wrappingLabelWithString: text)
        l.font = .systemFont(ofSize: size, weight: weight)
        l.textColor = color
        l.alignment = center ? .center : .left
        l.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        l.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return l
    }

    private func symbol(_ name: String, size: CGFloat, weight: NSFont.Weight = .medium, tint: NSColor) -> NSImageView {
        let iv = NSImageView()
        let cfg = NSImage.SymbolConfiguration(pointSize: size, weight: weight)
        iv.image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(cfg)
        iv.contentTintColor = tint
        iv.imageScaling = .scaleProportionallyDown
        iv.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([iv.widthAnchor.constraint(equalToConstant: size + 6), iv.heightAnchor.constraint(equalToConstant: size + 6)])
        return iv
    }

    private func card(_ content: NSStackView, insets: CGFloat = 16) -> CardView {
        let c = CardView()
        c.translatesAutoresizingMaskIntoConstraints = false
        pin(content, in: c, insets: NSEdgeInsets(top: insets, left: insets, bottom: insets, right: insets))
        return c
    }

    private func plainButton(_ title: String, action: Selector) -> NSButton {
        let b = NSButton(title: title, target: self, action: action)
        b.isBordered = false
        b.contentTintColor = .controlAccentColor
        b.font = .systemFont(ofSize: 12)
        return b
    }

    // MARK: - 构建
    private func buildUI(_ root: NSView) {
        tabControl = NSSegmentedControl(labels: ["状态", "使用说明"], trackingMode: .selectOne, target: self, action: #selector(switchTab))
        tabControl.selectedSegment = 0
        tabControl.controlSize = .regular

        let tabRow = NSView()
        tabRow.translatesAutoresizingMaskIntoConstraints = false
        tabRow.addSubview(tabControl)
        NSLayoutConstraint.activate([
            tabControl.centerXAnchor.constraint(equalTo: tabRow.centerXAnchor),
            tabControl.topAnchor.constraint(equalTo: tabRow.topAnchor),
            tabControl.bottomAnchor.constraint(equalTo: tabRow.bottomAnchor),
            tabRow.heightAnchor.constraint(greaterThanOrEqualToConstant: 26),
        ])

        statusTab = buildStatusTab()
        aboutTab = buildAboutTab()
        aboutTab.isHidden = true

        let rootStack = stack([tabRow, statusTab, aboutTab], vertical: true, spacing: 18, alignment: .leading)
        pin(rootStack, in: root, insets: NSEdgeInsets(top: 14, left: 20, bottom: 20, right: 20))
        rootStack.widthAnchor.constraint(equalToConstant: 520).isActive = true
    }

    private func buildStatusTab() -> NSStackView {
        // 头部
        let icon = NSImageView(image: NSApp.applicationIconImage ?? NSImage())
        icon.imageScaling = .scaleProportionallyDown
        icon.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([icon.widthAnchor.constraint(equalToConstant: 48), icon.heightAnchor.constraint(equalToConstant: 48)])
        let heading = stack([label("HeadphoneBridge", size: 20, weight: .semibold),
                            label("按一下线控中键，开始或结束飞书语音输入", size: 12, color: .secondaryLabelColor)],
                           vertical: true, spacing: 2, alignment: .leading)
        let header = stack([icon, heading], vertical: false, spacing: 14, alignment: .centerY)

        // 状态卡
        statusCard = StatusCard(frame: .zero)

        // 三步
        let steps = stack([
            step("text.cursor", "1", "点一下飞书输入框", "光标停在输入框里"),
            step("waveform.and.mic", "2", "按一下中键，说话", "菜单栏图标变成声波"),
            step("text.badge.checkmark", "3", "再按一下，上屏", "文字出现在输入框"),
        ], vertical: false, spacing: 12, alignment: .top)
        steps.distribution = .fillEqually
        let howStack = stack([label("怎么用", size: 13, weight: .semibold), steps], vertical: true, spacing: 14, alignment: .leading)
        pinFill(steps, in: howStack)
        let howCard = card(howStack, insets: 16)

        let note = label("开始和结束各会让系统触发一次播放/暂停；录音中切出飞书或超过 60 秒会自动结束。", size: 11, color: .secondaryLabelColor)

        // 底部一行
        advancedToggle = NSButton(title: "高级设置", target: self, action: #selector(toggleAdvanced))
        advancedToggle.isBordered = false
        advancedToggle.image = NSImage(systemSymbolName: "chevron.down", accessibilityDescription: nil)
        advancedToggle.imagePosition = .imageTrailing
        advancedToggle.contentTintColor = .secondaryLabelColor
        advancedToggle.font = .systemFont(ofSize: 12)
        pauseButton = plainButton("暂停", action: #selector(toggleEnabled))
        let logButton = plainButton("打开日志", action: #selector(openLog))
        let bottom = stack([advancedToggle, NSView(), pauseButton, logButton], vertical: false, spacing: 16, alignment: .centerY)
        bottom.setContentHuggingPriority(.defaultLow, for: .horizontal)

        advancedPanel = buildAdvancedPanel()
        advancedPanel.isHidden = true

        let tab = stack([header, statusCard, howCard, note, bottom, advancedPanel], vertical: true, spacing: 18, alignment: .leading)
        [header, statusCard, howCard, note, bottom, advancedPanel].forEach { pinFill($0, in: tab) }
        return tab
    }

    /// 让垂直 stack 里的子视图横向撑满
    private func pinFill(_ child: NSView, in parent: NSStackView) {
        child.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            child.leadingAnchor.constraint(equalTo: parent.leadingAnchor),
            child.trailingAnchor.constraint(equalTo: parent.trailingAnchor),
        ])
    }

    private func step(_ symbolName: String, _ number: String, _ title: String, _ subtitle: String) -> NSStackView {
        let iv: NSImageView
        if let img = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil) {
            iv = NSImageView()
            iv.image = img.withSymbolConfiguration(.init(pointSize: 22, weight: .medium))
        } else {
            iv = NSImageView()
            iv.image = NSImage(systemSymbolName: "\(number).circle", accessibilityDescription: nil)
        }
        iv.contentTintColor = .controlAccentColor
        iv.imageScaling = .scaleProportionallyDown
        iv.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([iv.widthAnchor.constraint(equalToConstant: 28), iv.heightAnchor.constraint(equalToConstant: 28)])
        let s = stack([iv, label(title, size: 13, weight: .medium, center: true), label(subtitle, size: 11, color: .secondaryLabelColor, center: true)],
                      vertical: true, spacing: 6, alignment: .centerX)
        s.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([iv.centerXAnchor.constraint(equalTo: s.centerXAnchor)])
        return s
    }

    private func fieldRow(_ title: String, _ fields: [(String, NSTextField)]) -> NSStackView {
        var parts: [NSView] = []
        for (i, item) in fields.enumerated() {
            if i > 0 { parts.append(NSView()) ; parts.append(NSView()) }
            let l = label(item.0, size: 12)
            item.1.alignment = .right
            item.1.delegate = self
            item.1.target = self
            item.1.action = #selector(commit)
            item.1.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([item.1.widthAnchor.constraint(equalToConstant: 64)])
            parts.append(l)
            parts.append(item.1)
            parts.append(label("秒", size: 12, color: .secondaryLabelColor))
        }
        let row = stack(parts, vertical: false, spacing: 6, alignment: .centerY)
        if let spacer1 = parts.count > 3 ? row.arrangedSubviews[3] : nil { NSLayoutConstraint.activate([spacer1.widthAnchor.constraint(equalToConstant: 24)]) }
        return titled(title, row, hint: nil)
    }

    private func titled(_ title: String, _ content: NSView, hint: String?) -> NSStackView {
        var views: [NSView] = [label(title, size: 11, weight: .medium, color: .secondaryLabelColor), content]
        if let hint { views.append(label(hint, size: 10.5, color: .tertiaryLabelColor)) }
        let s = stack(views, vertical: true, spacing: 6, alignment: .leading)
        return s
    }

    private func buildAdvancedPanel() -> NSStackView {
        modeControl = NSSegmentedControl(labels: ["按住说话", "点按开始/结束", "立即（实验）"], trackingMode: .selectOne, target: self, action: #selector(commit))
        modeControl.font = .systemFont(ofSize: 11)
        fnTypeControl = NSSegmentedControl(labels: ["flagsChanged（推荐）", "keyDown"], trackingMode: .selectOne, target: self, action: #selector(commit))
        fnTypeControl.font = .systemFont(ofSize: 11)
        holdField = NSTextField(string: "")
        minHoldField = NSTextField(string: "")
        targetsField = NSTextField(string: "")
        targetsField.delegate = self
        targetsField.target = self
        targetsField.action = #selector(commit)
        targetsField.translatesAutoresizingMaskIntoConstraints = false
        onlyFrontCheck = NSButton(checkboxWithTitle: "仅当生效应用位于前台时触发", target: self, action: #selector(commit))
        launchCheck = NSButton(checkboxWithTitle: "开机自动启动", target: self, action: #selector(commit))
        [onlyFrontCheck, launchCheck].forEach { $0.font = .systemFont(ofSize: 12) }

        let modeRow = titled("触发模式", modeControl,
                             hint: "按住说话：按住达到阈值才触发，短按保留播放/暂停。点按：按一下开始，再按一下结束。")
        let thRow = fieldRow("阈值（秒）", [("按住", holdField), ("Fn 最短保持", minHoldField)])
        let fnRow = titled("模拟 Fn 的事件类型", fnTypeControl, hint: "flagsChanged 已验证可用；飞书无响应时再试 keyDown。")
        targetsField.placeholderString = "com.electron.lark"
        let targetRow = titled("生效应用（前台时）", targetsField, hint: "应用的 Bundle ID，多个用逗号分隔。飞书 = com.electron.lark")
        let checks = stack([onlyFrontCheck, launchCheck], vertical: true, spacing: 8, alignment: .leading)

        let panel = stack([modeRow, thRow, fnRow, targetRow, checks], vertical: true, spacing: 14, alignment: .leading)
        panel.translatesAutoresizingMaskIntoConstraints = false
        [modeRow, thRow, fnRow, targetRow, checks].forEach { pinFill($0, in: panel) }
        let c = card(panel, insets: 16)
        let wrapper = stack([c], vertical: true, spacing: 0, alignment: .leading)
        pinFill(c, in: wrapper)
        return wrapper
    }

    private func buildAboutTab() -> NSStackView {
        let accent = NSColor.controlAccentColor

        // 它是什么
        let what = card(stack([sectionTitle("它是什么"),
                              label("HeadphoneBridge 让 3.5mm 线控的中键代替键盘上的 Fn 键。在飞书里，按一下中键就开始语音输入，再按一下结束，文字直接出现在输入框里。飞书本身不需要任何改动。", size: 12, color: .labelColor)],
                             vertical: true, spacing: 8, alignment: .leading))

        // 原理
        let flow = stack([
            chip("耳机中键"), arrow(), chip("读取线控状态"), arrow(), chip("发送 Fn 按键"), arrow(), chip("飞书语音输入"),
        ], vertical: false, spacing: 6, alignment: .centerY)
        flow.distribution = .fill
        let principle = card(stack([sectionTitle("原理"), flow,
                                   label("它只做两件事：读耳机的按键状态、向系统发送 Fn 键。不修改飞书，不拦截键盘、触控板或鼠标事件，也不联网。", size: 12, color: .labelColor)],
                                  vertical: true, spacing: 12, alignment: .leading), insets: 16)

        // 权限
        let perm = card(stack([sectionTitle("权限"),
                              permRow("hand.raised.fill", .systemOrange, "辅助功能 · 必需", "向系统发送 Fn 键事件需要它。只需授权一次，升级后仍然有效。"),
                              permRow("power", .secondaryLabelColor, "登录项 · 可选", "用于开机自动启动，可在高级设置里关闭。"),
                              permRow("shield.slash", .secondaryLabelColor, "不会申请", "麦克风（录音由飞书完成）、屏幕录制、输入监控、网络访问。")],
                             vertical: true, spacing: 12, alignment: .leading))

        // 已知限制
        let limits = card(stack([sectionTitle("已知限制"),
                                bullet("线控的麦克风和中键共用一根线，按住时麦克风会被短路，所以默认用「点按模式」而不是按住说话。"),
                                bullet("目前只验证了 3.5mm 线控，蓝牙耳机尚未验证。"),
                                bullet("如果飞书升级后改变了 Fn 键的检测方式，可能需要更新本工具。")],
                               vertical: true, spacing: 10, alignment: .leading))

        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let footer = label("版本 \(version) · 日志：~/Library/Logs/HeadphoneBridge.log · 源码：~/Developer/HeadphoneBridge", size: 10.5, color: .tertiaryLabelColor)

        let tab = stack([what, principle, perm, limits, footer], vertical: true, spacing: 14, alignment: .leading)
        [what, principle, perm, limits, footer].forEach { pinFill($0, in: tab) }
        _ = accent
        return tab
    }

    private func sectionTitle(_ t: String) -> NSTextField { label(t, size: 13, weight: .semibold) }

    private func chip(_ text: String) -> NSView {
        let l = label(text, size: 11, weight: .medium, color: .controlAccentColor, center: true)
        let c = CardView()
        c.fillColor = NSColor.controlAccentColor.withAlphaComponent(0.10)
        c.borderColor = NSColor.controlAccentColor.withAlphaComponent(0.18)
        c.radius = 8
        pin(l, in: c, insets: NSEdgeInsets(top: 7, left: 10, bottom: 7, right: 10))
        return c
    }

    private func arrow() -> NSView {
        let iv = NSImageView()
        iv.image = NSImage(systemSymbolName: "arrow.right", accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 11, weight: .semibold))
        iv.contentTintColor = .tertiaryLabelColor
        iv.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([iv.widthAnchor.constraint(equalToConstant: 14)])
        return iv
    }

    private func permRow(_ symbolName: String, _ tint: NSColor, _ title: String, _ detail: String) -> NSStackView {
        let texts = stack([label(title, size: 12, weight: .semibold), label(detail, size: 11.5, color: .secondaryLabelColor)],
                          vertical: true, spacing: 2, alignment: .leading)
        let row = stack([symbol(symbolName, size: 14, tint: tint), texts], vertical: false, spacing: 10, alignment: .centerY)
        row.translatesAutoresizingMaskIntoConstraints = false
        return row
    }

    private func bullet(_ text: String) -> NSStackView {
        let dotLabel = label("•", size: 12, color: .secondaryLabelColor)
        dotLabel.alignment = .center
        dotLabel.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([dotLabel.widthAnchor.constraint(equalToConstant: 12)])
        let row = stack([dotLabel, label(text, size: 12, color: .labelColor)], vertical: false, spacing: 8, alignment: .top)
        row.translatesAutoresizingMaskIntoConstraints = false
        return row
    }

    // MARK: - 行为
    @objc func switchTab() {
        statusTab.isHidden = tabControl.selectedSegment != 0
        aboutTab.isHidden = tabControl.selectedSegment != 1
        resizeToFit(animated: true)
    }

    @objc func toggleAdvanced() {
        advancedPanel.isHidden.toggle()
        advancedToggle.image = NSImage(systemSymbolName: advancedPanel.isHidden ? "chevron.down" : "chevron.up", accessibilityDescription: nil)
        resizeToFit(animated: true)
    }

    @objc private func toggleEnabled() {
        var s = settings
        s.enabled.toggle()
        s.save()
        onChange(s)
        pauseButton.title = s.enabled ? "暂停" : "启用"
    }

    @objc private func openLog() { onOpenLog() }

    @objc private func openPermission() { onOpenPermission() }

    func controlTextDidChange(_ obj: Notification) { commit() }
    func controlTextDidEndEditing(_ obj: Notification) { commit() }

    @objc private func commit() {
        var s = settings
        s.triggerMode = [AppSettings.TriggerMode.threshold, .toggle, .instant][modeControl.selectedSegment]
        s.fnEventType = fnTypeControl.selectedSegment == 0 ? .flagsChanged : .keyDown
        if let v = Double(holdField.stringValue) { s.holdThreshold = AppSettings.clamp(v) }
        if let v = Double(minHoldField.stringValue) { s.minFnHold = AppSettings.clamp(v) }
        s.targetBundleIDs = AppSettings.parseTargets(targetsField.stringValue)
        s.onlyWhenTargetFrontmost = onlyFrontCheck.state == .on
        s.launchAtLogin = launchCheck.state == .on
        settings = s
        holdField.isEnabled = s.triggerMode != .toggle
        s.save()
        onChange(s)
    }

    private func resizeToFit(animated: Bool) {
        guard let window, let content = window.contentView else { return }
        let fitting = content.fittingSize
        guard fitting.height > 100 else { return }
        var frame = window.frame
        let contentRect = window.contentRect(forFrameRect: frame)
        let dh = fitting.height - contentRect.height
        frame.origin.y -= dh
        frame.size = NSSize(width: fitting.width, height: frame.size.height + dh)
        window.setFrame(frame, display: true, animate: animated)
    }
}
