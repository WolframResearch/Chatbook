# Checking and test deployments

How to run the toolbar's checks from the kernel, read and fix the hints, deploy the function privately to try it, clean up afterwards, and hand the notebook over for submission.

Contents

1. [Before you check](#before-you-check)
2. [Run the checker](#run-the-checker)
3. [Read the results](#read-the-results)
4. [Find the cell a hint is about](#find-the-cell-a-hint-is-about)
5. [Common hints and their fixes](#common-hints-and-their-fixes)
6. [What the checker doesn't catch](#what-the-checker-doesnt-catch)
7. [Test deployments](#test-deployments)
8. [Test the deployed function](#test-the-deployed-function)
9. [Clean up](#clean-up)
10. [Hand over for submission](#hand-over-for-submission)

---

## Before you check

- **The checker needs a front end.** Give it a `NotebookObject` (Notebook Assistant: the notebook context gives one), or a `File` inside `UsingFrontEnd` (`references/evaluator-only.md`).
- **Ask the user to accept your pending notebook-tool edits first.** The checker reads the notebook as it is in the front end. Edits the user has not accepted are either not in it yet or are still marked up as changes, so the check would report on the wrong content.
- **Cells need `CellID`s.** Cell-level hints are only reported for cells that have one. Cells written by the user or the notebook tools get IDs; cells made in the kernel need `addCellIDs` (`references/create-and-update.md`).
- **It runs the author's code.** Checking scrapes the notebook, which evaluates the Definition section (and the inputs it needs from examples and tests) in the kernel that calls it. In Notebook Assistant that is the user's session. If the code is slow, needs network access or has side effects, say so before you run the check.

## Run the checker

```wl
Needs["DefinitionNotebookClient`" -> None];
Needs["FunctionResource`"];

hints = DefinitionNotebookClient`CheckDefinitionNotebook[nbo,
   "Format" -> {"List", {"CellID", "Level", "Tag", "Message", "Parameters"}}]
```

A result looks like this:

```wl
{<|"CellID" -> 563348084, "Level" -> "Suggestion", "Tag" -> "UsageDescriptionNeedsPeriod",
   "Message" -> "Usage descriptions should end in a period (.)", "Parameters" -> {}|>,
 <|"CellID" -> 198848981, "Level" -> "Warning", "Tag" -> "NotAValidSymbolName",
   "Message" -> "\"SymbolName (documented Wolfram Language symbol)\" is not a valid symbol name",
   "Parameters" -> {"SymbolName (documented Wolfram Language symbol)"}|>}
```

- `{}` means no hints. Fix and check again until only hints you have a reason to keep are left.
- The list is not ordered by level; look at every entry.
- On a `NotebookObject` this is the same as the toolbar's Check button: hint pods appear next to the cells in the user's notebook. ``DefinitionNotebookClient`ClearAttachedHints[nbo]`` removes them. Checking a `File` doesn't change the file.
- On an open notebook it takes a few seconds. A `File` check takes 10 to 15 seconds, most of it starting the front end.
- Without the `"Format"` option the result is a `Dataset`, which is harder to read.

## Read the results

| Level | Meaning | What to do |
|---|---|---|
| Error | The notebook can't be submitted: the submit step stops on any Error. | Always fix. |
| Warning | Something is missing or wrong. | Fix, unless there is a clear reason not to; tell the user the reason. |
| Suggestion | Style and formatting. | Fix when the suggestion is right for this notebook. Some are false alarms (a common English word taken for a symbol, for example). |

- `UsageMissingSymbol` ("Missing usage for ...") is a Warning when checking, but an Error when the user presses Submit, so treat it as an Error.
- When the user presses Submit with hints left, a dialog says how many issues there are and asks whether to submit anyway. Tell the user which hints you left and why, so the dialog doesn't surprise them.
- Some long but legitimate notebooks keep a `LargeCellCount` warning, and some code keeps `CodeInspectionIssues` hints about code that is intended. Say why when you leave one.

## Find the cell a hint is about

Often the hint says it: its tag names the cell (the Title, the Description), or its message and parameters quote text that SearchNotebook finds. Otherwise use its `CellID`, which is the cell's `CellID` option. The notebook tools don't show that option, so look the cell up in the evaluator:

```wl
cell = First[Cells[nbo, CellID -> 328649540]];
NotebookRead[cell]                    (* the cell expression *)
SelectionMove[cell, All, Cell]        (* select it to show the user *)
```

- With the cell's content, you can find the same cell in ReadCells output and fix it with the notebook tools.
- Section-level hints (no author, no examples, no usage) point at the section's header cell or at the cell where content is expected.
- For a `Notebook` expression in the kernel: `FirstCase[nb, c : Cell[__, CellID -> 328649540, ___] :> c, None, Infinity]`.
- Each hint pod in the notebook also has buttons for automatic fixes. You can't press them; make the same change to the cells yourself.

---

## Common hints and their fixes

Messages are shown as the checker writes them; `...` stands for a parameter.

**Title and Description**

| Tag | Level | Message | Fix |
|---|---|---|---|
| TitleNotSet | Warning | Name not set | Write the function's name into the Title cell. |
| TitleInvalid | Error | The title is not a valid symbol name | Letters and digits only, starting with a capital letter. |
| TitleNotString | Warning | The title should be a plain string (avoid using formatting) | Write plain text into the Title cell. |
| TitleRenamed | Warning | Names are automatically converted to camel-case | Write the name in CamelCase yourself. |
| DescriptionNotSet | Warning | Description not set | Set the Description. |
| DescriptionTooLong | Warning | The description should typically be less than 128 characters | Shorten it; move details to Details & Options. |
| DescriptionEndsInPunctuation | Suggestion | The description should usually not end with punctuation | Drop the final period. |
| CurlyQuotes | Suggestion | Curly quotes should usually be written as straight quotes | Use `'` and `"`. The default description has a curly apostrophe. |

**Definition**

| Tag | Level | Message | Fix |
|---|---|---|---|
| DefinitionNotSet | Warning | Definition not set | Replace the template's `MyFunction[] := xxxx`. |
| DefinitionSyntax | Error | Check your syntax and try again | Fix the code so that it parses and evaluates. |
| DefinitionMissing | Warning | No definition found for "..." | Define the function under the exact name in the Title. If the name is right and the definition cells were made in the kernel without `CellID`s, add the IDs and check again. |
| DefinitionGlobalOption | Suggestion | Avoid using global symbols for option names (use strings or System\` symbols instead) | Name new options with strings: `"MaxItems" -> 10`. |
| CodeInspectionIssues | Suggestion (Warning when CodeInspect finds errors) | CodeInspect found ... | Read the issue; fix real problems. Also reported for examples and tests. |

**Usage**

| Tag | Level | Message | Fix |
|---|---|---|---|
| UsageNotSet | Warning | Usage section not set | Write a `UsageInputs`/`UsageDescription` pair for each form. |
| UsageMissingSymbol | Warning (Error on submit) | Missing usage for "..." | The function's name must appear in a `UsageInputs` cell. |
| UsageMissingFormatting | Suggestion | Argument names are not formatted as template input | Write arguments as `StyleBox["x", "TI"]` (the template input form). |
| DescriptionArgumentFormatting | Suggestion | Argument names ... used in the function template are not formatted as template input in the description | Format the same arguments in the `UsageDescription` as inline TI formulas. |
| UsageDescriptionNeedsPeriod | Suggestion | Usage descriptions should end in a period (.) | Add the period. |
| UsageMissingInput / UsageMissingDescription | Suggestion | Missing input pattern for this description / Missing description for this input pattern | Keep inputs and descriptions in pairs. |

**Details & Options and Examples**

| Tag | Level | Message | Fix |
|---|---|---|---|
| ExamplesMissing | Warning | No examples provided | Add at least the Basic Examples. |
| ExampleTextLastCharacter | Suggestion | Example captions should usually end in a colon when appearing before input | End the caption with `:`. |
| EdgeDelimiters | Warning | This delimiter does not separate any examples | Delete a delimiter that is first or last in its subsection. |
| MultipleOutputs | Suggestion | Inputs should be separated so they each generate at most a single output | Split the input into cells with one output each. |
| FoundUnformattedCode | Suggestion | "..." appears to be unformatted code | Write code and symbol names as inline formulas. |
| UnformattedResourceName | Suggestion | "..." should be formatted with template input in this section | Write the function's own name as an inline formula. |
| MaybeNeedsSubscripts | Suggestion | "..." should probably be written with subscripts | Write `x1` as a subscripted argument. |
| UnformattedOptionTable, CapitalizedOptionDescriptions | Suggestion | Some items in this table appear to be missing formatting / The third column of option tables should usually not be capitalized | Use the option table form in `references/notebook-structure.md`. |
| TextURL | Suggestion | URLs should probably be formatted as hyperlinks | Use a hyperlink with a label. |
| HugeOutput, HugeRaster | Warning | This cell contains a large amount of data / very large images ... | Use smaller examples or lower resolutions; ask the user before rasterizing outputs. |
| SymbolMessage | Suggestion | Using ResourceFunction["ResourceFunctionMessage"] instead of Message can improve message formatting for resource symbols | An example output shows a message as `Name::tag`. Issue messages in the definition with `ResourceFunction["ResourceFunctionMessage"]` instead of `Message`, then evaluate the example again. |

**Contributed By, Keywords, Categories, Related items, Links**

| Tag | Level | Message | Fix |
|---|---|---|---|
| AuthorNotSet | Warning | No author information given | Use `$CloudAccountName` if it is a string, tell the user that you did, and offer to change it. Otherwise ask for the name to show; don't make one up. |
| CommaSeparated | Warning | Each item should be in its own cell | One keyword, symbol or link per cell. |
| InvalidCategory | Suggestion | "..." is not a valid category | Check a category box instead of typing one. |
| NotAValidSymbolName | Warning | "..." is not a valid symbol name | One symbol name per `RelatedSymbol` cell. The template's placeholder always gives this warning: replace or delete it. |
| NotADocumentedSymbol | Suggestion | No documentation found for "..." | Related Symbols are documented System symbols only. |
| NotAValidResourceName, AlmostAValidResourceName | Suggestion | "..." is not a known resource name | Use the exact name of a published resource, or remove it. |
| StringLink | Suggestion | Related links should usually be given as a labeled hyperlink instead of a raw URL | Use a hyperlink with a label. |

**Compatibility**

| Tag | Level | Message | Fix |
|---|---|---|---|
| InvalidVersion | Error | "..." is not a valid version specification | Write a version like `13.0+`. |
| ChooseAtLeastOne | Error | At least one item is required | Check at least one operating system and one environment. |

**Whole notebook**

| Tag | Level | Message | Fix |
|---|---|---|---|
| OrphanedCells | Error | Cells outside supported sections cannot be used | Move the cell into a section, or delete it. Content outside the template sections is not used. |
| NoContent | Warning | No content has been defined for this resource. | Fill in the template. |
| EmptyCell | Suggestion | Cell is empty | Delete the empty cell. |
| ThreeDotEllipsis | Suggestion | An ellipsis (...) should be written as the single character \[Ellipsis] | Use `…` in text. |
| ExtraWhitespace | Suggestion | Extra whitespace should be removed | Remove the spaces. |

---

## What the checker doesn't catch

Review these yourself, with `references/style-guide.md`:

- **Leftover template content.** The hint for unused placeholder cells is turned off, so a leftover `MyFunction` example in Scope or an empty subsection gives no hint. Remove them.
- **Stale outputs.** The checker doesn't compare example outputs with what the current definition gives. After changing the definition, evaluate every example and test input again.
- **Failing tests.** It doesn't run the tests. Run them on the deployed function ([below](#test-the-deployed-function)).
- **Compatibility defaults.** All operating systems and environments checked, cloud supported and version `14.3+` are taken as real values. Set them on purpose: lower the version when the code runs on older versions, and uncheck what the code can't support.
- **The quality of the name and the description.** The checker only sees whether the name is a valid symbol and whether the description has the right length and capitalization. Whether the name is specific and the description starts with a verb is up to you.
- **Code that isn't self-contained**: files, cloud objects or packages loaded at run time, `Module`-local helper functions, and new symbols used as option names beyond what `DefinitionGlobalOption` reports.
- **Usage forms and options that are not documented**, and examples that don't show every usage form.
- **Spelling and grammar.**

---

## Test deployments

A test deployment shows that the function works when it is loaded the way users will load it: from the scraped notebook, not from the user's session.

Scraping needs a front end. A `Notebook` expression scraped in a kernel without one gives a `ResourceFunction` with no definition; deploying that "succeeds" but deploys a broken function.

### Private cloud deployment (recommended)

```wl
rf = DefinitionNotebookClient`ScrapeResource["Function", nbo];
co = CloudDeploy[rf, CloudObject["DeployedResources/Function/StringCounts"], Permissions -> "Private"];
ResourceFunction[co]["hello world", {"l", "o"}]
```

- Use the function's name as the last part of the path.
- `$CloudConnected` must be `True`. If it isn't, ask the user to sign in to their Wolfram Cloud account; don't handle passwords yourself.
- `Permissions -> "Private"` means only the user's account can use it. Deploy publicly only if the user asks for that.
- It takes about 10 seconds. It opens no browser window and doesn't register the name, so `ResourceFunction["StringCounts"]` still means the published function, if there is one. Call the deployment with `ResourceFunction[co]`.
- It creates the cloud object (a folder with the documentation page `index.html`, the definition and example notebooks and `ResourceObject.wl`) and a folder under `Resources/` with the function's code. Give the user the URL of `co`: the documentation page shows how the function will look when published.
- In a kernel without a user front end, open the file hidden and do the scrape and deploy in one `UsingFrontEnd` call (`references/evaluator-only.md`).

### Quick test in the session

```wl
rf = DefinitionNotebookClient`ScrapeResource["Function", nbo];
rf["hello world", {"l", "o"}]
```

The scraped `ResourceFunction` works in this session without a deployment. It is the quickest test and needs no cloud, but it builds no documentation page. It registers no name, so `ResourceFunction["StringCounts"]` still means the published function, if there is one, and there is nothing to clean up. The toolbar's "In this session only" deploy (`DeployResource[nbo, "KernelSession"]`) registers the name in the session; use it only when the user asks for it.

### The toolbar's Deploy menu

You can call the same functions as the toolbar's Deploy menu. Prefer the private cloud deployment above, which has none of these side effects; use the menu items when the user asks for them.

| Menu item | Call | Side effects |
|---|---|---|
| In this session only (without documentation) | `DeployResource[nbo, "KernelSession"]` | Registers the name in this session only. |
| Locally on this computer | `DeployResource[nbo, "Local"]` | Stores the function in the user's local resource store, registers the name for every new session on this computer, and opens the documentation and example notebooks in two windows. |
| For my cloud account | `DeployResource[nbo, "CloudPrivate"]` | Private cloud deployment at `DeployedResources/Function/<Name>`, registers the name for the user's cloud account, and opens the documentation page in a browser. |
| Publicly in the cloud | `DeployResource[nbo, "CloudPublic"]` | The same, but anyone with the URL can use it. Only when the user explicitly asks for a public deployment. |

All are ``DefinitionNotebookClient`DeployResource``. The toolbar's Preview button (``DefinitionNotebookClient`PreviewResource[nbo, "Notebook"]``) opens the documentation page as a notebook window and adds a `"PreviewNotebook"` entry to the notebook's TaggingRules; that entry is harmless.

---

## Test the deployed function

- Call every example input with `ResourceFunction[co]` in place of the function name, and compare the results with the outputs in the notebook.
- Run the tests:

  ```wl
  TestReport[ReleaseHold[ResourceObject[rf]["VerificationTests"]]]
  ```

  Use `ResourceObject[rf][prop]` for properties: `rf[...]` calls the function, so `rf["VerificationTests"]` passes the string to it.
- Try a few inputs the examples don't cover, and inputs the function should reject: it should return unevaluated or issue a message, not give a wrong result.
- `ResourceFunction[co]` also works from a new session, which shows that the function doesn't depend on definitions in the user's session.

## Clean up

Remove test deployments when testing is done, unless the user wants to keep one (to share it privately, for example). Ask if you are unsure.

**Private cloud deployment:**

```wl
ro = ResourceObject[co];
DeleteDirectory[#, DeleteContents -> True] & /@ ro["ResourceLocations"];   (* the code under Resources/ *)
DeleteDirectory[co, DeleteContents -> True];                               (* the deployment *)
ResourceRemove[ro["UUID"]];                                                (* the local cached copy *)
```

Don't delete the parent `Resources/<xx>` folder: it holds the user's other resources.

**The toolbar's "In this session only" deployment:**

```wl
ResourceSystemClient`ResourceUnregister["StringCounts", "KernelSession"]
```

**Toolbar deployments** (Local, CloudPrivate) also register the name, on this computer or for the cloud account:

```wl
uuid = ResourceObject[ResourceFunction["StringCounts"]]["UUID"];   (* note it before unregistering *)
ResourceSystemClient`ResourceUnregister["StringCounts", {"KernelSession", "Local", "Cloud"}];
DeleteObject[ResourceObject[uuid]]                                  (* the Local copy *)
```

A Local deployment also stores the resource object at `LocalObject["DeployedResources/Function/StringCounts"]` (spaces in the name become `-`). Delete it too: `DeleteObject[LocalObject["DeployedResources/Function/StringCounts"]]`.

For a CloudPrivate deployment, also delete its cloud objects as for the private cloud deployment, with `co = CloudObject["DeployedResources/Function/StringCounts"]`.

---

## Hand over for submission

When the check is clean (or the remaining hints are explained) and the test deployment works:

1. Make sure the user has accepted your edits, and save the notebook (`NotebookSave[nbo]`, or ask the user to save it).
2. Tell the user what you checked and tested, which hints remain and why, and anything you couldn't verify.
3. Tell them to press **Submit to Repository** on the toolbar themselves (**Submit Update** in a notebook that came back from review; see `references/review-comments.md`). What they may see:
   - a dialog listing the number of remaining issues, asking whether to submit anyway;
   - for an update of a published function, a dialog to choose the new version number (Major, Minor, Bugfix or a specific number); tell them which one fits;
   - if they have no Publisher ID yet, an "Action Required: Create Publisher ID »" link after submitting, which they should follow.

Never submit for the user: don't call ``DefinitionNotebookClient`SubmitRepository``, ``DefinitionNotebookClient`SubmitRepositoryUpdate`` or `ResourceSubmit`, and don't press the "Submit to Repository" or "Submit Update" buttons, even if the user asks you to do everything. Submitting publishes under the user's name and sends the notebook to reviewers, so it must be the user's own action.
