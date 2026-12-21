$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$ios = 'apps/shiftstub/ios'
$i = "$ios/ShiftStub"
$android = 'apps/shiftstub/android'
$src = "$android/app/src"
$k = "$src/main/java/com/lauraco/shiftstub"
$res = "$src/main/res"
$test = "$src/test/java/com/lauraco/shiftstub"
$workflow = '.github/workflows/shiftstub'
$checked = New-Object 'System.Collections.Generic.HashSet[string]'
function Assert-ShiftStub($condition, [string]$message) {
    if (-not $condition) { throw "ShiftStub audit failed - $message" }
}
function Get-ShiftPath([string]$name) {
    $p = Join-Path $root $name
    Assert-ShiftStub ([IO.File]::Exists($p) -and (Get-Item -LiteralPath $p).Length -gt 0) "Missing or empty $name"
    [void]$checked.Add($name)
    return $p
}
function Read-ShiftFile([string]$name) {
    return [IO.File]::ReadAllText((Get-ShiftPath $name))
}
function Test-ShiftPNG([string]$name,[int]$size) {
    $data = [IO.File]::ReadAllBytes((Get-ShiftPath $name))
    $w = $data[18]*256+$data[19]
    $h = $data[22]*256+$data[23]
    Assert-ShiftStub ($data[0] -eq 137 -and $w -eq $size -and $h -eq $size) "Dimensions of $name"
    if ($size -eq 1024) { Assert-ShiftStub ($data[24] -eq 8 -and $data[25] -eq 2) "Expected RGB $name" }
}
Assert-ShiftStub (-not (Test-Path -LiteralPath (Join-Path $root 'brand_icon_1024.png'))) 'Root icon remains'
foreach ($path in @('apps/shiftstub/Inter-LICENSE.txt','apps/shiftstub/.gitignore','apps/shiftstub/.gitattributes',
    'apps/shiftstub/README.md','apps/shiftstub/Audit.ps1',"$android/gradle.properties","$android/settings.gradle.kts",
    "$android/gradlew","$android/gradlew.bat","$android/gradle/wrapper/gradle-wrapper.jar",
    "$android/gradle/wrapper/gradle-wrapper.properties","$res/xml/extraction.xml","$res/xml/sheets.xml")) {
    [void](Get-ShiftPath $path)
}
$assets = "$i/Assets.xcassets"
foreach ($dir in @($assets,"$assets/AppIcon.appiconset","$assets/shiftstub_brand.imageset")) {
    [void]((Read-ShiftFile "$dir/Contents.json") | ConvertFrom-Json)
}
$hashes = foreach ($icon in @("$assets/AppIcon.appiconset/icon_1024.png","$assets/shiftstub_brand.imageset/brand.png","$res/drawable/ic_brand.png")) {
    Test-ShiftPNG $icon 1024
    (Get-FileHash -LiteralPath (Get-ShiftPath $icon)).Hash
}
Assert-ShiftStub (@($hashes | Sort-Object -Unique).Count -eq 1) 'Brand mismatch'
foreach ($density in @{mdpi=48;hdpi=72;xhdpi=96;xxhdpi=144;xxxhdpi=192}.GetEnumerator()) {
    foreach ($file in 'ic_launcher','ic_launcher_round') { Test-ShiftPNG "$res/mipmap-$($density.Key)/$file.png" $density.Value }
}
foreach ($font in 'inter500.ttf','inter700.ttf') {
    Assert-ShiftStub ((Get-FileHash (Get-ShiftPath "$i/$font")).Hash -eq (Get-FileHash (Get-ShiftPath "$res/font/$font")).Hash) $font
}
$project = Read-ShiftFile "$ios/project.yml"
Assert-ShiftStub ([regex]::Matches($project,'TARGETED_DEVICE_FAMILY: "1"').Count -eq 2) 'Device family count'
Assert-ShiftStub ($project -match '(?s)settings:\s+base:.*?TARGETED_DEVICE_FAMILY: "1".*?targets:\s+ShiftStub:.*?settings:\s+base:.*?TARGETED_DEVICE_FAMILY: "1"') 'Project and target device families'
Assert-ShiftStub ($project.Contains('PRODUCT_BUNDLE_IDENTIFIER: com.lauraco.shiftstub') -and $project.Contains('ShiftStub/PrivacyInfo.xcprivacy')) 'iOS bundle settings'
$privacy = Read-ShiftFile "$i/PrivacyInfo.xcprivacy"
Assert-ShiftStub ($privacy -match 'NSPrivacyTracking</key>\s*<false\s*/>' -and $privacy.Contains('CA92.1')) 'Privacy manifest'
$info = Read-ShiftFile "$i/Info.plist"
Assert-ShiftStub ($info.Contains('ShiftStub') -and $info.Contains('inter500.ttf') -and $info.Contains('inter700.ttf')) 'Info.plist'
$build = Read-ShiftFile "$android/app/build.gradle.kts"
foreach ($str in 'applicationId = "com.lauraco.shiftstub"','compileSdk = 36','targetSdk = 36','minSdk = 26','2.1.20','8.9.2','fragment-ktx:1.8.6','src/permissions.xml','enableSplit = false') {
    Assert-ShiftStub ($build.Contains($str)) $str
}
$manifest = Read-ShiftFile "$src/main/AndroidManifest.xml"
Assert-ShiftStub ($manifest.Contains('com.android.vending.BILLING') -and [regex]::Matches($manifest,'<uses-permission').Count -eq 1) 'Main permissions'
$strip = Read-ShiftFile "$src/permissions.xml"
foreach ($perm in 'INTERNET','ACCESS_NETWORK_STATE','DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION') {
    Assert-ShiftStub ($strip -match ($perm+'" tools:node="remove"')) "Remove $perm"
}
$swift = (@('Engine','CSV','Reports','ShiftStubApp','Store','Timeline','Sheets') | ForEach-Object { Read-ShiftFile "$i/$_.swift" }) -join [Environment]::NewLine
$kotlin = (@('Engine','CSV','Reports','MainActivity','Store','Timeline','Sheets','Strings') | ForEach-Object { Read-ShiftFile "$k/$_.kt" }) -join [Environment]::NewLine
Assert-ShiftStub ($swift -notmatch '\bbadge\s*\(') 'badge helper'
Assert-ShiftStub ($kotlin -notmatch 'PdfDocument\(\)\s*\.use' -and $kotlin -match 'finally\s*\{\s*doc.close\(\)') 'PDF lifecycle'
Assert-ShiftStub ($swift.Contains('displayPrice') -and $kotlin.Contains('formattedPrice')) 'Live pricing'
$price = '[$\u20ac\u00a3\u00a5]\s*\d|\d+[.,]\d{2}\s*(USD|GBP|EUR|CAD|AUD|MXN|JPY)'
foreach ($code in $swift,$kotlin) {
    foreach ($str in 'com.lauraco.shiftstub.pro_unlock','https://256btc.com/privacy/','punchStartEpochSeconds','ssbackup','sha256','1080','1350','Night Warehouse','Weekend Freelance') {
        Assert-ShiftStub ($code.Contains($str)) "Source missing $str"
    }
    foreach ($literal in [regex]::Matches($code,'"(?:\\.|[^"\\\r\n])*"')) {
        Assert-ShiftStub ($literal.Value -notmatch $price) "Fixed price in $($literal.Value)"
    }
}
$locales = [ordered]@{en='';'zh-Hant'='-b+zh+Hant';'zh-Hans'='-b+zh+Hans';ja='-ja';ko='-ko';de='-de';fr='-fr';es='-es';'pt-BR'='-pt-rBR';it='-it'}
$baseKeys = @()
foreach ($locale in $locales.GetEnumerator()) {
    $dir = "$i/$($locale.Key).lproj"
    Assert-ShiftStub ((Read-ShiftFile "$dir/InfoPlist.strings").Contains('ShiftStub')) 'Local display name'
    $strings = Read-ShiftFile "$dir/Localizable.strings"
    $xml = Read-ShiftFile "$res/values$($locale.Value)/strings.xml"
    Assert-ShiftStub (($strings+$xml) -notmatch $price) "Fixed price $($locale.Key)"
    $table = @{}
    foreach ($match in [regex]::Matches($strings,'(?m)^"(\w+)" = "([^"]+)";\r?$')) {
        $table.Add($match.Groups[1].Value,$match.Groups[2].Value)
    }
    if (!$baseKeys.Count) { $baseKeys = @($table.Keys | Sort-Object) }
    $nodes = @(([xml]$xml).resources.string)
    Assert-ShiftStub ($baseKeys.Count -ge 84 -and $nodes.Count -eq $table.Count -and !(Compare-Object $baseKeys @($table.Keys))) "Keys $($locale.Key)"
    Assert-ShiftStub (!(Compare-Object $baseKeys @($nodes | ForEach-Object { $_.name }))) "Android keys $($locale.Key)"
    foreach ($n in $nodes) {
        Assert-ShiftStub ($n.InnerText -ceq $table[$n.name] -and $kotlin.Contains("R.string.$($n.name)")) "Translation $($locale.Key) $($n.name)"
    }
}
foreach ($m in [regex]::Matches(($swift+$kotlin),'\b(?:t|notifyUser)\("(\w+)"')) {
    Assert-ShiftStub ($baseKeys -contains $m.Groups[1].Value) "Unknown key $($m.Value)"
}
$xc = Read-ShiftFile "$ios/ShiftStubTests/ShiftStubTests.swift"
$unit = (Read-ShiftFile "$test/EngineTest.kt") + (Read-ShiftFile "$test/PdfTest.kt")
foreach ($n in 1..5) { Assert-ShiftStub ($xc.Contains("TC-SS-0$n") -and $unit.Contains("TC-SS-0$n")) "Tests $n" }
$ci = Read-ShiftFile "$workflow-ci.yml"
$tf = Read-ShiftFile "$workflow-testflight.yml"
foreach ($y in $ci,$tf) {
    foreach ($check in 'noobclaw/laura_12_18','app/shiftstub','workflow_dispatch','UIDeviceFamily','Assets.car','shiftstub_brand','AppIcon','xcodegen') {
        Assert-ShiftStub ($y.Contains($check)) "Workflow $check"
    }
}
foreach ($task in 'push:','assembleDebug','bundleRelease','testDebugUnitTest','lintDebug','com.android.vending.BILLING','jarsigner','xcodebuild') {
    Assert-ShiftStub ($ci.Contains($task)) "CI $task"
}
Assert-ShiftStub ($ci -notmatch 'kvm|emulator-runner' -and $tf -notmatch 'push:|pull_request:|schedule:' -and $tf.Contains('--upload-app')) 'Triggers'
Write-Output "PASS $($checked.Count) source and resource files, $($locales.Count) languages x $($baseKeys.Count) matching keys on each platform"
Write-Output 'PASS icon installation and root removal, privacy, device families, live prices, source permissions, PDF cleanup, tests and workflow definitions'
Write-Output 'Native build, tests, compiled assets, packaged permissions and signatures require CI.'
