import Foundation
import IOKit.pwr_mgt

/// Mantém o Mac acordado com uma power assertion do IOKit, a mesma API usada pelo `caffeinate`.
/// Se o processo morrer, o sistema libera a assertion automaticamente.
@MainActor
final class KeepAwake {
    enum Mode: String {
        case display
        case system

        var assertionType: CFString {
            switch self {
            case .display: return kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString
            case .system: return kIOPMAssertionTypePreventUserIdleSystemSleep as CFString
            }
        }
    }

    var onChange: (() -> Void)?
    private(set) var endDate: Date?
    private(set) var isManual = false
    private(set) var isAutomatic = false
    var isActive: Bool { assertion != nil }

    private var assertion: IOPMAssertionID?
    private var timer: DispatchSourceTimer?

    /// Ativação pelo usuário. `duration` em segundos; 0 significa indefinidamente.
    func start(mode: Mode, duration: TimeInterval) {
        guard acquire(mode) else { return }
        isManual = true
        schedule(duration)
        onChange?()
    }

    /// Encerra só a ativação do usuário; continua acordado se houver agentes trabalhando.
    func stop() {
        isManual = false
        schedule(0)
        releaseIfUnused()
        onChange?()
    }

    /// Ativação enquanto houver agentes trabalhando, independente da manual.
    func setAutomatic(_ on: Bool, mode: Mode) {
        isAutomatic = on && (isActive || acquire(mode))
        releaseIfUnused()
        onChange?()
    }

    /// Troca o modo sem reiniciar a contagem.
    func change(mode: Mode) {
        guard isActive, acquire(mode) else { return }
        onChange?()
    }

    private func releaseIfUnused() {
        guard !isManual, !isAutomatic, let assertion else { return }
        IOPMAssertionRelease(assertion)
        self.assertion = nil
    }

    private func acquire(_ mode: Mode) -> Bool {
        var id = IOPMAssertionID(0)
        let result = IOPMAssertionCreateWithName(
            mode.assertionType,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "Sip mantendo o Mac acordado" as CFString,
            &id
        )
        guard result == kIOReturnSuccess else {
            NSLog("Sip: falha ao criar power assertion (0x%x)", result)
            return false
        }
        // Libera a anterior só depois de obter a nova, sem intervalo desprotegido.
        if let assertion { IOPMAssertionRelease(assertion) }
        assertion = id
        return true
    }

    private func schedule(_ duration: TimeInterval) {
        timer?.cancel()
        timer = nil
        endDate = nil
        guard duration > 0 else { return }

        // Disparo único em relógio real: o tempo em repouso (ex.: tampa fechada) também conta.
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(wallDeadline: .now() + duration, leeway: .seconds(1))
        timer.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.stop() }
        }
        timer.resume()
        self.timer = timer
        endDate = Date(timeIntervalSinceNow: duration)
    }
}
