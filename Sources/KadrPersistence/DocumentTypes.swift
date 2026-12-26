import Foundation
import CoreMedia
import CoreGraphics

// The document format.
//
// These are mirrors of kadr's DSL types, not the types themselves. kadr's types
// hold existentials and closures and cannot be `Codable`; a mirror can be, and
// keeping it separate means the file format is a thing that can be versioned
// independently of the API that produces it.
//
// Every mirror is a flat pile of optionals rather than a nested enum where it
// could be either, because a flat pile survives a field being added: an older
// reader ignores what it doesn't know instead of failing to match a case.

// MARK: - Time

/// A time, stored as the rational it is.
///
/// Stored as `value`/`timescale` rather than seconds so a frame boundary survives
/// the round trip exactly. `CMTime(seconds: 1.0/30.0)` written as `0.03333…` and
/// read back is no longer frame 1 of a 30 fps timeline, and an editor that snaps
/// to frames will show the clip a frame short.
public struct TimeData: Codable, Sendable, Equatable {
    public let value: Int64
    public let timescale: Int32

    public init(_ time: CMTime) {
        self.value = time.value
        self.timescale = time.timescale
    }

    public var time: CMTime { CMTime(value: value, timescale: timescale) }
}

/// A frame held still partway through a clip: kadr's `FreezeFrame`. Added in 0.8.
public struct FreezeFrameData: Codable, Sendable, Equatable {
    public let time: TimeData
    public let duration: TimeData

    public init(time: TimeData, duration: TimeData) {
        self.time = time
        self.duration = duration
    }
}

public struct TimeRangeData: Codable, Sendable, Equatable {
    public let start: TimeData
    public let duration: TimeData

    public init(_ range: CMTimeRange) {
        self.start = TimeData(range.start)
        self.duration = TimeData(range.duration)
    }

    public var range: CMTimeRange { CMTimeRange(start: start.time, duration: duration.time) }
}

// MARK: - Geometry and colour

public struct PositionData: Codable, Sendable, Equatable {

    public init(
        kind: String,
        x: Double,
        y: Double
    ) {
        self.kind = kind
        self.x = x
        self.y = y
    }
    public let kind: String     // normalized | pixels | percent
    public let x: Double
    public let y: Double
}

/// `Size` is a recursive enum — `aspectFit` and `aspectFill` nest another size —
/// so its mirror is recursive too.
public indirect enum SizeData: Codable, Sendable, Equatable {
    case normalized(width: Double, height: Double)
    case pixels(width: Double, height: Double)
    case percent(width: Double, height: Double)
    case aspectFit(within: SizeData, sourceAspect: Double)
    case aspectFill(covering: SizeData, sourceAspect: Double)
}

/// Colour with alpha.
///
/// kadr's own `ColorComponents` drops alpha — it exists for chroma keying, where
/// alpha is meaningless. A document cannot: a translucent title background is a
/// design decision, and reopening it opaque is a visible regression.
/// A ``Kadr/Region``: a part of the frame in fractions from the top left. Added in 0.8.
public struct RegionData: Codable, Sendable, Equatable {
    public init(x: Double, y: Double, width: Double, height: Double, inset: Double? = nil) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.inset = inset
    }
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double
    /// The margin, in fractions of the frame's shorter side, when there is one.
    public let inset: Double?
}

/// A ``Kadr/FitBackground``: what's drawn around a fitted clip. Added in 0.8.
public struct FitBackgroundData: Codable, Sendable, Equatable {
    public init(kind: String, color: ColorData? = nil, radius: Double? = nil) {
        self.kind = kind
        self.color = color
        self.radius = radius
    }
    public let kind: String         // clear | color | blur
    public let color: ColorData?    // color only
    public let radius: Double?      // blur only
}

public struct ColorData: Codable, Sendable, Equatable {

    public init(
        red: Double,
        green: Double,
        blue: Double,
        alpha: Double
    ) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }
    public let red: Double
    public let green: Double
    public let blue: Double
    public let alpha: Double
}

public struct SizeOffsetData: Codable, Sendable, Equatable {

    public init(
        width: Double,
        height: Double
    ) {
        self.width = width
        self.height = height
    }
    public let width: Double
    public let height: Double
}

public struct TransformData: Codable, Sendable, Equatable {

    public init(
        center: PositionData,
        rotation: Double,
        scale: Double,
        anchor: String
    ) {
        self.center = center
        self.rotation = rotation
        self.scale = scale
        self.anchor = anchor
    }
    public let center: PositionData
    public let rotation: Double
    public let scale: Double
    public let anchor: String
}

