# Run from any directory with Windows PowerShell or PowerShell 7 on Windows.
$ErrorActionPreference = 'Stop'
function Assert-DuctSpec($ok,[string]$message) { if (!$ok) { throw $message } }
function Read-DuctText($file) { [IO.File]::ReadAllText((Resolve-Path -LiteralPath $file).Path,[Text.UTF8Encoding]::new($false,$true)) }
function Get-DuctStrings($path) {
    $map = @{}
    foreach ($line in (Read-DuctText $path) -split '\r?\n') {
        if (!$line.Trim()) { continue }
        Assert-DuctSpec ($line -cmatch '^"(\w+)" = "([^"]+)";$') "Strings syntax $path $line"
        Assert-DuctSpec (!$map.ContainsKey($Matches[1])) "Duplicate key in $path"
        $map.Add($Matches[1],$Matches[2])
    }
    return $map
}
function Compare-DuctStrings($base,$other,$name) {
    Assert-DuctSpec ($base.Count -gt 0 -and $base.Count -eq $other.Count) "Key count $name"
    foreach ($key in $base.Keys) {
        Assert-DuctSpec ($other.Keys -ccontains $key -and ![string]::IsNullOrWhiteSpace($other[$key])) "Missing $key in $name"
        $pattern = '%(?:\d+\$)?[-+0-9.]*[a-zA-Z@%]'
        $a = [regex]::Matches($base[$key],$pattern).Value | Sort-Object
        $b = [regex]::Matches($other[$key],$pattern).Value | Sort-Object
        Assert-DuctSpec (($a -join '|') -ceq ($b -join '|')) "Formats $key in $name"
    }
}
function Test-DuctBraces($path) {
    $src = Read-DuctText $path
    # Strip literals and comments, then verify nesting as well as counts.
    $clean = [regex]::Replace($src,'(?s)/\*.*?\*/|"""[^"]*"""|"(?:\\.|[^"\\])*"|''(?:\\.|[^''\\])*''|//[^\n]*','')
    $stack = [Collections.Generic.Stack[char]]::new()
    foreach ($match in [regex]::Matches($clean,'[()\[\]{}]')) {
        $open = '([{'.IndexOf($match.Value)
        if ($open -ge 0) { $stack.Push(')]}'[$open]) }
        else { Assert-DuctSpec ($stack.Count -gt 0 -and $stack.Pop() -ceq $match.Value) "Delimiter mismatch $path" }
    }
    Assert-DuctSpec ($stack.Count -eq 0) "Unclosed delimiter $path"
}

