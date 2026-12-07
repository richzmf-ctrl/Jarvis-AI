import Foundation
import LocalAuthentication
import UIKit
import UserNotifications
import Metal
import CoreText
import os
import JarvisKit

// MARK: - Face ID

@MainActor
final class SecurityService: ObservableObject {
    @Published var isUnlocked = false
    @Published var lastError: String?

    var biometryName: String {
        let ctx = LAContext()
        _ = ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        switch ctx.biometryType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        case .opticID: return "Optic ID"
        default: return "Passcode"
        }
    }

    func authenticate() async {
        let ctx = LAContext()
        var err: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &err) else {
            lastError = err?.localizedDescription ?? "Authentication unavailable"
            isUnlocked = true   // no passcode/biometrics configured on device: cannot lock
            return
        }
        do {
            isUnlocked = try await ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Unlock J.A.R.V.I.S.")
        } catch {
            lastError = error.localizedDescription
            isUnlocked = false
        }
    }
}

// MARK: - Reminders

enum ReminderService {
    static func requestAuthorization() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    static func schedule(_ item: PlanItem) async -> Bool {
        guard let date = item.remindAt, date > Date() else { return false }
        guard await requestAuthorization() else { return false }
        let content = UNMutableNotificationContent()
        content.title = "J.A.R.V.I.S. reminder"
        content.body = item.title
        content.sound = .default
        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let req = UNNotificationRequest(identifier: item.id.uuidString, content: content,
                                        trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false))
        do { try await UNUserNotificationCenter.current().add(req); return true } catch { return false }
    }

    static func cancel(_ item: PlanItem) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [item.id.uuidString])
    }

    static func status() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }
}

// MARK: - Diagnostics (real measurements only)

enum Diagnostics {
    static var memoryFootprintBytes: UInt64 {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return kr == KERN_SUCCESS ? UInt64(info.phys_footprint) : 0
    }

    static var availableMemoryBytes: UInt64 { UInt64(os_proc_available_memory()) }
    static var physicalMemoryBytes: UInt64 { ProcessInfo.processInfo.physicalMemory }

    static var storage: (free: Int64, total: Int64) {
        let url = URL(fileURLWithPath: NSHomeDirectory())
        let v = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey])
        return (v?.volumeAvailableCapacityForImportantUsage ?? 0, Int64(v?.volumeTotalCapacity ?? 0))
    }

    static func directorySize(_ url: URL) -> Int64 {
        guard let e = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.totalFileAllocatedSizeKey]) else { return 0 }
        var total: Int64 = 0
        for case let f as URL in e {
            total += Int64((try? f.resourceValues(forKeys: [.totalFileAllocatedSizeKey]).totalFileAllocatedSize) ?? 0)
        }
        return total
    }

    static var thermalState: String {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: return "Nominal"
        case .fair: return "Fair"
        case .serious: return "Serious"
        case .critical: return "Critical"
        @unknown default: return "Unknown"
        }
    }

    @MainActor static var battery: (level: Float, state: String) {
        UIDevice.current.isBatteryMonitoringEnabled = true
        let s: String
        switch UIDevice.current.batteryState {
        case .charging: s = "Charging"
        case .full: s = "Full"
        case .unplugged: s = "On battery"
        default: s = "Unknown"
        }
        return (UIDevice.current.batteryLevel, s)
    }

    static var deviceModel: String {
        var sys = utsname()
        uname(&sys)
        return withUnsafeBytes(of: &sys.machine) { raw in
            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
    }

    static var gpuName: String { MTLCreateSystemDefaultDevice()?.name ?? "Unavailable" }
    static var lowPowerMode: Bool { ProcessInfo.processInfo.isLowPowerModeEnabled }

    static func bytes(_ b: Int64) -> String { ByteCountFormatter.string(fromByteCount: b, countStyle: .file) }
    static func bytes(_ b: UInt64) -> String { ByteCountFormatter.string(fromByteCount: Int64(b), countStyle: .memory) }
}

// MARK: - Export

enum Exporter {
    static var directory: URL {
        let d = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Exports", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    static func safeName(_ s: String) -> String {
        s.replacingOccurrences(of: "[^A-Za-z0-9._ -]", with: "_", options: .regularExpression)
    }

    static func write(_ data: Data, name: String) -> URL? {
        let url = directory.appendingPathComponent(safeName(name))
        do { try data.write(to: url, options: .atomic); return url } catch { return nil }
    }

    static func write(_ text: String, name: String) -> URL? { write(Data(text.utf8), name: name) }

    /// Renders Markdown-ish text to a paginated PDF.
    static func pdf(title: String, body: String, footer: String) -> URL? {
        let page = CGRect(x: 0, y: 0, width: 612, height: 792)
        let margin: CGFloat = 50
        let renderer = UIGraphicsPDFRenderer(bounds: page)
        let text = NSMutableAttributedString()
        let titleAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 20), .foregroundColor: UIColor.black]
        let h2: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 15), .foregroundColor: UIColor(red: 0, green: 0.35, blue: 0.6, alpha: 1)]
        let bodyAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 11), .foregroundColor: UIColor.black]
        text.append(NSAttributedString(string: title + "\n\n", attributes: titleAttrs))
        for line in body.components(separatedBy: "\n") {
            if line.hasPrefix("#") {
                text.append(NSAttributedString(string: line.trimmingCharacters(in: CharacterSet(charactersIn: "# ")) + "\n", attributes: h2))
            } else {
                text.append(NSAttributedString(string: line.replacingOccurrences(of: "**", with: "") + "\n", attributes: bodyAttrs))
            }
        }
        let footerAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.italicSystemFont(ofSize: 8), .foregroundColor: UIColor.darkGray]
        let data = renderer.pdfData { ctx in
            let framesetter = CTFramesetterCreateWithAttributedString(text as CFAttributedString)
            var range = CFRange(location: 0, length: 0)
            var pageNo = 1
            repeat {
                ctx.beginPage()
                let cg = ctx.cgContext
                cg.saveGState()
                cg.translateBy(x: 0, y: page.height)
                cg.scaleBy(x: 1, y: -1)
                let path = CGPath(rect: page.insetBy(dx: margin, dy: margin), transform: nil)
                let frame = CTFramesetterCreateFrame(framesetter, range, path, nil)
                CTFrameDraw(frame, cg)
                let visible = CTFrameGetVisibleStringRange(frame)
                cg.restoreGState()
                NSAttributedString(string: "\(footer) — page \(pageNo)", attributes: footerAttrs)
                    .draw(at: CGPoint(x: margin, y: page.height - 30))
                range.location += visible.length
                pageNo += 1
                if visible.length == 0 { break }
            } while range.location < text.length
        }
        return write(data, name: safeName(title) + ".pdf")
    }
}
