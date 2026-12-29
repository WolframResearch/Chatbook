# Checking, test deployments and submitting

## Before you check or deploy

- The user must have accepted your edits. Before that, the notebook has the old cells, or both versions of them.
- Both run the Definition code (and the inputs that it needs) in the kernel that calls them. In Notebook Assistant that is the user's session. Say so first if the code is slow, uses the network or has side effects.
- With only an evaluator, both work on a file inside `UsingFrontEnd` (`references/evaluator-only.md`).

## Hints

```wl
DefinitionNotebookClient`CheckDefinitionNotebook[nbo, "Format" -> {"List", {"CellID", "Level", "Tag", "Message", "Parameters"}}]
```

- **Error:** the notebook can't be submitted. **Warning:** fix it, or tell the user why not. **Suggestion:** fix it when it is right; some are false alarms, such as an English word taken for a symbol.
- `UsageMissingSymbol` is a Warning here, but an Error for a submission.
- The message usually says which cell it is about. If it doesn't, the evaluator gives the cell: `NotebookRead[First[Cells[nbo, CellID -> 328649540]]]`.
- The check marks the cells in the user's notebook. ``DefinitionNotebookClient`ClearAttachedHints[nbo]`` removes the marks.

Hints whose message doesn't tell what to do:

| Tag | What to do |
|---|---|
| `DefinitionMissing` | The Definition must define a symbol with exactly the name in the Title |
| `OrphanedCells` | A cell is outside of the sections, such as between the description and the Definition header: move or delete it. Leave a comment or a reply there to the user: it blocks the submission until they move it below the Definition header or delete it. |
| `NotAValidSymbolName`, `NotADocumentedSymbol` | Related symbols are documented System symbols. The template's placeholder gives this too. |
| `SymbolMessage` | The definition issues messages with `Message`: use `ResourceFunction["ResourceFunctionMessage"]`, then evaluate the example again |
| `MaybeNeedsSubscripts` | Write `x$1` for x1 in inline code |
| `HugeOutput`, `HugeRaster` | Use a smaller example. Ask before you rasterize an output. |

## Test deployment

A deployment shows whether the function works for its users: it is loaded from the notebook and not from the session.

```wl
KeyDrop[DefinitionNotebookClient`DeployResource[nbo, "CloudPrivate"], "HiddenContent"]
ResourceSystemClient`ResourceUnregister["StringCounts", {"KernelSession", "Local"}];   (* forget older versions of the name *)
ResourceFunction["StringCounts"]["hello world", {"l", "o"}]
TestReport[ReleaseHold[ResourceObject["StringCounts"]["VerificationTests"]]]["AllTestsSucceeded"]
```

| Type | What it does |
|---|---|
| `"CloudPrivate"` | For the user's own cloud account, with a documentation page. Use this one unless the user wants another. |
| `"CloudPublic"` | The same, but anyone can use it. Only when the user asks for it. |
| `"Local"` | For this computer. Unregister only `"KernelSession"` afterwards. |
| `"KernelSession"` | For this session: quick, no cloud, no documentation page. Leave out the `ResourceUnregister` line. |

1. The cloud types need `$CloudConnected` to be `True`. If it isn't, ask the user to sign in to the Wolfram Cloud. Never handle a password.
2. The function goes to `CloudObject["DeployedResources/Function/StringCounts"]` and replaces what is there. Look first with `FileExistsQ`, and ask the user if there is something that you didn't deploy.
3. Call every example with `ResourceFunction["StringCounts"]` and compare with the outputs in the notebook. Run the tests. Try inputs that the examples don't have, and inputs that it should reject.
4. Tell the user that `ResourceFunction["StringCounts"]` works in every session of their account, and give them the URL of the cloud object, whose page shows how the documentation will look. For a public deployment, other people call `ResourceFunction[CloudObject["https://www.wolframcloud.com/obj/..."]]`.

The `ResourceUnregister` line matters: a name that was used before keeps its old meaning without a warning, also when a published function has it. Another open session needs it too.

## Clean up

Remove a test deployment when you are done, and before you deploy again (each one leaves its code in another folder), unless the user wants to keep it. Delete only what you deployed.

```wl
(* "CloudPrivate" and "CloudPublic" *)
co = CloudObject["DeployedResources/Function/StringCounts"];
ro = ResourceObject[co];
ResourceSystemClient`ResourceUnregister["StringCounts", {"KernelSession", "Local", "Cloud"}];
DeleteDirectory[#, DeleteContents -> True] & /@ Cases[ro["ResourceLocations"], _CloudObject];   (* never their parent folder *)
DeleteDirectory[co, DeleteContents -> True];
ResourceRemove[ro["UUID"]];

(* "Local" *)
uuid = ResourceObject["StringCounts"]["UUID"];
ResourceSystemClient`ResourceUnregister["StringCounts", {"KernelSession", "Local"}];
DeleteObject[ResourceObject[uuid]];
DeleteObject[LocalObject["DeployedResources/Function/StringCounts"]];

(* "KernelSession" *)
ResourceSystemClient`ResourceUnregister["StringCounts", "KernelSession"]
```

## Hand over or submit

1. The user accepts your edits, and the notebook is saved.
2. Tell them what you checked and tested, which hints are left and why, and what you could not verify.
3. Tell them to press **Submit to Repository** ("Submit Update" in a notebook that came back from review), or to ask you to submit. They may see a dialog about hints that are left, a dialog for the version number of an update, and a link to create a Publisher ID if they have none.

**If the user explicitly asked you to submit,** submit the notebook as it is, without editing it. Check it first. If there is an Error, a `UsageMissingSymbol` or a serious problem such as a failing test, don't submit: tell the user, and ask before you change anything. Otherwise, tell the user that a dialog can open and that they have a minute to answer it, and evaluate this once:

```wl
If[Cells[nbo, CellTags -> "NotebookDiff"] =!= {} || Cells[nbo, AttachedCell -> True, CellTags -> "NotebookEditsBar"] =!= {},
  "Not submitted: the notebook has edits that the user has not accepted yet",
  Block[{DefinitionNotebookClient`$ClickedButton = "Submit", result},
    DefinitionNotebookClient`DisplayStripe[nbo, result = DefinitionNotebookClient`SubmitRepository[nbo], "ShowProgress" -> True];
    result]]
```

- In a notebook that came back from review, use `"SubmitUpdate"` and ``DefinitionNotebookClient`SubmitRepositoryUpdate`` instead.
- If it runs out of time, it may have been submitted all the same. Don't evaluate it again: ask the user what the notebook shows, and let them press the button if nothing was sent.
- Don't use `ResourceSubmit`, which leaves out the notebook's checks.
