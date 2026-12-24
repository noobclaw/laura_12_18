import Foundation

let fluids = ["R-454B","R-32","R-410A","R-22","R-134a","R-404A","R-407C"]

struct Saturation {
    let bubble, dew: Double
    var glide: Double { dew - bubble }
}

struct PT {
    // Columns: °F, liquid PSIG, vapor PSIG at standard atmospheric pressure.
    private var rows = [String:[[Double]]]()
    init(csv: String) {
        for line in csv.split(whereSeparator: { $0.isNewline }).dropFirst() {
            let parts = line.split(separator:",")
            let nums = parts.dropFirst().compactMap { Double($0) }
            if let name = parts.first, nums.count == 3 {
                rows[String(name), default: []].append(nums)
            }
        }
    }
    static let shared = PT(csv: Bundle.main.url(forResource:"pt",withExtension:"csv")
        .flatMap { try? String(contentsOf:$0, encoding:.utf8) } ?? "")

    private func interpolate(_ fluid:String, _ x:Double, _ input:Int, _ output:Int) -> Double? {
        guard let table = rows[fluid], let first = table.first, let last = table.last,
              x >= first[input], x <= last[input], table.count >= 2 else { return nil }
        var low = 0, high = table.count-1
        while high-low > 1 {
            let mid = (low+high)/2
            if table[mid][input] < x { low = mid } else { high = mid }
        }
        let a = table[low], b = table[high]
        return a[output] + (b[output]-a[output]) * (x-a[input]) / (b[input]-a[input])
    }
    private func correction(_ ft:Double) -> Double {
        14.695949 * (1 - pow(1 - 6.87535e-6 * ft, 5.25588))
    }
    func pressure(_ fluid:String, _ f:Double, dew:Bool, ft:Double = 0) -> Double? {
        interpolate(fluid,f,0,dew ? 2 : 1).map { $0 + correction(ft) }
    }
    func at(_ fluid:String, _ psi:Double, ft:Double = 0) -> Saturation? {
        let p = psi - correction(ft)
        guard let b = interpolate(fluid,p,1,0), let d = interpolate(fluid,p,2,0) else { return nil }
        return Saturation(bubble:b,dew:d)
    }
}

struct Charge {
    let sh, sc, shTarget, scTarget:Double
    let fixed:Bool
    var deviation:Double { fixed ? shTarget - sh : sc - scTarget }
    var zone:String { abs(deviation) <= 3 ? "optimal" : deviation < 0 ? "under" : "over" }
    static func solve(_ pt:PT, _ fluid:String, _ v:[String:Double], _ fixed:Bool, _ ft:Double) -> Charge? {
        func n(_ key:String) -> Double { v[key] ?? .nan }
        guard let low = pt.at(fluid,n("pressure"),ft:ft), let high = pt.at(fluid,n("liquidp"),ft:ft),
              n("liquidp") > n("pressure") else { return nil }
        let target = fixed ? (3*n("wet") - 80 - n("outdoor"))/2 : n("sht")
        let sh = n("suction") - low.dew, sc = high.bubble - n("liquid")
        guard sh.isFinite, sc.isFinite, (0...80).contains(target), (0...80).contains(n("sct")) else { return nil }
        return Charge(sh:sh,sc:sc,shTarget:target,scTarget:n("sct"),fixed:fixed)
    }
}

struct Air {
    let delta, expected, measured:Double
    init?(_ v:[String:Double]) {
        delta = (v["returnair"] ?? .nan) - (v["supply"] ?? .nan)
        expected = (v["tons"] ?? .nan) * 400
        measured = v["flow"] ?? .nan
        guard delta.isFinite, expected > 0, measured > 0 else { return nil }
    }
    var passes:Bool { (16...22).contains(delta) && abs(measured/expected - 1) <= 0.100001 }
}

struct Duct {
    let diameter,width,height,friction,speed,vp:Double
    let noisy:Bool
    static func equivalent(_ a:Double, _ b:Double) -> Double {
        1.30 * pow(a*b,0.625) / pow(a+b,0.25)
    }
    // Standard air at 70°F. Darcy loss in inches water per 100 ft.
    static func loss(_ cfm:Double, _ inches:Double, _ flex:Bool) -> Double {
        let d = inches/12, fpm = 4*cfm/(Double.pi*d*d)
        let re = fpm/60*d/0.000162
        let raw = 0.11 * pow((flex ? 0.01 : 0.0005)/d + 68/re,0.25)
        let factor = re < 2300 ? 64/re : raw >= 0.018 ? raw : 0.85*raw + 0.0028
        return factor * 100/d * pow(fpm/4005,2)
    }
    static func solve(_ v:[String:Double], _ mode:String, _ flex:Bool, _ branch:Bool) -> Duct? {
        func n(_ key:String) -> Double { v[key] ?? .nan }
        let flow = n("flow"), rate = n("friction"), ratio = n("ratio")
        guard (1...1_000_000).contains(flow) else { return nil }
        let d,w,h:Double
        if mode == "rect" {
            w = n("width"); h = n("height")
            guard (0.5...600).contains(w), (0.5...600).contains(h) else { return nil }
            d = equivalent(w,h)
        } else {
            guard (1...20).contains(ratio) else { return nil }
            if mode == "round" {
                d = n("diameter")
                guard (0.5...600).contains(d) else { return nil }
            } else {
                var lo = 0.5, hi = 600.0
                guard rate >= loss(flow,hi,flex), rate <= loss(flow,lo,flex) else { return nil }
                for _ in 0..<56 {
                    let mid = (lo+hi)/2
                    if loss(flow,mid,flex) > rate { lo = mid } else { hi = mid }
                }
                d = (lo+hi)/2
            }
            h = d/equivalent(ratio,1); w = h*ratio
        }
        let speed = 144*flow/(mode == "rect" ? w*h : Double.pi*d*d/4)
        return Duct(diameter:d,width:w,height:h,friction:loss(flow,d,flex),speed:speed,
                    vp:pow(speed/4005,2),noisy:speed > (branch ? 600 : 900))
    }
}
