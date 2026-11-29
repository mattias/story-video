# story-video

A [Claude Code](https://docs.claude.com/en/docs/claude-code) skill that turns a short **Japanese practice story** into an illustrated video for language learners:

- **one image per sentence** that shows what the sentence says, generated locally with ComfyUI + SDXL;
- the **same characters** from the first image to the last;
- **small effects**: each image slowly zooms or pans, and images crossfade into each other;
- your own **narration WAV** (any Japanese TTS) as the audio;
- **Japanese subtitles as a separate `.srt`** next to the MP4, synced with Anki Miner. They are never burned in, so load them only when you want them.

It works for learners of Japanese whatever their native language: Claude talks to you in your language, and the story and subtitles stay in Japanese.

## Install

Copy `skills/story-video` into your project's `.claude/skills/` (or `~/.claude/skills/` for every project):

```powershell
git clone https://github.com/mattias/story-video
Copy-Item -Recurse story-video\skills\story-video $HOME\.claude\skills\
```

Then ask Claude Code something like *"make a video of this story"*.

## Requirements

- Windows, PowerShell 7 (`pwsh`), an NVIDIA GPU (SDXL wants about 8 GB VRAM or more)
- [ComfyUI](https://github.com/comfyanonymous/ComfyUI) Windows portable build. Set `COMFYUI_ROOT` to its folder (default `C:\ComfyUI_windows_portable`).
- [SDXL base 1.0](https://huggingface.co/stabilityai/stable-diffusion-xl-base-1.0) (`sd_xl_base_1.0.safetensors`) in `ComfyUI\models\checkpoints`
- ffmpeg and ffprobe on PATH
- Anki Miner (for `AnkiMiner.exe --api sync`) to time the subtitles, or any other way to make an `.srt` with one cue per sentence

## Scripts

| Script | What it does |
|---|---|
| `comfy.ps1 -Action start\|stop\|status` | Runs the local ComfyUI server |
| `sync_srt.ps1 -Wav story.wav -Txt story.txt` | Writes `story.srt` (one cue per line of the .txt) through Anki Miner's audiobook sync |
| `gen_images.ps1 -Dir <work> [-Only 02,07] [-Variants 3]` | One SDXL image per scene in `scenes.json` |
| `sheet.ps1 -Dir <work>` | Contact sheets (`sheet.png`, `variants.png`) for checking the images |
| `assemble.ps1 -Dir <work> -Out "<title>.mp4"` | Images + WAV → 1080p MP4 with slow zoom/pan and crossfades (`-Still` for plain cuts), plus `<title>.srt` beside it |

`scenes.example.json` shows the picture-script format: a shared style, a fixed cast, and one prompt per subtitle cue.

## License

MIT
