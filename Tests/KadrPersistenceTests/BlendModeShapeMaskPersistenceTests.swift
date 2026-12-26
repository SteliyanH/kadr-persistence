import Testing
import Foundation
import Kadr
@testable import KadrPersistence

/// Blend modes and shape masks (kadr 1.6) round-trip. A blend mode makes the
/// document schema 3; a shape mask is an effect, so schema 2 is enough for it.
struct BlendModeShapeMaskPersistenceTests {

    @Test func blendModesRoundTrip() throws {
        let video = Video {
            VideoClip(url: .fixture("a.mov")).blendMode(.screen)
            ImageClip(TestImages.solid(), duration: 2).blendMode(.multiply)
            Track(at: 0) {
                VideoClip(url: .fixture("a.mov"))
                VideoClip(url: .fixture("a.mov")).blendMode(.overlay)
            }
            .blendMode(.softLight)
        }
        let store = RecordingImageStore()
        let restored = try KadrCoding.decode(KadrCoding.encode(video, images: store), images: store)
        #expect((restored.clips[0] as? VideoClip)?.blendMode == .screen)
        #expect((restored.clips[1] as? ImageClip)?.blendMode == .multiply)
        let track = try #require(restored.clips[2] as? Track)
        #expect(track.blendMode == .softLight)
        #expect((track.clips[0] as? VideoClip)?.blendMode == nil)
        #expect((track.clips[1] as? VideoClip)?.blendMode == .overlay)
    }

    @Test func aDocumentWithABlendModeIsSchemaThree() throws {
        let data = try KadrCoding.data(for: Video {
            VideoClip(url: .fixture("a.mov")).blendMode(.screen)
        })
        let text = String(decoding: data, as: UTF8.self)
        #expect(text.contains("\"schema\":3"))
        #expect(text.contains("\"blendMode\":\"screen\""))
    }

    @Test func documentsWithoutBlendModesAreUnchanged() throws {
        let data = try KadrCoding.data(for: Video { VideoClip(url: .fixture("a.mov")) })
        let text = String(decoding: data, as: UTF8.self)
        #expect(!text.contains("blendMode"))
        #expect(text.contains("\"schema\":1"))
    }

    @Test func anUnknownBlendModeIsAnError() throws {
        let data = try KadrCoding.data(for: Video {
            VideoClip(url: .fixture("a.mov")).blendMode(.screen)
        })
        let edited = String(decoding: data, as: UTF8.self)
            .replacingOccurrences(of: "\"screen\"", with: "\"glow\"")
        #expect(throws: PersistenceError.self) {
            try KadrCoding.video(from: Data(edited.utf8))
        }
    }

    @Test func shapeMasksRoundTripWithTheStandardRegistry() throws {
        let video = Video {
            VideoClip(url: .fixture("a.mov")).mask(.roundedRectangle(cornerRadius: 0.2), feather: 0.05)
        }
        let document = try KadrCoding.encode(video)
        #expect(document.schema == 2)
        let restored = try KadrCoding.decode(document)
        let clip = try #require(restored.clips.first as? VideoClip)
        let effect = try #require(clip.effects.first as? ShapeMaskEffect)
        #expect(effect == ShapeMaskEffect(shape: .roundedRectangle(cornerRadius: 0.2), feather: 0.05))
    }
}
