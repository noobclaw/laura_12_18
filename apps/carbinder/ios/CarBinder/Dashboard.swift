import SwiftUI
import PDFKit

struct Heading: View {
    let text: String
    var body: some View { Text(text).font(.custom("Inter-Bold",size:19)) }
}
struct Panel<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(alignment:.leading,spacing:11,content:content)
            .frame(maxWidth:.infinity,alignment:.leading).padding().background(.white,in:RoundedRectangle(cornerRadius:20))
            .overlay(RoundedRectangle(cornerRadius:20).stroke(Color(UIColor(rgb:0xE5E8ED)),lineWidth:1))
    }
}
struct Action: View {
    let label: String
    let action: () -> Void
    var body: some View {
        Button(action:action) {
            Text(label).font(.custom("Inter-Bold",size:16)).foregroundColor(.white)
                .frame(maxWidth:.infinity,minHeight:48).background(Color(signalRed),in:RoundedRectangle(cornerRadius:14))
        }.buttonStyle(.plain)
    }
}
struct Tag: View {
    let text: String
    var tone = 0
    var body: some View {
        let color = Color(statusColors[tone])
        Text(text).font(.custom("Inter-Bold",size:12)).foregroundColor(color).padding(.horizontal,10).padding(.vertical,6)
            .background(color.opacity(0.10),in:Capsule())
    }
}
struct Switcher: View {
    @EnvironmentObject var m: GarageStore

    @ViewBuilder private func vehicleMenu(_ v: Vehicle) -> some View {
        let kind: String = m.t("v\(v.kind)")
        Menu {
            ForEach(m.book.cars) { car in Button(car.name) { m.selected = car.name } }
        } label: {
            HStack { Text(v.name).bold(); Spacer(); Image(systemName:"chevron.down") }
                .padding(14).background(.white,in:Capsule()).foregroundColor(Color(asphalt))
        }
        HStack {
            Text("\(kind)   •   \(v.meter.reading) \(distances[v.d])").foregroundColor(Color(steel))
            Spacer()
            Button { m.page = "vehicle" } label: { Label(m.t("vehicle"),systemImage:"pencil") }
        }
    }

    @ViewBuilder private var demoMenu: some View {
        let t = m.t
        let real: [Vehicle] = m.book.cars.filter { !$0.demo }
        Menu(t("demo")+" ▾") {
            if real.count < m.book.cars.count {
                Button(t("clear"),role:.destructive) { m.commit(Book(cars:real),snapshot:true) }
            }
            Button(t("reset")) {
                if allowed(m.pro,real.count+1) {
                    let demo = demoWithReceipt()
                    m.commit(Book(cars:real+[demo]),snapshot:true,select:demo.name)
                } else { m.gate() }
            }
        }
    }

    var body: some View {
        if let v = m.current { vehicleMenu(v) }
        if m.tab == 0 || m.current == nil {
            HStack {
                Button("+ "+m.t("add")) { if allowed(m.pro,m.book.cars.count+1) { m.page = "add" } else { m.gate() } }
                Spacer()
                demoMenu
            }
        }
    }
}
struct Trend: View {
    let points: [Double]
    var body: some View {
        Canvas { ctx,size in drawTrend(&ctx,size:size) }.frame(height:42)
    }

    private func drawTrend(_ ctx: inout GraphicsContext,size: CGSize) {
        guard points.count >= 2,let low = points.min(),let high = points.max() else { return }
        let range: Double = max(0.001,high-low)
        let width: CGFloat = size.width-8
        let height: CGFloat = size.height-8
        let teal = Color(statusColors[0])
        var path = Path()
        for (i,x) in points.enumerated() {
            let px: CGFloat = 4 + width * CGFloat(i) / CGFloat(points.count-1)
            let normalized: CGFloat = CGFloat((x-low)/range)
            let py: CGFloat = 4 + height * (1-normalized)
            let p = CGPoint(x:px,y:py)
            if i == 0 { path.move(to:p) } else { path.addLine(to:p) }
            let dot = CGRect(x:px-3,y:py-3,width:6,height:6)
            ctx.fill(Path(ellipseIn:dot),with:.color(teal))
        }
        ctx.stroke(path,with:.color(teal),style:StrokeStyle(lineWidth:3,lineJoin:.round))
    }
}
struct Dial: View {
    let fraction: Double, number: String, label: String
    var body: some View {
        VStack(spacing:4) {
            Canvas { ctx,size in drawDial(&ctx,size:size) }.frame(height:80)
            Heading(text:number)
            Text(label).font(.caption).foregroundColor(Color(steel))
        }.frame(maxWidth:.infinity)
    }

