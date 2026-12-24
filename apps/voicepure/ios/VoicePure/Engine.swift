import Foundation

struct Mix: Equatable {
    var strength: Double
    var natural: Double
    var wind: Double
    var presence: Double
    var hum = 60
}
let presets = [
    Mix(strength:65,natural:80,wind:80,presence:3),
    Mix(strength:82,natural:68,wind:130,presence:2.4),
    Mix(strength:70,natural:60,wind:65,presence:2),
    Mix(strength:55,natural:75,wind:95,presence:4)
]

private final class Biquad {
    private let b: [Double]
    private var z1 = 0.0, z2 = 0.0
    init(_ rate: Double, _ hz: Double, _ q: Double, _ kind: String, _ db: Double = 0) {
        let w = 2 * Double.pi * hz / rate
        let c = cos(w), a = sin(w)/(2*q), g = pow(10,db/40)
        let raw: [Double]
        switch kind {
        case "peak": raw = [1+a*g,-2*c,1-a*g,1+a/g,-2*c,1-a/g]
        case "notch": raw = [1,-2*c,1,1+a,-2*c,1-a]
        default: raw = [(1+c)/2,-1-c,(1+c)/2,1+a,-2*c,1-a]
        }
        b = raw.map { $0/raw[3] }
    }
    func step(_ x: Double) -> Double {
        let y = x*b[0]+z1
        z1 = x*b[1]-y*b[4]+z2
        z2 = x*b[2]-y*b[5]
        return y
    }
}

final class Engine {
    static let hop = 256
    private static let n = 1024
    private let hp, notch, eq: Biquad
    private let dry, amount: Double
    private let window, cosine, sine: [Double]
    private var history = [Double](repeating:0,count:Engine.n)
    private var sum = [Double](repeating:0,count:Engine.n)
    private var re = [Double](repeating:0,count:Engine.n)
    private var im = [Double](repeating:0,count:Engine.n)
    private var power = [Double](repeating:0,count:Engine.n/2+1)
    private var floor = [Double](repeating:0,count:Engine.n/2+1)
    private var gain = [Double](repeating:0,count:Engine.n/2+1)
    private var frame = 0

    init(rate: Double, mix: Mix) {
        hp = Biquad(rate,mix.wind,sqrt(0.5),"high")
        notch = Biquad(rate,Double(mix.hum),7,"notch")
        eq = Biquad(rate,min(3200,rate*0.4),0.9,"peak",mix.presence)
        dry = mix.natural/100
        amount = mix.strength/100
        let w = 2 * Double.pi / Double(Self.n)
        window = (0..<Self.n).map { 0.5 - 0.5*cos(w*Double($0)) }
        cosine = (0..<Self.n/2).map { cos(w*Double($0)) }
        sine = (0..<Self.n/2).map { sin(w*Double($0)) }
    }

    private func fft(_ inverse: Bool) {
        let n = Self.n
        var j = 0
        for i in 1..<n {
            var bit = n/2
            while j & bit != 0 { j ^= bit; bit >>= 1 }
            j ^= bit
            if i < j { re.swapAt(i,j); im.swapAt(i,j) }
        }
        var width = 2
        while width <= n {
            let half = width/2
            for base in stride(from:0,to:n,by:width) {
                for k in 0..<half {
                    let a = base+k, b = a+half, p = k*n/width
                    let c = cosine[p], s = inverse ? sine[p] : -sine[p]
                    let x = re[b]*c-im[b]*s, y = re[b]*s+im[b]*c
                    re[b] = re[a]-x; im[b] = im[a]-y
                    re[a] += x; im[a] += y
                }
            }
            width *= 2
        }
    }

    // Feed three extra silent hops to flush the overlap at end of stream.
    func process(_ input: [Double], _ output: inout [Double]) -> Bool {
        let n = Self.n, hop = Self.hop
        for i in 0..<n-hop { history[i] = history[i+hop] }
        for i in 0..<hop { history[n-hop+i] = notch.step(hp.step(input[i])) }
        for i in 0..<n { re[i] = history[i]*window[i]; im[i] = 0 }
        fft(false)
        for k in power.indices { power[k] = re[k]*re[k]+im[k]*im[k] }
        for k in power.indices {
            // Estimate broadband power without letting isolated harmonics raise the floor.
            var estimate = 0.0
            for d in 2...9 { estimate += min(power[abs(k-d)],power[n/2-abs(n/2-k-d)]) }
            estimate *= 0.25
            floor[k] = frame < 5 ? estimate : 0.92*floor[k]+0.08*estimate
            let target = max(0.045,1-amount*3.8*floor[k]/(power[k]+1e-12))
            gain[k] = frame < 4 ? target : gain[k]*0.42+target*0.58
            re[k] *= gain[k]; im[k] *= gain[k]
            if k > 0 && k < n/2 { re[n-k] = re[k]; im[n-k] = -im[k] }
        }
        fft(true)
        // The sum of four shifted Hann squares is 1.5.
        for i in 0..<n { sum[i] += re[i]*window[i]/(Double(n)*1.5) }
        let ready = frame >= 3
        frame += 1
        if ready {
            for i in 0..<hop {
                let x = eq.step(sum[i]*(1-dry)+history[i]*dry)
                let limited = 0.86+0.14*tanh((abs(x)-0.86)/0.14)
                output[i] = abs(x) <= 0.86 ? x : (x < 0 ? -limited : limited)
            }
        }
        for i in 0..<n-hop { sum[i] = sum[i+hop] }
        for i in n-hop..<n { sum[i] = 0 }
        return ready
    }
}

struct Demo {
    let kind: Int
    private var seed: Int64 = 43
    private var low = 0.0, phase = 0.0
    init(kind: Int) { self.kind = kind }
    private mutating func random() -> Double {
        seed = seed*16807%2147483647
        return Double(seed)/1073741823.5-1
    }
    mutating func sample(_ i: Int) -> Double {
        let t = Double(i)/44100, w = 2*Double.pi*t
        let pitch = 148+24*sin(0.6*w)+10*sin(2.1*w)
        phase += 2*Double.pi*pitch/44100
        let env = max(0,sin(1.73*w+0.9*sin(0.8*w)))*min(1,t*3)
        var voice = 0.0
        for h in 1...18 {
            let f = (Double(h)-4-1.7*sin(w*0.7))/1.6
            let g = (Double(h)-11-2*cos(0.4*w))/2.1
            let harmonic = 0.12/Double(h)+0.072*exp(-f*f)+0.035*exp(-g*g)
            voice += sin(Double(h)*phase)*harmonic
        }
        let r = random()
        low = 0.987*low+0.013*r
        let noise: Double
        switch kind {
        case 0: noise = low*(1.5+sin(w*0.38))+0.045*random()
        case 1: noise = 0.18*sin(60*w)+0.052*sin(120*w)+0.033*random()
        default:
            let crowd = 0.045*sin(214*w+8*sin(4*w))*sin(3*w)
            noise = low*1.3+0.085*random()+crowd
        }
        return (voice*env+noise)*min(1,(12-t)*20)
    }
}
