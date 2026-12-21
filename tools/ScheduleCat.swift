import AppKit
import EventKit
import Darwin

struct Appointment {
    let title: String
    let start: Date
    func minutes(from now: Date) -> Int { max(0, Int(ceil(start.timeIntervalSince(now) / 60))) }
}

func readAppointments(_ text: String) -> (items: [Appointment], invalid: Int) {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = .current
    formatter.dateFormat = "yyyy-MM-dd HH:mm"
    formatter.isLenient = false
    var items: [Appointment] = []
    var invalid = 0
    for line in text.components(separatedBy: .newlines) {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty || trimmed.hasPrefix("#") { continue }
        let parts = trimmed.split(maxSplits: 2, whereSeparator: { $0 == " " || $0 == "\t" })
        guard parts.count == 3 else { invalid += 1; continue }
        let stamp = "\(parts[0]) \(parts[1])"
        guard let date = formatter.date(from: stamp), formatter.string(from: date) == stamp else {
            invalid += 1
            continue
        }
        items.append(Appointment(title: String(parts[2]), start: date))
    }
    return (items, invalid)
}

func nextAppointment(_ items: [Appointment], now: Date) -> Appointment? {
    items.filter { $0.start >= now }.min { $0.start < $1.start }
}

final class ScheduleCat: NSObject, NSApplicationDelegate {
    private let store = EKEventStore()
    private var panel: NSPanel!
    private let titleLabel = NSTextField(labelWithString: "予定を確認中…")
    private let remaining = NSTextField(labelWithString: "")
    private let source = NSTextField(labelWithString: "")
    private var timer: Timer?
    private let project: URL
    private var permissionPending = false

    init(project: URL) { self.project = project }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 300, height: 188),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .floating
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.title = "予定の猫"
        let background = NSVisualEffectView(frame: panel.contentView!.bounds)
        background.material = .popover
        background.blendingMode = .behindWindow
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 18
        background.layer?.masksToBounds = true
        panel.contentView = background

        let cat = NSTextField(labelWithString: "🐱")
        cat.font = .systemFont(ofSize: 38)
        cat.setAccessibilityLabel("予定を教える猫")
        titleLabel.font = .boldSystemFont(ofSize: 15)
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.maximumNumberOfLines = 1
        remaining.font = .systemFont(ofSize: 21, weight: .medium)
        source.font = .systemFont(ofSize: 10)
        source.textColor = .secondaryLabelColor
        let refresh = NSButton(title: "更新", target: self, action: #selector(refreshNow))
        let quit = NSButton(title: "終了", target: self, action: #selector(quitApp))
        let buttons = NSStackView(views: [refresh, quit])
        buttons.spacing = 12
        let stack = NSStackView(views: [cat, titleLabel, remaining, source, buttons])
        stack.orientation = .vertical
        stack.spacing = 5
        stack.translatesAutoresizingMaskIntoConstraints = false
        background.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: background.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: background.trailingAnchor, constant: -16),
            stack.centerYAnchor.constraint(equalTo: background.centerYAnchor),
            titleLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 268)
        ])
        if let frame = NSScreen.main?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: frame.maxX - 316, y: frame.minY + 16))
        }
        panel.orderFrontRegardless()
        refreshNow()
        requestCalendarIfNeeded()
        timer = Timer(timeInterval: 15, target: self, selector: #selector(refreshNow), userInfo: nil, repeats: true)
        RunLoop.main.add(timer!, forMode: .common)
        NotificationCenter.default.addObserver(self, selector: #selector(refreshNow), name: .EKEventStoreChanged, object: store)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(refreshNow), name: NSWorkspace.didWakeNotification, object: nil)
    }

    private func requestCalendarIfNeeded() {
        guard EKEventStore.authorizationStatus(for: .event) == .notDetermined, !permissionPending else { return }
        permissionPending = true
        store.requestFullAccessToEvents { [weak self] _, _ in
            DispatchQueue.main.async {
                self?.permissionPending = false
                self?.refreshNow()
            }
        }
    }

    @objc private func refreshNow() {
        let now = Date()
        let items: [Appointment]
        if EKEventStore.authorizationStatus(for: .event) == .fullAccess {
            let end = Calendar.current.date(byAdding: .year, value: 1, to: now)!
            let predicate = store.predicateForEvents(withStart: now, end: end, calendars: nil)
            items = store.events(matching: predicate).filter { !$0.isAllDay }.map {
                Appointment(title: $0.title ?? "名前のない予定", start: $0.startDate)
            }
            source.stringValue = "カレンダー · 時刻つきの予定（1年先まで）"
        } else {
            do {
                let text = try String(contentsOf: project.appendingPathComponent("yotei.txt"), encoding: .utf8)
                let parsed = readAppointments(text)
                items = parsed.items
                source.stringValue = parsed.invalid == 0 ? "yotei.txt · カレンダーは未許可／利用不可" : "yotei.txt · 形式が違う行：\(parsed.invalid)件"
            } catch {
                items = []
                source.stringValue = "yotei.txt を読めません（UTF-8で保存）"
            }
        }
        if let next = nextAppointment(items, now: now) {
            titleLabel.stringValue = next.title
            titleLabel.toolTip = next.title
            remaining.stringValue = "あと\(next.minutes(from: now))分"
        } else {
            titleLabel.stringValue = "次の予定はありません"
            titleLabel.toolTip = nil
            remaining.stringValue = "のんびり、待ってるにゃ"
        }
    }

    @objc private func quitApp() { NSApp.terminate(nil) }
}

if CommandLine.arguments.contains("--check-schedule") {
    let parsed = readAppointments("# コメント\n2027-01-01 10:30 猫と お茶\n2027-02-30 09:00 不正\n書式違い\n2027-01-01 09:00 朝の予定")
    precondition(parsed.items.count == 2 && parsed.invalid == 2)
    let now = parsed.items[1].start.addingTimeInterval(1)
    let next = nextAppointment(parsed.items, now: now)!
    precondition(next.title == "猫と お茶" && next.minutes(from: next.start.addingTimeInterval(-61)) == 2)
    precondition(nextAppointment(parsed.items, now: next.start.addingTimeInterval(1)) == nil)
    print("予定の読み込み・並べ替え・残り分数の確認OK")
} else {
    let project = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
    let lockPath = project.appendingPathComponent(".schedule-cat/instance.lock").path
    let descriptor = Darwin.open(lockPath, O_CREAT | O_RDWR, S_IRUSR | S_IWUSR)
    guard descriptor >= 0, flock(descriptor, LOCK_EX | LOCK_NB) == 0 else { exit(0) }
    let app = NSApplication.shared
    let delegate = ScheduleCat(project: project)
    app.delegate = delegate
    app.run()
}
