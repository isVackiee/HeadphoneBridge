import Cocoa
import ApplicationServices
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var engine: BridgeEngine!
    private var statusMenu: StatusMenu!
    private var mainWindow: MainWindowController!

    func applicationDidFinishLaunching(_ notification: Notification) {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        Logger.shared.log("HeadphoneBridge 启动 v\(version)")
        let settings = AppSettings.load()
        Logger.shared.log("设置：模式=\(settings.triggerMode.rawValue) 阈值=\(settings.holdThreshold)s Fn最短=\(settings.minFnHold)s 事件=\(settings.fnEventType.rawValue) 目标=\(settings.targetBundleIDs) 仅前台=\(settings.onlyWhenTargetFrontmost) 自启=\(settings.launchAtLogin)")

        engine = BridgeEngine(settings: settings)
        mainWindow = MainWindowController(
            settings: settings,
            onChange: { [weak self] s in self?.applySettings(s) },
            onOpenLog: { NSWorkspace.shared.open(Logger.shared.logURL) },
            onOpenPermission: { [weak self] in self?.requestPermission() }
        )
        engine.onStateChange = { [weak self] in self?.refreshUI() }
        statusMenu = StatusMenu(
            engine: engine,
            onOpen: { [weak self] in self?.mainWindow.show() },
            onToggleEnabled: { [weak self] in
                guard let self else { return }
                var s = self.engine.settings
                s.enabled.toggle()
                s.save()
                self.applySettings(s)
                Logger.shared.log(s.enabled ? "用户：启用" : "用户：暂停")
            },
            onOpenPermission: { [weak self] in self?.requestPermission() }
        )
        statusMenu.install()
        engine.start()
        applyLaunchAtLogin(settings.launchAtLogin)
        refreshUI()

        if ProcessInfo.processInfo.environment["HB_DUMP_UI"] != nil {
            DispatchQueue.main.async { [weak self] in self?.dumpUI() }
            return
        }
        if !AXIsProcessTrusted() {
            _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        engine?.stop()
    }

    // MARK: - 状态 → 界面
    private func applySettings(_ s: AppSettings) {
        engine.apply(settings: s)
        applyLaunchAtLogin(s.launchAtLogin)
        mainWindow.reload(s)
        refreshUI()
    }

    private func refreshUI() {
        let s = engine.settings
        var model: StatusModel
        if !engine.authorized {
            model = StatusModel(kind: .needsPermission, title: "需要授权「辅助功能」",
                                message: "发送 Fn 键所必需的权限，只需一次。打开后勾选 HeadphoneBridge 即可。",
                                actionTitle: "去授权", action: { [weak self] in self?.requestPermission() })
        } else if !s.enabled {
            model = StatusModel(kind: .paused, title: "已暂停",
                                message: "耳机中键恢复系统原有行为（播放/暂停）。",
                                actionTitle: "启用", action: { [weak self] in self?.setEnabled(true) })
        } else if !engine.headsetConnected {
            model = StatusModel(kind: .noHeadset, title: "未检测到 3.5mm 线控",
                                message: "把耳机插到 Mac 的 3.5mm 接口，插上后会自动识别。",
                                actionTitle: nil, action: nil)
        } else if engine.fnIsDown {
            model = StatusModel(kind: .recording, title: "正在录音",
                                message: "对着麦克风说话，再按一下耳机中键结束。",
                                actionTitle: "结束录音", action: { [weak self] in self?.engine.releaseNow(reason: "手动结束") })
        } else {
            let msg = s.triggerMode == .toggle
                ? "在飞书输入框点一下，按一下耳机中键开始说话，再按一下结束。"
                : String(format: "在飞书输入框点一下，按住耳机中键 %.1f 秒以上开始说话，松开结束。", s.holdThreshold)
            model = StatusModel(kind: .ready, title: "一切就绪", message: msg, actionTitle: nil, action: nil)
        }
        mainWindow.render(model)
        statusMenu.refresh()
    }

    private func requestPermission() {
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    private func setEnabled(_ on: Bool) {
        var s = engine.settings
        s.enabled = on
        s.save()
        applySettings(s)
        Logger.shared.log(on ? "用户：启用" : "用户：暂停")
    }

    private func applyLaunchAtLogin(_ enabled: Bool) {
        let service = SMAppService.mainApp
        do {
            if enabled {
                if service.status != .enabled { try service.register() }
            } else {
                if service.status == .enabled { try service.unregister() }
            }
        } catch {
            Logger.shared.log("登录项设置失败（\(enabled)）：\(error.localizedDescription)")
        }
    }

    // MARK: - 调试：把界面渲染成 PNG（HB_DUMP_UI=1）
    private func dumpUI() {
        let dir = URL(fileURLWithPath: "/tmp/hb_ui")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        func save(_ name: String) {
            guard let content = mainWindow.window?.contentView else { print("dump: no contentView"); return }
            content.layoutSubtreeIfNeeded()
            print("dump \(name): bounds=\(content.bounds) fitting=\(content.fittingSize)")
            guard let rep = content.bitmapImageRepForCachingDisplay(in: content.bounds) else { print("dump: no rep"); return }
            content.cacheDisplay(in: content.bounds, to: rep)
            do {
                try rep.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent("\(name).png"))
            } catch { print("dump: write failed \(error)") }
        }
        mainWindow.show()
        mainWindow.render(StatusModel(kind: .ready, title: "一切就绪",
                                      message: "在飞书输入框点一下，按一下耳机中键开始说话，再按一下结束。", actionTitle: nil, action: nil))
        save("1_ready")
        mainWindow.render(StatusModel(kind: .recording, title: "正在录音",
                                      message: "对着麦克风说话，再按一下耳机中键结束。", actionTitle: "结束录音", action: nil))
        save("2_recording")
        mainWindow.render(StatusModel(kind: .needsPermission, title: "需要授权「辅助功能」",
                                      message: "发送 Fn 键所必需的权限，只需一次。打开后勾选 HeadphoneBridge 即可。", actionTitle: "去授权", action: nil))
        save("3_permission")
        mainWindow.toggleAdvanced()
        save("4_advanced")
        mainWindow.toggleAdvanced()
        mainWindow.showAbout()
        save("5_about")
        mainWindow.window?.orderOut(nil)
        NSApp.terminate(nil)
    }
}