// MARK: - Animation

public struct KeyframeData<Value: Codable & Sendable & Equatable>: Codable, Sendable, Equatable {

    public init(
        time: TimeData,
        value: Value
    ) {
        self.time = time
        self.value = value
    }
    public let time: TimeData
    public let value: Value
}

public struct AnimationData<Value: Codable & Sendable & Equatable>: Codable, Sendable, Equatable {

    public init(
        keyframes: [KeyframeData<Value>],
        timing: TimingData
    ) {
        self.keyframes = keyframes
        self.timing = timing
    }
    public let keyframes: [KeyframeData<Value>]
    public let timing: TimingData
}

/// An easing curve.
///
/// `kind` is a string rather than an enum with associated values so that an
/// unknown future curve decodes as a readable name instead of failing the whole
/// document.
public struct TimingData: Codable, Sendable, Equatable {

    public init(
        kind: String,
        p1x: Double? = nil,
        p1y: Double? = nil,
        p2x: Double? = nil,
        p2y: Double? = nil
    ) {
        self.kind = kind
        self.p1x = p1x
        self.p1y = p1y
        self.p2x = p2x
        self.p2y = p2y
    }
    public let kind: String     // linear | easeIn | easeOut | easeInOut | cubicBezier
    public let p1x: Double?
    public let p1y: Double?
    public let p2x: Double?
    public let p2y: Double?
}

// MARK: - Filters

public struct FilterData: Codable, Sendable, Equatable {

    public init(
        kind: String,
        scalar: Double? = nil,
        url: String? = nil,
        red: Double? = nil,
        green: Double? = nil,
        blue: Double? = nil,
        threshold: Double? = nil
    ) {
        self.kind = kind
        self.scalar = scalar
        self.url = url
        self.red = red
        self.green = green
        self.blue = blue
        self.threshold = threshold
    }
    public let kind: String
    public let scalar: Double?
    /// LUT file location.
    public let url: String?
    public let red: Double?
    public let green: Double?
    public let blue: Double?
    public let threshold: Double?
}

// MARK: - Text

public struct TextStrokeData: Codable, Sendable, Equatable {

    public init(
        width: Double,
        color: ColorData
    ) {
        self.width = width
        self.color = color
    }
    public let width: Double
    public let color: ColorData
}

public struct TextShadowData: Codable, Sendable, Equatable {

    public init(
        offset: SizeOffsetData,
        blur: Double
    ) {
        self.offset = offset
        self.blur = blur
    }
    public let offset: SizeOffsetData
    public let blur: Double
}

public struct ShadowData: Codable, Sendable, Equatable {

    public init(
        color: ColorData,
        radius: Double,
        offset: SizeOffsetData,
        opacity: Double
    ) {
        self.color = color
        self.radius = radius
        self.offset = offset
        self.opacity = opacity
    }
    public let color: ColorData
    public let radius: Double
    public let offset: SizeOffsetData
    public let opacity: Double
}

public struct TextStyleData: Codable, Sendable, Equatable {

    public init(
        fontName: String? = nil,
        fontSize: Double,
        color: ColorData,
        alignment: String,
        weight: String,
        stroke: TextStrokeData? = nil,
        shadow: TextShadowData? = nil
    ) {
        self.fontName = fontName
        self.fontSize = fontSize
        self.color = color
        self.alignment = alignment
        self.weight = weight
        self.stroke = stroke
        self.shadow = shadow
    }
    public let fontName: String?
    public let fontSize: Double
    public let color: ColorData
    public let alignment: String
    public let weight: String
    public let stroke: TextStrokeData?
    public let shadow: TextShadowData?
}

// MARK: - Overlays

/// An overlay's entrance animation.
///
/// ``Kadr/TextAnimation`` is a protocol, so a document cannot name an arbitrary
/// conformer — but the three kadr ships (`FadeIn`, `SlideIn`, `ScaleUp`) are
/// plain data, and refusing to encode them meant refusing to save a project
/// that used the animation picker at all. A conformer this version does not
/// know is still reported as ``Lossy/Kind/textAnimation``.
public struct TextAnimationData: Codable, Sendable, Equatable {

    public init(
        kind: String,
        durationValue: Int64,
        durationTimescale: Int32,
        beginTime: Double,
        from: Double? = nil,
        direction: String? = nil
    ) {
        self.kind = kind
        self.durationValue = durationValue
        self.durationTimescale = durationTimescale
        self.beginTime = beginTime
        self.from = from
        self.direction = direction
    }

