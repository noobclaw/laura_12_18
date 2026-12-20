import SwiftUI
import StoreKit
import SafariServices

struct Inputs: View {
    @EnvironmentObject var s: Store
    @Environment(\.dismiss) var dismiss
    var body: some View {
        let p = s.p
        let f = s.metric ? 0.0254 : 1.0/12
        let u = s.metric ? " · m" : " · ft"
        NavigationStack {
            Form {
                Section {
                    Pick(title:s.t("type"),options:kinds.map(s.t),index:kinds.firstIndex(of:p.kind) ?? 0) { s.p.kind = kinds[$0] }
                    NumberField(title:s.t("eave")+u,value:p.width*f,range:f...(6000*f)) { s.p.width = $0/f }
                    NumberField(title:s.t("run")+u,value:p.run*f,range:(0.1*f)...(6000*f)) { s.p.run = $0/f }
                    NumberField(title:s.t("rafter")+u,value:p.height*f,range:(0.1*f*p.pitch.slope)...(6000*f*p.pitch.slope)) {
                        s.p.run = $0/f/p.pitch.slope
                    }
                    if p.kind == "hip" {
                        Pick(title:s.t("setback"),options:["45\u{00B0}",s.t("equalpitch"),s.t("measured")],
                             index:p.inset == nil ? 0 : p.inset == 0 ? 1 : 2) { mode in
                            s.p.inset = mode == 0 ? nil : (mode == 1 ? 0 : p.span)
                        }
                        if (p.inset ?? 0) > 0 {
                            NumberField(title:s.t("setback")+u,value:p.span*f,range:(0.1*f)...(p.width*f/2)) { s.p.inset = $0/f }
                        } else { PairRow(label:s.t("setback"),value:dim(p.span,s.metric)) }
                    }
                    NumberField(title:s.t("pitch")+"  / 12",value:p.rise,range:1...24) { s.p.rise = $0 }
                }
                Section {
                    Pick(title:s.t("coverage"),options:widths.map(s.inches),index:widths.firstIndex(of:p.coverage) ?? 0) { s.p.coverage = widths[$0] }
                    Pick(title:s.t("gauge"),options:gauges.map(s.t),index:gauges.firstIndex(of:p.gauge) ?? 0) { s.p.gauge = gauges[$0] }
                    Pick(title:s.t("spacing"),options:spacings.map(s.inches),index:spacings.firstIndex(of:p.spacing) ?? 0) { s.p.spacing = spacings[$0] }
                    Toggle(s.t("hem")+"  +"+s.inches(2),isOn:$s.job.plane.hem)
                    NumberField(title:s.t("building"),value:Double(p.building),range:1...9999) {
                        if s.pro { s.p.building = Int($0.rounded()) } else { dismiss(); s.page = 3 }
                    }
                }
                Text(s.t("check"))
            }.navigationTitle(s.t("edit")).navigationBarTitleDisplayMode(.inline)
                .toolbar { Button(s.t("save")) { dismiss() } }
        }
    }
}
struct PitchScreen: View {
    @EnvironmentObject var s: Store
    @StateObject var tilt = Tilt()
    @State var sliding: Double?
    @State var remove = false
    var body: some View {
        let pitch = Pitch(tilt.value ?? sliding ?? s.p.rise)
        SheetCard {
            HStack {
                Text(num(pitch.rise)+":12").font(.largeTitle.bold()).foregroundColor(oxide)
                Spacer()
                Button {
                    if tilt.active {
                        if let v = tilt.value { s.p.rise = v }
                        tilt.stop()
                    } else { tilt.start() }
                } label: { Label(s.t(tilt.active ? "hold" : "live"),systemImage:"gyroscope") }
            }
            Blueprint(p:s.p,metric:s.metric,pitch:pitch)
            HStack {
                Stat(label:s.t("angle"),value:num(pitch.angle)+"°",color:steel)
                Stat(label:s.t("slope"),value:num(pitch.slope,5))
                Stat(label:s.t("diagonal"),value:num(pitch.hip,5))
            }
            Slider(value:Binding(get:{ pitch.rise },set:{ v in tilt.stop(); sliding = v }),in:1...24,step:0.05,onEditingChanged:{ editing in
                if !editing, let v = sliding { s.p.rise = v; sliding = nil }
            })
            if tilt.failed { Text(s.t("manual")) }
        }.onDisappear { tilt.stop() }
        SheetCard {
            Text(s.t("planes")).font(.title2.bold())
            ForEach(s.job.planes.indices,id:\.self) { i in
                Button { tilt.stop(); s.job.selected = i } label: {
                    HStack {
                        Image(systemName:s.job.selected == i ? "checkmark.circle.fill" : "circle")
                        PairRow(label:s.label(i),value:quantity("area",s.job.planes[i].area,s.metric))
                    }.padding(.vertical,4)
                }.tint(s.job.selected == i ? oxide : ink)
            }
            HStack {
                Menu(s.t("addplane")) {
                    ForEach(kinds,id:\.self) { kind in
                        Button(s.t(kind)) {
                            if s.pro || s.job.planes.count < 2 {
                                tilt.stop()
                                var p = s.p
                                p.kind = kind
                                s.job.planes.append(p)
                                s.job.selected = s.job.planes.count-1
                            } else { s.page = 3 }
                        }
                    }
                }
                Spacer()
                if s.job.planes.count > 1 {
                    Button(s.t("remove"),role:.destructive) { remove = true }
                        .confirmationDialog(s.t("remove"),isPresented:$remove) {
                            Button(s.t("remove"),role:.destructive) {
                                tilt.stop()
                                let i = s.job.selected
                                s.job.selected = 0
                                s.job.planes.remove(at:i)
                            }
                        }
                }
            }
        }
    }
}
struct MetalScreen: View {
    @EnvironmentObject var s: Store
    @Binding var share: Output?
    var body: some View {
        let p = s.p
        if s.job.planes.count>1 {
            Pick(title:"",options:s.job.planes.indices.map(s.label),index:s.job.selected) { s.job.selected = $0 }
        }
        SheetCard {
            HStack {
                Text(s.t("elevation")).font(.headline)
                Spacer()
                RoofStatusPill(text:s.t(p.kind))
            }
            Blueprint(p:p,metric:s.metric)
            HStack {
                Stat(label:s.t("panels"),value:String(p.count),color:oxide)
                Divider()
                Stat(label:s.t("coil"),value:s.metric ? quantity("steel24",p.coil,true) : dim(p.coil*12,false))
                Divider()
                Stat(label:s.t("coverage"),value:s.inches(p.coverage))
            }.fixedSize(horizontal:false,vertical:true)
        }
        SheetCard {
            HStack {
                Text(s.t("cuts")).font(.headline)
                Spacer()
                Button { share = Output.csv(s) } label: { Label(s.t("export"),systemImage:"square.and.arrow.down") }.tint(steel)
            }
            Grid(horizontalSpacing:9,verticalSpacing:10) {
                GridRow {
                    ForEach(["pair","length","qty","cuttype"],id:\.self) { Text(s.t($0)).font(.caption.bold()).foregroundColor(.secondary) }
                }
                ForEach(0..<((p.count+1)/2),id:\.self) { i in
                    let c = p.cut(i)
                    let n = p.count-i
                    Divider()
                    GridRow {
                        Text(n == i+1 ? "\(n)" : "\(i+1) & \(n)").foregroundColor(oxide)
                        Text(dim(c.length,s.metric)).bold()
                        Text(n == i+1 ? "1" : "2")
                        Text(s.t(c.tapered ? "tapered" : "square")).foregroundColor(.secondary)
                    }
                }
            }.font(.subheadline).frame(maxWidth:.infinity)
        }
        SheetCard {
            Text(s.t("trim")).font(.headline)
            PairRow(label:s.t("gauge"),value:s.t(p.gauge))
            PairRow(label:s.t("clips"),value:String(p.clips))
            PairRow(label:s.t("screws"),value:String(2*p.clips))
            ForEach(trims,id:\.self) { k in PairRow(label:s.t(k),value:quantity(k,p.trim[k] ?? 0,s.metric)) }
            Text(s.t("check")).font(.footnote)
        }
    }
}
struct Waste: View {
    @EnvironmentObject var s: Store
    var body: some View {
        NumberField(title:s.t("waste")+" %",value:s.job.waste,range:0...100) { s.job.customWaste = $0 }
        Button(s.t("auto_waste")) { s.job.customWaste = nil }.disabled(s.job.customWaste == nil)
    }
}
struct Takeoff: View {
    @EnvironmentObject var s: Store
    @Binding var share: Output?
    @State var baseline: Int?
    var body: some View {
        let q = s.job.quote()
        SheetCard {
            TextField(s.t("job"),text:Binding(get:{ s.job.name },set:{ s.job.name = String($0.prefix(44)) })).textFieldStyle(.roundedBorder)
            Pick(title:s.t("material"),options:[s.t("metal"),s.t("shingles")],index:q.metal ? 0 : 1) { s.job.metal = $0 == 0 }
            Waste()
            Divider()
            PairRow(label:s.t("total"),value:usd(q.total)).font(.title2.bold()).foregroundColor(moss)
            Button { share = Output.card(s) } label: { Label(s.t("share"),systemImage:"square.and.arrow.up") }
        }
        SheetCard {
            if !s.metric { PairRow(label:s.t("roofsq"),value:num(q.squares,4)+" sq") }
            ForEach(q.keys,id:\.self) { k in
                HStack {
                    Text(s.t(k)); Spacer()
                    Text(quantity(k,q.quantities[k] ?? 0,s.metric)).foregroundColor(steel)
                    if catalog.contains(k) { Text(usd(q.cents(k))).bold() }
                }.font(.subheadline)
            }
            Divider()
            DisclosureGroup(s.t("prices")+" · USD") {
                ForEach(catalog,id:\.self) { k in
                    let f = unitFactor(k,s.metric)
                    NumberField(title:s.t(k)+" $/"+(unit(k,s.metric).isEmpty ? "1" : unit(k,s.metric)),value:(q.rates[k] ?? 0)/f,range:0...(100000/f)) {
                        s.job.rates[k] = $0*f
                    }.padding(.vertical,5)
                }
            }
        }
        SheetCard {
            Text(s.t("diff")).font(.headline)
            if !s.job.revisions.isEmpty {
                let index = min(baseline ?? s.job.revisions.count-1,s.job.revisions.count-1)
                let old = s.job.revisions[index]
                Pick(title:"",options:s.job.revisions.map { "Rev \($0.number) · "+usd($0.total) },index:index) { baseline = $0 }
                PairRow(label:"Rev \(old.number) → Rev \(q.number)",value:usd(q.total-old.total)).foregroundColor(steel)
                ForEach(["area","panels","bundles"]+catalog,id:\.self) { k in
                    let d = q.delta(old,k)
                    let price = q.cents(k)-old.cents(k)
                    if abs(d)>1e-8 || price != 0 {
                        PairRow(label:s.t(k),value:(d>0 ? "+" : "")+quantity(k,d,s.metric)+"  "+usd(price)).font(.footnote)
                    }
                }
                Button { if s.pro { share = Output.pdf(s,old) } else { s.page = 3 } } label: {
                    Label(s.t("pdf")+" · Rev \(old.number)",systemImage:"lock.doc")
                }
            }
            Button(s.t("snapshot")+" · Rev \(q.number)") {
                s.job.revisions.append(q)
                baseline = s.job.revisions.count-1
            }.buttonStyle(.borderedProminent)
        }
    }
}
private struct PrivacySheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}

