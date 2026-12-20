# Run in PowerShell without invoking either platform toolchain.
$ErrorActionPreference = 'Stop'
function Assert-VoicePure($ok, $message) {
    if (-not $ok) { throw $message }
}
function Read-VoicePure($path) {
    Get-Content -LiteralPath $path -Encoding UTF8 -Raw
}
function Read-StringsTable($path) {
    $items = @{}
    foreach ($line in Get-Content -LiteralPath $path -Encoding UTF8) {
        Assert-VoicePure ($line -cmatch '^"(\w+)" = "([^"]+)";$') "Invalid strings line in $path"
        $items.Add($Matches[1], $Matches[2])
    }
    return $items
}
function Confirm-Text($path, $tokens) {
    $source = Read-VoicePure $path
    foreach ($token in $tokens) {
        Assert-VoicePure ($source.Contains($token)) "Missing $token in $path"
    }
}
Push-Location $PSScriptRoot
try {
    $ios = 'ios/VoicePure'
    $main = 'android/app/src/main'
    $src = "$main/java/com/lauraco/voicepure"
    $assets = "$ios/Assets.xcassets"
    $xml = @(Get-ChildItem android/app/src,ios/VoicePure -Recurse -File -Include *.xml,*.plist,*.xcprivacy)
    foreach ($file in $xml) {
        $doc = [xml](Read-VoicePure $file.FullName)
        if ($file.Extension -ne '.xml') {
            Assert-VoicePure ($null -ne $doc.SelectSingleNode('/plist/dict')) "Bad plist $file"
            foreach ($dict in $doc.SelectNodes('//dict')) {
                $fields = $dict.SelectNodes('*')
                Assert-VoicePure ($fields.Count % 2 -eq 0) "Unpaired keys in $file"
                for ($j=0; $j -lt $fields.Count; $j+=2) {
                    Assert-VoicePure ($fields[$j].LocalName -eq 'key' -and $fields[$j+1].LocalName -ne 'key') "Invalid dictionary in $file"
                }
            }
        }
    }
    Assert-VoicePure ($xml.Count -ge 16) 'Incomplete resource set'
    $catalogs = @(Get-ChildItem $assets -Recurse -Filter Contents.json)
    Assert-VoicePure ($catalogs.Count -eq 3) 'Expected root, app icon and brand catalogs'
    foreach ($catalog in $catalogs) {
        $json = Read-VoicePure $catalog.FullName | ConvertFrom-Json
        foreach ($img in $json.images) {
            Assert-VoicePure (Test-Path -LiteralPath (Join-Path $catalog.DirectoryName $img.filename)) 'Missing asset file'
        }
    }
    Write-Output "PASS $($xml.Count) XML/plist/privacy files and $($catalogs.Count) asset JSON files"
    $suffix = @{en='';'zh-Hans'='-zh-rCN';'zh-Hant'='-zh-rTW';ja='-ja';ko='-ko';de='-de';fr='-fr';es='-es';pt='-pt';it='-it'}
    Assert-VoicePure (@(Get-ChildItem "$ios/*.lproj" -Directory).Count -eq 10) 'iOS locale count'
    Assert-VoicePure (@(Get-ChildItem "$main/res/values*/strings.xml").Count -eq 10) 'Android locale count'
    $base = Read-StringsTable "$ios/en.lproj/Localizable.strings"
    $policy = Read-VoicePure 'privacy/index.html'
    $map = Read-VoicePure "$src/Strings.kt"
    Assert-VoicePure ($base.Count -gt 0 -and ([regex]::Matches($policy,'<article lang=').Count -eq 10)) 'Policy coverage'
    foreach ($l in $suffix.Keys) {
        $table = Read-StringsTable "$ios/$l.lproj/Localizable.strings"
        $info = Read-StringsTable "$ios/$l.lproj/InfoPlist.strings"
        Assert-VoicePure ($info.Count -eq 2 -and $info.CFBundleName -eq 'VoicePure' -and $info.CFBundleDisplayName -eq 'VoicePure') "$l InfoPlist"
        $res = [xml](Read-VoicePure "$main/res/values$($suffix[$l])/strings.xml")
        $strings = @{}
        foreach ($node in $res.resources.string) { $strings.Add($node.GetAttribute('name'),$node.InnerText) }
        Assert-VoicePure ($table.Count -eq $base.Count -and $strings.Count -eq $base.Count) "$l wrong key count"
        foreach ($key in $base.Keys) {
            Assert-VoicePure ($table.ContainsKey($key) -and $table[$key] -ceq $strings[$key] -and $map.Contains('"' + $key + '" to R.string.' + $key)) "$l mismatch $key"
        }
        Assert-VoicePure ($policy.Contains('<article lang="' + $l + '">') -and $policy.Contains('<option value="' + $l + '">')) "Missing privacy $l"
    }
    Write-Output "PASS 10 matching locales, $($base.Count) strings each, 10 InfoPlist tables and 10 privacy articles"
    $swift = (Get-Content "$ios/*.swift" -Encoding UTF8 -Raw) -join "`n"
    Assert-VoicePure ($swift -cnotmatch '\b(func|struct|var|let)\s+badge\b') 'Forbidden helper'
    foreach ($ref in [regex]::Matches($swift,'Image\("([^"]+)"')) {
        Assert-VoicePure (Test-Path "$assets/$($ref.Groups[1].Value).imageset/Contents.json") "Missing $ref"
    }
    Confirm-Text 'ios/VoicePureTests/VoicePureTests.swift' @('XCTAssertNotNil(UIImage(named: "voicepure_brand"))','XCTAssertGreaterThanOrEqual(snr(cleaned)-snr(noisy),8.0)','RIFF')
    Confirm-Text 'android/app/src/test/java/com/lauraco/voicepure/VoicePureTest.kt' @('improvement>=8.0','RIFF','words.keys')
    $sizes = @{mdpi=48;hdpi=72;xhdpi=96;xxhdpi=144;xxxhdpi=192}
    $images = @{"$assets/AppIcon.appiconset/AppIcon-1024.png"=1024;"$assets/voicepure_brand.imageset/brand.png"=1024}
    foreach ($density in $sizes.Keys) { $images["$main/res/mipmap-$density/ic_launcher.png"] = $sizes[$density] }
    foreach ($path in $images.Keys) {
        $png = [IO.File]::ReadAllBytes((Resolve-Path $path).Path)
        $width = [Net.IPAddress]::NetworkToHostOrder([BitConverter]::ToInt32($png,16))
        $height = [Net.IPAddress]::NetworkToHostOrder([BitConverter]::ToInt32($png,20))
        Assert-VoicePure ($width -eq $images[$path] -and $height -eq $width -and $png[0] -eq 137) "Bad PNG $path"
        if ($width -eq 1024) { Assert-VoicePure ($png[25] -eq 2) 'App Store icon needs RGB' }
    }
    foreach ($font in 'inter500.ttf','inter700.ttf') {
        Assert-VoicePure ((Get-FileHash "$ios/$font").Hash -eq (Get-FileHash "$main/res/font/$font").Hash) "Font mismatch $font"
    }
    Write-Output 'PASS assets, font parity, Swift image references and test declarations'
    $manifest = [xml](Read-VoicePure "$main/AndroidManifest.xml")
    $uses = $manifest.SelectNodes('/manifest/*[starts-with(local-name(),"uses-permission")]')
    Assert-VoicePure ($uses.Count -eq 1 -and $uses[0].GetAttribute('android:name') -ceq 'com.android.vending.BILLING') 'Manifest grants'
    $overlay = [xml](Read-VoicePure 'android/app/src/permissions.xml')
    foreach ($entry in $overlay.SelectNodes('/manifest/*')) {
        Assert-VoicePure ($entry.GetAttribute('tools:node') -eq 'remove') 'Unexpected permission overlay'
    }
    Assert-VoicePure ((Read-VoicePure "$ios/Info.plist") -notmatch 'NSMicrophoneUsageDescription') 'Microphone declaration'
    Confirm-Text 'android/app/build.gradle.kts' @('compileSdk = 36','targetSdk = 36','minSdk = 26','applicationId = "com.lauraco.voicepure"','billing:7.','fragment-ktx:1.8.6','src/permissions.xml')
    Confirm-Text "$src/MainActivity.kt" @('OpenDocument()','OpenMultipleDocuments()','ReviewManagerFactory')
    Confirm-Text 'ios/project.yml' @('iOS: "16.0"','TARGETED_DEVICE_FAMILY: "1"','PRODUCT_BUNDLE_IDENTIFIER: com.lauraco.voicepure','VoicePureTests')
    foreach ($store in "$ios/Store.swift","$src/Store.kt") {
        Confirm-Text $store @('com.lauraco.voicepure.pro_unlock','"https://256btc.com/privacy/")')
    }
    Write-Output 'PASS BILLING-only source manifest, removal-only overlay, platform and store IDs'
    $workflows = '../../.github/workflows'
    foreach ($job in 'ci','testflight') {
        $path = "$workflows/voicepure-$job.yml"
        Confirm-Text $path @("github.repository == 'noobclaw/laura_12_18'","github.ref == 'refs/heads/app/voicepure'",'com.lauraco.voicepure','xcrun assetutil','voicepure_brand','apps/voicepure/ios','VoicePure.xcodeproj')
        Assert-VoicePure ((Read-VoicePure $path) -notmatch 'bendsheet|\t') "Workflow residue $job"
    }
    Confirm-Text "$workflows/voicepure-ci.yml" @('aapt" dump permissions','com.android.vending.BILLING','testDebugUnitTest','apps/voicepure/android','CODE_SIGNING_ALLOWED=NO test')
    Confirm-Text "$workflows/voicepure-ci.yml" @('branches: [app/voicepure]',"'apps/voicepure/**'",'.github/workflows/voicepure-ci.yml')
    $flight = Read-VoicePure "$workflows/voicepure-testflight.yml"
    $project = Read-VoicePure 'ios/project.yml'
    $target = [regex]::Match($project, '(?m)^  VoicePure:\r?\n(?:    .*\r?\n)+').Value
    Assert-VoicePure ($target -cmatch '(?m)^        TARGETED_DEVICE_FAMILY: "1"\s*$') 'VoicePure app target must be iPhone only'
    Assert-VoicePure (($project + $flight) -notmatch 'INFOPLIST_KEY_UISupportedInterfaceOrientations') 'Orientation override'
    $plist = [xml](Read-VoicePure "$ios/Info.plist")
    $orientations = @('UIInterfaceOrientationPortrait','UIInterfaceOrientationPortraitUpsideDown','UIInterfaceOrientationLandscapeLeft','UIInterfaceOrientationLandscapeRight')
    $keys = @('UISupportedInterfaceOrientations','UISupportedInterfaceOrientations~ipad')
    foreach ($key in $keys) {
        $values = $plist.SelectNodes("/plist/dict/key[.='$key']/following-sibling::*[1][self::array]/string")
        Assert-VoicePure ($values.Count -eq 4 -and !(Compare-Object $orientations $values.InnerText -CaseSensitive)) "Invalid $key"
    }
    Confirm-Text "$workflows/voicepure-testflight.yml" ($keys + $orientations + @('TARGETED_DEVICE_FAMILY=1','UIDeviceFamily'))
    Write-Output 'PASS shared privacy links, iPhone target and all four orientations for both plist keys'
    Assert-VoicePure ($flight -match '(?m)^on:\s+  workflow_dispatch:' -and $flight -notmatch '(?m)^  push:') 'TestFlight must be manual'
    Confirm-Text "$workflows/voicepure-testflight.yml" @('if: ${{ inputs.upload }}','xcrun altool --upload-app','VoicePure.xcarchive','PrivacyInfo.xcprivacy')
    Write-Output 'PASS workflow triggers, paths, identities, asset and permission gates'
} finally { Pop-Location }