    /// `fadeIn` | `slideIn` | `scaleUp`.
    public let kind: String
    /// Duration as a rational, for the same reason ``TimeData`` is one.
    public let durationValue: Int64
    public let durationTimescale: Int32
    public let beginTime: Double
    /// Starting opacity for `fadeIn`, starting scale for `scaleUp`.
    public let from: Double?
    /// `slideIn` only.
    public let direction: String?

    public var duration: TimeData {
        TimeData(CMTime(value: durationValue, timescale: durationTimescale))
    }
}

public struct TextOverlayData: Codable, Sendable, Equatable {

    public init(
        text: String,
        style: TextStyleData,
        position: PositionData,
        size: SizeData? = nil,
        anchor: String,
        opacity: Double,
        layerID: String? = nil,
        visibilityRange: TimeRangeData? = nil,
        textAnimation: TextAnimationData? = nil
    ) {
        self.text = text
        self.style = style
        self.position = position
        self.size = size
        self.anchor = anchor
        self.opacity = opacity
        self.layerID = layerID
        self.visibilityRange = visibilityRange
        self.textAnimation = textAnimation
    }
    public let text: String
    public let style: TextStyleData
    public let position: PositionData
    public let size: SizeData?
    public let anchor: String
    public let opacity: Double
    public let layerID: String?
    public let visibilityRange: TimeRangeData?
    /// The entrance animation, when this version can represent it. Optional and
    /// appended, so a document written before v0.4 decodes as `nil` rather than
    /// failing — which is why this is not a schema bump.
    public let textAnimation: TextAnimationData?
}

public struct ImageOverlayData: Codable, Sendable, Equatable {

    public init(
        imageToken: String,
        position: PositionData,
        size: SizeData? = nil,
        anchor: String,
        opacity: Double,
        layerID: String? = nil,
        visibilityRange: TimeRangeData? = nil,
        positionAnimation: AnimationData<PositionData>? = nil,
        sizeAnimation: AnimationData<SizeData>? = nil
    ) {
        self.imageToken = imageToken
        self.position = position
        self.size = size
        self.anchor = anchor
        self.opacity = opacity
        self.layerID = layerID
        self.visibilityRange = visibilityRange
        self.positionAnimation = positionAnimation
        self.sizeAnimation = sizeAnimation
    }
    /// An ``ImageStore`` token, not the pixels.
    public let imageToken: String
    public let position: PositionData
    public let size: SizeData?
    public let anchor: String
    public let opacity: Double
    public let layerID: String?
    public let visibilityRange: TimeRangeData?
    public let positionAnimation: AnimationData<PositionData>?
    public let sizeAnimation: AnimationData<SizeData>?
}

public struct StickerOverlayData: Codable, Sendable, Equatable {

    public init(
        imageToken: String,
        position: PositionData,
        size: SizeData? = nil,
        anchor: String,
        opacity: Double,
        layerID: String? = nil,
        rotation: Double,
        shadow: ShadowData? = nil,
        visibilityRange: TimeRangeData? = nil,
        positionAnimation: AnimationData<PositionData>? = nil,
        sizeAnimation: AnimationData<SizeData>? = nil
    ) {
        self.imageToken = imageToken
        self.position = position
        self.size = size
        self.anchor = anchor
        self.opacity = opacity
        self.layerID = layerID
        self.rotation = rotation
        self.shadow = shadow
        self.visibilityRange = visibilityRange
        self.positionAnimation = positionAnimation
        self.sizeAnimation = sizeAnimation
    }
    public let imageToken: String
    public let position: PositionData
    public let size: SizeData?
    public let anchor: String
    public let opacity: Double
    public let layerID: String?
    public let rotation: Double
    public let shadow: ShadowData?
    public let visibilityRange: TimeRangeData?
    public let positionAnimation: AnimationData<PositionData>?
    public let sizeAnimation: AnimationData<SizeData>?
}

public enum OverlayData: Codable, Sendable, Equatable {
    case text(TextOverlayData)
    case image(ImageOverlayData)
    case sticker(StickerOverlayData)
}

// MARK: - Clips

public struct VideoClipData: Codable, Sendable, Equatable {

