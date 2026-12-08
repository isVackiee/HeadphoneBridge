import Cocoa

/// 唯一的输出：向系统发送 Fn 按下 / 松开两个事件
enum FnPoster {
    static let fnKeyCode: CGKeyCode = 63   // Fn / 🌐

    static func post(down: Bool, type: AppSettings.FnEventType) {
        let src = CGEventSource(stateID: .hidSystemState)
        guard let e = CGEvent(keyboardEventSource: src, virtualKey: fnKeyCode, keyDown: down) else { return }
        if type == .flagsChanged { e.type = .flagsChanged }
        e.flags = down ? .maskSecondaryFn : []
        e.post(tap: .cghidEventTap)
    }
}
