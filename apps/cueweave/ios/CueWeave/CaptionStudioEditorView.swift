import SwiftUI
import AVFoundation

final class VideoSurface: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
}
struct PlayerSurface: UIViewRepresentable {
    let player: AVPlayer
    func makeUIView(context: Context) -> VideoSurface {
        let view = VideoSurface()
        (view.layer as? AVPlayerLayer)?.player = player
        return view
    }
    func updateUIView(_ uiView: VideoSurface, context: Context) {}
}

struct CaptionPreviewCanvas: View, Equatable {
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.player === rhs.player && lhs.cue == rhs.cue && lhs.active == rhs.active &&
            lhs.style == rhs.style && lhs.safe == rhs.safe && lhs.label == rhs.label
    }
    let player: AVPlayer
    let cue: CaptionCue?
    let active: String?
    let style: CaptionStyle
    let safe: Bool
    let label: String
    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width, height = geo.size.height
            ZStack {
                PlayerSurface(player:player)
                if let cue {
                    let art = CaptionArtwork.draw(cue,style:style,width:800,active:active)
                    Image(uiImage:art).resizable().scaledToFit().frame(width:width)
                        .position(x:width/2,y:height*CGFloat(style.y)/100)
                }
                if safe {
                    RoundedRectangle(cornerRadius:4).stroke(Color.amber,style:StrokeStyle(lineWidth:0.7,dash:[3,3]))
                        .frame(width:width*0.84,height:height*0.74).position(x:width*0.47,y:height*0.44)
                    Text(label.uppercased()).font(.system(size:9,weight:.bold,design:.monospaced))
                        .foregroundColor(.amber).padding(3).background(.black.opacity(0.55))
                        .position(x:width*0.21,y:height*0.04)
                }
            }
        }.background(.black).clipShape(RoundedRectangle(cornerRadius:13))
    }
}

struct WaveTrack: View {
    let project: CaptionProject
    let ms: Int
    let word: TimedWord?
    var seek: (Int) -> Void
    @State private var origin: Int?
    var body: some View {
        Canvas { ctx, size in
            let pixels = size.width / 3600
            let mid = size.width/2
            for sec in (ms/1000-2)...(ms/1000+2) where sec >= 0 {
                let x = mid + CGFloat(sec*1000-ms)*pixels
                let label = Text(timecode(sec*1000,precision:false)).font(.system(size:10,design:.monospaced)).foregroundColor(.muted)
                ctx.draw(label,at:CGPoint(x:x,y:8))
            }
            for i in -62...62 {
                let t = ms+i*30
                guard t >= 0 && t < project.durationMs else { continue }
                let index = t*32/1000
                let peak = project.wave.indices.contains(index) ? CGFloat(project.wave[index]) : 0
                let height: CGFloat = project.demo ? 4+abs(sin(CGFloat(index)*0.43))*19 : 3+sqrt(peak)*28
                let hot = t >= (word?.startMs ?? 0) && t < (word?.endMs ?? 0)
                ctx.fill(Path(CGRect(x:mid+CGFloat(i*30)*pixels,y:43-height/2,width:1.8,height:height)),
                         with:.color(hot ? .cinema : .muted))
            }
            ctx.fill(Path(CGRect(x:mid-1,y:1,width:2,height:62)),with:.color(.cinema))
            ctx.fill(Path(ellipseIn:CGRect(x:mid-5,y:0,width:10,height:10)),with:.color(.cinema))
        }.frame(height:64).contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance:0).onChanged { value in
            if origin == nil { origin = ms }
            seek((origin ?? ms) - Int(value.translation.width*10))
        }.onEnded { _ in origin = nil })
    }
}

struct CaptionStudioEditorView: View {
    @Binding var project: CaptionProject
    @EnvironmentObject private var studio: Studio
    @State private var player = AVPlayer()
    @State private var ms = 0
    @State private var ratio: CGFloat = 9/16
    @State private var safe = true
    @State private var selected: String?
    @State private var change = ""
    @State private var importing = false
    @State private var playing = false
    @State private var observer: Any?
    private var cues: [CaptionCue] { project.timeline.cues }
    private var ci: Int { cues.lastIndex(where: { $0.startMs <= ms }) ?? 0 }
    private var cue: CaptionCue { cues[ci] }
    private var wi: Int { cue.words.lastIndex(where: { $0.startMs <= ms }) ?? 0 }
    private var current: TimedWord { cue.words[wi] }

