# ImgFlow Studio

Native macOS SwiftUI studio for Apple Silicon local image generation, multi-reference editing, diffusion super-resolution, and native 24-Hour Dynamic `.heic` wallpapers powered by **FLUX 3 Image Klein**, **FLUX.2 Klein**, **Qwen-Image 2.1**, **Z-Image Turbo**, and **SeedVR2-7B / 3B** (Apple MLX).

## Features
- **Generate:** Any aspect ratio (`1:1`, `16:9`, `9:16`, `3:2`, `4:3`, `21:9`, `32:9`, or custom `W×H`), model selector, `Q8`/`Q6`/`Q4` quantization, steps, guidance, seed control, batch count (1–8), LoRA support, negative prompt, PNG/JPEG/HEIC output, and optional **SeedVR2-7B** diffusion upscaling.
- **Edit & Compose:** Drop 1–10 reference images to relight, restyle, or compose with FLUX 3 / FLUX.2 / Qwen Edit + interactive Before/After slider.
- **Upscale & Restore:** Standalone **SeedVR2-7B / 3B** diffusion upscaler with softness control and exact-dimension fit.
- **24H Dynamic Wallpaper Studio:** Auto-detects display pixel resolution, generates pixel-aligned 4-phase or 6-phase cycles, packs native macOS `apple_desktop:h24` `.heic` files in pure Swift (`ImageIO`), applies to desktop, and syncs into System Settings → Wallpaper → Your Photos.
- **Self-Contained & Shareable:** Bundles standalone `uv` (`Contents/Resources/bin/uv`) so any Apple Silicon Mac can install the local MLX runtime in one click inside the app with zero Homebrew, Python, or Terminal setup.

## Build, Sign & Share
```zsh
# Build, test, sign with Apple Developer cert, install to /Applications, and build DMG
./scripts/build-app.sh --require-signed --install --dmg

# For Gatekeeper-free external distribution (requires "Developer ID Application" cert in Keychain):
./scripts/build-app.sh --require-signed --dmg --notarize <notarytool-profile>
```
