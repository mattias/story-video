param(
  [Parameter(Mandatory)] [string]$Wav,
  [Parameter(Mandatory)] [string]$Txt,
  [string]$WorkDir = "$env:TEMP\story-video\sync"
)
# Anki Miner "Audiobook sync" from the command line (AnkiMiner --api sync).
# Writes <name>.srt next to the WAV, only if the sync is good:
# status "synced", grade A, and exactly one cue per non-empty line of the .txt.
$ErrorActionPreference = 'Stop'
$exe = Join-Path $env:LOCALAPPDATA 'Programs\AnkiMiner\AnkiMiner.exe'
$name = [IO.Path]::GetFileNameWithoutExtension($Wav)
$run = Join-Path $WorkDir ("{0}-{1}" -f $name, (Get-Date -Format 'yyyyMMddHHmmss'))
New-Item -ItemType Directory -Force "$run\out" | Out-Null
$utf8 = New-Object System.Text.UTF8Encoding($false)
# run_id may hold only ASCII letters, digits, '-' and '_'
$runId = 'story-' + (($name -replace '[^A-Za-z0-9_-]', '') + '-' + (Get-Date -Format 'HHmmss'))
$job = [ordered]@{ schema = 1; run_dir = "$run\out"; language = 'ja'; episodes = @(@{ run_id = $runId; book = $Txt; audio = $Wav }) }
[IO.File]::WriteAllText("$run\sync.json", ($job | ConvertTo-Json -Depth 5), $utf8)
$p = Start-Process -FilePath $exe -ArgumentList @('--api', 'sync', "`"$run\sync.json`"") -Wait -PassThru -NoNewWindow `
  -RedirectStandardOutput "$run\stdout.jsonl" -RedirectStandardError "$run\stderr.txt"
$verdict = Get-Content "$run\stdout.jsonl" -Encoding UTF8 | Where-Object { $_.Trim() } | Select-Object -Last 1 | ConvertFrom-Json
$report = $null
$resultFile = Join-Path "$run\out\$runId" 'sync-1.json'
if (Test-Path $resultFile) { $report = Get-Content $resultFile -Encoding UTF8 -Raw | ConvertFrom-Json }
$lines = @(Get-Content $Txt -Encoding UTF8 | Where-Object { $_.Trim() }).Count
$file = if ($report) { $report.files | Select-Object -First 1 } else { $null }
$cues = if ($file) { @($file.cues).Count } else { 0 }
$ok = ($p.ExitCode -eq 0) -and $verdict.ok -and $file -and ($file.status -eq 'synced') -and ($report.grade -eq 'A') -and ($cues -eq $lines)
$dest = Join-Path (Split-Path $Wav) "$name.srt"
if ($ok) { Copy-Item $file.subtitle_file $dest -Force }
[pscustomobject]@{
  ok = [bool]$ok; srt = $(if ($ok) { $dest } else { $null })
  exit_code = $p.ExitCode; api_ok = $verdict.ok; error = $verdict.error; message = $verdict.message
  status = $file.status; grade = $report.grade; sentence_pct = $report.sentence_pct; audio_pct = $report.audio_pct
  cues = $cues; txt_lines = $lines; unheard = $report.unheard; run_dir = $run
} | ConvertTo-Json -Depth 5
