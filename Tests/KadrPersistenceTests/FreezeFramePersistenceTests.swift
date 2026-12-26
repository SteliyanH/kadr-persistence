import Testing
import Foundation
import CoreMedia
import Kadr
@testable import KadrPersistence

/// Freeze frames (kadr 1.6) round-trip, and a document holding one is schema 3.
struct FreezeFramePersistenceTests {

    private func seconds(_ value: Double) -> CMTime {
        CMTime(seconds: value, preferredTimescale: 600)
    }

    @Test func freezeFramesRoundTrip() throws {
        let video = Video {
            VideoClip(url: .fixture("a.mov"))
                .trimmed(to: 0...4)
                .freeze(at: 1, for: 1.5)
                .freeze(at: 3, for: 0.5)
        }
        let restored = try KadrCoding.decode(KadrCoding.encode(video))
        let clip = try #require(restored.clips.first as? VideoClip)
        #expect(clip.freezeFrames == [
            FreezeFrame(time: seconds(1), duration: seconds(1.5)),
            FreezeFrame(time: seconds(3), duration: seconds(0.5)),
        ])
        #expect(clip.duration == (video.clips.first as? VideoClip)?.duration)
    }

    @Test func freezeFramesInsideATrackRoundTrip() throws {
        let video = Video {
            Track(at: 1) {
                VideoClip(url: .fixture("a.mov")).trimmed(to: 0...2).freeze(at: 2, for: 1)
            }
        }
        let restored = try KadrCoding.decode(KadrCoding.encode(video))
        let track = try #require(restored.clips.first as? Track)
        let clip = try #require(track.clips.first as? VideoClip)
        #expect(clip.freezeFrames == [FreezeFrame(time: seconds(2), duration: seconds(1))])
    }

    @Test func aDocumentWithAFreezeFrameIsSchemaThree() throws {
        let data = try KadrCoding.data(for: Video {
            VideoClip(url: .fixture("a.mov")).freeze(at: 1, for: 1)
        })
        let text = String(decoding: data, as: UTF8.self)
        #expect(text.contains("\"schema\":3"))
        #expect(text.contains("freezeFrames"))
    }

    @Test func documentsWithoutFreezeFramesAreUnchanged() throws {
        let data = try KadrCoding.data(for: Video { VideoClip(url: .fixture("a.mov")) })
        let text = String(decoding: data, as: UTF8.self)
        #expect(!text.contains("freezeFrames"))
        #expect(text.contains("\"schema\":1"))
    }

    /// A schema-2 document (effects, no freezes) still opens.
    @Test func schemaTwoStillOpens() throws {
        var document = try KadrCoding.encode(Video { VideoClip(url: .fixture("a.mov")) })
        document = KadrDocument(schema: 2, video: document.video)
        let restored = try KadrCoding.decode(document)
        #expect(restored.clips.count == 1)
    }
}
