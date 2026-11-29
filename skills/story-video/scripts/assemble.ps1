param(
  [Parameter(Mandatory)] [string]$Dir,   # work folder: images\NN.png (NN = cue index from 00), story.wav, story.srt
  [Parameter(Mandatory)] [string]$Out,   # output .mp4 file name (written in $Dir)
  [switch]$Still,                        # no motion and no crossfades: plain cuts between still images
  [double]$Fade = 0.5,                   # crossfade length in seconds
  [double]$Zoom = 0.10                   # how far each image zooms (0.10 = 10 %)
)
# One image per subtitle cue (from the cue's start until the next cue starts; image 00 from 0 s), the WAV as audio.
# Small effects: each image slowly zooms in, zooms out or pans (taking turns), and images crossfade into each other
# as the next cue starts. 1920x1080, 30 fps, H.264 + AAC.
# Subtitles are NOT burned in: <Out>.srt is written beside the MP4.
$ErrorActionPreference = 'Stop'
Push-Location $Dir
try {
  $inv = [Globalization.CultureInfo]::InvariantCulture
  function F([double]$x) { $x.ToString('0.000', $inv) }
  $srt = Get-Content story.srt -Raw -Encoding UTF8
  $starts = @([regex]::Matches($srt, '(\d\d):(\d\d):(\d\d),(\d\d\d) -->') | ForEach-Object {
    [int]$_.Groups[1].Value * 3600 + [int]$_.Groups[2].Value * 60 + [int]$_.Groups[3].Value + [int]$_.Groups[4].Value / 1000 })
  $n = $starts.Count
  $missing = 0..($n - 1) | Where-Object { -not (Test-Path ('images/{0:D2}.png' -f $_)) }
  if ($missing) { throw "images missing for cues: $($missing -join ', ')" }
  $total = [double]::Parse((ffprobe -v error -show_entries format=duration -of csv=p=0 story.wav), $inv) + 1.0
  $seg = for ($i = 0; $i -lt $n; $i++) {
    $from = if ($i -eq 0) { 0 } else { $starts[$i] }
    $to = if ($i -lt $n - 1) { $starts[$i + 1] } else { $total }
    $to - $from
  }

  if ($Still) {
    $lines = @()
    for ($i = 0; $i -lt $n; $i++) { $lines += "file 'images/{0:D2}.png'" -f $i; $lines += 'duration ' + (F $seg[$i]) }
    $lines += "file 'images/{0:D2}.png'" -f ($n - 1)
    [IO.File]::WriteAllLines("$Dir\concat.txt", $lines)
    ffmpeg -y -v error -f concat -safe 0 -i concat.txt -i story.wav -vf 'scale=1920:1080:flags=lanczos,format=yuv420p' `
      -r 30 -c:v libx264 -preset slow -crf 18 -c:a aac -b:a 192k -shortest $Out
    if ($LASTEXITCODE) { throw 'ffmpeg failed' }
  } else {
    # 1) one moving clip per image, Fade s longer than its segment (except the last) so the crossfade has room
    New-Item -ItemType Directory -Force motion | Out-Null
    $z = $Zoom.ToString('0.000', $inv)
    for ($i = 0; $i -lt $n; $i++) {
      $len = $seg[$i] + $(if ($i -lt $n - 1) { $Fade } else { 0 })
      $frames = [int][Math]::Ceiling($len * 30)
      $fr = "$frames"
      # take turns: zoom in, pan right, zoom out, pan left
      switch ($i % 4) {
        0 { $zp = "z='1+$z*on/$fr':x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)'" }
        1 { $zp = "z='1+$z':x='(iw-iw/zoom)*on/$fr':y='ih/2-(ih/zoom/2)'" }
        2 { $zp = "z='1+$z-$z*on/$fr':x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)'" }
        3 { $zp = "z='1+$z':x='(iw-iw/zoom)*(1-on/$fr)':y='ih/2-(ih/zoom/2)'" }
      }
      # upscale first (smooth sub-pixel motion), crop to 16:9, then zoompan down to 1080p
      ffmpeg -v error -y -loop 1 -i ('images/{0:D2}.png' -f $i) `
        -vf "scale=3840:-1:flags=lanczos,crop=3840:2160,zoompan=$($zp):d=$($frames):s=1920x1080:fps=30,format=yuv420p" `
        -frames:v $frames -c:v libx264 -preset medium -crf 16 ('motion/{0:D2}.mp4' -f $i)
      if ($LASTEXITCODE) { throw "ffmpeg failed on image $i" }
    }
    # 2) chain crossfades; each fade starts exactly when the next cue starts
    $inputs = 0..($n - 1) | ForEach-Object { '-i'; ('motion/{0:D2}.mp4' -f $_) }
    $fc = @(); $prev = '[0:v]'; $t = 0.0
    for ($i = 1; $i -lt $n; $i++) {
      $t += $seg[$i - 1]
      $o = if ($i -eq $n - 1) { '[v]' } else { "[x$i]" }
      $fc += "$prev[$($i):v]xfade=transition=fade:duration=$(F $Fade):offset=$(F $t)$o"
      $prev = $o
    }
    if ($n -eq 1) { $fc = @('[0:v]null[v]') }
    ffmpeg -y -v error @inputs -i story.wav -filter_complex ($fc -join ';') -map '[v]' -map "$($n):a" `
      -c:v libx264 -preset slow -crf 18 -pix_fmt yuv420p -c:a aac -b:a 192k -shortest $Out
    if ($LASTEXITCODE) { throw 'ffmpeg failed joining' }
    Remove-Item -Recurse -Force motion
  }
  Copy-Item story.srt ([IO.Path]::ChangeExtension($Out, '.srt')) -Force
  ffmpeg -v error -y -ss ($starts[[int]($n / 2)] + 1).ToString($inv) -i $Out -frames:v 1 -vf scale=960:-1 check.png
  "wrote $Out + $([IO.Path]::ChangeExtension($Out, '.srt')) ($([int]$total) s, $n images$(if (-not $Still) { ', zoom/pan + crossfades' })); check.png = a frame from the middle"
} finally { Pop-Location }
