$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$ios = "$PSScriptRoot/ios/CueWeave"
$main = "$PSScriptRoot/android/app/src/main"
$res = "$main/res"
function Assert-CueWeave([bool]$Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
}
function Read-AppleKeys([string]$Path) {
    $lines = @(Get-Content -LiteralPath $Path -Encoding UTF8 | Where-Object { $_.Trim() })
    $keys = foreach ($line in $lines) {
        Assert-CueWeave ($line -match '^"([A-Za-z0-9_]+)" = "([^"]+)";$') "Invalid entry in $Path $line"
        $Matches[1]
    }
    Assert-CueWeave (($keys | Sort-Object -Unique).Count -eq $lines.Count) "Duplicate key in $Path"
    $keys | Sort-Object
}
function Assert-EqualKeys($Expected,$Found,[string]$Name) {
    $diff = @(Compare-Object -ReferenceObject $Expected -DifferenceObject $Found -CaseSensitive)
    Assert-CueWeave ($diff.Count -eq 0) "Key mismatch $Name $($diff | Out-String)"
}
function Assert-Icon([string]$Path,[int]$Side) {
    $data = [IO.File]::ReadAllBytes($Path)
    Assert-CueWeave ($data.Length -gt 100 -and $data[0] -eq 137 -and $data[1] -eq 80) "Not a PNG $Path"
    foreach ($offset in 16,20) {
        $dimension = [int]$data[$offset+2]*256 + $data[$offset+3]
        Assert-CueWeave ($dimension -eq $Side) "Invalid dimensions $Path"
    }
    Assert-CueWeave ($data[25] -eq 2) "Expected opaque RGB $Path"
}
$codes = 'en','zh-Hant','zh-Hans','ja','ko','de','fr','es','pt-BR','it'
$dirs = 'values','values-b+zh+Hant','values-b+zh+Hans','values-ja','values-ko','values-de','values-fr','values-es','values-pt-rBR','values-it'
$base = @(Read-AppleKeys "$ios/en.lproj/Localizable.strings")
$info = @(Read-AppleKeys "$ios/en.lproj/InfoPlist.strings")
Assert-CueWeave ($base.Count -ge 70 -and $info.Count -ge 4) 'Missing baseline keys'
foreach ($i in 0..9) {
    $lang = $codes[$i]
    Assert-EqualKeys $base @(Read-AppleKeys "$ios/$lang.lproj/Localizable.strings") "iOS $lang"
    Assert-EqualKeys $info @(Read-AppleKeys "$ios/$lang.lproj/InfoPlist.strings") "InfoPlist $lang"
    [xml]$xml = Get-Content -Raw -Encoding UTF8 -LiteralPath "$res/$($dirs[$i])/strings.xml"
    $keys = foreach ($node in $xml.resources.string) {
        Assert-CueWeave (-not [string]::IsNullOrWhiteSpace($node.InnerText)) "Empty translation $lang"
        $node.GetAttribute('name')
    }
    Assert-EqualKeys ($base + 'app_name') $keys "Android $lang"
}
Write-Output "PASS 10 languages, $($base.Count) UI strings, $($info.Count) InfoPlist keys, Android app_name"
$files = Get-ChildItem -LiteralPath $ios,$main -Recurse -File | Where-Object { $_.Extension -in '.kt','.swift','.xml','.strings','.plist' }
foreach ($file in $files) {
    $body = Get-Content -Raw -Encoding UTF8 -LiteralPath $file.FullName
    Assert-CueWeave (-not ($body -match '\$\s*14[.,]99')) "Fixed price in $($file.FullName)"
    if ($file.Extension -in '.swift','.kt') {
        foreach ($match in [regex]::Matches($body,'(?:R\.string\.|\bt\(")([a-z_]+)')) {
            $key = $match.Groups[1].Value
            Assert-CueWeave ($base -ccontains $key) "Unknown resource $key in $($file.Name)"
        }
    }
}
[xml]$manifest = Get-Content -Raw -Encoding UTF8 -LiteralPath "$main/AndroidManifest.xml"
$android = 'http://schemas.android.com/apk/res/android'
$tools = 'http://schemas.android.com/tools'
$granted = @()
$removed = @()
foreach ($permission in $manifest.SelectNodes('/manifest/*[starts-with(name(), "uses-permission")]')) {
    $name = $permission.GetAttribute('name',$android)
    if ($permission.GetAttribute('node',$tools) -eq 'remove') { $removed += $name }
    else { $granted += $name }
}
Assert-CueWeave ($removed -contains 'android.permission.INTERNET') 'Missing INTERNET removal directive'
Assert-CueWeave ($granted.Count -eq 1 -and $granted[0] -eq 'com.android.vending.BILLING') "Unexpected permission $granted"
Write-Output 'PASS store price policy, UI references, Android source manifest BILLING only'
foreach ($set in 'AppIcon.appiconset','cueweave_brand.imageset') {
    $path = "$ios/Assets.xcassets/$set"
    $images = (Get-Content -Raw -LiteralPath "$path/Contents.json" | ConvertFrom-Json).images
    $expected = if ($set -like 'AppIcon*') {9} else {3}
    Assert-CueWeave ($images.Count -eq $expected) "Wrong slot count $set"
    foreach ($image in $images) {
        $pt = if ($expected -eq 9) {[int]$image.size.Split('x')[0]} else {96}
        Assert-Icon "$path/$($image.filename)" ($pt * [int]$image.scale.TrimEnd('x'))
    }
}
foreach ($pair in @{mdpi=48;hdpi=72;xhdpi=96;xxhdpi=144;xxxhdpi=192}.GetEnumerator()) {
    foreach ($file in 'ic_launcher','ic_launcher_round') {
        Assert-Icon "$res/mipmap-$($pair.Key)/$file.png" $pair.Value
    }
}
foreach ($font in 'inter500.ttf','inter700.ttf') {
    $expected = (Get-FileHash -LiteralPath "$PSScriptRoot/shared_fonts/$font").Hash
    foreach ($dir in $ios,"$res/font") {
        Assert-CueWeave ((Get-FileHash -LiteralPath "$dir/$font").Hash -eq $expected) "Font mismatch $dir/$font"
    }
}
foreach ($file in 'shared/footage.png','shared/sample_captions_fixture.json','ios/CueWeave/PrivacyInfo.xcprivacy',
    'android/gradle/wrapper/gradle-wrapper.jar','workflows/cueweave-ci.yml','workflows/cueweave-testflight.yml') {
    Assert-CueWeave (Test-Path -LiteralPath "$PSScriptRoot/$file") "Missing $file"
}
Write-Output 'PASS 22 opaque PNGs, Inter font hashes, demo source, fixture, manifest, Gradle wrapper and workflows'
