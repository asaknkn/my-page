import AppKit
import Darwin

struct WaterClock {
    private(set) var deadline: Date
    init(now: Date = Date()) { deadline = now.addingTimeInterval(3600) }
    mutating func drank(now: Date = Date()) { deadline = now.addingTimeInterval(3600) }
    func isDue(now: Date = Date()) -> Bool { now >= deadline }
    func minutesLeft(now: Date = Date()) -> Int {
        max(0, Int(ceil(deadline.timeIntervalSince(now) / 60)))
    }
}

final class CatTeacher: NSObject, NSApplicationDelegate {
    private var clock = WaterClock()
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private let message = NSTextField(labelWithString: "")
    private var timer: Timer?
    private var reminded = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "🐱"
        statusItem.button?.target = self
        statusItem.button?.action = #selector(togglePopover)
        statusItem.button?.setAccessibilityLabel("猫の先生・水分補給")

        let controller = NSViewController()
        controller.view = NSView(frame: NSRect(x: 0, y: 0, width: 280, height: 175))
        let title = NSTextField(labelWithString: "🐱 猫の先生")
        title.font = .boldSystemFont(ofSize: 18)
        message.alignment = .center
        let drink = NSButton(title: "飲んだよ（また1時間）", target: self, action: #selector(drank))
        drink.bezelStyle = .rounded
        let quit = NSButton(title: "おやすみ（終了）", target: self, action: #selector(quitApp))
        quit.bezelStyle = .rounded
        let stack = NSStackView(views: [title, message, drink, quit])
        stack.orientation = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        controller.view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: controller.view.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: controller.view.centerYAnchor)
        ])
        popover.contentViewController = controller
        popover.behavior = .transient
        clock = WaterClock()
        refresh()
        timer = Timer(timeInterval: 1, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        RunLoop.main.add(timer!, forMode: .common)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(tick), name: NSWorkspace.didWakeNotification, object: nil
        )
    }

    private func refresh() {
        let due = clock.isDue()
        message.stringValue = due ? "水を飲もう 💧" : "次のお水まで、あと\(clock.minutesLeft())分"
        statusItem.button?.title = due ? "🐱💧" : "🐱"
        statusItem.button?.toolTip = due ? "水を飲もう" : message.stringValue
    }

    @objc private func tick() {
        refresh()
        if clock.isDue() && !reminded {
            reminded = true
            showPopover()
        }
    }

    private func showPopover() {
        guard let button = statusItem.button, !popover.isShown else { return }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }

    @objc private func togglePopover() {
        refresh()
        if popover.isShown { popover.performClose(nil) } else { showPopover() }
    }

    @objc private func drank() {
        clock.drank()
        reminded = false
        refresh()
        popover.performClose(nil)
    }

    @objc private func quitApp() { NSApp.terminate(nil) }
}

// 時刻だけを進めて、1時間の境界・押し直し・復帰後の期限超過を確認する。
if CommandLine.arguments.contains("--check-timer") {
    let start = Date(timeIntervalSince1970: 0)
    var clock = WaterClock(now: start)
    precondition(!clock.isDue(now: start.addingTimeInterval(3599)))
    precondition(clock.isDue(now: start.addingTimeInterval(3600)))
    precondition(clock.isDue(now: start.addingTimeInterval(7200)))
    clock.drank(now: start.addingTimeInterval(4000))
    precondition(!clock.isDue(now: start.addingTimeInterval(7599)))
    precondition(clock.isDue(now: start.addingTimeInterval(7600)))
    print("タイマー確認OK")
} else {
    let executable = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL
    let lockPath = executable.deletingLastPathComponent().appendingPathComponent("instance.lock").path
    let lockFD = Darwin.open(lockPath, O_CREAT | O_RDWR, S_IRUSR | S_IWUSR)
    guard lockFD >= 0 else { fatalError("起動用ファイルを開けませんでした") }
    let acquired = flock(lockFD, LOCK_EX | LOCK_NB) == 0
    if CommandLine.arguments.contains("--status") {
        print(acquired ? "猫の先生はおやすみ中です。" : "猫の先生は起きています。")
        exit(acquired ? 1 : 0)
    }
    guard acquired else {
        print("猫の先生は起きています。")
        exit(0)
    }
    let app = NSApplication.shared
    let delegate = CatTeacher()
    app.delegate = delegate
    app.run()
}