Push-Location $PSScriptRoot
try {
    $ios = 'ios/DuctSpec'
    $main = 'android/app/src/main'
    $res = "$main/res"
    $assets = "$ios/Assets.xcassets"
    $files = Get-ChildItem -File -Recurse ios,android | Where-Object { $_.FullName -notmatch '[\\/](build|\.gradle|[^\\/]+\.xcodeproj)[\\/]' }
    $xmls = @($files | Where-Object Extension -in '.xml','.plist','.xcprivacy')
    $jsons = @($files | Where-Object Extension -eq '.json')
    foreach ($f in $xmls) {
        $xml = [xml](Read-DuctText $f.FullName)
        if ($f.Extension -ne '.xml') {
            Assert-DuctSpec ($xml.plist.dict -and $xml.plist.version -eq '1.0') "Plist root $f"
            foreach ($dict in $xml.SelectNodes('//dict')) {
                $entries = $dict.SelectNodes('*')
                Assert-DuctSpec ($entries.Count%2 -eq 0) "Malformed plist dictionary $f"
                for($i=0;$i -lt $entries.Count;$i+=2) {
                    Assert-DuctSpec ($entries[$i].Name -eq 'key' -and $entries[$i+1].Name -ne 'key') "Invalid plist key $f"
                }
            }
        }
    }
    foreach ($f in $jsons) { $null = (Read-DuctText $f.FullName) | ConvertFrom-Json }
    $code = @($files | Where-Object Extension -in '.swift','.kt','.kts')
    foreach ($f in $code) { Test-DuctBraces $f.FullName }
    Write-Output "PASS $($xmls.Count) XML/plist/privacy files, $($jsons.Count) JSON files, $($code.Count) balanced Swift/Kotlin/KTS files"

    $swift = ($code | Where-Object Extension -eq '.swift' | ForEach-Object { Read-DuctText $_.FullName }) -join [Environment]::NewLine
    $kotlin = ($code | Where-Object Extension -eq '.kt' | ForEach-Object { Read-DuctText $_.FullName }) -join [Environment]::NewLine
    Assert-DuctSpec ($swift -cnotmatch '\bbadge\s*\(' -and $swift.Contains('struct DuctStatusPill')) 'Forbidden helper'
    Assert-DuctSpec ($swift.Contains('XCTAssertNotNil(UIImage(named: "ductspec_brand"))')) 'Asset test'
    foreach ($image in [regex]::Matches($swift,'Image\(\s*"([^"]+)"')) {
        Assert-DuctSpec (Test-Path "$assets/$($image.Groups[1].Value).imageset/Contents.json") 'Missing image set'
    }
    Add-Type -AssemblyName System.Drawing
    foreach ($set in 'AppIcon.appiconset','ductspec_brand.imageset') {
        $meta = Read-DuctText "$assets/$set/Contents.json" | ConvertFrom-Json
        foreach ($image in $meta.images) {
            $path = (Resolve-Path "$assets/$set/$($image.filename)").Path
            $png = [Drawing.Image]::FromFile($path)
            try { Assert-DuctSpec ($png.Width -eq 1024 -and $png.Height -eq 1024 -and [IO.File]::ReadAllBytes($path)[25] -eq 2) "1024 RGB $path" }
            finally { $png.Dispose() }
        }
    }
    Assert-DuctSpec ((Get-FileHash "$assets/AppIcon.appiconset/icon.png").Hash -eq (Get-FileHash "$assets/ductspec_brand.imageset/brand.png").Hash) 'Icon parity'
    foreach ($pair in @{mdpi=48;hdpi=72;xhdpi=96;xxhdpi=144;xxxhdpi=192}.GetEnumerator()) {
        $png = [Drawing.Image]::FromFile((Resolve-Path "$res/mipmap-$($pair.Key)/ic_launcher.png").Path)
        try { Assert-DuctSpec ($png.Width -eq $pair.Value -and $png.Height -eq $pair.Value) 'Mipmap dimensions' }
        finally { $png.Dispose() }
    }
    foreach ($font in 'inter500.ttf','inter700.ttf') {
        Assert-DuctSpec ((Get-FileHash "$ios/$font").Hash -eq (Get-FileHash "$res/font/$font").Hash) "Font parity $font"
    }
    Write-Output 'PASS asset catalog, 5 mipmaps, fonts, SwiftUI image references and helper naming'

    $langs = 'en','zh-Hans','zh-Hant','ja','ko','de','fr','es','pt-BR','it'
    $suffix = '','-b+zh+Hans','-b+zh+Hant','-ja','-ko','-de','-fr','-es','-pt-rBR','-it'
    $base = Get-DuctStrings "$ios/en.lproj/Localizable.strings"
    $info = Get-DuctStrings "$ios/en.lproj/InfoPlist.strings"
    $privacy = Read-DuctText 'privacy/index.html'
    for ($i=0;$i -lt 10;$i++) {
        $lang = $langs[$i]
        $apple = Get-DuctStrings "$ios/$lang.lproj/Localizable.strings"
        Compare-DuctStrings $base $apple $lang
        Compare-DuctStrings $info (Get-DuctStrings "$ios/$lang.lproj/InfoPlist.strings") $lang
        $xml = [xml](Read-DuctText "$res/values$($suffix[$i])/strings.xml")
        $android = @{}
        foreach ($entry in $xml.resources.string) { $android.Add($entry.name,$entry.InnerText) }
        Compare-DuctStrings $base $android $lang
        foreach ($k in $base.Keys) {
            Assert-DuctSpec ($android[$k] -ceq $apple[$k]) "Translation mismatch $lang $k"
            Assert-DuctSpec ($kotlin.Contains('R.string.'+$k+',')) "Missing Android ID $k"
        }
        Assert-DuctSpec ($privacy.Contains('<article lang="'+$lang+'"') -and $privacy.Contains('<option value="'+$lang+'"')) "Policy $lang"
    }
    Assert-DuctSpec ($privacy.Contains('navigator.languages') -and $privacy.Contains('searchParams.get("lang")')) 'Language detection'
    foreach ($match in [regex]::Matches($swift+$kotlin,'\b(?:t|Field|Entry|notifyUser)\("(\w+)"')) {
        Assert-DuctSpec $base.ContainsKey($match.Groups[1].Value) "Unknown string $match"
    }
    Write-Output "PASS 10 locales, $($base.Count) keys per platform, InfoPlist keys, nonempty values, format parity, policy switcher"

    $manifest = [xml](Read-DuctText "$main/AndroidManifest.xml")
    $uses = $manifest.SelectNodes('//*[starts-with(name(),"uses-permission")]')
    $ns = 'http://schemas.android.com/apk/res/android'
    Assert-DuctSpec ($uses.Count -eq 1 -and $uses[0].GetAttribute('name',$ns) -ceq 'com.android.vending.BILLING') 'Manifest permissions'
    $overlay = [xml](Read-DuctText 'android/app/src/permissions.xml')
    foreach ($n in $overlay.SelectNodes('/manifest/*')) {
        Assert-DuctSpec ($n.GetAttribute('node','http://schemas.android.com/tools') -eq 'remove') 'Overlay may only remove grants'
    }
    $build = Read-DuctText 'android/app/build.gradle.kts'
    foreach ($term in 'compileSdk = 36','targetSdk = 36','minSdk = 26','applicationId = "com.lauraco.ductspec"','billing:7.','fragment-ktx:1.8.6') {
        Assert-DuctSpec $build.Contains($term) "Gradle $term"
    }
    Assert-DuctSpec ($kotlin -match '(?s)val doc = PdfDocument\(\)\s*try\s*\{.*?\}\s*finally\s*\{\s*doc.close\(\)\s*\}') 'PDF close'
    foreach ($src in $swift,$kotlin) {
        Assert-DuctSpec ($src.Contains('com.lauraco.ductspec.pro_unlock') -and !$src.Contains('19.99') -and $src.Contains('https://256btc.com/privacy/ductspec/?lang=')) 'Store configuration'
    }
    Write-Output 'PASS BILLING-only source manifest, removal overlay, SDK/dependencies, PDF finally and store settings'

    $tf = Read-DuctText '../../.github/workflows/ductspec-testflight.yml'
    $ci = Read-DuctText '../../.github/workflows/ductspec-ci.yml'
    foreach ($workflow in $tf,$ci) {
        foreach ($term in 'noobclaw/laura_12_18','refs/heads/app/ductspec','com.lauraco.ductspec') {
            Assert-DuctSpec $workflow.Contains($term) "Workflow $term"
        }
        Assert-DuctSpec ($workflow -notmatch 'bendsheet|com\.laura\.|noobclaw/laura[''"]') 'Stale reference'
    }
    Assert-DuctSpec ($ci.Contains('branches: [app/ductspec]') -and $ci.Contains('apps/ductspec/**')) 'CI push filters'
    Assert-DuctSpec ($tf -cmatch '(?m)^on:\r?\n  workflow_dispatch:\r?$' -and $tf -cnotmatch '(?m)^  (?!workflow_dispatch:)\w+:.*\r?\n(?=[\s\S]*^permissions:)') 'Manual-only TestFlight'
    Assert-DuctSpec ($tf.Contains('if: ${{ inputs.upload }}')) 'TestFlight upload input'
    Assert-DuctSpec ($ci.Contains('xcrun assetutil --info') -and $ci.Contains('grep -q ductspec_brand')) 'CI asset gate'
    Assert-DuctSpec ($tf.Contains('xcrun assetutil --info') -and $tf.Contains('ductspec_brand') -and $tf.Contains('en zh-Hant zh-Hans ja ko de fr es pt-BR it')) 'Archive gate'
    Assert-DuctSpec ($ci.Contains('aapt" dump permissions') -and $ci.Contains('com.android.vending.BILLING') -and $ci.Contains('ElementTree.parse')) 'Permission gate'
    Write-Output 'PASS CI and TestFlight repository, branch, paths, bundle, permissions, asset and locale gates'

    Assert-DuctSpec ((Get-FileHash "$ios/pt.csv").Hash -eq (Get-FileHash "$main/assets/pt.csv").Hash) 'PT parity'
    $rows = Import-Csv "$ios/pt.csv"
    $groups = $rows | Group-Object fluid
    Assert-DuctSpec ($groups.Count -eq 7) 'Fluid count'
    foreach ($g in $groups) {
        $last = $null
        foreach ($row in $g.Group) {
            Assert-DuctSpec ([double]$row.bubble_psig -ge [double]$row.dew_psig) 'Reversed phases'
            if ($last) {
                foreach ($column in 'F','bubble_psig','dew_psig') {
                    Assert-DuctSpec ([double]$row.$column -gt [double]$last.$column) "Non-monotone $column"
                }
            }
            $last = $row
        }
    }
    function Get-DuctTemp($fluid,$psi,$phase) {
        $before = $null
        foreach ($row in $rows) {
            if ($row.fluid -ne $fluid) { continue }
            if ([double]$row.$phase -ge $psi -and $before) {
                $f = ($psi-[double]$before.$phase)/([double]$row.$phase-[double]$before.$phase)
                return [double]$before.F + $f*([double]$row.F-[double]$before.F)
            }
            $before = $row
        }
        throw 'No bracket'
    }
    foreach ($sample in @('R-454B',118,42.089,44.756),@('R-407C',70,33.548,44.537),@('R-410A',118,39.652,39.842),@('R-32',120.95,40,40)) {
        $b = Get-DuctTemp $sample[0] $sample[1] 'bubble_psig'
        $d = Get-DuctTemp $sample[0] $sample[1] 'dew_psig'
        Assert-DuctSpec ([math]::Abs($b-$sample[2]) -lt 0.01 -and [math]::Abs($d-$sample[3]) -lt 0.01) "PT anchor $sample"
    }
    $de = 1.30*[math]::Pow(200,0.625)/[math]::Pow(30,0.25)
    Assert-DuctSpec ([math]::Abs($de-15.23375) -lt 0.0001) 'Huebscher'
    Write-Output "PASS $($rows.Count) identical PT rows, 7 monotone fluids, phase order, interpolated anchors and Huebscher reference"
} finally { Pop-Location }
