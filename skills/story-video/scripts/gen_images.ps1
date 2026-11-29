param(
  [Parameter(Mandatory)] [string]$Dir,      # work folder with scenes.json; images go to <Dir>\images
  [string]$Only = '',                       # comma list of scene ids, e.g. "02,07"
  [int]$Variants = 0,                       # 0: one image per scene (images\NN.png). N>0: N seeds each (images\variants\NN_vK.png)
  [int]$Steps = 30,
  [string]$Server = 'http://127.0.0.1:8188',
  [string]$ComfyRoot = $(if ($env:COMFYUI_ROOT) { $env:COMFYUI_ROOT } else { 'C:\ComfyUI_windows_portable' }),
  [string]$Checkpoint = 'sd_xl_base_1.0.safetensors'
)
# One SDXL image per scene through ComfyUI's API.
$ErrorActionPreference = 'Stop'
$cfg = Get-Content "$Dir\scenes.json" -Raw -Encoding UTF8 | ConvertFrom-Json
New-Item -ItemType Directory -Force "$Dir\images\variants" | Out-Null
$comfyOut = Join-Path $ComfyRoot 'ComfyUI\output'
$runs = if ($Variants -gt 0) { 1..$Variants } else { @(0) }
foreach ($s in $cfg.scenes) {
  if ($Only -and ($Only -split ',' | ForEach-Object Trim) -notcontains $s.id) { continue }
  $p = $s.prompt
  foreach ($k in $cfg.cast.PSObject.Properties) { $p = $p.Replace("{$($k.Name)}", $k.Value) }
  $pos = "$p, $($cfg.style)"
  foreach ($v in $runs) {
    $wf = @{
      '1' = @{ class_type = 'CheckpointLoaderSimple'; inputs = @{ ckpt_name = $Checkpoint } }
      '2' = @{ class_type = 'CLIPTextEncode'; inputs = @{ text = $pos; clip = @('1', 1) } }
      '3' = @{ class_type = 'CLIPTextEncode'; inputs = @{ text = $cfg.negative; clip = @('1', 1) } }
      '4' = @{ class_type = 'EmptyLatentImage'; inputs = @{ width = 1344; height = 768; batch_size = 1 } }
      '5' = @{ class_type = 'KSampler'; inputs = @{ model = @('1', 0); positive = @('2', 0); negative = @('3', 0); latent_image = @('4', 0)
               seed = [long]$s.seed + 100 * $v; steps = $Steps; cfg = 6.5; sampler_name = 'dpmpp_2m'; scheduler = 'karras'; denoise = 1.0 } }
      '6' = @{ class_type = 'VAEDecode'; inputs = @{ samples = @('5', 0); vae = @('1', 2) } }
      '7' = @{ class_type = 'SaveImage'; inputs = @{ images = @('6', 0); filename_prefix = "story_$($s.id)" } }
    }
    $body = @{ prompt = $wf } | ConvertTo-Json -Depth 10
    $r = Invoke-RestMethod -Method Post -Uri "$Server/prompt" -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes($body))
    $id = $r.prompt_id
    do { Start-Sleep -Seconds 1; $h = Invoke-RestMethod "$Server/history/$id" } until ($h.$id)
    $img = $h.$id.outputs.'7'.images[0]
    $src = if ($img.subfolder) { Join-Path $comfyOut (Join-Path $img.subfolder $img.filename) } else { Join-Path $comfyOut $img.filename }
    $dest = if ($v -gt 0) { "$Dir\images\variants\$($s.id)_v$v.png" } else { "$Dir\images\$($s.id).png" }
    Copy-Item $src $dest -Force
    "done $($s.id)$(if ($v) { " v$v" })"
  }
}
