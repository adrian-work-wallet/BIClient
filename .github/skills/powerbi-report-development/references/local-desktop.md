# Local Desktop Loop (Modeling MCP and Preview Bridge)

Check and change the model open in Power BI Desktop instead of publishing to a workspace. This is the default way to verify work in this repo.

It builds on the plugin's `semantic-model-authoring` and `powerbi-report-cli` skills, which cover how to use the tools and the preview protocol. This page adds what they don't: this repo's conventions and the traps found in testing, some of which differ from the plugin. Check the tools are present and current first: [Tooling](./tooling.md).

Desktop has two separate local connections:

- **Modeling MCP** (`powerbi-modeling-mcp`): reads and edits the live model, runs DAX and transactions, refreshes tables.
- **Preview bridge** (`powerbi-report-author preview --host desktop`): status, reload from disk, page screenshots.

Neither writes the project files. Files change only on a Desktop save or a direct edit.

## Terms (not the same as git)

| Layer | What it is | Changed by |
| --- | --- | --- |
| Git | History, working tree, staging | `git add`, `git commit` |
| Files on disk | The PBIP: TMDL and PBIR JSON | Direct edits, helpers, Desktop **Save** |
| Live model | The model in Desktop's memory | Modeling tools, reload, refresh |
| Transaction | A batch of edits to the live model | `transaction_operations` |

"Commit the transaction" applies edits to the live model only; it touches no files or git. Say "git commit" or "transaction commit" in full.

## Setup and connections

- **The user** accepts the modeling MCP licence (an agent must not), turns on Desktop's external tool access, and opens the `.pbip`.
- **Connect**: `ListLocalInstances` returns one entry per Desktop (process id, port, connection string, window title = project name). Choose by title, then `Connect` with the string it returns. The port changes on every Desktop start, so list again after a restart and never commit it.
- **Pass `connectionName` on every call.** A `Connect` after a reload adds a second connection with a " 2" suffix; use the new name.
- **The bridge doesn't use the port.** It finds Desktop from the report folder; `status` reports a `hostInstanceId` (the process id).
- Launching Copilot from Desktop writes `.github/instructions/pbicontext.instructions.md` (connection details) into the project. It is ignored and goes stale when Desktop restarts.
- **Test on a copy** by copying the project folder in Explorer and opening the copy's `.pbip` directly. **Don't use Save As**: the Desktop process stays attached to the original project, so bridge reloads report success but change nothing. If you rename a copy, rename the `.pbip`, `.Report` and `.SemanticModel` together, or the bridge can't find the report. `Get-CimInstance Win32_Process -Filter "Name='PBIDesktop.exe'"` shows which project each Desktop has open.

## One writer at a time

Desktop (and the tools) or the files change the project, never both with unsaved work. This is compatible with the plugin's "don't mix modes in one change": switch only between changes, after a save and a git commit.

- Before editing files: save or discard in Desktop, then git commit.
- Before using the tools: files git-committed and no file edits in flight.
- A transaction commit, a refresh and model processing set `hasUnsavedChanges`, and the bridge won't reload while it's true. Ask the user to save or discard; never save or drive Desktop yourself.

## Editing the live model

- **Try DAX first** with an inline `DEFINE MEASURE`. Objects in an open transaction can't be queried until commit, and the tool says "validation deferred".
- **Read back `state` and `errorMessage` after committing.** Bad DAX still commits, with `state: SemanticError`. Several operations (`Create` outside a transaction, `Rollback`, `Delete`, a transaction `Commit`) return no output at all, so always read back with `Get` or `List`.
- **Transactions batch and undo.** Bulk edits (folders, formats, renames, data sources on many partitions) can run in one transaction and `Rollback` restores everything.
- **Calculated columns** need `RefreshWithXMLA` `Calculate` after creation, or queries fail with "needs to be recalculated".
- **Relationships**: a second active relationship between two tables is rejected; create it with `isActive: false`. Pass a GUID `name`: left blank, the tool builds one from the columns, where Desktop and `tmdl.add_relationship` use GUIDs.
- **Pass `lineageTag`** on new objects to keep the repo's deterministic tags (`tmdl.tag`); the tools use random ones.
- **Renaming** a measure rewrites its dependents' DAX, as in Desktop. Read a dependent back.
- **Data source swap**: each table's partition has its own `Sql.Database(...)`, with no shared parameter. Swap a model's server and database with `partition_operations` `Update` (one `expression` per partition) in one transaction; roll back rather than saving a swapped source into the repo. The tool's column-mapping warning doesn't matter for a server change.
- **For small metadata edits (descriptions, formats, folders), prefer the tools to editing files and reloading**: a live update keeps the data.
- **A Desktop save** writes a minimal diff and adds `"MCP-PBIModeling"` to `PBI_ProTooling` in `model.tmdl`; commit it with the save ([Desktop round-trips](./desktop-round-trips.md)).

## Reloading files into Desktop

Run `status` first and continue only on `hasUnsavedChanges: false`.

- **A reload that reports success may not have applied.** Confirm with a screenshot of the change, or a DAX read-back for a model change.
- **PBIR only**: `--reload`.
- **TMDL or other model files**: `--reload-with-model`, then reconnect the modeling tools (the old connection returns stale metadata), then check:
  - **A table whose own properties changed in the file (e.g. its description) loses its imported data**, and so does every other table changed that way in the same reload. Calculated columns that read it then give wrong values. `Calculate` alone does not restore it; **this differs from the plugin's `powerbi-report-cli` guidance**. Run a targeted `Full` refresh of each changed table (`table_operations` `RefreshWithXMLA`) and check row counts against a baseline taken before the reload.
  - Editing a measure, or a calculated column inside a data table, applies live and needs no refresh.
  - Screenshots can look right while this is wrong, if the page doesn't use the emptied table.
- A local refresh uses the credentials Desktop holds and has no Pro refresh limit. Refresh only what changed.
- `powerbi-report-author validate` currently reports pre-existing theme errors and slicer-height warnings on the sample reports and skips schema checks it can't fetch. Look only at findings in files you changed.

## Screenshots

- A capture is **warm**: it shows the window as it is and does not reload. Reload first (a separate call) when files changed. Page ids come from `preview-pages "<folder>"`; `--all-pages` captures every page into a folder in one call.
- Capture into a temporary folder outside the repo, review, then delete it: screenshots can contain data.
- Pages that depend on a selection (drillthrough targets) render unselected. The bridge can't click, so for drillthrough and Back ask the user to try them in Desktop, or use the [workspace](./dev-workspace.md) route.

## Not replaced by this loop

- **`pbir.py` and `tmdl.py`** for generating report pages and diagram pages: `diagramLayout.json` isn't part of the live model, and the model docs and CI read it.
- **Git review**: review the saved files with `git diff`, not the live session.
