import Compression
import CoreGraphics
import Foundation

/// Pacote compacto: o mesmo JSON, comprimido e com um byte de marca na frente.
///
/// A foto da Disputa com 4 sapos tem perto de 5 KB em JSON e viaja em quatro pedaços;
/// se um se perde no Wi-Fi, a foto inteira se perde. Compacta, cabe em um só.
///
/// Só vai para aparelhos que disseram no `hello` que sabem ler. Quem está com uma
/// versão anterior do app continua recebendo o JSON.
enum CompactPacket {
    /// JSON sempre começa com `{`, então a marca não se confunde com um pacote comum.
    private static let marker: UInt8 = 1
    /// Pacote que já cabe folgado em um pedaço vai como está.
    static let minBytes = 600

    /// `nil` se não vale a pena.
    static func pack(_ json: Data) -> Data? {
        guard json.count >= minBytes else { return nil }
        var packed = Data(count: json.count)
        let size = packed.withUnsafeMutableBytes { target in
            json.withUnsafeBytes { source in
                compression_encode_buffer(
                    target.bindMemory(to: UInt8.self).baseAddress!, target.count,
                    source.bindMemory(to: UInt8.self).baseAddress!, source.count, nil, COMPRESSION_ZLIB
                )
            }
        }
        guard size > 0 else { return nil }
        return Data([marker]) + packed.prefix(size)
    }

    static func isPacked(_ data: Data) -> Bool { data.first == marker }

    /// `nil` se veio estragado ou se passa de `limit` bytes depois de aberto.
    static func unpack(_ data: Data, limit: Int) -> Data? {
        let body = Data(data.dropFirst())
        guard !body.isEmpty else { return nil }
        var json = Data(count: limit + 1)
        let size = json.withUnsafeMutableBytes { target in
            body.withUnsafeBytes { source in
                compression_decode_buffer(
                    target.bindMemory(to: UInt8.self).baseAddress!, target.count,
                    source.bindMemory(to: UInt8.self).baseAddress!, source.count, nil, COMPRESSION_ZLIB
                )
            }
        }
        guard size > 0, size <= limit else { return nil }
        return json.prefix(size)
    }
}

// MARK: - Casas decimais

private extension Double {
    /// Quatro casas: um décimo de milésimo da lagoa, ou de segundo. Ninguém vê a diferença.
    var short: Double { (self * 10_000).rounded() / 10_000 }
}

private extension CGPoint {
    var short: CGPoint { CGPoint(x: Double(x).short, y: Double(y).short) }
}

extension MatchSnapshot {
    /// A mesma foto sem as casas decimais que só ocupam espaço.
    var shortened: MatchSnapshot {
        var copy = self
        copy.clock = clock.short
        for index in copy.players.indices { copy.players[index].position = players[index].position.short }
        for index in copy.pads.indices {
            copy.pads[index].position = pads[index].position.short
            copy.pads[index].radius = CGFloat(Double(pads[index].radius).short)
        }
        copy.jumps = jumps.mapValues {
            Jump(fromPadId: $0.fromPadId, toPadId: $0.toPadId, origin: $0.origin.short, start: $0.start.short, aimedAtCenter: $0.aimedAtCenter)
        }
        copy.padBirth = padBirth.mapValues(\.short)
        copy.sinkDeadlines = sinkDeadlines.mapValues(\.short)
        copy.effects = effects.map {
            PondEffect(id: $0.id, kind: $0.kind, position: $0.position.short, start: $0.start.short)
        }
        for index in copy.fireflies.indices {
            copy.fireflies[index].from = fireflies[index].from.short
            copy.fireflies[index].to = fireflies[index].to.short
            copy.fireflies[index].departedAt = fireflies[index].departedAt.short
            copy.fireflies[index].flightDuration = fireflies[index].flightDuration.short
            copy.fireflies[index].perchedUntil = fireflies[index].perchedUntil?.short
        }
        return copy
    }
}
