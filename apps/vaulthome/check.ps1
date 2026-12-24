$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = (Resolve-Path "$PSScriptRoot/../..").Path
$ios = "$PSScriptRoot/ios/VaultHome"
$android = "$PSScriptRoot/android"
$main = "$android/app/src/main"
$res = "$main/res"
$kt = "$main/java/com/lauraco/vaulthome"
$tests = "$android/app/src/test/java/com/lauraco/vaulthome"
$assets = "$ios/Assets.xcassets"
$flows = "$root/.github/workflows"
$checked = [System.Collections.Generic.HashSet[string]]::new()
function Assert-Vault($ok, $description) { if (!$ok) { throw "FAIL $description" } }
function Require-File($path) {
    Assert-Vault ((Test-Path -LiteralPath $path -PathType Leaf) -and (Get-Item -LiteralPath $path).Length -gt 0) $path
    [void]$checked.Add($path)
}
function Read-VaultFile($path) {
    Require-File $path
    Get-Content -LiteralPath $path -Raw -Encoding UTF8
}
function Check-Strings($path) {
    $contents = Read-VaultFile $path
    $hits = [regex]::Matches($contents,'(?m)^"([^"]+)" = "([^"]+)";\r?$')
    $result = @{}
    foreach ($m in $hits) { $result.Add($m.Groups[1].Value,$m.Groups[2].Value) }
    Assert-Vault ($hits.Count -gt 0 -and $hits.Count -eq ($contents.TrimEnd() -split "\n").Count) $path
    return $result
}
Assert-Vault (!(Test-Path -LiteralPath "$root/brand_icon_1024.png")) 'root icon'
Require-File "$PSScriptRoot/Inter-LICENSE.txt"
foreach ($file in 'gradlew','gradlew.bat','gradle.properties','settings.gradle.kts','gradle/wrapper/gradle-wrapper.properties','gradle/wrapper/gradle-wrapper.jar') {
    Require-File "$android/$file"
}
foreach ($font in 'inter500.ttf','inter700.ttf') {
    Require-File "$ios/$font"
    Require-File "$res/font/$font"
    Assert-Vault ((Get-FileHash "$ios/$font").Hash -eq (Get-FileHash "$res/font/$font").Hash) $font
}
Read-VaultFile "$assets/Contents.json" | ConvertFrom-Json | Out-Null
foreach ($set in 'AppIcon.appiconset','vaulthome_brand.imageset','camera.imageset','headset.imageset','laptop.imageset','crest.imageset') {
    $catalog = Read-VaultFile "$assets/$set/Contents.json" | ConvertFrom-Json
    $png = $catalog.images[0].filename
    Require-File "$assets/$set/$png"
    if ($set -notmatch 'AppIcon|brand') { Require-File "$res/drawable-nodpi/$png" }
}
Require-File "$res/drawable/ic_brand.png"
$brand = (Get-FileHash "$assets/AppIcon.appiconset/icon_1024.png").Hash
Assert-Vault ($brand -eq (Get-FileHash "$assets/vaulthome_brand.imageset/brand.png").Hash -and $brand -eq (Get-FileHash "$res/drawable/ic_brand.png").Hash) 'brand consistency'
foreach ($density in 'mdpi','hdpi','xhdpi','xxhdpi','xxxhdpi') {
    foreach ($name in 'ic_launcher','ic_launcher_round') { Require-File "$res/mipmap-$density/$name.png" }
}
foreach ($xml in "$main/AndroidManifest.xml","$android/app/src/permissions.xml","$res/xml/extraction.xml","$res/xml/sheets.xml","$res/drawable/crown.xml","$ios/Info.plist","$ios/PrivacyInfo.xcprivacy") {
    [xml](Read-VaultFile $xml) | Out-Null
}
$project = Read-VaultFile "$PSScriptRoot/ios/project.yml"
Assert-Vault (([regex]::Matches($project,'TARGETED_DEVICE_FAMILY: "1"')).Count -eq 2 -and $project -match '(?s)targets:\s+VaultHome:.*?settings:\s+base:\s+PRODUCT_BUNDLE_IDENTIFIER: com.lauraco.vaulthome\s+TARGETED_DEVICE_FAMILY: "1"') 'iPhone only'
Assert-Vault ($project.Contains('VaultHome/PrivacyInfo.xcprivacy') -and (Read-VaultFile "$ios/PrivacyInfo.xcprivacy").Contains('CA92.1')) 'privacy resource'
$gradle = Read-VaultFile "$android/app/build.gradle.kts"
foreach ($token in 'compileSdk = 36','targetSdk = 36','minSdk = 26','2.1.20','8.9.2','fragment-ktx:1.8.6','enableSplit = false','applicationId = "com.lauraco.vaulthome"') {
    Assert-Vault ($gradle.Contains($token)) $token
}
[xml]$manifest = Read-VaultFile "$main/AndroidManifest.xml"
$grants = $manifest.SelectNodes('/manifest/uses-permission')
Assert-Vault ($grants.Count -eq 1 -and $grants[0].GetAttribute('android:name') -eq 'com.android.vending.BILLING') 'source permissions'
$swift = ('Archive','Catalog','Editor','Home','Import','Purchases','Reports','Store' | ForEach-Object {Read-VaultFile "$ios/$_.swift"}) -join "`n"
$kotlin = ('Archive','Editor','Home','Import','MainActivity','QR','Reports','Store','Strings','Vault' | ForEach-Object {Read-VaultFile "$kt/$_.kt"}) -join "`n"
Assert-Vault ($swift -notmatch 'func\s+badge\s*\(') 'badge helper'
Assert-Vault ($kotlin -notmatch 'PdfDocument\s*\(\s*\)\s*\.use' -and $kotlin -match 'finally\s*\{\s*doc.close\(\)') 'PDF lifecycle'
Assert-Vault ($swift.Contains('.displayPrice') -and $kotlin.Contains('.formattedPrice')) 'live prices'
foreach ($source in $swift,$kotlin) {
    Assert-Vault ($source.Contains('com.lauraco.vaulthome.pro_unlock') -and $source.Contains('https://256btc.com/privacy/')) 'SKU and privacy'
    $demo = [regex]::Matches($source,'Item\(id[:=] ?"demo-\d".*?cents[:=] ?(\d+)')
    $sum = ($demo | ForEach-Object {[long]$_.Groups[1].Value} | Measure-Object -Sum).Sum
    Assert-Vault ($demo.Count -eq 6 -and $sum -eq 624000) 'demo'
}
$locales = [ordered]@{'en'='';'zh-Hant'='-b+zh+Hant';'zh-Hans'='-b+zh+Hans';'ja'='-ja';'ko'='-ko';'de'='-de';'fr'='-fr';'es'='-es';'pt-BR'='-pt-rBR';'it'='-it'}
$allUI = $swift + $kotlin
$base = Check-Strings "$ios/en.lproj/Localizable.strings"
foreach ($language in $locales.Keys) {
    $dir = "$ios/$language.lproj"
    $path = "$res/values$($locales[$language])/strings.xml"
    $info = Check-Strings "$dir/InfoPlist.strings"
    Assert-Vault ($info.Count -eq 2 -and $info.CFBundleDisplayName -eq 'VaultHome' -and $info.CFBundleName -eq 'VaultHome') $dir
    $strings = Check-Strings "$dir/Localizable.strings"
    [xml]$document = Read-VaultFile $path
    $androidStrings = @{}
    foreach ($node in $document.resources.string) { $androidStrings.Add($node.name,$node.InnerText) }
    Assert-Vault ($strings.Count -eq $base.Count -and $androidStrings.Count -eq $base.Count) "$language count"
    foreach ($key in $base.Keys) {
        Assert-Vault ($strings.ContainsKey($key) -and $strings[$key] -ceq $androidStrings[$key]) "$language $key"
    }
    $localized = (Read-VaultFile $path)+(Read-VaultFile "$dir/Localizable.strings")+(Read-VaultFile "$dir/InfoPlist.strings")
    Assert-Vault ($localized -notmatch '\p{Sc}\s*\d+') "$language literal price"
    $allUI += $localized
}
Assert-Vault ($allUI -notmatch '(?:\p{Sc}\s*(?:\d{2,}|\d+[.,]\d+)|\d+[.,]\d{2}\s*\p{Sc})') 'hardcoded prices'
foreach ($m in [regex]::Matches($swift+$kotlin,'\bt\("([a-z_]+)"\)')) {
    Assert-Vault ($base.ContainsKey($m.Groups[1].Value)) $m.Value
}
Write-Output "PASS 10 locales x $($base.Count) shared keys and InfoPlist. No hardcoded prices."
$patterns = [regex]::Matches($swift,'capture\(#"(.+?)"#\)')
Assert-Vault ($patterns.Count -eq 4) 'receipt patterns'
$sample = [regex]::Match($swift,'(?s)let sample = """(.*?)"""').Groups[1].Value.Trim()
$expected = 'Northstar Camera','1,249.95','2026-03-17','XQ-3481-BC'
for ($j=0; $j -lt 4; $j++) {
    $pattern = $patterns[$j].Groups[1].Value
    Assert-Vault ($kotlin.Contains($pattern)) 'OCR parity'
    $match = [regex]::Match($sample,$pattern)
    $value = if ($j -eq 0 -and !$match.Success) { ($sample -split '\r?\n')[0] } else { $match.Groups[1].Value }
    Assert-Vault ($value -eq $expected[$j]) "receipt capture $j"
}
Write-Output 'PASS 6 demo entries per platform and 4 shared receipt patterns on the sample (.NET regex).'
$fixture = Read-VaultFile "$PSScriptRoot/portable.vhbackup" | ConvertFrom-Json
$digest = [Security.Cryptography.SHA256]::Create()
try {
    $computed = [BitConverter]::ToString($digest.ComputeHash([Text.Encoding]::UTF8.GetBytes($fixture.inventory))).Replace('-','').ToLowerInvariant()
    Assert-Vault ($fixture.manifest.sha256 -ceq $computed) 'shared backup checksum'
    $sampleHome = $fixture.inventory | ConvertFrom-Json
    Assert-Vault ($sampleHome.currency -eq 'CAD' -and $sampleHome.items[0].cents * $sampleHome.items[0].qty -eq 86420) 'shared backup values'
} finally { $digest.Dispose() }
Write-Output 'PASS portable.vhbackup SHA-256 and expected item total.'
$tcSwift = Read-VaultFile "$PSScriptRoot/ios/VaultHomeTests/VaultHomeTests.swift"
$tcAndroid = (Read-VaultFile "$tests/VaultTest.kt")+(Read-VaultFile "$tests/ReportTest.kt")
foreach ($n in 1..5) { Assert-Vault ($tcSwift.Contains("TC_VH_0$n") -and $tcAndroid.Contains("TC_VH_0$n")) "TC-VH-0$n" }
$ci = Read-VaultFile "$flows/vaulthome-ci.yml"
$tf = Read-VaultFile "$flows/vaulthome-testflight.yml"
foreach ($token in 'app/vaulthome',':app:assembleDebug :app:bundleRelease :app:testDebugUnitTest :app:lintDebug','META-INF/UPLOAD.RSA','UIDeviceFamily','AppIcon','vaulthome_brand','com.android.vending.BILLING','xcodebuild','xcodegen') {
    Assert-Vault ($ci.Contains($token)) $token
}
Assert-Vault ($ci -notmatch 'emulator|kvm|ductspec' -and $tf -notmatch 'push:|ductspec|pt.csv' -and $tf.Contains('workflow_dispatch:') -and $tf.Contains('com.lauraco.vaulthome')) 'workflow isolation'
Write-Output "PASS $($checked.Count) nonempty required files, assets, platform settings, source permissions, PDF lifecycle, test sources and workflows."
