import Cocoa

/// 用户设置，持久化到 UserDefaults
struct AppSettings {
    enum TriggerMode: String { case threshold = "阈值模式", toggle = "点按模式", instant = "立即模式" }
    enum FnEventType: String { case flagsChanged, keyDown }

    static let defaultTargets = ["com.electron.lark"]   // 飞书 Mac 端

    var enabled: Bool
    var triggerMode: TriggerMode
    var holdThreshold: TimeInterval
    var minFnHold: TimeInterval
    var fnEventType: FnEventType
    var targetBundleIDs: [String]
    var onlyWhenTargetFrontmost: Bool
    var launchAtLogin: Bool

    static func load() -> AppSettings {
        let d = UserDefaults.standard
        var targets = d.stringArray(forKey: "targetBundleIDs") ?? []
        if targets.isEmpty { targets = defaultTargets }
        return AppSettings(
            enabled: d.object(forKey: "enabled") as? Bool ?? true,
            triggerMode: TriggerMode(rawValue: d.string(forKey: "triggerMode") ?? "") ?? .threshold,
            holdThreshold: AppSettings.clamp(d.object(forKey: "holdThreshold") as? Double ?? 0.5),
            minFnHold: AppSettings.clamp(d.object(forKey: "minFnHold") as? Double ?? 0.8),
            fnEventType: FnEventType(rawValue: d.string(forKey: "fnEventType") ?? "") ?? .flagsChanged,
            targetBundleIDs: targets,
            onlyWhenTargetFrontmost: d.object(forKey: "onlyWhenTargetFrontmost") as? Bool ?? true,
            launchAtLogin: d.object(forKey: "launchAtLogin") as? Bool ?? true
        )
    }

    func save() {
        let d = UserDefaults.standard
        d.set(enabled, forKey: "enabled")
        d.set(triggerMode.rawValue, forKey: "triggerMode")
        d.set(holdThreshold, forKey: "holdThreshold")
        d.set(minFnHold, forKey: "minFnHold")
        d.set(fnEventType.rawValue, forKey: "fnEventType")
        d.set(targetBundleIDs, forKey: "targetBundleIDs")
        d.set(onlyWhenTargetFrontmost, forKey: "onlyWhenTargetFrontmost")
        d.set(launchAtLogin, forKey: "launchAtLogin")
    }

    static func clamp(_ v: Double) -> Double { min(max(v, 0.05), 5) }

    static func parseTargets(_ text: String) -> [String] {
        let list = text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return list.isEmpty ? defaultTargets : list
    }
}
