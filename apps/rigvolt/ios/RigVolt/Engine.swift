import Foundation

struct Load: Codable {
    var name: String
    var watts, hours: Double
    var ac = false
    var custom = false
    var wh: Double { watts * hours / (ac ? 0.88 : 1) }
}
let presets = [
    Load(name: "fridge", watts: 45, hours: 10),
    Load(name: "starlink", watts: 35, hours: 5),
    Load(name: "heater", watts: 25, hours: 5),
    Load(name: "fan", watts: 30, hours: 4),
    Load(name: "laptop", watts: 65, hours: 4),
    Load(name: "cooktop", watts: 1500, hours: 0.35, ac: true),
    Load(name: "cpap", watts: 40, hours: 8, ac: true),
    Load(name: "pump", watts: 70, hours: 0.25)
]
let branches = ["pv_run","controller_run","main_run","inverter_run","block_run","fridge_run","charger_run","custom"]
struct Cable {
    let awg: String
    let area: Double
    let marine, auto: Int
    init(_ awg: String, _ area: Double, _ marine: Int, _ auto: Int) {
        self.awg = awg; self.area = area; self.marine = marine; self.auto = auto
    }
}
let cables = [
    Cable("16", 1.31, 25, 17),
    Cable("14", 2.08, 35, 25),
    Cable("12", 3.31, 45, 30),
    Cable("10", 5.26, 60, 40),
    Cable("8", 8.37, 80, 50),
    Cable("6", 13.3, 120, 80),
    Cable("4", 21.2, 160, 105),
    Cable("2", 33.6, 210, 140),
    Cable("1", 42.4, 245, 165),
    Cable("1/0", 53.5, 285, 195),
    Cable("2/0", 67.4, 330, 225),
    Cable("3/0", 85, 385, 260),
    Cable("4/0", 107, 445, 300)
]
struct Solution {
    let cable: Cable
    let limit, drop, percent, loss: Double
    let fuse: Int
    let type: String
}
struct Run: Codable {
    var name = ""
    var branch = 1
    var voltage = 12.0
    var amps = 50.0
    var feet = 8.0
    var critical = true
    var marine = true
    var bundled = false
    var extra = false
    var factor: Double { bundled ? (marine ? 0.85 : 0.75) * 0.7 : 1 }
    var target: Double { critical ? 3 : 10 }
    var solution: Solution? {
        guard feet > 0, amps > 0, voltage > 0,
              let fuse = [2,3,5,10,15,20,25,30,40,50,60,70,80,90,100,125,150,175,200,225,250,300,350,400].first(where: { Double($0) >= amps * 1.25 }) else { return nil }
        let type = voltage > 24 || branch == 2 || branch == 3 || fuse > 200 ? "Class-T"
            : fuse <= 30 ? "Blade" : fuse <= 125 ? "MRBF" : "ANL"
        var step = extra
        for wire in cables {
            let limit = Double(marine ? wire.marine : wire.auto) * factor
            // Copper at 20°C, corrected to the insulation temperature.
            let rho = 0.017241 * (1 + 0.00393 * (marine ? 85.0 : 55.0))
            let drop = amps * feet * 2 * 0.3048 * rho / wire.area
            let percent = drop * 100 / voltage
            if limit < Double(fuse) || percent > target { continue }
            if step { step = false; continue }
            return Solution(cable: wire, limit: limit, drop: drop, percent: percent,
                            loss: drop * amps, fuse: fuse, type: type)
        }
        return nil
    }
}
struct Rig: Codable {
    var loads = Array(presets.prefix(6))
    var voltage = 12.0
    var days = 2
    var lithium = true
    var temp = -10
    var sun = 4.0
    var charger = 0
    var drive = 1.0
    var draft = Run()
    var lengths = [12.0, 6, 3, 4, 8]
    var schedule: [Run] = []
    var fahrenheit = false

    var wh: Double { loads.reduce(0) { $0 + $1.wh } }
    var ah: Double { wh / voltage }
    var dod: Double { lithium ? 0.85 : 0.5 }
    var capacity: Double {
        let points = lithium ? [0.6,0.8,0.9,1.0] : [0.5,0.65,0.8,1.0]
        let c = Double(min(20,max(-20,temp)))
        let i = c < -10 ? 0 : c < 0 ? 1 : 2
        let low = [-20.0,-10,0][i]
        let fraction = (c - low) / (i == 2 ? 20 : 10)
        return points[i] + fraction * (points[i+1] - points[i])
    }
    var blocked: Bool { lithium && temp < 0 }
    var bank: Double { ceil(ah * Double(days) / (capacity * dod)) }
    var offset: Double { Double(charger) * voltage * drive }
    var solar: Double { ceil(max(0, wh - offset) / (sun * 0.8) / 25) * 25 }
    var mppt: Double { ceil(solar * 1.25 / voltage) }
    var pvMin: Double { solar > 0 ? 3 * voltage : 0 }
    var inverter: Double { ceil(loads.filter(\.ac).reduce(0) { $0 + $1.watts } * 1.25 / 100) * 100 }
    var runs: [Run] {
        let ac = inverter / (voltage * 0.88)
        let dc = loads.filter { !$0.ac }.reduce(0) { $0 + $1.watts } / voltage
        let currents = [solar / (2 * voltage), mppt, max(ac + dc, mppt + Double(charger)), ac, dc]
        return currents.indices.map { i in
            var r = draft
            r.name = ""; r.branch = i; r.voltage = i == 0 ? 2 * voltage : voltage
            r.amps = currents[i]; r.feet = lengths[i]; r.critical = true
            return r
        }
    }
    func canSave(_ pro: Bool) -> Bool { pro || schedule.count < 3 }
}
