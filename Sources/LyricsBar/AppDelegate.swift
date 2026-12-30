import AppKit
import Combine

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let session = Session()
    private var status: NSStatusItem!
    private var strip: LyricStrip!
    private let menu = NSMenu()
    private var observation: AnyCancellable?
    private let defaults = UserDefaults.standard
    private var controls: Bool { defaults.bool(forKey: "controls") }
    private var width: Int { [125, 168, 235].contains(defaults.integer(forKey: "width")) ? defaults.integer(forKey: "width") : 168 }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // An initial preference for our own item; subsequent Command-drags belong to the user.
        defaults.register(defaults: ["NSStatusItem Preferred Position LyricsBar": 260.0])
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        status.autosaveName = "LyricsBar"
        guard let button = status.button else { return }
        strip = LyricStrip(button)
        button.target = self
        button.action = #selector(clicked)
        button.sendAction(on: [.leftMouseDown, .rightMouseDown])
        menu.delegate = self
        observation = session.objectWillChange.receive(on: RunLoop.main).sink { [weak self] in self?.layout() }
        layout()
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(reconnect), name: NSWorkspace.didWakeNotification, object: nil)
        session.player.start()
        if CommandLine.arguments.contains("--preview") { session.togglePreview() }
    }

    private func layout() {
        let cue = LyricStrip.Cue(text: session.current, index: session.index, interval: session.interval)
        strip.update(session.item, cue: cue, width: width, controls: controls)
    }

    @objc private func clicked(_ button: NSStatusBarButton) {
        if controls, session.item != nil, let event = NSApp.currentEvent, event.type == .leftMouseDown,
           !event.modifierFlags.contains(.control), let image = button.image {
            let x = button.convert(event.locationInWindow, from: nil).x - button.bounds.midX + image.size.width * 0.5
            let key = Int(floor((x - CGFloat(width + 20)) / 22))
            let commands: [Player.Command] = [.previous, .toggle, .next]
            if commands.indices.contains(key) { session.send(commands[key]); return }
        }
        status.menu = menu
        button.performClick(nil)
        status.menu = nil
    }

    @objc private func reconnect() { session.player.start() }
    func applicationWillTerminate(_ notification: Notification) { session.player.stop() }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ title: String, _ action: Selector? = nil, tag: Int = 0, checked: Bool = false) {
            let entry = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
            entry.target = self
            entry.tag = tag
            entry.state = checked ? .on : .off
        }
        if let item = session.item {
            add([item.title, item.artist].compactMap { $0 }.joined(separator: " · "))
            if session.error != nil || session.lines.isEmpty || !item.hasClock { add(session.message) }
            add(item.playing ? "暂停" : "播放", #selector(transport), tag: 2)
            add("上一首", #selector(transport), tag: 5)
            add("下一首", #selector(transport), tag: 4)
            menu.addItem(.separator())
            if !session.preview {
                if !session.lines.isEmpty {
                    add("歌词提前 0.2 秒", #selector(adjust), tag: 1)
                    add("歌词推迟 0.2 秒", #selector(adjust), tag: -1)
                    if session.offset != 0 {
                        add(String(format: "重置时间偏移（%+.1f 秒）", session.offset), #selector(adjust))
                    }
                }
                if session.source == .local { add("移除导入的歌词副本", #selector(remove)) }
                else if session.online { add("重新匹配歌词", #selector(reload)) }
                add("为当前歌曲导入 LRC…", #selector(load))
                menu.addItem(.separator())
            }
        } else { add(session.message) }
        for (name, value) in [("紧凑", 125), ("标准", 168), ("宽松", 235)] {
            add(name, #selector(resize), tag: value, checked: value == width)
        }
        add("显示播放按钮", #selector(toggleButtons), checked: controls)
        add("在线匹配歌词", #selector(online), checked: session.online)
        menu.addItem(.separator())
        add(session.preview ? "返回正在播放" : "预览换行动效", #selector(preview))
        add("退出 LyricsBar", #selector(quit))
    }
    @objc private func transport(_ sender: NSMenuItem) { if let command = Player.Command(rawValue: sender.tag) { session.send(command) } }
    @objc private func adjust(_ sender: NSMenuItem) { session.setOffset(sender.tag == 0 ? 0 : session.offset + 0.2 * Double(sender.tag)) }
    @objc private func resize(_ sender: NSMenuItem) { defaults.set(sender.tag, forKey: "width"); layout() }
    @objc private func toggleButtons() { defaults.set(!controls, forKey: "controls"); layout() }
    @objc private func reload() { session.reload(force: true) }
    @objc private func load() { session.importLyrics() }
    @objc private func remove() { session.removeLyrics() }
    @objc private func online() { session.online.toggle() }
    @objc private func preview() { session.togglePreview() }
    @objc private func quit() { NSApp.terminate(nil) }
}
