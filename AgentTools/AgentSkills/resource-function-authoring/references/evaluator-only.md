# Working with only a Wolfram Language evaluator

For apps that have a Wolfram Language evaluator in a separate kernel, but not the notebook tools of Notebook Assistant. You work on the `.nb` file: read it as a `Notebook` expression, change its cells, save it, and use a hidden front end to check and deploy.

1. [Before you start](#before-you-start)
2. [Helpers](#helpers)
3. [Create a notebook](#create-a-notebook)
4. [Read a notebook](#read-a-notebook)
5. [The sections and their cells](#the-sections-and-their-cells)
6. [Change a notebook](#change-a-notebook)
7. [Check](#check)
8. [Deploy and test](#deploy-and-test)

## Before you start

- **Ask the user for the file's path, and ask them to save and close the notebook.** Otherwise their next save overwrites your work. When you are done, tell them to open it again, or offer `SystemOpen[file]`.
- Don't use Markdown notebook tools (such as ReadNotebook and WriteNotebook of the MCP server) for anything but a quick look: they lose styles, tags and boxes. Don't edit the `.nb` file as text either.
- Don't overwrite a file, or write into the user's folders, without asking.
- **Don't submit from here,** also if the user asks for it: the submission can open dialogs, which nobody sees in a hidden front end. The user opens the notebook and presses "Submit to Repository" (or "Submit Update").

## Helpers

Define these once in your session:

```wl
(* template input as the toolbar makes it: lower-case names are arguments, x$1 has a subscript, System symbols are links *)
template[s_String] := UsingFrontEnd[DefinitionNotebookClient`StringTemplateInput[s]];
usageInput[s_String] := Cell[BoxData[template[s]], "UsageInputs", FontFamily -> "Source Sans Pro"];

(* a text whose inline code, in double backticks, is template input *)
inline[s_String] := Cell[BoxData[template[s]], "InlineFormula", FontFamily -> "Source Sans Pro"];
text[s_String] := TextData[Flatten[{StringSplit[s, "``" ~~ code : Shortest[__] ~~ "``" :> inline[code]]}]];
textCell[s_String, style_String] := Cell[text[s], style];

(* rows of texts, for the tables of Details & Options *)
table[rows_List] := Cell[BoxData[GridBox[Map[Cell[text[#], "TableText"] &, rows, {2}]]], "TableNotes"];

(* code with the boxes that the front end makes, and an example with its evaluated output *)
code[s_String] := Cell[BoxData[UsingFrontEnd[MathLink`CallFrontEnd[FrontEnd`ReparseBoxStructurePacket[s]]]], "Input"];
example[caption_String, input_String] := Sequence[
   textCell[caption, "Text"],
   Cell[CellGroupData[{code[input], Cell[BoxData[ToBoxes[ToExpression[input]]], "Output"]}, Open]]];
delimiter = Cell[BoxData[InterpretationBox[Cell["\t", "ExampleDelimiter"], $Line = 0; Null]], "ExampleDelimiter"];

(* only for a notebook that GenerateDefinitionNotebook just made: a cell that the user filled in can have the tag too *)
removeLeftovers[nb_Notebook] := DeleteCases[nb,
    Cell[__, CellTags -> tags_ /; MemberQ[Flatten[{tags}], "DefaultContent"] && FreeQ[tags, "ScrapeDefault" | "TemplateCell"], ___],
    Infinity] //. Cell[CellGroupData[{}, ___], ___] :> Sequence[];

(* the checker reports problems of a cell only if it has a CellID *)
addCellIDs[Notebook[cells_List, opts___]] := Notebook[addCellID /@ cells, opts];
addCellID[Cell[CellGroupData[cells_List, rest___], opts___]] := Cell[CellGroupData[addCellID /@ cells, rest], opts];
addCellID[cell : Cell[___, CellID -> _, ___]] := cell;
addCellID[Cell[args___]] := Cell[args, CellID -> RandomInteger[{1, 2^30}]];

save[file_String, nb_Notebook] := Export[file, addCellIDs[nb], "NB"];
```

`UsingFrontEnd` starts a hidden front end, which needs a Wolfram desktop installation. Without one, you can still change text cells, but the user has to check and deploy from the toolbar.

## Create a notebook

``DefinitionNotebookClient`GenerateDefinitionNotebook["Function", info]`` fills the template in. Define the function first, so that `example` can compute the outputs. Always give `"Name"` and `"Description"`.

```wl
definition = "StringCounts[str_String, patts_List] := AssociationMap[StringCount[str, #] &, patts]";
ToExpression[definition];

info = <|
  "Name" -> "StringCounts",
  "Description" -> "Count the matches of several string patterns at once",
  "Function" -> {code[definition]},
  "Usage" -> {
    usageInput["StringCounts[str, patts]"],
    textCell["gives an association that counts the matches of each pattern in ``patts`` in ``str``.", "UsageDescription"]},
  "Notes" -> {
    textCell["Each element of ``patts`` can be any pattern that ``StringCases`` accepts.", "Notes"],
    textCell["The following options can be given:", "Notes"],
    table[{{"``IgnoreCase``", "``False``", "whether to ignore letter case"}}]},
  "Examples" -> {Cell[CellGroupData[{
     Cell["Basic Examples", "Subsection"],
     example["Count two letters in a string:", "StringCounts[\"hello world\", {\"l\", \"o\"}]"],
     Cell[CellGroupData[{delimiter,
       example["Use patterns that are not strings:", "StringCounts[\"a1b22\", {DigitCharacter, LetterCharacter}]"]}, Open]]
   }, Open]]},
  "ContributedBy" -> "Jane Doe",
  "Keywords" -> {"string patterns", "counting"},
  "Categories" -> {"Strings & Text"},
  "RelatedSymbols" -> (Cell[BoxData[#], "RelatedSymbol", FontFamily -> "Source Sans Pro"] & /@ {"StringCount", "Counts"}),
  "SeeAlso" -> {"StringPermutations"},                                    (* related resource objects *)
  "SourceMetadata" -> <|"Citation" -> {"M. Cook, \"Universality in Elementary Cellular Automata\", 2004."}|>,
  "ExternalLinks" -> {Hyperlink["Regular expression (Wikipedia)", "https://en.wikipedia.org/wiki/Regular_expression"]},
  "VerificationTests" -> {Cell[CellGroupData[{
     code["StringCounts[\"aaa\", {\"a\"}]"], Cell[BoxData[ToBoxes[<|"a" -> 3|>]], "Output"]}, Open]]},
  "Compatibility" -> <|"WolframLanguageVersionRequired" -> "13.0+"|>
  (* also "AuthorNotes" and "SubmissionNotes": a string or a list of cells *)
|>;

nb = removeLeftovers[DefinitionNotebookClient`GenerateDefinitionNotebook["Function", info]];
save[file, nb]
```

- Leave out what you have nothing for: `removeLeftovers` deletes the placeholders.
- `"Function"` takes cells, not a `Function[...]`.
- The operating systems and environments can't be set here: change their [checkboxes](#change-a-notebook) in `nb`.

For an update of a published function, start from a copy of its notebook: `CopyFile[ResourceFunction["StringCounts", "DefinitionNotebookObject"], file]`.

## Read a notebook

```wl
nb = Get[file];
Lookup[Options[nb, TaggingRules][[1, 2]], "ResourceType"]   (* "Function" *)

cells[Cell[CellGroupData[c_List, ___], ___]] := cells /@ c;
cells[c_Cell] := c;
{#[[2]], Flatten[Cases[#, (CellTags -> t_) :> t]], FirstCase[#, (CellID -> i_) :> i], StringTake[ToString[First[#], InputForm], UpTo[60]]} & /@ Flatten[cells /@ First[nb]]
```

``DefinitionNotebookClient`ScrapeSection["Function", nb, "Keywords"]`` gives what a section holds without its placeholders.

## The sections and their cells

A section is the group of its header cell, which is found by a tag. A cell outside of the sections is an Error. The headers, the Title, the Description and the checkbox cells are locked: change only the text of the Title and the Description and the states of the boxes.

| Section | A tag of its header | Cells |
|---|---|---|
| Title, Description | `"Title"`, `"Description"` (their own) | a plain string |
| Definition | `"Definition"` | `code[...]`, and cells of other styles if you like, except a `"Section"` |
| Usage | `"Usage"` | pairs: `usageInput[...]`, `textCell[..., "UsageDescription"]` |
| Details & Options | `"Notes"` | `textCell[..., "Notes"]`, `table[...]` |
| Examples | `"Examples"` | subsections (style `"Subsection"`, not locked) with `example[...]` and `delimiter` |
| Contributed By | `"ContributorInformation"` | `Cell["Jane Doe", "Text"]` |
| Keywords | `"Keywords"` | `Cell["counting", "Item"]` for each |
| Categories | `"Categories"` | checkboxes |
| Related Symbols | `"Related Symbols"` | `Cell["StringCount", "Item"]` for each |
| Related Resource Objects | `"Related Resource Objects"` | `Cell["StringPermutations", "Item"]` for each |
| Source/Reference Citation | `"Source/Reference Citation"` | a `"Text"` cell for each |
| Links | `"Links"` | an `"Item"` cell for each, with `TextData[ButtonBox[label, BaseStyle -> "Hyperlink", ButtonData -> {URL[url], None}, ButtonNote -> url]]` |
| Tests | `"VerificationTests"` | an Input and an Output cell for each |
| Compatibility | `"Compatibility"` | a `"Text"` cell with the version (its own tag: `"CompatibilityWolframLanguageVersionRequired"`), and checkboxes |
| Author Notes, Submission Notes | `"Author Notes"`, `"Submission Notes"` | `"Text"` cells |

A placeholder is recognized by its exact text and style. Most are ignored without a hint, so look for them yourself.

## Change a notebook

```wl
(* a section header, by one of its tags *)
header[tag_String] := Cell[__, CellTags -> t_ /; MemberQ[Flatten[{t}], tag], ___];

(* new cells right after a cell *)
insertAfter[nb_Notebook, cell_, new_List] := With[{pos = FirstPosition[nb, cell]},
   ReplacePart[nb, pos -> Sequence @@ Prepend[new, Extract[nb, pos]]]];

(* new content for a cell with a style and a tag, which keeps its options *)
setTagged[nb_Notebook, style_String, tag_String, content_] := Replace[nb,
   Cell[_, style, opts___] /; MemberQ[Flatten[Cases[{opts}, (CellTags -> t_) :> t]], tag] :> Cell[content, style, opts],
   Infinity];

(* check or uncheck a box: it is checked if its first argument is its value *)
setBox[nb_Notebook, value_, on : True | False] :=
   nb /. CheckboxBox[_, {False, value}, rest___] :> CheckboxBox[If[on, value, False], {False, value}, rest];
```

```wl
nb = setTagged[nb, "Title", "Title", "StringCounts"];
nb = setTagged[nb, "Text", "Description", "Count the matches of several string patterns at once"];
nb = setTagged[nb, "Text", "CompatibilityWolframLanguageVersionRequired", "12.0+"];
nb = insertAfter[nb, header["Related Resource Objects"], {Cell["StringPermutations", "Item"]}];
nb = insertAfter[nb, Cell["counting", "Item", ___], {Cell["text analysis", "Item"]}];
nb = setBox[nb, "Programming Utilities", True];
nb = setBox[nb, "WebAPI", False];
nb = DeleteCases[nb, Cell["keyword 1", "Item", ___], Infinity];
save[file, nb]
```

- The values of the boxes: the names of the categories; `"Windows"`, `"MacOSX"`, `"Unix"`; `"Session"`, `"WebEvaluation"`, `"BatchJob"`, `"Script"`, `"WebAPI"`, `"Subkernel"`, `"Scheduled"`; `True` for Cloud Support; `"Notebooks"`, `"Parallel Kernels"`, `"Cloud Access"`. `Cases[nb, CheckboxBox[state_, {False, value_}, ___] :> value -> (state === value), Infinity]` lists them.
- The groups don't matter: the front end makes them again when it opens the file.
- Keep the notebook's options as they are. Its TaggingRules make it a definition notebook, and hold the submission's ID of one that came back from review.
- Never pass a cell that is locked to `DeleteCases`.

A reply to a reviewer comment (`references/review-comments.md`) goes right after it:

```wl
reply[s_String] := Cell[s, "AuthorComment", CellTags -> {"AuthorComment", "CommentCell"},
  CellFrameLabels -> {{None, Cell[BoxData[TemplateBox[{
        StyleBox[ToString[Replace[$WolframID, Except[_String] -> "Author"], InputForm], ShowStringCharacters -> False, StripOnInput -> False],
        AbsoluteTime[TimeZone -> 0]}, "CommentCellLabelTemplate"]], Background -> None]}, {None, None}}];

comments = Cases[nb, Cell[_, "ReviewerComment", ___], Infinity];
nb = insertAfter[nb, First[comments], {reply["Added an example of symbolic input under Scope."]}];
```

## Check

```wl
UsingFrontEnd[DefinitionNotebookClient`CheckDefinitionNotebook[File[file],
    "Format" -> {"List", {"CellID", "Level", "Tag", "Message", "Parameters"}}]]
```

This takes 10 to 15 seconds and leaves the file as it is. If `save` didn't write the file, check a copy (`save[copy, Get[file]]`): without CellIDs, problems of single cells are missed. Find the cell of a hint with `FirstCase[Get[file], c : Cell[__, CellID -> id, ___] :> c, None, Infinity]` (`nb` doesn't have the ids that `save` gives new cells). What the hints mean: `references/check-and-deploy.md`.

## Deploy and test

`DeployResource` needs an open notebook, so do it in one call:

```wl
UsingFrontEnd[
  nbo = NotebookOpen[file, Visible -> False];
  result = DefinitionNotebookClient`DeployResource[nbo, "CloudPrivate"];
  NotebookClose[nbo]];
```

It opens the documentation page in a browser on the kernel's computer. What to look at first, the test and the cleanup are in `references/check-and-deploy.md`, and need no front end. If the user has used the name in their own session, they need to evaluate the `ResourceUnregister` line there too.

Don't call the toolbar's selection tools (Template Input, Insert Delimiter, ...) under `UsingFrontEnd`: they wait for an interactive front end.
