import AVFoundation
import CoreText
import UIKit

enum CaptionArtwork {
    static let gold = UIColor(red: 245/255, green: 183/255, blue: 49/255, alpha: 1)
    static let coral = UIColor(red: 1, green: 77/255, blue: 46/255, alpha: 1)

    // Shared metrics keep the player, PNGs and lazy Core Animation glyph layers aligned.
    struct Layout {
        let rows: [[TimedWord]]
        let font: UIFont
        let height: CGFloat
        let preset: StudioPreset
        func label(_ w: TimedWord) -> NSString {
            (preset == .box ? w.text.uppercased() : w.text) as NSString
        }
        func cell(_ w: TimedWord) -> CGFloat {
            label(w).size(withAttributes:[.font:font]).width + font.pointSize*0.32
        }
        func span(_ row: [TimedWord]) -> CGFloat { row.reduce(0) { $0 + cell($1) } }
    }
    static func layout(_ cue: CaptionCue, style: CaptionStyle, width: CGFloat) -> Layout {
        let preset = style.preset
        var point = CGFloat(style.size) * width / 460
        let family = preset == .cinema ? "Georgia-Italic" : preset == .minimal ? "Inter-Medium" : "Inter-Bold"
        let rows = cue.words.reduce(into: [[TimedWord]]()) { lines, word in
            if lines.isEmpty || word.breakBefore { lines.append([]) }
            lines[lines.count-1].append(word)
        }
        func label(_ word: TimedWord) -> NSString {
            (preset == .box ? word.text.uppercased() : word.text) as NSString
        }
        func face() -> UIFont { UIFont(name: family, size: point) ?? .boldSystemFont(ofSize: point) }
        func length(_ row: [TimedWord], _ font: UIFont) -> CGFloat {
            row.reduce(CGFloat.zero) { $0 + label($1).size(withAttributes: [.font:font]).width + font.pointSize*0.32 }
        }
        let longest = rows.map { length($0, face()) }.max() ?? 1
        point *= min(1, width*0.92 / max(1,longest))
        let font = face()
        let step = point * 1.43
        return Layout(rows:rows,font:font,height:ceil(step * CGFloat(rows.count) + point*0.4),preset:preset)
    }
    static func draw(_ cue: CaptionCue, style: CaptionStyle, width: CGFloat, active: String?) -> UIImage {
        let plan = layout(cue,style:style,width:width)
        let font = plan.font, point = plan.font.pointSize, preset = style.preset
        let step = point * 1.43
        let size = CGSize(width:width,height:plan.height)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            let ctx = renderer.cgContext
            for (i,row) in plan.rows.enumerated() {
                let span = plan.span(row)
                var x = preset == .third ? width*0.04 : (width-span)/2
                let y = CGFloat(i)*step + point*0.2
                let band = CGRect(x:x, y:y, width:span, height:step)
                if preset == .box || preset == .third {
                    ctx.setFillColor((preset == .box ? UIColor.white : UIColor.black.withAlphaComponent(0.82)).cgColor)
                    ctx.fill(band)
                    if preset == .third {
                        ctx.setFillColor(coral.cgColor)
                        ctx.fill(CGRect(x:x, y:y, width:point*0.09, height:step))
                    }
                }
                for w in row {
                    let s = plan.label(w)
                    let hot = active == w.id || w.isEmphasized
                    let measure = s.size(withAttributes: [.font:font])
                    let cell = measure.width + point*0.32
                    var color: UIColor = preset == .box ? .black : preset == .coral ? coral : .white
                    if hot && preset == .gold {
                        gold.setFill()
                        UIBezierPath(roundedRect: CGRect(x:x,y:y,width:cell,height:step),cornerRadius:point*0.23).fill()
                        color = .black
                    } else if hot { color = preset == .box ? coral : gold }
                    ctx.saveGState()
                    if color != .black && preset != .box {
                        ctx.setShadow(offset: CGSize(width:0,height:point*0.06), blur:point*0.12, color:UIColor.black.cgColor)
                    }
                    s.draw(at: CGPoint(x:x+point*0.16,y:y+(step-measure.height)/2),
                           withAttributes:[.font:font,.foregroundColor:color])
                    ctx.restoreGState()
                    x += cell
                }
            }
        }
    }
}

