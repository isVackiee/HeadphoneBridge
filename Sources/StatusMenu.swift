import Cocoa
import ApplicationServices

/// 菜单栏图标与精简菜单
final class StatusMenu: NSObject, NSMenuDelegate {
    private let engine: BridgeEngine
    private let onOpen: () -> Void
    private let onToggleEnabled: () -> Void
    private let onOpenPermission: () -> Void
    private var item: NSStatusItem!

    init(engine: BridgeEngine, onOpen: @escaping () -> Void,
         onToggleEnabled: @escaping () -> Void, onOpenPermission: @escaping () -> Void) {
        self.engine = engine
        self.onOpen = onOpen
        self.onToggleEnabled = onToggleEnabled
        self.onOpenPermission = onOpenPermission
        super.init()
    }

    func install() {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.imagePosition = .imageOnly
        item.button?.toolTip = "HeadphoneBridge"
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        refresh()
    }

    func refresh() {
        let symbol: String
        if !engine.authorized { symbol = "exclamationmark.triangle.fill" }
        else if !engine.settings.enabled { symbol = "pause.circle" }
        else if engine.fnIsDown { symbol = "waveform" }
        else { symbol = "headphones" }
        if let img = NSImage(systemSymbolName: symbol, accessibilityDescription: "HeadphoneBridge") {
            item.button?.image = img
        }
        item.button?.toolTip = engine.fnIsDown ? "HeadphoneBridge · 正在录音" : "HeadphoneBridge"
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let s = engine.settings
        var status = s.enabled ? engine.fnIsDown ? "● 正在录音" : "运行中 · \(s.triggerMode.rawValue)" : "已暂停"
        if !engine.headsetConnected { status += " · 未检测到线控" }
        if !engine.authorized { status = "⚠️ 未授权「辅助功能」" }
        add(menu, title: status, action: nil, enabled: false)
        menu.addItem(.separator())
        if s.enabled {
            add(menu, title: "暂停", action: #selector(toggleEnabled))
        } else {
            add(menu, title: "启用", action: #selector(toggleEnabled))
        }
        add(menu, title: "打开 HeadphoneBridge", action: #selector(open), key: ",")
        if !engine.authorized {
            add(menu, title: "打开「辅助功能」设置…", action: #selector(openPermission))
        }
        menu.addItem(.separator())
        add(menu, title: "退出 HeadphoneBridge", action: #selector(quit), key: "q")
    }

    private func add(_ menu: NSMenu, title: String, action: Selector?, key: String = "", enabled: Bool = true) {
        let it = NSMenuItem(title: title, action: action, keyEquivalent: key)
        it.target = self
        it.isEnabled = enabled
        menu.addItem(it)
    }

    @objc private func toggleEnabled() { onToggleEnabled() }
    @objc private func open() { onOpen() }
    @objc private func openPermission() { onOpenPermission() }
    @objc private func quit() { NSApp.terminate(nil) }
}