    private func drawArcs(_ ctx: inout GraphicsContext,center: CGPoint,radius: CGFloat) {
        let style = StrokeStyle(lineWidth:6,lineCap:.round)
        for i in 0...1 {
            let end: Angle = .degrees(i == 0 ? 360 : 210)
            let color: Color = i == 0 ? Color(UIColor(rgb:0xE5E8ED)) : Color(signalRed)
            var arc = Path()
            arc.addArc(center:center,radius:radius,startAngle:.degrees(180),endAngle:end,clockwise:false)
            ctx.stroke(arc,with:.color(color),style:style)
        }
    }

    private func drawDial(_ ctx: inout GraphicsContext,size: CGSize) {
        let radius: CGFloat = min(size.width*0.46,size.height*0.87)
        let center = CGPoint(x:size.width/2,y:size.height-6)
        func point(_ f: Double,_ scale: CGFloat) -> CGPoint {
            let angle: Double = .pi * (1+f)
            let length: CGFloat = radius * scale
            let x: CGFloat = center.x + length * CGFloat(cos(angle))
            let y: CGFloat = center.y + length * CGFloat(sin(angle))
            return CGPoint(x:x,y:y)
        }
        drawArcs(&ctx,center:center,radius:radius)
        var ticks = Path()
        for i in 0...20 {
            let position: Double = Double(i)/20
            let inner: CGFloat = i%5 == 0 ? 0.72 : 0.82
            ticks.move(to:point(position,0.9))
            ticks.addLine(to:point(position,inner))
        }
        ctx.stroke(ticks,with:.color(Color(steel)),lineWidth:1)
        let clamped: Double = max(0,min(1,fraction))
        var hand = Path()
        hand.move(to:center)
        hand.addLine(to:point(clamped,0.72))
        ctx.stroke(hand,with:.color(Color(signalRed)),style:StrokeStyle(lineWidth:3,lineCap:.round))
        let hub = CGRect(x:center.x-5,y:center.y-5,width:10,height:10)
        ctx.fill(Path(ellipseIn:hub),with:.color(Color(asphalt)))
    }
}
struct Hero: View {
    @EnvironmentObject var m: GarageStore
    let v: Vehicle

    @ViewBuilder private func metric(_ label: String,_ value: String) -> some View {
        VStack(alignment:.leading,spacing:6) {
            Text(label).opacity(0.7)
            Heading(text:value)
        }
    }

    var body: some View {
        let t = m.t, d = distances[v.d]
        let total: String = "\(v.total.fmt(2)) \(currencies[v.c])"
        let average: String = "\(v.average.fmt()) \(v.unit) (\(volumes[v.u]) + \(d))"
        let points: [Double] = Array(v.trend.suffix(12))
        VStack(alignment:.leading,spacing:9) {
            HStack {
                metric(t("total"),total)
                Spacer()
                metric(t("cost")+" / "+d,v.per.fmt(3))
            }
            Divider().overlay(Color(steel))
            Text(t("economy")).opacity(0.7)
            Heading(text:average)
            Trend(points:points)
        }.padding(20).foregroundColor(.white).background(Color(asphalt),in:RoundedRectangle(cornerRadius:22))
    }
}
struct RulePanel: View {
    @EnvironmentObject var m: GarageStore
    let v: Vehicle, r: Rule
    @ViewBuilder private var dials: some View {
        let remaining: Double = r.due-v.meter
        let days: Int = r.days()
        let timeFraction: Double = Double(days)/(30.4375*Double(r.months))
        let distanceLabel: String = distances[v.d]+" "+m.t("left")
        HStack {
            Dial(fraction:remaining/r.span,number:remaining.reading,label:distanceLabel)
            Dial(fraction:timeFraction,number:String(days),label:m.t("days"))
        }
    }

