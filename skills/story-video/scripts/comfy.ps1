param([ValidateSet('start', 'stop', 'status')] [string]$Action = 'status', [int]$Port = 8188,
  [string]$Root = $(if ($env:COMFYUI_ROOT) { $env:COMFYUI_ROOT } else { 'C:\ComfyUI_windows_portable' }))
# Start, stop or check the local ComfyUI server (Windows portable build). Root: -Root or $env:COMFYUI_ROOT.
$url = "http://127.0.0.1:$Port/system_stats"
function Test-Up { try { Invoke-RestMethod $url -TimeoutSec 2 | Out-Null; $true } catch { $false } }
switch ($Action) {
  'status' { if (Test-Up) { 'running' } else { 'stopped' } }
  'start' {
    if (Test-Up) { 'running'; return }
    if (-not (Test-Path "$Root\ComfyUI\models\checkpoints\sd_xl_base_1.0.safetensors")) { throw "ComfyUI or the SDXL model is missing under $Root" }
    Start-Process -FilePath "$Root\python_embeded\python.exe" -WorkingDirectory $Root -WindowStyle Hidden `
      -ArgumentList @('-s', 'ComfyUI\main.py', '--windows-standalone-build', '--listen', '127.0.0.1', '--port', "$Port", '--disable-auto-launch') `
      -RedirectStandardOutput "$env:TEMP\comfyui-out.log" -RedirectStandardError "$env:TEMP\comfyui-err.log"
    foreach ($i in 1..120) { Start-Sleep 1; if (Test-Up) { 'running'; return } }
    throw "ComfyUI did not start; see $env:TEMP\comfyui-err.log"
  }
  'stop' {
    $p = Get-CimInstance Win32_Process -Filter "Name='python.exe'" | Where-Object CommandLine -match 'ComfyUI'
    $p | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
    "stopped $(@($p).Count)"
  }
}
