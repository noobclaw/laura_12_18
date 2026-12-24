$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$base = $PSScriptRoot
$root = [IO.Path]::GetFullPath((Join-Path $base '../..'))
$ios = "$base/ios/CarBinder"
$main = "$base/android/app/src/main"
$res = "$main/res"
$k = "$main/java/com/lauraco/carbinder"
$ci = "$root/.github/workflows/carbinder-ci.yml"
$tf = "$root/.github/workflows/carbinder-testflight.yml"
$script:checks = 0

function Assert-Check($ok,[string]$label) {
    if (!$ok) { throw "FAIL $label" }
    $script:checks += 1
}
function Assert-File([string]$p) {
    Assert-Check ([IO.File]::Exists($p) -and [IO.FileInfo]::new($p).Length -gt 0) "missing or empty $p"
}
function Read-Source([string]$p) {
    Assert-File $p
    return [IO.File]::ReadAllText($p)
}
function Get-Digest([byte[]]$bytes) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return [BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-','').ToLowerInvariant() }
    finally { $sha.Dispose() }
}
function Assert-Digest($p,$expected) {
    Assert-File $p
    Assert-Check ((Get-Digest ([IO.File]::ReadAllBytes($p))) -eq $expected) "SHA-256 $p"
}
function Assert-Png($p,$n) {
    Assert-File $p
    $data = [IO.File]::ReadAllBytes($p)
    Assert-Check ([BitConverter]::ToString($data,0,8) -eq '89-50-4E-47-0D-0A-1A-0A') "PNG signature $p"
    foreach ($offset in 16,20) {
        $size = [Net.IPAddress]::NetworkToHostOrder([BitConverter]::ToInt32($data,$offset))
        Assert-Check ($size -eq $n) "expected $n pixels $p"
    }
}
function Assert-NoPrice($text,$label) {
    Assert-Check ($text -notmatch '(?:\p{Sc}\s*[0-9]|[0-9]\s*\p{Sc}|14[.,]99|(?:USD|EUR|GBP|JPY|AUD|CAD)\s*\d|\d+(?:[.,]\d+)?\s*(?:USD|EUR|GBP|JPY|AUD|CAD)\b)') "hardcoded price $label"
}
function Get-AppleKeys($text) {
    $items = [regex]::Matches($text,'(?m)^"([^"]+)"\s*=\s*"([^"]+)";\s*$')
    return @($items | ForEach-Object { $_.Groups[1].Value } | Sort-Object)
}
foreach ($rel in @('android/build.gradle.kts','android/settings.gradle.kts','android/gradle.properties',
    'android/gradlew','android/gradlew.bat','android/gradle/wrapper/gradle-wrapper.jar','android/gradle/wrapper/gradle-wrapper.properties',
    'ios/verify_app.py','ios/CarBinder/PrivacyInfo.xcprivacy','android/app/src/main/res/xml/files.xml',
    'ios/CarBinder/Assets.xcassets/Contents.json','ios/CarBinder/Assets.xcassets/AppIcon.appiconset/Contents.json',
    'ios/CarBinder/Assets.xcassets/carbinder_brand.imageset/Contents.json')) { Assert-File "$base/$rel" }
