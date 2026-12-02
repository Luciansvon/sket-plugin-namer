# Project Incidents

Project-specific incidents stay in this repository unless promoted to `B.I.M.A-DEV-INFRA/docs/incidents/GLOBAL-KNOWN-ISSUES.md` under global criteria.

## Incident format

```md
## INC-0001 - Short title

Status: Open | Investigating | Mitigated | Resolved
First observed: YYYY-MM-DD
Affected version/commit:
Environment:
Related issue/PR:

### Symptom
What happened.

### Reproduction
Minimal reproducible steps.

### Evidence
Logs, screenshots, workflow runs, metrics, artifacts.

### Root cause
Confirmed cause. Do not guess.

### Fix
Corrective change.

### Validation
How the fix was proven.

### Recurrence risk
What could make it happen again.

### Global promotion check
- [ ] Same root cause seen in another project
- [ ] Root cause belongs to shared infrastructure
- [ ] Shared prevention/change required
```

---

## INC-0001 - Pulgin Namer available only through Extensions

Status: Mitigated
First observed: 2026-12-03
Affected version/commit: v0.1.0
Environment: SketchUp Desktop

### Symptom

Opening the Eye panel or activating the Hover HUD required navigating the Extensions submenu.

### Root cause

The extension registered menu items without registering a SketchUp toolbar. The Eye dialog also lacked an initial callback to list model entities and reused the closed dialog.

### Fix

Register a Pulgin Namer toolbar with shared menu commands. Request model data from the dialog on load and create a fresh dialog when reopened.

### Validation

The Cloud checks exercise command registration, the dialog lifecycle, and panel state. The toolbar still needs a live check in SketchUp Desktop.
