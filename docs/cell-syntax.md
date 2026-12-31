# Cell Syntax

Chatbook shows notebook cells to an LLM, and reads cells back from an LLM, in one syntax: Markdown wherever Markdown can say it, and boxes inside XML tags where it cannot.

```
<cell id='c4' style='Input' CellLabel='In[1]:='>
Solve[<RawBoxes>SuperscriptBox["x", "2"]</RawBoxes> + a x + 1 == 0, x]
</cell>

<cell id='c6' style='Text'>
A [link](https://www.wolfram.com) in **bold** text with $$\lim_{x \to 2} f(x) = 5$$.
</cell>
```

## Who Calls It and What It Needs

| Function | File | Called by | Needs |
|---|---|---|---|
| `CellToString` with `"IncludeXML"` (cell tags) and `"PreserveBoxes"` (exact bodies) | `Serialization.wl` (the tag), `CellSyntax/ExactBodies.wl` (the bodies) | The notebook tools (`cellText`), the notebook context of a chat that has the tools (`withNotebookCellSyntax`), the assistant's warm-up (`initializeCellSyntax`) | No front end. Code needs CodeParser, which the first read loads (about 0.4 s from the MX build; the warm-up does it). |
| `cellsFromString` | `CellSyntax/CellsFromString.wl` | The notebook tools (WriteCells, EditInCell) | A front end for code, the chat formatter for a table, the TeX input assistant for a formula, the evaluator tool for `<MakeBoxes>` and `<ToBoxes>` |
| `evaluateToBoxes` | same | `cellsFromString` (`<MakeBoxes>` and `<ToBoxes>`) | The evaluator tool |
| `evaluateToCells` | same | The notebook tools (`evaluate`) | The evaluator tool |