$swift = @('App','Artwork','Model','CSV','Dashboard','Forms') | ForEach-Object { Read-Source "$ios/$_.swift" }
$kotlin = @('MainActivity','Artwork','Model','CSV','Dashboard','Forms','Pages','Store','Strings') | ForEach-Object { Read-Source "$k/$_.kt" }
$swift = $swift -join [Environment]::NewLine
$kotlin = $kotlin -join [Environment]::NewLine
Assert-Check ($swift -notmatch '(?m)^(?:private |public |internal )?(?:let|var|enum|func|struct|class)\s+(?:badge|border)\b') 'SwiftUI symbol collision'
foreach ($source in @($swift,$kotlin)) {
    $literals = [regex]::Matches($source, '"(?:\\.|[^"\\\r\n])*"') | ForEach-Object { $_.Value }
    Assert-NoPrice (($literals -join [Environment]::NewLine) -replace '\\\(\$\d+\)', '') 'native string literals'
    foreach ($literal in @('com.lauraco.carbinder.pro_unlock','https://256btc.com/privacy/','1080','1350','4.54609','3.785411784','1950-01-01','1900-01-01','0001-01-01','cbbackup')) {
        Assert-Check ($source.Contains($literal)) "native requirement $literal"
    }
}
foreach ($literal in 'PhotosPicker','VNRecognizeTextRequest','SFSafariViewController','displayPrice','Transaction.currentEntitlements','Canvas','SHA256.hash') {
    Assert-Check ($swift.Contains($literal)) $literal
}
foreach ($literal in 'PickVisualMedia','Intent.ACTION_VIEW','formattedPrice','PdfDocument','Canvas','SHA-256','finally { doc.close() }','%PDF-1.4') {
    Assert-Check ($kotlin.Contains($literal)) $literal
}
Write-Output 'PASS source files, wrapper, native integrations and price policy'
$original = '37ddc7aff11cc140e12b958b349525b8bf15dd8a14649796f5459507966992a4'
foreach ($p in @("$ios/Assets.xcassets/AppIcon.appiconset/icon_1024.png","$ios/Assets.xcassets/carbinder_brand.imageset/brand.png","$res/drawable/ic_brand.png")) {
    Assert-Digest $p $original
    Assert-Png $p 1024
}
foreach ($pair in @{mdpi=48;hdpi=72;xhdpi=96;xxhdpi=144;xxxhdpi=192}.GetEnumerator()) {
    $p = "$res/mipmap-$($pair.Key)/ic_launcher"
    Assert-Png "$p.png" $pair.Value
    Assert-Png "$($p)_round.png" $pair.Value
    $round = [IO.File]::ReadAllBytes("$($p)_round.png")
    Assert-Check ($round[25] -eq 6 -and (Get-Digest $round) -ne (Get-Digest ([IO.File]::ReadAllBytes("$p.png")))) "RGBA round launcher $p"
}
foreach ($dir in @($ios,"$res/font")) {
    Assert-Digest "$dir/inter500.ttf" 'fe989c19f7a601e4cdcffb0e6581503c8b770109551989d657cd27b56fd61382'
    Assert-Digest "$dir/inter700.ttf" 'd675670fa209cb567a6e4cc578577d59c85a9b00d6e0ae4f8011f39ee8bb88b9'
}
Assert-Check (!(Test-Path -LiteralPath "$root/brand_icon_1024.png") -and !(Test-Path -LiteralPath "$base/fonts")) 'staging cleanup'
Write-Output 'PASS original icon SHA-256, 10 launcher PNGs, Inter font hashes and cleanup'
$apple = @('en','zh-Hant','zh-Hans','ja','ko','de','fr','es','pt-BR','it')
$android = @('values','values-zh-rTW','values-zh-rCN','values-ja','values-ko','values-de','values-fr','values-es','values-pt-rBR','values-it')
$expected = @()
foreach ($i in 0..9) {
    $lproj = "$ios/$($apple[$i]).lproj"
    $a = Read-Source "$lproj/Localizable.strings"
    $info = Read-Source "$lproj/InfoPlist.strings"
    $b = Read-Source "$res/$($android[$i])/strings.xml"
    Assert-NoPrice ($a+$b+$info) $apple[$i]
    $keys = @(Get-AppleKeys $a)
    $other = @(([xml]$b).resources.string | ForEach-Object { $_.GetAttribute('name') } | Sort-Object)
    if ($i -eq 0) { $expected = $keys }
    Assert-Check ($keys.Count -ge 80 -and @($keys | Sort-Object -Unique).Count -eq $keys.Count) "keys $lproj"
    Assert-Check (($keys -join ',') -ceq ($expected -join ',') -and ($other -join ',') -ceq ($expected -join ',')) "language parity $lproj"
    Assert-Check (((Get-AppleKeys $info) -join ',') -ceq 'CFBundleDisplayName,CFBundleName') "InfoPlist $lproj"
    foreach ($entry in ([xml]$b).resources.string) {
        $name = $entry.GetAttribute('name')
        Assert-Check ($a.Contains(('"'+$name+'" = "'+$entry.InnerText+'";'))) "translation mismatch $lproj $name"
    }
}
Write-Output "PASS 10 languages, $($expected.Count) identical keys and translations per platform"
$project = Read-Source "$base/ios/project.yml"
$plist = Read-Source "$ios/Info.plist"
Assert-Check ([regex]::Matches($project,'TARGETED_DEVICE_FAMILY:\s*"1"').Count -ge 2) 'iPhone target and project'
Assert-Check ([regex]::Matches($project,'IPHONEOS_DEPLOYMENT_TARGET:\s*"16.0"').Count -ge 2) 'iOS deployment'
Assert-Check ($project.Contains('PRODUCT_BUNDLE_IDENTIFIER: com.lauraco.carbinder')) 'bundle id'
Assert-Check ($plist -match 'UIDeviceFamily</key>\s*<array>\s*<integer>1</integer>\s*</array>') 'UIDeviceFamily [1]'
Assert-Check ($plist -match 'CFBundleShortVersionString</key>\s*<string>1\.0</string>' -and $plist -match 'ITSAppUsesNonExemptEncryption</key>\s*<false/>') 'version and encryption'
Assert-Check ($plist.Contains('UIAppFonts') -and $plist.Contains('inter500.ttf') -and $plist.Contains('inter700.ttf')) 'font registration'
$gradle = Read-Source "$base/android/app/build.gradle.kts"
foreach ($s in 'compileSdk = 36','targetSdk = 36','minSdk = 26','applicationId = "com.lauraco.carbinder"','androidx.fragment:fragment-ktx:1.8.6') {
    Assert-Check ($gradle.Contains($s)) $s
}
[xml]$manifest = Read-Source "$main/AndroidManifest.xml"
$perms = @($manifest.SelectNodes('/manifest/*[starts-with(name(),"uses-permission")]') | Where-Object { $_.GetAttribute('tools:node') -ne 'remove' })
Assert-Check ($perms.Count -eq 1 -and $perms[0].GetAttribute('android:name') -ceq 'com.android.vending.BILLING') 'BILLING only'
Write-Output 'PASS iPhone family, versions, Android SDK and source manifest BILLING only'
$bytes = [IO.File]::ReadAllBytes("$base/shared/portable.cbbackup")
$hash = [Text.Encoding]::ASCII.GetString($bytes,0,64)
$payload = [byte[]]$bytes[65..($bytes.Length-1)]
Assert-Check ($bytes[64] -eq 10 -and $hash -ceq (Get-Digest $payload) -and $hash -ceq '937ff0c919ad49cc530e22f3f6798ed7d121629bc7f981c0df41b351c22a825c') 'portable SHA-256'
Assert-Check (([Text.Encoding]::UTF8.GetString($payload) | ConvertFrom-Json).cars[0].entries[0].date -eq '2024-02-29') 'fixture date'
foreach ($p in @("$base/ios/CarBinderTests/CarBinderTests.swift","$base/android/app/src/test/java/com/lauraco/carbinder/CarBinderTest.kt")) {
    $tests = Read-Source $p
    foreach ($n in 1..5) { Assert-Check ($tests.Contains("TC-CB-0$n")) "$p TC-CB-0$n" }
    foreach ($s in 'portable','Archive.decode','Archive.encode','2024-02-29','1900-01-01','1-1-1900','%PDF-1.4','economy(','allowed(','CSV.export','Fuelly','Vehicle Maintenance Tracker') {
        Assert-Check ($tests.Contains($s)) "$p $s"
    }
    Assert-Check ($tests -notmatch 'GraphicsMode|PdfDocument\.startPage|Robolectric') 'pure JVM coverage'
}
$metadata = Read-Source "$base/store/localizations.json"
Assert-NoPrice $metadata 'store metadata'
$locales = $metadata | ConvertFrom-Json
Assert-Check ($locales.Count -eq 14 -and @($locales.locale | Sort-Object -Unique).Count -eq 14) '14 App Store locales'
foreach ($entry in $locales) {
    Assert-Check ($entry.name -eq 'CarBinder' -and $entry.subtitle.Length -le 30 -and $entry.description.Length -gt 20 -and $entry.privacyPolicyUrl -eq 'https://256btc.com/privacy/') "App Store $($entry.locale)"
}
Assert-File "$base/store/PrepareAvailability.ps1"
Write-Output 'PASS 14 App Store locale records and offline request builder'
$pipeline = Read-Source $ci
$release = Read-Source $tf
foreach ($s in 'app/carbinder','pwsh ./apps/carbinder/Audit.ps1',':app:assembleDebug',':app:bundleRelease',':app:testDebugUnitTest',':app:lintDebug','xcodegen generate','xcodebuild test','aapt','merged_manifest','UPLOAD.RSA','ANDROID_KEYSTORE_BASE64','ANDROID_KEYSTORE_PASSWORD','ANDROID_KEY_ALIAS','ANDROID_KEY_PASSWORD','verify_app.py') {
    Assert-Check ($pipeline.Contains($s)) "CI $s"
}
foreach ($s in 'noobclaw/laura_12_18','refs/heads/app/carbinder','macos-15','inputs.upload','xcrun altool --upload-app','IOS_DEV_CERT_P12','IOS_CERT_PASSWORD','APPLE_TEAM_ID','ASC_API_KEY_ID','ASC_API_ISSUER_ID','ASC_API_KEY_P8','verify_app.py') {
    Assert-Check ($release.Contains($s)) "TestFlight $s"
}
Write-Output 'PASS portable archive SHA-256, TC-CB-01..TC-CB-05 source coverage and workflow gates'
Write-Output "100% PASS ($script:checks static checks)"
exit 0