    public init(
        url: String,
        trimRange: TimeRangeData? = nil,
        isReversed: Bool,
        isMuted: Bool,
        volumeLevel: Double,
        replacementAudioURL: String? = nil,
        speedRate: Double,
        speedCurve: AnimationData<Double>? = nil,
        filters: [FilterData],
        filterIDs: [String],
        filterAnimations: [AnimationData<Double>?],
        clipID: String? = nil,
        startTime: TimeData? = nil,
        transform: TransformData? = nil,
        transformAnimation: AnimationData<TransformData>? = nil,
        opacity: Double? = nil,
        opacityAnimation: AnimationData<Double>? = nil
    ) {
        self.url = url
        self.trimRange = trimRange
        self.isReversed = isReversed
        self.isMuted = isMuted
        self.volumeLevel = volumeLevel
        self.replacementAudioURL = replacementAudioURL
        self.speedRate = speedRate
        self.speedCurve = speedCurve
        self.filters = filters
        self.filterIDs = filterIDs
        self.filterAnimations = filterAnimations
        self.clipID = clipID
        self.startTime = startTime
        self.transform = transform
        self.transformAnimation = transformAnimation
        self.opacity = opacity
        self.opacityAnimation = opacityAnimation
    }
    public let url: String
    public let trimRange: TimeRangeData?
    public let isReversed: Bool
    public let isMuted: Bool
    public let volumeLevel: Double
    public let replacementAudioURL: String?
    public let speedRate: Double
    public let speedCurve: AnimationData<Double>?
    public let filters: [FilterData]
    /// Parallel to `filters`. Stable across reorder and trim, so a timeline UI's
    /// per-filter selection survives a save.
    public let filterIDs: [String]
    public let filterAnimations: [AnimationData<Double>?]
    public let clipID: String?
    public let startTime: TimeData?
    public let transform: TransformData?
    public let transformAnimation: AnimationData<TransformData>?
    public let opacity: Double?
    public let opacityAnimation: AnimationData<Double>?
    /// Effects, in order, when there are any. Added in 0.7; a document written with
    /// effects says schema 2, so an older reader refuses it instead of dropping them.
    public var effects: [EffectData]? = nil
    /// Freeze frames, in the order they were added, when there are any. Added in 0.8;
    /// a document written with them says schema 3, so an older reader refuses it
    /// instead of dropping them.
    public var freezeFrames: [FreezeFrameData]? = nil
    /// How the clip mixes with the layers below it, a `BlendMode` raw value, when it
    /// has one. Added in 0.8, with schema 3.
    public var blendMode: String? = nil
    /// The part of the frame it's placed in, when it's in one. Added in 0.8, with schema 3.
    public var region: RegionData? = nil
    /// What's drawn around it when it's fitted into its frame, when it is. Added in
    /// 0.8, with schema 3.
    public var fitBackground: FitBackgroundData? = nil
}

public struct ImageClipData: Codable, Sendable, Equatable {

    public init(
        imageToken: String,
        duration: TimeData,
        backgroundColor: ColorData? = nil,
        audioURL: String? = nil,
        clipID: String? = nil,
        startTime: TimeData? = nil,
        transform: TransformData? = nil,
        transformAnimation: AnimationData<TransformData>? = nil,
        opacity: Double? = nil,
        opacityAnimation: AnimationData<Double>? = nil
    ) {
        self.imageToken = imageToken
        self.duration = duration
        self.backgroundColor = backgroundColor
        self.audioURL = audioURL
        self.clipID = clipID
        self.startTime = startTime
        self.transform = transform
        self.transformAnimation = transformAnimation
        self.opacity = opacity
        self.opacityAnimation = opacityAnimation
    }
    /// An ``ImageStore`` token, not the pixels.
    public let imageToken: String
    public let duration: TimeData
    public let backgroundColor: ColorData?
    public let audioURL: String?
    public let clipID: String?
    public let startTime: TimeData?
    public let transform: TransformData?
    public let transformAnimation: AnimationData<TransformData>?
    public let opacity: Double?
    public let opacityAnimation: AnimationData<Double>?
    /// Effects, in order, when there are any. Added in 0.7; a document written with
    /// effects says schema 2, so an older reader refuses it instead of dropping them.
    public var effects: [EffectData]? = nil
    /// How the clip mixes with the layers below it, a `BlendMode` raw value, when it
    /// has one. Added in 0.8, with schema 3.
    public var blendMode: String? = nil
    /// The part of the frame it's placed in, when it's in one. Added in 0.8, with schema 3.
    public var region: RegionData? = nil
    /// What's drawn around it when it's fitted into its frame, when it is. Added in
    /// 0.8, with schema 3.
    public var fitBackground: FitBackgroundData? = nil
}

