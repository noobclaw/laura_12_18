import SwiftUI

func hatch(_ ctx:inout GraphicsContext,_ rect:CGRect) {
    var g = ctx
    g.clip(to:Path(rect))
    g.fill(Path(rect),with:.color(.white))
    var x = rect.minX-rect.height
    while x<rect.maxX {
        var line = Path()
        line.move(to:CGPoint(x:x,y:rect.maxY))
        line.addLine(to:CGPoint(x:x+rect.height,y:rect.minY))
        g.stroke(line,with:.color(Color(hex:0x91A1BB)),lineWidth:1.6)
        x += 5
    }
}
struct TimelineBar:View {
    let d:Display, e:Entry
    var c:Calendar { d.book.cal }
    var a:Date { e.shift.start.date }
    var b:Date { e.shift.end.date }
    var overnight:Bool { !c.isDate(a,inSameDayAs:b) }
    var hour:Int { overnight ? min(c.minute(a)/60,max(12,(c.minute(b)+59)/60)) : 0 }
    var body:some View {
        let start = c.at(a,hour*60)
        let end = c.at(c.plus(a,1),hour*60)
        let midnight = c.startOfDay(for:c.plus(a,1)).epoch
        Canvas { ctx,size in
            let w = size.width
            func x(_ stamp:Int) -> CGFloat { w*CGFloat(stamp-start)/CGFloat(end-start) }
            let back = CGRect(x:0,y:15,width:w,height:24)
            ctx.fill(Path(roundedRect:back,cornerRadius:5),with:.color(Color(hex:0xEAEFF6)))
            for i in 0...24 {
                let pos = w*CGFloat(i)/24
                ctx.fill(Path(CGRect(x:pos,y:i%3 == 0 ? 7 : 9,width:0.8,height:i%3 == 0 ? 6 : 4)),with:.color(muted.opacity(0.65)))
            }
            for block in e.blocks {
                let rect = CGRect(x:x(block.start),y:15,width:x(block.end)-x(block.start),height:24)
                if block.kind == 2 { hatch(&ctx,rect.intersection(back)) }
                else { ctx.fill(Path(rect),with:.color(block.kind == 0 ? blue : orange)) }
                if block.night {
                    ctx.fill(Path(CGRect(x:rect.minX,y:42,width:rect.width,height:5)),with:.color(teal))
                }
            }
            if overnight {
                let m = x(midnight)
                ctx.fill(Path(CGRect(x:m-1.5,y:0,width:3,height:50)),with:.color(.white))
                ctx.fill(Path(CGRect(x:m-0.7,y:0,width:1.4,height:50)),with:.color(orange))
                var marker = Path()
                marker.move(to:CGPoint(x:m-4,y:0))
                marker.addLine(to:CGPoint(x:m+4,y:0))
                marker.addLine(to:CGPoint(x:m,y:6))
                ctx.fill(marker,with:.color(orange))
            }
        }.frame(height:50).clipped()
        HStack(spacing:0) {
            ForEach(0..<5) { i in
                let h = (hour+6*i)%24
                if i>0 { Spacer() }
                Text(clock(h*60)).foregroundColor(h == 0 && overnight ? orange : muted)
                    .font(.system(size:11,weight:h == 0 ? .bold : .medium))
            }
        }
    }
}
struct Feature:View {
    let d:Display,e:Entry
    var a:Date { e.shift.start.date }
    var b:Date { e.shift.end.date }
    var overnight:Bool { !d.book.cal.isDate(a,inSameDayAs:b) }
    var body:some View {
        VStack(spacing:10) {
            HStack(spacing:10) {
                Image(systemName:overnight ? "moon.fill" : "sun.max.fill").foregroundColor(orange)
                    .frame(width:36,height:36).background(Color(hex:0xFFEFE5),in:RoundedRectangle(cornerRadius:11))
                VStack(alignment:.leading,spacing:3) {
                    Text(e.job.name).font(.system(size:16,weight:.bold)).fit()
                    Text(d.date(a)+(e.shift.planned ? " · "+d.t("planned") : "")).font(.system(size:12,weight:.medium)).foregroundColor(muted)
                }
                Spacer()
                Text(d.duration(e.pay.hours)).font(.system(size:14,weight:.bold)).foregroundColor(blue)
                    .padding(.horizontal,11).padding(.vertical,6).background(pale,in:RoundedRectangle(cornerRadius:10))
            }
            HStack(spacing:10) {
                Text(d.date(a,"HH:mm"))
                Image(systemName:"arrow.right").font(.system(size:19)).foregroundColor(muted)
                Text(d.date(b,"HH:mm"))
                if overnight {
                    Text(d.t("nextday")).font(.system(size:12,weight:.bold)).foregroundColor(orange)
                        .padding(.horizontal,6).padding(.vertical,4).background(Color(hex:0xFFEEE3),in:RoundedRectangle(cornerRadius:7))
                }
                Spacer(minLength:0)
                Text(d.cash(e.pay.gross)).font(.system(size:16,weight:.bold)).foregroundColor(green)
            }.font(.system(size:25,weight:.bold)).fit()
            TimelineBar(d:d,e:e)
            Divider().padding(.vertical,2)
            legend
        }.padding(16).panel()
    }
    var legend:some View {
        let vals = [e.pay.regular,e.pay.overtime,e.pay.night,Double(e.shift.pause)/60]
        return HStack(alignment:.top,spacing:7) {
            ForEach(0..<4) { i in
                HStack(alignment:.top,spacing:5) {
                    Canvas { g,size in
                        let rect = CGRect(origin:.zero,size:size)
                        if i == 3 { hatch(&g,rect) }
                        else { g.fill(Path(roundedRect:rect,cornerRadius:2),with:.color([blue,orange,teal][i])) }
                    }.frame(width:9,height:9).padding(.top,2)
                    VStack(alignment:.leading,spacing:3) {
                        Text(d.t(["regular","ot","night","breaktime"][i])).font(.system(size:11,weight:.medium)).foregroundColor(muted).fit()
                        Text(d.duration(vals[i],true)).font(.system(size:13,weight:.bold)).fit()
                    }
                }.frame(maxWidth:.infinity,alignment:.leading)
            }
        }
    }
}
struct Recent:View {
    let d:Display,e:Entry
    var body:some View {
        let a = e.shift.start.date, b = e.shift.end.date
        HStack(spacing:10) {
            VStack(spacing:1) {
                Text(d.date(a,"EEE").uppercased(with:d.locale)).font(.system(size:10,weight:.bold)).foregroundColor(muted).fit()
                Text(d.date(a,"dd")).font(.system(size:17,weight:.bold))
            }.frame(width:43,height:43).background(Color(hex:0xF0F4FC),in:RoundedRectangle(cornerRadius:11))
            VStack(alignment:.leading,spacing:4) {
                Text(e.job.name).font(.system(size:15,weight:.bold)).fit()
                HStack(spacing:4) {
                    Text(d.date(a,"HH:mm")+" – "+d.date(b,"HH:mm")).foregroundColor(muted)
                    if !d.book.cal.isDate(a,inSameDayAs:b) { Text(d.t("nextday")).foregroundColor(orange) }
                    if e.shift.planned { Text(d.t("planned")).foregroundColor(blue) }
                }.fit()
            }
            Spacer(minLength:0)
            VStack(alignment:.trailing,spacing:4) {
                Text(d.cash(e.pay.gross)).font(.system(size:15,weight:.bold)).fit()
                Text(d.duration(e.pay.hours)).foregroundColor(muted)
            }
            Image(systemName:"chevron.right").foregroundColor(muted.opacity(0.6))
        }.font(.system(size:12,weight:.medium)).padding(.horizontal,14).padding(.vertical,11)
    }
}
