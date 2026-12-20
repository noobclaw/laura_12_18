$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
function Assert-RoofCheck([bool]$Condition,[string]$Description) {
    if (-not $Condition) { throw "Failed check - $Description" }
}
function Read-RoofFile([string]$Path) {
    return [IO.File]::ReadAllText((Resolve-Path -LiteralPath $Path).Path,[Text.UTF8Encoding]::new($false,$true))
}
function Read-RoofXml([string]$Path) {
    $doc = [System.Xml.XmlDocument]::new()
    $doc.XmlResolver = $null
    $doc.LoadXml((Read-RoofFile $Path))
    return $doc
}
function Get-RoofKeys([string]$Path) {
    $lines = @(Get-Content -LiteralPath $Path -Encoding UTF8 | Where-Object { $_.Trim() })
    $keys = foreach ($line in $lines) {
        Assert-RoofCheck ($line -cmatch '^"(\w+)" = "([^"]+)";$') $Path
        $Matches[1]
    }
    return ($keys | Sort-Object -CaseSensitive) -join ','
}
function Assert-RoofText([string]$Path,[string[]]$Tokens) {
    $s = Read-RoofFile $Path
    foreach ($token in $Tokens) { Assert-RoofCheck ($s.Contains($token)) "$Path missing $token" }
}
Push-Location $PSScriptRoot
try {
    $i = 'ios/RoofSeam'
    $m = 'android/app/src/main'
    $k = "$m/java/com/lauraco/roofseam"
    $c = "$i/Assets.xcassets"
    $wf = '../../.github/workflows/roofseam'
    $files = @(Get-ChildItem ios,android,privacy -Recurse -File | Where-Object { $_.FullName -notmatch '[\\/](build|\.gradle|DerivedData)[\\/]' })
    $xmls = @($files | Where-Object { $_.Extension -in '.xml','.plist','.xcprivacy' })
    foreach ($file in $xmls) {
        $doc = Read-RoofXml $file.FullName
        if ($file.Extension -ne '.xml') {
            Assert-RoofCheck ($null -ne $doc.SelectSingleNode('/plist/dict')) $file.Name
            foreach ($dict in $doc.SelectNodes('//dict')) {
                $children = $dict.SelectNodes('*')
                Assert-RoofCheck ($children.Count % 2 -eq 0) $file.Name
                for ($n=0; $n -lt $children.Count; $n+=2) { Assert-RoofCheck ($children[$n].Name -eq 'key') $file.Name }
            }
        }
    }
    $jsons = @($files | Where-Object { $_.Extension -eq '.json' })
    foreach ($file in $jsons) {
        $data = Read-RoofFile $file.FullName | ConvertFrom-Json
        if ($data.PSObject.Properties['images']) {
            foreach ($img in $data.images) { Assert-RoofCheck (Test-Path (Join-Path $file.DirectoryName $img.filename)) $img.filename }
        }
    }
    Write-Output "PASS $($xmls.Count) XML/plist/privacy files and $($jsons.Count) JSON files"
    $langs = 'en','zh-Hans','zh-Hant','es','de','fr','ja','ko','pt','it'
    $dirs = 'values','values-zh-rCN','values-zh-rTW','values-es','values-de','values-fr','values-ja','values-ko','values-pt','values-it'
    $keys = Get-RoofKeys "$i/en.lproj/Localizable.strings"
    $words = Read-RoofFile "$k/Strings.kt"
    $maps = @([regex]::Matches($words,'"(\w+)" to R\.string\.\1,') | ForEach-Object { $_.Groups[1].Value })
    Assert-RoofCheck (($maps.Count -eq 93) -and (($maps | Sort-Object -Unique) -join ',') -ceq $keys) 'Android resource map'
    Assert-RoofCheck (@(Get-ChildItem "$i/*.lproj" -Directory).Count -eq 10) 'lproj count'
    Assert-RoofCheck (@(Get-ChildItem "$m/res/values*/strings.xml").Count -eq 10) 'values count'
    foreach ($n in 0..9) {
        $lang = $langs[$n]
        $loc = "$i/$lang.lproj"
        Assert-RoofCheck ((Get-RoofKeys "$loc/Localizable.strings") -ceq $keys) $loc
        Assert-RoofCheck ((Get-RoofKeys "$loc/InfoPlist.strings") -ceq 'CFBundleDisplayName,CFBundleName') $loc
        $translations = @{}
        foreach ($pair in [regex]::Matches((Read-RoofFile "$loc/Localizable.strings"),'"(\w+)" = "([^"]+)";')) {
            $translations[$pair.Groups[1].Value] = $pair.Groups[2].Value
        }
        $strings = (Read-RoofXml "$m/res/$($dirs[$n])/strings.xml").SelectNodes('/resources/string')
        $names = foreach ($node in $strings) {
            $name = $node.GetAttribute('name')
            Assert-RoofCheck ($node.InnerText.Length -gt 0) "$lang $name"
            Assert-RoofCheck ($node.InnerText -ceq $translations[$name]) "$lang $name platform text mismatch"
            $name
        }
        Assert-RoofCheck ((($names | Sort-Object) -join ',') -ceq $keys) $lang
        Assert-RoofText 'privacy/index.html' @("<section lang=""$lang"">","<option value=""$lang"">")
    }
    Write-Output 'PASS 93 keys x 10 locales on each platform, InfoPlist strings and policy sections'
    $swift = (Get-ChildItem "$i/*.swift" | ForEach-Object { Read-RoofFile $_.FullName }) -join "\n"
    $kotlin = (Get-ChildItem "$k/*.kt" | ForEach-Object { Read-RoofFile $_.FullName }) -join "\n"
    foreach ($match in [regex]::Matches($swift+$kotlin,'\bt\("(\w+)"\)')) {
        Assert-RoofCheck ($maps -ccontains $match.Groups[1].Value) $match.Value
    }
    Assert-RoofCheck ($swift -cnotmatch '\bfunc\s+badge\b') 'forbidden Swift helper'
    foreach ($match in [regex]::Matches($swift,'\bImage\("([^"]+)"\)')) {
        Assert-RoofCheck (Test-Path "$c/$($match.Groups[1].Value).imageset/Contents.json") $match.Value
    }
    Assert-RoofText 'ios/RoofSeamTests/RoofSeamTests.swift' @('XCTAssertNotNil(UIImage(named: "roofseam_brand"))')
    $appIcon = "$c/AppIcon.appiconset/AppIcon-1024.png"
    $hash = (Get-FileHash $appIcon).Hash
    foreach ($copy in "$c/roofseam_brand.imageset/brand.png","$m/res/drawable-nodpi/brand.png") {
        Assert-RoofCheck ((Get-FileHash $copy).Hash -eq $hash) $copy
    }
    $dimensions = @{'mdpi'=48;'hdpi'=72;'xhdpi'=96;'xxhdpi'=144;'xxxhdpi'=192}
    foreach ($png in $files | Where-Object { $_.Extension -eq '.png' }) {
        $size = 1024
        if ($png.Directory.Name -match '^mipmap-(.+)$') { $size = $dimensions[$Matches[1]] }
        $bytes = [IO.File]::ReadAllBytes($png.FullName)
        foreach ($offset in 16,20) {
            Assert-RoofCheck ([Net.IPAddress]::NetworkToHostOrder([BitConverter]::ToInt32($bytes,$offset)) -eq $size) $png.FullName
        }
        if ($size -eq 1024) { Assert-RoofCheck ($bytes[25] -eq 2) 'RGB icon without alpha' }
    }
    Assert-RoofCheck (@(Get-ChildItem "$m/res/mipmap-*/*.png").Count -eq 10) 'mipmap icon count'
    foreach ($f in 'inter500.ttf','inter700.ttf') {
        Assert-RoofCheck ((Get-FileHash "$i/$f").Hash -eq (Get-FileHash "$m/res/font/$f").Hash) $f
    }
    Write-Output 'PASS image references, RGB 1024 icon, brand copies, mipmap sizes, fonts and Swift helper rule'
    foreach ($item in 'gradlew','gradlew.bat','gradle/wrapper/gradle-wrapper.jar','gradle/wrapper/gradle-wrapper.properties') {
        Assert-RoofCheck ((Get-Item "android/$item").Length -gt 0) $item
    }
    Assert-RoofText 'android/gradle/wrapper/gradle-wrapper.properties' @('distributionSha256Sum=', 'gradle-8.11.1-bin.zip')
    Write-Output 'PASS Gradle wrapper files and distribution pin'
    $billing = 'com.android.vending.BILLING'
    $bundle = 'com.lauraco.roofseam'
    $manifest = Read-RoofXml "$m/AndroidManifest.xml"
    $grants = $manifest.SelectNodes('/manifest/*[starts-with(name(),"uses-permission") or name()="permission"]')
    Assert-RoofCheck ($grants.Count -eq 1 -and $grants[0].GetAttribute('android:name') -eq $billing) 'BILLING-only source manifest'
    foreach ($element in (Read-RoofXml 'android/app/src/permissions.xml').SelectNodes('/manifest/*')) {
        Assert-RoofCheck ($element.GetAttribute('tools:node') -eq 'remove') 'overlay removal'
    }
    Assert-RoofText 'android/app/build.gradle.kts' @('compileSdk = 36','targetSdk = 36','minSdk = 26','billing:7.','androidx.fragment:fragment-ktx:1.8.6',"applicationId = ""$bundle""",'enableSplit = false','src/permissions.xml')
    Assert-RoofText 'ios/project.yml' @("PRODUCT_BUNDLE_IDENTIFIER: $bundle",'TARGETED_DEVICE_FAMILY: "1"','iOS: "16.0"','RoofSeamTests','RoofSeam/Info.plist')
    foreach ($src in $swift,$kotlin) {
        Assert-RoofCheck ($src.Contains("$bundle.pro_unlock") -and $src.Contains('https://256btc.com/privacy/roofseam/?lang=')) 'SKU and privacy URL'
    }
    Assert-RoofCheck ($kotlin -match 'PdfDocument\(\)\s+try\s*\{[\s\S]*?finally\s*\{\s*doc.close\(\)\s*\}') 'PDF finally'
    Write-Output 'PASS BILLING-only source grants, removal overlay, SDKs, SKU, URL, PDF cleanup and XcodeGen settings'
    foreach ($suffix in 'ci','testflight') {
        $file = "$wf-$suffix.yml"
        Assert-RoofText $file @('noobclaw/laura_12_18','refs/heads/app/roofseam',$bundle,'xcrun assetutil --info','roofseam_brand','RoofSeam.xcodeproj')
        Assert-RoofCheck ((Read-RoofFile $file) -notmatch 'bendsheet') $file
    }
    Assert-RoofText "$wf-ci.yml" @('aapt" dump permissions',$billing,':app:testDebugUnitTest','CODE_SIGNING_ALLOWED=NO test')
    Assert-RoofText "$wf-ci.yml" @('branches: [app/roofseam]','apps/roofseam/**','roofseam-ci.yml')
    Assert-RoofText "$wf-testflight.yml" @('xcrun altool','--upload-app','app-store-connect','if: ${{ inputs.upload }}')
    $testflight = Read-RoofFile "$wf-testflight.yml"
    Assert-RoofCheck ($testflight -match '(?m)^on:\r?\n  workflow_dispatch:' -and $testflight -notmatch '(?m)^  push:') 'manual TestFlight trigger'
    Write-Output 'PASS branch, repository, paths, bundle, CI test, permission, asset and TestFlight workflow checks'
} finally {
    Pop-Location
}
