# Working with only a Wolfram Language evaluator

For apps that reach Wolfram through a Wolfram Language evaluator in a separate kernel (for example Claude Code with the Wolfram MCP server), without Notebook Assistant's notebook tools. Here you work on the `.nb` file: read it into the kernel as a `Notebook` expression, change it, save it, and use a hidden front end for the steps that need one.

Contents

1. [What not to use](#what-not-to-use)
2. [The user's open copy](#the-users-open-copy)
3. [Set up](#set-up)
4. [Two ways to touch a notebook](#two-ways-to-touch-a-notebook)
5. [Create](#create)
6. [Read](#read)
7. [Edit](#edit)
8. [Check](#check)
9. [Deploy and test](#deploy-and-test)
10. [The whole sequence](#the-whole-sequence)

---

## What not to use

- **Markdown notebook readers** (such as the MCP server's ReadNotebook) are fine for a quick look at the text, but they drop cell styles, tags, options and boxes, which are what the toolbar, the checker and the scrape depend on. Read the expression for anything you will change.
- **Markdown notebook writers** (such as WriteNotebook) can't make a definition notebook: the result has no template, toolbar or TaggingRules. Start from the template (`references/create-and-update.md`).
- **Text edits of the `.nb` file.** The cell expressions are easy to break as text, and the file ends with cache and outline data that would no longer match. Change the file through `Get` and `Export`.

## The user's open copy

You change the file on disk; a copy the user has open in their Wolfram app doesn't see the change, and their next save overwrites your work. Before you change a file, ask the user to save and close it. When you are done, tell them to open it again (or offer `SystemOpen[file]`, which opens it in their Wolfram app).

## Set up

```wl
Needs["DefinitionNotebookClient`" -> None];
Needs["FunctionResource`" -> None];
```

Use full names such as ``DefinitionNotebookClient`CheckDefinitionNotebook``, and absolute file paths.

The steps that need a front end run inside `UsingFrontEnd`, which starts a hidden front end in your kernel. That needs a Wolfram desktop installation; with a kernel that can't start a front end, you can still build and edit the notebook, but the user has to run Check and Deploy from the toolbar.

Never submit for the user: don't call ``DefinitionNotebookClient`SubmitRepository``, ``DefinitionNotebookClient`SubmitRepositoryUpdate`` or `ResourceSubmit`. Prepare and check the notebook, then tell the user to open it and press "Submit to Repository" (or "Submit Update" in a notebook that came back from review) themselves.

## Two ways to touch a notebook

- **The `Notebook` expression** (use this for all content changes): `nb = Get[file]` reads it, `Replace`, `Insert` and `DeleteCases` change it, and `Export[file, addCellIDs[nb], "NB"]` saves it. No front end is needed, except to turn code strings into boxes.
- **A hidden front end** (only to check and deploy): open the file hidden, do the work and close it, all in one `UsingFrontEnd` call:

  ```wl
  UsingFrontEnd[
    nbo = NotebookOpen[file, Visible -> False];
    (* check, deploy *)
    NotebookClose[nbo]]
  ```

  The toolbar's selection tools (Template Input, Insert Delimiter, Insert comment, ...) need an interactive front end and hang under `UsingFrontEnd`. Don't call them; write the cells they would write.

`addCellIDs` and `removeLeftovers` are defined in `references/create-and-update.md`. Define them in your session; you need `addCellIDs` every time you save.

---

## Create

Build the notebook with `GenerateDefinitionNotebook` exactly as in `references/create-and-update.md` (the `code` and `usageInput` helpers there call `UsingFrontEnd` themselves), clean it up and save it:

```wl
nb = DefinitionNotebookClient`GenerateDefinitionNotebook["Function", info];
nb = addCellIDs @ removeLeftovers @ nb;
Export[file, nb, "NB"]
```

Tell the user where the file is. Ask before writing into their folders, and don't overwrite an existing file without asking.

## Read

A `.nb` file is a `Notebook` expression:

```wl
nb = Get[file];
Lookup[Options[nb, TaggingRules][[1, 2]], "ResourceType"]   (* "Function" for a function definition notebook *)
```

An outline of the top-level cells (style, tags, `CellID`, start of the content):

```wl
topCells[nb_Notebook] := Flatten[topCells0 /@ First[nb]];
topCells0[Cell[CellGroupData[cells_List, ___], ___]] := topCells0 /@ cells;
topCells0[cell_Cell] := cell;
outline[nb_Notebook] := {#[[2]], Flatten[Cases[#, (CellTags -> t_) :> t, {1}]],
    FirstCase[#, (CellID -> i_) :> i, None, {1}], Short[First[#], 1]} & /@ topCells[nb];

outline[nb]
```

- Section headers are found by their CellTags (table in [Edit](#edit)); the cells after a header, up to the next header, are its content. The cell forms are in `references/notebook-structure.md`.
- The content of one section, without template placeholders:

  ```wl
  DefinitionNotebookClient`ScrapeSection["Function", nb, "Keywords"]
  ```

  This works on the expression, with no front end, for content sections such as `"Keywords"`; read the Title and Description cells directly.
- For a long notebook, look at one cell at a time: `FirstCase[nb, c : Cell[__, CellID -> 744260130, ___] :> c, None, Infinity]`.

---

## Edit

Change the expression with patterns, then save it:

```wl
(* a section header, by one of its CellTags *)
sectionHeader[tag_String] := Cell[__, CellTags -> t_ /; MemberQ[Flatten[{t}], tag], ___];

(* insert new cells right after a cell *)
insertAfter[nb_Notebook, cell_, new_List] := With[{pos = FirstPosition[nb, cell]},
   ReplacePart[nb, pos -> Sequence @@ Prepend[new, Extract[nb, pos]]]];

(* replace the content of a cell found by style and tag, keeping its options *)
setTagged[nb_Notebook, style_String, tag_String, content_] := Replace[nb,
   Cell[_, style, opts___] /; MemberQ[Flatten[Cases[{opts}, (CellTags -> t_) :> t]], tag] :> Cell[content, style, opts],
   Infinity];
```

Examples:

```wl
nb = setTagged[nb, "Title", "Title", "StringCounts"];
nb = setTagged[nb, "Text", "Description", "Count the matches of several string patterns at once"];
nb = setTagged[nb, "Text", "CompatibilityWolframLanguageVersionRequired", "12.0+"];

(* a first item in an empty section: after its header *)
nb = insertAfter[nb, sectionHeader["Related Resource Objects"], {Cell["StringFrequencies", "Item"]}];

(* more items: after an existing item *)
nb = insertAfter[nb, Cell["counting", "Item", ___], {Cell["pattern matching", "Item"], Cell["text analysis", "Item"]}];

(* check a category; the rules for the other checkboxes are in references/notebook-structure.md *)
nb = nb /. CheckboxBox[False, {False, "Programming Utilities"}] :> CheckboxBox["Programming Utilities", {False, "Programming Utilities"}];

(* a cell found by its CellID, for example from a hint *)
nb = Replace[nb, Cell[_, "Notes", opts___, CellID -> 563348084, rest___] :>
    Cell["New text of the note.", "Notes", opts, CellID -> 563348084, rest], Infinity];

(* delete a cell by content; never delete section headers *)
nb = DeleteCases[nb, Cell["text analysis", "Item", ___], Infinity];

Export[file, addCellIDs[nb], "NB"]
```

- `insertAfter` works whether or not the section is grouped in the file: the front end groups the cells by style when it opens the file.
- Make code cells with the `code` helper, usage lines with `usageInput`, and examples with `example` (`references/create-and-update.md`), so their boxes are the ones the front end would make.
- Keep the notebook's options (`TaggingRules`, `StyleDefinitions`, ...) as they are: change only cells. A returned review notebook depends on its TaggingRules (`references/review-comments.md`).
- Don't delete, restyle or rename the locked template cells (section headers, Title, Description, checkbox cells). Of these, change only the Title and Description text and the checkbox states, as above.

The section headers' CellTags (each header has one of these among its tags):

| Section | Tag |
|---|---|
| Definition | `"Definition"` |
| Usage | `"Usage"` |
| Details & Options | `"Notes"` |
| Examples | `"Examples"` |
| Contributed By | `"ContributorInformation"` |
| Keywords | `"Keywords"` |
| Categories | `"Categories"` |
| Related Symbols | `"Related Symbols"` |
| Related Resource Objects | `"Related Resource Objects"` |
| Source/Reference Citation | `"Source/Reference Citation"` |
| Links | `"Links"` |
| Tests | `"VerificationTests"` |
| Compatibility | `"Compatibility"` |
| Author Notes | `"Author Notes"` |
| Submission Notes | `"Submission Notes"` |

Comment replies in the expression: see `references/review-comments.md`.

---

## Check

```wl
hints = UsingFrontEnd[DefinitionNotebookClient`CheckDefinitionNotebook[File[file],
    "Format" -> {"List", {"CellID", "Level", "Tag", "Message", "Parameters"}}]]
```

- This opens a hidden copy; the file is not changed. It takes 10 to 15 seconds.
- Save with `addCellIDs` first: cell-level hints are only reported for cells with a `CellID`.
- Find the cell of a hint in the expression with `FirstCase[nb, c : Cell[__, CellID -> id, ___] :> c, None, Infinity]`.
- Reading the results and fixing the hints: `references/check-and-deploy.md`.

## Deploy and test

`DeployResource` needs an open notebook, so deploy from the hidden front end, in one call:

```wl
UsingFrontEnd[
  nbo = NotebookOpen[file, Visible -> False];
  result = DefinitionNotebookClient`DeployResource[nbo, "CloudPrivate"];
  NotebookClose[nbo]];

ResourceSystemClient`ResourceUnregister["StringCounts", {"KernelSession", "Local"}];   (* forget older versions of the name *)
ResourceFunction["StringCounts"]["hello world", {"l", "o"}]
TestReport[ReleaseHold[ResourceObject["StringCounts"]["VerificationTests"]]]
```

The deployment also opens the documentation page in a browser on the kernel's computer. Calling the deployed function and cleaning up need no front end. If the user has already used the name in their own session, tell them to evaluate the `ResourceUnregister` line there too; otherwise they still get the old version. The other types, what to check first, testing and cleanup are in `references/check-and-deploy.md`.

---

## The whole sequence

1. Ask the user for the notebook's path (or agree on a new file name), and to save and close the notebook if it is open.
2. `nb = Get[file]`, or create it with `GenerateDefinitionNotebook`.
3. Read it: `outline`, `ScrapeSection`, single cells.
4. Change it with patterns; `Export[file, addCellIDs[nb], "NB"]`.
5. Check the file; fix and check again.
6. Deploy privately, test, clean up.
7. Tell the user the notebook is ready: they open it, look it over, and press "Submit to Repository" (or "Submit Update" in a notebook that came back from review) themselves.
