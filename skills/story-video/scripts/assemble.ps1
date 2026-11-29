param(
  [Parameter(Mandatory)] [string]$Dir,   # work folder: images\NN.png (NN = cue index from 00), story.wav, story.srt
  [Parameter(Mandatory)] [string]$Out    # output .mp4 file name (written in $Dir)
)
# One image per subtitle cue (from the cue's start until the next cue starts; image 00 from 0 s),
# the WAV as audio. 1920x1080, H.264 + AAC. Subtitles are NOT burned in: <Out>.srt is written beside the MP4.
$ErrorActionPreference = 'Stop'
Push-Location $Dir
try {
  $inv = [Globalization.CultureInfo]::InvariantCulture
  $srt = Get-Content story.srt -Raw -Encoding UTF8
  $starts = [regex]::Matches($srt, '(\d\d):(\d\d):(\d\d),(\d\d\d) -->') | ForEach-Object {
    [int]$_.Groups[1].Value * 3600 + [int]$_.Groups[2].Value * 60 + [int]$_.Groups[3].Value + [int]$_.Groups[4].Value / 1000 }
  $missing = 0..($starts.Count - 1) | Where-Object { -not (Test-Path ('images/{0:D2}.png' -f $_)) }
  if ($missing) { throw "images missing for cues: $($missing -join ', ')" }
  $total = [double]::Parse((ffprobe -v error -show_entries format=duration -of csv=p=0 story.wav), $inv) + 1.0
  $lines = @()
  for ($i = 0; $i -lt $starts.Count; $i++) {
    $from = if ($i -eq 0) { 0 } else { $starts[$i] }
    $to = if ($i -lt $starts.Count - 1) { $starts[$i + 1] } else { $total }
    $lines += "file 'images/{0:D2}.png'" -f $i
    $lines += 'duration ' + ($to - $from).ToString('0.000', $inv)
  }
  $lines += "file 'images/{0:D2}.png'" -f ($starts.Count - 1)
  [IO.File]::WriteAllLines("$Dir\concat.txt", $lines)
  # No subtitles in the picture: the .srt is written next to the MP4 with the same name, so players pick it up
  # (or the user drags it in) only when they want subtitles.
  ffmpeg -y -v error -f concat -safe 0 -i concat.txt -i story.wav `
    -vf 'scale=1920:1080:flags=lanczos,format=yuv420p' `
    -r 30 -c:v libx264 -preset slow -crf 18 -c:a aac -b:a 192k -shortest $Out
  if ($LASTEXITCODE) { throw 'ffmpeg failed' }
  Copy-Item story.srt ([IO.Path]::ChangeExtension($Out, '.srt')) -Force
  ffmpeg -v error -y -ss ($starts[[int]($starts.Count / 2)] + 1).ToString($inv) -i $Out -frames:v 1 -vf scale=960:-1 check.png
  "wrote $Out + $([IO.Path]::ChangeExtension($Out, '.srt')) ($([int]$total) s, $($starts.Count) images); check.png = a frame from the middle"
} finally { Pop-Location }
