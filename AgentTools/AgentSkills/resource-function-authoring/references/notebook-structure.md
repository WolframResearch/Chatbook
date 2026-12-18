# Function definition notebook structure

What a Wolfram Function Repository (WFR) definition notebook is made of, section by section, with the exact cells that good content uses and how to write them.

Contents

1. [Recognizing a definition notebook](#1-recognizing-a-definition-notebook)
2. [How the notebook is built](#2-how-the-notebook-is-built)
3. [The toolbar](#3-the-toolbar)
4. [Reading and writing cells with the notebook tools](#4-reading-and-writing-cells-with-the-notebook-tools)
5. [The checkbox cells](#5-the-checkbox-cells)
6. [The sections, in order](#6-the-sections-in-order)
   - [Title](#title) · [Description](#description) · [Definition](#definition)
   - [Usage](#usage) · [Details & Options](#details--options)
   - [Examples](#examples)
   - [Contributed By](#contributed-by) · [Keywords](#keywords) · [Categories](#categories) · [Related Symbols](#related-symbols) · [Related Resource Objects](#related-resource-objects) · [Source/Reference Citation](#sourcereference-citation) · [Links](#links) · [Tests](#tests) · [Compatibility](#compatibility)
   - [Author Notes](#author-notes) · [Submission Notes](#submission-notes)
7. [Other cells you may meet](#7-other-cells-you-may-meet)

In the cell expressions below, `...` stands for options that don't matter (`CellID`, `ExpressionUUID`, `CellChangeTimes`, `TaggingRules -> {}`, `CellEventActions`). You don't need to write them.

---

## 1. Recognizing a definition notebook

In Notebook Assistant the notebook context says `ResourceType: Function (a resource definition notebook)` and gives the notebook's `NotebookObject[...]` to use in the evaluator tool. For another open notebook, GetOutline is enough: a function definition notebook starts with a Title, a one-line description (Text) and the sections Definition and Documentation.

What makes it one is the notebook option `TaggingRules` with `"ResourceType" -> "Function"` and `"ResourceCreateNotebook" -> True`, which you can read in the evaluator:

```wl
CurrentValue[nbo, {TaggingRules, "ResourceType"}] === "Function" &&
  TrueQ[CurrentValue[nbo, {TaggingRules, "ResourceCreateNotebook"}]]
```

- These are cheap front end calls. A plain notebook gives `Inherited`. Other resource types (Data, Paclet, ...) give other strings, so compare with `"Function"`.
- The preview of a definition notebook (its toolbar's Preview) and the documentation notebook of a deployed function also have `"ResourceType" -> "Function"`, but not `"ResourceCreateNotebook" -> True`. They are made from the definition notebook, so edit the definition notebook instead.
- For a `Notebook` expression (from `Get` or `Import`), ``DefinitionNotebookClient`NotebookResourceType[nb]`` gives `"Function"`.

The other TaggingRules (`"ResourceCreateNotebook"`, `"TemplateVersion"`, `"SubmissionReviewData"`, `"VersionInformation"`, ...) and the embedded `StyleDefinitions` carry the notebook's identity, its review state and its toolbar, so leave the notebook's options alone. A notebook that went through review depends on its `"SubmissionReviewData"` (see `references/review-comments.md`).

---

## 2. How the notebook is built

**It is a fixed template.** Every new notebook (File > New > Resource/Repository Item > Function Resource, which runs `CreateNotebook["FunctionResource"]`) has the same sections in the same order. Don't build one from scratch; fill in the template (see `references/create-and-update.md`).

**Sections are cell groups with locked header cells.** Each section starts with a header cell (`"Section"`, `"Subsection"` or `"Subsubsection"`) that is `Editable -> False, Deletable -> False` and has CellTags such as `{"Keywords", "TemplateCellGroup"}`. When the notebook is published or deployed, each section is found through the CellTags of its header, and its content is every other cell of the header's group.

- **Put content inside the section's group, after its header.** New cells placed right after a header, or after another content cell of that section, join the section's group.
- **Don't put cells between sections**, for example between the Description and the Definition header. A cell outside every template section can't be used and is an Error in the check (`OrphanedCells`).
- **Leave the header cells as they are.** Sections are found through them, and the notebook tools refuse to change them anyway.
- The example subsection headers (Basic Examples, Scope, Options, ...) are ordinary cells: you can delete, rename or add them.

**Locked cells, at a glance:**

| Cell | Editable | Deletable | How to change it |
|---|---|---|---|
| Section, template Subsection and Compatibility Subsubsection headers | no | no | Don't |
| Title, Description | yes | no | Notebook tools: change the text, don't move or delete the cell |
| Checkbox cells (Categories, Operating System, Environments, Cloud Support, Required Features) | no | no | Evaluator, [section 5](#5-the-checkbox-cells) |
| Everything else (placeholders, your content, example subsection headers) | yes | yes | Notebook tools |

**Placeholders.** A fresh notebook holds placeholder cells (for example `"keyword 1"`), tagged `"DefaultContent"`. A placeholder is recognized by its exact text and style, not by the tag: a cell you edited still carries the tag and counts as real content. Most unchanged placeholders are silently ignored when the notebook is checked, deployed or submitted, so the check does not tell you they are still there. Replace or delete every one you meet. The exceptions are listed per section below (Definition and Usage placeholders are used as written; the Related Symbols placeholder gives a warning).

**What doesn't matter:** CellIDs (cells you write get one), CellLabels, `"TabNext"` tags, `CellChangeTimes`, and whether a group is open or closed.

---

## 3. The toolbar

The notebook has two docked toolbars from its stylesheet. You never need to press the buttons: write the cells they would write directly. The buttons that act on the selection (Template Input, Literal Input, Insert Delimiter, Tables, comments) only work from the user's interactive front end, at the user's selection.

**Main toolbar:**

| Button | What it does | For you |
|---|---|---|
| Open Sample | Opens a filled sample notebook | |
| Style Guidelines | Opens https://resources.wolframcloud.com/FunctionRepository/style-guidelines in a browser | `references/style-guide.md` |
| Tools | Shows or hides the second toolbar | |
| Check | ``DefinitionNotebookClient`CheckDefinitionNotebook[nb]``, attaches hint pods to cells | `references/check-and-deploy.md` |
| Preview | ``DefinitionNotebookClient`PreviewResource[nb, "Notebook"]``, opens a preview of the documentation page | |
| Deploy ▾ | ``DefinitionNotebookClient`DeployResource[nb, type]`` with `"KernelSession"`, `"Local"`, `"CloudPrivate"` or `"CloudPublic"` | `references/check-and-deploy.md`. Test deployments are private unless the user asks otherwise. |
| Submit to Repository / Submit Update | Sends the notebook to Wolfram for review (``DefinitionNotebookClient`SubmitRepository`` / ``DefinitionNotebookClient`SubmitRepositoryUpdate``) | **Never press, call or trigger these, nor `ResourceSubmit`.** Prepare and check the notebook, then tell the user to press the button. |

The Submit button reads "Submit Update" instead when the notebook came back from review.

**Tools toolbar:**

| Button | Cell form it writes |
|---|---|
| Template Input | In a `UsageInputs` cell: restyles the boxes in place, arguments as `StyleBox["x", "TI"]`, documented System symbols as links, the function's own name plain. In a text cell: wraps the selection in `Cell[BoxData[...], "InlineFormula", ShowStringCharacters -> False, FontFamily -> "Source Sans Pro"]`. |
| Literal Input | The same `InlineFormula` cell without the styling |
| Insert Delimiter | `Cell[BoxData[InterpretationBox[Cell["\t", "ExampleDelimiter"], $Line = 0; Null]], "ExampleDelimiter"]` after the current cell |
| Subscripted Variable | `SubscriptBox[StyleBox["x", "TI"], StyleBox["1", "TR"]]` |
| Tables ▾ (two or three columns) | `Cell[BoxData[GridBox[{{Cell["\[Placeholder]", "TableText"], ...}, ...}]], "TableNotes"]` |
| Cells ▾ Insert comment for reviewer | An `"AuthorComment"` cell after the current cell (`references/review-comments.md`) |
| Cells ▾ Mark/unmark selected cells as comments | Adds `"AuthorComment"` as a second style of the cell |
| Cells ▾ Mark/unmark selected cells as excluded | Adds `"Excluded"` as a second style: the cell stays in the definition notebook but is not published |

---

## 4. Reading and writing cells with the notebook tools

This section is for Notebook Assistant, which has ReadCells, EditInCell and WriteCells. With only a Wolfram Language evaluator, see `references/evaluator-only.md`.

### 4.1 How the cells read

| Cell | How ReadCells shows it |
|---|---|
| Title | `<cell id='c1' style='Title' CellTags='Name,TemplateCell,Title,TabNext' options='Deletable -> False'>`, then the name |
| Description | `style='Text' CellTags='DefaultContent,Description,TabNext,TemplateCell' options='Deletable -> False'`, then the text |
| Section header | `Definition![Cell](expression://content-...)` with `options='Editable -> False, Deletable -> False, TaggingRules -> {"TemplateGroupName" -> "Function"}, DefaultNewCellStyle -> "Input"'`. The link is the header's "more info" button. |
| UsageInputs | `options='FontFamily -> "Source Sans Pro"'`, body `<RawBoxes>Cell[BoxData[RowBox[{"StringCounts", "[", RowBox[{StyleBox["str", "TI"], ",", StyleBox["patt", "TI"]}], "]"}]]]</RawBoxes>` |
| UsageDescription | Text. A bare `StyleBox["x", "TI"]` reads as x in double backticks, like inline code (see below). An argument in an InlineFormula cell with options reads as `<RawBoxes>Cell[BoxData[StyleBox["group", "TI"]], "InlineFormula", FontFamily -> "Source Sans Pro"]</RawBoxes>`. |
| Notes | Text, with `<RawBoxes>Cell[..., "InlineFormula", ...]</RawBoxes>` for formulas |
| TableNotes | One `<RawBoxes>Cell[BoxData[GridBox[{{Cell[..., "TableText"], ...}}]]]</RawBoxes>` |
| ExampleDelimiter | An empty body, whatever its content |
| A System-symbol link made by Template Input, in text | `![Cell](expression://content-...)`: the link target is hidden |
| Input | The code; an Output cell shows its result |
| Item, Text | Plain text; hyperlinks as `[label](url)` |
| Checkbox cell | `style='Output' CellTags='Categories,Categories-Checkboxes,CheckboxCell' options='Editable -> False, Deletable -> False'`, a line per box: `[✓] Strings & Text` is checked, `[ ] Images` is not. The Categories list is cut in the middle (`truncated='true'`) unless you give `full: true`. SearchNotebook for `✓` lists the checked boxes of the whole notebook. |

The usage placeholders of a fresh notebook read like this:

```
<cell id='c11' style='UsageInputs' CellTags='DefaultContent,TabNext' options='FontFamily -> "Source Sans Pro"'>
<RawBoxes>Cell[BoxData[RowBox[{"MyFunction", "[", "arg", "]"}]]]</RawBoxes>
</cell>

<cell id='c12' style='UsageDescription' CellTags='DefaultContent,TabNext'>
explanation of what use of the argument ``arg`` does.
</cell>
```

`![...](expression://...)` pieces stand for boxes you can't see (an info button, a symbol link). If you edit a cell that has them, leave them exactly as they are and they are kept.

### 4.2 Writing the WFR cell forms

The cell syntax turns Markdown into chat-style cells, which is wrong for several WFR styles. Use these forms:

| To write | Write | Result |
|---|---|---|
| The Title or the Description | `<cell id='c1'>StringCounts</cell>`: plain text to the cell's id, and no `options` attribute | The new text in the same cell, with its tags and options |
| A new usage input | `<cell style='UsageInputs' options='FontFamily -> "Source Sans Pro"'><RawBoxes>RowBox[{"StringCounts", "[", RowBox[{StyleBox["str", "TI"], ",", StyleBox["patt", "TI"]}], "]"}]</RawBoxes></cell>` | `Cell[BoxData[RowBox[...]], "UsageInputs", FontFamily -> "Source Sans Pro"]`. Without the FontFamily option the input shows in a bold code font. |
| The template's usage input | The same `<RawBoxes>` body with the placeholder's id | BoxData, options kept |
| An argument in new text | `<RawBoxes>StyleBox["str", "TI"]</RawBoxes>` | `StyleBox["str", "TI"]` in the TextData |
| A formula or code in new text | `<RawBoxes>Cell[BoxData[RowBox[{"StringCounts", "[", StyleBox["str", "TI"], "]"}]], "InlineFormula", FontFamily -> "Source Sans Pro"]</RawBoxes>` | An `InlineFormula` cell |
| The function's own name in text | `<RawBoxes>Cell[BoxData["StringCounts"], "InlineFormula", FontFamily -> "Source Sans Pro"]</RawBoxes>` | An `InlineFormula` cell |
| A System symbol in text | `[StringCases](paclet:ref/StringCases)` | `ButtonBox["StringCases", BaseStyle -> "Link", ButtonData -> "paclet:ref/StringCases"]` |
| A web link | `[Transitive Group (MathWorld)](https://mathworld.wolfram.com/TransitiveGroup.html)` | `ButtonBox[label, BaseStyle -> "Hyperlink", ButtonData -> {URL[url], None}, ButtonNote -> url]` |
| An option or value table | `<cell style='TableNotes'><RawBoxes>GridBox[{{Cell[...,"TableText"], ...}, ...}]</RawBoxes></cell>` | The grid inside `TextData`. It looks the same as the toolbar's table and passes the check. |
| An example delimiter | `<cell style='ExampleDelimiter'/>` | The full delimiter cell |
| Code | `<cell style='Input'>StringCounts["hello world", {"l", "o"}]</cell>` | Input boxes, parsed by the front end |
| An output | Not by hand: write the Input and use `evaluate: true` | The real Output cell, with labels |

Avoid these, which give the wrong cells:

- Text in double backticks gives an `InlineCode` cell, unless it is exactly a piece you read in this chat. `InlineCode` renders in a bold code font instead of the documentation style, and the check doesn't notice. So in an existing cell that shows ``arg`` for its `StyleBox["arg", "TI"]`, writing ``arg`` again keeps the TI box, but a new argument name needs `<RawBoxes>StyleBox["str", "TI"]</RawBoxes>`, also in that cell.
- Plain text such as `StringCounts[str, patt]` in a UsageInputs cell gives a string cell, which fails the usage check.
- A Markdown table gives chat-formatter boxes, not a `TableNotes` grid.
- `*x*` gives italic text, not a TI argument.

**Placing new cells.** Give the first new cell `after='<id>'` with the id of the section header (or of the last content cell of the section). Following new cells in the same call go after it in order. Delete a placeholder with `<cell id='c12' delete='true'/>`, or replace it by writing to its id.

**Evaluating.** In Notebook Assistant the evaluator is the user's own kernel. Evaluate the Definition cells first: with `evaluate: true` in the call that writes them, or in a WriteCells call that only names them (`<cell id='c5'/><cell id='c6'/>` with `evaluate: true`). Then write example and test inputs with `evaluate: true` to get their outputs.

---

## 5. The checkbox cells

The checkbox cells are not editable, so the notebook tools can read them but refuse to change them. Set the boxes with the Wolfram Language evaluator, which in Notebook Assistant runs in the user's kernel and can act on the notebook through its `NotebookObject`. These changes are not shown to the user as a diff, so tell the user what you set. The helper `setCheckboxes` is in SKILL.md, under "The checkbox cells". This section has the details behind it.

A box is checked when the first argument of its `CheckboxBox` is its value, and unchecked when it is `False`:

```wl
CheckboxBox["Strings & Text", {False, "Strings & Text"}]   (* checked *)
CheckboxBox[False, {False, "Strings & Text"}]              (* unchecked *)
CheckboxBox[True, {False, True}]                            (* Cloud Support: checked *)
```

Writing into a non-editable cell does nothing, so `setCheckboxes` unlocks the cell, then replaces it with a rewritten copy that was read *before* unlocking. The copy keeps `Editable -> False, Deletable -> False`, so the cell is locked again.

The checkbox cells' CellTags:

| Checkboxes | Tag | Values |
|---|---|---|
| Categories | `"Categories-Checkboxes"` | the 27 names in [Categories](#categories) |
| Operating System | `"CompatibilityOperatingSystem-Checkboxes"` | `"Windows"`, `"MacOSX"` (label Mac), `"Unix"` (label Linux) |
| Environments | `"CompatibilityEvaluationEnvironment-Checkboxes"` | `"Session"`, `"WebEvaluation"`, `"BatchJob"`, `"Script"`, `"WebAPI"`, `"Subkernel"`, `"Scheduled"` |
| Cloud Support | `"CompatibilityCloudSupport-Checkboxes"` | `True` |
| Required Features | `"CompatibilityFeatures-Checkboxes"` | `"Notebooks"`, `"Parallel Kernels"`, `"Cloud Access"` |

The user can also click the boxes themselves; asking them to is fine when you are unsure.

---

## 6. The sections, in order

### Title

**For:** the function's name, which is also the name of the symbol the Definition defines and the name users call with `ResourceFunction["Name"]`.

**Placeholder:** `MyFunction`.

**Good content:** a plain string, no formatting:

```wl
Cell["StringCounts", "Title", Deletable -> False, CellTags -> {"Name", "TemplateCell", "Title", "TabNext"}, ...]
```

**Write it:** `<cell id='c1'>StringCounts</cell>` with the cell's id, or EditInCell on the placeholder. Naming rules: `references/style-guide.md`.

### Description

**For:** the one-line summary under the title, shown in search results and on the function's page.

**Placeholder:** `One-line description explaining the function’s basic purpose` (with a curly apostrophe).

**Good content:** a plain string, an imperative phrase, no final period, at most 128 characters:

```wl
Cell["Count the matches of several string patterns at once", "Text", Deletable -> False,
  CellTags -> {"DefaultContent", "Description", "TabNext", "TemplateCell"}, ...]
```

**Write it:** in the same way as the Title, as plain text to the cell's id.

### Definition

**For:** the code. Every Input (or Code) cell in this section is evaluated when the notebook is checked, deployed or submitted, and the symbol named by the Title becomes the resource function. Include every helper definition; Text cells and subsection headers may organize the section and are ignored.

**Placeholder:** `Cell[BoxData[RowBox[{RowBox[{"MyFunction", "[", "]"}], ":=", "xxxx"}]], "Input", ...]`. It is never ignored: left in place it defines `MyFunction` and the check says `DefinitionNotSet`.

**Good content:** Input cells defining the symbol whose name is the Title:

```
<cell id='c4'>
ClearAll[StringCounts];
StringCounts[str_String, patts_List] := AssociationThread[patts, StringCount[str, #] & /@ patts]
</cell>
```

That writes into the placeholder Input cell (id `c4` here). Add more cells with `<cell style='Input' after='c4'>...</cell>`, then evaluate them (`evaluate: true`) before you write examples.

### Usage

Under the Documentation section. **For:** one line per way of calling the function: an input template (`UsageInputs`) followed by a description (`UsageDescription`). Only these two styles are used here; any other cell in this group is reported as unusable.

**Placeholder:** `Cell[BoxData[RowBox[{"MyFunction", "[", "arg", "]"}]], "UsageInputs", FontFamily -> "Source Sans Pro", ...]` and `Cell[TextData[{"explanation of what use of the argument ", StyleBox["arg", "TI"], " does."}], "UsageDescription", ...]`. These are never ignored: left in place they are published as written, and the check warns that the function's name is missing from the usage (`UsageMissingSymbol`, an Error when submitting).

**Good content.** The input is BoxData: the function's name as a plain string, every argument as `StyleBox["name", "TI"]`. This is what Template Input writes:

```wl
Cell[BoxData[RowBox[{"StringCounts", "[", RowBox[{StyleBox["str", "TI"], ",", StyleBox["patt", "TI"]}], "]"}]],
  "UsageInputs", FontFamily -> "Source Sans Pro"]
```

Other parts of an input template (all accepted by the check):

| Part | Boxes |
|---|---|
| No arguments | `RowBox[{"StringCounts", "[", "]"}]` |
| Indexed arguments and a sequence | `RowBox[{"{", RowBox[{SubscriptBox[StyleBox["patt", "TI"], StyleBox["1", "TR"]], ",", SubscriptBox[StyleBox["patt", "TI"], StyleBox["2", "TR"]], ",", StyleBox["\[Ellipsis]", "TR"]}], "}"}]` |
| Operator form | `RowBox[{RowBox[{"StringCounts", "[", StyleBox["patts", "TI"], "]"}], "[", StyleBox["str", "TI"], "]"}]` |
| A literal string | `"\"Words\""` |
| A string whose content is an argument (only in a `Notebook` expression: the notebook tools refuse it) | `"\"\!\(\*StyleBox[\"prop\",\"TI\"]\)\""` |
| A System symbol | the plain string `"Automatic"`, or a link `ButtonBox["All", BaseStyle -> "Link", ButtonData -> "paclet:ref/All"]` (Template Input writes a link `TagBox`) |

Keep `,`, `{`, `}`, `[` and `]` out of a TI `StyleBox` and style each argument separately; the check flags them (`ExcessiveArgFormat`).

The description is text that continues the input as a sentence: it starts with a lower-case verb, refers to every argument as a TI argument, and ends with a period. Two accepted forms:

```wl
Cell[TextData[{"counts the matches of each pattern in ", StyleBox["patts", "TI"], " in ", StyleBox["str", "TI"], "."}],
  "UsageDescription"]
Cell[TextData[{"checks whether ", Cell[BoxData[StyleBox["group", "TI"]], "InlineFormula", FontFamily -> "Source Sans Pro"],
   " acts transitively on its natural permutation domain."}], "UsageDescription"]
```

**Write it:** replace the placeholder pair through their ids (`c11` and `c12` in [4.1](#41-how-the-cells-read)), then add more pairs after it, in one WriteCells call:

```
<cell id='c11'><RawBoxes>RowBox[{"StringCounts", "[", RowBox[{StyleBox["str", "TI"], ",", StyleBox["patts", "TI"]}], "]"}]</RawBoxes></cell>
<cell id='c12'>counts the matches of each pattern in <RawBoxes>StyleBox["patts", "TI"]</RawBoxes> in <RawBoxes>StyleBox["str", "TI"]</RawBoxes>.</cell>
<cell style='UsageInputs' options='FontFamily -> "Source Sans Pro"'><RawBoxes>RowBox[{RowBox[{"StringCounts", "[", StyleBox["patts", "TI"], "]"}], "[", StyleBox["str", "TI"], "]"}]</RawBoxes></cell>
<cell style='UsageDescription'>represents an operator form of <RawBoxes>Cell[BoxData["StringCounts"], "InlineFormula", FontFamily -> "Source Sans Pro"]</RawBoxes> that can be applied to <RawBoxes>StyleBox["str", "TI"]</RawBoxes>.</cell>
```

UsageInputs cells are not evaluatable, so this group has no Output cells.

### Details & Options

Under the Documentation section. **For:** everything a user needs beyond the usage lines: accepted inputs, the form of the result, edge cases, background, the algorithm, and the options table.

**Placeholder:** `Cell["Additional information about usage and options.", "Notes", ...]`.

**Good content:** `Notes` cells (shown as bullets), full sentences ending in a period, and `TableNotes` tables introduced by a Notes cell ending in a colon. Approved notebooks use no `Item` cells here.

```wl
Cell[TextData[{"Each element of ", StyleBox["patts", "TI"], " can be any pattern that ",
   ButtonBox["StringCases", BaseStyle -> "Link", ButtonData -> "paclet:ref/StringCases"], " accepts."}], "Notes"]
Cell[TextData[{Cell[BoxData["StringCounts"], "InlineFormula", FontFamily -> "Source Sans Pro"],
   " returns an association whose keys are the patterns."}], "Notes"]
Cell["The following options can be given:", "Notes"]
Cell[BoxData[GridBox[{
   {Cell[TextData[Cell[BoxData[ButtonBox["IgnoreCase", BaseStyle -> "Link", ButtonData -> "paclet:ref/IgnoreCase"]], "InlineFormula", FontFamily -> "Source Sans Pro"]], "TableText"],
    Cell[TextData[Cell[BoxData[ButtonBox["False", BaseStyle -> "Link", ButtonData -> "paclet:ref/False"]], "InlineFormula", FontFamily -> "Source Sans Pro"]], "TableText"],
    Cell["whether to ignore letter case", "TableText"]},
   {Cell[TextData[Cell[BoxData["\"MinCount\""], "InlineFormula", FontFamily -> "Source Sans Pro"]], "TableText"],
    Cell["0", "TableText"],
    Cell["smallest count to include", "TableText"]}}]], "TableNotes"]
```

An option table has three columns: option name, default value, description (lower case, no final period). No header row. Built-in option names and symbol values are links; string option names are quoted strings in an InlineFormula. A table of possible values has two columns.

**Write it:** EditInCell or WriteCells on the placeholder, then new cells after it. Write the table as a `TableNotes` cell whose body is one `<RawBoxes>GridBox[...]</RawBoxes>` ([4.2](#42-writing-the-wfr-cell-forms)). The check sees almost nothing in this section (curly quotes, `...`, raw URLs, unformatted code and missing links all pass), so check it yourself against `references/style-guide.md`.

### Examples

**For:** runnable examples, from the simplest to the unusual. This section becomes the examples of the documentation page.

**Placeholders:**

- Basic Examples: `Cell["Text about the example:", "Text", ...]`, then `MyFunction[x, y]` with the Output `x y`
- Scope: `Cell["Text about additional examples expanding scope (and see other sections for options, applications, etc):", "Text", ...]`, then `MyFunction[x, y, z]` with the Output `x y z`
- Options, Applications, Properties and Relations, Possible Issues, Neat Examples: empty subsection headers

All of them are dropped silently if left unchanged, so a notebook with no real examples still passes the check. Replace every placeholder, and delete the subsection headers you don't use.

**Subsections,** in this order (`Subsection` cells you can edit):

| Subsection | Holds |
|---|---|
| Basic Examples | the most basic uses |
| Scope | the input forms, display conventions, threading over lists |
| Options | one `Subsubsection` per option, named without quotes (`IgnoreCase`, not `"IgnoreCase"`) |
| Applications | real uses in a field |
| Properties and Relations | relations to other functions, identities |
| Possible Issues | limitations and surprising behavior, with the messages it gives |
| Neat Examples | unusual or fun uses |

**An example** is a `Text` caption that ends with a colon, followed by one or more Input cells, each with its Output. Inputs use the function's bare name (`StringCounts[...]`), not `ResourceFunction["StringCounts"]`, because the Definition section has been evaluated. Other resource functions are written as `ResourceFunction["Other"][...]`.

**Delimiters** separate the examples within a subsection: one between two examples, none first or last in a subsection, no two in a row, none right after a header (the check warns about those, `EdgeDelimiters`). The first example of a subsection has none. Use delimiters, not page breaks.

The exact cells of a subsection with two examples:

```wl
Cell["Basic Examples", "Subsection"]
Cell["Count two letters in a string:", "Text"]
Cell[BoxData[RowBox[{"StringCounts", "[", RowBox[{"\"hello world\"", ",", RowBox[{"{", RowBox[{"\"l\"", ",", "\"o\""}], "}"}]}], "]"}]], "Input", CellLabel -> "In[1]:="]
Cell[BoxData[RowBox[{"<|", RowBox[{RowBox[{"\"l\"", "->", "3"}], ",", RowBox[{"\"o\"", "->", "2"}]}], "|>"}]], "Output", CellLabel -> "Out[1]="]
Cell[BoxData[InterpretationBox[Cell["\t", "ExampleDelimiter"], $Line = 0; Null]], "ExampleDelimiter"]
Cell[TextData[{"Use ", Cell[BoxData["StringCounts"], "InlineFormula", FontFamily -> "Source Sans Pro"],
   " with patterns that are not strings:"}], "Text"]
Cell[BoxData[RowBox[{"StringCounts", "[", RowBox[{"\"a1b22\"", ",", RowBox[{"{", RowBox[{"DigitCharacter", ",", "LetterCharacter"}], "}"}]}], "]"}]], "Input", CellLabel -> "In[2]:="]
Cell[BoxData[RowBox[{"<|", RowBox[{RowBox[{"DigitCharacter", "->", "3"}], ",", RowBox[{"LetterCharacter", "->", "2"}]}], "|>"}]], "Output", CellLabel -> "Out[2]="]
```

The front end groups each delimiter with the example after it; you don't need to write the groups.

**Write it:** replace the Basic Examples placeholders, then add cells after them. After the Definition is evaluated, one call with `evaluate: true`:

```
<cell id='c21'>Count two letters in a string:</cell>
<cell id='c22'>StringCounts["hello world", {"l", "o"}]</cell>
<cell style='ExampleDelimiter' after='c22'/>
<cell style='Text'>Use <RawBoxes>Cell[BoxData["StringCounts"], "InlineFormula", FontFamily -> "Source Sans Pro"]</RawBoxes> with patterns that are not strings:</cell>
<cell style='Input'>StringCounts["a1b22", {DigitCharacter, LetterCharacter}]</cell>
```

Here `c21` and `c22` are the placeholder caption and input. The evaluation replaces the placeholder Output after `c22`, and `after='c22'` puts the delimiter after that output. Delete the Scope placeholders and empty subsections you don't fill (`<cell id='c25' delete='true'/>`, one tag per cell).

### Contributed By

Under Source & Additional Information (a closed group in a fresh notebook). **For:** the person, people or organization publicly credited.

**Placeholder:** `Cell["Author Name", "Text", ...]` (the check warns `AuthorNotSet` while it is there).

**Good content:** one plain-text cell: `Cell["Jane Doe", "Text"]`. Use the name the user gives. Without one, use the value of `$CloudAccountName` if it is a string, tell the user that you did, and offer to change it. Otherwise ask; don't guess.

**Write it:** EditInCell on the placeholder.

### Keywords

**For:** search terms: functional areas, algorithm names, related concepts, synonyms.

**Placeholder:** `Cell["keyword 1", "Item", ...]`.

**Good content:** one `Item` cell per keyword, mostly lower-case phrases, no commas inside a cell (the check warns `CommaSeparated`):

```wl
Cell["string patterns", "Item"]
Cell["counting", "Item"]
```

**Write it:** replace the placeholder, then add `<cell style='Item'>counting</cell>` cells after it.

### Categories

**For:** the repository pages the function is listed on.

**Placeholder:** the checkbox cell with nothing checked. The check does not warn when nothing is checked.

**Good content:** one to three checked boxes. The 27 categories:

- Cloud & Deployment
- Core Language & Structure
- Data Manipulation & Analysis
- Engineering Data & Computation
- External Interfaces & Connections
- Financial Data & Computation
- Geographic Data & Computation
- Geometry
- Graphs & Networks
- Higher Mathematical Computation
- Images
- Just For Fun
- Knowledge Representation & Natural Language
- Machine Learning
- Notebook Documents & Presentation
- Programming Utilities
- Repository Tools
- Scientific and Medical Data & Computation
- Social, Cultural & Linguistic Data
- Sound & Video
- Strings & Text
- Symbolic & Numeric Computation
- System Operation & Setup
- Time-Related Computation
- User Interface Construction
- Visualization & Graphics
- Wolfram Physics Project

**Set it:** with the evaluator, `setCheckboxes[nbo, "Categories-Checkboxes", ...]` ([section 5](#5-the-checkbox-cells)). Spell the names exactly as above.

### Related Symbols

**For:** up to twenty documented System symbols related to the function, shown as "See Also" links.

**Placeholder:** `Cell[BoxData[RowBox[{"SymbolName", " ", RowBox[{"(", RowBox[{"documented", " ", "Wolfram", " ", "Language", " ", "symbol"}], ")"}]}]], "RelatedSymbol", ...]`. Unlike the other placeholders it is not ignored in a notebook made in the front end: it gives the warning `NotAValidSymbolName` until you replace or delete it.

**Good content:** one cell per symbol, just the name. Published notebooks use `Item`; the template's own style `RelatedSymbol` works too:

```wl
Cell["StringCount", "Item"]
Cell["StringCases", "RelatedSymbol"]
```

**Write it:** replace the placeholder with `<cell id='c37'>StringCount</cell>` (it keeps the style `RelatedSymbol`), then add `<cell style='RelatedSymbol'>StringCases</cell>` cells after it.

### Related Resource Objects

**For:** names of published resources from any Wolfram repository that relate to the function.

**Placeholder:** `Cell["Resource Name (resources from any Wolfram repository)", "Item", ...]`.

**Good content:** `Cell["StringFrequencies", "Item"]`, one exact resource name per cell. The check looks the names up online and suggests a fix for near misses (`AlmostAValidResourceName`).

### Source/Reference Citation

**For:** a bibliographic citation of the source of the function or its algorithm (a paper, a book, a code repository).

**Placeholder:** `Cell["Source, reference or citation information", "Text", ...]`.

**Good content:** one `Text` cell per reference:

```wl
Cell[TextData[{"M. Cook, \"Universality in Elementary Cellular Automata,\" ",
   StyleBox["Complex Systems", FontSlant -> "Italic"], ", 15(1), 2004, pp. 1-40."}], "Text"]
```

A raw URL in the text gives a hint (`TextURL`); make it a hyperlink or leave it out. In cell syntax, write the italic journal name as `*Complex Systems*`.

### Links

**For:** web pages with more information.

**Placeholder:** `Cell["Link to other related material", "Item", ...]`.

**Good content:** one `Item` cell per link, a labeled hyperlink, not a raw URL (`StringLink`):

```wl
Cell[TextData[ButtonBox["Transitive Group -- from Wolfram MathWorld", BaseStyle -> "Hyperlink",
   ButtonData -> {URL["https://mathworld.wolfram.com/TransitiveGroup.html"], None},
   ButtonNote -> "https://mathworld.wolfram.com/TransitiveGroup.html"]], "Item"]
```

**Write it:** `<cell style='Item'>[Transitive Group -- from Wolfram MathWorld](https://mathworld.wolfram.com/TransitiveGroup.html)</cell>`.

### Tests

**For:** tests that verify the function works in any environment. Optional, but approved notebooks usually have real ones.

**Placeholder:** `MyFunction[x, y]` with the Output `x y`. It is ignored if unchanged, so it never fails, but replace or delete it.

**Good content:** either form, one output per input:

- Input/Output pairs. The expected value is the Output; a Message cell after the input is an expected message. Evaluate the inputs to get the outputs.

  ```wl
  Cell[BoxData[RowBox[{"StringCounts", "[", RowBox[{"\"aaa\"", ",", RowBox[{"{", "\"a\"", "}"}]}], "]"}]], "Input"]
  Cell[BoxData[RowBox[{"<|", RowBox[{"\"a\"", "->", "3"}], "|>"}]], "Output"]
  ```

  This becomes `VerificationTest[ResourceFunction["StringCounts"]["aaa", {"a"}], <|"a" -> 3|>, {}, TestID -> "StringCounts-0001"]`.
- `VerificationTest[...]` inputs, which also allow test options. Leave them unevaluated, or keep their `TestObject` outputs:

  ```
  <cell style='Input'>VerificationTest[StringCounts["aaa", {"a"}], <|"a" -> 3|>]</cell>
  ```

### Compatibility

Five subsubsections, each under a locked header.

| Part | Placeholder (template default) | Good content | How to set |
|---|---|---|---|
| Wolfram Language Version | `Cell["14.3+", "Text", CellTags -> {"CompatibilityWolframLanguageVersionRequired", "DefaultContent", "ScrapeDefault"}, ...]` | The lowest version the code needs, as `"13.0+"`. Unlike other placeholders the default is used as written. An invalid value is an Error (`InvalidVersion`). | EditInCell on the cell (it is editable); its tags are kept |
| Operating System | all three checked | Uncheck systems where the function can't work. At least one must stay checked. | `setCheckboxes` |
| Environments | all seven checked | Uncheck environments where it can't work, for example Script, WebAPI and Scheduled for a function that needs a notebook front end. At least one must stay checked. | `setCheckboxes` |
| Cloud Support | checked | Uncheck if the function doesn't work in the public Wolfram Cloud | `setCheckboxes` |
| Required Features | none checked | Check Notebooks (needs a front end), Parallel Kernels, or Cloud Access (uses the network or the cloud) | `setCheckboxes` |

The defaults are published as real values, so review them for every function.

### Author Notes

**For:** optional published notes near the bottom of the page: background, implementation details, limitations, possible improvements, version release notes.

**Placeholder:** `Cell["Additional information about limitations, issues, etc.", "Text", ...]`.

**Good content:** `Text` (and `Item`) cells. Delete the placeholder if there are no notes.

### Submission Notes

**For:** messages to the reviewers. Never published. For an update, say what changed.

**Placeholder:** `Cell["Additional information for the reviewer.", "Text", ...]`.

**Good content:** `Text` cells. Delete the placeholder if there is nothing to say.

---

## 7. Other cells you may meet

- **`"AuthorComment"` and `"ReviewerComment"` cells** (blue and green frames, with a label, a date and a "Reply »" button): comments between the author and the reviewers. They are never published. See `references/review-comments.md` before touching them.
- **`"Excluded"` as a second style** (`Cell[..., "Text", "Excluded"]`, a red bracket labeled "excluded"): kept in the definition notebook only. Useful for notes to the user that must not be published.
- **Hint cells and pods** that Check attaches to cells: they are attached cells, not notebook content. ``DefinitionNotebookClient`ClearAttachedHints[nbo]`` removes them.
- **Docked cells** (the two toolbars) come from the stylesheet and are not notebook content.