public struct TitleSequenceData: Codable, Sendable, Equatable {

    public init(
        text: String,
        style: TextStyleData,
        backgroundColor: ColorData,
        duration: TimeData,
        clipID: String? = nil,
        startTime: TimeData? = nil,
        transform: TransformData? = nil,
        transformAnimation: AnimationData<TransformData>? = nil,
        opacity: Double? = nil,
        opacityAnimation: AnimationData<Double>? = nil
    ) {
        self.text = text
        self.style = style
        self.backgroundColor = backgroundColor
        self.duration = duration
        self.clipID = clipID
        self.startTime = startTime
        self.transform = transform
        self.transformAnimation = transformAnimation
        self.opacity = opacity
        self.opacityAnimation = opacityAnimation
    }
    public let text: String
    public let style: TextStyleData
    public let backgroundColor: ColorData
    public let duration: TimeData
    public let clipID: String?
    public let startTime: TimeData?
    public let transform: TransformData?
    public let transformAnimation: AnimationData<TransformData>?
    public let opacity: Double?
    public let opacityAnimation: AnimationData<Double>?
    /// Effects, in order, when there are any. Added in 0.7; a document written with
    /// effects says schema 2, so an older reader refuses it instead of dropping them.
    public var effects: [EffectData]? = nil
}

public struct TransitionData: Codable, Sendable, Equatable {

    public init(
        kind: String,
        duration: TimeData,
        direction: String?   // slide only
    ) {
        self.kind = kind
        self.duration = duration
        self.direction = direction
    }
    public let kind: String         // fade | slide | dissolve
    public let duration: TimeData
    public let direction: String?   // slide only
}

public struct TrackData: Codable, Sendable, Equatable {

    public init(
        name: String? = nil,
        startTime: TimeData? = nil,
        opacityFactor: Double,
        clips: [ClipData]
    ) {
        self.name = name
        self.startTime = startTime
        self.opacityFactor = opacityFactor
        self.clips = clips
    }
    public let name: String?
    public let startTime: TimeData?
    public let opacityFactor: Double
    public let clips: [ClipData]
    /// Effects, in order, when there are any. Added in 0.7; a document written with
    /// effects says schema 2, so an older reader refuses it instead of dropping them.
    public var effects: [EffectData]? = nil
    /// How the track's clips mix with the layers below them, a `BlendMode` raw
    /// value, when it has one. Added in 0.8, with schema 3.
    public var blendMode: String? = nil
    /// The part of the frame it's placed in, when it's in one. Added in 0.8, with schema 3.
    public var region: RegionData? = nil
    /// What's drawn around it when it's fitted into its frame, when it is. Added in
    /// 0.8, with schema 3.
    public var fitBackground: FitBackgroundData? = nil
}

/// A clip, tagged by kind.
///
/// Synthesised `Codable` writes this as `{"video": {...}}`. A discriminator naming
/// a case that does not exist surfaces as ``PersistenceError/malformed(_:)`` rather
/// than a silently empty timeline.
public indirect enum ClipData: Codable, Sendable, Equatable {
    case video(VideoClipData)
    case image(ImageClipData)
    case title(TitleSequenceData)
    case transition(TransitionData)
    case track(TrackData)
}

// MARK: - Audio

public struct VolumeRampData: Codable, Sendable, Equatable {

    public init(
        startVolume: Double,
        endVolume: Double,
        range: TimeRangeData
    ) {
        self.startVolume = startVolume
        self.endVolume = endVolume
        self.range = range
    }
    public let startVolume: Double
    public let endVolume: Double
    public let range: TimeRangeData
}

public struct AudioTrackData: Codable, Sendable, Equatable {

    public init(
        url: String,
        volumeLevel: Double,
        fadeInDuration: TimeData,
        fadeOutDuration: TimeData,
        duckingLevel: Double? = nil,
        startTime: TimeData? = nil,
        explicitDuration: TimeData? = nil,
        crossfadeDuration: TimeData? = nil,
        volumeRamps: [VolumeRampData],
        speedRate: Double,
        pitchAlgorithm: String   // spectral | timeDomain | varispeed
    ) {
        self.url = url
        self.volumeLevel = volumeLevel
        self.fadeInDuration = fadeInDuration
        self.fadeOutDuration = fadeOutDuration
        self.duckingLevel = duckingLevel
        self.startTime = startTime
        self.explicitDuration = explicitDuration
        self.crossfadeDuration = crossfadeDuration
        self.volumeRamps = volumeRamps
        self.speedRate = speedRate
        self.pitchAlgorithm = pitchAlgorithm
    }
    public let url: String
    public let volumeLevel: Double
    public let fadeInDuration: TimeData
    public let fadeOutDuration: TimeData
    public let duckingLevel: Double?
    public let startTime: TimeData?
    public let explicitDuration: TimeData?
    public let crossfadeDuration: TimeData?
    public let volumeRamps: [VolumeRampData]
    public let speedRate: Double
    public let pitchAlgorithm: String   // spectral | timeDomain | varispeed
}

