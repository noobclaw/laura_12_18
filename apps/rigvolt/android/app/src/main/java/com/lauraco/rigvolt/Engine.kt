package com.lauraco.rigvolt

import kotlinx.serialization.Serializable
import kotlin.math.*

@Serializable
data class Load(val name: String, val watts: Double, val hours: Double,
                val ac: Boolean = false, val custom: Boolean = false) {
    val wh get() = watts * hours / (if (ac) 0.88 else 1.0)
}
val presets = listOf(
    Load("fridge", 45.0, 10.0),
    Load("starlink", 35.0, 5.0),
    Load("heater", 25.0, 5.0),
    Load("fan", 30.0, 4.0),
    Load("laptop", 65.0, 4.0),
    Load("cooktop", 1500.0, 0.35, true),
    Load("cpap", 40.0, 8.0, true),
    Load("pump", 70.0, 0.25)
)
val branches = listOf("pv_run","controller_run","main_run","inverter_run","block_run","fridge_run","charger_run","custom")
data class Cable(val awg: String, val area: Double, val marine: Int, val auto: Int)
val cables = listOf(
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
    Cable("3/0", 85.0, 385, 260),
    Cable("4/0", 107.0, 445, 300)
)
data class Solution(val cable: Cable, val limit: Double, val drop: Double,
                    val percent: Double, val loss: Double, val fuse: Int, val type: String)
@Serializable
data class Run(
    val name: String = "", val branch: Int = 1, val voltage: Double = 12.0,
    val amps: Double = 50.0, val feet: Double = 8.0, val critical: Boolean = true,
    val marine: Boolean = true, val bundled: Boolean = false, val extra: Boolean = false
) {
    val factor get() = if (bundled) (if (marine) 0.85 else 0.75) * 0.7 else 1.0
    val target get() = if (critical) 3 else 10
    val solution: Solution? get() {
        if (feet <= 0 || amps <= 0 || voltage <= 0) return null
        val fuse = listOf(2,3,5,10,15,20,25,30,40,50,60,70,80,90,100,125,150,175,200,225,250,300,350,400).firstOrNull { it >= amps * 1.25 } ?: return null
        val type = when {
            voltage > 24 || branch == 2 || branch == 3 || fuse > 200 -> "Class-T"
            fuse <= 30 -> "Blade"
            fuse <= 125 -> "MRBF"
            else -> "ANL"
        }
        var step = extra
        for (wire in cables) {
            val limit = (if (marine) wire.marine else wire.auto) * factor
            // Copper at 20°C, corrected to the insulation temperature.
            val rho = 0.017241 * (1 + 0.00393 * (if (marine) 85.0 else 55.0))
            val drop = amps * feet * 2 * 0.3048 * rho / wire.area
            val percent = drop * 100 / voltage
            if (limit < fuse || percent > target) continue
            if (step) { step = false; continue }
            return Solution(wire, limit, drop, percent, drop * amps, fuse, type)
        }
        return null
    }
}
@Serializable
data class Rig(
    val loads: List<Load> = presets.take(6), val voltage: Double = 12.0,
    val days: Int = 2, val lithium: Boolean = true, val temp: Int = -10,
    val sun: Double = 4.0, val charger: Int = 0, val drive: Double = 1.0,
    val draft: Run = Run(), val lengths: List<Double> = listOf(12.0,6.0,3.0,4.0,8.0),
    val schedule: List<Run> = emptyList(), val fahrenheit: Boolean = false
) {
    val wh get() = loads.sumOf { it.wh }
    val ah get() = wh / voltage
    val dod get() = if (lithium) 0.85 else 0.5
    val capacity: Double get() {
        val points = if (lithium) listOf(0.6,0.8,0.9,1.0) else listOf(0.5,0.65,0.8,1.0)
        val c = temp.coerceIn(-20,20)
        val i = if (c < -10) 0 else if (c < 0) 1 else 2
        val low = listOf(-20,-10,0)[i]
        val fraction = (c - low) / (if (i == 2) 20.0 else 10.0)
        return points[i] + fraction * (points[i+1] - points[i])
    }
    val blocked get() = lithium && temp < 0
    val bank get() = ceil(ah * days / (capacity * dod))
    val offset get() = charger * voltage * drive
    val solar get() = ceil(max(0.0, wh - offset) / (sun * 0.8) / 25) * 25
    val mppt get() = ceil(solar * 1.25 / voltage)
    val pvMin get() = if (solar > 0) 3 * voltage else 0.0
    val inverter get() = ceil(loads.filter { it.ac }.sumOf { it.watts } * 1.25 / 100) * 100
    val runs: List<Run> get() {
        val ac = inverter / (voltage * 0.88)
        val dc = loads.filterNot { it.ac }.sumOf { it.watts } / voltage
        val currents = listOf(solar / (2 * voltage), mppt, max(ac + dc, mppt + charger), ac, dc)
        return currents.mapIndexed { i, amps ->
            draft.copy(name="", branch=i, voltage=if (i==0) 2*voltage else voltage,
                       amps=amps, feet=lengths[i], critical=true)
        }
    }
    fun canSave(pro: Boolean) = pro || schedule.size < 3
}
