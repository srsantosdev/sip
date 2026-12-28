import AppKit
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let durations: [(title: String, seconds: Int)] = [
        ("30 minutos", 30 * 60),
        ("1 hora", 60 * 60),
        ("2 horas", 2 * 60 * 60),
        ("4 horas", 4 * 60 * 60),
        ("Indefinidamente", 0),
    ]

    private let keepAwake = KeepAwake()
    private let agents = AgentMonitor()
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let defaults = UserDefaults.standard

    private var mode: KeepAwake.Mode {
        get { defaults.string(forKey: "mode").flatMap(KeepAwake.Mode.init) ?? .display }
        set { defaults.set(newValue.rawValue, forKey: "mode") }
    }

    private var duration: Int {
        get { max(0, defaults.integer(forKey: "duration")) }
        set { defaults.set(newValue, forKey: "duration") }
    }

    private var followsAgents: Bool {
        get { defaults.bool(forKey: "agents") }
        set { defaults.set(newValue, forKey: "agents") }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let button = statusItem.button {
            button.target = self
            button.action = #selector(clicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        keepAwake.onChange = { [weak self] in self?.updateIcon() }
        agents.onChange = { [weak self] in
            guard let self else { return }
            self.keepAwake.setAutomatic(self.agents.count > 0, mode: self.mode)
        }
        updateIcon()
        if followsAgents {
            try? AgentHooks.installHelper(in: AgentMonitor.root)
            agents.start()
        }
    }

    private func updateIcon() {
        let status: String
        if !keepAwake.isActive {
            status = "Sip: desativado"
        } else if !keepAwake.isManual {
            status = agents.count == 1 ? "Sip: ativado por 1 agente" : "Sip: ativado por \(agents.count) agentes"
        } else if let end = keepAwake.endDate {
            status = "Sip: ativado até \(end.formatted(date: .omitted, time: .shortened))"
        } else {
            status = "Sip: ativado"
        }
        let symbol = keepAwake.isActive ? "cup.and.saucer.fill" : "cup.and.saucer"
        statusItem.button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: status)
        statusItem.button?.toolTip = status
    }

    // MARK: - Cliques

    @objc private func clicked() {
        let event = NSApp.currentEvent
        let wantsMenu = event?.type == .rightMouseUp
            || (event?.type == .leftMouseUp && event?.modifierFlags.contains(.control) == true)
        if wantsMenu {
            showMenu()
        } else if keepAwake.isActive {
            agents.dismiss()
            keepAwake.stop()
        } else {
            keepAwake.start(mode: mode, duration: TimeInterval(duration))
        }
    }

    /// O menu só fica associado ao item enquanto está aberto; senão o clique esquerdo também o abriria.
    private func showMenu() {
        statusItem.menu = makeMenu()
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    // MARK: - Menu

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(item("Manter tela ligada", #selector(selectMode), value: KeepAwake.Mode.display.rawValue, checked: mode == .display))
        menu.addItem(item("Manter apenas o sistema acordado", #selector(selectMode), value: KeepAwake.Mode.system.rawValue, checked: mode == .system))
        menu.addItem(.separator())

        let submenu = NSMenu()
        for option in Self.durations {
            submenu.addItem(item(option.title, #selector(selectDuration), value: option.seconds, checked: option.seconds == duration))
        }
        let durationItem = NSMenuItem(title: "Duração", action: nil, keyEquivalent: "")
        durationItem.submenu = submenu
        menu.addItem(durationItem)
        menu.addItem(.separator())

        menu.addItem(item("Manter acordado com agentes", #selector(toggleAgents), checked: followsAgents))

        let login = item("Iniciar com o macOS", #selector(toggleLogin))
        switch SMAppService.mainApp.status {
        case .enabled: login.state = .on
        case .requiresApproval: login.state = .mixed
        default: login.state = .off
        }
        menu.addItem(login)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Sair", action: #selector(NSApplication.terminate), keyEquivalent: "q"))
        return menu
    }

    private func item(_ title: String, _ action: Selector, value: Any? = nil, checked: Bool = false) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.representedObject = value
        item.state = checked ? .on : .off
        return item
    }

    @objc private func selectMode(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let selected = KeepAwake.Mode(rawValue: raw) else { return }
        mode = selected
        keepAwake.change(mode: selected)
    }

    @objc private func selectDuration(_ sender: NSMenuItem) {
        guard let seconds = sender.representedObject as? Int else { return }
        duration = seconds
        // Se já estiver ativo, a nova duração passa a contar a partir de agora.
        if keepAwake.isManual {
            keepAwake.start(mode: mode, duration: TimeInterval(seconds))
        }
    }

    @objc private func toggleAgents() {
        let install = !followsAgents
        if install {
            do {
                try AgentHooks.installHelper(in: AgentMonitor.root)
            } catch {
                showAlert("Não foi possível ativar os agentes", error.localizedDescription)
                return
            }
            agents.start()
        } else {
            agents.stop()
        }
        followsAgents = install

        let home = AgentMonitor.root.deletingLastPathComponent()
        AgentHooks.apply(install: install, home: home) { [weak self] result in
            self?.report(result, installed: install)
        }
    }

    private func report(_ result: AgentHooks.Result, installed: Bool) {
        var lines = result.failed
        if installed {
            if result.ok.isEmpty {
                lines.insert("Nenhuma ferramenta foi configurada.", at: 0)
            } else {
                lines.insert("Configurados: \(result.ok.joined(separator: ", ")).", at: 0)
                lines.append("Reinicie as sessões que já estavam abertas.")
            }
            if result.ok.contains("Codex") { lines.append("No Codex, aprove os hooks do Sip em /hooks.") }
        }
        guard !lines.isEmpty else { return }
        showAlert(installed ? "Manter acordado com agentes" : "Alguns hooks não foram removidos", lines.joined(separator: "\n\n"))
    }

    private func showAlert(_ title: String, _ text: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        alert.runModal()
    }

    @objc private func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            switch service.status {
            case .enabled: try service.unregister()
            case .requiresApproval: SMAppService.openSystemSettingsLoginItems()
            default: try service.register()
            }
        } catch {
            showAlert("Não foi possível alterar o início automático", error.localizedDescription)
        }
    }
}
