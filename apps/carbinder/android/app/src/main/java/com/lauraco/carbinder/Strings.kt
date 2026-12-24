package com.lauraco.carbinder

import android.content.Context
import android.content.res.Configuration
import java.util.Locale

class Strings(context: Context, lang: Int) {
    private val local = context.createConfigurationContext(Configuration(context.resources.configuration).apply {
        setLocale(Locale.forLanguageTag(com.lauraco.carbinder.locales[lang]))
    })
    operator fun invoke(key: String): String = local.getString(when(key) {
        "garage" -> R.string.garage
        "ledger" -> R.string.ledger
        "pdf" -> R.string.pdf
        "settings" -> R.string.settings
        "language" -> R.string.language
        "privacy" -> R.string.privacy
        "rate" -> R.string.rate
        "review" -> R.string.review
        "later" -> R.string.later
        "share" -> R.string.share
        "hide" -> R.string.hide
        "add" -> R.string.add
        "demo" -> R.string.demo
        "reset" -> R.string.reset
        "clear" -> R.string.clear
        "total" -> R.string.total
        "cost" -> R.string.cost
        "economy" -> R.string.economy
        "health" -> R.string.health
        "left" -> R.string.left
        "days" -> R.string.days
        "s0" -> R.string.s0
        "s1" -> R.string.s1
        "s2" -> R.string.s2
        "s3" -> R.string.s3
        "s4" -> R.string.s4
        "s5" -> R.string.s5
        "st0" -> R.string.st0
        "st1" -> R.string.st1
        "st2" -> R.string.st2
        "complete" -> R.string.complete
        "recent" -> R.string.recent
        "guard_iso" -> R.string.guard_iso
        "receipt" -> R.string.receipt
        "log_entry" -> R.string.log_entry
        "all_entries" -> R.string.all_entries
        "service" -> R.string.service
        "fuel" -> R.string.fuel
        "receipts" -> R.string.receipts
        "fill" -> R.string.fill
        "search" -> R.string.search
        "save" -> R.string.save
        "cancel" -> R.string.cancel
        "name" -> R.string.name
        "vehicle" -> R.string.vehicle
        "v0" -> R.string.v0
        "v1" -> R.string.v1
        "v2" -> R.string.v2
        "v3" -> R.string.v3
        "v4" -> R.string.v4
        "v5" -> R.string.v5
        "distance" -> R.string.distance
        "hours" -> R.string.hours
        "volume" -> R.string.volume
        "currency" -> R.string.currency
        "meter" -> R.string.meter
        "date" -> R.string.date
        "shop" -> R.string.shop
        "sample" -> R.string.sample
        "scan" -> R.string.scan
        "repair" -> R.string.repair
        "backup" -> R.string.backup
        "restore" -> R.string.restore
        "rollback" -> R.string.rollback
        "import_csv" -> R.string.import_csv
        "export_csv" -> R.string.export_csv
        "binder" -> R.string.binder
        "index_receipts" -> R.string.index_receipts
        "export_pdf" -> R.string.export_pdf
        "pro" -> R.string.pro
        "unlock" -> R.string.unlock
        "restore_pro" -> R.string.restore_pro
        "error_data" -> R.string.error_data
        "interval" -> R.string.interval
        "months" -> R.string.months
        "next_due" -> R.string.next_due
        "replace_book" -> R.string.replace_book
        "unavailable" -> R.string.unavailable
        "text_receipt" -> R.string.text_receipt
        "parse_receipt" -> R.string.parse_receipt
        else -> error(key)
    })
}
