$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$base = $PSScriptRoot
$root = [IO.Path]::GetFullPath((Join-Path $base '../..'))
$ios = "$base/ios/RentLedger"
$android = "$base/android"
$src = "$android/app/src/main"
$java = "$src/java/com/lauraco/rentledger"
$tests = "$android/app/src/test/java/com/lauraco/rentledger"
$assets = "$ios/Assets.xcassets"
$flows = "$root/.github/workflows"
function Assert-Ledger([bool] $ok,[string] $message) {
    if (!$ok) {throw "RentLedger check failed - $message"}
}
function Read-LedgerText([string] $path) {
    return [IO.File]::ReadAllText($path,[Text.Encoding]::UTF8)
}
function Confirm-LedgerFile([string] $path) {
    Assert-Ledger ((Test-Path -LiteralPath $path -PathType Leaf) -and (Get-Item -LiteralPath $path).Length -gt 0) $path
}
Assert-Ledger (!(Test-Path -LiteralPath "$root/brand_icon_1024.png")) 'staged icon still present'
foreach ($path in @(
    "$base/Inter-LICENSE.txt","$base/example.rlbackup","$base/ios/project.yml","$ios/Info.plist","$ios/PrivacyInfo.xcprivacy",
    "$base/ios/RentLedgerTests/RentLedgerTests.swift","$tests/LedgerTest.kt","$tests/PdfTest.kt","$tests/JvmPdf.kt",
    "$android/gradlew","$android/gradlew.bat","$android/gradle.properties","$android/settings.gradle.kts",
    "$android/gradle/wrapper/gradle-wrapper.properties","$android/gradle/wrapper/gradle-wrapper.jar",
    "$android/app/build.gradle.kts","$android/app/src/permissions.xml","$src/AndroidManifest.xml",
    "$src/res/xml/extraction.xml","$src/res/xml/sheets.xml","$java/Strings.kt","$java/MainActivity.kt",
    "$ios/RentLedgerApp.swift","$flows/rentledger-ci.yml","$flows/rentledger-testflight.yml"
)) {Confirm-LedgerFile $path}
foreach ($name in @('Ledger','Store','Reports','Editor','Pages')) {
    Confirm-LedgerFile "$ios/$name.swift"
    Confirm-LedgerFile "$java/$name.kt"
}
foreach ($font in @('inter500.ttf','inter700.ttf')) {
    Confirm-LedgerFile "$ios/$font"
    Assert-Ledger ((Get-FileHash -LiteralPath "$ios/$font").Hash -eq (Get-FileHash -LiteralPath "$src/res/font/$font").Hash) $font
}
foreach ($dir in @($assets,"$assets/AppIcon.appiconset","$assets/rentledger_brand.imageset")) {
    $null = (Read-LedgerText "$dir/Contents.json" | ConvertFrom-Json).info.version
}
$icon = "$assets/AppIcon.appiconset/icon_1024.png"
$hash = (Get-FileHash -LiteralPath $icon).Hash
foreach ($brand in @("$assets/rentledger_brand.imageset/brand.png","$src/res/drawable/ic_brand.png")) {
    Assert-Ledger ((Get-FileHash -LiteralPath $brand).Hash -eq $hash) $brand
}
function Confirm-LedgerPng([string] $file,[int] $size) {
    $bytes = [IO.File]::ReadAllBytes($file)
    Assert-Ledger ($bytes[0] -eq 137 -and (256*$bytes[18]+$bytes[19]) -eq $size -and (256*$bytes[22]+$bytes[23]) -eq $size) $file
    if($size -eq 1024){Assert-Ledger ($bytes[24] -eq 8 -and $bytes[25] -eq 2) 'iOS icon must be opaque RGB'}
}
Confirm-LedgerPng $icon 1024
foreach ($density in @{mdpi=48;hdpi=72;xhdpi=96;xxhdpi=144;xxxhdpi=192}.GetEnumerator()) {
    foreach ($stem in @('ic_launcher','ic_launcher_round')) {
        Confirm-LedgerPng "$src/res/mipmap-$($density.Key)/$stem.png" $density.Value
    }
}
Write-Output "PASS  Source files, fonts, RGB icon, brand copies, launcher sizes and root cleanup"
$languages = [ordered]@{ en=''; 'zh-Hans'='-b+zh+Hans'; 'zh-Hant'='-b+zh+Hant'; ja='-ja'; ko='-ko'; de='-de'; fr='-fr'; es='-es'; 'pt-BR'='-pt-rBR'; it='-it' }
$keys = @()
$map = Read-LedgerText "$java/Strings.kt"
$price = '(?:[$\u00a3\u20ac\u00a5]|USD|CAD|EUR|GBP|AUD)\s*\d+[.,]\d{2}|\d+[.,]\d{2}\s*(?:USD|CAD|EUR|GBP|AUD|[$\u00a3\u20ac\u00a5])'
foreach ($pair in $languages.GetEnumerator()) {
    $lang = $pair.Key
    $swiftStrings = Read-LedgerText "$ios/$lang.lproj/Localizable.strings"
    $info = Read-LedgerText "$ios/$lang.lproj/InfoPlist.strings"
    $xmlText = Read-LedgerText "$src/res/values$($pair.Value)/strings.xml"
    $doc = [xml]$xmlText
    $values = @{}
    foreach($node in $doc.resources.string){$values.Add($node.GetAttribute('name'),$node.InnerText)}
    $strings = @{}
    foreach($m in [regex]::Matches($swiftStrings,'(?m)^"(\w+)" = "(.+)";\r?$')) {
        $key = $m.Groups[1].Value
        $strings.Add($key,$m.Groups[2].Value)
        $id = if ($key -eq 'app_name') {'app_name'} else {'rl_'+$key.ToLowerInvariant()}
        Assert-Ledger ($map.Contains('"'+$key+'" to R.string.'+$id)) "lookup $key"
        Assert-Ledger ($strings[$key] -ceq $values[$id]) "$lang text mismatch $key"
    }
    if ($lang -eq 'en') { $keys = @($strings.Keys | Sort-Object) }
    Assert-Ledger ($keys.Count -ge 100 -and $keys.Count -eq $values.Count -and !(Compare-Object $keys @($strings.Keys) -CaseSensitive)) "keys $lang"
    Assert-Ledger ($info.Contains('"NSFaceIDUsageDescription" = "'+$strings.face+'";')) "Face ID $lang"
    Assert-Ledger (($swiftStrings+$info+$xmlText) -notmatch $price) "hardcoded price $lang"
}
Assert-Ledger (@(Get-ChildItem $ios -Directory -Filter '*.lproj').Count -eq 10) 'iOS locale count'
Assert-Ledger (@(Get-ChildItem "$src/res" -Directory -Filter 'values*').Count -eq 10) 'Android locale count'
Write-Output "PASS  10 languages, $($keys.Count) matching strings per platform and localized Face ID"
$project = Read-LedgerText "$base/ios/project.yml"
Assert-Ledger ([regex]::Matches($project,'TARGETED_DEVICE_FAMILY: "1"').Count -eq 2 -and $project -match '(?s)targets:\s+RentLedger:.*?settings:\s+base:.*?TARGETED_DEVICE_FAMILY: "1"') 'device family'
Assert-Ledger ($project.Contains('PRODUCT_BUNDLE_IDENTIFIER: com.lauraco.rentledger') -and $project.Contains('RentLedger/PrivacyInfo.xcprivacy')) 'iOS target'
$privacy = Read-LedgerText "$ios/PrivacyInfo.xcprivacy"
Assert-Ledger ($privacy.Contains('CA92.1') -and $privacy -match 'NSPrivacyTracking</key>\s*<false/>') 'privacy manifest'
$swift = (Get-ChildItem "$ios/*.swift" | ForEach-Object {Read-LedgerText $_.FullName}) -join "`n"
$kotlin = (Get-ChildItem "$java/*.kt" | ForEach-Object {Read-LedgerText $_.FullName}) -join "`n"
foreach($code in @($swift,$kotlin)) {
    Assert-Ledger ($code -notmatch $price) 'hardcoded price in app'
    foreach ($literal in @('com.lauraco.rentledger.pro_unlock','https://256btc.com/privacy/','PaymentAllocation','ExpenseReceiptParser','rlbackup','Maple Duplex','Oak Condo','"offline"')) {
        Assert-Ledger ($code.Contains($literal)) $literal
    }
    Assert-Ledger ($code -notmatch 'URLSession|java\.net\.|NWConnection|HttpClient|OkHttpClient|TODO|FIXME|ductspec') 'network API or unfinished code'
}
Assert-Ledger ($swift -cnotmatch '\bbadge\s*\(' -and $swift.Contains('displayPrice') -and $swift.Contains('UIGraphicsPDFRenderer') -and $swift.Contains('VNRecognizeTextRequest')) 'iOS code'
Assert-Ledger ($swift -cnotmatch '(?m)^(?:let|var|func)\s+(?:badge|border|background|padding|offset)\b' -and $swift -cnotmatch '(?<!\.)\bborder\b') 'SwiftUI name collision'
Assert-Ledger ($kotlin -notmatch 'PdfDocument\(\)\s*\.use' -and $kotlin.Contains('finally { doc.close() }') -and $kotlin.Contains('formattedPrice') -and $kotlin.Contains('PickVisualMedia')) 'Android code'
$gradle = Read-LedgerText "$android/app/build.gradle.kts"
foreach ($token in @('compileSdk = 36','targetSdk = 36','minSdk = 26','2.1.20','8.9.2','androidx.fragment:fragment-ktx:1.8.6','applicationId = "com.lauraco.rentledger"','src/permissions.xml')) {
    Assert-Ledger ($gradle.Contains($token)) $token
}
$manifest = [xml](Read-LedgerText "$src/AndroidManifest.xml")
$grants = @($manifest.SelectNodes('/manifest/*[starts-with(name(),"uses-permission")]'))
Assert-Ledger ($grants.Count -eq 1 -and $grants[0].GetAttribute('android:name') -eq 'com.android.vending.BILLING') 'source permission list'
$overlay = [xml](Read-LedgerText "$android/app/src/permissions.xml")
$removals = @($overlay.SelectNodes('/manifest/*[starts-with(name(),"uses-permission")]'))
Assert-Ledger (@($removals | Where-Object {$_.GetAttribute('tools:node') -cne 'remove'}).Count -eq 0) 'permission overlay adds grants'
foreach ($perm in @('android.permission.INTERNET','android.permission.ACCESS_NETWORK_STATE',
    '${applicationId}.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION','android.permission.WAKE_LOCK',
    'android.permission.FOREGROUND_SERVICE','com.google.android.gms.permission.AD_ID')) {
    Assert-Ledger (@($removals | Where-Object {$_.LocalName -ceq 'uses-permission' -and $_.GetAttribute('android:name') -ceq $perm}).Count -eq 1) $perm
}
$backup = Read-LedgerText "$base/example.rlbackup" | ConvertFrom-Json
$data = [Convert]::FromBase64String($backup.payload)
$sha = [BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash($data)).Replace('-','').ToLowerInvariant()
Assert-Ledger ($sha -ceq $backup.sha256) 'shared backup checksum'
$rental = ([Text.Encoding]::UTF8.GetString($data) | ConvertFrom-Json).units[0]
Assert-Ledger ($rental.charges[0].amountCents-$rental.payments[0].allocations[0].amountCents -eq 8500) 'shared backup balance'
Write-Output "PASS  No fixed prices, device family, native APIs, permission declarations and shared backup checksum"
$iosTests = Read-LedgerText "$base/ios/RentLedgerTests/RentLedgerTests.swift"
$androidTests = Read-LedgerText "$tests/LedgerTest.kt"
foreach ($n in 1..5) {
    Assert-Ledger ($iosTests.Contains("TC_RL_0$n") -and $androidTests.Contains("TC_RL_0$n")) "TC-RL-0$n"
}
$ci = Read-LedgerText "$flows/rentledger-ci.yml"
$tf = Read-LedgerText "$flows/rentledger-testflight.yml"
foreach ($flow in @($ci,$tf)) {
    foreach ($needle in @('app/rentledger','noobclaw/laura_12_18','workflow_dispatch:','UIDeviceFamily','Assets.car','AppIcon','rentledger_brand')) {
        Assert-Ledger ($flow.Contains($needle)) "workflow $needle"
    }
    Assert-Ledger ($flow -notmatch 'kvm|emulator-runner|ductspec|pt.csv') 'workflow leftovers'
}
Assert-Ledger ($tf -notmatch '(?m)^\s*push:' -and $tf.Contains('altool --upload-app')) 'manual TestFlight'
foreach ($needle in @('push:',':app:assembleDebug',':app:bundleRelease',':app:testDebugUnitTest',':app:lintDebug','jarsigner -verify','com.android.vending.BILLING','xcodegen generate','xcodebuild')) {
    Assert-Ledger ($ci.Contains($needle)) "CI $needle"
}
Write-Output "PASS  TC-RL-01 through TC-RL-05 source coverage and CI/TestFlight workflow gates"
