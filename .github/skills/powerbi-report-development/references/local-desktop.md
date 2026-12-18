# Local Desktop Loop (Power BI Modeling MCP and Preview Bridge)

Iterate against the model open in Power BI Desktop instead of publishing to a workspace. Observed with the `powerbi-modeling-mcp` server and `powerbi-report-author` 0.5.0; check anything surprising against the tools' own `Help` output.

Desktop has two separate local connections:

- **Power BI Modeling MCP** (`powerbi-modeling-mcp`): reads and edits the live model, runs DAX, runs transactions, refreshes tables.
- **Preview bridge** (`powerbi-report-author preview --host desktop`): status, reload from disk and page screenshots.

Neither writes the project files. Files change only when Desktop saves, or when someone edits them directly.

## Terms (not the same as git)

| Layer | What it is | Changed by |
| --- | --- | --- |
| Git | History, working tree, staging | `git add`, `git commit` |
| Files on disk | The PBIP: TMDL and PBIR JSON | Direct edits, helpers, Desktop **Save** |
| Live model | The model held in Desktop's memory | Modeling MCP tools, reload, refresh |
| Transaction | A temporary batch of edits to the live model | `transaction_operations` (Begin, Commit, Rollback) |

"Commit the transaction" applies staged edits to the live model. It does not touch files or git. Say "git commit" or "transaction commit" in full.

## Setup (the user does this)

- **Modeling MCP licence**: the user reads and accepts the EULA. An agent must not accept it unprompted.
- **Desktop**: File > Options and settings > Options > Security > enable external tool access through secure local APIs.
- **Bridge CLI** (Node 20 or later): `npm install -g @microsoft/powerbi-report-authoring-cli@latest`, then `powerbi-report-author --version`.
- **Open the `.pbip` in Desktop.** Connect with `ListLocalInstances`, then `Connect` using the `localhost:<port>` connection string it returns. The port changes every time Desktop starts, so list again after any restart and never commit it.
  - `ListLocalInstances` returns one entry per running instance: process id, port, connection string and the Desktop window title (the project name). When several instances are open, choose by that title, not by position. (Only seen with a single instance so far.)
  - The preview bridge doesn't use the port: it finds the Desktop window from the report folder, and `status` reports a `hostInstanceId` (the Desktop process id), which also changes on restart.
