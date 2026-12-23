---
name: resource-function-authoring
description: Create, fill in, check, test-deploy and update Wolfram Function Repository function definition notebooks, and answer reviewer comments on a submission. Use this skill whenever the user wants to turn Wolfram Language code into a resource function or ResourceFunction ("make this a resource function"), write or fix a function definition notebook, publish, share or deploy a function, prepare a submission to the Wolfram Function Repository, respond to reviewer comments on a submission, or update a published resource function. Use it even when the user only says "publish my function" or "submit this", and whenever the notebook context says the user's notebook has ResourceType Function.
license: MIT
metadata:
  author: Wolfram Research
---

# Resource function authoring

This skill turns Wolfram Language functions into resource functions for the Wolfram Function Repository: you create the function definition notebook, fill it in to the repository's standards, check it, deploy a private test copy, answer reviewer comments, and prepare updates of published functions. You prepare; the user submits.

## Never submit for the user

Submitting publishes under the user's name and starts the repository's review, so it is always the user's own action. Never call ``DefinitionNotebookClient`SubmitRepository``, ``DefinitionNotebookClient`SubmitRepositoryUpdate`` or `ResourceSubmit`, and never press or trigger the toolbar's "Submit to Repository" or "Submit Update" buttons, even when the user asks you to do everything. Prepare and check the notebook, save it, and tell the user to press the button.

## What a function definition notebook is

It is the source of a resource function: a notebook made from a fixed template, whose `TaggingRules` contain `"ResourceType" -> "Function"`, with an embedded stylesheet that gives it a toolbar (Check, Preview, Deploy, Submit to Repository). Its sections, in order:

- Title (the function's name) and Description (a one-line summary)
- Definition (the code)
- Documentation: Usage, Details & Options
- Examples: Basic Examples, Scope, Options, Applications, Properties and Relations, Possible Issues, Neat Examples
- Source & Additional Information: Contributed By, Keywords, Categories, Related Symbols, Related Resource Objects, Source/Reference Citation, Links, Tests, Compatibility
- Author Notes (published) and Submission Notes (for the reviewers only)

Why the exact cell forms matter:

- Checking, deploying and submitting find each section through the CellTags of its locked header cell and take the cells in the header's group. They read each cell by its style: a `UsageInputs` cell is a usage template, a `Text` cell before an `Input` is an example caption. A cell outside the sections is not used (the checker reports it as an Error), and a cell in the wrong style is misread.
- Placeholder cells are recognized by their exact text and style, and most are dropped without a word. A notebook full of leftovers can pass the check, but the reviewers see them.
- The documentation page is built from the cells' boxes: arguments in the TI style, code in inline formulas, links to System symbols, delimiters between examples. The checker flags some wrong forms; the reviewers look at all of them.

## Where you are working

**Notebook Assistant** (Chatbook's AI assistant in the Wolfram desktop app) has the notebook tools (ListNotebooks, OpenNotebook, GetOutline, ReadCells, SearchNotebook, EditInCell, WriteCells) and a Wolfram Language evaluator that runs in the user's own kernel session, connected to their front end.

- **Read and write cells with the notebook tools**, the Title and the Description included. The user sees each edit as a change to accept or reject. Cells written from the evaluator (`NotebookWrite`) skip that review, so write only the [checkboxes](#the-checkbox-cells) that way.
- **Use the evaluator for what the notebook tools can't do:** try code, create a notebook, set the checkboxes, check, deploy and save.
- When the user's notebook is a definition notebook, the notebook context says `ResourceType: Function (a resource definition notebook)` and gives the notebook's `NotebookObject[...]` to use in the evaluator. If the notebook you need is another one, find it with ListNotebooks and GetOutline: a function definition notebook starts with a Title, a one-line description and a Definition section. Ask the user which one they mean if there are several. Its `NotebookObject` for the evaluator, from its id (here `3d89a628`):

  ```wl
  nbo = SelectFirst[Notebooks[], StringStartsQ[#[[2]], "3d89a628"] &]
  ```
- The evaluator shares the user's session, so your variables and helpers land among theirs. Before you assign common names such as `nb`, `file` or `info`, check ``Names["Global`*"]`` and pick other names if the user has them.
- If you have no evaluator tool (the user turned it off), you can still read and write every cell except the checkboxes, but not evaluate cells, create a notebook, check or deploy. Say so, and that the user can turn the evaluator on in the assistant's tool settings.

**Notebook Assistant with notebook editing off** (you have the activate_skill tool but no WriteCells): editing is a setting, and in some versions a preview that is off by default. When the task would change the user's notebook, tell them that they can turn on "Allow the AI Assistant to edit notebooks" in the preferences window (menu: Edit > Preferences..., or on a Mac, Settings... in the application menu), on the Notebooks tab of AI Settings, and give them the content to put in until then. Don't write it into the notebook from the evaluator or change its file instead. You can still create a new notebook, check and deploy.

**In other apps** (for example Claude Code with the Wolfram MCP server) you have a Wolfram Language evaluator, usually in a separate kernel, and perhaps Markdown notebook tools that lose cell styles, tags and boxes. Read `references/evaluator-only.md` before you touch a notebook: you read the `.nb` file into the kernel with `Get`, change the `Notebook` expression, save it with `Export`, and use `UsingFrontEnd` with a hidden notebook to check and deploy. Ask the user for the file's path, and ask them to save and close the notebook before you change the file; otherwise their next save overwrites your work.

Before you build, check or deploy a notebook, load the paclets in the evaluator:

```wl
Needs["DefinitionNotebookClient`" -> None];
Needs["FunctionResource`" -> None];
```

`-> None` keeps the paclets off `$ContextPath`, so use full names such as ``DefinitionNotebookClient`CheckDefinitionNotebook``.

## Reference files

Read a reference when the task needs it, not all at once. In Notebook Assistant, read one with the skill tool (activate_skill): give the skill's name, `resource-function-authoring`, and the file's path, such as `references/notebook-structure.md`. Elsewhere, read the file at that path in this skill's folder.

| File | Read it when you |
|---|---|
| `references/notebook-structure.md` | write or change cells: every section in order, its placeholders, the exact cell of each kind, how to write it with the notebook tools, the values of the checkboxes |
| `references/style-guide.md` | write content or review a notebook: the repository's style rules and the pre-submission checklist |
| `references/create-and-update.md` | create a notebook (empty, from a description, from session code), clean up template leftovers, open it for the user, or start an update of a published function |
| `references/check-and-deploy.md` | run the checker, fix its hints, make and test a private deployment, clean up deployments, hand over for submission |
| `references/review-comments.md` | work on a notebook that came back from review with comments |
| `references/evaluator-only.md` | work in another app, with only a Wolfram Language evaluator |

## Rules that keep the notebook right

- **Start from the template.** Never build a definition notebook from a plain `Notebook[...]` or from Markdown: the template's TaggingRules and stylesheet are what make it one. Leave the notebook's options alone.
- **Keep content inside the sections**, after the section's header, and never change or delete the header cells.
- **The Title is the function's name**, and the Definition must define a symbol with exactly that name. Agree on it with the user: a specific CamelCase name that is neither a System symbol nor a published resource (`references/style-guide.md`).
- **Replace or delete every placeholder** (`MyFunction`, "keyword 1", "Text about the example:", ...) and delete the example subsections you don't use. The checker reports almost none of these.
- **Evaluate the Definition before you write examples**, and get every Output by evaluating its Input; never type an output. After a change to the definition, evaluate the examples and tests again.
- **Write the function in examples by its bare name** (`StringCounts[...]`), and other resource functions as `ResourceFunction["Other"][...]`.
- **Credit the right person in Contributed By**, whose name is published. Use the name the user gives, and keep one that is already there. If there is none, evaluate `$CloudAccountName`: if it is a string (the user is signed in to the Wolfram Cloud), use it as the initial default. Then tell the user and offer to change it, for example: "I used your cloud account name, Jane Doe, for Contributed By. Would you like me to credit a different name?" Otherwise ask for the name; don't guess it from `$Username`, an email address or anything else. Add a note that an AI helped only if the user wants one.
- **Checking and deploying run the Definition code** in the kernel that calls them; in Notebook Assistant that is the user's session. Say so first if the code is slow, uses the network or has side effects.
- **Deploy with ``DefinitionNotebookClient`DeployResource``**, never by scraping the notebook yourself. Test deployments are private (`"CloudPrivate"`) unless the user asks otherwise. Remove them when testing is done, unless the user wants to keep one.
- **Don't overwrite the user's files** without asking, and agree on a file name before you save a new notebook.

## The cell forms

The example function in this skill is `StringCounts[str, patts]`. Every form below and many more are in `references/notebook-structure.md`.

**Usage:** one `UsageInputs`/`UsageDescription` pair per way of calling the function. The input is BoxData with the name plain and each argument in `StyleBox[..., "TI"]`. The description starts with a lower-case verb, templates each argument it mentions, and ends with a period.

```wl
Cell[BoxData[RowBox[{"StringCounts", "[", RowBox[{StyleBox["str", "TI"], ",", StyleBox["patts", "TI"]}], "]"}]],
  "UsageInputs", FontFamily -> "Source Sans Pro"]
Cell[TextData[{"counts the matches of each pattern in ", StyleBox["patts", "TI"], " in ", StyleBox["str", "TI"], "."}],
  "UsageDescription"]
```

**Examples:** each example is a `Text` caption that ends with a colon, then Input cells, each with its one Output. An `ExampleDelimiter` goes between two examples of a subsection, never first or last.

```wl
Cell["Count two letters in a string:", "Text"]
Cell[BoxData[RowBox[{"StringCounts", "[", RowBox[{"\"hello world\"", ",", RowBox[{"{", RowBox[{"\"l\"", ",", "\"o\""}], "}"}]}], "]"}]], "Input"]
(* the Output cell, made by evaluating the input *)
Cell[BoxData[InterpretationBox[Cell["\t", "ExampleDelimiter"], $Line = 0; Null]], "ExampleDelimiter"]
Cell[TextData[{"Use ", Cell[BoxData["StringCounts"], "InlineFormula", FontFamily -> "Source Sans Pro"],
   " with patterns that are not strings:"}], "Text"]
```

**Details & Options:** `Notes` cells with full sentences, and option tables as `TableNotes` grids of `TableText` cells: option, default value, and a lower-case description without a final period. No header row. A Notes cell ending in a colon introduces the table.

```wl
Cell["The following options can be given:", "Notes"]
Cell[BoxData[GridBox[{
   {Cell[TextData[Cell[BoxData[ButtonBox["IgnoreCase", BaseStyle -> "Link", ButtonData -> "paclet:ref/IgnoreCase"]], "InlineFormula", FontFamily -> "Source Sans Pro"]], "TableText"],
    Cell[TextData[Cell[BoxData[ButtonBox["False", BaseStyle -> "Link", ButtonData -> "paclet:ref/False"]], "InlineFormula", FontFamily -> "Source Sans Pro"]], "TableText"],
    Cell["whether to ignore letter case", "TableText"]}}]], "TableNotes"]
```

**In any text:** an argument is `StyleBox["str", "TI"]`; code and the function's own name are `Cell[BoxData[...], "InlineFormula", FontFamily -> "Source Sans Pro"]`; a System symbol is a link, `ButtonBox["StringCases", BaseStyle -> "Link", ButtonData -> "paclet:ref/StringCases"]`.

**Source & Additional Information:** one cell per item: a `Text` cell with the name to credit, an `Item` cell per keyword, link or related resource, a `RelatedSymbol` cell per documented System symbol.

### Writing them with the notebook tools

The cell syntax turns Markdown into chat-style cells, which is wrong for several of these styles, so write them this way. Here `c1` and `c2` stand for the Title and the Description, `c11` and `c12` for the template's usage placeholders, and `c21` and `c22` for its Basic Examples caption and input; use the ids you read.

```
<cell id='c1'>StringCounts</cell>
<cell id='c2'>Count the matches of several string patterns at once</cell>
```

```
<cell id='c11'><RawBoxes>RowBox[{"StringCounts", "[", RowBox[{StyleBox["str", "TI"], ",", StyleBox["patts", "TI"]}], "]"}]</RawBoxes></cell>
<cell id='c12'>counts the matches of each pattern in <RawBoxes>StyleBox["patts", "TI"]</RawBoxes> in <RawBoxes>StyleBox["str", "TI"]</RawBoxes>.</cell>
<cell style='UsageInputs' options='FontFamily -> "Source Sans Pro"'><RawBoxes>RowBox[{RowBox[{"StringCounts", "[", StyleBox["patts", "TI"], "]"}], "[", StyleBox["str", "TI"], "]"}]</RawBoxes></cell>
<cell style='UsageDescription'>represents an operator form of <RawBoxes>Cell[BoxData["StringCounts"], "InlineFormula", FontFamily -> "Source Sans Pro"]</RawBoxes> that can be applied to <RawBoxes>StyleBox["str", "TI"]</RawBoxes>.</cell>
```

```
<cell id='c21'>Count two letters in a string:</cell>
<cell id='c22'>StringCounts["hello world", {"l", "o"}]</cell>
<cell style='ExampleDelimiter' after='c22'/>
<cell style='Text'>Use <RawBoxes>Cell[BoxData["StringCounts"], "InlineFormula", FontFamily -> "Source Sans Pro"]</RawBoxes> with patterns that are not strings:</cell>
<cell style='Input'>StringCounts["a1b22", {DigitCharacter, LetterCharacter}]</cell>
```

Write the examples with `evaluate: true` once the Definition has been evaluated: the evaluation writes the Outputs and replaces the placeholder output after `c22`, and `after='c22'` puts the delimiter after that output.

- The Title and the Description can be changed but not moved or deleted. Write plain text to their ids, without an `options` attribute: it would replace the `Deletable -> False` that they have.
- A body that is exactly one `<RawBoxes>RowBox[...]</RawBoxes>` gives a BoxData `UsageInputs` cell. Plain text such as `StringCounts[str, patts]` gives a string cell, which fails the usage check. Give a new `UsageInputs` cell the `FontFamily` option as above, or it shows in a bold code font.
- Double backticks in new text give an `InlineCode` cell, which renders as code rather than in the documentation style, and the checker doesn't notice. Write new arguments as `<RawBoxes>StyleBox["x", "TI"]</RawBoxes>` and code as an `InlineFormula` in `<RawBoxes>`. A TI argument already in a cell reads as ``x``; writing it back that way keeps it.
- `*x*` gives italic text, not a TI argument. A Markdown table gives chat boxes, not a `TableNotes` grid: write `<cell style='TableNotes'><RawBoxes>GridBox[...]</RawBoxes></cell>`.
- `<cell style='ExampleDelimiter'/>` gives the full delimiter cell. A System symbol link is `[StringCases](paclet:ref/StringCases)`.
- Delete a placeholder with `<cell id='c25' delete='true'/>`.

## The checkbox cells

The checkboxes of Categories and Compatibility are in cells that are not editable, so the notebook tools can read them but refuse to change them.

**Read them** with the notebook tools: SearchNotebook for `✓` lists every checked box of the notebook, and ReadCells shows a cell's boxes as `[✓]` and `[ ]` (give `full: true` for Categories, whose list is cut otherwise).

**Set them** with the evaluator, and tell the user which boxes you set, since these writes are not shown as changes. A box is checked when the first argument of its `CheckboxBox` is its value, and unchecked when it is `False`. Writing into a locked cell does nothing, so read the cell, unlock it, and replace it with the rewritten copy, which brings the lock back:

```wl
nbo = NotebookObject[...];  (* copy it from the notebook context *)

setCheckboxes[nbo_NotebookObject, tag_String, rules_] :=
  Module[{cell = First @ Cells[nbo, CellTags -> tag], new},
    new = NotebookRead[cell] /. rules;
    SetOptions[cell, Editable -> True, Deletable -> True];
    NotebookWrite[cell, new];
    Cases[new, CheckboxBox[v : Except[False], {False, v_}] :> v, Infinity]];

(* check two categories *)
setCheckboxes[nbo, "Categories-Checkboxes",
  CheckboxBox[False, {False, v : "Strings & Text" | "Programming Utilities"}] :> CheckboxBox[v, {False, v}]];
(* uncheck two environments *)
setCheckboxes[nbo, "CompatibilityEvaluationEnvironment-Checkboxes",
  CheckboxBox[v : "WebAPI" | "Scheduled", {False, _}] :> CheckboxBox[False, {False, v}]]
```

- `setCheckboxes` returns the values that are checked now. Go by that: while other edits wait for the user, the notebook tools may still show the old state.
- The other checkbox cells are tagged `"CompatibilityOperatingSystem-Checkboxes"`, `"CompatibilityCloudSupport-Checkboxes"` and `"CompatibilityFeatures-Checkboxes"`. Their values are in the table in section 5 of `references/notebook-structure.md`, and the 27 category names under Categories in its section 6.
- The Wolfram Language version under Compatibility is an ordinary cell: change it with EditInCell.
- With only an evaluator, change the boxes in the `Notebook` expression instead (`references/evaluator-only.md`).

## Workflows

### 1. Make a new resource function

From a description, or from a function the user defined in their session ("make this a resource function"). Details and the helpers named here: `references/create-and-update.md`.

1. Look for a System symbol or a published resource function that already does this, and tell the user if you find one.
2. Agree with the user on the function's name. If they gave no name to credit in Contributed By, start with `$CloudAccountName` as the rules above say, and tell them, with the offer to change it, when you present the notebook.
3. Write the code (or take theirs) and try it in the evaluator. Fix what the style guide rules out, such as options named by new symbols, `Module`-local helper functions, or files and code loaded from elsewhere (`references/style-guide.md`).
4. Build the notebook with ``DefinitionNotebookClient`GenerateDefinitionNotebook["Function", info]``, filling every section you can, and always giving `"Name"` and `"Description"`. For a session function, rename its symbol to the Title and pass its definitions. Then remove the template's leftovers and add cell IDs (`removeLeftovers`, `addCellIDs`).
5. Open it. In Notebook Assistant, `NotebookPut[nb]` opens it, unsaved, in the user's front end; offer to save it. With only an evaluator, `Export` it to a file the user agrees to.
6. Set what `info` can't, such as the Compatibility checkboxes (see [The checkbox cells](#the-checkbox-cells); with only an evaluator, in the expression before you export it). Go through the checklist in `references/style-guide.md`, then check it (workflow 3) and test it (workflow 4).

If the user wants an empty notebook to fill in together, evaluate `CreateNotebook["FunctionResource"]` in Notebook Assistant: it opens one in the user's front end, the same as the menu item File > New > Resource/Repository Item > Function Resource. Fill it as in workflow 2. If they only want the function callable from their cloud account, without documentation, see "Quick deploy" in `references/create-and-update.md`.

### 2. Fill in or improve a definition notebook

1. Read the notebook: the notebook context, then ReadCells for the cells it doesn't show. Note every placeholder and every section that is missing or below the style guide.
2. Set the Title and the Description.
3. Write the Definition into its Input cells and evaluate them before anything else: `evaluate: true` in the call that writes them, or a later WriteCells call that names only them (`<cell id='c4'/>`) with `evaluate: true`.
4. Write the Usage pairs, then Details & Options.
5. Write the examples, subsection by subsection, with `evaluate: true`. Delete placeholder examples and unused subsections.
6. Fill in Contributed By, Keywords, Related Symbols, Related Resource Objects, Source/Reference Citation, Links and Tests (evaluated). Delete the placeholders of what stays empty, including Author Notes and Submission Notes.
7. Set the checkboxes of Categories and Compatibility with the evaluator, and the Wolfram Language version with EditInCell.
8. Tell the user which checkboxes you set, and the name in Contributed By if you used `$CloudAccountName` (offer to change it). Ask them to review and accept your other changes before you check.

The cells and placeholders of each section: `references/notebook-structure.md`. What good content is: `references/style-guide.md`.

### 3. Check it and fix the hints

1. If you edited with the notebook tools, the user must accept those edits first. Until then the cells are marked up as changes, and the check reports on the wrong content. So end the editing turn by asking the user to review and accept the changes, and check after that.
2. Run the checker:

   ```wl
   hints = DefinitionNotebookClient`CheckDefinitionNotebook[nbo,
      "Format" -> {"List", {"CellID", "Level", "Tag", "Message", "Parameters"}}]
   ```

   With only an evaluator, check the saved file inside `UsingFrontEnd` (`references/evaluator-only.md`).
3. Fix every Error and Warning; treat `UsageMissingSymbol` as an Error, which it becomes when the user submits. Fix the Suggestions that are right for this notebook. The tag and the message usually say which cell a hint is about; if not, read it with `NotebookRead[First[Cells[nbo, CellID -> id]]]`. Make the fixes with the notebook tools.
4. Repeat from step 1 until only hints you can explain are left. `{}` means no hints.
5. Review what the checker misses: leftover placeholders and subsections, outputs that don't match the current definition, the Compatibility defaults, the quality of the name and description, the formatting of Details & Options, and code that isn't self-contained. Use the checklist in `references/style-guide.md`.

Each hint's meaning and fix: `references/check-and-deploy.md`.

### 4. Deploy a private test copy and try it

A test deployment loads the function the way users will: from the notebook, not from the user's session. As for the check, the user must accept your notebook-tool edits first.

```wl
DefinitionNotebookClient`DeployResource[nbo, "CloudPrivate"]
ResourceSystemClient`ResourceUnregister["StringCounts", {"KernelSession", "Local"}];   (* forget older versions of the name *)
ResourceFunction["StringCounts"]["hello world", {"l", "o"}]
TestReport[ReleaseHold[ResourceObject["StringCounts"]["VerificationTests"]]]
```

`DeployResource` does the same as the toolbar's Deploy menu: it deploys the function, registers its name and opens its documentation page. So use plain `ResourceFunction["StringCounts"]`, in your tests and in what you tell the user, not the cloud object. The second line matters when the name already meant something, such as the version you deployed before or the published function: without it, `ResourceFunction["StringCounts"]` can still call that older version, with no warning.

The types are `"CloudPrivate"` (only the user's account), `"CloudPublic"` (anyone; only when the user asks for it), `"Local"` (this computer) and `"KernelSession"` (this session only: the quickest test, without the cloud and without a documentation page). The `ResourceUnregister` line is for the cloud types: after `"Local"` clear only `"KernelSession"`, and after `"KernelSession"` leave it out, or it removes the name you just registered.

1. For the cloud types, `$CloudConnected` must be `True`. If it isn't, ask the user to sign in to their Wolfram Cloud account; never handle their password.
2. The function goes to `CloudObject["DeployedResources/Function/StringCounts"]` and replaces what is there. If `FileExistsQ` gives `True` for it and it isn't your own test deployment, ask the user first.
3. Call every example input through `ResourceFunction["StringCounts"]` and compare the results with the notebook's outputs. Run the tests. Try inputs the examples don't cover, and inputs the function should reject.
4. Tell the user that they can call `ResourceFunction["StringCounts"]`, and give them the URL of the cloud object: its documentation page shows how the published function will look. The name works for the user's own account only, so for a public deployment also give the form for other people, `ResourceFunction[CloudObject["https://www.wolframcloud.com/obj/..."]]`.
5. Clean up when testing is done, unless the user wants to keep the deployment, and also before you deploy again (`references/check-and-deploy.md`).

With only an evaluator, deploy inside one `UsingFrontEnd` call on a hidden notebook (`references/evaluator-only.md`).

### 5. Respond to reviewer comments

The notebook came back with `ReviewerComment` cells, and its toolbar shows "Submit Update". Read `references/review-comments.md` first.

1. Work in the returned notebook itself and keep all of its TaggingRules: its `"SubmissionReviewData"` is what lets the user's update go to the same submission. Don't rebuild it or copy its content into a new template.
2. Read every comment and the cells around it, plan a change for each, and agree with the user on the judgment calls.
3. Make the changes inside the template sections, and evaluate the affected examples and tests again.
4. Reply to each comment with an `AuthorComment` cell right after it (after its last reply, if it has some), written with WriteCells in the form that the reference gives: short, specific, in the user's voice. Never edit, move or delete existing comments.
5. Summarize the round in Submission Notes if there were several changes. Then check, test and save, and ask the user to read your replies and press "Submit Update".

### 6. Update a published function

1. Start from the published definition notebook, not an old local copy: `CopyFile[ResourceFunction[name, "DefinitionNotebookObject"], file]`, then add cell IDs and open it (`references/create-and-update.md`).
2. Keep the Title and the notebook's TaggingRules (they carry the published version) as they are.
3. Change the definition, documentation, examples and tests together, and evaluate the examples again.
4. Say what changed and why in Submission Notes. Add release notes for users to Author Notes if the user wants them.
5. Check, test and save, and tell the user to press "Submit to Repository". A dialog then asks for the new version number (Major, Minor, Bugfix or a number of their choice); tell them which fits the change.

## Handing over

When the check is clean, or the hints left are explained, and the test deployment works:

1. Save the notebook (in Notebook Assistant, after the user has accepted your edits).
2. Tell the user what you checked and tested, which hints remain and why, and anything you could not verify.
3. Tell them to press "Submit to Repository" on the toolbar ("Submit Update" in a notebook that came back from review). They may see a dialog about remaining issues, the version dialog for an update, and, if they have no Publisher ID yet, a link to create one.
