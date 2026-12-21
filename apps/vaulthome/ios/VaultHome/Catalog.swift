import SwiftUI

extension Color {
    init(rgb: Int) {
        self.init(red:Double(rgb >> 16)/255, green:Double((rgb >> 8) & 255)/255, blue:Double(rgb & 255)/255)
    }
}
let linen = Color(rgb:0xFAF7F2), ink = Color(rgb:0x231F1B), muted = Color(rgb:0x6B6258)
let bronze = Color(rgb:0xB87D2B), edge = Color(rgb:0xE6DFD5)
let palette = [bronze,Color(rgb:0x557865),Color(rgb:0x89634C),Color(rgb:0x57718A),Color(rgb:0xA15947)]
let tabs = ["inventory","boxes","claim"]
let tabIcons = ["house","qrcode","doc.text"]
func display(_ size:CGFloat) -> Font { .system(size:size,weight:.bold,design:.serif) }

struct Branch: Shape {
    let last:Bool
    func path(in rect:CGRect) -> Path {
        Path { p in
            p.move(to:CGPoint(x:1,y:0))
            p.addLine(to:CGPoint(x:1,y:rect.midY-8))
            p.addQuadCurve(to:CGPoint(x:rect.width,y:rect.midY),control:CGPoint(x:1,y:rect.midY))
            if !last {
                p.move(to:CGPoint(x:1,y:rect.midY-8))
                p.addLine(to:CGPoint(x:1,y:rect.height))
            }
        }
    }
}
struct Catalog: View {
    @EnvironmentObject var s: Store
    @State private var tab = 0
    @State private var q = ""
    @State private var filter = ""
    @State private var expanded: Set<String> = ["room1"]
    @State private var folded: Set<String> = []
    var h: Home { s.home }
    var body: some View {
        VStack(spacing:0) {
            HStack(spacing:15) {
                Text("VaultHome").font(display(31)).minimumScaleFactor(0.65).lineLimit(1)
                Spacer(minLength:0)
                icon("square.and.arrow.up","share")
                icon("gearshape","settings")
                icon("crown","unlock").foregroundStyle(bronze)
            }.font(.title2).padding(.vertical,12).padding(.horizontal,20)
            Divider().padding(.horizontal,20)
            ScrollView {
                LazyVStack(alignment:.leading,spacing:14) {
                    if tab == 0 { overview; inventory }
                    if tab == 1 { labels }
                    if tab == 2 { claim }
                    if tab != 2 { tools }
                }.padding(.horizontal,18).padding(.vertical,16)
            }.id(tab)
            Divider()
            HStack {
                ForEach(tabs.indices,id:\.self) { i in
                    Button { tab = i } label: {
                        VStack(spacing:2) {
                            Image(systemName:tabIcons[i]).font(.title2)
                            Text(s.t(tabs[i])).font(.caption.bold()).lineLimit(1).minimumScaleFactor(0.65)
                        }.frame(maxWidth:.infinity).padding(.vertical,7)
                    }.foregroundColor(tab == i ? Color(rgb:0x995F16) : muted)
                }
            }.background(Color.white.opacity(0.6))
        }
        .font(.custom("Inter-Medium",size:15)).foregroundColor(ink).buttonStyle(.plain).background(linen.ignoresSafeArea())
        .sheet(item:$s.panel) { panel in Editor(panel:panel).environmentObject(s) }
        .sheet(isPresented:Binding(get:{ s.paywall && s.panel == nil },set:{ if !$0 { s.paywall = false } })) {
            Paywall().environmentObject(s)
        }
        .alert("VaultHome",isPresented:Binding(get:{ s.notice != nil && s.panel == nil && !s.paywall },set:{ if !$0 { s.notice = nil } })) {
            Button(s.t("done")) { s.notice = nil }
        } message: { Text(s.t(s.notice ?? "")) }
    }
    func icon(_ image:String,_ key:String) -> some View {
        Button { s.open(key) } label: { Image(systemName:image).frame(minWidth:24,minHeight:36) }.accessibilityLabel(s.t(key))
    }
    var overview: some View {
        Group {
            HStack(spacing:0) {
                VStack(alignment:.leading,spacing:5) {
                    Text(s.t("replacement").uppercased()).font(.system(size:11,weight:.bold)).tracking(1).foregroundColor(muted)
                    Text(h.money(h.total)).font(.system(size:45,design:.serif)).lineLimit(1).minimumScaleFactor(0.38)
                    Text("\(h.rooms.count) \(s.t("rooms").lowercased()) · \(h.boxes.count) \(s.t("bins").lowercased()) · \(h.items.count) \(s.t("items").lowercased())")
                        .font(.system(size:12,weight:.medium)).foregroundColor(muted).lineLimit(2).minimumScaleFactor(0.75)
                }.frame(maxWidth:.infinity,alignment:.leading)
                Image("crest").resizable().scaledToFit().frame(maxWidth:155)
            }
            if h.total > 0 {
                GeometryReader { geo in
                    HStack(spacing:0) {
                        ForEach(h.rooms.indices,id:\.self) { i in
                            let part = CGFloat(h.subtotal(h.rooms[i].id)) / CGFloat(h.total)
                            palette[i % palette.count].frame(width:geo.size.width*part)
                                .overlay(alignment:.trailing) { if part > 0 && i < h.rooms.count-1 { linen.frame(width:3) } }
                        }
                    }.clipShape(Capsule())
                }.frame(height:10)
            }
            LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:8) {
                ForEach(h.rooms.indices,id:\.self) { i in
                    let r = h.rooms[i]
                    HStack(spacing:6) {
                        Circle().fill(palette[i % palette.count]).frame(width:9,height:9)
                        Text(r.name).foregroundColor(muted)
                        Text(h.money(h.subtotal(r.id))).bold()
                    }.font(.system(size:13)).lineLimit(1).minimumScaleFactor(0.65).frame(maxWidth:.infinity,alignment:i%2 == 0 ? .leading : .trailing)
                }
            }
        }
    }
    var inventory: some View {
        Group {
            HStack {
                Image(systemName:"magnifyingglass")
                TextField(s.t("search"),text:$q)
                if !q.isEmpty { Button { q = "" } label: { Image(systemName:"xmark.circle") } }
                Menu {
                    Button(s.t("allrooms")) { filter = "" }
                    ForEach(h.rooms) { r in Button(r.name) { filter = r.id } }
                } label: { Image(systemName:"slider.horizontal.3").foregroundColor(filter.isEmpty ? muted : bronze) }
            }.padding(12).background(Color(rgb:0xEFEAE3),in:RoundedRectangle(cornerRadius:14))
            HStack {
                Text(s.t("rooms")).font(display(26))
                Spacer()
                Button { s.open("add") } label: {
                    Label(s.t("add"),systemImage:"plus").font(.subheadline.bold()).foregroundColor(.white)
                        .padding(.horizontal,14).padding(.vertical,10).background(bronze,in:Capsule())
                }
            }
            ForEach(h.rooms) { r in
                if filter == r.id || !h.rooms.contains(where: { $0.id == filter }) {
                    roomCard(r)
                }
            }
        }
    }
    func roomCard(_ room: Room) -> some View {
        let bins = h.boxes.filter { $0.room == room.id }
        let all = q.isEmpty || room.name.localizedCaseInsensitiveContains(q)
        let visible = bins.filter { b in
            all || b.code == q || b.name.localizedCaseInsensitiveContains(q) ||
                h.items.contains { $0.box == b.id && $0.matches(q) }
        }
        let open = expanded.contains(room.id) || !q.isEmpty
        let index = h.rooms.firstIndex(of:room) ?? 0
        let color = palette[index % palette.count]
        return Group {
            if all || !visible.isEmpty {
                VStack(alignment:.leading,spacing:0) {
                    Button {
                        if open { expanded.remove(room.id) } else { expanded.insert(room.id) }
                    } label: {
                        HStack(spacing:10) {
                            Image(systemName:index == 0 ? "sofa" : "house").foregroundColor(color)
                                .frame(width:36,height:36).background(color.opacity(0.12),in:RoundedRectangle(cornerRadius:10))
                            Text(room.name).font(.headline)
                            Spacer()
                            Text(h.money(h.subtotal(room.id))).font(.subheadline.bold())
                            Image(systemName:open ? "chevron.down":"chevron.right").font(.caption)
                        }.contentShape(Rectangle()).padding(.vertical,13)
                    }.contextMenu { roomActions(room) }
                    if open {
                        Divider()
                        ForEach(visible) { b in
                            binRows(b,all:all || b.code == q || b.name.localizedCaseInsensitiveContains(q))
                        }
                        HStack {
                            Menu(room.name) { roomActions(room) }
                            Spacer()
                            Button(s.t("addbox")) { s.open("addbox",room:room) }
                        }.font(.caption.bold()).foregroundColor(bronze).padding(.vertical,10)
                    }
                }.padding(.horizontal,14).background(.white,in:RoundedRectangle(cornerRadius:18))
                    .overlay(RoundedRectangle(cornerRadius:18).stroke(edge))
            }
        }
    }
    @ViewBuilder func roomActions(_ r:Room) -> some View {
        Button(s.t("rename")) { s.open("rename",room:r) }
        Button(s.t("addbox")) { s.open("addbox",room:r) }
        Button(s.t("delete"),role:.destructive) { s.open("delete",room:r) }
    }
    func binRows(_ bin:Bin,all:Bool) -> some View {
        let open = !folded.contains(bin.id) || !q.isEmpty
        let children = h.items.filter { $0.box == bin.id && (all || $0.matches(q)) }
        return VStack(alignment:.leading,spacing:0) {
            HStack(spacing:5) {
                Branch(last:true).stroke(Color(rgb:0xDAC6A9)).frame(width:18)
                Button {
                    if open { folded.insert(bin.id) } else { folded.remove(bin.id) }
                } label: {
                    HStack {
                        Image(systemName:"shippingbox").foregroundColor(bronze)
                        Text(bin.name).font(.subheadline.weight(.medium))
                        Spacer()
                        Image(systemName:open ? "chevron.down":"chevron.right").font(.caption)
                    }.contentShape(Rectangle())
                }
                Menu { boxActions(bin) } label: { Image(systemName:"ellipsis.circle").frame(width:30,height:40) }
            }.foregroundColor(muted).frame(minHeight:42).padding(.leading,16)
            if open {
                ForEach(children) { item in
                    Button { s.open("edit",box:bin,item:item) } label: {
                        HStack(spacing:7) {
                            Branch(last:item.id == children.last?.id).stroke(Color(rgb:0xDAC6A9)).frame(width:15)
                            thumbnail(item)
                            VStack(alignment:.leading,spacing:2) {
                                Text(item.name).font(.subheadline.weight(.medium))
                                Text(item.notes.isEmpty ? item.serial : item.notes).font(.caption).foregroundColor(muted).lineLimit(1)
                            }
                            Spacer(minLength:0)
                            Text(h.money(item.value)).font(.subheadline.weight(.medium))
                            Image(systemName:"chevron.right").font(.caption2).foregroundColor(muted)
                        }.frame(minHeight:53).contentShape(Rectangle())
                    }.overlay(alignment:.bottom) { Divider().padding(.leading,70) }
                }.padding(.leading,45)
                HStack {
                    moveButton(bin)
                    Spacer()
                    Button(s.t("add")) { s.open("add",box:bin) }
                }.font(.caption.bold()).foregroundColor(bronze).padding(.leading,47).padding(.vertical,8)
            }
        }
    }
    func thumbnail(_ item:Item) -> some View {
        Group {
            if let data = Data(base64Encoded:item.photo), let image = UIImage(data:data) {
                Image(uiImage:image).resizable().scaledToFill()
            } else { Image(systemName:"shippingbox").foregroundColor(bronze) }
        }.frame(width:40,height:40).background(linen).clipShape(RoundedRectangle(cornerRadius:9))
    }
    @ViewBuilder func moveButton(_ b:Bin) -> some View {
        let rooms = h.rooms.filter { $0.id != b.room }
        if let r = rooms.first, rooms.count == 1 {
            Button(s.t("move") + " → " + r.name) { move(b,r) }
        } else if rooms.isEmpty {
            Button(s.t("addroom")) { s.open("addroom") }
        } else {
            Menu(s.t("move")) { ForEach(rooms) { r in Button(r.name) { move(b,r) } } }
        }
    }
    func move(_ b:Bin,_ r:Room) {
        s.change { $0.move(b.id,to:r.id) }
        expanded.insert(r.id); filter = ""
    }
    @ViewBuilder func boxActions(_ b:Bin) -> some View {
        moveButton(b)
        Button(s.t("rename")) { s.open("rename",box:b) }
        Button(s.t("delete"),role:.destructive) { s.open("delete",box:b) }
    }
    var labels: some View {
        Group {
            Text(s.t("boxes")).font(display(27))
            Button(s.t("labels") + (s.pro ? "" : " · Pro")) { s.open("labels") }.disabled(h.boxes.isEmpty)
            ForEach(h.boxes) { b in
                VStack {
                    Text(b.name).font(.headline)
                    Text(h.rooms.first { $0.id == b.room }?.name ?? "").foregroundColor(muted)
                    Image(uiImage:Reports.qr(b.code)).interpolation(.none).resizable().frame(width:176,height:176).padding()
                    HStack { moveButton(b); Spacer(); Menu { boxActions(b) } label: { Image(systemName:"ellipsis.circle") } }
                }.padding().background(.white,in:RoundedRectangle(cornerRadius:18))
            }
        }
    }
    var claim: some View {
        Group {
            Text(s.t("binder")).font(display(26))
            overview
            Button(s.t("exportpdf") + (s.pro ? "" : " · Pro")) { s.open("exportpdf") }
                .buttonStyle(.borderedProminent)
            ForEach(h.items) { item in
                HStack {
                    thumbnail(item)
                    VStack(alignment:.leading) {
                        Text(item.name).bold()
                        Text(item.serial + " · " + item.purchase).font(.caption)
                    }
                    Spacer()
                    Text(h.money(item.value))
                }
            }
        }
    }
    var tools: some View {
        VStack(spacing:12) {
            HStack {
                Button(s.t("addroom")) { s.open("addroom") }
                Spacer()
                Menu(h.currency) {
                    ForEach(currencies,id:\.self) { c in Button(c) { s.change { $0.currency = c } } }
                }
            }
            HStack {
                Button(s.t("scan")) { s.open("scan") }
                Spacer()
                Button(s.t("csv")) { s.open("csv") }
            }
            if h.items.contains(where:{ $0.id.hasPrefix("demo-") }) {
                Button(s.t("clear")) { s.change { $0.clearDemo() } }
            }
        }.font(.subheadline.bold()).foregroundColor(bronze).padding(.vertical,8)
    }
}
