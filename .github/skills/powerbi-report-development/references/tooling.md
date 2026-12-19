# Tooling: Preflight, Baseline and Review

The local Desktop loop depends on tools that change quickly (the plugin is at 0.x). This page says how to check they are present, which versions this skill was written against, and how to review the skill when they move.

## What the local loop needs

- **The `powerbi-authoring` plugin** (source: `https://github.com/microsoft/skills-for-fabric`), which provides:
  - the skills `semantic-model-authoring` and `powerbi-report-cli` (generic tool workflows and the preview protocol);
  - the `powerbi-modeling-mcp` server (live DAX, model edits, refresh).
- **The `powerbi-report-author` CLI** (the preview bridge): `npm install -g @microsoft/powerbi-report-authoring-cli@latest`. Needs Node 20 or later.
- **Power BI Desktop** with the external tool access setting on (File > Options and settings > Options > Security) and the project's `.pbip` open.

## Preflight (once per session, before the first local-loop step)

1. Run `Tools/PowerBI/Get-ToolingVersions.ps1`. It prints installed and latest versions and shows `MISSING` for anything absent. Read-only.
2. Check the pieces a script can't see: the two plugin skills are in the session's skill list, and the modeling tools exist (search for "powerbi modeling", then `connection_operations` `ListLocalInstances`).
3. Compare the installed versions with the baseline below.

**If something is missing, say so plainly and say what it affects. Don't improvise around it.**

| Missing or failing | Effect | Tell the user |
| --- | --- | --- |
| Plugin or its skills | The generic tool workflows aren't available; this skill's essentials still apply | Install the `powerbi-authoring` plugin |
| Modeling MCP tools, or `ListLocalInstances` finds nothing | No live DAX, model edits or local refresh | Install or enable the plugin's MCP server, and open the `.pbip` in Desktop |
| `powerbi-report-author` | No reload or screenshots | Install the CLI (above); until then ask the user to reload and look in Desktop |
| Bridge returns `HOST_UNAVAILABLE` | Report preview unavailable | Open this project's `.pbip` in Desktop and enable external tool access |
| EULA not accepted | Modeling tools refuse to run | The user must read and accept it; never accept it for them |

When local tooling can't be made available, carry on with the file helpers and the [workspace](./dev-workspace.md) approach.

## Baseline

This skill's local-loop guidance was written and tested against:

| Item | Version |
| --- | --- |
| `powerbi-authoring` plugin | 0.3.26 |
| Skill `powerbi-report-cli` | 1.0.5 |
| Skill `semantic-model-authoring` | no version (compare by reading its `SKILL.md`) |
| `powerbi-report-author` CLI | 0.5.0 |
| `powerbi-modeling-mcp` server | 1.0.1 (the plugin runs it as `@latest`, so it can change without a plugin update) |
| Power BI Desktop | 2.161.851.0 |
| Reviewed | 2026-12-18 |

**Suggest a review, once, when:** a component's major or minor version differs from the baseline (for example plugin 0.4.x, CLI 0.6.x, MCP 2.x), or the reviewed date is more than a month old. Say that this skill may be out of date, and carry on. **A patch-level difference isn't a reason to stop or to mention:** the plugin releases about weekly (0.3.24, 0.3.25 and 0.3.26 were a week apart), so patch releases are normal. The risk is that a behaviour recorded here has changed.

## Reviewing the skill

Review when a component's major or minor version differs from the baseline, when the reviewed date is over a month old, or when a tool behaves differently from this guidance.

1. Run `Get-ToolingVersions.ps1` and note what moved.
2. Read what changed upstream: `gh api "repos/microsoft/skills-for-fabric/commits?path=plugins/powerbi-authoring&per_page=20"`, and the plugin's `SKILL.md` and reference files.
3. Re-check the claims below on a scratch copy (see [Local Desktop loop](./local-desktop.md), test copies).
4. Update [Local Desktop loop](./local-desktop.md) where a claim changed, or delete guidance the plugin now covers.
5. Update the baseline and the reviewed date here, and commit.

### Claims worth re-checking

These come from testing, and several differ from the plugin's own guidance:

- After `--reload-with-model`, a table whose own properties changed in the file loses its data, and `Calculate` alone doesn't restore it (the plugin prescribes `Calculate`).
- After a Save As, the bridge still belongs to the original project.
- After a reload, the old modeling connection returns stale metadata, and a new `Connect` gets a " 2" suffix.
- Objects in an open transaction can't be queried until commit; bad DAX still commits with `state: SemanticError`.
- Tool-created relationships get a name built from the columns, and new objects get random lineage tags, unless you pass them.
- A Desktop save after tool use adds `"MCP-PBIModeling"` to `PBI_ProTooling` in `model.tmdl`.
- `validate` reports pre-existing theme errors on the sample reports, and the bridge can't click.
