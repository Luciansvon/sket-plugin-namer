# Project Architecture

## Project identity

- Name: `pulgin-namer`
- Repository: `local/sket-plugin-mcp/pulgin-namer`
- Type: SketchUp Desktop Ruby Extension (`.rbz`) with `HtmlDialog` UI
- Platforms: Windows 10/11, macOS (SketchUp Pro 2022-2026)
- Primary runtime/toolchain: SketchUp Embedded Ruby 2.7 / 3.2, HTML5/CSS3/Vanilla JS (`UI::HtmlDialog`)

## System overview

```text
SketchUp Viewport (Mouse Hover / Hotkeys / Selection)
  |
  +---> [Viewport HUD Tool] (Sketchup::Tool + view.draw overlays)
  |       |
  |       +---> [Inspector Engine] (Bounds, nested path, laser clearance, ergonomics)
  |       +---> [Namer Engine] (Template batch rename, barcode scanner, tag sync)
  |       +---> [Health Scanner] (Reversed faces, heavy meshes, loose geometry, clipping)
  |
  +---> [Eye Visibility Panel] (UI::HtmlDialog <-> Ruby JSON bridge)
          |
          +---> [Visibility Manager] (Solid / Ghost / Hidden, deep unhide, A/B switch, presets)
```

## Major components

| Component | Responsibility | Technology | Notes |
|---|---|---|---|
| `src/pulgin_namer.rb` | Extension registration entry point | SketchUp Ruby API | Registers `SketchupExtension` in Extension Manager |
| `src/pulgin_namer/main.rb` | Commands, menus, toolbars, shortcuts | SketchUp Ruby API | Bootstraps modules and `HtmlDialog` bridge |
| `src/pulgin_namer/viewport/hud_tool.rb` | Real-time cursor tracking and 3D overlays | `Sketchup::Tool` + `view.draw` | Draws hover HUD, clearance lasers, and radial pie menu |
| `src/pulgin_namer/core/inspector.rb` | Geometry bounds, hierarchy path, ergonomics | Ruby (`Geom::BoundingBox`, raytest) | Computes WxDxH, floor/wall gap, and dimension checks |
| `src/pulgin_namer/core/namer.rb` | Sequential and pattern-based group naming | Ruby (`Sketchup::Group` / `ComponentInstance`) | Supports `[Category]_[WxDxH]_[Seq]` and tag sync |
| `src/pulgin_namer/core/visibility_manager.rb` | 3-stage visibility and preset state | Ruby + model attribute dictionaries | Manages Solid, Ghost Wireframe, Hidden, and A/B options |
| `src/pulgin_namer/core/health_scanner.rb` | Model hygiene and performance diagnostics | Ruby entity traversal | Detects reversed faces, loose geometry, and distant outliers |
| `src/pulgin_namer/ui/eye_panel.*` | Outliner-free visibility and filter panel | HTML5, CSS3, Vanilla JS | Communicates via `window.sketchup` callbacks |

## External dependencies

- APIs: SketchUp Ruby API (`Sketchup`, `UI`, `Geom`, `Sketchup::Tool`, `UI::HtmlDialog`)
- Services: None (100% offline local execution)
- Hardware: Desktop GPU supporting SketchUp OpenGL/Metal viewport
- Storage: Local `.skp` attribute dictionaries and user JSON preferences
- Models/assets: Active SketchUp model entities

## Build / test / release interface

- Build command: `Compress-Archive` packaging `src/pulgin_namer.rb` and `src/pulgin_namer/` into `.artifacts/pulgin_namer.rbz`
- Lint command: `rubocop src/` (when Ruby toolchain is installed) + `tests/verify_scaffold.ps1`
- Unit test command: `ruby -Isrc tests/test_core.rb` (or `tests/verify_scaffold.ps1` offline structural check)
- Integration test: Use `tests/test_integration.py` from the matching Plugin-MCP-Sket checkout, with `BIMA_TEST_PULGIN_NAMER_SRC` pointing to this project's `src` folder. Run a live check in SketchUp Desktop with both RBZ packages installed.
- Benchmark command: Entity traversal timing on 50,000+ face `.skp` fixture
- Artifact path: `.artifacts/pulgin_namer.rbz`
- Runner requirements: Windows or macOS with PowerShell 5.1+ (optional Ruby 3.2+ for headless unit tests)

## Constraints

- Hardware: Must maintain smooth viewport frame rates during `onMouseMove` hover raycasts
- OS: Cross-platform path handling (`File.join`) for Windows and macOS
- Memory: Cache bounding boxes and entity counts by `entityID` to avoid GC spikes on mouse move
- Network: Zero external network calls required at runtime
- Security: Sanitize all strings passed between Ruby `execute_script` and `HtmlDialog` JSON payloads
- Offline requirements: Full functionality offline

## B.I.M.A-DEV-INFRA integration

Shared workflows used:

- `Luciansvon/B.I.M.A-DEV-INFRA/.github/workflows/repository-audit.yml@07ab3086e79a8daff13f225fd587d4cd5fea75ba`

Project-specific adapters/config:

- `.bima/audit.json` enforcing required governance files and 1 MB max file size
- `.gitattributes` enforcing LF line endings for deterministic file hashing

## Architecture decisions

- ADR-0001: Use `Sketchup::Tool` with `view.draw` for zero-latency viewport HUD overlays instead of heavy DOM overlays per object.
- ADR-0002: Store Ghost Wireframe state and visibility presets inside non-destructive model attribute dictionaries (`pulgin_namer`) so `.skp` saves preserve state cleanly.
