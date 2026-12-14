param([Parameter(Mandatory)][string]$Folder)
Add-Type -AssemblyName System.Drawing
$rows=Get-Content -Raw -LiteralPath "$Folder\lcd.json"|ConvertFrom-Json
$font=[Drawing.Font]::new('Consolas',12)
foreach($group in @($rows.id| Select-Object -Unique)){
  $steps=@($rows|Where-Object id -eq $group)
  $b=[Drawing.Bitmap]::new(1110,(276*$steps.Count));$g=[Drawing.Graphics]::FromImage($b)
  $g.Clear([Drawing.Color]::FromArgb(23,26,30))
  $g.InterpolationMode='HighQualityBicubic'
  foreach($step in $steps){
    $i=0
    foreach($sample in $step.frames){
      $src=[Drawing.Image]::FromFile("$Folder\$($sample.file).png")
      $x=5+370*$i;$y=276*($step.index-1)
      $g.DrawString(("{0} / {1:0.000}s   diff {2}px" -f $step.index,$sample.t,$sample.different),$font,[Drawing.Brushes]::White,$x,$y+4)
      $g.DrawImage($src,$x,$y+29,360,240);$src.Dispose();$i++
    }
  }
  $b.Save("$Folder\$group.png",[Drawing.Imaging.ImageFormat]::Png);$g.Dispose();$b.Dispose()
}
$font.Dispose()
