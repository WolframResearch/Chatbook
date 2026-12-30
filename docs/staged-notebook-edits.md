# Notebook Edits Without Snapshots

The [notebook tools](notebook-tools.md) edit a hidden snapshot that the front end makes, and show the user each edit in the notebook. The front ends of 15.0 and of the stock 16.0.0 release can't make snapshots. There, notebook editing is a preview that the user turns on in the preferences. The edits of a turn are collected in a hidden copy of the notebook, and the user applies or discards them all at once when the turn has ended.

| File | What it holds |
|---|---|
| `Source/Chatbook/Tools/StagedNotebookEdits.wl` | All of it: the gate `$stagedEdits`, the copies, the proposals, the bar and the review window. `NotebookTools.wl` loads the file, which shares its private context. |
| `Tests/StagedNotebookEdits.wlt` | Its tests. |

Everything else (the tools, their parameters, the cell syntax, the context, the prompt) is the same as with snapshots.

## What the User Sees

Notebook editing is off until the user checks "Let the AI Assistant propose notebook edits" on the Notebooks tab of the preferences, which is labeled "Preview" here (the [`"NotebookEditing"`](settings/setting-groups/tools.md#notebookediting) setting). Until then, chats have NotebookReader, as before the tools, and they don't have the `resource-function-authoring` skill, which edits notebooks (`$notebookEditingSkills` in `Skills.wl`). With it on:

1. While the chat runs, the notebook doesn't change.
2. When the turn ends, a bar at the top right of the notebook says how many cells would be changed, added and deleted, with the buttons **Review**, **Discard** and **Apply**.
3. **Review** opens a read-only window with the changes in the order of the notebook: old cells on red, new cells on green, the changed words marked. It has Discard and Apply too.
4. **Apply** makes all edits, as one Undo step. **Discard** forgets them.
5. The user can go on working while a proposal waits. If they change, move or delete a cell that the proposal edits too, their version stays and that edit is left out. The bar, the review and a notice after Apply say so.
6. If the chat goes on before the user has decided, its next edits are added to the proposal.
7. The bar's menu stops asking for all notebooks, for the session or for this notebook ([`"AutoApplyNotebookEdits"`](settings/setting-groups/tools.md#autoapplynotebookedits)). Then the end of a turn presses Apply itself (not after Stop), and the bar only shows until the click is evaluated.

## How It Works

- **The gate.** `$stagedEdits` is `True` in a desktop kernel with a front end that makes no snapshots. `notebookToolsSupportedQ[]` is then `True` as well, and `notebookEditingPreviewQ[]`, so that the `"NotebookEditing"` setting is off unless the user turns it on.
- **Where the two ways part.** `StagedNotebookEdits.wl` gives some functions of `NotebookTools.wl` another definition with the condition `$stagedEdits`. A definition with a condition comes before one with the same pattern without, so `NotebookTools.wl` stays as it is. This doesn't work for functions without arguments: `notebookToolsSupportedQ` and `showToolCallEdits` ask for `$stagedEdits` themselves.
- **The copy** (`hiddenCopy`) is a hidden notebook with the cells of the user's notebook under the same `ExpressionUUID`s.
- **The proposal** (`$pendingEdits`) is kept in the kernel at the end of the turn, and the copy is closed. It has the cells as they were, the order at the end of the turn, and the cells that were changed or made.
- **The plan** (`editPlan`) compares a proposal with the notebook as it is now, each time that it is shown, applied or continued. A cell and its outputs are one unit: if the edit of a cell is left out, so is what the proposal does to its outputs.
- **Undo.** Only the writes of a `Method -> "Queued"` button in a cell that is attached to the edited notebook are one correct Undo step. Writes of the chat's evaluation, or of a button in another window, are undone in a wrong order or not at all. So Apply in the review window presses the Apply button of the bar (`pressButton`), and so does the end of the turn when the edits are approved (`autoApplyEditsQ` in `offerEdits`). A pressed button is evaluated when the evaluation that pressed it has ended.
- **The model** is told with each edit that it waits for the user, or that it is applied when the turn ends if the edits are approved (`withWaitingText`). At its next call for the notebook, it is told whether the user applied or discarded the edits, and which ones were left out (`$editNotes`).
- **Regenerate** takes back the waiting edits of the answer that it replaces (`undoTurnEdits`).
- **Other chats** can read a notebook with waiting edits, but not edit it (`requireEditable`).

## Differences and Known Gaps

- Only open notebooks, and new ones, can be edited. A file that isn't open is only read: there is no window for the bar.
- All edits are applied or discarded together.
- A proposal is lost when the user closes the notebook or quits the kernel. Of more than 10 waiting proposals the oldest goes.
- Regenerate of an answer before the last one adds its edits again. After Apply, it proposes the edits again.
- If two kernels have a turn for the same notebook at the same time, the bar of the one that ends last replaces the other.
- A click on a button during a turn waits for the end of the turn without a sign.
- Apply can be clicked if every edit is left out. A notice then says that nothing was applied.
- A cell that only moves counts as changed in the bar. The review says "Moved".
- The review shows a changed cell of checkboxes in a definition notebook as two whole grids, the one before and the one after the change.

## Cost

Measured on 15.0.1 with 8 new front ends per side and a notebook of 26 cells, with notebook editing on. The time is from Return until the request is sent, as medians. With notebook editing off, the default, chats don't get the tools, and the warm-up doesn't read the cell of code.

| | With the tools | Without |
|---|---|---|
| First chat | 1.31 s | 1.52 s |
| Later chats | 0.84 s | 0.84 s |
| Warm-up of the assistant, when its input can be used already | 6.61 s | 6.52 s |
| Size of the first request | 29,072 characters | 21,988 characters |

## How to Remove It

Once every supported front end makes snapshots:

1. Delete `Source/Chatbook/Tools/StagedNotebookEdits.wl`, `Tests/StagedNotebookEdits.wlt` and this file.
2. Search for `stagedEdits` and `StagedNotebookEdits`, and remove what is found in `NotebookTools.wl` (a comment, two conditions and the `Get`), the tests and the docs.
3. Remove `notebookEditingPreviewQ`, so that `notebookEditingQ` gives `True` for `Automatic`, and the "Preview" label of the checkbox (`notebookEditingLabel` in `PreferencesContent.wl` and the text `"PreferencesContentPreview"`). In `requestedSkills` (`Skills.wl`), only the condition for the cloud stays.
4. Remove `undoTurnEdits` and `notebookEditsAction` from `Actions.wl` and `CommonSymbols.wl`.
5. Remove the texts `"NotebookEdits..."` from the `ChatbookStrings.tr` files.
