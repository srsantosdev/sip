import Foundation

// Uso: sip-hook start|touch|stop   (JSON do hook no stdin)
//
// Cada tarefa em andamento é um arquivo em ~/.sip/sessions:
//   nome     = id da sessão
//   conteúdo = "<pid do agente> <início>"
//   mtime    = último sinal
//
// Nunca escreve no stdout (alguns agentes o inserem no contexto) e sempre sai com 0.

/// Lê o stdin sem confiar no EOF: alguns agentes deixam o pipe aberto.
func readPayload() -> [String: Any] {
    var data = Data()
    var buffer = [UInt8](repeating: 0, count: 65536)
    let deadline = Date(timeIntervalSinceNow: 1)
    while true {
        var fd = pollfd(fd: 0, events: Int16(POLLIN), revents: 0)
        let left = Int32(max(0, deadline.timeIntervalSinceNow * 1000))
        guard poll(&fd, 1, left) > 0 else { break }
        let count = read(0, &buffer, buffer.count)
        guard count > 0 else { break }
        data.append(contentsOf: buffer[0..<count])
        if data.last(where: { $0 > 32 }) == UInt8(ascii: "}"),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            return json
        }
    }
    return [:]
}

/// Sobe a árvore de processos, pulando os shells que executam o hook, até o agente.
func agentPID() -> pid_t {
    let shells: Set<String> = ["sh", "bash", "zsh", "dash", "fish", "env"]
    var pid = getppid()
    while pid > 1 {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&mib, 4, &info, &size, nil, 0) == 0, size > 0 else { return 0 }
        let name = withUnsafeBytes(of: info.kp_proc.p_comm) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        guard shells.contains(name) else { return pid }
        pid = info.kp_eproc.e_ppid
    }
    return 0
}

guard CommandLine.arguments.count > 1 else { exit(0) }
var action = CommandLine.arguments[1]
let payload = readPayload()
let pid = agentPID()

let rawID = ["session_id", "sessionId", "conversation_id", "conversationId"]
    .lazy.compactMap { payload[$0] as? String }.first { !$0.isEmpty } ?? "pid-\(pid)"
let id = String(rawID.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) && $0.isASCII ? Character($0) : "-" }.prefix(100))

// O turno principal terminou, mas ainda há subagentes trabalhando em segundo plano.
if action == "stop", let tasks = payload["background_tasks"] as? [[String: Any]],
   tasks.contains(where: { ["subagent", "workflow"].contains($0["type"] as? String) }) {
    action = "touch"
}

let home = ProcessInfo.processInfo.environment["HOME"] ?? NSHomeDirectory()
let sessions = URL(fileURLWithPath: home).appendingPathComponent(".sip/sessions")
let file = sessions.appendingPathComponent(id)

switch action {
case "stop":
    unlink(file.path)
case "touch" where utimes(file.path, nil) == 0:
    break
case "start", "touch":
    try? FileManager.default.createDirectory(at: sessions, withIntermediateDirectories: true)
    // Atômico: cria um temporário oculto e renomeia; o app só enxerga o arquivo completo.
    let temp = sessions.appendingPathComponent(".\(id).\(getpid())")
    try? "\(pid) \(Date().timeIntervalSince1970)".write(to: temp, atomically: false, encoding: .utf8)
    rename(temp.path, file.path)
default:
    break
}
