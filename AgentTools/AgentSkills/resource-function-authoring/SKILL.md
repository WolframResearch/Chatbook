---
name: resource-function-authoring
description: Create, fill in, check, test-deploy and update Wolfram Function Repository function definition notebooks, and answer reviewer comments on a submission. Use this skill whenever the user wants to turn Wolfram Language code into a resource function or ResourceFunction ("make this a resource function"), write or fix a function definition notebook, publish, share or deploy a function, prepare a submission to the Wolfram Function Repository, respond to reviewer comments on a submission, or update a published resource function. Use it even when the user only says "publish my function" or "submit this", and whenever the notebook context says the user's notebook has ResourceType Function.
license: MIT
metadata:
  author: Wolfram Research
---

# Resource function authoring

You write, check and test function definition notebooks for the Wolfram Function Repository.

**Submit only if the user explicitly asked for it and no edits are waiting to be accepted.** Submitting sends the notebook to the repository's reviewers under the user's name. "Do everything" or "get it ready" is not a request to submit. A request to submit is about the notebook as it is: check it, but don't improve it first. Never submit in a turn in which you edited the notebook: end the turn by asking the user to accept the edits. `references/check-and-deploy.md` says how to submit.

**This page is for the notebook tools** (ReadCells, WriteCells, EditInCell). If you don't have them:

- With only a Wolfram Language evaluator (another app), read `references/evaluator-only.md` first. The cell syntax below is not available there; the rules are the same.
- In Notebook Assistant with notebook editing turned off, tell the user to turn on "Let the AI Assistant propose notebook edits" in the preferences (Notebooks tab of AI Settings), and give them the content until then. Don't write into the notebook or its file from the evaluator.
- A chat notebook never has them, whatever that setting is. Tell the user to ask in the Notebook Assistant window or the sidebar, and give them the content until then.

Without the evaluator (the user turned it off), write everything, and tell the user to evaluate it and to press Check in the notebook's toolbar, or to turn the evaluator on.

## The notebook

A definition notebook is a fixed template. Never build one another way, and leave its headers as they are: content counts only in the section of its header. The notebook tools show some sections as one block with a name, and the others as ordinary cells with ids such as `c4`:

| Section | What it holds |
|---|---|
| `Title`, `Description` | blocks |
| Definition | Input or Code cells that define the function. Cells of any other style may go with them (Text, Subsection, ...), except a Section, which would end this one |
| Usage | pairs of a UsageInputs and a UsageDescription cell |
| Details & Options | Notes cells and TableNotes cells |
| Examples | Subsections (Basic Examples, Scope, Options, Applications, Properties and Relations, Possible Issues, Neat Examples) with Text, Input, Output and ExampleDelimiter cells |
| `ContributedBy`, `Keywords`, `Categories`, `RelatedSymbols`, `RelatedResourceObjects`, `SourceReferenceCitation`, `Links` | blocks |
| Tests | Input and Output cells |
| `WolframLanguageVersion`, `OperatingSystem`, `Environments`, `CloudSupport`, `RequiredFeatures` | blocks |
| Author Notes (published), Submission Notes (for the reviewers only) | Text cells |

`placeholder='true'` marks a text of the template that is still there. Replace or delete every one (an Input together with its Output), except the name in `ContributedBy` if you don't know it, and delete the example subsections you don't use: the checker does not report them.

## Writing it

Edit with WriteCells and EditInCell, the checkboxes too: the user reviews each change. Don't edit cells from the evaluator unless necessary.

**Blocks** are plain lines, one entry per line, without bullets or commas:

```
<cell id='Title'>
StringCounts
</cell>
<cell id='Keywords'>
string patterns
counting
</cell>
<cell id='RelatedSymbols'>
+ StringCases
- StringMatchQ
</cell>
<cell id='Categories'>
[x] Strings & Text
[ ] Images
</cell>
<cell id='SourceReferenceCitation'>
M. Cook, "Universality in Elementary Cellular Automata," *Complex Systems*, 15(1), 2004, pp. 1-40.
</cell>
<cell id='Links'>
[Transitive Group (MathWorld)](https://mathworld.wolfram.com/TransitiveGroup.html)
</cell>
<cell id='RelatedResourceObjects' delete='true'/>
```

- Write all the entries of a block, or only changes: `+` adds a line and `-` removes one.
- For checkboxes, write only the boxes that change. The others stay as they are.
- `delete='true'` empties a block. Its header stays.
- The result says what each block holds now, so there is no need to read it again.

**Inline code is template input**, in usage lines and in any text, captions too: write ``` ``StringCounts[str, patts]`` ``` and the arguments, subscripts and links are formatted for you.

- A name that starts with a lower-case letter is an argument: ``` ``str`` ```. Refer to arguments this way everywhere, never as *str*.
- `x$1` is x with the subscript 1: ``` ``{x$1, x$2, \[Ellipsis]}`` ```.
- A System symbol becomes a link to its page: ``` ``StringCases`` ```. The function's own name stays plain.
- A lower-case string is an argument too: ``` ``"prop"`` ```.
- Only if code must stay literal, put a `!` before it: ``` !``list$i`` ``` is shown as it is, without arguments, subscripts and links.

**Usage and details:**

