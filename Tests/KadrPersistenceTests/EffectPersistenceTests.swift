import Testing
import Foundation
import CoreImage
import Kadr
@testable import KadrPersistence

/// Effects in documents (0.7, kadr 1.5): identified effects save and open, unknown ones
/// are kept, unidentified ones are reported, and a document with effects is schema 2.
struct EffectPersistenceTests {

    /// An effect from outside kadr, as an app or kadr-pro would write one.
    struct Grain: IdentifiedEffect, VideoEffectRenderer, Equatable {
        static let typeID: EffectTypeID = "com.example.grain"
        var amount: Double
        func render(_ image: CIImage, context: EffectContext) -> CIImage { image }
    }

    /// An effect that can't say what it is.
    struct Anonymous: VideoEffect, VideoEffectRenderer {
        func render(_ image: CIImage, context: EffectContext) -> CIImage { image }
    }

    private let crop = CropEffect(position: .normalized(x: 0.25, y: 0.25), size: .normalized(width: 0.5, height: 0.5), anchor: .topLeft)

    private func roundTrip(_ video: Video, effects: EffectRegistry = .standard, images: (any ImageStore)? = nil) throws -> Video {
        try KadrCoding.video(from: try KadrCoding.data(for: video, images: images), images: images, effects: effects)
    }

    private func clip(_ video: Video, _ index: Int = 0) throws -> VideoClip {
        try #require(video.clips[index] as? VideoClip)
    }

    // MARK: - Saving and opening

    @Test func cropRoundTripsOnEveryKindOfClip() throws {
        let store = try FileImageStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent("effects-\(UUID().uuidString)"))
        let video = Video {
            VideoClip(url: .fixture("a.mov")).crop(at: crop.position, size: crop.size, anchor: crop.anchor)
            ImageClip(TestImages.solid(), duration: 1).effect(crop)
            TitleSequence("Hi", duration: 1).effect(crop)
            Track(at: 0) { VideoClip(url: .fixture("b.mov")) }.effect(crop)
        }.effect(crop)
        let opened = try roundTrip(video, images: store)

        #expect(try clip(opened).effects.first as? CropEffect == crop)
        #expect((opened.clips[1] as? ImageClip)?.effects.first as? CropEffect == crop)
        #expect((opened.clips[2] as? TitleSequence)?.effects.first as? CropEffect == crop)
        #expect((opened.clips[3] as? Track)?.effects.first as? CropEffect == crop)
        #expect(opened.effects.first as? CropEffect == crop)
    }

    @Test func maskRoundTripsThroughTheImageStore() throws {
        let store = try FileImageStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent("effects-\(UUID().uuidString)"))
        let mask = CIImage(color: .white).cropped(to: CGRect(x: 0, y: 0, width: 16, height: 8))
        let opened = try roundTrip(Video { VideoClip(url: .fixture("a.mov")).mask(mask) }, images: store)
        let saved = try #require(try clip(opened).effects.first as? MaskEffect)
        #expect(saved.mask.extent.size == CGSize(width: 16, height: 8))
    }

    @Test func aMaskWithoutAnImageStoreIsReported() {
        let mask = CIImage(color: .white).cropped(to: CGRect(x: 0, y: 0, width: 16, height: 8))
        let lost = KadrCoding.lossyContent(in: Video { VideoClip(url: .fixture("a.mov")).mask(mask) })
        #expect(lost.map(\.kind) == [.image])
    }

    @Test func aRegisteredEffectOpensAsItself() throws {
        let video = Video { VideoClip(url: .fixture("a.mov")).effect(Grain(amount: 0.3)) }
        let opened = try roundTrip(video, effects: EffectRegistry.standard.registering(Grain.self))
        #expect(try clip(opened).effects.first as? Grain == Grain(amount: 0.3))
    }

    @Test func anUnknownEffectIsKeptAndWrittenBackUnchanged() throws {
        // Saved by an app that knows Grain, opened and saved by one that doesn't.
        let first = try KadrCoding.data(for: Video { VideoClip(url: .fixture("a.mov")).effect(Grain(amount: 0.3)) })
        let opened = try KadrCoding.video(from: first)
        let preserved = try #require(try clip(opened).effects.first as? PreservedEffect)
        #expect(preserved.data.type == "com.example.grain")
        let second = try KadrCoding.data(for: opened)
        #expect(second == first)

        // And the first app opens it as Grain again.
        let reopened = try KadrCoding.video(from: second, effects: EffectRegistry.standard.registering(Grain.self))
        #expect(try clip(reopened).effects.first as? Grain == Grain(amount: 0.3))
    }

    @Test func orderIsKept() throws {
        let video = Video {
            VideoClip(url: .fixture("a.mov")).effect(Grain(amount: 1)).effect(crop).effect(Grain(amount: 2))
        }
        let effects = try clip(try roundTrip(video, effects: EffectRegistry.standard.registering(Grain.self))).effects
        #expect(effects.count == 3)
        #expect(effects[0] as? Grain == Grain(amount: 1))
        #expect(effects[1] as? CropEffect == crop)
        #expect(effects[2] as? Grain == Grain(amount: 2))
    }

    // MARK: - What can't be saved

    @Test func anUnidentifiedEffectIsReportedNotDropped() throws {
        let video = Video { VideoClip(url: .fixture("a.mov")).id("hero").effect(Anonymous()) }
        let lost = KadrCoding.lossyContent(in: video)
        #expect(lost.map(\.kind) == [.effect])
        #expect(lost.first?.location == "clip “hero”")
        #expect(throws: PersistenceError.self) { _ = try KadrCoding.encode(video) }
        // On request, it's left out and the rest is saved.
        let document = try KadrCoding.encode(video, allowingLoss: true)
        #expect(document.schema == 1)
    }

    @Test func aBadlyEncodedRegisteredEffectIsMalformed() throws {
        var document = try KadrCoding.encode(Video { VideoClip(url: .fixture("a.mov")).effect(Grain(amount: 1)) })
        guard case .video(var data) = document.video.clips[0] else { Issue.record("expected a video clip"); return }
        data.effects = [EffectData(type: "com.example.grain", parameters: .string("nonsense"))]
        document = KadrDocument(schema: 2, video: VideoData(
            clips: [.video(data)], audioTracks: [], preset: document.video.preset, overlays: [],
            crop: nil, quality: document.video.quality, captions: []
        ))
        #expect(throws: PersistenceError.self) {
            _ = try KadrCoding.decode(document, effects: EffectRegistry.standard.registering(Grain.self))
        }
    }

    // MARK: - The document

    @Test func documentsWithoutEffectsAreUnchanged() throws {
        let data = try KadrCoding.data(for: Video { VideoClip(url: .fixture("a.mov")) })
        let text = String(decoding: data, as: UTF8.self)
        #expect(!text.contains("effects"))
        #expect(text.contains("\"schema\":1"))
    }

    @Test func aDocumentWithEffectsIsSchemaTwo() throws {
        let data = try KadrCoding.data(for: Video { VideoClip(url: .fixture("a.mov")).effect(crop) })
        let text = String(decoding: data, as: UTF8.self)
        #expect(text.contains("\"schema\":2"))
        #expect(text.contains("\"type\":\"kadr.crop\""))
    }
}