enum NativeFPSVideoBurnInExporter {
    // A single group per cue and timed properties per token avoid retaining a full-width
    // bitmap for every spoken word on long or high-resolution clips.
    private static func add(_ cue: CaptionCue, style: CaptionStyle, to parent: CALayer) {
        let width = parent.bounds.width
        let plan = CaptionArtwork.layout(cue,style:style,width:width)
        let point = plan.font.pointSize
        let step = point * 1.43
        let group = CALayer()
        group.frame = CGRect(x:0,y:parent.bounds.height*(1-CGFloat(style.y)/100)-plan.height/2,
                             width:width,height:plan.height)
        parent.addSublayer(group)
        func show(_ layer: CALayer, _ property: String, _ value: Any, _ from: Int, _ to: Int) {
            let animation = CABasicAnimation(keyPath:property)
            animation.fromValue = value
            animation.toValue = value
            animation.beginTime = AVCoreAnimationBeginTimeAtZero + Double(from)/1000
            animation.duration = Double(to-from)/1000
            animation.isRemovedOnCompletion = false
            layer.add(animation,forKey:property)
        }
        group.opacity = 0
        show(group,"opacity",1,cue.startMs,cue.endMs)
        let typeface = CTFontCreateWithName(plan.font.fontName as CFString,point,nil)
        for (i,row) in plan.rows.enumerated() {
            let span = plan.span(row)
            var x = style.preset == .third ? width*0.04 : (width-span)/2
            let y = plan.height - CGFloat(i+1)*step - point*0.2
            if style.preset == .box || style.preset == .third {
                let band = CALayer()
                band.frame = CGRect(x:x,y:y,width:span,height:step)
                band.backgroundColor = (style.preset == .box ? UIColor.white : UIColor.black.withAlphaComponent(0.82)).cgColor
                group.addSublayer(band)
                if style.preset == .third {
                    let marker = CALayer()
                    marker.frame = CGRect(x:0,y:0,width:point*0.09,height:step)
                    marker.backgroundColor = CaptionArtwork.coral.cgColor
                    band.addSublayer(marker)
                }
            }
            for w in row {
                let cell = plan.cell(w)
                if style.preset == .gold {
                    let box = CALayer()
                    box.frame = CGRect(x:x,y:y,width:cell,height:step)
                    box.cornerRadius = point*0.23
                    box.backgroundColor = CaptionArtwork.gold.cgColor
                    box.opacity = w.isEmphasized ? 1 : 0
                    show(box,"opacity",1,w.startMs,w.endMs)
                    group.addSublayer(box)
                }
                let text = CATextLayer()
                text.font = typeface
                text.fontSize = point
                text.string = plan.label(w)
                text.alignmentMode = .center
                text.frame = CGRect(x:x,y:y+(step-plan.font.lineHeight)/2,width:cell,height:ceil(plan.font.lineHeight))
                let normal: UIColor = style.preset == .box ? .black : style.preset == .coral ? CaptionArtwork.coral : .white
                let active: UIColor = style.preset == .box ? CaptionArtwork.coral : style.preset == .gold ? .black : CaptionArtwork.gold
                text.foregroundColor = (w.isEmphasized ? active : normal).cgColor
                show(text,"foregroundColor",active.cgColor,w.startMs,w.endMs)
                if style.preset != .box {
                    text.shadowOpacity = 0.9
                    text.shadowRadius = point*0.1
                    text.shadowOffset = CGSize(width:0,height:-point*0.05)
                }
                group.addSublayer(text)
                x += cell
            }
        }
    }
    static func export(source: URL, cues: [CaptionCue], style: CaptionStyle, fpsLimit: Int = 0) async throws -> URL {
        let asset = AVURLAsset(url: source)
        let composition = AVMutableComposition()
        let duration = try await asset.load(.duration)
        let range = CMTimeRange(start: .zero, duration: duration)
        guard let track = try await asset.loadTracks(withMediaType: .video).first,
              let video = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)
        else { throw StudioError.invalid }
        try video.insertTimeRange(range, of: track, at: .zero)
        let audio = try await asset.loadTracks(withMediaType: .audio)
        if let sound = audio.first {
            guard let dest = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
            else { throw StudioError.invalid }
            let clip = CMTimeRangeGetIntersection(range, otherRange: try await sound.load(.timeRange))
            try dest.insertTimeRange(clip, of: sound, at: clip.start)
        }
        let (raw, transform, nominal) = try await track.load(.naturalSize, .preferredTransform, .nominalFrameRate)
        let bounds = CGRect(origin:.zero,size:raw).applying(transform).standardized
        let size = CGSize(width: round(bounds.width), height: round(bounds.height))
        let instruction = AVMutableVideoCompositionInstruction()
        instruction.timeRange = range
        let layer = AVMutableVideoCompositionLayerInstruction(assetTrack: video)
        layer.setTransform(transform.concatenating(.init(translationX: -bounds.minX, y: -bounds.minY)), at: .zero)
        instruction.layerInstructions = [layer]
        let config = AVMutableVideoComposition()
        let original = nominal > 0 ? nominal : 30
        let fps = fpsLimit > 0 ? min(Float(fpsLimit),original) : original
        config.frameDuration = CMTime(value: 1000, timescale: CMTimeScale((fps*1000).rounded()))
        config.renderSize = size
        config.instructions = [instruction]
        let parent = CALayer(), picture = CALayer()
        parent.frame = CGRect(origin: .zero, size: size)
        picture.frame = parent.bounds
        parent.addSublayer(picture)
        for cue in cues { add(cue,style:style,to:parent) }
        config.animationTool = AVVideoCompositionCoreAnimationTool(postProcessingAsVideoLayer:picture,in:parent)
        guard let session = AVAssetExportSession(asset:composition,presetName:AVAssetExportPresetHighestQuality)
        else { throw StudioError.exportFailed }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".mp4")
        session.outputURL = url
        session.outputFileType = .mp4
        session.videoComposition = config
        await session.export()
        do {
            guard session.status == .completed else { throw session.error ?? StudioError.exportFailed }
            _ = try await ExportIntegrityVerifier.verify(url,sourceHadAudio:!audio.isEmpty,expectedFPS:fps)
            return url
        } catch {
            try? FileManager.default.removeItem(at:url)
            throw error
        }
    }
}
