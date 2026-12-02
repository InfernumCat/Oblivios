# Original abstract Oblivios app icon; no Bethesda/Oblivion artwork.
Add-Type -AssemblyName System.Drawing
$root = 'C:\Users\danil\Downloads\Oblivion_Android_iOS'
$out = Join-Path $root 'ios\AppIcon1024x1024.png'
$size = 1024
$bmp = New-Object System.Drawing.Bitmap($size,$size,[System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
$g.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
$rect = New-Object System.Drawing.Rectangle(0,0,$size,$size)
$bg = New-Object System.Drawing.Drawing2D.LinearGradientBrush($rect,[System.Drawing.Color]::FromArgb(255,7,17,35),[System.Drawing.Color]::FromArgb(255,17,47,72),35)
$g.FillRectangle($bg,$rect); $bg.Dispose()
$penOuter = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(70,87,188,203),18)
$penInner = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(120,116,207,218),7)
$g.DrawEllipse($penOuter,156,156,712,712); $g.DrawEllipse($penInner,208,208,608,608)
$penOuter.Dispose(); $penInner.Dispose()
$arch = New-Object System.Drawing.Drawing2D.GraphicsPath
$arch.AddArc(300,238,424,520,180,180); $arch.AddLine(300,498,300,738); $arch.AddLine(300,738,724,738); $arch.AddLine(724,738,724,498); $arch.CloseFigure()
$portalBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush([System.Drawing.Rectangle]::new(300,238,424,500),[System.Drawing.Color]::FromArgb(255,84,219,211),[System.Drawing.Color]::FromArgb(255,31,105,159),20)
$g.FillPath($portalBrush,$arch); $portalBrush.Dispose()
$inner = New-Object System.Drawing.Drawing2D.GraphicsPath
$inner.AddArc(354,292,316,396,180,180); $inner.AddLine(354,490,354,680); $inner.AddLine(354,680,670,680); $inner.AddLine(670,680,670,490); $inner.CloseFigure()
$cut = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255,9,24,44)); $g.FillPath($cut,$inner); $cut.Dispose()
$horizon = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(230,107,226,218),10)
$horizon.StartCap=[System.Drawing.Drawing2D.LineCap]::Round; $horizon.EndCap=[System.Drawing.Drawing2D.LineCap]::Round; $g.DrawLine($horizon,388,574,636,574); $horizon.Dispose()
$starBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255,232,218,162))
$pts = @([System.Drawing.Point]::new(512,365),[System.Drawing.Point]::new(532,412),[System.Drawing.Point]::new(579,432),[System.Drawing.Point]::new(532,452),[System.Drawing.Point]::new(512,499),[System.Drawing.Point]::new(492,452),[System.Drawing.Point]::new(445,432),[System.Drawing.Point]::new(492,412))
$g.FillPolygon($starBrush,$pts); $starBrush.Dispose()
$dotBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(230,162,226,223)); $g.FillEllipse($dotBrush,250,476,18,18); $g.FillEllipse($dotBrush,756,476,18,18); $g.FillEllipse($dotBrush,503,786,18,18); $dotBrush.Dispose()
$g.Dispose(); $bmp.Save($out,[System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
$python = Get-Command python -ErrorAction SilentlyContinue
if ($python) { & python (Join-Path $root 'tools\make_ios_icon.py') }
Write-Output "Original icon created: $out"