    private func seek(_ time: Int) {
        ms = max(0,min(time,project.durationMs))
        player.seek(to:CMTime(value:Int64(ms),timescale:1000),toleranceBefore:.zero,toleranceAfter:.zero)
    }
    private func edit(_ w: TimedWord) {
        playing = false
        player.pause()
        seek(w.startMs)
        selected = w.id
        change = w.text
    }
    private func commit() {
        guard let selected else { return }
        do {
            try project.timeline.editWordText(cueId:cue.id,wordId:selected,newText:change)
            self.selected = nil
        } catch { studio.notice = "file_error" }
    }
    private func step(_ direction: Int) {
        let list = project.timeline.words
        if let index = list.firstIndex(where: { $0.id == current.id }) {
            seek(list[max(0,min(list.count-1,index+direction))].startMs)
        }
    }
    var body: some View {
        VStack(spacing:0) {
            GeometryReader { geo in
                CaptionPreviewCanvas(player:player,cue:ms >= cue.startMs && ms < cue.endMs ? cue : nil,
                                     active:ms < current.endMs ? current.id : nil,style:project.style,
                                     safe:safe,label:studio.t("safe"))
                    .equatable().aspectRatio(ratio,contentMode:.fit).frame(width:geo.size.width,height:geo.size.height)
            }.padding(.horizontal,16).padding(.top,6)
            HStack(spacing:17) {
                Text(timecode(ms)).fontWeight(.bold) + Text(" / "+timecode(project.durationMs)).foregroundColor(.muted)
                Spacer()
                Button { step(-1) } label: { Image(systemName:"backward.end.fill") }
                Button {
                    if playing { player.pause() } else {
                        if ms >= project.durationMs-35 { seek(0) }
                        player.play()
                    }
                    playing.toggle()
                    selected = nil
                } label: { Image(systemName:playing ? "pause.fill" : "play.fill").font(.title3) }
                Button { step(1) } label: { Image(systemName:"forward.end.fill") }
                Button { playing = false; player.pause(); importing = true } label: {
                    Image(systemName:"doc.badge.plus")
                }.accessibilityLabel(studio.t("import_srt"))
            }.font(.system(size:13,design:.monospaced)).minimumScaleFactor(0.65).lineLimit(1).padding(16)
            VStack(spacing:8) {
                HStack {
                    Text(studio.t("track")).font(.deck(15,true))
                    Spacer()
                    Label(studio.t("locked"),systemImage:"lock").font(.deck(12,true)).foregroundColor(.amber)
                        .padding(6).background(Color.amber.opacity(0.08)).clipShape(Capsule())
                }.lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal,14)
                WaveTrack(project:project,ms:ms,word:current) { time in
                    playing = false
                    player.pause()
                    selected = nil
                    seek(time)
                }
                if selected != nil {
                    HStack {
                        TextField(studio.t("edit"),text:$change).textFieldStyle(.roundedBorder).onSubmit(commit)
                        Button("OK",action:commit).foregroundColor(.amber)
                        Button { selected = nil } label: { Image(systemName:"xmark") }
                    }.padding(.horizontal)
                } else {
                    ScrollViewReader { scroll in
                        ScrollView(.horizontal,showsIndicators:false) {
                            HStack(spacing:5) {
                                ForEach(cue.words) { word in
                                    Button(word.text) { edit(word) }.font(.deck(13,true))
                                        .padding(.horizontal,11).frame(height:34)
                                        .background(word.id == current.id ? Color.cinema : Color.edge)
                                        .cornerRadius(7).id(word.id)
                                }
                            }.padding(.horizontal,12)
                        }.onChange(of:current.id) { id in scroll.scrollTo(id,anchor:.center) }
                    }
                }
                Divider()
                tools
            }.padding(.vertical,10).background(Color.deck.ignoresSafeArea(edges:.bottom))
        }.background(Color.obsidian.ignoresSafeArea()).buttonStyle(.plain)
        .navigationTitle(studio.t("editor")).navigationBarTitleDisplayMode(.inline)
        .toolbar { Button { studio.card(project,ms:ms) } label: { Image(systemName:"square.and.arrow.up") } }
        .modifier(SubtitlePicker(shown:$importing) { subtitles in
            guard let first = subtitles.first, first.startMs < project.durationMs else {
                studio.notice = "file_error"
                return
            }
            project.timeline.cues = subtitles
            selected = nil
            seek(first.startMs)
        })
        .onChange(of:project.timeline) { _ in
            project.modified = Date()
            project.exported = false
            studio.save()
        }
        .onAppear {
            player.replaceCurrentItem(with:AVPlayerItem(url:project.url))
            seek(project.demo && ms == 0 ? 12480 : ms)
            observer = player.addPeriodicTimeObserver(forInterval:CMTime(value:1,timescale:60),queue:.main) { t in
                if playing && t.seconds.isFinite {
                    ms = Int((t.seconds*1000).rounded())
                    if ms >= project.durationMs-10 { playing = false }
                }
            }
        }
        .task {
            if let track = try? await AVURLAsset(url:project.url).loadTracks(withMediaType:.video).first,
               let (size,transform) = try? await track.load(.naturalSize,.preferredTransform) {
                let frame = CGRect(origin:.zero,size:size).applying(transform)
                ratio = frame.width/frame.height
            }
        }
        .onDisappear {
            playing = false
            player.pause()
            if let observer { player.removeTimeObserver(observer); self.observer = nil }
        }
    }
    private func icon(_ key: String, _ image: String) -> some View {
        VStack(spacing:6) { Image(systemName:image).font(.system(size:17)); Text(studio.t(key)).font(.deck(11)) }
            .lineLimit(1).minimumScaleFactor(0.55).frame(maxWidth:.infinity)
    }
    private var tools: some View {
        HStack(spacing:0) {
            Button { edit(current) } label: { icon("edit","pencil") }
            Button {
                let id = cue.id, index = wi
                selected = nil
                project.timeline.splitCue(cueId:id,atWordIndex:index)
            } label: { icon("split","rectangle.split.2x1") }.disabled(wi == 0)
            Button {
                if ci+1 < cues.count {
                    let first = cue.id, next = cues[ci+1].id
                    selected = nil
                    project.timeline.mergeCues(firstCueId:first,secondCueId:next)
                }
            } label: { icon("merge","arrow.triangle.merge") }.disabled(ci+1 >= cues.count)
            Button {
                let i = ci, j = wi
                project.timeline.cues[i].words[j].isEmphasized.toggle()
            } label: {
                icon("emphasis","bold").foregroundColor(current.isEmphasized ? .amber : .muted)
            }
            Button { studio.path.append(.style(project.id)) } label: { icon("style","textformat") }
            Button { safe.toggle() } label: { icon("safe","viewfinder").foregroundColor(safe ? .amber : .muted) }
        }.foregroundColor(.muted)
    }
}
