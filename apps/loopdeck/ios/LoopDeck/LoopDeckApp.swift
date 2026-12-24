import SwiftUI
import AVFoundation

extension Color {
    static let night = Color(rgb:0x111016), deck = Color(rgb:0x1B1924), well = Color(rgb:0x252232)
    static let edge = Color(rgb:0x343046), ink = Color(rgb:0xF8F7FC), muted = Color(rgb:0xAAA5B9)
    static let amber = Color(rgb:0xF59E0B), electric = Color(rgb:0x06B6D4), emerald = Color(rgb:0x22C55E)
    init(rgb:Int) {
        self.init(red:Double(rgb>>16)/255,green:Double((rgb>>8)&255)/255,blue:Double(rgb&255)/255)
    }
}
extension View {
    func panelStyle(_ active:Bool = false,_ fill:Color = .deck) -> some View {
        background(active ? Color.amber.opacity(0.16) : fill,in:RoundedRectangle(cornerRadius:14))
            .overlay(RoundedRectangle(cornerRadius:14).stroke(active ? Color.amber : Color.edge))
    }
}
@main struct LoopDeckApp:App {
    @StateObject private var s = Store()
    @StateObject private var d = Deck()
    var body:some Scene {
        WindowGroup {
            Workbench(d:d,s:s)
                .preferredColorScheme(.dark).tint(.amber)
                .task { d.setup(); await s.refresh(); await s.loadProduct() }
                .task { await s.listen() }
                .onChange(of:s.pro) { pro in
                    if !pro { d.training = false; d.gains = [0,0,0]; d.tune() }
                }
        }
    }
}
struct Nudge:View {
    var value:String
    var title = ""
    var color:Color = .electric
    var size:CGFloat = 15
    var change:(Int)->Void
    var body:some View {
        VStack(spacing:5) {
            if !title.isEmpty {
                Text(title.uppercased()).font(.system(size:11,weight:.bold)).tracking(1.1).foregroundColor(.muted)
            }
            HStack(spacing:0) {
                key(-1)
                Text(value).font(.system(size:size,weight:.bold)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.6).foregroundColor(color).frame(maxWidth:.infinity)
                key(1)
            }
        }.padding(.horizontal,4).padding(.vertical,title.isEmpty ? 1 : 9)
            .panelStyle(false,title.isEmpty ? .well : .deck)
    }
    func key(_ n:Int)->some View {
        Button { change(n) } label:{
            Image(systemName:n<0 ? "minus" : "plus").font(.system(size:17,weight:.medium))
                .frame(width:34,height:36).background(Color.well,in:Circle()).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}
struct Workbench:View {
    @ObservedObject var d:Deck
    @ObservedObject var s:Store
    var video:Bool { d.prepared?.video != nil }
    var body:some View {
        VStack(spacing:0) {
            header
            if d.busy { ProgressView().padding(5) }
            ScrollView {
                VStack(spacing:0) {
                    if video && !d.collapsed && !d.full {
                        VideoStage(d:d,s:s).aspectRatio(2.28,contentMode:.fit).transition(.opacity.combined(with:.move(edge:.top)))
                    }
                    Waveform(d:d,s:s)
                    VStack(spacing:14) {
                        controls
                        HStack {
                            Nudge(value:"\(d.tempo)%",title:s.t("tempo"),size:23) {
                                d.training = false; d.tempo = speed(d.tempo+$0); d.tune()
                            }
                            Nudge(value:"\(d.st) st",title:s.t("pitch"),size:22) {
                                d.st = min(12,max(-12,d.st+$0)); d.tune()
                            }
                        }
                        saved
                        trainer
                        HStack {
                            Nudge(value:"5%",title:s.t("tempo")) {
                                d.training = false; d.tempo = speed(d.tempo+5*$0); d.tune()
                            }
                            Nudge(value:"\(d.cents) ¢",title:s.t("fine")) {
                                d.cents = min(50,max(-50,d.cents+$0)); d.tune()
                            }
                        }
                        Button { d.panel = s.pro ? "eq" : "pro" } label:{
                            Label(s.t("eq"),systemImage:"slider.horizontal.3").foregroundColor(.electric)
                                .padding(14).frame(maxWidth:.infinity).panelStyle()
                        }
                    }.padding(16)
                }
            }
        }.background(Color.night.ignoresSafeArea()).foregroundColor(.ink).font(.system(size:15,weight:.semibold))
            .buttonStyle(.plain)
            .sheet(isPresented:Binding(get:{ !d.panel.isEmpty },set:{ if !$0 { d.dismiss() } })) {
                Panels(d:d,s:s).presentationDetents([.medium,.large]).presentationDragIndicator(.visible)
            }
            .fullScreenCover(isPresented:$d.full) {
                VideoStage(d:d,s:s).overlay(alignment:.top) { play.padding() }
                    .background(Color.black.ignoresSafeArea()).foregroundColor(.ink)
            }
            .alert(s.t("fileerror"),isPresented:Binding(get:{ d.failed && d.panel.isEmpty },set:{ d.failed = $0 })) {
                Button(s.t("done")) {}
            }
    }
    func icon(_ symbol:String,_ key:String,_ action:@escaping ()->Void) -> some View {
        Button(action:action) {
            Image(systemName:symbol).font(.system(size:20,weight:.medium)).frame(width:36,height:40)
                .contentShape(Rectangle())
        }.accessibilityLabel(s.t(key))
    }
    var header:some View {
        HStack(spacing:3) {
            icon("books.vertical","library") { d.panel = "library" }
            Button {
                if video { withAnimation { d.collapsed.toggle() } } else { d.panel = "library" }
            } label:{
                VStack(alignment:.leading,spacing:3) {
                    Text(d.song.title).font(.system(size:18,weight:.bold))
                    HStack(spacing:4) {
                        Image(systemName:video ? "video" : "waveform")
                        Text(s.t(video ? "video" : "audio")+" · "+s.t("local"))
                        if video { Image(systemName:d.collapsed ? "chevron.down" : "chevron.up") }
                    }.font(.system(size:11,weight:.medium)).foregroundColor(.muted)
                }.lineLimit(1).frame(maxWidth:.infinity,alignment:.leading)
            }
            icon("square.and.arrow.up","share") { d.panel = "share" }
            icon("gearshape","settings") { d.panel = "settings" }
            icon("crown","Pro") { d.panel = "pro" }.foregroundColor(.amber)
        }.padding(.horizontal,10).padding(.vertical,8)
    }
    var play:some View {
        Button { d.toggle() } label:{
            Image(systemName:d.playing ? "pause.fill" : "play.fill").font(.system(size:27,weight:.bold))
                .foregroundColor(.night).frame(width:62,height:62)
                .background(LinearGradient(colors:[Color(rgb:0x4ADE80),.emerald],startPoint:.top,endPoint:.bottom),in:Circle())
                .shadow(color:.emerald.opacity(0.25),radius:12)
        }.accessibilityLabel(s.t(d.playing ? "pause" : "play"))
    }
    var controls:some View {
        HStack {
            icon("repeat","loop") { d.loop.toggle(); d.training = false; d.seek(d.position) }
                .foregroundColor(d.loop ? .amber : .ink).padding(.horizontal,4).panelStyle(d.loop)
            Spacer()
            icon("gobackward.5","−5s") { d.skip(-5) }
            Spacer(); play; Spacer()
            icon("goforward.5","+5s") { d.skip(5) }
            Spacer()
            icon("bookmark","save") { d.panel = "save" }
        }
    }
    var saved:some View {
        VStack(spacing:9) {
            HStack {
                Text(s.t("saved")).font(.system(size:18,weight:.bold))
                Spacer()
                Button("＋ "+s.t("save")) { d.panel = "save" }.foregroundColor(.amber)
            }
            ScrollView(.horizontal,showsIndicators:false) {
                HStack {
                    ForEach(Array(d.marks.enumerated()),id:\.offset) { i,m in
                        let active = d.region.a == m.startSec && d.region.b == m.endSec
                        HStack(spacing:0) {
                            Button(d.song.demo && ["intro","riff","solo"].contains(m.title) ? s.t(m.title) : m.title) {
                                d.apply(m,pro:s.pro)
                            }.padding(.leading,12).frame(minWidth:72,minHeight:39).foregroundColor(active ? .amber : .ink)
                            Button {
                                d.removed = (i,m)
                                var next = d.marks; next.remove(at:i); d.write(next)
                            } label:{
                                Image(systemName:"xmark").font(.system(size:11)).frame(width:28,height:36)
                            }.foregroundColor(.muted).accessibilityLabel(s.t("delete"))
                        }.panelStyle(active)
                    }
                }.padding(1)
            }
            if let (index,mark) = d.removed {
                Button("↶  "+s.t("undo")+"  ·  "+mark.title) {
                    guard allowed(d.marks.count,s.pro) else { d.panel = "pro"; return }
                    var next = d.marks; next.insert(mark,at:min(index,next.count))
                    d.write(next); d.removed = nil
                }.foregroundColor(.amber)
            }
        }
    }
    var trainer:some View {
        Button { d.panel = s.pro ? "trainer" : "pro" } label:{
            HStack {
                Image(systemName:"chart.line.uptrend.xyaxis").foregroundColor(.electric)
                VStack(alignment:.leading,spacing:4) {
                    Text(s.t("trainer")).font(.system(size:14,weight:.bold))
                    Text(s.t("interval").replacingOccurrences(of:"{s}",with:String(d.ramp.step))
                        .replacingOccurrences(of:"{n}",with:String(d.ramp.every))).font(.system(size:12)).foregroundColor(.muted)
                }
                Spacer()
                Text("\(d.training ? d.tempo : d.ramp.start)% → \(d.ramp.target)%").foregroundColor(.electric)
                Image(systemName:"chevron.right").foregroundColor(.muted)
            }.minimumScaleFactor(0.75).padding(13).panelStyle()
        }
    }
}

struct PlayerSurface:UIViewRepresentable {
    let player:AVPlayer?
    final class Surface:UIView {
        override class var layerClass:AnyClass { AVPlayerLayer.self }
    }
    func makeUIView(context:Context)->Surface { Surface() }
    func updateUIView(_ view:Surface,context:Context) {
        (view.layer as? AVPlayerLayer)?.player = player
    }
}
struct VideoStage:View {
    @ObservedObject var d:Deck
    @ObservedObject var s:Store
    @State private var base:CGFloat?
    var body:some View {
        ZStack(alignment:.bottom) {
            Color.black
            PlayerSurface(player:d.transport.movie)
                .scaleEffect(x:d.stage.scaleX,y:d.stage.zoom)
                .gesture(MagnificationGesture().onChanged { value in
                    if base == nil { base = d.stage.zoom }
                    d.stage.scale((base ?? 1)*value)
                }.onEnded { _ in base = nil })
            HStack {
                Button { d.stage.mirror.toggle() } label:{
                    Label(s.t("mirror"),systemImage:"arrow.left.and.right.righttriangle.left.righttriangle.right")
                        .font(.system(size:13,weight:.semibold)).padding(10)
                        .foregroundColor(d.stage.mirror ? .amber : .ink)
                }.background(Color.night.opacity(0.8),in:Capsule())
                Spacer()
                Nudge(value:String(format:"%.1f×",d.stage.zoom),color:.ink,size:13) {
                    d.stage.scale(d.stage.zoom+CGFloat($0)/10)
                }.frame(width:118)
                Button { d.full.toggle() } label:{
                    Image(systemName:d.full ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                        .frame(width:38,height:38).background(Color.night.opacity(0.8),in:Circle())
                }.accessibilityLabel(s.t("expand"))
            }.padding(12)
        }.clipped().buttonStyle(.plain)
    }
}

struct Waveform:View {
    @ObservedObject var d:Deck
    @ObservedObject var s:Store
    @State private var drag:Int?
    @State private var resume = false
    var body:some View {
        VStack(spacing:5) {
            HStack {
                Text(stamp(d.position)).bold()
                Text("/  "+stamp(d.length)).foregroundColor(.muted)
                Spacer()
                Text("↻  "+String(format:"%.1f s ",d.region.b-d.region.a)+s.t("loop"))
                    .foregroundColor(.amber)
            }.font(.system(size:14,weight:.semibold,design:.monospaced)).padding(.horizontal,16)
            GeometryReader { proxy in
                let w = proxy.size.width
                let a = w*CGFloat(d.region.a/d.length)
                let b = w*CGFloat(d.region.b/d.length)
                ZStack(alignment:.topLeading) {
                    Canvas { ctx,size in
                        for i in 0...50 {
                            let x = CGFloat(i)*w/50
                            let major = i%5 == 0
                            if major { ctx.fill(Path(CGRect(x:x,y:15,width:1,height:92)),with:.color(.edge)) }
                            ctx.fill(Path(CGRect(x:x,y:major ? 112 : 116,width:1,height:major ? 7 : 3)),with:.color(.muted.opacity(0.55)))
                        }
                        let box = Path(CGRect(x:a,y:15,width:b-a,height:92))
                        ctx.fill(box,with:.color(.amber.opacity(0.09)))
                        ctx.stroke(box,with:.color(.amber.opacity(0.1)),lineWidth:7)
                        ctx.stroke(box,with:.color(.amber),lineWidth:1.8)
                        bars(&ctx,w,a,b,61,40,d.prepared?.peaks ?? [])
                        let x = w*CGFloat(d.position/d.length)
                        ctx.fill(Path(CGRect(x:x-1,y:11,width:2,height:101)),with:.color(.ink))
                        var head = Path()
                        head.move(to:CGPoint(x:x-6,y:7)); head.addLine(to:CGPoint(x:x+6,y:7))
                        head.addLine(to:CGPoint(x:x,y:17)); head.closeSubpath()
                        ctx.fill(head,with:.color(.ink))
                    }
                    handle("A",max(0,a-21))
                    handle("B",min(w-22,b-1))
                }.contentShape(Rectangle()).gesture(DragGesture(minimumDistance:0).onChanged { g in
                    let x = g.startLocation.x
                    if drag == nil {
                        resume = d.playing
                        if resume { d.pause() }
                        drag = min(abs(x-a),abs(x-b)) < 21 ? (abs(x-a)<abs(x-b) ? 0 : 1) : 2
                    }
                    let sec = Double(g.location.x/max(w,1))*d.length
                    if drag == 2 { d.seek(sec) } else { d.trim(drag == 0,sec) }
                }.onEnded { _ in
                    drag = nil
                    if resume { d.play() }
                    resume = false
                })
            }.frame(height:119)
            HStack {
                ForEach(0..<5,id:\.self) { i in
                    if i>0 { Spacer() }
                    Text(String(stamp(d.length*Double(i)/4).dropLast(2)))
                }
            }.font(.system(size:11,design:.monospaced)).foregroundColor(.muted).padding(.horizontal,12)
            HStack {
                Nudge(value:"A  "+stamp(d.region.a),color:.amber,size:14) { d.trim(true,d.region.a+Double($0)/10) }
                Nudge(value:"B  "+stamp(d.region.b),color:.amber,size:14) { d.trim(false,d.region.b+Double($0)/10) }
            }.padding(.horizontal,15)
        }.padding(.vertical,10).background(Color.deck)
    }
    func handle(_ letter:String,_ x:CGFloat)->some View {
        Text(letter).font(.system(size:15,weight:.bold)).frame(width:22,height:23)
            .foregroundColor(.night).background(Color.amber,in:RoundedRectangle(cornerRadius:5)).offset(x:x,y:5)
    }
}
func bars(_ ctx:inout GraphicsContext,_ w:CGFloat,_ a:CGFloat,_ b:CGFloat,_ mid:CGFloat,_ amp:CGFloat,_ peaks:[Float]) {
    for (i,v) in peaks.enumerated() {
        let x = (CGFloat(i)+0.5)*w/160
        let h = 1+CGFloat(v)*amp
        let rect = CGRect(x:x-w/470,y:mid-h,width:w/235,height:h*2)
        ctx.fill(Path(roundedRect:rect,cornerRadius:1),with:.color(x>=a && x<=b ? .amber : Color(rgb:0x716B88)))
    }
}
struct PracticeCard:View {
    @ObservedObject var d:Deck
    @ObservedObject var s:Store
    var body:some View {
        VStack(alignment:.leading,spacing:45) {
            Text("LoopDeck").foregroundColor(.amber)
            Text(s.t("card")).font(.system(size:48)).foregroundColor(.muted)
            Text(d.song.title).lineLimit(2).minimumScaleFactor(0.5)
            Canvas { ctx,size in
                let a = size.width*CGFloat(d.region.a/d.length)
                let b = size.width*CGFloat(d.region.b/d.length)
                bars(&ctx,size.width,a,b,size.height/2,size.height*0.46,d.prepared?.peaks ?? [])
            }
            Text(stamp(d.region.a)+" – "+stamp(d.region.b)).minimumScaleFactor(0.5).lineLimit(1)
            Text("\(d.tempo)%   \(d.st) st   \(d.cents) ¢").foregroundColor(.electric)
            Text(s.t("loop")+" × "+String(d.wraps)).font(.system(size:48))
        }.font(.system(size:74,weight:.bold)).foregroundColor(.ink)
            .padding(70).frame(maxWidth:.infinity,maxHeight:.infinity).background(Color.night)
    }
}
