import Cocoa
import ApplicationServices

/// 状态机：耳机中键（HID）→ 模拟 Fn
final class BridgeEngine {
    static let maxFnHold: TimeInterval = 60   // 点按模式下 Fn 最长保持，防止卡住

    private(set) var settings: AppSettings
    private(set) var headsetConnected = false
    private(set) var fnIsDown = false
    private var buttonIsDown = false
    private var frontmostBundleID: String?
    var onStateChange: (() -> Void)?

    private let hid = HeadsetHID()
    private var holdTimer: Timer?
    private var fnUpTimer: Timer?
    private var maxHoldTimer: Timer?
    private var pressedAt: TimeInterval = 0
    private var fnDownAt: TimeInterval = 0
    private var workspaceObserver: NSObjectProtocol?

    init(settings: AppSettings) {
        self.settings = settings
    }

    var authorized: Bool { AXIsProcessTrusted() }
    /// 目标应用匹配：也认其子进程（飞书的弹窗等窗口运行在 com.electron.lark.helper）
    var targetFrontmost: Bool {
        guard let id = frontmostBundleID else { return false }
        return settings.targetBundleIDs.contains { id == $0 || id.hasPrefix($0 + ".") }
    }

    func start() {
        frontmostBundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            guard let self else { return }
            let newID = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
            if newID != self.frontmostBundleID {
                Logger.shared.log("前台应用切换：\(self.frontmostBundleID ?? "?") → \(newID ?? "?")")
            }
            self.frontmostBundleID = newID
            self.frontmostChanged()
        }
        hid.onButton = { [weak self] pressed in self?.headsetButton(pressed) }
        hid.onDeviceChange = { [weak self] connected in self?.deviceChanged(connected) }
        hid.start { Logger.shared.log($0) }
    }

    func stop() {
        releaseNow(reason: "退出")
        if let o = workspaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(o)
            workspaceObserver = nil
        }
        hid.stop()
    }

    func apply(settings: AppSettings) {
        let modeChanged = self.settings.triggerMode != settings.triggerMode
        self.settings = settings
        if !settings.enabled {
            releaseNow(reason: "已暂停")
        } else if modeChanged && fnIsDown {
            releaseNow(reason: "切换触发模式")
        }
        onStateChange?()
    }

    /// 立即释放可能正按着的 Fn（暂停 / 退出 / 设备断开时调用）
    func releaseNow(reason: String) {
        holdTimer?.invalidate()
        holdTimer = nil
        buttonIsDown = false
        postFnUp(reason: reason, enforceMinHold: false)
    }

    // MARK: - 耳机中键
    private func headsetButton(_ pressed: Bool) {
        let now = Date.timeIntervalSinceReferenceDate
        if pressed {
            if fnUpTimer != nil { postFnUp(reason: "新一轮按下前释放", enforceMinHold: false) }
            pressedAt = now
            buttonIsDown = true
            guard settings.enabled else {
                Logger.shared.log("耳机键按下（已暂停，忽略）")
                return
            }
            guard authorized else {
                Logger.shared.log("耳机键按下（未授权辅助功能，忽略）")
                onStateChange?()
                return
            }
            if settings.onlyWhenTargetFrontmost && !targetFrontmost {
                Logger.shared.log("耳机键按下（目标应用不在前台，忽略）")
                return
            }
            switch settings.triggerMode {
            case .instant:
                postFnDown(now: now)
            case .threshold:
                holdTimer?.invalidate()
                holdTimer = Timer.scheduledTimer(withTimeInterval: settings.holdThreshold, repeats: false) { [weak self] _ in
                    guard let self, self.buttonIsDown else { return }
                    self.postFnDown(now: Date.timeIntervalSinceReferenceDate)
                }
            case .toggle:
                break   // 松开时切换
            }
        } else {
            let held = now - pressedAt
            buttonIsDown = false
            holdTimer?.invalidate()
            holdTimer = nil
            switch settings.triggerMode {
            case .threshold:
                if fnIsDown {
                    postFnUp(reason: String(format: "耳机键松开，按住 %.2fs", held), enforceMinHold: true)
                } else {
                    Logger.shared.log(String(format: "耳机键短按 %.2fs，不触发（保持系统原有行为）", held))
                }
            case .instant:
                if fnIsDown {
                    postFnUp(reason: String(format: "耳机键松开，按住 %.2fs", held), enforceMinHold: true)
                }
            case .toggle:
                guard settings.enabled, authorized else { return }
                if settings.onlyWhenTargetFrontmost && !targetFrontmost {
                    Logger.shared.log("耳机键松开（目标应用不在前台，忽略）")
                    return
                }
                if fnIsDown {
                    Logger.shared.log(String(format: "点按模式：结束录音（本次 %.2fs）", now - fnDownAt))
                    postFnUp(reason: "点按结束", enforceMinHold: true)
                } else {
                    postFnDown(now: now)
                    maxHoldTimer?.invalidate()
                    maxHoldTimer = Timer.scheduledTimer(withTimeInterval: Self.maxFnHold, repeats: false) { [weak self] _ in
                        self?.postFnUp(reason: "超过最长保持时间，自动释放", enforceMinHold: false)
                    }
                    Logger.shared.log("点按模式：开始录音（再按一下结束）")
                }
            }
        }
    }

    private func postFnDown(now: TimeInterval) {
        fnIsDown = true
        fnDownAt = now
        FnPoster.post(down: true, type: settings.fnEventType)
        Logger.shared.log(String(format: "→ 模拟 Fn 按下（%@）", settings.fnEventType.rawValue))
        onStateChange?()
    }

    private func postFnUp(reason: String, enforceMinHold: Bool) {
        let now = Date.timeIntervalSinceReferenceDate
        if enforceMinHold && fnIsDown && now - fnDownAt < settings.minFnHold {
            fnUpTimer?.invalidate()
            fnUpTimer = Timer.scheduledTimer(withTimeInterval: settings.minFnHold - (now - fnDownAt), repeats: false) { [weak self] _ in
                self?.postFnUp(reason: reason, enforceMinHold: false)
            }
            Logger.shared.log(String(format: "Fn 保持至最短 %.2fs 后释放", settings.minFnHold))
            return
        }
        fnUpTimer?.invalidate()
        fnUpTimer = nil
        maxHoldTimer?.invalidate()
        maxHoldTimer = nil
        guard fnIsDown else { return }
        fnIsDown = false
        FnPoster.post(down: false, type: settings.fnEventType)
        Logger.shared.log(String(format: "→ 模拟 Fn 释放（Fn 共按住 %.2fs）· %@", now - fnDownAt, reason))
        onStateChange?()
    }

    /// 点按模式下 Fn 不依赖物理按键，目标应用离开前台时自动释放，避免 Fn 卡住
    private func frontmostChanged() {
        if fnIsDown && settings.triggerMode == .toggle && settings.onlyWhenTargetFrontmost && !targetFrontmost {
            postFnUp(reason: "目标应用离开前台，自动释放", enforceMinHold: false)
        }
        onStateChange?()
    }

    private func deviceChanged(_ connected: Bool) {
        headsetConnected = connected
        Logger.shared.log(connected ? "耳机线控已连接" : "耳机线控已断开")
        if !connected { releaseNow(reason: "耳机线控断开") }
        onStateChange?()
    }
}