private struct PrivacyButton: View {
    @EnvironmentObject var s: Store
    @State private var showingPrivacy = false

    var body: some View {
        Button(s.t("privacy")) { showingPrivacy = true }
            .sheet(isPresented: $showingPrivacy) { PrivacySheet(url: s.privacy) }
    }
}

struct Settings: View {
    @EnvironmentObject var s: Store
    @Environment(\.dismiss) var dismiss
    @Environment(\.requestReview) var requestReview
    var body: some View {
        NavigationStack {
            Form {
                Pick(title:s.t("language"),options:languageNames,index:languages.firstIndex(of:s.lang) ?? 0) { s.lang = languages[$0] }
                PrivacyButton()
                Pick(title:s.t("units"),options:["ft / in / sq","m / mm / m²"],index:s.metric ? 1 : 0) { s.metric = $0 == 1 }
                Waste()
                Button(s.t("restore")) { dismiss(); Task { await s.restore() } }
                Button(s.t("rate")) { requestReview() }
            }.navigationTitle(s.t("settings")).toolbar { Button("OK") { dismiss() } }
        }
    }
}
struct ProScreen: View {
    @EnvironmentObject var s: Store
    var body: some View {
        SheetCard { Text(s.t("free")).font(.title2.bold()); Text(s.t("basic")) }
        SheetCard {
            RoofStatusPill(text:s.pro ? s.t("forever") : "RoofSeam Pro")
            Text(s.t("unlimited"))
            Label(s.t("pdf"),systemImage:"lock.doc")
            if !s.pro {
                Button(s.t("buy") + (s.product.map { " · " + $0.displayPrice } ?? "")) { Task { await s.buy() } }
                    .buttonStyle(.borderedProminent).disabled(s.busy)
            }
            Button(s.t("restore")) { Task { await s.restore() } }.disabled(s.busy)
            Text(s.t("terms")).font(.footnote)
            PrivacyButton()
        }
    }
}
