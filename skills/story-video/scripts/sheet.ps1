param([Parameter(Mandatory)] [string]$Dir, [string]$Only = '')
# Contact sheets to look at: <Dir>\sheet.png (all scenes, 4 per row) and, if variants exist, <Dir>\variants.png
# (one row per scene: v1 v2 v3 ...). Read them with the Read tool.
$ErrorActionPreference = 'Stop'
Push-Location $Dir
try {
  $imgs = Get-ChildItem images -Filter '??.png' | Sort-Object Name
  $n = $imgs.Count; $rows = [Math]::Ceiling($n / 4)
  ffmpeg -v error -y -framerate 1 -i 'images/%02d.png' -vf "scale=448:256,tile=4x$($rows):padding=4" -frames:v 1 sheet.png
  $ids = Get-ChildItem images\variants -Filter '*_v*.png' -ErrorAction SilentlyContinue | ForEach-Object { $_.Name.Substring(0, 2) } | Sort-Object -Unique
  if ($Only) { $ids = $ids | Where-Object { ($Only -split ',' | ForEach-Object Trim) -contains $_ } }
  if ($ids) {
    $rowFiles = @()
    foreach ($id in $ids) {
      $vs = Get-ChildItem images\variants -Filter "${id}_v*.png" | Sort-Object Name
      $in = $vs | ForEach-Object { '-i'; $_.FullName }
      $f = ($(for ($i = 0; $i -lt $vs.Count; $i++) { "[$i]scale=600:343[s$i];" }) -join '') + ($(for ($i = 0; $i -lt $vs.Count; $i++) { "[s$i]" }) -join '') + "hstack=$($vs.Count)"
      if ($vs.Count -eq 1) { $f = '[0]scale=600:343' }
      ffmpeg -v error -y @in -filter_complex $f "row_$id.png"; $rowFiles += "row_$id.png"
    }
    if ($rowFiles.Count -eq 1) { Move-Item -Force $rowFiles[0] variants.png }
    else { $in = $rowFiles | ForEach-Object { '-i'; $_ }; ffmpeg -v error -y @in -filter_complex "vstack=$($rowFiles.Count)" variants.png; Remove-Item $rowFiles }
    "variants.png: $($ids -join ', ')"
  }
  "sheet.png: $n scenes"
} finally { Pop-Location }
