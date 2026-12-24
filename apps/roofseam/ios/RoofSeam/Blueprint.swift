import SwiftUI

struct Blueprint: View {
    let p: Plane
    let metric: Bool
    var pitch: Pitch? = nil
    var body: some View {
        GeometryReader { frame in
            ScrollView(.horizontal,showsIndicators:false) {
                Canvas { ctx, size in
                    let w = Double(size.width), h = Double(size.height)
                    func line(_ x:Double,_ y:Double,_ u:Double,_ v:Double,_ color:Color = steel,_ weight:Double = 1) {
                        var path = Path()
                        path.move(to:CGPoint(x:x,y:y))
                        path.addLine(to:CGPoint(x:u,y:v))
                        ctx.stroke(path,with:.color(color),lineWidth:weight)
                    }
                    func note(_ str:String,_ x:Double,_ y:Double,_ small:Bool = false) {
                        let t = Text(str).font(.system(size:small ? 10 : 12,weight:.bold,design:.monospaced)).foregroundColor(steel)
                        ctx.draw(t,at:CGPoint(x:x,y:y))
                    }
                    for x in stride(from:0.0,to:w,by:16) { line(x,0,x,h,steel.opacity(0.07)) }
                    for y in stride(from:0.0,to:h,by:16) { line(0,y,w,y,steel.opacity(0.07)) }
                    let base = h-48
                    if let q = pitch {
                        let run = min(w-108,(base-20)/q.ratio)
                        let x = (w-run)/2, end = x+run, top = base-run*q.ratio
                        var face = Path()
                        face.move(to:CGPoint(x:x,y:base))
                        face.addLine(to:CGPoint(x:end,y:top))
                        face.addLine(to:CGPoint(x:end,y:base))
                        face.closeSubpath()
                        ctx.fill(face,with:.color(oxide.opacity(0.12)))
                        line(x,base,end,base); line(end,base,end,top)
                        line(x-13,base+13*q.ratio,end,top,oxide,4)
                        line(end,top,end+22,top,oxide,4)
                        line(x,base,end,base-run*q.ratio/sqrt(2),steel,1.6)
                        line(end-10,base,end-10,base-10); line(end-10,base-10,end,base-10)
                        note("12",w/2,base+14)
                        note(num(q.rise),end+26,(base+top)/2)
                        note("↗ "+num(q.hipAngle)+"°",w/2,base+36)
                        note(num(q.angle)+"°",42,22)
                    } else {
                        let scale = min((w-34)/p.width,(base-38)/p.height)
                        let left = (w-scale*p.width)/2
                        func x(_ a:Double) -> Double { left+a*scale }
                        func y(_ a:Double) -> Double { base-p.profile(a)*scale }
                        for c in p.cuts {
                            var path = Path()
                            path.move(to:CGPoint(x:x(c.left),y:base))
                            let points = [c.left,p.span,p.width-p.span,c.right].filter { $0>=c.left && $0<=c.right }
                            for a in points { path.addLine(to:CGPoint(x:x(a),y:y(a))) }
                            path.addLine(to:CGPoint(x:x(c.right),y:base))
                            path.closeSubpath()
                            let from = CGPoint(x:x(c.left),y:base), to = CGPoint(x:x(c.right),y:base)
                            ctx.fill(path,with:.linearGradient(Gradient(colors:[Color(rgb:0xad330c),Color(rgb:0xe47843),oxide]),startPoint:from,endPoint:to))
                            ctx.stroke(path,with:.color(Color(rgb:0xffceaa)),lineWidth:1.3)
                            for (a,b) in zip(points,points.dropFirst()) { line(x(a),y(a),x(b),y(b),oxide,2) }
                            note(String(c.number),x((c.left+c.right)/2),base+10,true)
                        }
                        line(left,base,x(p.width),base,oxide,2)
                        line(left,base+22,x(p.width),base+22)
                        for edge in [left,x(p.width)] { line(edge-4,base+26,edge+4,base+18) }
                        note(dim(p.width,metric),w/2,base+36)
                        note("↕ "+dim(p.height,metric),w-72,18)
                        let dx = min(28,18/p.pitch.ratio)
                        line(10,26,10+dx,26); line(10+dx,26,10+dx,26-dx*p.pitch.ratio)
                        line(10,26,10+dx,26-dx*p.pitch.ratio)
                        note(num(p.rise)+":12",72,19)
                    }
                }.frame(width:max(frame.size.width,pitch == nil ? CGFloat(p.count)*20+34 : 0),height:frame.size.height)
            }
        }.frame(height:228).background(Color(rgb:0xfbfcff)).padding(.horizontal,-14)
    }
}
