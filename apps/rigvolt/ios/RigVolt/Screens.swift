import SwiftUI

struct Entry: View {
    let label: String
    @Binding var value: String
    var numeric = true
    var body: some View {
        VStack(alignment:.leading, spacing:5) {
            Text(label).font(.caption).foregroundColor(dim)
            TextField(label,text:$value).keyboardType(numeric ? .decimalPad : .default)
                .padding(10).background(pine,in:RoundedRectangle(cornerRadius:9))
                .onChange(of:value) { new in
                    if new.count > 40 { value = String(new.prefix(40)) }
                }
        }
    }
}
func parse(_ text: String, max: Double) -> Double {
    guard let n = Double(text.replacingOccurrences(of:",",with:".")), n > 0, n <= max else { return 0 }
    return n
}
struct LoadScreen: View {
    @EnvironmentObject var s: Store
    @State var editing: Int?
    var r: Rig { s.rig }
    var body: some View {
        Panel {
            Text(s.t("daily")).foregroundColor(dim)
            Text(num(r.wh) + " Wh  ·  " + num(r.ah) + " Ah").font(.title2.bold()).foregroundColor(gold)
            Row(s.t("bank"), num(r.bank) + " Ah · " + num(r.bank * r.voltage / 1000) + " kWh")
            Row(s.t("solar"),num(r.solar) + " W")
            Row("MPPT",num(r.mppt) + " A · ≥ " + num(r.pvMin) + " V")
            Row(s.t("inverter"), num(r.inverter) + " W")
        }
        Panel {
            Text(s.t("loads")).font(.headline)
            ForEach(Array(r.loads.enumerated()),id:\.offset) { i, load in
                HStack {
                    VStack(alignment:.leading,spacing:4) {
                        Text(load.custom ? load.name : s.t(load.name)).bold()
                        Text(num(load.watts) + " W × " + num(load.hours) + " h · " + (load.ac ? "AC" : "DC"))
                            .font(.caption).foregroundColor(dim)
                    }
                    Spacer()
                    Text(num(load.wh) + " Wh").font(.footnote)
                    Button { editing = editing == i ? nil : i } label: { Image(systemName:"pencil") }
                        .accessibilityLabel(s.t("hours"))
                    Button { editing = nil; s.rig.loads.remove(at:i) } label: { Image(systemName:"minus.circle").foregroundColor(orange) }
                        .accessibilityLabel(s.t("remove"))
                }
                if editing == i {
                    LoadEditor(original:load) { changed in
                        guard s.rig.loads.indices.contains(i) else { return }
                        s.rig.loads[i] = changed
                        editing = nil
                    }
                }
            }
            Menu {
                ForEach(presets,id:\.name) { p in
                    Button(s.t(p.name) + " · " + num(p.watts) + " W") { s.rig.loads.append(p) }
                }
            } label: { Label(s.t("add") + " · " + s.t("loads"),systemImage:"plus.circle.fill") }
            Divider()
            LoadEditor(original:nil) { s.rig.loads.append($0) }
        }
        sizing
    }
    var sizing: some View {
        Panel {
            Stepper(s.t("days") + " · \(r.days)",value:$s.rig.days,in:1...5)
            RigStatusPill(labels:["LiFePO₄ · 85% DoD","AGM · 50% DoD"],index:r.lithium ? 0 : 1) { s.rig.lithium = $0 == 0 }
            Text(s.t("temp"))
            let temps = [20,0,-10,-20]
            RigStatusPill(labels:temps.map(s.temperature),index:temps.firstIndex(of:r.temp) ?? 0) { s.rig.temp = temps[$0] }
            Row(s.t("capacity"),num(r.capacity * 100) + "%")
            Freeze()
            Stepper(s.t("sun") + " · " + num(r.sun),value:$s.rig.sun,in:2.5...6.5,step:0.5)
            Group {
                Row(s.t("charger"),"−" + num(r.offset) + " Wh")
                RigStatusPill(labels:["0 A","30 A","50 A"],index:[0,30,50].firstIndex(of:r.charger) ?? 0) {
                    s.rig.charger = [0,30,50][$0]
                }
                if r.charger > 0 {
                    Stepper(s.t("drive") + " · " + num(r.drive),value:$s.rig.drive,in:0...24,step:0.5)
                }
            }
            Text("PV η 80% · Vmp ≈ 2 × V · MPPT ≥ 1.5 × Vmp\nMPPT A × 1.25 · AC W × 1.25")
                .font(.footnote).foregroundColor(dim)
            Text(s.t("verify")).font(.footnote).foregroundColor(dim)
        }
    }
}
struct LoadEditor: View {
    @EnvironmentObject var s: Store
    let original: Load?
    var save: (Load) -> Void
    @State var name = ""
    @State var watts = ""
    @State var hours = ""
    @State var ac = false
    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            if original == nil {
                Entry(label:s.t("custom") + " · " + s.t("name_label"),value:$name,numeric:false)
            }
            HStack {
                Entry(label:"W",value:$watts)
                Entry(label:s.t("hours"),value:$hours)
            }
            let w = parse(watts,max:100000)
            let h = parse(hours,max:24)
            HStack {
                RigStatusPill(labels:["DC","AC · 88%"],index:ac ? 1 : 0) { ac = $0 == 1 }
                Spacer()
                Button(s.t(original == nil ? "add" : "done")) {
                    save(Load(name:original?.name ?? name,watts:w,hours:h,ac:ac,custom:original?.custom ?? true))
                    name = ""; watts = ""; hours = ""
                }.disabled((original == nil && name.trimmingCharacters(in:.whitespaces).isEmpty) || w == 0 || h == 0)
            }
        }.onAppear {
            if let original { watts = num(original.watts,5); hours = num(original.hours,5); ac = original.ac }
        }
    }
}
struct Results: View {
    @EnvironmentObject var s: Store
    let run: Run
    var body: some View {
        if let x = run.solution {
            HStack(spacing:10) {
                Panel {
                    Label(s.t("gauge"),systemImage:"cable.connector").foregroundColor(dim)
                    Text(x.cable.awg + " AWG").font(.title2.bold())
                    Text(num(x.cable.area) + " mm² · " + num(x.percent) + "%").foregroundColor(green)
                }
                Panel {
                    Label(s.t("fuse"),systemImage:"bolt.shield").foregroundColor(dim)
                    Text("\(x.fuse) A").font(.title2.bold())
                    Text(x.type + " · " + num(run.amps) + " A").foregroundColor(gold)
                }
            }.font(.footnote).lineLimit(1).minimumScaleFactor(0.7)
        } else {
            Text(run.amps == 0 ? "0 A · —" : s.t("unsafe_run")).foregroundColor(orange)
        }
    }
}
struct WireScreen: View {
    @EnvironmentObject var s: Store
    var paywall: () -> Void
    @State var amps = ""
    @State var length = ""
    var run: Run {
        var r = s.rig.draft
        r.amps = parse(amps,max:100000)
        r.feet = parse(length,max:100000) / s.scale
        r.voltage = s.rig.voltage
        return r
    }
    var body: some View {
        Panel {
            Menu {
                ForEach(branches.indices,id:\.self) { i in
                    Button(s.t(branches[i])) { s.rig.draft.branch = i; s.rig.draft.name = "" }
                }
            } label: { Text(s.t(branches[run.branch]) + " ⌄").bold() }
            Entry(label:s.t("name_label"),value:$s.rig.draft.name,numeric:false)
            HStack {
                Entry(label:s.t("current") + " (A)",value:$amps).onChange(of:amps) { _ in s.rig.draft.amps = run.amps }
                Entry(label:s.t("one_way") + " (\(s.unit))",value:$length).onChange(of:length) { _ in s.rig.draft.feet = run.feet }
            }
            Row(s.t("round_trip") + " = 2×",s.distance(run.feet * 2))
            RigStatusPill(labels:[s.t("critical"),s.t("normal_run")],index:run.critical ? 0 : 1) { s.rig.draft.critical = $0 == 0 }
            RigStatusPill(labels:[s.t("marine"),s.t("auto_wire")],index:run.marine ? 0 : 1) { s.rig.draft.marine = $0 == 0 }
            Toggle(s.t("bundle"),isOn:$s.rig.draft.bundled)
            Toggle(s.t("extra"),isOn:$s.rig.draft.extra)
        }.onAppear {
            amps = num(s.rig.draft.amps,5); length = num(s.rig.draft.feet * s.scale,5)
        }.onChange(of:s.metric) { _ in length = num(s.rig.draft.feet * s.scale,5) }
        Results(run:run)
        Panel {
            if let x = run.solution {
                Row(s.t("drop"),num(x.drop,4) + " V · " + num(x.percent,3) + "%")
                Row(s.t("loss"),num(x.loss,3) + " W")
                Row(s.t("limit"),"\(run.marine ? x.cable.marine : x.cable.auto) × " + num(run.factor,3) + " = " + num(x.limit,3) + " A")
            }
            Text("ABYC · Cu · ΔV = I × 2L × ρ / mm²\n1.25 × A ≤ " + s.t("fuse") + " ≤ " + s.t("limit")).font(.footnote)
            Text(s.t("protect")).bold().foregroundColor(gold)
            Text(s.t("verify")).font(.footnote).foregroundColor(dim)
            Button(s.t("save")) {
                let snapshot = run
                if s.rig.canSave(s.pro) { s.rig.schedule.append(snapshot) } else { paywall() }
            }.disabled(run.solution == nil)
        }
        Panel {
            Row(s.t("schedule"),"\(s.rig.schedule.count)" + (s.pro ? "" : " / 3"))
            ForEach(Array(s.rig.schedule.enumerated()),id:\.offset) { i, saved in
                HStack {
                    VStack(alignment:.leading,spacing:4) {
                        Text(s.title(saved)).bold()
                        Text(s.summary(saved)).font(.caption).foregroundColor(dim)
                    }
                    Spacer()
                    Button { s.rig.schedule.remove(at:i) } label: { Image(systemName:"trash").foregroundColor(orange) }
                        .accessibilityLabel(s.t("remove"))
                }
            }
        }
    }
}