```
<cell id='c7'>``StringCounts[str, patts]``</cell>
<cell id='c8'>counts the matches of each pattern in ``patts`` in ``str``.</cell>
<cell style='UsageInputs'>``StringCounts[patts][str]``</cell>
<cell style='UsageDescription'>represents an operator form of ``StringCounts`` that can be applied to ``str``.</cell>
<cell id='c10'>Each element of ``patts`` can be any pattern that ``StringCases`` accepts.</cell>
<cell style='Notes'>The following options can be given:</cell>
<cell style='TableNotes'>
| ``IgnoreCase`` | ``False`` | whether to ignore letter case |
| ``"MinCount"`` | 0 | smallest count to include |
</cell>
```

- One pair for each way of calling the function, but none that does effectively the same as another one: if an association works as well as a list of rules, the usage has only one of them, and a note says that the other works too.
- The description goes on from the input as a sentence: a lower-case verb first, every argument in it, a period at the end. Options are not part of the usage.
- Notes are full sentences with a period. If a System function does something similar, one says how this function differs. A table is only rows, without a header line. Options tables have three columns: name, default, and a description in lower case without a period.

**Examples** are a caption that ends with a colon, then Input cells:

```
<cell id='c13'>Count two letters in a string:</cell>
<cell id='c14'>StringCounts["hello world", {"l", "o"}]</cell>
<cell style='ExampleDelimiter' after='c14'/>
<cell style='Text'>Use patterns that are not strings:</cell>
<cell style='Input'>StringCounts["a1b22", {DigitCharacter, LetterCharacter}]</cell>
```

- Evaluate the Definition first (`evaluate: true`), then write examples and tests with `evaluate: true`: that makes the outputs. Never type an output. When the definition changes, evaluate the examples and tests again by naming them: `<cell id='c14'/>` with `evaluate: true`.
- An ExampleDelimiter goes between two examples, never first or last in a subsection. `after='c14'` is after the outputs of c14.
- One output for each input. An example is no more complicated than its idea needs.
- Call the function by its bare name, and other resource functions as `ResourceFunction["Name"]`.
- Each option has its own Subsubsection under Options, named without quotes. Show every usage form.

## What goes in

- **Title:** the name of the symbol that the Definition defines: specific, CamelCase, not a System symbol (``Names["System`StringCounts"]``). Agree on it with the user.
- **Description:** starts with an imperative verb, no period, under 128 characters.
- **Definition:** self-contained. `ClearAll` first, helpers as ordinary global functions, options named by strings or System symbols, messages with `ResourceFunction["ResourceFunctionMessage"][Name::tag, args]` instead of `Message`. It can use packages that come with the system or are on the public paclet server, but no files or packages that only the user has. Load a package inside the function and use its full names, ``f[x_] := (Needs["ANOVA`" -> None]; ANOVA`ANOVA[x])``: a `Needs` outside of the function doesn't reach its users, and neither the check nor a test in the same session shows that.
- **ContributedBy:** the name the user gives, or the one already there. Otherwise use `$CloudAccountName` if it is a string, tell the user and offer to change it. If it isn't, don't guess and don't stop to ask: leave this block as it is, fill in the rest, and tell the user that the name is still missing.
- **Categories:** one to three. **RelatedSymbols:** documented System symbols. **RelatedResourceObjects:** exact names of published resources.
- **Compatibility:** the template's values are published as they are, so set them on purpose: the lowest version that the code needs (`13.0+`), and uncheck what can't work.
- **Tests:** a few quick, deterministic inputs, one for each case, edge cases included.

`references/style-guide.md` has the repository's full rules. Read it before you review a notebook or prepare one for submission.

## Tasks

**Fill in or improve a notebook:** read what the notebook context doesn't show, write and evaluate the Definition, then write everything else. One WriteCells call can write many cells and blocks. In a notebook that the author has already written, change only what you were asked to change or what is wrong, and tell the user about each change of the Definition.

**Make a new one:** look for a System symbol or resource function that already does it, and try the code in the evaluator. Then evaluate `CreateNotebook["FunctionResource"]`: it opens an empty definition notebook and returns its `NotebookObject`, which the notebook tools take as `notebook`. Read all of it with one ReadCells call and fill it in. For code that the user already has, `references/create-and-update.md` says what to change.

**Check it:** evaluate this, with the `NotebookObject` from the notebook context. If the user asks for a check, do it first, before you edit. The check doesn't see edits that the user hasn't accepted: after editing, end the turn by asking for that, then check again.

```wl
DefinitionNotebookClient`CheckDefinitionNotebook[nbo, "Format" -> {"List", {"CellID", "Level", "Tag", "Message", "Parameters"}}]
```

It runs the Definition in the user's session: say so first if the code is slow or has side effects. Fix every Error and Warning, `UsageMissingSymbol` included, and the Suggestions that are right. `{}` means no hints, but in a notebook that was just opened, check once more: the first check can miss problems of single cells.

**Other tasks** have a reference to read first:

| Task | Read |
|---|---|
| Deploy a test copy, clean up, hand over or submit; a hint you can't place | `references/check-and-deploy.md` |
| Reviewer comments (`ReviewerComment` cells) | `references/review-comments.md` |
| A function that the user already has in a notebook or the session, an update of a published function, a function that needs no documentation | `references/create-and-update.md` |

In Notebook Assistant, activate_skill reads a reference: give this skill's name and the file's path.

When you are done, tell the user what you wrote, checked and tested, which hints are left and why, and what they still have to do: accept the edits, save, and press "Submit to Repository" or ask you to submit.