- Launching Copilot from Desktop writes `.github/instructions/pbicontext.instructions.md` (connection details) and a `.gitignore` into the project. Both are throwaway and ignored. The file is removed when Desktop restarts and its port goes stale, so don't rely on it after the first connection.
- **To test on a copy, copy the project folder in Explorer and open the copy's `.pbip` directly. Don't use Save As.** After a Save As, the Desktop process still belongs to the original project: bridge reloads report success but change nothing, and the original is what gets reloaded. (If you rename a copy, rename the `.pbip`, `.Report` and `.SemanticModel` together, or the bridge can't find the report.) The process command line shows which project a Desktop has open: `Get-CimInstance Win32_Process -Filter "Name='PBIDesktop.exe'"`.

## One writer at a time

Desktop (with the tools) or the files, never both with unsaved work.

- Before editing files: save or discard in Desktop, then git commit.
- Before using the tools: files git-committed, no file edits in flight.
- The plugin's preview protocol treats `details.hasUnsavedChanges: true` as a hard stop for reloading. A transaction commit, a refresh and model processing all set it. Ask the user to save or discard; never save or drive the Desktop window yourself.

## Checking values with DAX

- `dax_query_operations` `Execute` returns values; `Validate` checks syntax only.
- **Test a measure before changing the model** with an inline definition: `DEFINE MEASURE 'Table'[Name] = <expression> EVALUATE ...`. It needs no transaction and leaves nothing behind. It covers measures only; a new column or relationship has to be committed to be seen.
- When a column comes from source data, compare its counts with the same counts in SQL.
- Some operations return no output on success (`Create` outside a transaction, `Rollback`, `Delete`, a transaction `Commit`). Always read back with `Get` or `List`.

## Editing the live model

- By default each operation runs in its own transaction and commits.
- An explicit transaction batches edits and undoes them: `Rollback` restores the model and leaves Desktop clean.
- **Nothing is processed until the transaction commits.** Inside an open transaction the object exists (`Get` finds it) but DAX can't see it and `Validate` fails; the tool warns "DAX validation deferred".
- **Read back `state` and `errorMessage` after the commit.** A measure with bad DAX still commits, with `state: SemanticError`; fix or delete it straight away.
- For small metadata edits (descriptions, formats, folders), prefer the tools to editing files and reloading: a live update keeps the table's data (see below).
- Test objects: hidden, named with a `ZZ ` prefix, deleted afterwards, then `List` to confirm and check `hasUnsavedChanges`.
- **Pass `connectionName` on every call**, especially when the connect and the next call are issued together: the tools otherwise report no last-used connection.
- **Calculated columns**: create with `column_operations` (`expression`, `dataType`, `tableName`), then run `RefreshWithXMLA` `Calculate`. Until then a query fails with "needs to be recalculated or refreshed". Check the values with DAX (a count of `Has Question Link` matched the SQL count exactly). Bad DAX is kept with `state: SemanticError`, like measures: read back and delete it.
- **Relationships** (`relationship_operations`): a second active relationship between the same two tables is rejected with a clear message and rolled back; create it with `isActive: false` instead. **Pass an explicit GUID `name`**: left blank, the tool names it from the tables and columns (`Action_Due Date_Date_Date`), where Desktop and `tmdl.add_relationship` use GUIDs.
- **Pass `lineageTag`** on new objects if you want the repo's deterministic tags (`tmdl.tag`); the tools otherwise use random ones.
- **Bulk edits** take a list and can run in one transaction, so a whole batch can be undone with `Rollback` (tested: folder and format changes on several measures, a rename, and a data source change on seven partitions, each restored exactly, with row counts unchanged).
  - **Rename** a measure rewrites the DAX of the measures that use it, as in Desktop. Read a dependent back to check.
  - **Data source swap**: the samples have no shared parameter or named expression; every table's partition carries its own `Sql.Database(...)`. Change a model's server and database with `partition_operations` `Update` (one `expression` per partition, `name` and `tableName` set) in one transaction. The tool warns that column mappings aren't updated, which doesn't matter for a server change. Don't refresh after a trial swap, and use `Rollback` to put it back. Prefer to avoid saving a swapped source into the repo.
- **A `Connect` after a reload adds a second connection** named with a " 2" suffix (the old one stays listed). Use the new name.
- Edits reach the files only on a Desktop save, which also adds `"MCP-PBIModeling"` to `PBI_ProTooling` in `model.tmdl`. Commit it with the save (see [Desktop round-trips](./desktop-round-trips.md)). The saved diff for a new column and a relationship was minimal (CRLF, no reordering or other churn). The only difference from a helper-written column is that the tool's lacks the `annotation SummarizationSetBy = Automatic` line, which is harmless.

## Reloading files into Desktop

Run `status` first and continue only on explicit `hasUnsavedChanges: false`.

- **A reload that reports success may not have been applied.** Confirm with something visible: a screenshot of the change, or a DAX read-back for a model change.
- `powerbi-report-author validate` currently reports pre-existing theme errors and slicer-height warnings on the sample reports, and skips schema checks when it can't fetch the schemas. Look only for findings in files you changed.
- **PBIR only**: `--reload`.
- **TMDL or other model files**: `--reload-with-model`, once, then process and verify. Three things to expect:
  1. **Reconnect the modeling connection** (`Disconnect`, `Connect`). The old connection kept returning the previous metadata, so a successful reload looked like a failed one.
  2. **A table whose own properties changed in the file (e.g. its description) loses its imported data** on reload, and so does every other table you changed that way in the same reload; tables you didn't change keep theirs. Calculated columns that read the emptied table (for example a label looked up with `RELATED`) then fall back to wrong values, and Desktop shows "calculated objects need to be manually refreshed" and "tables have incomplete or no data". `RefreshWithXMLA` `Calculate` alone did not bring the data back (tested twice); a targeted `Full` refresh of each changed table (`table_operations` `RefreshWithXMLA`, one call per table) did, restoring every row count. Verify with DAX row counts against a baseline taken before the reload.
     - **Not affected** (tested, rows unchanged): editing a measure in a file, or a calculated column inside a data table (e.g. a description). These apply live with no refresh needed. Only table-level changes need the refresh.
  3. **Page screenshots can look fine while this is wrong**, if the page doesn't use the affected column.
- Local refresh uses the credentials Desktop already holds and has no Pro refresh limit. Refresh only the tables that changed.
- Do not reload again while Desktop has unsaved changes. Ask the user to save or discard first.

## Screenshots

- `preview "<folder>" --host desktop --screenshot "<dir>\page.png" --page <id>` is a **warm capture** of the window as it is: it does not reload from disk. Reload first (separately) when files changed. Page ids come from `preview-pages "<folder>"`.
- Capture into a temporary folder outside the repo (under Local Application Data, `Power BI Report Authoring\Screenshots`), review the image, then delete the folder. Screenshots can contain data, so never write them into the project or a synced folder.
- The bridge captures; it does not click. Test drillthrough, Back and other interactions in the browser (see [Dev workspace](./dev-workspace.md)).
- **`--all-pages`** captures every page into a folder in one call (six pages took about 17 seconds, one PNG per page named after the page, no failures), without reloading. Review pages that depend on a selection (a drillthrough target) with care: they render in their unselected state.

## What this does not replace

- **A final check in the service** before release. Desktop and the service differ: locale-dependent date formats, query limits, and how the published report behaves.
- **`pbir.py` and `tmdl.py`** for generating report pages and for diagram pages. `diagramLayout.json` is not part of the live model, so the model tools never touch it, and the model docs and CI read it.
- **Git review.** Review the saved files with `git diff`, not the live session.

## Not tried yet

Measure-only and calculated-column file edits are safe to reload (see above); a two-table change has been tested only for table descriptions. Not yet tried: a larger model, a swap that is refreshed and kept (only trial swaps with rollback were tested), and trace and performance tools. The bridge returned `HOST_UNAVAILABLE` once from a healthy Desktop right after local refreshes (the modeling connection still worked) and was fine the next day; cause unknown.