- The files of `CellSyntax/` are loaded by `Serialization.wl` and share its private context. `StructuredNotebooks.wl` has the syntax of [structured notebooks](#structured-notebooks). `Iconize.wl` has the [`<Iconize>` tag](#iconized-expressions), which chat replies and the evaluator tool have too.
- `"PreserveBoxes"` is `True`, `False` or `Automatic` (exact for all but generated cells: `Output`, `Print`, `Echo`, `EchoTiming`, `EchoBefore`, `EchoAfter`, `Message`, `MSG` and chat outputs, which keep the lossy Markdown and its length limit). Without `"IncludeXML"` it gives exact bodies inside the decoration of the default Markdown, for reading only. The defaults of the two options are `$includeCellXML` and `$preserveCellBoxes`, which a caller sets for the code that it calls.
- What changes for chats without the notebook tools is listed in [notebook-tools.md](notebook-tools.md#what-changes-for-chats-without-the-tools).

## Guarantees and Known Gaps

Measured over 87 notebooks (20 sample notebooks and 67 documentation pages): 29,600 cells, of which 21,574 are not generated and 8,734 are `Input` or `Code` cells with boxes. [Tests](#tests) says how to run it again.

| Guarantee | Measured |
|---|---|
| Without the options, `CellToString` gives what it gave before | 0 differences in 29,600 cells against the previous version (also with length limits, with images, and for whole notebooks). Since then only [iconized expressions](#iconized-expressions) changed, and neighbouring pieces with the same emphasis, which get one pair of markers (none in this corpus). |
| A body that is written back as it was read gives the identical cell, with or without what reading recorded | 21,574 of 21,574 cells, both ways |
| Code that is edited still parses, and what the edit left alone is read by the kernel as before | In this corpus no cell that parsed before parses no more; in another one, 1 of 8,459 cells does after a line is appended or when it is written as a new cell (see the known gaps). One identifier renamed: 8,360 cells are the cell with that change, and 9 are tokenized again and read as the same expression. One number changed: 5,452 and 9. A line appended: 8,703 read as before with the new statement, 27 as another expression. Written as a new cell: 5,750 identical, 2,859 the same expression, 24 another expression, 100 refused. |
| Nothing that a model writes runs code when the cell is shown, read or evaluated as data, beyond what it could run with the evaluator tool | [What Is Refused](#what-is-refused); `Tests/CellSyntax.wlt`, "What Is Refused" |

Known gaps:

- A model can't write a `TemplateBox`: not a quantity, not a template of the documentation. Only the ones that the notebook has are kept ([Originals](#originals)). With the user's session as the evaluator it can ([What Is Refused](#what-is-refused)).
- With a sandboxed evaluator, typeset results with a `TemplateBox`, graphics or dynamic content are refused. With `"Method" -> "Session"` results are written unchecked, since the model's code runs in the user's kernel anyway, and so is what the model writes ([What Is Refused](#what-is-refused)).
- Data is evaluated once it has passed the rule, so an up-value of a ``System` `` symbol that it names runs. A value of the evaluator behind a URI is typeset in Chatbook's kernel.
- A hyperlink can have any address, also a `file:` URL or a local path.
- A table is made by the chat formatter and not by the writer's own rules, so some of what the writer reads elsewhere has no place in it: a URI, three backticks and an unreadable image link are refused in a table. The text of a table is written as it is shown, with only `|` escaped, so an entry like `C:\Users` reads back as it was, but one with `\\` or with a `\` before another character that Markdown escapes (`` ` ``, `_`, `|` and so on) does not. A table with `\*` in it, which is linear syntax, is `<RawBoxes>`.
- Code that is tokenized again is not always read as before. The 27 cells that read differently with a line appended are `~~` chains that the notebook had nested, `??name`, and statements in one row (which the kernel read as a product). A fourth kind is an operator in a box of its own, found in another corpus (1 of 6,600 code cells with boxes): `Tutorials/ImageProcessing.nb` has a `;` as `StyleBox[";", FontSize -> 9]`, and with a line appended its `smiley = m;` reads as `smiley = (m;)`, which assigns `Null`. Of the 100 cells that can't be written as a new cell, 76 have a `TemplateBox`.
- Code whose tokens are each in a box of their own parses no more once it is tokenized again: in `Tutorials/NeuralNetworksAudioAnalysis.nb` (a corpus of 20 sample notebooks and about 80 other documentation pages, 8,459 code cells with boxes) one cell has every token in a `StyleBox[token, CellFrame -> True]`, so its brackets are single `<RawBoxes>` that the front end puts into a flat row. Written back unchanged, and with only names, numbers and strings changed, it is the cell that it was; with a line appended, or as a new cell, the kernel finds no opening bracket.
- Markdown as in a chat reply is not read: only cell tags are ([What Is Refused](#what-is-refused)).
- A Markdown code fence in a code body is refused only at its start or end: a fence with code after its closing line is written as tokens. `Program` and `ExternalLanguage` bodies are not checked.
- A `</cell>` that is content is written `&lt;/cell>` in text; in code it can be in a string or a comment, but not at the start of a line ([Writing](#writing)). Text is read as code is here: a `"…"` or `(*…*)` with a `</cell>` in it is content, except for a `(*…*)` after a `(*` without its end. A body (text or `Program`) with a quote or a comment that Wolfram Language leaves open (`A 12" pipe`, a quote in inline code, `"C:\temp\"`, `f(*args)`), whose `</cell>` does not start a line (tags on one line, or indented), runs on to the next `</cell>` outside of a string if a closing quote or the end of a comment follows before a line that starts with `<cell` or `</cell`. The next cell is then part of the body, and the text is refused ([What Is Refused](#what-is-refused)). Two cases are not refused, and the next cell is written as content of the one before: code that isn't closed (`x = "abc</cell><cell style='Text'>Say "hi"</cell>`), since XML with cell tags is common in strings of code, and a next cell tag without an `id` or a `style`, or with anything but white space before it.

## The Syntax

### The Cell Tag

| Attribute | Value |
|---|---|
| `id` | `c1`, `c2`, …: numbered in the order of one `CellToString` call. A caller that keeps ids across calls gives them with `$cellIDFunction`. |
| `style` | The cell's styles, joined with `, `. |
| `CellLabel` | The label, if it is a string. |
| `CellTags` | The tags, joined with `,`. |
| `options` | Every other option as `name -> value` in InputForm, joined with `, `. Left out: `ExpressionUUID`, `CellChangeTimes`, `CellID`, `GeneratedCell`, `CellAutoOverwrite`, `CellObject`, and any option longer than 200 characters. |
| `truncated` | `true` if the body was shortened to fit a length limit. An exact body is only shortened if the caller gives `"MaxCellStringLength"`. |
| `format`, `placeholder` | Only in a [structured notebook](#structured-notebooks): the form of a section that is one block, whose `id` is its name, and `true` for a text of the template that is still there. |

- The attributes are in this order, and one without a value is left out. Values are in single quotes, with `&amp;`, `&apos;`, `&lt;` and `&#10;` (a line break) for those characters.
- InputForm is on one line and in printable ASCII, here and in `<RawBoxes>`. A symbol outside of ``System` `` is written with its context.
- The opening tag is a line, the body follows, and `</cell>` is a line. Cells are separated by a blank line. No body has a cell tag or a `</cell>` in it: an exact body escapes every tag of this syntax that is text, and a lossy body escapes `<cell` and `</cell`.
- Selected cells are between a `<selection>` line and a `</selection>` line, outside of the cell tags. A selection inside a cell is `<selection>…</selection>` in its body (the caller gives the markers as `Verbatim["<selection>"]` items). The markers are not content: the writer takes them out, except in a string or a comment of code that is boxes. A code cell whose content is a string (such as a `Program` or `ExternalLanguage` cell) loses all of them, since the reader writes the text of a marker there in `<RawBoxes>`. For a selection in such a cell, the notebook context gives the content as `BoxData[RowBox[{…}]]` with the pieces of the string as `Verbatim` items too, so the body is the string as it is with the markers in it. A string that the reader writes as one `<RawBoxes>` has no place for a marker, so the notebook context selects the whole cell instead.

### The Body

The body is the cell's content alone. What the tag says is not repeated: a heading has no `##`, an item no `*`, code no fence and no `In[1]:=`, and a delimiter has an empty body.

| Content of the cell | Exact body |
|---|---|
| Boxes in a code cell (`Input`, `Code`, `Output`, `Print`, `Echo`, `Message`, `MSG`, `Program`, `ExternalLanguage`) | Code, see below, whatever the boxes are: input that was typed in `TraditionalForm` is one `<RawBoxes>`, not a formula |
| A string in a code cell | The string as it is, since `a*b*c` is not Markdown there |
| A string or `TextData` in another cell | Text, see below |
| Boxes in another cell (a `DisplayFormula`, a table) | What they would be as an inline cell in text |
| Anything else (`RawData`, …) | One `<RawBoxes>` |

**Code** is the tokens of the boxes, as they are: strings with their escapes, numbers with all their digits and marks, comments unchanged.

- Spacing is `CellToString`'s: one space on each side of an infix operator and one after a comma, none at the ends of a line, none after a prefix `-` or `+`. The cell's own spaces at those places are left out.
- Code with spacing of its own has exactly its own spaces: a `Code` cell (where the front end adds no spacing), and code that has a space token next to an infix operator or after a comma.
- Two tokens get a space if they would not read as the same two tokens without it (`a x`, `x_ .y`, `% 2`, `n! !`). CodeParser decides, on the two tokens written together.
- After a `\[IndentingNewLine]` the next line is indented by 4 spaces for each open bracket; after a `"\n"` the spaces are the cell's.
- Operator characters are ASCII: `->`, `:>`, `==`, `!=`, `<=`, `>=`, `|->`, `<->`, `[[`, `]]`, `<|`, `|>`. Other private use characters are long names (`\[ImaginaryI]`), also in strings and comments.
- Any other box is one `<RawBoxes>`. So is a token or a comment that code can't say: one with a tag or a URI of this syntax, a control character or linear syntax, and a comment with the text of a long name.
- A long list literal of data is a link with a preview ([Boxes That Are Not `<RawBoxes>`](#boxes-that-are-not-rawboxes)).
- An iconized expression is an `<Iconize>` tag ([Iconized Expressions](#iconized-expressions)).

**Text** is Markdown for what Markdown can say, and `<RawBoxes>` for the rest:

| Content | Markdown |
|---|---|
| Plain text | As it is, with `\` before `\`, `` ` ``, `$`, `*`, `\|`, before a `_` at a word boundary, a `~` of two in a row and a `]` before `(`. `<` is `&lt;` where a tag of this syntax would start, and `&` is `&amp;` where an entity would. |
| Bold, italic, struck through | `**…**`, `*…*`, `~~…~~` and their combinations, for a `StyleBox` of a string with only those options |
| Links | `[label](url)` for every hyperlink form. The label keeps its spaces, and the address can hold parentheses in pairs. |
| Inline code | ``` ``code`` ``` for the inline code and inline formula styles, with nothing escaped |
| Math | `$$tex$$` for a `TraditionalForm` formula in an inline cell without a style: the LaTeX it was made from (without dollars of its own), or a conversion of boxes that are only layout |
| Tables | A Markdown table, for the table that the chat formatter makes, and for a `GridBox` whose entries are all plain text on one line in an inline cell without a style (with an empty header row if it has no headings) |

- A piece that its Markdown could not hold is `<RawBoxes>`: emphasis with a space at an end or next to a letter or a digit, a table that is not on lines of its own, a link with a bracket in its label, inline code with a double backtick, LaTeX with a dollar at an end. So is the part of a string with a control character or linear syntax.
- Adjacent strings are one text, and the `ExpressionUUID` of an inline cell is left out.
- A heading or an item whose text starts like its own marker (`## `, `- `, `1. `) has its first character as an entity (`&#45; dash`), since the writer drops such a marker.

### Boxes That Are Not `<RawBoxes>`

Boxes with graphics (`GraphicsBox`, `Graphics3DBox`, `RasterBox`, `Raster3DBox`) or something dynamic (`DynamicBox`, `DynamicModuleBox`, `DynamicWrapperBox`, `Dynamic`), boxes over `$maxInlineLength` (2,000) characters as `<RawBoxes>`, and long data in code are an expression URI (`Tools/ExpressionURIs.wl`):

- A graphic is `![Image](attachment://content-id)`, in the form that is made an image for multimodal chats. Other boxes have their head as the label (`![DynamicModuleBox](expression://content-id)`). In a cell tag the lossy body of a generated cell has the same link for each of its graphics, whatever `"ContentTypes"` is.
- A list literal of data whose tokens are longer than `$maxInlineLength` is a link with a preview: `![List of 5,000 numbers: 31.4, 7.9, 22.6, 48.3, …, 11.3, 44.1](expression://content-id)`. Data is numbers, `True`, `False`, strings of up to 100 characters without `<`, `://`, a private use or control character, or `\!`, `\*`, `\:`, `\|`, and lists of those; anything else in the list (a symbol, a call, an association, an empty item as in `{1, 2, }`) leaves it code. White space next to a bracket, as in a list typed over several lines, does not matter. It is found from the tokens of the boxes, without evaluating anything (`longDataQ` in `CellSyntax/ExactBodies.wl`). The size is below the cell limit of every reader, so the context, ReadCells and EditInCell all show the cell with the same body. A selection marker next to the brackets (a caret before or after the list, or right after its `{`) is written next to the link; a selection inside the list keeps it code, which each reader cuts at its own limit as before. The label names the kind of items (`numbers`, `strings`, `lists` or `items`) and shows the first four and the last two (`dataPreviewLabel`): an item over 24 characters is cut to its first 20 and `…` (and `"` if the cut leaves a string open, which would start a string for the reader of the body), and an item with a character that could end the label is `…`. The label is only a preview: writing the link back gives the list's boxes as they were, so a value inside the list can't be edited in the text, only the code around the link (an EditInCell that changes nothing says so). A code block that uses the link gets the list, read from its boxes (`inlineExpressionURI`): boxes of data hold nothing that could run. In an inline code cell the link would be read as one, so such a cell is a link as a whole (`![Cell](…)`).
- `$attachments` holds the boxes themselves for the URI. They are stored as they are and never interpreted. The evaluator tool reads them as input in its own kernel.
- What exact reading adds to `$attachments` is bounded (`$notebookAttachments`): beyond 200 URIs or 2×10⁸ bytes the ones that were read longest ago are dropped. Reading a cell again brings its URIs back.

### Iconized Expressions

What the user iconized and what the AI folded are the same boxes, and one tag for the LLM, wherever it reads or writes code:

```
Plot[Sin[x], {x, 0, 10}, <Iconize label='options'>PlotStyle -> Red, Filling -> Axis</Iconize>]
Total[<Iconize label='data'>![{0.65, 0.15, 0.66, «99996», 0.38}](expression://content-id)</Iconize>]
```

- The content is the code on one line, without the `Sequence` around several arguments. A symbol is written as in any InputForm, without ``$CellContext` ``. Text that reads like a tag or a URI is escaped in its strings, as in `<RawBoxes>`.
- Content over `$maxInlineLength` characters (in an output cell, over half of the cell's limit) is a link. Its label is a short form of the code (`previewExpressionURI`), in which an ellipsis stands for the arguments of a function, since a label can't hold brackets. The URI is the expression itself, not boxes, with the same symbols as the text, and is bounded with the others (`$notebookAttachments`). The expression may be code that was never evaluated, so a reply that shows the link shows the code, and an iconized graphic is not made an image for multimodal chats. The key of such a link is one character shorter than others (`heldCodeURIQ`), so this also holds in a saved chat that is opened in another session. What `Iconize` compressed is uncompressed for this.
- The `label` is the name that the expression was given, with `&amp;`, `&apos;`, `&lt;`, `&quot;` and `&#10;` for those characters. Without one there is no attribute.
- The default Markdown has the same tag and the same links. Inside of other boxes, and in a text cell, an exact body has an iconized expression in the link of those boxes.

When it is written:

- The label is optional, its value can be in either kind of quotes, and names are read without regard to case. A tag in a string or a comment is text. An icon inside of an icon has no use, so tags inside of the content are left out, with their code in their place (`replaceIconizeTags`).
- Statements on separate lines are separate statements (`separateStatements`), although a line break inside of brackets is not one in Wolfram Language. Code without an assignment, a definition or a semicolon is one expression, whatever its line breaks (a long formula). If the last statement ends with a semicolon, code after the tag gets another one before it (`needsSemicolonQ`), since it would be multiplied with the icon.
- The link of long code is an icon without a label where it is written outside of a tag. The code is not typeset: a `Manipulate` would run, and a `Graphics` with code in it would be a broken graphic.
- Comments in the content are lost, since an iconized expression has no comments.
- Not handled: an implicit product at a line break of code that has statements, a comma that belongs outside of the tag (`{x, 0, 10}<Iconize>, PlotStyle -> Red</Iconize>`), some of the variables of a `Module` (`Module[{<Iconize>a = 1, b = 2</Iconize>, c}, ...]`; the whole list works), and an apostrophe in a label in single quotes (`label='Newton's data'`), which is not read as a tag.
- The content is parsed as a whole, so symbols of a package that it loads are not found. The prompt tells the model not to fold such code.

## Writing

`cellsFromString[text, "Cells" -> cells, "Originals" -> $cellOriginals, "ExtraAttributes" -> {names}]` gives a record for each cell tag, in the order of the text, or a `Failure` whose message tells the model what to fix:

```wl
<|"ID" -> id | None, "Cell" -> Cell[…] | Missing["Unchanged"], "Attributes" -> <|"Styles" -> {…}, "Options" -> {…}|>,
  "Extra" -> <|name -> value, …|>, "Tag" -> n|>
```

- `"Cells"` gives the existing cell of an id: an association, or a function that gives the `Cell` or a `Missing` and is asked once for a tag. A tag with an `id` replaces that cell, and one without is a new cell. An id is read as models write it: `C3`, `#c3`, `#3` and `3` are `c3`, in the record, for `"Cells"` and for the records of the cell.
- `"ExtraAttributes"` are attributes of the caller's own (the tools' `after`, `before`, `delete`). They are not read: `"Extra"` has the ones that the tag gives. `"Tag"` is the number of the cell tag in the text, by which a message names a new cell (`Cell tag 2 (a new cell)`).
- Attributes that are left out keep their values, an empty one removes its value, and `options` replaces the options that the tag shows. `<cell id='c3' CellTags='x'/>` changes attributes only (`"Cell"` is `Missing["Unchanged"]`). An attribute that is written as it was read changes nothing; a changed `style` or `CellTags` is split at commas and trimmed (`'intro, overview'`). In `options`, an option that is a whole item as the tag showed it is the cell's own and is not checked: for a cell with `FontSize -> 12`, `FontSize -> 12.5` is a new option of the model's.
- A cell tag is read wherever it starts outside of a body, so tags can follow one another on a line. A body ends at its first `</cell>` that is not inside of a string or a comment of Wolfram Language code (also inside of `<RawBoxes>`, and in text). A string or a comment does not go on past a line that starts with `<cell` or `</cell`, so a quote without its end starts nothing; as in Wolfram Language, neither does a quote after a backslash. After the first `(*` without its end, no comments are looked for in the rest of the body, since bodies in other languages can have thousands of them (`f(*args)`). A cell tag before the `</cell>` is content unless it starts a line: `<cell id='c1'>A <cell id='c2'>B</cell>` is c1 with the second tag in it. The names of tags are read without regard to case, a value can be in double quotes, and HTML entities are read in it.
- The kind of a body is the kind of the existing cell's content, unless the tag gives the cell a style of another kind; the kind of a new cell is that of its style. A body is read as an exact one, so a lossy body must not be written back.
- Nothing is written to a notebook, and no code of the text is run except in `<MakeBoxes>` and `<ToBoxes>`, and with the user's session as the evaluator in `<RawBoxes>` and `options`, which are then evaluated unchecked ([What Is Refused](#what-is-refused)). A `Failure` with another tag than `"CellSyntax"` is an internal failure (no front end, a defect).

| Body | Content |
|---|---|
| What the reader writes for the cell | The content of the cell, unchanged, whatever it holds |
| Code with the tokens of the cell one for one, in which only names, numbers and strings differ | Those tokens are changed in the cell's content: every `RowBox` and every box stays |
| Other code | Tokenized again by the front end (`FrontEnd`ReparseBoxStructurePacket`). The grouping is then the front end's; operators are the characters (`\[Rule]`) only if the cell had no other form of them; the line break is the one the cell uses (`\[IndentingNewLine]` in a new cell, `"\n"` in a new `Code` cell); the spaces that the reader wrote are taken out, and in code with spacing of its own every typed space is kept. Lines outside of brackets are statements: `BoxData[{box, "\[IndentingNewLine]", box}]`, as the front end makes it of typed input. |
| Text | Plain text is read from left to right: `\` before one of ``\ ` $ * \| ] ~ _ #``, a long name, an HTML entity. Markdown: `**…**`, `*…*`, `~~…~~`, `__…__`, `_…_` (only where the markers are not inside of a word, so `2*3*4` is text), `[label](url)` and `![label](url)` (a link: nothing is fetched), ``` ``code`` ``` and `` `code` ``, `$$tex$$`, `\(tex\)` and `\[tex\]`, and a table (a header row with a row of dashes under it). A body is one cell: a `#` or a `-` at the start of a later line is text. |

- In code, `&amp;`, `&lt;` and `&gt;` outside of strings and comments are read as `&`, `<` and `>`. The `"CellSyntax"` prompt tells models not to escape code, but some still do, and `# < 2 &amp;]` is valid code with another meaning, so nothing would report it. `Program` and `ExternalLanguage` bodies, the code of `<MakeBoxes>` and `<ToBoxes>`, and inline code in text (outside of a table) are read as they are written.
- The boxes of tags and URIs are tokens of code. An operator with limits (`∫`, `∑`, `∂` in a script box) is that operator, so that it is grouped with its operand.
- An item of `TextData` is text: a string, an inline cell, or a `StyleBox` or a link that holds those. Other boxes go into an inline cell, since the front end corrupts a cell that has them directly in its text.
- The content of a text cell is a string, `TextData` of one item or `TextData` of a list, as the cell had it. A body that is one piece other than text gives `BoxData` for a cell that had boxes, and for a cell of a style that holds boxes (`$boxContentStyles`: `DisplayFormula`, `DisplayFormulaNumbered`, `Picture` and `UsageInputs`, the usage template of a resource definition notebook). A grid in a `TableNotes` cell (an option table of such a notebook) gives `BoxData` too, but a Markdown table there stays an inline cell: without its style it would be read as raw boxes. An `ExampleDelimiter` cell with an empty body that wasn't a delimiter before gets the content that a definition notebook's Delimiter button gives it (`$exampleDelimiterContent`), since a model can't be expected to know it. That content is Chatbook's own: it holds `$Line = 0` unevaluated, as the button's cell does, and a model can't write it with `<RawBoxes>` outside the user's session.

| Tag in a body | Meaning |
|---|---|
| `<RawBoxes>boxes</RawBoxes>` | The boxes as they are, without a `BoxData` or white space around them. `TextData` is refused: the front end can't show either inside of a cell's `BoxData`. |
| `![label](uri)`, `<!uri!>` | The boxes that the URI was read from, into any cell, or an icon for the code of a long `<Iconize>` tag. Any other URI is a value of the evaluator, which is typeset in Chatbook's kernel. |
| `<Iconize label='label'>code</Iconize>` | An iconized expression ([above](#iconized-expressions)): the one that the tag was read from, or a new one. Its content is code and links, which are the expressions of their URIs. |
| `<MakeBoxes>expr</MakeBoxes>`, `<ToBoxes>expr</ToBoxes>` | The boxes of the expression, unevaluated or evaluated, typeset in the kernel of the WolframLanguageEvaluator tool (30 seconds each, in the order of the text; `form='TraditionalForm'`). Without the tool they are refused. A tag has run when something after it in the text is refused. |

## What Is Refused

What a model writes is checked by two rules, and everything that is made of its text is checked after it is made. The user's own content is not checked ([Originals](#originals)). A refusal is `Failure["CellSyntax", <|"MessageTemplate" -> …, "MessageParameters" -> {…}|>]`; `TemplateApply` of the two gives the message, which names the cell and says what to write instead.

| Written | Refused |
|---|---|
| Any text: a body, a new `CellLabel`, `CellTags` or `style`, the strings of what is made | Control characters (all but tab and line feed), and linear syntax: its characters and the opener `\!\(`, and in code and boxes also `\*` and the escapes of its characters (`\:f7c1`). A `\!` alone is text. (`requireInertText`) |
| Data: `<RawBoxes>`, new `options`, and the results of a sandboxed evaluator | Anything but boxes and plain data, decided on the held expression before it is evaluated (`dataQ`). Heads are from a list: boxes that typeset, lists, rules, associations, colors, `Directive`, `URL`, `Cell`, `BoxData`, `TextData`, `Scaled`, `Offset`, and arithmetic on numbers and `Inherited`. Symbols are ``System` `` symbols that evaluate to themselves or to plain data (`Center`, `Red`, `Infinity`): no `$` variable, no `Now`. Not data: a `TemplateBox` (it does what its stylesheet style says; [Originals](#originals) has the one exception), a dynamic box, graphics, an option that holds code (`ButtonFunction`, `CellEventActions`, …, also named as a string; `InitializationCell` holds none), a string with linear syntax, a `TagBox` whose tag is not a string, and a `ButtonBox` that is more than a link (`BaseStyle -> "Hyperlink"` or `"Link"`, `ButtonData`, `ButtonNote`). No symbol is made to tell: the text may only name ``System` `` symbols that exist. |
| `options` | Also the ones that a tag never shows |
| The body of a cell whose style makes it code (not `Program` or `ExternalLanguage`), unless it is the existing cell's own | A Markdown code fence: a body that starts with three backticks or ends with a line of three or more (`requireNoFence`) |
| The body of any other cell, unless it is the existing cell's own | A `</cell>` with a cell tag after it that has an `id` or a `style`, with only white space between them: a quote or a comment that the body leaves open took the next cell into it (`requireNoMergedCell`). XML like that in a string is refused too; in text it can be written with `&lt;/cell>` |
| What is made of text (emphasis, links, a formula, a table, tokens of code) | A dynamic box or an option that holds code in it (`requireInert`) |
| The tags and their places | Text outside of cell tags: anything but white space and selection markers before the first cell tag, between a `</cell>` or a `/>` and the next cell tag, and after the last one. An unknown attribute or id; a body with `truncated`; a body that no `</cell>` ends; a cell tag that starts a line of a body; a `</cell>`, `<RawBoxes>`, `<MakeBoxes>`, `<ToBoxes>` or `<Iconize>` without its other tag; an `<Iconize>` whose content is not complete code, or that has another tag with boxes in it; LaTeX that can't be read; a URI that is not known any more |

With the evaluator tool and `"Method" -> "Session"` (the Notebook Assistant's), the model can run any code in the user's kernel, so what it writes is not checked for code (`sessionEvaluatorQ`): the rule for data and the check of what is made of text for dynamic boxes and options that hold code are not applied, and `<RawBoxes>` and `options` can name any symbol, which is made in `$Context`, as the evaluator makes the symbols of code. The data is evaluated as it is written, as code would be: a value after `->` is evaluated, one after `:>` is not. What `<RawBoxes>` give only has to be boxes or an inline `Cell` (`boxDataQ`), as the result of `<ToBoxes>` has to be: `<RawBoxes>Graphics[Disk[]]</RawBoxes>` is refused, and `<RawBoxes>ToBoxes[x^2]</RawBoxes>` gives the boxes of `x^2`. The checks of text (control characters, linear syntax, also in the strings of boxes that are made of a body), the options that a tag never shows, code fences and the tags still apply. Without the evaluator tool everything is checked, whatever its method.

## Originals

Different boxes read as the same Markdown (`[link](url)` may be a `ButtonBox` or a `TemplateBox`), and a model can't write every box that it reads. So the reader records what each piece stands for, and the writer puts a piece that it finds back as it was, unchecked: it is the user's own content.

- A caller that sets `$cellOriginals` to an association gets `<|id -> <|text -> boxes|>|>` in it: Markdown under its text (`**bold**`), `<RawBoxes>` under the text between its tags, `<Iconize>` under its text with the tags. Reading a cell again replaces its records, and nothing is recorded for a cell without an id.
- In one cell a piece of Markdown stands for one thing: boxes that would read as Markdown that already stands for other boxes in the cell are `<RawBoxes>`.
- The writer looks a piece up in the records of its cell first, then in those of the other cells, where a text that stands for different boxes is not used. A piece without a record is new: a link is a `ButtonBox`, a formula a `TeXAssistantTemplate` formula, inline code an `InlineCode` cell (in the label of a link it is styled text, since clicking a cell in a button doesn't press the button).
- `<RawBoxes>` without a record are the model's, but a `TemplateBox` in them that the existing cell holds is not (`ownTemplates`): a table with a link template in one entry can have another entry changed. The template is found by its text as the cell was read, so one that is written in another way is refused like any template of the model's. A string stands for it while the rest is read and checked, and the template of the cell is written in its place, unchecked. A new cell, `options` and the results of a sandboxed evaluator have no such templates.

## Structured Notebooks

A resource definition notebook is made from a template and has the same sections every time. Most of them are one simple value: a text, a list of texts, checkboxes. In such a notebook the notebook tools and the notebook context show a section of this kind as one block with a name, instead of a header, an item cell for each entry, and the boxes of a grid of checkboxes:

```
<cell id='Keywords' format='Strings'>
torsion
Smith normal form
</cell>

<cell id='Categories' format='Checkboxes'>
[ ] Geographic Data & Computation
[x] Geometry
</cell>
```

The sections with free-form content (definition, usage, details, examples, tests, notes) are ordinary cells, in which inline code is [template input](#template-input).

`CellSyntax/StructuredNotebooks.wl` has all of this. What differs between the types of resource definition notebooks is data in `$structuredNotebooks`, by the `"ResourceType"` of the notebook (`definitionNotebookType`). `withCellTable` in the notebook tools sets `$structuredNotebook` to the entry of the notebook that is read or written, and to `None` for any other notebook, where nothing of this section applies. Only `"Function"` has an entry.

### Blocks

| `format` | A line is | Read from and written as |
|---|---|---|
| `String` | Part of the one text | The content of the cell as a string. A section without a header (`Title`, `Description`) is one line. |
| `Strings` | An item, without the backticks or the link that models write around a name | An item cell with a string, or with `BoxData` of the name (`RelatedSymbols`) |
| `Links` | `[label](https://...)` | An item cell with a `Hyperlink` button |
| `Markdown` | An item with bold, italics and web links | An item cell |
| `Checkboxes` | `[x] name` or `[ ] name` | The state of the `CheckboxBox` with this label or value |

- `structuredSections` finds the sections by the tags of their headers. The items are the cells up to the next heading that have an item style, so a reviewer's comment in a section stays a cell of its own. So does an item that the author marked as a comment or as excluded with the notebook's toolbar, which adds a second style (`mainStyle`): the repository leaves it out. A section that an older notebook has in another form is a block of that form: categories as items are `Strings`.
- The attributes are `id` and `format`, and `placeholder='true'` if the block holds the text of the template. Nothing else of the cells is shown, and a write does not change it: styles, tags and options are those of the cells that are there or of `"NewItem"`.
- A block is written with all of its lines, or with changes only: `+ line` adds one (after the line before it in the block, or at the end) and `- line` removes one. The whole list is refused if the model has not seen the block (`"Seen"`), or if the user has added an item since. `delete='true'` empties a section whose items can be deleted.
- Of checkboxes, only the lines that change have to be written. The cell of the boxes is locked in the notebook, and the tools change it all the same, since only the state of a box can change.
- A line that stays keeps its cell as it is. The others go into the cells that are there as far as there are any, then into copies of `"NewItem"` (`alignedItems`).
- `sectionSummary` is a section in one line, for GetOutline and for the result of a write.

### Placeholders

A new definition notebook is full of example text. `"Placeholders"` lists these texts, and a cell or block that holds one says `placeholder='true'`. The tag `"DefaultContent"` of the cells can't be used for this, since a cell keeps it when the author writes over the text.

### Template Input

In text and in usage cells, inline code is read as the Template Input button of the notebook's toolbar reads it:

| Written | Made |
|---|---|
| ``` ``str`` ```, a name that starts with a lowercase or Greek letter | An argument: `StyleBox["str", "TI"]` |
| ``` ``x$1`` ``` | A subscript |
| ``` ``{x$1, $$}`` ``` or `\[Ellipsis]` | An ellipsis between arguments |
| ``` ``Range`` ```, ``` [Range](paclet:ref/Range) ``` | A link to the page of a system symbol |
| ``` ``"prop"`` ``` | A string whose name is an argument |
| ``` !``list$i`` ``` | The code as it is, in the same inline cell but without arguments, subscripts and links |
| `*str*` | An argument, if it is a single name that starts like one |

- Each piece is an `InlineFormula` cell of its own (`templateCell`), also a link. The front end tests whether the mouse is over the cell that a link is in, so links that stand directly in the text of one cell are all highlighted together.
- `templateBoxes` makes the boxes. It follows the rules of ``DefinitionNotebookClient`StringTemplateInput`` but does not call it: that function searches the documentation for strings and unknown names, which takes seconds and gives wrong links.
- A `!` after a letter or a digit is text (`Wow!`), and so is any `!` in other notebooks (`$literalCodeRules`). In a Markdown table in a text cell, inline code is not template input, so a `!` is text there too; a `TableNotes` table reads both. Inline code that a notebook has without formatting is shown with a `!` if template input would give it any. In 178 published notebooks that is about 2 % of the inline code, most of it system symbols without a link.
- `templatePiece` is the other direction. Boxes that template input can't say (a power, a grid) are read as anywhere else.
- A `TableNotes` cell is a table without a header row.
- Of an ordinary cell, the tag leaves out what the template and the toolbar give it (`$$templateOption`, `$$templateTag`). `"NewCells"` has the options that a new cell of a style gets.

### Adding Another Type of Notebook

1. Add an entry to `$structuredNotebooks`. The comment above it says what an entry is made of, and the tags of the header cells of the template (`TemplateCellGroup`) are its sections. If the items of a section have a style that `$$sectionItemStyle` lacks, add it there. A test like `Sections-Template` in `Tests/StructuredNotebooks.wlt` compares the entry with the template.
2. Read the blocks of real notebooks of the type and write them back unchanged: no cell may differ.
3. Add a skill for it ([agent-skills.md](agent-skills.md)).

What the other types need beyond an entry, as far as their templates show:

| Type | Needed |
|---|---|
| Data | Several sections of checkboxes, which work as they are |
| Example | Categories that the author can add to: a line for a name that has no box (the input field for them is a box without a label now) |
| Demonstration | Nested categories: the depth of a box in a line, as an indentation. The label of a box with subcategories is in a `DynamicModuleBox`, which `plainText` does not look into. |
| Paclet | Sections for one choice, for checkboxes with details, and a list of files that is only read. The paclet's directory is chosen in a dialog before the notebook can be filled in. |
| Documentation pages | A format for one cell and not for a section (`See Also`, whose cell holds the links), and the stylesheet to recognize the type by. A link needs the name of the paclet and has another form than the toolbar's (`templateLink`), so the form of inline code becomes a part of the entry. |
| Prompt | Backticks in the text of a prompt are template slots, not inline code. |

### Known Gaps

- About 950 of the 7,940 names in ``System` `` have no documentation page, and get a link that leads nowhere.
- An uppercase argument in italics (`StyleBox["K", "TI"]`) is read as ``` ``K`` ``` and written as plain text if the cell is changed by more than an edit around it.
- A selection inside a block marks the whole block, and the context's reminder of the selected text then has all of its lines.
- A documentation link whose label is not the name of its page (`[CSV](paclet:ref/format/CSV)`) is read as ``` ``CSV`` ```. It is kept in its own cell, and lost if the model copies the text to another cell.
- Inline code without formatting that comes directly after a letter or a digit, and a `!` of the text that comes directly before formatted code and not after a letter or a digit (`(!`), read back as something else if the cell is changed. No text cell of 178 published notebooks has either one. A `!` that is text can be written as `&#33;`.
- Several entries on one line, separated by commas, are one entry.
- One emphasized word (`*not*`) becomes an argument in every text cell, since it can't be told from one.
- A string with a subscripted name (``` ``"prop$1"`` ```, also in a caption) can be written, but reads back as `<RawBoxes>`, which an edit of the cell is refused for. The usage can only be written again as a whole.
- An edit of one entry of a `TableNotes` table makes the other entries new from their text: a line break in an entry, a span and the options of an entry are lost.
- A line of a block that moves within it loses a link that its cell has but the line doesn't show.
- An item that the user excluded from AI chats is left out of its block without a word, unless all of them are excluded.
- A new `Text` or `Item` cell that is written after a block becomes one of its items.
- Where front ends make no snapshots, the review window shows a changed cell of checkboxes as two whole grids.

## In Chat Replies

Only `<Iconize>` is read in chat replies, in Wolfram Language code blocks, and in the code of the evaluator tool. The `"CodeFolding"` prompt tells the model to fold code that is not important with it. The other tags are the text that they are, and the `"CellSyntax"` prompt tells the model not to write them there.

- `preprocessSandboxString` replaces each tag by a call of an internal function, which parses as one expression (`foldedCodeString`). `formatFoldedCode` makes it an iconized expression in a code block, and the evaluator unwraps it (`makeSegmentProgram`), so the code is evaluated as if it had no tag.
- Content that is not complete code, or that has linear syntax, is shown and evaluated without the tag.
- Turning off the formatting of a reply, or copying it as plain text, gives long folded code in full instead of a link. So does the chat history for a model that gets its replies from the formatted cells (without prompt cache optimization), up to 10,000 characters.
- While a code block streams, a fold is an empty icon, up to the end of the code until its tag is closed.
- Before the tag, code was folded with `IconizedObject[code, "label"]`. A code block still shows that as an icon, for saved chats, but nothing asks models for it and the evaluator does not unwrap it.

## Tests

| File | Covers |
|---|---|
| `Tests/CellToString.wlt` | The default Markdown, which the options leave unchanged |
| `Tests/CellSyntax.wlt` | The tag, exact bodies, the writer, the two tables of refusals, round trips |
| `Tests/StructuredNotebooks.wlt` | Structured notebooks: sections, blocks, template input |
| `Tests/NotebookTools.wlt`, `Tests/Context.wlt`, `Tests/NotebookReader.wlt` | The callers |

The corpus measures are `Developer/CellSyntaxCorpus.wls` (the sample notebooks are not in the repository; the documentation pages are listed in the script):

```
wolframscript -f Developer/CellSyntaxCorpus.wls roundtrip <notebooks or directories>
wolframscript -f Developer/CellSyntaxCorpus.wls default out.wxf <notebooks or directories>   (in each of two checkouts)
wolframscript -f Developer/CellSyntaxCorpus.wls compare a.wxf b.wxf
```
