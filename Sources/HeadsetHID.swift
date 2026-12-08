import Cocoa
import IOKit
import IOKit.hid

/// 唯一的输入来源：直接读 3.5mm 线控的 HID 设备（Product=Headset, Transport=Audio）。
/// 不注册任何 CGEventTap，不监听键盘/触控板/鼠标事件，不打开其他任何 HID 设备。
final class HeadsetHID {
    typealias Log = (String) -> Void
    private static var instance: HeadsetHID?
    private var manager: IOHIDManager?
    private var log: Log?
    private var buffers: [ObjectIdentifier: (ptr: UnsafeMutablePointer<UInt8>, size: Int)] = [:]
    private var lastPressed = false
    private(set) var isOpen = false

    /// 中键按下 / 松开
    var onButton: ((Bool) -> Void)?
    /// 线控设备连接 / 断开（热插拔）
    var onDeviceChange: ((Bool) -> Void)?

    func start(_ log: @escaping Log) {
        self.log = log
        HeadsetHID.instance = self
        let mgr = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        manager = mgr
        let match: [String: Any] = [kIOHIDDeviceUsagePageKey: 0x0C]
        IOHIDManagerSetDeviceMatching(mgr, match as CFDictionary)
        IOHIDManagerRegisterDeviceMatchingCallback(mgr, { _, result, _, device in
            HeadsetHID.instance?.onMatch(result, device)
        }, nil)
        IOHIDManagerRegisterDeviceRemovalCallback(mgr, { _, _, _, device in
            HeadsetHID.instance?.onRemove(device)
        }, nil)
        IOHIDManagerScheduleWithRunLoop(mgr, CFRunLoopGetMain(), CFRunLoopMode.defaultMode!.rawValue)
        let r = IOHIDManagerOpen(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
        // 0xe00002e2 = 无权限打开键盘类设备，属预期；线控设备单独打开，见 onMatch
        log("IOHIDManager open=\(r == kIOReturnSuccess ? "OK" : String(format: "0x%x", r))")
    }

    func stop() {
        if let mgr = manager {
            IOHIDManagerUnscheduleFromRunLoop(mgr, CFRunLoopGetMain(), CFRunLoopMode.defaultMode!.rawValue)
            IOHIDManagerClose(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
        }
        manager = nil
        for (_, b) in buffers { b.ptr.deallocate() }
        buffers.removeAll()
        isOpen = false
    }

    private func onMatch(_ result: IOReturn, _ device: IOHIDDevice?) {
        guard let device else { return }
        let get: (String) -> Any? = { IOHIDDeviceGetProperty(device, $0 as CFString) }
        let name = get(kIOHIDProductKey) as? String ?? "?"
        let transport = get(kIOHIDTransportKey) as? String ?? "?"
        // 只打开 3.5mm 线控，其余匹配到的消费者控制设备一律不碰
        guard name == "Headset", transport == "Audio" else { return }
        let maxIn = get(kIOHIDMaxInputReportSizeKey) as? Int ?? 0
        let open = IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone))
        let openDesc = open == kIOReturnSuccess ? "OK" : String(format: "0x%x", open)
        log?("HID 线控设备: \(name) · transport=\(transport) · maxInput=\(maxIn) · open=\(openDesc)")
        guard open == kIOReturnSuccess else { return }
        let size = max(maxIn, 8)
        let buf = UnsafeMutablePointer<UInt8>.allocate(capacity: size)
        buf.initialize(repeating: 0, count: size)
        buffers[ObjectIdentifier(device)] = (buf, size)
        IOHIDDeviceRegisterInputReportCallback(device, buf, size, { _, _, sender, type, reportID, report, length in
            guard let sender else { return }
            HeadsetHID.instance?.onReport(Unmanaged<IOHIDDevice>.fromOpaque(sender).takeUnretainedValue(),
                                          type, reportID, report, Int(length))
        }, nil)
        IOHIDDeviceScheduleWithRunLoop(device, CFRunLoopGetMain(), CFRunLoopMode.defaultMode!.rawValue)
        isOpen = true
        onDeviceChange?(true)
    }

    private func onRemove(_ device: IOHIDDevice) {
        let id = ObjectIdentifier(device)
        if let b = buffers.removeValue(forKey: id) {
            b.ptr.deallocate()
            log?("HID 线控设备断开")
            lastPressed = false
            isOpen = false
            onDeviceChange?(false)
        }
    }

    private func onReport(_ device: IOHIDDevice, _ type: IOHIDReportType, _ reportID: UInt32, _ report: UnsafeRawPointer, _ length: Int) {
        // 实测报文：0x08 = 空闲，0x09 = 中键按下（bit0）
        guard length >= 1 else { return }
        let pressed = (report.load(as: UInt8.self) & 0x01) != 0
        if pressed != lastPressed {
            lastPressed = pressed
            onButton?(pressed)
        }
    }
}
