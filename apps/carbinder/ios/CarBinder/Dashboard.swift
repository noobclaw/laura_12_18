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
    var body: some View {
        let t = m.t
        if let v = m.current {
            Menu {
                ForEach(m.book.cars) { car in Button(car.name) { m.selected = car.name } }
            } label: {
                HStack { Text(v.name).bold(); Spacer(); Image(systemName:"chevron.down") }
                    .padding(14).background(.white,in:Capsule()).foregroundColor(Color(asphalt))
            }
            HStack {
                Text("\(t("v\(v.kind)"))   •   \(v.meter.reading) \(distances[v.d])").foregroundColor(Color(steel))
                Spacer()
                Button { m.page = "vehicle" } label: { Label(t("vehicle"),systemImage:"pencil") }
            }
        }
        if m.tab == 0 || m.current == nil {
            HStack {
                Button("+ "+t("add")) { if allowed(m.pro,m.book.cars.count+1) { m.page = "add" } else { m.gate() } }
                Spacer()
                Menu(t("demo")+" ▾") {
                    let real = m.book.cars.filter { !$0.demo }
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
        }
    }
}
struct Trend: View {
    let points: [Double]
    var body: some View {
        Canvas { ctx,size in
            guard points.count >= 2,let low = points.min(),let high = points.max() else { return }
            var path = Path()
            let teal = Color(statusColors[0])
            for (i,x) in points.enumerated() {
                let px = 4+(size.width-8)*CGFloat(i)/CGFloat(points.count-1)
                let py = 4+(size.height-8)*(1-CGFloat((x-low)/max(0.001,high-low)))
                let p = CGPoint(x:px,y:py)
                if i == 0 { path.move(to:p) } else { path.addLine(to:p) }
                ctx.fill(Path(ellipseIn:CGRect(x:px-3,y:py-3,width:6,height:6)),with:.color(teal))
            }
            ctx.stroke(path,with:.color(teal),style:StrokeStyle(lineWidth:3,lineJoin:.round))
        }.frame(height:42)
    }
}
struct Dial: View {
    let fraction: Double, number: String, label: String
    var body: some View {
        VStack(spacing:4) {
            Canvas { ctx,size in
                let r = min(size.width*0.46,size.height*0.87)
                let center = CGPoint(x:size.width/2,y:size.height-6)
                func point(_ f: Double,_ k: CGFloat) -> CGPoint {
                    let angle = Double.pi*(1+f)
                    return CGPoint(x:center.x+r*k*CGFloat(cos(angle)),y:center.y+r*k*CGFloat(sin(angle)))
                }
                for i in 0...1 {
                    var arc = Path()
                    arc.addArc(center:center,radius:r,startAngle:.degrees(180),endAngle:.degrees(i == 0 ? 360 : 210),clockwise:false)
                    ctx.stroke(arc,with:.color(Color(i == 0 ? UIColor(rgb:0xE5E8ED) : signalRed)),style:StrokeStyle(lineWidth:6,lineCap:.round))
                }
                var ticks = Path()
                for i in 0...20 {
                    ticks.move(to:point(Double(i)/20,0.9))
                    ticks.addLine(to:point(Double(i)/20,i%5 == 0 ? 0.72 : 0.82))
                }
                ctx.stroke(ticks,with:.color(Color(steel)),lineWidth:1)
                var hand = Path()
                hand.move(to:center)
                hand.addLine(to:point(max(0,min(1,fraction)),0.72))
                ctx.stroke(hand,with:.color(Color(signalRed)),style:StrokeStyle(lineWidth:3,lineCap:.round))
                ctx.fill(Path(ellipseIn:CGRect(x:center.x-5,y:center.y-5,width:10,height:10)),with:.color(Color(asphalt)))
            }.frame(height:80)
            Heading(text:number)
            Text(label).font(.caption).foregroundColor(Color(steel))
        }.frame(maxWidth:.infinity)
    }
}
struct Hero: View {
    @EnvironmentObject var m: GarageStore
    let v: Vehicle
    var body: some View {
        let t = m.t, d = distances[v.d]
        VStack(alignment:.leading,spacing:9) {
            HStack {
                VStack(alignment:.leading,spacing:6) {
                    Text(t("total")).opacity(0.7)
                    Heading(text:"\(v.total.fmt(2)) \(currencies[v.c])")
                }
                Spacer()
                VStack(alignment:.leading,spacing:6) {
                    Text(t("cost")+" / "+d).opacity(0.7)
                    Heading(text:v.per.fmt(3))
                }
            }
            Divider().overlay(Color(steel))
            Text(t("economy")).opacity(0.7)
            Heading(text:"\(v.average.fmt()) \(v.unit) (\(volumes[v.u]) + \(d))")
            Trend(points:Array(v.trend.suffix(12)))
        }.padding(20).foregroundColor(.white).background(Color(asphalt),in:RoundedRectangle(cornerRadius:22))
    }
}
struct RulePanel: View {
    @EnvironmentObject var m: GarageStore
    let v: Vehicle, r: Rule
    var body: some View {
        let t = m.t, state = r.state(v.meter)
        Panel {
            HStack { Heading(text:t("s\(r.kind)")); Spacer(); Tag(text:t("st\(state)"),tone:state) }
            HStack {
                Dial(fraction:(r.due-v.meter)/r.span,number:(r.due-v.meter).reading,label:distances[v.d]+" "+t("left"))
                Dial(fraction:Double(r.days())/(30.4375*Double(r.months)),number:String(r.days()),label:t("days"))
            }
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
    var body: some View {
        Hero(v:v)
        Action(label:"+ "+m.t("log_entry")) { m.log() }
        Heading(text:m.t("health"))
        ForEach(v.rules) { r in RulePanel(v:v,r:r) }
        Heading(text:m.t("recent"))
        ForEach(v.entries.sorted { $0.date > $1.date }.prefix(3)) { a in Record(v:v,a:a) }
    }
}
struct Record: View {
    @EnvironmentObject var m: GarageStore
    let v: Vehicle, a: Entry
    var body: some View {
        Panel {
            HStack { Text(a.title).bold(); Spacer(); Text(a.cost.fmt(2)+" "+currencies[v.c]).bold() }
            Text(a.date+"  •  "+a.shop).foregroundColor(Color(steel))
            Text(a.meter.reading+" "+distances[v.d]+(a.fuel > 0 ? "  •  "+a.fuel.fmt(2)+" "+volumes[v.u] : ""))
            HStack {
                Tag(text:m.t("guard_iso")+" ✓")
                if !a.photo.isEmpty {
                    Button { m.receipt = a.photo; m.page = "receipt" } label: { Tag(text:m.t("receipt")+" ✓") }
                }
            }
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
            let matches = query.isEmpty || (a.date+" "+a.shop+" "+a.title).localizedCaseInsensitiveContains(query)
            return matches && [true,a.fuel == 0,a.fuel > 0,!a.photo.isEmpty][filter]
        }.sorted { $0.date > $1.date }
    }
    var body: some View {
        HStack {
            Action(label:"+ "+m.t("service")) { m.log() }
            Action(label:"+ "+m.t("fill")) { m.log(true) }
        }
        TextField(m.t("search"),text:$query).textFieldStyle(.roundedBorder)
        Picker("",selection:$filter) {
            ForEach(0..<4,id:\.self) { i in Text(m.t(["all_entries","service","fuel","receipts"][i])).tag(i) }
        }.pickerStyle(.segmented)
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
