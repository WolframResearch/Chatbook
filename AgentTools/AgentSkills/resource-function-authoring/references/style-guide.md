# Function Repository style guide

A short digest of the official style guidelines for the Wolfram Function Repository (https://resources.wolframcloud.com/FunctionRepository/style-guidelines), plus the conventions that approved notebooks follow. The exact cells for each section are in `references/notebook-structure.md`.

The check (the toolbar's Check button, ``DefinitionNotebookClient`CheckDefinitionNotebook``) covers only part of this. It sees almost nothing in Details & Options, and it says nothing about placeholder examples, an empty Categories selection, the wording of the Description, or reproducible outputs. So go through the [checklist](#pre-submission-checklist) at the end yourself.

Contents:

- [What to submit](#what-to-submit)
- [Name](#name)
- [Description](#description)
- [Definition](#definition)
- [Usage](#usage)
- [Details & Options](#details--options)
- [Examples](#examples)
- [Source & Additional Information](#source--additional-information)
- [Author Notes and Submission Notes](#author-notes-and-submission-notes)
- [Pre-submission checklist](#pre-submission-checklist)

---

## What to submit

- A submission should not substantially replicate a System symbol or a function already in the repository. Search the documentation and the repository (https://resources.wolframcloud.com/FunctionRepository/) before you start. If something close exists, tell the user and work out with them what their function adds.
- Functions of general interest and domain-specific functions are both welcome.
- Each submission stands alone. It may call published resource functions through `ResourceFunction["Name"]`, but not unpublished ones or code from the user's files. Related functions are fine, but each is submitted separately and has to work on its own.

## Name

The Title is the function's name.

- Make it as specific as possible, so that it says what the function does and doesn't overlap with other names. The guidelines' example: `ImagePortraitQ`, not `PortraitQ`. Prefixing the domain often helps.
- A single common word (`Step`, `Turn`) is rarely specific enough to be published.
- Write it as a plain CamelCase string that is a valid symbol name and starts with a capital letter. A name that is not a valid symbol is an Error; other names are converted to camel case.
- Check that the name is free: neither a System symbol nor the name of a published resource.

  ```wl
  Names["System`StringCounts"]           (* {} when there is no such System symbol *)
  Quiet[ResourceObject["StringCounts"]]  (* $Failed when no published resource has the name *)
  ```

- Avoid a name that is easy to confuse with a System symbol that does something else. If the name is close to one, say in Details & Options how the two differ.

## Description

One line under the title, shown in search results and on the function's page.

- Plain text, beginning with an imperative verb and capitalized, with no ending punctuation.
- Brief: under 128 characters (the check warns above that).
- Stand-alone: understandable by someone who has not seen the name.

From the guidelines:

| | Description |
|---|---|
| Incorrect (does not begin with an imperative verb) | A function to get positions of the largest elements in a list |
| Incorrect (ends with punctuation) | Find the position of the largest elements in a list. |
| Correct | Find the position of the largest elements in a list |

## Definition

- Use `:=` (SetDelayed) for function definitions. Start with `ClearAll[Name]`, so that evaluating the section again in the same session doesn't keep old definitions.
- Keep the code readable, complete and efficient. The function should do only the computation it documents, without undocumented side effects.
- Include every definition the function needs. Load no code from outside (GitHub, cloud objects, `Get` or `Needs` of local files): everything except standard Wolfram Language symbols and published resource functions has to be in the notebook.
- Options: declare them with `Options[Name]` using System option symbols (`Method`, `MaxItems`) or strings, and read them with `OptionsPattern[]` and `OptionValue`. The function's symbols are moved to a private context when it becomes a resource function, so a new symbol used as an option name would not work for users. Users can still give a string option as a symbol (`Amount -> 2`). From the guidelines:

  ```wl
  Options[MyFunction] = {Method -> "Add", "Amount" -> 1};
  MyFunction[x_, OptionsPattern[]] :=
    If[OptionValue[Method] === "Add", x + OptionValue["Amount"], x - OptionValue["Amount"]];
  ```

- Give users exactly one symbol to work with, the function itself. Don't make them wrap inputs in a new head (`MyDataLength[MyData[x]]`) or return results in one (`MyData[<|...|>]`); use lists, associations and other System forms.
- Define helper functions at top level, not as local symbols of a `Module` in the main definition: those are created again on every call.

  ```wl
  MyFunction[x_] := addOne[double[x]];
  addOne[y_] := y + 1;
  double[y_] := 2 y;
  ```

- Parallel code (`ParallelMap`, `ParallelTable`, ...): give `DistributedContexts -> Automatic`, or use `ResourceFunction["DistributeResourceFunctions"]`. The default distributes only the current context, which no longer holds the function's helpers once it is a resource function.
- `Compile` with `CompilationTarget -> "C"` gives code that works only on the machine that compiled it. Use `"WVM"`, or choose the target when the function first runs, as the guidelines show:

  ```wl
  $compilationTarget := $compilationTarget = If[noCCompilerQ[], "WVM", "C"];
  noCCompilerQ[] := TrueQ @ Quiet @ Check[Compile[{}, 1 + 1, CompilationTarget -> "C"], True, CCompilerDriver`CreateLibrary::nocomp];
  cf := cf = Compile[{{x, _Real}}, x^2 + 1, CompilationTarget -> $compilationTarget];
  ```

- Embed files the function needs instead of importing them: paste an image into the definition, or embed the file's bytes, which you get with `ReadByteArray["cat.png"]`:

  ```wl
  $cat = ImportByteArray[ByteArray["iVBOR..."], "PNG"];
  ```

  `Import` of a local file fails on every other machine, and importing it when the definition is evaluated means nobody else can rebuild the function from the notebook.
- Messages: issue them with `ResourceFunction["ResourceFunctionMessage"][Name::tag, args]` instead of `Message`; the check suggests this (`SymbolMessage`) because it formats messages from resource functions better.
- Decide what happens with bad input, make it predictable, and document it (in Details & Options and Possible Issues): a surprising result is worse than a clear failure.

## Usage

- One `UsageInputs`/`UsageDescription` pair for each way of calling the function.
- Each pair reads as one sentence that ends with a period: the input template, then a description that starts with a lower-case verb. "`StringCounts[str, patts]` counts the matches of each pattern in `patts` in `str`."
- Template every argument (the TI style), both in the input and wherever the description mentions it. Write indexed arguments with subscripts and a sequence with the ellipsis character `\[Ellipsis]`. Link System symbols.
- Put the function's name in every input. Without it the check warns, and gives an Error when submitting (`UsageMissingSymbol`).
- Leave options out of the usage: no `opts` argument and no option values. Options are implied, and they are documented in Details & Options. From the guidelines:

  | | Usage input |
  |---|---|
  | Incorrect (option values belong in Details & Options) | `AddOne[x, Method -> Plus]` |
  | Incorrect (options are not an argument) | `AddOne[x, opts]` |
  | Correct | `AddOne[x]` |

## Details & Options

- Explain everything a user needs beyond the usage lines: the inputs it accepts, the form of the result, options, edge cases, and background (the algorithm, how and why the method is used in its field, where it comes from).
- Write `Notes` cells as full sentences that end with a period. Approved notebooks use no `Item` cells in this section.
- Format the text, since the check does not look at it here:
  - link System symbols;
  - put code and the function's own name in an `InlineFormula`, and arguments in TI;
  - use straight quotes (`"`), not curly ones;
  - write an ellipsis as the one character `\[Ellipsis]`, not three dots;
  - no double spaces;
  - make URLs labeled hyperlinks.
- Options table: introduce it with a Notes cell ending in a colon ("The following options can be given:"). Then a `TableNotes` table with three columns, and no header row:
  - the option name: built-in names linked, string names as `"Name"` in an `InlineFormula` (the guidelines also allow writing a string option as a symbol name);
  - the default value, linked when it is a symbol;
  - a brief description, lower case, with no final period ("method to use").
- A table of the possible values of an option or argument has two columns: value and meaning.

## Examples

- Basic usage is shown with clear, runnable examples whose output is reproducible:
  - Evaluate every input with the final definition, so that the outputs are the ones users will get.
  - Before an example with random results, call `SeedRandom[n]` in the same input.
  - Avoid outputs that depend on the time, the network or the machine when you can.
- Show every input form from the Usage section in an example.
- Start Basic Examples with the simplest use. Keep the subsections in the template's order and delete the ones you don't use: the check doesn't warn about empty subsections or left-over placeholders.
- Start each example with a caption: a `Text` cell, usually one short sentence, that ends with a colon. Then the inputs, each with its output.
- Make each input give at most one output (the check warns, `MultipleOutputs`). Split an input with several results into separate inputs.
- Separate the examples within a subsection with delimiters, not page breaks. Don't put a delimiter first or last in a subsection; the check warns about those (`EdgeDelimiters`).
- Write the function as its bare name (`StringCounts[...]`), and other resource functions as `ResourceFunction["Other"][...]`.
- In captions, put the function's name in an `InlineFormula` and link System symbols (the check suggests both, `UnformattedResourceName` and `FoundUnformattedCode`).
- Options: one `Subsubsection` per option, named without quotes (`IgnoreCase`, `MinCount`).
- Possible Issues: show the limitation, with the messages and the result it gives. Keep the Message cells.
- Keep the examples small: each cell under about 1 MB, and the Examples section under about 200 cells when you can (the check warns above both). Rasterize huge graphics.

## Source & Additional Information

- **Contributed By:** the name of the person, people or organization the user wants publicly credited, as plain text: `Jane Doe`, `Jane Doe and John Roe`, `Jane Doe (Example University)`. The name is published as the credit, so don't guess it: use the name the user gives, or `$CloudAccountName` (if it is a string) as an initial default that you tell the user about and offer to change.
- **Keywords:** terms people would search for: the functional area, algorithm names, related concepts and synonyms. One `Item` cell per keyword, mostly lower-case phrases, no commas. Acronyms and proper names keep their case.
- **Categories:** the categories that best fit, usually one to three. They decide which repository pages list the function.
- **Related Symbols:** up to twenty documented System symbols related to the function, such as the ones it builds on or that do something similar. Symbols that are not System symbols, or not documented, are flagged by the check.
- **Related Resource Objects:** exact names of published resources from any Wolfram repository that relate to the function. The check looks the names up and suggests a fix for near misses.
- **Source/Reference Citation:** a bibliographic-style citation for the source of the function or its parts (a paper, an algorithm, a code repository), one `Text` cell per reference. An italic journal or book title is fine. Make links hyperlinks; a raw URL gives a hint. Delete the placeholder if there is nothing to cite.
- **Links:** web pages with more information, one `Item` cell each, as a labeled hyperlink (the page's title as the label), not a raw URL.
- **Tests:** tests that verify the function works in any environment. Make them deterministic and quick, avoid the network where you can, and cover edge cases and expected failures, not only the examples again. Write them as Input/Output pairs, or as `VerificationTest[...]` inputs when you need test options such as `SameTest`. One output per input.
- **Compatibility:** the template's values are published as they are, so review each one.
  - Wolfram Language Version: the lowest version the code needs, written like `"13.0+"`. If you can't tell, keep the version the user tested with.
  - Operating System and Environments: uncheck the ones where the function can't work, for example Script, WebAPI and Scheduled when it needs a notebook front end. At least one of each stays checked.
  - Cloud Support: uncheck it if the function doesn't work in the public Wolfram Cloud.
  - Required Features: check Notebooks if it needs a front end, Parallel Kernels if it uses parallel computation, and Cloud Access if it uses the network or the cloud.

## Author Notes and Submission Notes

- **Author Notes** (optional, published near the bottom of the function's page): background, possible improvements, implementation details, limitations, and release notes for new versions. Some approved notebooks say here that an AI assistant helped write the function. Ask the user whether they want such a note; don't add one on your own. Delete the placeholder if there are no notes.
- **Submission Notes** (for the reviewers, never published): anything they should know. For an update, say what changed and why. Delete the placeholder if there is nothing to say.

---

## Pre-submission checklist

Go through every item. The check catches only some of them.

**Title and Description**

- [ ] The name is specific, CamelCase, not a single common word, not a System symbol and not already a published resource.
- [ ] The description is plain text, starts with an imperative verb, has no final punctuation, is under 128 characters and stands alone.

**Definition**

- [ ] `:=` definitions, `ClearAll` first, every helper at top level, nothing loaded from outside, data files embedded.
- [ ] Options are System symbols or strings, read with `OptionValue`.
- [ ] Parallel code uses `DistributedContexts -> Automatic`; no `CompilationTarget -> "C"` fixed at definition time.
- [ ] Bad input gives a predictable result; messages use `ResourceFunction["ResourceFunctionMessage"]`.
- [ ] The section was evaluated after the last change.

**Usage**

- [ ] One pair per input form; no placeholder `MyFunction[arg]` left.
- [ ] Every input contains the function's name and has every argument templated; no options in the usage.
- [ ] Every description starts lower case, templates every argument it mentions, and ends with a period.

**Details & Options**

- [ ] The placeholder is gone; the inputs, the result, the options and the edge cases are explained.
- [ ] Straight quotes, `\[Ellipsis]`, no double spaces, System symbols linked, code in `InlineFormula`, URLs as hyperlinks.
- [ ] Each option table is introduced by a Notes cell ending in a colon and has three columns and no header row, with lower-case descriptions and no final periods.

**Examples**

- [ ] No placeholder examples, and no unused subsection headers.
- [ ] Every usage form is shown; the first example is the simplest use.
- [ ] Every example starts with a brief caption ending in a colon; delimiters only between examples.
- [ ] All inputs were evaluated with the final definition, each gives at most one output, and random examples call `SeedRandom`.
- [ ] Options have one unquoted Subsubsection each; Possible Issues keeps its Message cells.
- [ ] No cell over about 1 MB.

**Source & Additional Information**

- [ ] Contributed By has the name the user gave, or `$CloudAccountName` as a default that you told the user about and offered to change.
- [ ] Keywords are one per `Item` cell, without commas.
- [ ] One to three categories are checked.
- [ ] Related Symbols are documented System symbols, and the placeholder is gone.
- [ ] Related Resource Objects are exact names of published resources, or the placeholder is deleted.
- [ ] Citation and Links have real content as hyperlinks, or their placeholders are deleted.
- [ ] Tests are real and pass, or the placeholder is deleted.
- [ ] Compatibility: version, operating systems, environments, cloud support and required features fit the function.

**Notes**

- [ ] Author Notes has real notes or is deleted; Submission Notes says what reviewers need to know (for an update, what changed).

**Finally**

1. Run the check and fix every Error and Warning; act on the Suggestions unless they are clearly wrong (see `references/check-and-deploy.md`).
2. Deploy a private test copy and call the function the way users will, through `ResourceFunction` (see `references/check-and-deploy.md`).
3. Save the notebook and tell the user it is ready, along with anything you could not check. The user submits it by pressing "Submit to Repository" (or "Submit Update" in a notebook that came back from review).

Never submit to the repository yourself: don't call ``DefinitionNotebookClient`SubmitRepository``, ``DefinitionNotebookClient`SubmitRepositoryUpdate`` or `ResourceSubmit`, and don't press the "Submit to Repository" or "Submit Update" buttons. Submitting publishes under the user's name and starts a review, so it is the user's decision and action.
