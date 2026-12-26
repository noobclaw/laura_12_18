$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$catalog = "ios/LeafVox/Assets.xcassets"
$res = "android/app/src/main/res"
$meta = @{version=1; author='xcode'}
function Write-CatalogFile($folder,$data) {
    New-Item -ItemType Directory -Path $folder -Force | Out-Null
    $data | ConvertTo-Json -Depth 6 | Set-Content "$folder/Contents.json" -Encoding ASCII
}
function Write-ScaledIcon($path,[int]$pixels) {
    New-Item -Path (Split-Path $path) -ItemType Directory -Force | Out-Null
    $bmp = [System.Drawing.Bitmap]::new($pixels,$pixels,[System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
    $graphics = [System.Drawing.Graphics]::FromImage($bmp)
    $attr = [System.Drawing.Imaging.ImageAttributes]::new()
    try {
        $attr.SetWrapMode([System.Drawing.Drawing2D.WrapMode]::TileFlipXY)
        $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $graphics.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
        $graphics.DrawImage($source,[System.Drawing.Rectangle]::new(0,0,$pixels,$pixels),0,0,1024,1024,[System.Drawing.GraphicsUnit]::Pixel,$attr)
        $bmp.Save((Join-Path $PWD $path),[System.Drawing.Imaging.ImageFormat]::Png)
    } finally { $graphics.Dispose(); $bmp.Dispose(); $attr.Dispose() }
}
Push-Location $PSScriptRoot
try {
    $source = [System.Drawing.Image]::FromFile((Resolve-Path icon_master_1024.png).Path)
    if ($source.Width -ne 1024 -or $source.Height -ne 1024) {throw "Unexpected icon size"}
    Write-CatalogFile $catalog @{info=$meta}
    $icons = foreach ($n in 20,29,40,60,1024) {
        foreach ($scale in $(if ($n -eq 1024) {1} else {2,3})) {
            $name = "folio-$n@$($scale)x.png"
            Write-ScaledIcon "$catalog/AppIcon.appiconset/$name" ($n*$scale)
            @{size="$($n)x$n";scale="$($scale)x";filename=$name;idiom=$(if($n -eq 1024){'ios-marketing'}else{'iphone'})}
        }
    }
    Write-CatalogFile "$catalog/AppIcon.appiconset" @{images=$icons;info=$meta}
    $brand = foreach ($scale in 1..3) {
        $name = "brand@$($scale)x.png"
        Write-ScaledIcon "$catalog/leafvox_brand.imageset/$name" (96*$scale)
        @{filename=$name;scale="$($scale)x";idiom='universal'}
    }
    Write-CatalogFile "$catalog/leafvox_brand.imageset" @{images=$brand;info=$meta}
    foreach ($pair in @{mdpi=48;hdpi=72;xhdpi=96;xxhdpi=144;xxxhdpi=192}.GetEnumerator()) {
        foreach ($icon in 'ic_launcher','ic_launcher_round') {
            Write-ScaledIcon "$res/mipmap-$($pair.Key)/$icon.png" $pair.Value
        }
    }
    New-Item -ItemType Directory -Path "$res/font" -Force | Out-Null
    Copy-Item shared_fonts/*.ttf "$res/font"
    Copy-Item shared_fonts/*.ttf ios/LeafVox
} finally { if ($source) {$source.Dispose()}; Pop-Location }
