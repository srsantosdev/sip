import Foundation

/// Acompanha as tarefas dos agentes pelos arquivos que o `sip-hook` cria em ~/.sip/sessions.
/// Reage a três eventos: mudança na pasta, fim do processo do agente e expiração. Sem polling.
@MainActor
final class AgentMonitor {
    /// Sessões sem nenhum sinal por esse tempo são consideradas abandonadas.
    private static let timeout: TimeInterval = 2 * 60 * 60

    static let root = URL(fileURLWithPath: ProcessInfo.processInfo.environment["HOME"] ?? NSHomeDirectory())
        .appendingPathComponent(".sip")
    private let folder = AgentMonitor.root.appendingPathComponent("sessions")

    var onChange: (() -> Void)?
    /// Tarefas em andamento que o usuário não dispensou.
    private(set) var count = 0

    private var folderSource: DispatchSourceFileSystemObject?
    private var processes: [pid_t: DispatchSourceProcess] = [:]
    private var expiry: DispatchSourceTimer?
    private var current: Set<String> = []
    private var dismissed: Set<String> = []

    func start() {
        guard folderSource == nil else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let descriptor = open(folder.path, O_EVTONLY)
        guard descriptor >= 0 else {
            NSLog("Sip: não foi possível observar %@", folder.path)
            return
        }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: descriptor, eventMask: [.write, .delete, .rename], queue: .main)
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                guard let self, let source = self.folderSource else { return }
                if source.data.isDisjoint(with: [.delete, .rename]) {
                    self.reload()
                } else {
                    // A pasta foi removida: recria e volta a observar.
                    self.stop()
                    self.start()
                }
            }
        }
        source.setCancelHandler { close(descriptor) }
        source.resume()
        folderSource = source
        reload()
    }

    func stop() {
        folderSource?.cancel()
        folderSource = nil
        processes.values.forEach { $0.cancel() }
        processes = [:]
        expiry?.cancel()
        expiry = nil
        current = []
        dismissed = []
        update()
    }

    /// Ignora as tarefas atuais; uma nova tarefa volta a contar.
    func dismiss() {
        dismissed = current
        update()
    }

    private func reload() {
        let keys: Set<URLResourceKey> = [.contentModificationDateKey]
        let files = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles)) ?? []

        var found: Set<String> = []
        var pids: Set<pid_t> = []
        var nextExpiry: Date?
        for file in files {
            // Um arquivo pode sumir entre a listagem e a leitura: nesse caso a tarefa terminou.
            guard let content = try? String(contentsOf: file, encoding: .utf8),
                  let signal = try? file.resourceValues(forKeys: keys).contentModificationDate else { continue }
            let pid = content.split(separator: " ").first.flatMap { pid_t($0) } ?? 0
            let expires = signal.addingTimeInterval(Self.timeout)
            guard expires > Date(), pid == 0 || Self.isRunning(pid, since: signal) else {
                try? FileManager.default.removeItem(at: file)
                continue
            }
            // O conteúdo traz o início, então cada nova tarefa da mesma sessão é distinta.
            found.insert("\(file.lastPathComponent) \(content)")
            if pid > 0 { pids.insert(pid) }
            nextExpiry = min(nextExpiry ?? expires, expires)
        }

        current = found
        dismissed.formIntersection(found)
        watch(pids)
        schedule(nextExpiry)
        update()
    }

    private func update() {
        let new = current.subtracting(dismissed).count
        guard new != count else { return }
        count = new
        onChange?()
    }

    private func watch(_ pids: Set<pid_t>) {
        for (pid, source) in processes where !pids.contains(pid) {
            source.cancel()
            processes[pid] = nil
        }
        for pid in pids where processes[pid] == nil {
            let source = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: .main)
            source.setEventHandler { [weak self] in
                MainActor.assumeIsolated { self?.reload() }
            }
            source.resume()
            processes[pid] = source
        }
    }

    private func schedule(_ date: Date?) {
        expiry?.cancel()
        expiry = nil
        guard let date else { return }
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(wallDeadline: .now() + max(1, date.timeIntervalSinceNow), leeway: .seconds(30))
        // Os sinais só atualizam o mtime; ao vencer, reload() relê e reagenda se preciso.
        timer.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.reload() }
        }
        timer.resume()
        expiry = timer
    }

    /// Verdadeiro se o processo existe e já existia no último sinal (evita confundir PID reutilizado).
    private static func isRunning(_ pid: pid_t, since signal: Date) -> Bool {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&mib, 4, &info, &size, nil, 0) == 0, size > 0,
              info.kp_proc.p_stat != UInt8(SZOMB) else { return false }
        return TimeInterval(info.kp_proc.p_starttime.tv_sec) <= signal.timeIntervalSince1970 + 1
    }
}
