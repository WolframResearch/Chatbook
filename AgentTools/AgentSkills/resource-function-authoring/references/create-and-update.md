# Creating and updating definition notebooks

How to make a Function Repository definition notebook, fill it from the kernel, give it to the user, and start an update of a function that is already published. The cell forms are in `references/notebook-structure.md`; checking and test deployments are in `references/check-and-deploy.md`.

Contents

1. [Pick a route](#pick-a-route)
2. [Load the paclets](#load-the-paclets)
3. [An empty notebook for the user](#an-empty-notebook-for-the-user)
4. [A filled notebook from an info Association](#a-filled-notebook-from-an-info-association)
5. [Clean up and add cell IDs](#clean-up-and-add-cell-ids)
6. [Open it for the user](#open-it-for-the-user)
7. [From a function defined in the session](#from-a-function-defined-in-the-session)
8. [Quick deploy without a notebook](#quick-deploy-without-a-notebook)
9. [Updating a published function](#updating-a-published-function)

---

## Pick a route

| The user wants | Route |
|---|---|
| An empty notebook to fill in, alone or with you cell by cell | [An empty notebook](#an-empty-notebook-for-the-user) |
| A function you write from their description, documented and ready to check | [A filled notebook](#a-filled-notebook-from-an-info-association) |
| To turn a function they defined in this session into a resource function | [From a session function](#from-a-function-defined-in-the-session) |
| "Just deploy it to the cloud", without documentation | [Quick deploy](#quick-deploy-without-a-notebook) |
| To change a function that is already published | [Updating](#updating-a-published-function) |

Every route starts from the template. Don't build a definition notebook from a plain `Notebook[...]` or from Markdown: the template's embedded stylesheet holds the toolbar, and its TaggingRules are what make it a definition notebook.

## Load the paclets

```wl
Needs["DefinitionNotebookClient`" -> None];
Needs["FunctionResource`" -> None];
```

`-> None` loads the paclets without adding them to `$ContextPath`, so use full names such as ``DefinitionNotebookClient`GenerateDefinitionNotebook``. In Notebook Assistant this runs in the user's own kernel, where it changes nothing else.

---

## An empty notebook for the user

```wl
nbo = CreateNotebook["FunctionResource"]
```

- This opens a new, visible definition notebook in the front end and returns its `NotebookObject`. It is the same notebook as the menu item File > New > Resource/Repository Item > Function Resource.
- In Notebook Assistant the evaluator runs in the user's session, so the notebook opens in the user's front end. With only a separate evaluator kernel there is no front end for the user to see it in; build the notebook in the kernel instead (`references/evaluator-only.md`).
- The notebook is new and unsaved. Offer to save it (`NotebookSave[nbo, file]`, with a file name the user agrees to).
- Fill it in with the notebook tools, the Title and the Description too. They take the `NotebookObject[...]` that the evaluator returned, or the id from ListNotebooks, as `notebook`. Only the checkboxes need the evaluator (`setCheckboxes`, in SKILL.md under "The checkbox cells").

---

## A filled notebook from an info Association

```wl
nb = DefinitionNotebookClient`GenerateDefinitionNotebook["Function", info]
```

It returns a `Notebook` expression: the template with the sections that `info` gives filled in, and with the template's stylesheet, TaggingRules and cell structure. It opens nothing. It needs no front end, except to turn code strings into boxes (the helpers below handle that).

### Keys

| Key | Section | Value that works |
|---|---|---|
| `"Name"` | Title | The function name, a string |
| `"Description"` | Description | A string |
| `"Function"` | Definition | A list of `Input` cells, or the held definitions of a [session function](#from-a-function-defined-in-the-session) |
| `"Usage"` | Usage | A list of cells: `UsageInputs` and `UsageDescription` in pairs |
| `"Notes"` | Details & Options | A list of `Notes` and `TableNotes` cells |
| `"Examples"` | Examples | A list of cells, usually one `CellGroupData` per subsection |
| `"ContributedBy"` | Contributed By | A string: the name the user gave, or `$CloudAccountName` if that is a string (then tell the user) |
| `"Keywords"` | Keywords | A list of strings, one `Item` cell each |
| `"Categories"` | Categories | A list of category names; their boxes are checked |
| `"RelatedSymbols"` | Related Symbols | A list of `RelatedSymbol` cells. Not strings: a list of strings gives broken cells. |
| `"SeeAlso"` | Related Resource Objects | A list of names of published resources |
| `"SourceMetadata"` | Source/Reference Citation | An association with the key `"Citation"`: a list of citation strings |
| `"ExternalLinks"` | Links | A list of `Hyperlink[label, url]` |
| `"VerificationTests"` | Tests | A list of `Input`/`Output` groups |
| `"Compatibility"` | Compatibility | An association with the key `"WolframLanguageVersionRequired"`, for example `"13.0+"` |
| `"AuthorNotes"` | Author Notes | A string or a list of cells |
| `"SubmissionNotes"` | Submission Notes | A string or a list of cells |

How values are inserted: a `Cell` or a list of cells goes in as it is; a string replaces the placeholder's text; any other expression becomes its boxes in an `Input` cell. So never pass a `Function[...]` as `"Function"`: you would get an anonymous function in an Input cell, not a definition.

The `"Compatibility"` keys for operating systems and environments don't uncheck the boxes that are checked by default, so set those checkboxes after the notebook is open (`setCheckboxes` in SKILL.md), or in the expression (`references/evaluator-only.md`).

### Helpers for the cells

```wl
code[s_String] := Cell[BoxData[UsingFrontEnd[MathLink`CallFrontEnd[FrontEnd`ReparseBoxStructurePacket[s]]]], "Input"];
usageInput[s_String] := Cell[BoxData[UsingFrontEnd[DefinitionNotebookClient`StringTemplateInput[s]]],
   "UsageInputs", FontFamily -> "Source Sans Pro"];
inline[boxes_] := Cell[BoxData[boxes], "InlineFormula", FontFamily -> "Source Sans Pro"];
ti[x_String] := inline[StyleBox[x, "TI"]];
example[caption_String, input_String] := Sequence[
   Cell[caption, "Text"],
   Cell[CellGroupData[{code[input], Cell[BoxData[ToBoxes[ToExpression[input]]], "Output"]}, Open]]];
delimiter = Cell[BoxData[InterpretationBox[Cell["\t", "ExampleDelimiter"], $Line = 0; Null]], "ExampleDelimiter"];
```

- `code` gives an `Input` cell with the boxes the front end makes of typed code.
- `usageInput` formats a usage line the way the toolbar's Template Input button does: lower-case names become `StyleBox[..., "TI"]` arguments, documented System symbols become links, the function's own name stays plain. Write `x$1` for a subscripted argument and `$$` for an ellipsis.
- `inline` and `ti` give inline formulas for text cells: code, symbol names and arguments.
- `example` gives a caption and an Input/Output group. It computes the output by evaluating the input, so evaluate the definition first. Never type outputs by hand.
- `delimiter` separates two examples in the same subsection.
- `UsingFrontEnd` does nothing where a front end is already there (Notebook Assistant); in a kernel without one it starts a hidden front end for the call.

### A complete example

```wl
definition = "StringCounts[str_String, patts_List] := AssociationMap[StringCount[str, #] &, patts]";
ToExpression[definition];   (* so that example[...] can compute the outputs *)

info = <|
  "Name" -> "StringCounts",
  "Description" -> "Count the matches of several string patterns at once",
  "Function" -> {code[definition]},
  "Usage" -> {
    usageInput["StringCounts[str, patts]"],
    Cell[TextData[{"gives an association that counts the matches of each pattern in ", ti["patts"], " in ", ti["str"], "."}],
      "UsageDescription"]},
  "Notes" -> {Cell[TextData[{"Each pattern can be any string pattern that ",
      inline[UsingFrontEnd[DefinitionNotebookClient`StringTemplateInput["StringCount"]]], " accepts."}], "Notes"]},
  "Examples" -> {Cell[CellGroupData[{
     Cell["Basic Examples", "Subsection"],
     example["Count two letters in a string:", "StringCounts[\"hello world\", {\"l\", \"o\"}]"],
     Cell[CellGroupData[{delimiter,
       example["Use string patterns:", "StringCounts[\"a1b22c333\", {DigitCharacter, LetterCharacter}]"]}, Open]]
   }, Open]]},
  "ContributedBy" -> "Jane Doe",
  "Keywords" -> {"string patterns", "counting"},
  "Categories" -> {"Strings & Text"},
  "RelatedSymbols" -> {
    Cell[BoxData["StringCount"], "RelatedSymbol", FontFamily -> "Source Sans Pro"],
    Cell[BoxData["Counts"], "RelatedSymbol", FontFamily -> "Source Sans Pro"]},
  "ExternalLinks" -> {Hyperlink["StringCount", "https://reference.wolfram.com/language/ref/StringCount.html"]},
  "VerificationTests" -> {Cell[CellGroupData[{
     code["StringCounts[\"aaa\", {\"a\"}]"], Cell[BoxData[ToBoxes[<|"a" -> 3|>]], "Output"]}, Open]]},
  "Compatibility" -> <|"WolframLanguageVersionRequired" -> "13.0+"|>,
  "AuthorNotes" -> "Each pattern is counted on its own, so overlapping patterns can count the same characters."
|>;

nb = DefinitionNotebookClient`GenerateDefinitionNotebook["Function", info];
```

After the cleanup in the next section, this notebook passes the checker with no hints and deploys a working function. A later example in the same subsection goes in its own group that starts with the delimiter, as the second example above does. Put the content of each section in the forms of `references/notebook-structure.md` and to the standard of `references/style-guide.md`.

Defining the function in the user's session (`ToExpression[definition]`) is the same as the user evaluating the Definition section, which the template asks for before writing examples anyway.

---

## Clean up and add cell IDs

`GenerateDefinitionNotebook` leaves two kinds of leftovers:

- **Placeholder cells** in every section you didn't fill: the Related Symbols placeholder (which always gives a `NotAValidSymbolName` warning in the check), the Related Resource Objects, Citation, Links, Author Notes and Submission Notes placeholders, and the `MyFunction` examples and tests when you gave no `"Examples"` or `"VerificationTests"`. They are tagged `"DefaultContent"`. The cells that `info` filled have that tag removed.
- Sometimes an **extra empty `UsageInputs` cell** after the usage you gave.

It also writes most of the cells you gave **without a `CellID`**. The checker only reports cell-level problems (caption colons, usage periods, edge delimiters, ...) for cells that have a `CellID`. And the first check of such a file after it is opened can report a false "No definition found" (`DefinitionMissing`). Cells typed by the user or written by the notebook tools get IDs from the front end; cells made in the kernel don't.

Fix both before you save or open the notebook:

```wl
removeLeftovers[nb_Notebook] := DeleteCases[nb,
    Cell[__, CellTags -> tags_ /; MemberQ[Flatten[{tags}], "DefaultContent"] && FreeQ[tags, "ScrapeDefault"], ___] |
    Cell[BoxData[""], "UsageInputs", ___],
    Infinity] //. Cell[CellGroupData[{}, ___], ___] :> Sequence[];

addCellIDs[Notebook[cells_List, opts___]] := Notebook[addCellID /@ cells, opts];
addCellID[Cell[CellGroupData[cells_List, rest___], opts___]] := Cell[CellGroupData[addCellID /@ cells, rest], opts];
addCellID[cell : Cell[___, CellID -> _, ___]] := cell;
addCellID[Cell[args___]] := Cell[args, CellID -> RandomInteger[{1, 2^30}]];
addCellID[other_] := other;

nb = addCellIDs @ removeLeftovers @ nb;
```

- Run `removeLeftovers` right after `GenerateDefinitionNotebook`, before anything edits a cell in place: a placeholder that is edited in place keeps its `"DefaultContent"` tag, and `removeLeftovers` would delete the new content with it.
- It keeps the Wolfram Language version cell (`"14.3+"` by default, tagged `"ScrapeDefault"`): that default is used as a real value, so set it with `"Compatibility"` instead of deleting it.
- Always give `"Name"` and `"Description"` in `info`. An unfilled Description placeholder is tagged `"DefaultContent"` too, and once `removeLeftovers` has deleted that locked cell, there is no simple way to put it back.
- A section left without content after the cleanup is fine for optional sections (Related Resource Objects, Citation, Links, Author Notes, Submission Notes). Fill the required ones (Definition, Usage, Examples, Contributed By) yourself: the checker reports an empty Definition or Contributed By section, but not empty Usage or Examples.
- `addCellIDs` gives IDs only to cells of the notebook, not to inline cells, and keeps IDs that are there. Use it on any `Notebook` expression you made or changed in the kernel before you save it.

---

## Open it for the user

**In Notebook Assistant:**

```wl
nbo = NotebookPut[nb]
```

- This opens the notebook in a new, visible window of the user's front end. It is unsaved: offer to save it, with `NotebookSave[nbo, file]` and a file name the user agrees to.
- From then on, work in it with the notebook tools, also for a small fix after a check: give them the `NotebookObject[...]` that `NotebookPut` returned, or the id from ListNotebooks, as `notebook`. Don't change its cells from the evaluator, where the user can't review the change. Once it has the focus, its notebook context says `ResourceType: Function (a resource definition notebook)`.
- Your notebook-tool edits are shown to the user as changes to accept or reject. Before you run the checker or a deploy, ask the user to accept them (`references/check-and-deploy.md`).

**With only an evaluator** (no user front end): save the expression and tell the user where it is.

```wl
Export[file, nb, "NB"]
```

The user opens the file in their Wolfram desktop app. `SystemOpen[file]` opens it there for them, if they agree. More in `references/evaluator-only.md`.

---

## From a function defined in the session

The user has `myCube` working in their session and wants it in the Function Repository.

**1. Choose the name.** The Definition section must define the function under the exact name in the Title ("Define your function using the name you gave in the Title line above"). If the names differ, the scraped function has no definition and stays unevaluated when called. Session names like `myCube` are also not acceptable repository names, which are specific CamelCase names (`references/style-guide.md`). Agree on the name with the user.

**2. Rename the symbol in the definitions and generate:**

```wl
defs = DeleteCases[Language`ExtendedFullDefinition[myCube], _ -> {(_ -> {}) ..}] /.
    HoldPattern[myCube] :> CubeNonNegative;

nb = DefinitionNotebookClient`GenerateDefinitionNotebook["Function", <|
    "Name" -> "CubeNonNegative",
    "Description" -> "Cube a non-negative number",
    "Function" -> <|"Expression" -> HoldComplete[CubeNonNegative], "Definition" -> defs|>,
    "ContributedBy" -> "...", "Usage" -> {...}, "Examples" -> {...}, ...|>];

nb = addCellIDs @ removeLeftovers @ nb;
```

- ``Language`ExtendedFullDefinition`` collects the function and everything it depends on. The notebook gets one `Input` cell per symbol (helper functions get their own cells), with the messages included and `InitializationCell -> True`.
- The `DeleteCases` drops symbols without definitions. Arguments such as `x` in `x_Integer` can be collected too, and each would give an empty `Input` cell.
- The replacement renames the function everywhere in the held definitions, including its messages (`myCube::neg` becomes `CubeNonNegative::neg`). Helper functions keep their names, which is fine.
- It also collects global variables the function reads (a data table defined in the session, for example). They become part of the definition; check that this is what the user wants.
- Read the generated code before going on: options named by new symbols, `Module`-local helper functions, files or code loaded from elsewhere and similar problems are listed in `references/style-guide.md`.
- Write the other sections as for [a filled notebook](#a-filled-notebook-from-an-info-association).

If the code needs changes anyway, it is often simpler to write the Definition cells yourself with `code["CubeNonNegative[x_?NonNegative] := x^3"]` and the new name.

---

## Quick deploy without a notebook

When the user only wants the function callable from the cloud, without documentation:

```wl
rf = DefineResourceFunction[myCube, "CubeNonNegative"];
CloudDeploy[rf, CloudObject["DeployedResources/Function/CubeNonNegative"], Permissions -> "Private"]
ResourceRegister[rf, "Cloud", "StoreContent" -> False];   (* so that the name works in other sessions too *)
ResourceFunction["CubeNonNegative"][2]
```

- It works with any symbol name and bundles the function's definitions. There is no notebook, so ``DefinitionNotebookClient`DeployResource`` can't do it.
- It replaces what is at that place. If `FileExistsQ` gives `True` for the cloud object, ask the user first.
- `Permissions -> "Private"` means only the user's cloud account can use it. Deploy publicly only if the user asks for that explicitly.
- Give the user the call by name, `ResourceFunction["CubeNonNegative"][2]`, which works in every session signed in to their account.
- `DefineResourceFunction[myCube, "CubeNonNegative"]` alone gives a resource function for the current session only.

The trade-off: there are no usage notes, examples, tests or checks, and the documentation page and bundled definition notebook hold only the name and the code (with the session's symbol name). It is not a starting point for a submission. When the user wants others to use the function, or to publish it, make a full notebook instead. Delete the deployment when it is no longer needed (`references/check-and-deploy.md`).

---

## Updating a published function

**1. Start from the published definition notebook,** not from an old local copy. When the user submits, the submit step compares the notebook's version with the latest published one and warns ("Wrong Notebook Version") if the notebook was not made from it.

```wl
name = "StringCounts";
file = "...";   (* a .nb path the user agrees to *)
CopyFile[ResourceFunction[name, "DefinitionNotebookObject"], file];
Export[file, addCellIDs[Get[file]], "NB"];
```

- `ResourceFunction[name, "DefinitionNotebookObject"]` is a `CloudObject`. Copy it with `CopyFile` (or `Import[co, "NB"]` and `Export`). `URLDownload` saves the HTML viewer page, not the notebook. `CopyFile` refuses to overwrite an existing file; don't overwrite the user's files without asking.
- Published notebooks have no `CellID`s, so add them before checking (see [above](#clean-up-and-add-cell-ids)).
- `ResourceObject[name]["Version"]` gives the current version; `ResourceObject[name]["DefinitionNotebook"]` opens the published notebook directly in a front end, but the file route above is easier to check.

**2. Open it** for the user with `NotebookOpen[file]` in Notebook Assistant, or tell them the path. Its template may be older than the installed one; the toolbar may offer to update the notebook when a button is used. Leave that choice to the user.

**3. Edit it.**

- Keep the Title exactly as it is. A different name is a different function.
- Keep the notebook's TaggingRules, in particular `"VersionInformation" -> {"ResourceVersion" -> "..."}`. The notebook tools don't touch them; in the kernel, change only cells (`references/evaluator-only.md`).
- Change the definition, the documentation, the examples and the tests together, and evaluate the examples again with the new definition.

**4. Describe the change.** There is no separate change-log field.

- **Submission Notes** (for the reviewers, not published): what changed and why.
- **Author Notes** (published, optional): release notes for users, for example "Version 1.1.0 adds the option \"IgnoreCase\"."

**5. Leave the version number to the user.** The notebook has no version field. When the user presses "Submit to Repository", a dialog asks for the new version: Major (changes that can break existing code), Minor (new, backward-compatible functionality), Bugfix (backward-compatible fixes) or a specific number. Tell the user which one fits the change.

**6. Check, test, save and hand over.** Run the checker and a private test deployment (`references/check-and-deploy.md`), save the notebook, and tell the user to press **Submit to Repository** themselves. An update of a published function uses that button; "Submit Update" only appears in a notebook that came back from review (`references/review-comments.md`).

Never submit for the user: don't call ``DefinitionNotebookClient`SubmitRepository``, ``DefinitionNotebookClient`SubmitRepositoryUpdate`` or `ResourceSubmit`, and don't press the "Submit to Repository" or "Submit Update" buttons. Submitting publishes under the user's name and starts a review, so it is the user's decision.
