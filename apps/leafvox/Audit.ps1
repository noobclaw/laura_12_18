# Run in Windows PowerShell 5.1 or PowerShell 7. No SDK required.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
function Require-LeafVox($ok,[string]$message) {
    if (-not $ok) { throw "LeafVox audit failed - $message" }
}
function Read-Source([string]$file) {
    return [IO.File]::ReadAllText((Resolve-Path -LiteralPath $file).Path,[Text.UTF8Encoding]::new($false,$true))
}
function Read-AppleKeys([string]$path) {
    $lines = (Read-Source $path) -split '\r?\n' | Where-Object { $_.Trim() }
    $keys = foreach ($line in $lines) {
        Require-LeafVox ($line -cmatch '^"([a-zA-Z0-9_]+)"\s*=\s*"((?:[^"\\]|\\.)+)";$') "$path invalid entry $line"
        $Matches[1]
    }
    return $keys
}
function Check-KeySet($expected,$actual,$label) {
    $unique = @($actual | Sort-Object -Unique -CaseSensitive)
    Require-LeafVox ($unique.Count -eq $actual.Count) "duplicate keys in $label"
    $difference = @(Compare-Object -ReferenceObject $expected -DifferenceObject $unique -CaseSensitive)
    Require-LeafVox ($difference.Count -eq 0) "keys in $label differ - $($difference | Out-String)"
}
function Check-Png([string]$path,[int]$size) {
    $bytes = [IO.File]::ReadAllBytes((Resolve-Path -LiteralPath $path).Path)
    Require-LeafVox ([BitConverter]::ToString($bytes,0,8) -eq '89-50-4E-47-0D-0A-1A-0A') "$path PNG"
    foreach ($offset in 16,20) {
        $n = [Net.IPAddress]::NetworkToHostOrder([BitConverter]::ToInt32($bytes,$offset))
        Require-LeafVox ($n -eq $size) "$path expected $size got $n"
    }
    Require-LeafVox ($bytes[25] -eq 2) "$path must be opaque RGB"
}
function Check-Delimiters([string]$code,[string]$file) {
    # Exclude strings, character literals and comments before checking nesting.
    $pattern = '(?s)""".*?"""|#"(?:\\.|[^"\\])*"#|"(?:\\.|[^"\\\r\n])*"|''(?:\\.|[^''\\\r\n])*''|//[^\n]*|/\*.*?\*/'
    $bare = [regex]::Replace($code,$pattern,'')
    Require-LeafVox ($bare -notmatch '"|/\*|\*/') "$file unterminated literal or comment"
    $stack = [Collections.Generic.Stack[char]]::new()
    $pairs = @{')'='(';']'='[';'}'='{'}
    foreach ($hit in [regex]::Matches($bare,'[(){}\[\]]')) {
        $token = $hit.Value
        if ($pairs.ContainsKey($token)) {
            Require-LeafVox ($stack.Count -gt 0 -and $stack.Pop() -eq $pairs[$token]) "$file unexpected $token"
        } else { $stack.Push($token) }
    }
    Require-LeafVox ($stack.Count -eq 0) "$file unclosed delimiter"
}
Push-Location $PSScriptRoot
try {
    $ios = 'ios/LeafVox'
    $main = 'android/app/src/main'
    $res = "$main/res"
    $locales = [ordered]@{en='';'zh-Hant'='-zh-rTW';'zh-Hans'='-zh-rCN';ja='-ja';ko='-ko';de='-de';fr='-fr';es='-es';'pt-BR'='-pt-rBR';it='-it'}
    $baseKeys = @(Read-AppleKeys "$ios/en.lproj/Localizable.strings")
    $plistKeys = @('CFBundleDisplayName','NSCameraUsageDescription','NSPhotoLibraryAddUsageDescription')
    Require-LeafVox ($baseKeys.Count -ge 70) 'incomplete base language'
    foreach ($entry in $locales.GetEnumerator()) {
        $folder = "$ios/$($entry.Key).lproj"
        Check-KeySet $baseKeys @(Read-AppleKeys "$folder/Localizable.strings") $folder
        Check-KeySet $plistKeys @(Read-AppleKeys "$folder/InfoPlist.strings") "$folder/InfoPlist"
        $file = "$res/values$($entry.Value)/strings.xml"
        [xml]$xml = Read-Source $file
        $keys = foreach ($string in $xml.resources.string) {
            Require-LeafVox (![string]::IsNullOrWhiteSpace($string.InnerText)) "empty entry $file"
            $string.name
        }
        Check-KeySet $baseKeys $keys $file
    }
    Write-Output "10 locales x $($baseKeys.Count) matching UI keys per platform, 10 x 3 InfoPlist keys"
    [xml]$manifest = Read-Source "$main/AndroidManifest.xml"
    $a = 'http://schemas.android.com/apk/res/android'
    $tools = 'http://schemas.android.com/tools'
    $nodes = $manifest.SelectNodes('/manifest/*[starts-with(local-name(),"uses-permission")]')
    $allowed = @('com.android.vending.BILLING','android.permission.CAMERA','android.permission.FOREGROUND_SERVICE','android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK')
    $grants = foreach ($permission in $nodes) {
        if ($permission.GetAttribute('node',$tools) -ne 'remove') { $permission.GetAttribute('name',$a) }
    }
    Check-KeySet $allowed $grants 'Android permissions'
    Require-LeafVox (@($nodes | Where-Object { $_.GetAttribute('name',$a) -eq 'android.permission.INTERNET' -and $_.GetAttribute('node',$tools) -eq 'remove' }).Count -eq 1) 'INTERNET removal'
    foreach ($path in "$ios/Info.plist","$ios/PrivacyInfo.xcprivacy","$res/xml/files.xml") {
        [xml]$parsed = Read-Source $path
        Require-LeafVox ($null -ne $parsed.DocumentElement) $path
    }
    foreach ($set in 'AppIcon.appiconset','leafvox_brand.imageset') {
        $dir = "$ios/Assets.xcassets/$set"
        $catalog = Read-Source "$dir/Contents.json" | ConvertFrom-Json
        $sizes = foreach ($icon in $catalog.images) {
            $points = if ($set -eq 'AppIcon.appiconset') { [int]($icon.size.Split('x')[0]) } else { 96 }
            $px = $points * [int]$icon.scale.TrimEnd('x')
            Check-Png "$dir/$($icon.filename)" $px
            $px
        }
        $expected = if ($set -eq 'AppIcon.appiconset') { 40,60,58,87,80,120,120,180,1024 } else { 96,192,288 }
        Require-LeafVox (@(Compare-Object $expected $sizes).Count -eq 0) "incorrect sizes $set"
    }
    foreach ($pair in @{mdpi=48;hdpi=72;xhdpi=96;xxhdpi=144;xxxhdpi=192}.GetEnumerator()) {
        foreach ($name in 'ic_launcher','ic_launcher_round') {
            Check-Png "$res/mipmap-$($pair.Key)/$name.png" $pair.Value
        }
    }
    foreach ($font in 'inter500.ttf','inter700.ttf') {
        $hash = (Get-FileHash "shared_fonts/$font").Hash
        foreach ($dest in "$ios/$font","$res/font/$font") {
            Require-LeafVox ((Get-FileHash $dest).Hash -eq $hash) "font mismatch $dest"
        }
    }
    Write-Output '22 PNG dimensions and opacity, 4 font hashes and permission allowlist passed'
    $sources = @(Get-ChildItem ios/LeafVox,ios/LeafVoxTests,android/app/src,android/*.kts,android/app/*.kts -Recurse -File |
        Where-Object { $_.Extension -in '.swift','.kt','.kts','.strings','.xml','.plist' })
    foreach ($file in $sources) {
        $code = Read-Source $file.FullName
        Require-LeafVox (!$code.Contains('$14.99')) "literal price in $file"
        if ($file.Extension -in '.kt','.kts','.swift') {
            Check-Delimiters $code $file.Name
            foreach ($m in [regex]::Matches($code,'R\.string\.(\w+)|\.t\("(\w+)"\)')) {
                $key = $m.Groups[1].Value + $m.Groups[2].Value
                Require-LeafVox ($baseKeys -ccontains $key) "unknown key $key in $file"
            }
        }
    }
    foreach ($file in 'shared/attention.json','shared/sample_layout_fixture.json') {
        $items = Read-Source $file | ConvertFrom-Json
        Require-LeafVox ($items.Count -gt 1) $file
    }
    foreach ($file in 'workflows/leafvox-ci.yml','workflows/leafvox-testflight.yml') {
        $source = Read-Source $file
        Require-LeafVox ($source.Contains("github.repository == 'noobclaw/laura_app_1'") -and $source.Contains("refs/heads/app/leafvox")) "$file guards"
    }
    Write-Output "PASS - $($sources.Count) source/resource files checked. Native syntax, type checking and tests run in CI."
} finally { Pop-Location }
