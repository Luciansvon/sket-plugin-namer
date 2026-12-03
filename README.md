# pulgin-namer

SketchUp Ruby extension with group naming, a viewport hover HUD for names and dimensions, and an Eye panel for showing and hiding groups and components.

## Target users and scope

- **Target users:** SketchUp interior designers, woodworkers, and architectural modelers working with nested groups and components.
- **Covered:** Batch and sequential naming, viewport hover dimension and clearance HUD, 3-stage visibility control across nested hierarchies, model health diagnostics, and LayOut tag synchronization.
- **Not covered:** Cloud model hosting, photorealistic rendering engines, or external ERP backends.

## Build and test

```powershell
# Verify project structure, LF line endings, and audit compliance
powershell -NoProfile -ExecutionPolicy Bypass -File tests/verify_scaffold.ps1

# Package SketchUp extension (.rbz) into .artifacts/
New-Item -ItemType Directory -Path .artifacts -Force | Out-Null
Compress-Archive -Path src/pulgin_namer.rb, src/pulgin_namer -DestinationPath .artifacts/pulgin_namer.zip -Force
Move-Item .artifacts/pulgin_namer.zip .artifacts/pulgin_namer.rbz -Force
```

## Open Pulgin Namer in SketchUp

Install the latest `.rbz` using Extension Manager and restart SketchUp after updating. The **Pulgin Namer** toolbar appears on first launch. On Windows, use **View → Toolbars → Pulgin Namer** to show it again.

- **Eye** opens the visibility panel. Click an object name to frame that instance, including objects nested inside components. SketchUp 2023 and later also show a viewport label with its name and dimensions. The separate visibility button shows or hides the object. Use **Refresh** after switching models or editing visibility outside the panel.
- **Crosshair** activates the Hover HUD.

## Shared infrastructure

This repository calls the B.I.M.A-DEV-INFRA repository audit, pinned to `07ab3086e79a8daff13f225fd587d4cd5fea75ba`:

- policy: `.bima/audit.json`
- workflow: `.github/workflows/bima-shared-audit.yml`

Keep the workflow reference and the `infra-ref` input at the same reviewed commit; update both together.

## SketchUp MCP integration

Install this RBZ and the integration build of SketchUp MCP in the same SketchUp Desktop instance. Start **Extensions → SketchUp MCP → Start Bridge** and run the Python MCP server from the matching checkout. [Plugin-MCP-Sket](https://github.com/Luciansvon/Plugin-MCP-Sket)

Call `get_model_info`, then `list_groups` to get a `group_id`. Pass both `model_id` and `group_id` to these tools.

| Tool | Action |
|---|---|
| `pulgin_namer_inspect_group` | Read the group's name, dimensions in model units, and visibility. |
| `pulgin_namer_rename_sequence` | Set a name from `prefix`, `index`, and optional `digits`. `Pintu_` and `3` produce `Pintu_03`. |
| `pulgin_namer_set_visibility` | Pass `visible: true` for Solid or `visible: false` for Hidden. |

The tools address top-level groups. The two editing tools respect MCP read-only mode and locked groups. Each edit has a SketchUp Undo step.

## Documentation

- [Architecture](ARCHITECTURE.md)
- [Feature Blueprint](docs/FEATURE-BLUEPRINT.md)
- [Incidents](INCIDENTS.md)