    var body: some View {
        let t = m.t, state = r.state(v.meter)
        Panel {
            HStack { Heading(text:t("s\(r.kind)")); Spacer(); Tag(text:t("st\(state)"),tone:state) }
            dials
            Divider()
            HStack {
                Button(r.date+"  ✎") { m.completion = r; m.page = "interval" }.foregroundColor(Color(steel))
                Spacer()
                Button(t("complete")) { m.log(false,r) }
            }
        }
    }
}
struct Dashboard: View {
    @EnvironmentObject var m: GarageStore
    let v: Vehicle
    private var recentEntries: ArraySlice<Entry> {
        let sorted: [Entry] = v.entries.sorted { $0.date > $1.date }
        return sorted.prefix(3)
    }
    var body: some View {
        Hero(v:v)
        Action(label:"+ "+m.t("log_entry")) { m.log() }
        Heading(text:m.t("health"))
        ForEach(v.rules) { r in RulePanel(v:v,r:r) }
        Heading(text:m.t("recent"))
        ForEach(recentEntries) { a in Record(v:v,a:a) }
    }
}
struct Record: View {
    @EnvironmentObject var m: GarageStore
    let v: Vehicle, a: Entry

    private var meterText: String {
        let reading: String = "\(a.meter.reading) \(distances[v.d])"
        guard a.fuel > 0 else { return reading }
        let fuel: String = "\(a.fuel.fmt(2)) \(volumes[v.u])"
        return "\(reading)  •  \(fuel)"
    }

    @ViewBuilder private var recordHeader: some View {
        let cost: String = "\(a.cost.fmt(2)) \(currencies[v.c])"
        HStack {
            Text(a.title).bold()
            Spacer()
            Text(cost).bold()
        }
    }

    @ViewBuilder private var recordTags: some View {
        HStack {
            Tag(text:m.t("guard_iso")+" ✓")
            if !a.photo.isEmpty {
                Button {
                    m.receipt = a.photo
                    m.page = "receipt"
                } label: { Tag(text:m.t("receipt")+" ✓") }
            }
        }
    }

    var body: some View {
        let dateAndShop: String = "\(a.date)  •  \(a.shop)"
        Panel {
            recordHeader
            Text(dateAndShop).foregroundColor(Color(steel))
            Text(meterText)
            recordTags
        }
    }
}
struct Ledger: View {
    @EnvironmentObject var m: GarageStore
    let v: Vehicle
    @State var query = ""
    @State var filter = 0
    var list: [Entry] {
        v.entries.filter { a in
            let matches = query.isEmpty || "\(a.date) \(a.shop) \(a.title)".localizedCaseInsensitiveContains(query)
            return matches && [true,a.fuel == 0,a.fuel > 0,!a.photo.isEmpty][filter]
        }.sorted { $0.date > $1.date }
    }
    @ViewBuilder private var filterPicker: some View {
        let keys: [String] = ["all_entries","service","fuel","receipts"]
        Picker("",selection:$filter) {
            ForEach(keys.indices,id:\.self) { i in Text(m.t(keys[i])).tag(i) }
        }.pickerStyle(.segmented)
    }
    var body: some View {
        HStack {
            Action(label:"+ "+m.t("service")) { m.log() }
            Action(label:"+ "+m.t("fill")) { m.log(true) }
        }
        TextField(m.t("search"),text:$query).textFieldStyle(.roundedBorder)
        filterPicker
        DataButtons()
        ForEach(list) { a in Record(v:v,a:a) }
    }
}
struct PreviewPDF: UIViewRepresentable {
    let data: Data
    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        return view
    }
    func updateUIView(_ view: PDFView,context: Context) { view.document = PDFDocument(data:data) }
}
struct BinderView: View {
    @EnvironmentObject var m: GarageStore
    let v: Vehicle
    var body: some View {
        let data = Artwork(t:m.t).pdf(v)
        Heading(text:m.t("binder"))
        PreviewPDF(data:data).frame(height:465)
        Action(label:m.t("export_pdf")+"   ♛") { if m.pro { m.share(data,"pdf",true) } else { m.gate() } }
        Action(label:m.t("share")) { m.page = "share" }
    }
}
struct CardPage: View {
    @EnvironmentObject var m: GarageStore
    let v: Vehicle
    @State var hide = true
    var body: some View {
        let card = Artwork(t:m.t).card(v,hide)
        Image(uiImage:card).resizable().scaledToFit()
        Toggle(m.t("hide"),isOn:$hide)
        Action(label:m.t("share")) { m.share(card.pngData(),"png",true) }
    }
}
