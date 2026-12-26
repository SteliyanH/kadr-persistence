import Testing
import Foundation
import Kadr
@testable import KadrPersistence

/// A transparent background (kadr 1.6) round-trips, and makes the document schema 3.
struct TransparentPersistenceTests {

    @Test func aTransparentBackgroundRoundTrips() throws {
        let video = Video { VideoClip(url: .fixture("a.mov")) }.transparentBackground()
        let restored = try KadrCoding.decode(KadrCoding.encode(video))
        #expect(restored.isTransparent)
    }

    @Test func aTransparentDocumentIsSchemaThree() throws {
        let document = try KadrCoding.encode(Video { VideoClip(url: .fixture("a.mov")) }.transparentBackground())
        #expect(document.schema == 3)
    }

    /// An opaque composition leaves the field out, so it stays readable by 0.7.
    @Test func anOpaqueCompositionLeavesItOut() throws {
        let video = Video { VideoClip(url: .fixture("a.mov")) }
        let document = try KadrCoding.encode(video)
        #expect(document.schema == 1)
        #expect(!String(decoding: try KadrCoding.data(for: video), as: UTF8.self).contains("transparent"))
        #expect(!(try KadrCoding.decode(document)).isTransparent)
    }
}