// MARK: - Composition

public struct PresetData: Codable, Sendable, Equatable {

    public init(
        kind: String,
        width: Int? = nil,
        height: Int? = nil,
        frameRate: Int? = nil,
        codec: String? = nil
    ) {
        self.kind = kind
        self.width = width
        self.height = height
        self.frameRate = frameRate
        self.codec = codec
    }
    public let kind: String
    public let width: Int?
    public let height: Int?
    public let frameRate: Int?
    public let codec: String?
}

public struct QualityData: Codable, Sendable, Equatable {

    public init(
        kind: String,
        bitrate: Int? = nil,
        fileSizeBytes: Int? = nil
    ) {
        self.kind = kind
        self.bitrate = bitrate
        self.fileSizeBytes = fileSizeBytes
    }
    public let kind: String     // automatic | bitrate | fileSize
    public let bitrate: Int?
    public let fileSizeBytes: Int?
}

public struct CropData: Codable, Sendable, Equatable {

    public init(
        position: PositionData,
        size: SizeData,
        anchor: String
    ) {
        self.position = position
        self.size = size
        self.anchor = anchor
    }
    public let position: PositionData
    public let size: SizeData
    public let anchor: String
}

public struct CaptionData: Codable, Sendable, Equatable {

    public init(
        text: String,
        timeRange: TimeRangeData
    ) {
        self.text = text
        self.timeRange = timeRange
    }
    public let text: String
    public let timeRange: TimeRangeData
}

public struct VideoData: Codable, Sendable, Equatable {

    public init(
        clips: [ClipData],
        audioTracks: [AudioTrackData],
        preset: PresetData,
        overlays: [OverlayData],
        crop: CropData? = nil,
        quality: QualityData,
        captions: [CaptionData]
    ) {
        self.clips = clips
        self.audioTracks = audioTracks
        self.preset = preset
        self.overlays = overlays
        self.crop = crop
        self.quality = quality
        self.captions = captions
    }
    public let clips: [ClipData]
    public let audioTracks: [AudioTrackData]
    public let preset: PresetData
    public let overlays: [OverlayData]
    public let crop: CropData?
    public let quality: QualityData
    public let captions: [CaptionData]
    /// Effects, in order, when there are any. Added in 0.7; a document written with
    /// effects says schema 2, so an older reader refuses it instead of dropping them.
    public var effects: [EffectData]? = nil
    /// Whether the composition exports with a transparent background
    /// (kadr 1.6's `transparentBackground()`), when it does. Added in 0.8, with
    /// schema 3, so an older reader refuses the document instead of making it opaque.
    public var transparent: Bool? = nil
}

/// A saved composition.
///
/// The top level is deliberately thin: a schema number and the composition. Room
/// for host metadata (a project name, a thumbnail) belongs to the host's own
/// wrapper — a document format that grows app-specific fields becomes an app
/// format, and stops being reusable by the next app.
public struct KadrDocument: Codable, Sendable, Equatable {

    /// The format this version writes.
    ///
    /// Bumped only for changes an older reader cannot survive. Adding an optional
    /// field is not one: older readers ignore unknown keys, and this package's
    /// mirrors decode a missing optional as `nil`.
    ///
    /// Schema 2 (0.7) adds effects. A document is written as schema 2 only when it
    /// holds effects, which a schema-1 reader would otherwise drop without a word;
    /// every other document is still written as schema 1.
    ///
    /// Schema 3 (0.8) adds kadr 1.6's freeze frames, blend modes, regions and fitted
    /// clips, and transparent backgrounds, on the same terms: only a document
    /// holding one is written as schema 3.
    public static let currentSchema = 3

    public let schema: Int
    public let video: VideoData

    public init(schema: Int = KadrDocument.currentSchema, video: VideoData) {
        self.schema = schema
        self.video = video
    }
}
