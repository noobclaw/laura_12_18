$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$assets = "$PSScriptRoot/ios/CueWeave/Assets.xcassets"
$res = "$PSScriptRoot/android/app/src/main/res"
$icon = "$assets/AppIcon.appiconset"
$brand = "$assets/cueweave_brand.imageset"
New-Item -ItemType Directory -Force -Path $icon,$brand,"$res/font" | Out-Null
$source = [Drawing.Image]::FromFile("$PSScriptRoot/icon_master_1024.png")
function Save-SquareIcon([string] $file, [int] $size) {
    $bitmap = [Drawing.Bitmap]::new($size,$size,[Drawing.Imaging.PixelFormat]::Format24bppRgb)
    $g = [Drawing.Graphics]::FromImage($bitmap)
    try {
        $g.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $g.PixelOffsetMode = [Drawing.Drawing2D.PixelOffsetMode]::HighQuality
        $g.DrawImage($source,0,0,$size,$size)
        $bitmap.Save($file,[Drawing.Imaging.ImageFormat]::Png)
    } finally { $g.Dispose(); $bitmap.Dispose() }
}
function Write-Catalog($path,$entries) {
    $json = @{images=@($entries);info=@{version=1;author="xcode"}} | ConvertTo-Json -Depth 5
    [IO.File]::WriteAllText("$path/Contents.json",$json)
}
try {
    [IO.File]::WriteAllText("$assets/Contents.json",'{"info":{"version":1,"author":"xcode"}}')
    $items = foreach ($point in 20,29,40,60,1024) {
        $scales = if ($point -eq 1024) {1} else {2,3}
        foreach ($scale in $scales) {
            $file = "AppIcon-$point@${scale}x.png"
            Save-SquareIcon "$icon/$file" ($point*$scale)
            @{idiom=$(if($point -eq 1024){"ios-marketing"}else{"iphone"});size="${point}x$point";scale="${scale}x";filename=$file}
        }
    }
    Write-Catalog $icon $items
    $items = foreach ($scale in 1,2,3) {
        $file = "brand@${scale}x.png"
        Save-SquareIcon "$brand/$file" (96*$scale)
        @{idiom="universal";scale="${scale}x";filename=$file}
    }
    Write-Catalog $brand $items
    foreach ($pair in @{"mdpi"=48;"hdpi"=72;"xhdpi"=96;"xxhdpi"=144;"xxxhdpi"=192}.GetEnumerator()) {
        $folder = "$res/mipmap-$($pair.Key)"
        New-Item -ItemType Directory -Force $folder | Out-Null
        foreach ($file in 'ic_launcher','ic_launcher_round') { Save-SquareIcon "$folder/$file.png" $pair.Value }
    }
    foreach ($dest in "$res/font","$PSScriptRoot/ios/CueWeave") { Copy-Item "$PSScriptRoot/shared_fonts/*.ttf" $dest }
} finally { $source.Dispose() }
