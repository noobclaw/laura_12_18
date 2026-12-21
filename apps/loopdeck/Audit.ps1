$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Push-Location $PSScriptRoot
try {
    function Assert-LoopDeck([bool]$condition, [string]$reason) {
        if (-not $condition) { throw $reason }
    }
    function Read-LoopDeck([string]$path) {
        Get-Content -LiteralPath $path -Raw -Encoding UTF8
    }
    $ios = 'ios/LoopDeck'
    $main = 'android/app/src/main'
    $java = "$main/java/com/lauraco/loopdeck"
    $res = "$main/res"
    $assets = "$ios/Assets.xcassets"
    $ci = '../../.github/workflows/loopdeck-ci.yml'
    $flight = '../../.github/workflows/loopdeck-testflight.yml'
    $required = @(
        $ci,$flight,'Inter-LICENSE.txt','.gitattributes','.gitignore','ios/project.yml','Audit.ps1','README.md',
        "$res/drawable/crown.xml",
        "$ios/Info.plist","$ios/PrivacyInfo.xcprivacy","$ios/inter500.ttf","$ios/inter700.ttf",
        "$assets/Contents.json","$assets/AppIcon.appiconset/Contents.json","$assets/AppIcon.appiconset/icon_1024.png",
        "$assets/loopdeck_brand.imageset/Contents.json","$assets/loopdeck_brand.imageset/brand.png",
        'ios/LoopDeckTests/PracticeTests.swift','android/settings.gradle.kts','android/gradle.properties',
        'android/gradlew','android/gradlew.bat','android/gradle/wrapper/gradle-wrapper.jar',
        'android/gradle/wrapper/gradle-wrapper.properties','android/app/build.gradle.kts',
        'android/app/src/permissions.xml',"$main/AndroidManifest.xml","$res/xml/extraction.xml",
        "$res/xml/sheets.xml","$res/drawable/ic_brand.png","$res/font/inter500.ttf","$res/font/inter700.ttf",
        'android/app/src/test/java/com/lauraco/loopdeck/PracticeTest.kt'
    )
    foreach ($unit in 'Practice','Audio','Store','Deck','Panels','LoopDeckApp') { $required += "$ios/$unit.swift" }
    foreach ($unit in 'Practice','Audio','Store','Deck','Panels','MainActivity','Strings') { $required += "$java/$unit.kt" }
    $sizes = @{mdpi=48;hdpi=72;xhdpi=96;xxhdpi=144;xxxhdpi=192}
    foreach ($dpi in $sizes.Keys) {
        foreach ($shape in 'ic_launcher','ic_launcher_round') {
            $file = "$res/mipmap-$dpi/$shape.png"
            $required += $file
            $bytes = [IO.File]::ReadAllBytes((Resolve-Path $file).Path)
            Assert-LoopDeck ($bytes[19] -eq $sizes[$dpi] -and $bytes[23] -eq $sizes[$dpi]) "Size mismatch $file"
        }
    }
    Assert-LoopDeck (!(Test-Path '../../brand_icon_1024.png')) 'Root icon was not removed'
    $hash = (Get-FileHash "$assets/AppIcon.appiconset/icon_1024.png").Hash
    foreach ($file in "$assets/loopdeck_brand.imageset/brand.png","$res/drawable/ic_brand.png") {
        Assert-LoopDeck ((Get-FileHash $file).Hash -eq $hash) "Brand differs $file"
    }
    foreach ($file in Get-ChildItem $assets -Recurse -Filter Contents.json) {
        $null = (Read-LoopDeck $file.FullName) | ConvertFrom-Json
    }
    $locales = @('en','zh-Hans','zh-Hant','ja','ko','de','fr','es','pt-BR','it')
    $suffix = @('','-b+zh+Hans','-b+zh+Hant','-ja','-ko','-de','-fr','-es','-pt-rBR','-it')
    $keys = @()
    for ($i=0; $i -lt 10; $i++) {
        $lang = $locales[$i]
        $strings = "$ios/$lang.lproj/Localizable.strings"
        $xml = "$res/values$($suffix[$i])/strings.xml"
        $required += @($strings,$xml,"$ios/$lang.lproj/InfoPlist.strings")
        $values = @{}
        foreach ($line in Get-Content $strings -Encoding UTF8) {
            Assert-LoopDeck ($line -match '^"([a-z_]+)" = "(.+)";$') "Invalid $lang string $line"
            $values.Add($Matches[1],$Matches[2])
        }
        if ($i -eq 0) { $keys = @($values.Keys | Sort-Object) }
        Assert-LoopDeck ($keys.Count -ge 50 -and !(Compare-Object $keys @($values.Keys))) "Missing iOS keys $lang"
        $android = ([xml](Read-LoopDeck $xml)).resources.string
        Assert-LoopDeck ($android.Count -eq $keys.Count -and !(Compare-Object $keys @($android.name))) "Missing Android keys $lang"
        foreach ($entry in $android) {
            Assert-LoopDeck ($entry.InnerText -ceq $values[$entry.name]) "Translation mismatch $lang $($entry.name)"
        }
        Assert-LoopDeck ($values.interval.Contains('{n}') -and $values.interval.Contains('{s}')) "Trainer placeholders missing $lang"
    }
    foreach ($path in $required) {
        Assert-LoopDeck ((Get-Item -Force -LiteralPath $path).Length -gt 0) "Missing or empty $path"
    }
    $production = Get-ChildItem $main,$ios -File -Recurse | Where-Object { $_.Extension -in '.kt','.swift','.strings','.xml' }
    foreach ($file in $production) {
        $body = Read-LoopDeck $file.FullName
        Assert-LoopDeck ($body -notmatch '(?i)(?:\p{Sc}|USD|EUR|GBP|CNY)\s*\d+[.,]\d{2}|\d+[.,]\d{2}\s*(?:\p{Sc}|USD|EUR|GBP|CNY)|\b12[.,]99\b') "Literal price in $file"
        Assert-LoopDeck ($body -cnotmatch 'func\s+badge\s*\(') "SwiftUI badge helper in $file"
        Assert-LoopDeck ($body -notmatch 'DuctSpec|TODO\(|NotImplementedError') "Unfinished source $file"
        if ($file.Extension -eq '.xml') { $null = [xml]$body }
        foreach ($m in [regex]::Matches($body,'\.t\("([a-z_]+)"\)')) {
            Assert-LoopDeck ($m.Groups[1].Value -in $keys) "Unknown translation $m"
        }
    }
    $yml = Read-LoopDeck 'ios/project.yml'
    Assert-LoopDeck ([regex]::Matches($yml,'TARGETED_DEVICE_FAMILY: "1"').Count -eq 2 -and
        $yml -match '(?m)^    TARGETED_DEVICE_FAMILY: "1"' -and $yml -match '(?m)^        TARGETED_DEVICE_FAMILY: "1"') 'Project and target device family'
    $info = Read-LoopDeck "$ios/Info.plist"
    $privacy = Read-LoopDeck "$ios/PrivacyInfo.xcprivacy"
    $null = [xml]$info
    $null = [xml]$privacy
    Assert-LoopDeck ($privacy.Contains('CA92.1') -and $privacy.Contains('NSPrivacyTracking</key><false/>') -and $info.Contains('UIBackgroundModes</key><array><string>audio')) 'Missing background mode or privacy reason'
    $gradle = Read-LoopDeck 'android/app/build.gradle.kts'
    foreach ($part in '8.9.2','2.1.20','compileSdk = 36','targetSdk = 36','minSdk = 26','fragment-ktx:1.8.6','src/permissions.xml','com.lauraco.loopdeck') {
        Assert-LoopDeck ($gradle.Contains($part)) "Missing Android config $part"
    }
    $manifest = Read-LoopDeck "$main/AndroidManifest.xml"
    Assert-LoopDeck ($manifest.Contains('com.android.vending.BILLING') -and [regex]::Matches($manifest,'<uses-permission').Count -eq 1) 'BILLING manifest'
    $strip = Read-LoopDeck 'android/app/src/permissions.xml'
    foreach ($perm in 'INTERNET','ACCESS_NETWORK_STATE','DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION') {
        Assert-LoopDeck ($strip.Contains($perm+'" tools:node="remove"')) "Missing permission removal $perm"
    }
    Assert-LoopDeck ((Read-LoopDeck "$ios/Panels.swift").Contains('displayPrice') -and (Read-LoopDeck "$java/Panels.kt").Contains('formattedPrice')) 'Missing live price'
    foreach ($store in "$ios/Store.swift","$java/Store.kt") {
        $body = Read-LoopDeck $store
        Assert-LoopDeck ($body.Contains('com.lauraco.loopdeck.pro_unlock') -and $body.Contains('https://256btc.com/privacy/')) 'Store configuration'
    }
    foreach ($workflow in $ci,$flight) {
        $body = Read-LoopDeck $workflow
        foreach ($item in 'noobclaw/laura_12_18','app/loopdeck','workflow_dispatch:','UIDeviceFamily','loopdeck_brand','AppIcon') {
            Assert-LoopDeck ($body.Contains($item)) "Missing gate $item"
        }
        Assert-LoopDeck ($body -notmatch 'kvm|emulator-runner|ductspec') "Unexpected workflow $workflow"
    }
    Assert-LoopDeck ((Read-LoopDeck $ci).Contains('push:') -and !(Read-LoopDeck $flight).Contains('push:')) 'Workflow triggers'
    Write-Output "PASS $($required.Count) required files, icon copies and 10 launcher sizes/shapes, root icon absent"
    Write-Output "PASS 10 locales x $($keys.Count) keys identical across platforms, live prices, zero literal prices"
    Write-Output 'PASS iPhone project + target, no badge helper, privacy, background audio, Android configuration and workflow source gates'
} finally { Pop-Location }
