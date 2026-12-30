# ImgFlow Studio

A self-contained, native macOS (SwiftUI + Apple Silicon MLX) creative studio for local AI image generation, multi-image editing, diffusion upscaling, instant Apple Vision background removal, and native 24-Hour Dynamic macOS Wallpapers.

## Zero-Terminal Setup (No Ollama, No Homebrew, No Account Needed)

ImgFlow Studio runs directly on Apple Silicon via Apple MLX — **it does not require Ollama, Docker, Homebrew, Xcode, or Terminal**.

1. Open `ImgFlowStudio.dmg` and drag **ImgFlow Studio** into **Applications**.
2. Launch **ImgFlow Studio** — the First-Run Setup Wizard opens automatically and detects your Mac's Apple Silicon chip and RAM.
3. Click **Set Up Everything Automatically**. The app uses its bundled `uv` runtime to install Python 3.12 + Apple MLX + `mflux`, downloads a RAM-matched starter AI model locally, verifies your GPU runtime, and drops you straight into creating images.

## Highlights

- **9 Local Apple MLX Models (100% Capability-Verified against `mflux 0.25.0`):**
  - **FLUX 3 Image Klein** (Flagship all-rounder, lighting, text, 1–10 image editing, LoRA)
  - **FLUX.2 Klein 4B & 9B** (Ultra-fast 4-step generation, img2img, multi-image editing, LoRA)
  - **Qwen-Image 2.1 & Turbo** (Complex prompts, negative prompts, guidance, img2img, editing, LoRA)
  - **Ideogram 4.6** (Typography, posters, logos, graphic layout, reference editing)
  - **Krea 2 Turbo** (Studio photorealism, guidance, img2img, LoRA, tiled VAE)
  - **Z-Image Turbo** (Ultra-fast 9-step drafts, img2img, LoRA)
  - **DreamLite** (Compact fast generator & editor for 16–24 GB Macs)
- **General-Purpose Studio Controls:** Any aspect preset (`1:1`, `16:9`, `9:16`, `3:2`, `4:5`, `4:3`, `21:9`, `32:9`) or custom `W×H`, single-load multi-seed batching (`1–8` images), quantization (`bf16`, `8-bit`, `6-bit`, `5-bit`, `4-bit`), steps, capability-aware guidance & negative prompt, Img2Img init image + strength, Multi-LoRA stacking, optional Live Step-by-Step Preview, Style Modifier chips, Starter Recipes, and Saved Prompt Presets.
- **Edit & Compose (1–10 Images):** Multi-image reference editing with interactive Before/After drag slider + Side-by-Side mode.
- **Interactive Brush Inpainting Studio:** Paint masks directly over any image (Brush, Eraser, Undo/Redo, Invert Mask) and regenerate seamlessly with **FIBO 2 Edit Turbo (8-step)** or **FLUX.1 Fill (20-step)** — both ungated.
- **Multi-Model Bakeoff ("Compare Models"):** Run 2–4 models side-by-side on the exact same prompt and seed to compare realism, lighting, and typography in one click.
- **Real-Time CoreImage Photo Finishing & Film Looks:** Live non-destructive Exposure, Contrast, Saturation, Vibrance, Warmth, Sharpness, Vignette, Apple Auto-Enhance, and 6 1-click film looks (`Kodak Warm`, `Cinema Teal`, `Crisp Vivid`, `Noir B&W`, `Matte Editorial`).
- **SeedVR2-7B & 3B Diffusion Upscaling:** Restores genuine photographic texture with softness and exact display-fit controls.
- **Local MLX Video Studio (LTX-2 + Wan 2.2):**
  - **LTX-2 Distilled & Dev:** Native synchronized **Video + Audio** (`--audio`), Start Frame + End Frame Image-to-Video morphing, Gemma prompt enhancement, and two-stage HQ pipelines.
  - **Wan 2.2 TI2V-5B & I2V-A14B MoE:** Cinematic 720p Text-to-Video and Image-to-Video directly from pre-converted MLX Hugging Face weights with UniPC/DPM++/Euler schedulers.
  - **One-Click Animate & Frame Extraction:** Send any image straight into Video Studio as a Start Frame, play `.mp4` videos natively (`AVKit`) with real thumbnails & durations in Gallery, and extract full-res PNG frames from any video.
  - **Native macOS Polish:** Live **Dock Icon Progress Bar**, live step ETA, Gallery **★ Favorites**, Queue **Retry & Load Settings**, and synchronous subprocess cleanup on quit.
- **Native Zero-Download Tools:**
  - **Instant Apple Vision Background Removal** (`VNGenerateForegroundInstanceMaskRequest` on Neural Engine → transparent PNG).
  - **24-Hour Dynamic Wallpaper Studio & Interactive Clock Player:** Generates pixel-aligned 4- or 6-phase cycles, packs native `apple_desktop:h24` `.heic` wallpapers in Swift (`ImageIO`), syncs directly into macOS System Settings → Wallpaper → Your Photos, and lets you scrub Dawn → Day → Sunset → Night live.
  - **Zoom & Pan Lightbox**, **Quick Export & Resize Sheet** (PNG/JPEG/HEIC/TIFF), **Drag-Out to any macOS app**, **120fps Cached Gallery** with full EXIF recipe restoration, and **Hardware-Aware Low-RAM Mode**.
- **Self-Contained & Shareable:** Bundles a signed standalone `arm64` `uv` binary inside `Contents/Resources/bin/uv` so any Apple Silicon Mac can install Python 3.12 + MLX + `mflux` in one click via the first-run onboarding sheet — zero Terminal or Homebrew required.

## Build, Sign & Package

```bash
# Run unit tests
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test

# Build release, code-sign with your Apple Developer certificate, install to /Applications, and build ImgFlowStudio.dmg
./scripts/build-app.sh --require-signed --install --dmg

# For Gatekeeper-free public distribution (requires a Developer ID Application cert in Keychain)
./scripts/build-app.sh --require-signed --dmg --notarize <notarytool-profile>
```
