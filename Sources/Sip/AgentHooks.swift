import Foundation

/// Instala e remove os hooks nas ferramentas de agentes.
enum AgentHooks {
    struct Result: Decodable {
        var ok: [String] = []
        var failed: [String] = []
    }

    /// Copia o `sip-hook` para um caminho fixo, que continua válido se o app mudar de pasta.
    static func installHelper(in root: URL) throws {
        guard let source = Bundle.main.url(forAuxiliaryExecutable: "sip-hook") else {
            throw CocoaError(.fileNoSuchFile)
        }
        let target = root.appendingPathComponent("sip-hook")
        let files = FileManager.default
        if files.contentsEqual(atPath: source.path, andPath: target.path) { return }
        try files.createDirectory(at: root, withIntermediateDirectories: true)
        let temp = root.appendingPathComponent(".sip-hook.new")
        try? files.removeItem(at: temp)
        try files.copyItem(at: source, to: temp)
        guard rename(temp.path, target.path) == 0 else { throw CocoaError(.fileWriteUnknown) }
    }

    /// Roda o agents.js uma única vez, fora do app, para não carregar um motor JavaScript aqui.
    static func apply(install: Bool, home: URL, completion: @escaping @MainActor (Result) -> Void) {
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-l", "JavaScript", Bundle.main.path(forResource: "agents", ofType: "js") ?? "",
                             install ? "install" : "uninstall", home.path]
        process.standardOutput = output
        process.terminationHandler = { _ in
            let data = output.fileHandleForReading.readDataToEndOfFile()
            let result = (try? JSONDecoder().decode(Result.self, from: data))
                ?? Result(failed: ["O instalador de hooks falhou."])
            DispatchQueue.main.async { completion(result) }
        }
        do {
            try process.run()
        } catch {
            process.terminationHandler = nil
            let result = Result(failed: [error.localizedDescription])
            DispatchQueue.main.async { completion(result) }
        }
    }
}
