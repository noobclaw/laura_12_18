import Foundation

let kinds = ["gable","hip","valley","shed","dormer"]
let widths = [12,16,18,20,24]
let spacings = [12,18,24]
let gauges = ["steel24","steel26","aluminum"]
let trims = ["ridge","drip","rake","flashing","closure"]
let linear = gauges + trims + ["starter"]
let bySquare = ["shingles","labor","tear"]
let catalog = gauges + ["shingles","underlay","shield","starter"] + trims + ["clips","screws","nails","labor","tear"]
let defaultPrices: [String:Double] = Dictionary(uniqueKeysWithValues: zip(catalog,
    [4.5,3.75,5.5,120.0,85,95,1.2,3,1.5,2.5,4,2,0.45,0.08,0.02,150,35]))

struct Pitch {
    let rise: Double
    init(_ input: Double) { rise = input.isFinite ? min(24,max(1,input)) : 6 }
    var ratio: Double { rise/12 }
    var angle: Double { atan(ratio)*180 / .pi }
    var slope: Double { sqrt(1+ratio*ratio) }
    var hip: Double { sqrt(2+ratio*ratio) }
    var hipAngle: Double { atan(ratio/sqrt(2))*180 / .pi }
    static func sensor(_ z: Double) -> Double {
        Pitch(tan(acos(min(1,abs(z))))*12).rise
    }
}

struct Cut {
    let number: Int
    let left, right, start, end, length: Double
    let tapered: Bool
}

// One roof face. Dimensions in inches. Center the layout by ripping both margins equally.
struct Plane: Codable {
    var kind = "hip"
    var building = 1
    var rise = 6.0
    var width = 192.0
    var run = 80 / Pitch(6).slope
    var coverage = 16
    var spacing = 18
    var gauge = "steel24"
    var hem = true
    var inset: Double? // nil uses the Set B developed angle, zero follows the horizontal run.
    var pitch: Pitch { Pitch(rise) }
    var height: Double { run*pitch.slope }
    var span: Double {
        if kind == "valley" { return width/2 }
        let offset = inset == 0 ? run : (inset ?? height)
        return min(offset,width/2)
    }
    var count: Int { Int(ceil(width/Double(coverage)-1e-10)) }
    var shaped: Bool { kind == "hip" || kind == "valley" }
    var valid: Bool {
        kinds.contains(kind) && (1...24).contains(rise) && (1...6000).contains(width)
        && (0.1...6000).contains(run) && widths.contains(coverage) && spacings.contains(spacing)
        && gauges.contains(gauge) && building > 0 && (0...6000).contains(inset ?? 0)
    }
    // Evaluate the developed edge, including the peak or valley within an odd center panel.
    func profile(_ x: Double) -> Double {
        let fraction = max(0,min(1,min(x,width-x)/span))
        if kind == "hip" { return height*fraction }
        if kind == "valley" { return height*(1-fraction) }
        return height
    }
    func boundary(_ n: Int) -> Double {
        min(width,max(0,width/2 + (Double(n)-Double(count)/2)*Double(coverage)))
    }
    func cut(_ i: Int) -> Cut {
        let a = boundary(i), b = boundary(i+1)
        let l = profile(a), r = profile(b)
        let middle = profile(min(b,max(a,width/2)))
        let high = max(l,r,middle)
        return Cut(number:i+1,left:a,right:b,start:l,end:r,length:high+(hem ? 2 : 0),
                   tapered:high-min(l,r,middle)>1e-8)
    }
    var cuts: [Cut] { (0..<count).map(cut) }
    var coil: Double { cuts.reduce(0) { $0+$1.length }/12 }
    // Fasten each interior seam at both ends and at no more than the selected OC.
    var clips: Int {
        (1..<count).reduce(0) { total, n in
            let length = profile(boundary(n))
            return total + (length > 1e-8 ? Int(ceil(length/Double(spacing)-1e-10))+1 : 0)
        }
    }
    var area: Double {
        let effective = kind == "hip" ? width-span : kind == "valley" ? span : width
        return effective*height/144
    }
    var trim: [String:Double] {
        let diagonal = 2*hypot(span,height)
        let cap = kind == "hip" ? width-2*span+diagonal : kind == "valley" || kind == "shed" ? 0 : width
        return ["ridge":cap/12, "drip":(kind == "valley" ? 2*span : width)/12,
                "rake":(kind == "hip" ? 0 : 2*height)/12,
                "flashing":(kind == "valley" ? diagonal : 0)/12, "closure":cap/12]
    }
}

struct Revision: Codable {
    let number: Int
    let name: String
    let metal: Bool
    let waste: Double
    let quantities, rates: [String:Double]
    var keys: [String] { (["area","panels","bundles"]+catalog).filter { quantities[$0,default:0] > 0 } }
    var squares: Double { quantities["area",default:0]/100 }
    func cents(_ key: String) -> Int {
        Int((quantities[key,default:0]*rates[key,default:0]*100).rounded())
    }
    var total: Int { catalog.reduce(0) { $0+cents($1) } }
    func delta(_ old: Revision, _ key: String) -> Double {
        quantities[key,default:0]-old.quantities[key,default:0]
    }
}

struct Job: Codable {
    var name = "RoofSeam 01"
    var planes = [Plane()]
    var selected = 0
    var metal = true
    var customWaste: Double?
    var rates = defaultPrices
    var revisions: [Revision] = []
    var plane: Plane {
        get { planes[selected] }
        set { planes[selected] = newValue }
    }
    var waste: Double { customWaste ?? (planes.contains { $0.shaped } ? 15 : 10) }
    func validated() throws -> Job {
        guard planes.indices.contains(selected), planes.allSatisfy({ $0.valid }), (0...100).contains(waste),
              catalog.allSatisfy({ (0...100000).contains(rates[$0] ?? -1) })
        else { throw CocoaError(.fileReadCorruptFile) }
        return self
    }
    func quote() -> Revision {
        var q: [String:Double] = [:]
        let factor = 1+waste/100
        let area = planes.reduce(0) { $0+$1.area }
        let sq = area*factor/100
        q["area"] = area
        q["labor"] = area/100
        q["tear"] = area/100
        q["underlay"] = ceil(sq/10-1e-10)
        q["shield"] = ceil(sq/2-1e-10)
        for p in planes {
            for (key,value) in p.trim where metal || key != "closure" {
                q[key,default:0] += value*factor
            }
            if metal {
                q["panels",default:0] += Double(p.count)
                q[p.gauge,default:0] += p.coil*factor
                q["clips",default:0] += Double(p.clips)
                q["screws",default:0] += Double(2*p.clips)
            }
        }
        if !metal {
            let bundles = ceil(sq*3-1e-10)
            q["bundles"] = bundles
            q["shingles"] = bundles/3
            q["starter"] = q["drip",default:0]+q["rake",default:0]
            q["nails"] = ceil(sq*320-1e-10)
        }
        return Revision(number:revisions.count+1,name:name,metal:metal,waste:waste,quantities:q,rates:rates)
    }
}
