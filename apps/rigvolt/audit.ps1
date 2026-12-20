# Static checks only. Run with PowerShell from any directory.
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$ios = "$root/ios/RigVolt"
$src = "$root/android/app/src"
$main = "$src/main"
$code = "$main/java/com/lauraco/rigvolt"
$assets = "$ios/Assets.xcassets"
$id = 'com.lauraco.rigvolt'
function Assert-RigVolt($condition,$message) { if (!$condition) { throw "RigVolt audit failed - $message" } }
function Read-RigVolt($file) { Get-Content -LiteralPath $file -Raw -Encoding UTF8 }
function Read-AppleStrings($file) {
    $map = @{}
    foreach ($line in Get-Content -LiteralPath $file -Encoding UTF8) {
        Assert-RigVolt ($line -cmatch '^"([A-Za-z_0-9]+)" = "([^"]+)";$') "$file invalid line $line"
        $map.Add($Matches[1],$Matches[2])
    }
    return $map
}
function Test-RigPng($path,$size) {
    $bytes = [IO.File]::ReadAllBytes($path)
    Assert-RigVolt ($bytes[0] -eq 137 -and $bytes[1] -eq 80 -and ($bytes[18]*256+$bytes[19]) -eq $size -and ($bytes[22]*256+$bytes[23]) -eq $size) "$path dimensions"
}
$xmlFiles = @(Get-ChildItem $src,$ios -File -Recurse | Where-Object { $_.Extension -in '.xml','.plist','.xcprivacy' })
foreach ($file in $xmlFiles) {
    $xml = New-Object System.Xml.XmlDocument
    $xml.XmlResolver = $null
    $xml.Load($file.FullName)
    if ($file.Extension -ne '.xml') {
        Assert-RigVolt ($null -ne $xml.SelectSingleNode('/plist/dict')) $file.Name
        foreach ($dict in $xml.SelectNodes('//dict')) {
            Assert-RigVolt ($dict.SelectNodes('key').Count * 2 -eq $dict.ChildNodes.Count) "$file plist pairs"
        }
    }
}
$json = @(Get-ChildItem $assets -Recurse -Filter '*.json')
Assert-RigVolt ($json.Count -ge 3) 'asset catalog'
foreach ($file in $json) {
    $catalog = (Read-RigVolt $file.FullName) | ConvertFrom-Json
    Assert-RigVolt ($catalog.info.version -eq 1) "$file catalog"
    foreach ($entry in $catalog.images) {
        if ($entry.filename) { Assert-RigVolt (Test-Path -LiteralPath (Join-Path $file.DirectoryName $entry.filename)) $file.Name }
    }
}
Write-Output "PASS $($xmlFiles.Count) XML/plist files and $($json.Count) catalog JSON files"
$langs = @('en','zh-Hans','zh-Hant','es','de','fr','ja','ko','pt','it')
$suffix = @('','-zh-rCN','-zh-rTW','-es','-de','-fr','-ja','-ko','-pt','-it')
$baseline = Read-AppleStrings "$ios/en.lproj/Localizable.strings"
$privacy = Read-RigVolt "$root/privacy/index.html"
$lookup = Read-RigVolt "$code/Strings.kt"
Assert-RigVolt ($baseline.Count -eq 80) 'unexpected baseline'
Assert-RigVolt (@(Get-ChildItem $ios -Directory -Filter '*.lproj').Count -eq 10) 'iOS locale count'
Assert-RigVolt (@(Get-ChildItem "$main/res" -Directory -Filter 'values*').Count -eq 10) 'Android locale count'
for ($i=0; $i -lt $langs.Length; $i++) {
    $lang = $langs[$i]
    $map = Read-AppleStrings "$ios/$lang.lproj/Localizable.strings"
    $info = Read-AppleStrings "$ios/$lang.lproj/InfoPlist.strings"
    Assert-RigVolt ($info.Count -eq 2 -and $info.CFBundleDisplayName -ceq 'RigVolt' -and $info.CFBundleName -ceq 'RigVolt') "$lang InfoPlist"
    $strings = [xml](Read-RigVolt "$main/res/values$($suffix[$i])/strings.xml")
    $keys = @{}
    foreach ($node in $strings.resources.string) { $keys.Add($node.name,$node.InnerText) }
    Assert-RigVolt ($map.Count -eq $baseline.Count -and $keys.Count -eq $map.Count) "$lang count"
    foreach ($key in $baseline.Keys) {
        Assert-RigVolt (($map.Keys -ccontains $key) -and ($keys.Keys -ccontains $key) -and $map[$key] -ceq $keys[$key]) "$lang/$key"
        Assert-RigVolt ($lookup.Contains('"' + $key + '" to R.string.' + $key)) "resource binding $key"
    }
    Assert-RigVolt ($privacy.Contains('<section id="' + $lang + '" lang="' + $lang + '">')) "$lang privacy"
}
Write-Output "PASS 10 languages x $($baseline.Count) matching keys and values, InfoPlist strings and privacy sections"
$swift = (Get-Content -Path "$ios/*.swift" -Encoding UTF8) -join [Environment]::NewLine
$kotlin = (Get-Content -Path "$code/*.kt" -Encoding UTF8) -join [Environment]::NewLine
foreach ($m in [regex]::Matches($swift + $kotlin,'\bt\("([a-z_0-9]+)"\)')) {
    Assert-RigVolt ($baseline.Keys -ccontains $m.Groups[1].Value) $m.Value
}
Assert-RigVolt ($swift -cnotmatch '\b(func|let|var)\s+badge\b') 'Swift badge helper'
foreach ($m in [regex]::Matches($swift,'\bImage\("([^"]+)"')) {
    Assert-RigVolt (Test-Path "$assets/$($m.Groups[1].Value).imageset/Contents.json") $m.Value
}
Assert-RigVolt ($swift.Contains('Image("rigvolt_brand")') -and (Read-RigVolt "$root/ios/RigVoltTests/RigVoltTests.swift").Contains('XCTAssertNotNil(UIImage(named: "rigvolt_brand"))')) 'brand test'
Test-RigPng "$assets/AppIcon.appiconset/AppIcon-1024.png" 1024
Test-RigPng "$assets/rigvolt_brand.imageset/brand.png" 1024
Test-RigPng "$main/res/drawable-nodpi/brand.png" 1024
$sizes = @{mdpi=48;hdpi=72;xhdpi=96;xxhdpi=144;xxxhdpi=192}
foreach ($density in $sizes.Keys) {
    foreach ($icon in 'ic_launcher','ic_launcher_round') {
        Test-RigPng "$main/res/mipmap-$density/$icon.png" $sizes[$density]
    }
}
foreach ($font in 'inter500.ttf','inter700.ttf') {
    Assert-RigVolt ((Get-FileHash "$ios/$font").Hash -eq (Get-FileHash "$main/res/font/$font").Hash) $font
}
Write-Output 'PASS brand references, 13 PNG dimensions, fonts and Swift helper naming'
$manifest = [xml](Read-RigVolt "$main/AndroidManifest.xml")
$grants = $manifest.SelectNodes('/manifest/*[starts-with(name(),"uses-permission")]')
Assert-RigVolt ($grants.Count -eq 1 -and $grants[0].GetAttribute('name','http://schemas.android.com/apk/res/android') -ceq 'com.android.vending.BILLING') 'manifest grants'
$overlay = [xml](Read-RigVolt "$src/permissions.xml")
foreach ($grant in $overlay.manifest.ChildNodes) {
    Assert-RigVolt ($grant.GetAttribute('node','http://schemas.android.com/tools') -eq 'remove') 'overlay grants'
}
$gradle = Read-RigVolt "$root/android/app/build.gradle.kts"
foreach ($v in 'compileSdk = 36','targetSdk = 36','minSdk = 26','applicationId = "com.lauraco.rigvolt"','billing:7.','fragment-ktx:1.8.6','src/permissions.xml','enableSplit = false') {
    Assert-RigVolt ($gradle.Contains($v)) $v
}
foreach ($p in 'gradlew','gradlew.bat','gradle/wrapper/gradle-wrapper.properties','gradle/wrapper/gradle-wrapper.jar') {
    Assert-RigVolt (Test-Path "$root/android/$p") $p
}
Assert-RigVolt ($kotlin -match 'val doc = PdfDocument\(\)\s*try \{' -and $kotlin.Contains('finally { doc.close() }')) 'PDF cleanup'
foreach ($source in $swift,$kotlin) {
    Assert-RigVolt ($source.Contains($id+'.pro_unlock') -and $source.Contains('https://256btc.com/privacy/rigvolt/?lang=')) 'product and privacy URL'
}
Write-Output 'PASS BILLING-only source manifest, removal overlay, wrapper, SDKs, SKU and PDF cleanup'
$project = Read-RigVolt "$root/ios/project.yml"
foreach ($token in 'TARGETED_DEVICE_FAMILY: "1"','iOS: "16.0"','PRODUCT_BUNDLE_IDENTIFIER: com.lauraco.rigvolt','RigVoltTests','AppIcon') {
    Assert-RigVolt ($project.Contains($token)) $token
}
foreach ($job in 'ci','testflight') {
    $flow = Read-RigVolt "$root/../../.github/workflows/rigvolt-$job.yml"
    foreach ($token in 'noobclaw/laura_12_18','refs/heads/app/rigvolt',$id,'xcrun assetutil','rigvolt_brand','xcodegen generate','RigVolt.xcodeproj') {
        Assert-RigVolt ($flow.Contains($token)) "$job $token"
    }
    Assert-RigVolt ($flow -notmatch 'bendsheet') "$job template residue"
    if ($job -eq 'ci') {
        Assert-RigVolt ($flow.Contains('branches: [app/rigvolt]') -and $flow.Contains('apps/rigvolt/**')) 'CI branch and paths'
        Assert-RigVolt ($flow.Contains('aapt" dump permissions') -and $flow.Contains('test "$perms" = "uses-permission: name=''com.android.vending.BILLING''"') -and $flow.Contains(':app:testDebugUnitTest')) 'APK permission gate and JUnit'
    } else {
        Assert-RigVolt ($flow.Contains('workflow_dispatch:') -and $flow -notmatch '(?m)^\s*push:') 'manual TestFlight trigger'
        Assert-RigVolt ($flow.Contains('if: ${{ inputs.upload }}') -and $flow.Contains('xcrun altool --upload-app')) 'TestFlight upload'
    }
}
Write-Output 'PASS XcodeGen settings and both workflow targets, paths, assets and package gates'
function Read-CableRows($file) {
    foreach ($match in [regex]::Matches((Read-RigVolt $file),'Cable\("([^"]+)", ([0-9.]+), ([0-9]+), ([0-9]+)\)')) {
        [pscustomobject]@{
            AWG = $match.Groups[1].Value
            Area = [double]$match.Groups[2].Value
            Marine = [int]$match.Groups[3].Value
            Auto = [int]$match.Groups[4].Value
        }
    }
}
$appleTable = @(Read-CableRows "$ios/Engine.swift")
$playTable = @(Read-CableRows "$code/Engine.kt")
Assert-RigVolt ($appleTable.Count -eq 13 -and ($appleTable | ConvertTo-Json) -ceq ($playTable | ConvertTo-Json)) 'AWG and ampacity table parity'
$appleFuses = [regex]::Match($swift,'let fuse = \[([\d,]+)\]').Groups[1].Value
$playFuses = [regex]::Match($kotlin,'val fuse = listOf\(([\d,]+)\)').Groups[1].Value
Assert-RigVolt ($appleFuses.Length -gt 0 -and $appleFuses -ceq $playFuses) 'fuse progression'
foreach ($source in $swift,$kotlin) {
    foreach ($expression in 'amps * feet * 2 * 0.3048 * rho / wire.area','0.017241','0.00393','amps * 1.25','0.6,0.8,0.9,1.0','0.5,0.65,0.8,1.0','lithium && temp < 0','schedule.count < 3') {
        $term = if ($source -ceq $kotlin) { $expression.Replace('schedule.count','schedule.size') } else { $expression }
        Assert-RigVolt ($source.Contains($term)) "engineering constant $term"
    }
}
# Independent 20 A, 10 ft one-way hot-copper check against the fixtures in both native suites.
foreach ($v in 12,24,48) {
    $selected = $null
    foreach ($wire in $appleTable) {
        $drop = 20 * 6.096 * 0.017241 * (1 + 85 * 0.00393) / $wire.Area
        if ($wire.Marine -ge 25 -and $drop -le 0.03*$v) { $selected = $wire.AWG; break }
    }
    $expected = @{12='8';24='10';48='14'}
    Assert-RigVolt ($selected -eq $expected[$v]) "reference case $v V"
    $fixture = $drop.ToString('F11',[Globalization.CultureInfo]::InvariantCulture)
    foreach ($file in "$root/ios/RigVoltTests/RigVoltTests.swift","$src/test/java/com/lauraco/rigvolt/EngineTest.kt") {
        Assert-RigVolt ((Read-RigVolt $file).Contains($fixture)) "$file reference voltage drop $fixture"
    }
    Write-Output "PASS $v V reference case, AWG $selected, $fixture V drop"
}
Write-Output 'PASS 13 matching ampacity rows, fuse progression and shared sizing constants'
