# Static only. Run from any directory using PowerShell.
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$ios = "$root/ios/BlurVault"
$android = "$root/android"
$main = "$android/app/src/main"
$catalog = "$ios/Assets.xcassets"
$flows = "$root/../../.github/workflows"
function Assert-Vault($value, $label) {
    if (!$value) { throw "FAIL $label" }
}
function Read-Vault($path) { [IO.File]::ReadAllText($path) }
function Get-VaultStrings($path) {
    $lines = [IO.File]::ReadAllLines($path)
    foreach ($line in $lines) {
        Assert-Vault ($line -cmatch '^"(\w+)" = "([^"]+)";$') "$path $line"
        $Matches[1]
    }
}
$all = Get-ChildItem $root -File -Recurse | Where-Object { $_.FullName -notmatch '[\\/](build|\.gradle)[\\/]' }
$xmls = @($all | Where-Object { $_.Extension -in '.xml','.plist','.xcprivacy' })
foreach ($f in $xmls) {
    $doc = New-Object System.Xml.XmlDocument
    $doc.XmlResolver = $null
    $doc.LoadXml((Read-Vault $f.FullName))
    if ($f.Extension -ne '.xml') {
        Assert-Vault ($doc.plist.dict -ne $null) $f.Name
        foreach ($dict in $doc.SelectNodes('//dict')) {
            Assert-Vault ($dict.ChildNodes.Count % 2 -eq 0) $f.Name
            for($j=0;$j -lt $dict.ChildNodes.Count;$j+=2) {
                Assert-Vault ($dict.ChildNodes.Item($j).LocalName -eq 'key') $f.Name
            }
        }
    }
}
$jsons = @($all | Where-Object Extension -eq '.json')
foreach ($f in $jsons) {
    $content = Read-Vault $f.FullName | ConvertFrom-Json
    foreach ($img in $content.images) {
        Assert-Vault (Test-Path (Join-Path $f.DirectoryName $img.filename)) $img.filename
    }
}
"PASS $($xmls.Count) XML/plist/privacy files and $($jsons.Count) JSON files"
$langs = @('en','zh-Hans','zh-Hant','es','de','fr','ja','ko','pt','it')
$values = @('values','values-zh-rCN','values-zh-rTW','values-es','values-de','values-fr','values-ja','values-ko','values-pt','values-it')
$keys = @(Get-VaultStrings "$ios/en.lproj/Localizable.strings" | Sort-Object -Unique)
$info = @(Get-VaultStrings "$ios/en.lproj/InfoPlist.strings" | Sort-Object -Unique)
$policy = Read-Vault "$root/privacy/index.html"
Assert-Vault (@(Get-ChildItem $ios -Directory -Filter *.lproj).Count -eq 10) 'lproj count'
Assert-Vault (@(Get-ChildItem "$main/res" -Directory -Filter values*).Count -eq 10) 'values count'
Assert-Vault ($keys.Count -gt 0 -and $info -contains 'CFBundleDisplayName') 'base strings'
for($n=0;$n -lt 10;$n++) {
    $lang=$langs[$n]
    $local = @(Get-VaultStrings "$ios/$lang.lproj/Localizable.strings")
    $titles = @(Get-VaultStrings "$ios/$lang.lproj/InfoPlist.strings")
    $strings = ([xml](Read-Vault "$main/res/$($values[$n])/strings.xml")).resources.string
    Assert-Vault (!(Compare-Object $keys $local -CaseSensitive)) "$lang iOS keys"
    Assert-Vault (!(Compare-Object $info $titles -CaseSensitive)) "$lang InfoPlist"
    Assert-Vault (!(Compare-Object $keys $strings.name -CaseSensitive)) "$lang Android keys"
    foreach($entry in $strings) { Assert-Vault ($entry.InnerText.Trim().Length -gt 0) $entry.name }
    Assert-Vault ($policy.Contains('<article id="'+$lang+'"')) "$lang policy"
}
$swift = ($all | Where-Object Extension -eq '.swift' | ForEach-Object {Read-Vault $_.FullName}) -join "\n"
$kt = ($all | Where-Object Extension -eq '.kt' | ForEach-Object {Read-Vault $_.FullName}) -join "\n"
foreach ($key in $keys) { Assert-Vault ($kt.Contains('"'+$key+'" to R.string.'+$key)) $key }
foreach ($match in [regex]::Matches($swift+$kt,'\b(?:t|notifyUser)\("(\w+)"\)')) {
    Assert-Vault ($keys -ccontains $match.Groups[1].Value) $match.Value
}
"PASS $($keys.Count) app keys and $($info.Count) InfoPlist keys across 10 locales, 10 policy sections"
Assert-Vault ($swift -notmatch 'func\s+badge\b') 'forbidden Swift helper'
foreach ($match in [regex]::Matches($swift,'\bImage\("([^"]+)"\)')) {
    Assert-Vault (Test-Path "$catalog/$($match.Groups[1].Value).imageset/Contents.json") $match.Value
}
foreach ($asset in @('AppIcon.appiconset','blurvault_brand.imageset','blurvault_sample.imageset')) {
    Assert-Vault (Test-Path "$catalog/$asset/Contents.json") $asset
}
Add-Type -AssemblyName System.Drawing
function Test-VaultIcon($path,$size) {
    $img = [Drawing.Image]::FromFile((Resolve-Path $path).Path)
    try { Assert-Vault ($img.Width -eq $size -and $img.Height -eq $size) $path } finally { $img.Dispose() }
}
Test-VaultIcon "$catalog/AppIcon.appiconset/AppIcon-1024.png" 1024
$idx=0
foreach ($density in 'mdpi','hdpi','xhdpi','xxhdpi','xxxhdpi') {
    Test-VaultIcon "$main/res/mipmap-$density/ic_launcher.png" (@(48,72,96,144,192)[$idx++])
}
foreach ($font in 'inter500.ttf','inter700.ttf') {
    Assert-Vault ((Get-FileHash "$ios/$font").Hash -eq (Get-FileHash "$main/res/font/$font").Hash) $font
}
"PASS Swift image references, asset catalogs, launcher dimensions and matching fonts"
foreach ($sample in 'Demo.jpg','Invoice_0482.pdf') {
    Assert-Vault ((Get-FileHash "$ios/$sample").Hash -eq (Get-FileHash "$main/assets/$sample").Hash) $sample
}
$jpeg=[Drawing.Image]::FromFile((Resolve-Path "$ios/Demo.jpg").Path)
try {
    foreach ($id in 1,2,3,4,271,272,306,36867) { Assert-Vault ($jpeg.PropertyIdList -contains $id) "EXIF $id" }
} finally { $jpeg.Dispose() }
$pdf=Read-Vault "$ios/Invoice_0482.pdf"
Assert-Vault ([regex]::Matches($pdf,'/Type /Page ').Count -eq 3) 'sample PDF pages'
Assert-Vault ($pdf -match 'startxref\s+(\d+)') 'PDF xref'
Assert-Vault ($pdf.Substring([int]$Matches[1],4) -eq 'xref') 'PDF xref offset'
$obj=0
foreach($match in [regex]::Matches($pdf,'(\d{10}) 00000 n')) {
    $obj++
    Assert-Vault ($pdf.Substring([int]$match.Groups[1].Value).StartsWith("$obj 0 obj")) "PDF object $obj"
}
Assert-Vault ($obj -eq 11) 'sample object count'
"PASS matching samples, GPS/Make/Model/DateTimeOriginal, 3 PDF pages and 11 xref offsets"
$manifest=[xml](Read-Vault "$main/AndroidManifest.xml")
$grants=$manifest.SelectNodes('//*[starts-with(local-name(),"uses-permission")]')
Assert-Vault ($grants.Count -eq 1 -and $grants[0].name -ceq 'com.android.vending.BILLING') 'permission'
$overlay=[xml](Read-Vault "$android/app/src/permissions.xml")
foreach ($node in $overlay.manifest.ChildNodes) {
    Assert-Vault ($node.GetAttribute('node','http://schemas.android.com/tools') -eq 'remove') 'overlay'
}
$gradle=Read-Vault "$android/app/build.gradle.kts"
foreach ($term in 'compileSdk = 36','targetSdk = 36','minSdk = 26','applicationId = "com.lauraco.blurvault"','billing:7.','fragment-ktx:1.8.6','exifinterface:1.3.7','src/permissions.xml') {
    Assert-Vault ($gradle.Contains($term)) $term
}
Assert-Vault ($kt -match '(?s)val doc=PdfDocument\(\)\s*try\s*\{.*?finally\s*\{\s*doc.close\(\)') 'PDF close'
Assert-Vault ($swift.Contains('com.lauraco.blurvault.pro_unlock') -and $kt.Contains('com.lauraco.blurvault.pro_unlock')) 'sku'
Assert-Vault ((Read-Vault "$root/ios/project.yml").Contains('PRODUCT_BUNDLE_IDENTIFIER: com.lauraco.blurvault')) 'iOS bundle'
"PASS BILLING-only app manifest, removal-only overlays, SDKs, dependencies, PDF close and product IDs"
foreach ($job in 'ci','testflight') {
    $workflow=Read-Vault "$flows/blurvault-$job.yml"
    foreach ($term in 'noobclaw/laura_12_18','com.lauraco.blurvault','xcrun assetutil','blurvault_brand','blurvault_sample','xcodegen generate') {
        Assert-Vault ($workflow.Contains($term)) "$job $term"
    }
    Assert-Vault ($workflow -notmatch 'bendsheet') $job
    if ($job -eq 'ci') {
        foreach ($term in 'branches: [app/blurvault]','apps/blurvault/**','aapt" dump permissions','com.android.vending.BILLING',':app:testDebugUnitTest','CODE_SIGNING_ALLOWED=NO test') {
            Assert-Vault ($workflow.Contains($term)) $term
        }
    } else {
        Assert-Vault ($workflow -match '(?m)^on:\s+workflow_dispatch:' -and $workflow -notmatch '(?m)^  push:') 'manual TestFlight trigger'
        Assert-Vault ($workflow.Contains('refs/heads/app/blurvault')) 'TestFlight branch'
        Assert-Vault ($workflow.Contains('if: ${{ inputs.upload }}')) 'TestFlight upload gate'
    }
}
"PASS workflow references and CI gates"
"Inventory: iOS $(@($all | Where-Object FullName -match '[\\/]ios[\\/]').Count), Android $(@($all | Where-Object FullName -match '[\\/]android[\\/]').Count), app tree $($all.Count), workflows 2"
