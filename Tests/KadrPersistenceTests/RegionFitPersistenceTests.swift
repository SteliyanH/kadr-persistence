import Testing
import Foundation
import Kadr
@testable import KadrPersistence

/// Regions and fitted clips (kadr 1.6) round-trip, and make the document schema 3.
struct RegionFitPersistenceTests {

    private let red = PlatformColor(red: 1, green: 0, blue: 0, alpha: 1)

    @Test func regionsAndFitsRoundTrip() throws {
        let region = Region(x: 0.5, y: 0, width: 0.5, height: 1).inset(by: 0.02)
        let video = Video {
            VideoClip(url: .fixture("a.mov")).placed(in: region).fit(background: .blur(radius: 0.1))
            ImageClip(TestImages.solid(), duration: 2).placed(in: .topHalf).fit()
            Track(at: 0) {
                VideoClip(url: .fixture("a.mov"))
            }
            .placed(in: .leftHalf)
            .fit(background: .color(red))
        }
        let store = RecordingImageStore()
        let restored = try KadrCoding.decode(KadrCoding.encode(video, images: store), images: store)
        let clip = try #require(restored.clips[0] as? VideoClip)
        #expect(clip.region == region)
        #expect(clip.fitBackground == .blur(radius: 0.1))
        let image = try #require(restored.clips[1] as? ImageClip)
        #expect(image.region == .topHalf && image.fitBackground == .clear)
        let track = try #require(restored.clips[2] as? Track)
        #expect(track.region == .leftHalf)
        guard case .color(let color) = track.fitBackground else {
            Issue.record("expected a colour, got \(String(describing: track.fitBackground))")
            return
        }
        #expect(KadrCoding.colorData(color) == KadrCoding.colorData(red))
    }

    @Test func aDocumentWithARegionOrAFitIsSchemaThree() throws {
        for clip in [
            VideoClip(url: .fixture("a.mov")).placed(in: .rightHalf),
            VideoClip(url: .fixture("a.mov")).fit(),
        ] {
            let document = try KadrCoding.encode(Video { clip })
            #expect(document.schema == 3)
        }
        let plain = try KadrCoding.data(for: Video { VideoClip(url: .fixture("a.mov")) })
        let text = String(decoding: plain, as: UTF8.self)
        #expect(!text.contains("region") && !text.contains("fitBackground"))
    }

    /// No inset is left out, rather than written as zero.
    @Test func aRegionWithoutAnInsetLeavesItOut() throws {
        let data = try KadrCoding.data(for: Video { VideoClip(url: .fixture("a.mov")).placed(in: .rightHalf) })
        #expect(!String(decoding: data, as: UTF8.self).contains("inset"))
    }

    @Test func anUnknownFitIsAnError() throws {
        let data = try KadrCoding.data(for: Video { VideoClip(url: .fixture("a.mov")).fit() })
        let edited = String(decoding: data, as: UTF8.self)
            .replacingOccurrences(of: "\"clear\"", with: "\"mirror\"")
        #expect(throws: PersistenceError.self) {
            try KadrCoding.video(from: Data(edited.utf8))
        }
    }
}
