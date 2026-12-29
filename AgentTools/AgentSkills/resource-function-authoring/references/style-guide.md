# Function Repository style guide

A digest of the official guidelines (https://resources.wolframcloud.com/FunctionRepository/style-guidelines) and of what approved notebooks do. Go through it section by section before you say that a notebook is ready: the checker covers only part of it. It says nothing about left-over template content, stale outputs, failing tests, an empty Categories block, the wording of the description, or anything in Details & Options.

## What to submit

- Something new: not a System symbol or a published function again, unless it is an update of that function. If something close exists, tell the user and work out what theirs adds.
- Something that works for everyone. It may use published resource functions, and packages that come with the system or are on the public paclet server, but nothing that only the user has.

## Title and Description

- The name says what the function does, as specifically as possible: `ImagePortraitQ`, not `PortraitQ`. A single common word (`Step`) is rarely accepted. If it is close to the name of a System symbol, say in the details how they differ.
- The description is one line for people who have not seen the name: an imperative verb first, no punctuation at the end, under 128 characters. "Find the position of the largest elements in a list", not "A function to get positions of ...".

## Definition

- `:=` definitions, `ClearAll[Name]` first, readable code without undocumented side effects.
- Everything else that the function needs is in the section: no code from GitHub or cloud objects, and no local files. Embed a file's bytes instead: `ImportByteArray[ByteArray["iVBOR..."], "PNG"]`.
- A package is loaded inside the function, with `Needs["ANOVA`" -> None]`, and its symbols have full names (``ANOVA`ANOVA[data]``). A `Needs` outside of the function doesn't reach its users. For a paclet of the public server, use `PacletSymbol["Publisher/Paclet", "symbol"]`, which also gets the paclet if the user doesn't have it.
- Options: `Options[Name]` with System symbols or strings as names, read with `OptionsPattern[]` and `OptionValue`. The function's symbols are moved to a private context, so a new symbol as an option name would not work for users.
- Users get one symbol: no new heads around inputs or results (`MyData[...]`). Use lists, associations and other System forms.
- Helpers are ordinary global functions, without a context or a `Module` of their own: creating the resource function copies all definitions into a unique context.
- Parallel code has `DistributedContexts -> Automatic`: the helpers are not in the current context any more.
- No fixed `CompilationTarget -> "C"`, which works only on the machine that compiled it. Use `"WVM"`, or choose the target when the function first runs.
- Messages: `ResourceFunction["ResourceFunctionMessage"][Name::tag, args]` instead of `Message`.
- Bad input has a predictable result, which the documentation says.

## Usage

- One pair for each way of calling the function, with its name in every input. No `opts` argument and no option values.
- No two pairs that effectively do the same, such as one for an association and one for a list of rules: a note in the details says that the other form works too.
- Each pair reads as one sentence with a period at the end, and mentions every argument.
- Several arguments of one kind have subscripts and an ellipsis: ``{x$1, x$2, \[Ellipsis]}``.

## Details & Options

- Everything a user needs beyond the usage: accepted inputs, the form of the result, options, edge cases, and background (the algorithm, its field, where it comes from).
- Notes cells with full sentences. System symbols are links, code and arguments are inline code. Straight quotes, one character for an ellipsis, no double spaces, links with labels.
- A table comes after a note that ends with a colon. Options: name, default, description (lower case, no period). Possible values of an option or argument: value, meaning.

## Examples

- Basic Examples starts with the simplest use. Every usage form and every option has an example. The subsections keep the order of the template, and unused ones are deleted.
- Every example has a caption that ends with a colon, usually one short sentence.
- An example is no more complicated than its idea needs.
- Every input was evaluated with the final definition and has at most one output. Avoid outputs that depend on the time, the network or the computer.
- Possible Issues shows the limitation with its messages.
- Small outputs: under 1 MB for a cell, fewer than 200 cells in the section.

## Source & Additional Information

- **Contributed by:** a name as plain text: `Jane Doe (Example University)`. It is published as the credit.
- **Keywords:** what people would search for: functional areas, names of algorithms, related concepts, synonyms. Mostly lower case.
- **Categories:** one to three. They decide which pages of the repository list the function.
- **Related symbols:** up to twenty documented System symbols, such as those that it builds on or that do something similar.
- **Related resource objects:** exact names of published resources of any Wolfram repository.
- **Citation:** a bibliographic entry for the source of the function or its algorithm. An italic journal or book title is fine, a raw URL is not.
- **Links:** pages with more information, labeled with their titles.
- **Tests:** inputs with their outputs, or `VerificationTest[...]` inputs for options such as `SameTest`. They work in any environment and cover edge cases and expected failures.
- **Compatibility:** the lowest version that the code needs (if you can't tell, the version that the user tested with). At least one operating system and one environment stay checked. Uncheck Script, WebAPI and Scheduled if the function needs a front end, and Cloud Support if it doesn't work in the Wolfram Cloud. Required Features: Notebooks for a front end, Parallel Kernels for parallel code, Cloud Access for the network or the cloud.

## Notes

- **Author Notes** are published: background, implementation, limitations, possible improvements, release notes. Say that an AI helped only if the user wants that.
- **Submission Notes** are for the reviewers: for an update, what changed and why.
- Delete the placeholder of a section that stays empty.
