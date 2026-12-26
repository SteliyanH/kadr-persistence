import CoreImage
import Foundation
import Kadr
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Any JSON value, so an effect's saved parameters can be kept as they were written,
/// even by a version that doesn't know the effect.
public indirect enum JSONValue: Codable, Sendable, Equatable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() { self = .null }
        else if let value = try? container.decode(Bool.self) { self = .bool(value) }
        else if let value = try? container.decode(Double.self) { self = .number(value) }
        else if let value = try? container.decode(String.self) { self = .string(value) }
        else if let value = try? container.decode([JSONValue].self) { self = .array(value) }
        else { self = .object(try container.decode([String: JSONValue].self)) }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }
}

/// A saved effect: its type, and its parameters or its image.
public struct EffectData: Codable, Sendable, Equatable {
    /// The effect's ``Kadr/EffectTypeID``, such as `"kadr.crop"`.
    public let type: String
    /// The effect's parameters as it encodes them, for an ``Kadr/IdentifiedEffect``.
    public let parameters: JSONValue?
    /// An image token, for a ``Kadr/MaskEffect``.
    public let imageToken: String?

    public init(type: String, parameters: JSONValue? = nil, imageToken: String? = nil) {
        self.type = type
        self.parameters = parameters
        self.imageToken = imageToken
    }
}

/// An effect a document named that this app doesn't know: its type isn't in the
/// ``EffectRegistry`` it was opened with.
///
/// It's kept, not dropped: it draws nothing, and saving the project writes it back
/// exactly as it was read. So a project made in an app with a Pro effect survives being
/// opened and saved by an app without it.
public struct PreservedEffect: VideoEffect, VideoEffectRenderer, Equatable {
    /// What the document held.
    public let data: EffectData

    public init(_ data: EffectData) { self.data = data }

    public func render(_ image: CIImage, context: EffectContext) -> CIImage { image }
}

/// Which effect types a document can be opened with: from an ``Kadr/EffectTypeID`` to
/// the ``Kadr/IdentifiedEffect`` that decodes it.
///
/// ```swift
/// var effects = EffectRegistry.standard
/// effects.register(FilmGrain.self)
/// let video = try KadrCoding.video(from: data, images: store, effects: effects)
/// ```
///
/// Saving needs no registry: an ``Kadr/IdentifiedEffect`` names its own type and
/// encodes itself. A type the registry doesn't know is opened as a
/// ``PreservedEffect``. Added in 0.7.
public struct EffectRegistry: Sendable {
    private var decoders: [String: @Sendable (Data) throws -> any VideoEffect] = [:]

    public init() {}

    /// kadr's own: ``Kadr/CropEffect`` and ``Kadr/ShapeMaskEffect``. (``Kadr/MaskEffect``
    /// is read from its image.)
    public static var standard: EffectRegistry {
        var registry = EffectRegistry()
        registry.register(CropEffect.self)
        registry.register(ShapeMaskEffect.self)
        return registry
    }

    public mutating func register<Effect: IdentifiedEffect>(_ type: Effect.Type) {
        decoders[Effect.typeID.rawValue] = { data in try JSONDecoder().decode(Effect.self, from: data) }
    }

    /// A copy with `type` registered too.
    public func registering<Effect: IdentifiedEffect>(_ type: Effect.Type) -> EffectRegistry {
        var copy = self
        copy.register(type)
        return copy
    }

    func decoder(for type: String) -> (@Sendable (Data) throws -> any VideoEffect)? {
        decoders[type]
    }
}

extension KadrCoding {

    /// The saved form of `effects`, or `nil` without any. An effect that is neither an
    /// ``Kadr/IdentifiedEffect`` nor kadr's mask is recorded as lost.
    static func effectsData(_ effects: [any VideoEffect], at location: String, _ context: inout EncodeContext) throws -> [EffectData]? {
        guard !effects.isEmpty else { return nil }
        var saved: [EffectData] = []
        for effect in effects {
            switch effect {
            case let preserved as PreservedEffect:
                saved.append(preserved.data)
            case let mask as MaskEffect:
                guard let image = platformImage(from: mask.mask) else {
                    throw PersistenceError.imageNotEncodable
                }
                if let token = try context.token(for: image, at: location) {
                    saved.append(EffectData(type: MaskEffect.typeID.rawValue, imageToken: token))
                }
            case let identified as any IdentifiedEffect:
                saved.append(EffectData(type: typeID(of: identified).rawValue, parameters: try parameters(of: identified)))
            default:
                context.note(.effect, at: location)
            }
        }
        context.savesEffects = context.savesEffects || !saved.isEmpty
        return saved.isEmpty ? nil : saved
    }

    private static func typeID<Effect: IdentifiedEffect>(of effect: Effect) -> EffectTypeID { Effect.typeID }

    private static func parameters<Effect: IdentifiedEffect>(of effect: Effect) throws -> JSONValue {
        try JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(effect))
    }

    /// The effects a document saved, in order. An unknown type becomes a
    /// ``PreservedEffect``.
    static func effects(from data: [EffectData]?, _ context: DecodeContext) throws -> [any VideoEffect] {
        guard let data else { return [] }
        return try data.map { saved in
            if saved.type == MaskEffect.typeID.rawValue, let token = saved.imageToken {
                let image = try context.image(for: token)
                guard let mask = ciImage(from: image) else {
                    throw PersistenceError.malformed("A mask's image can't be read.")
                }
                return MaskEffect(mask: mask)
            }
            guard let decode = context.effects.decoder(for: saved.type) else { return PreservedEffect(saved) }
            do {
                return try decode(JSONEncoder().encode(saved.parameters ?? .null))
            } catch {
                throw PersistenceError.malformed("The \(saved.type) effect's parameters can't be read.")
            }
        }
    }

    private static func platformImage(from image: CIImage) -> PlatformImage? {
        guard !image.extent.isInfinite,
              let cgImage = CIContext().createCGImage(image, from: image.extent) else { return nil }
        #if canImport(UIKit)
        return UIImage(cgImage: cgImage)
        #else
        return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
        #endif
    }

    private static func ciImage(from image: PlatformImage) -> CIImage? {
        #if canImport(UIKit)
        return image.cgImage.map { CIImage(cgImage: $0) }
        #else
        return image.cgImage(forProposedRect: nil, context: nil, hints: nil).map { CIImage(cgImage: $0) }
        #endif
    }
}
