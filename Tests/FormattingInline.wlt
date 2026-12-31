(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Initialization*)
VerificationTest[
    Needs[ "Wolfram`ChatbookTests`", FileNameJoin @ { DirectoryName @ $TestFileName, "Common.wl" } ],
    Null,
    SameTest -> MatchQ,
    TestID   -> "GetDefinitions"
]

VerificationTest[
    Needs[ "Wolfram`Chatbook`" ],
    Null,
    SameTest -> MatchQ,
    TestID   -> "LoadContext"
]

(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::SuspiciousSessionSymbol:: *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Definitions*)

(* Characterization tests for inline (span-level) markdown: emphasis, inline code, links and the \[FreeformPrompt]
   character. Text is first split by `$textDataFormatRules` (block constructs, inline code and math that are not in
   emphasized text), then each remaining text fragment is formatted by `formatTextString`, which applies
   `$stringFormatRules` (emphasis, links, \textit and \textbf, inline code again, ...). The text of list items, headings
   and block quotes goes straight to `formatTextString`. Several tests below depend on which of the two passes handles a
   construct. *)
VerificationTest[
    ClearAll[
        formatted,
        refLinkCell,
        codeTemplateCell,
        inlineWLCell,
        codeLabel,
        resourceFunctionBoxesQ,
        hyperlinkButton,
        bulletItemContent,
        innerTextData
    ];

    (* The formatted TextData items, without invisible differences in how adjacent text is split into strings: *)
    formatted[ md_String, status_: "Finished" ] := NormalizeTextData @ FormatMarkdown[ md, status ];

    (* A documentation link, as created for inline code that names a System symbol (e.g. `Plot`): *)
    refLinkCell[ label_String, name_String ] := Cell @ BoxData @ TemplateBox[
        { label, "paclet:ref/" <> name, "https://reference.wolfram.com/language/ref/" <> name <> ".html" },
        "TextRefLink"
    ];
    refLinkCell[ name_String ] := refLinkCell[ name, name ];

    (* Inline code that is displayed verbatim: *)
    codeTemplateCell[ code_ ] := Cell[
        BoxData @ TemplateBox[ { Cell[ code, Background -> None ] }, "ChatCodeInlineTemplate" ],
        "ChatCodeActive"
    ];

    (* Inline code that is displayed as syntax-colored Wolfram Language input. Additional options are added by
       emphasis (e.g. FontWeight -> Bold): *)
    inlineWLCell[ boxes_, extra___ ] := Cell[
        BoxData @ boxes,
        "InlineWL",
        "Input",
        OrderlessPatternSequence[
            LanguageCategory     -> "Input",
            ShowAutoStyles       -> True,
            ShowStringCharacters -> True,
            ShowSyntaxStyles     -> True,
            extra
        ]
    ];

    (* Inline code of any kind in the label of a web link: *)
    codeLabel[ code_String, extra___ ] := StyleBox[ code, "InlineCode", ShowStringCharacters -> True, extra ];

    (* The resource function box for ResourceFunction[name]. Its internals come from the FunctionResource paclet, so
       only its tag and the function name are checked: *)
    resourceFunctionBoxesQ[ boxes_, name_String ] := With[ { s = ToString[ boxes, InputForm ] },
        StringContainsQ[ s, "FunctionResourceBox" ] && StringContainsQ[ s, name ]
    ];

    (* A web link: *)
    hyperlinkButton[ label_, url_String ] := ButtonBox[
        label,
        OrderlessPatternSequence[ BaseStyle -> "Hyperlink", ButtonData -> { URL @ url, None }, ButtonNote -> url ]
    ];

    (* The formatted content of a single list item (everything after the bullet and the space that follows it): *)
    bulletItemContent[ md_String, status_: "Finished" ] := Replace[
        formatted[ md, status ],
        {
            {
                Cell[
                    TextData @ { StyleBox[ "\[Bullet]", ___ ], first_String? (StringStartsQ[ " " ]), content___ },
                    "InlineItem",
                    ___
                ]
            } :> NormalizeTextData @ { StringDrop[ first, 1 ], content },
            other_ :> other
        }
    ];

    (* The style of the single cell that a heading or block quote creates, and its formatted text: *)
    innerTextData[ md_String ] := Replace[
        formatted @ md,
        {
            { cell: Cell[ _, style_String, ___ ] } :> {
                style,
                FirstCase[ cell, Cell[ TextData[ td_ ], ___ ] :> NormalizeTextData @ Flatten @ { td }, $Failed, Infinity ]
            },
            other_ :> other
        }
    ];,
    Null,
    SameTest -> MatchQ,
    TestID   -> "Inline-Definitions"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Emphasis*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Asterisks*)

(* Three asterisks give bold italic, two give bold, one gives italic. Combined styles are StyleBox options: *)
VerificationTest[
    formatted[ "Some ***bold italic***, **bold**, and *italic* text" ],
    {
        "Some ",
        StyleBox[ "bold italic", OrderlessPatternSequence[ FontWeight -> Bold, FontSlant -> Italic ] ],
        ", ",
        StyleBox[ "bold", FontWeight -> Bold ],
        ", and ",
        StyleBox[ "italic", FontSlant -> Italic ],
        " text"
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Emphasis-Asterisks"
]

(* Asterisk emphasis also works inside words (as in CommonMark), for bold as well as italic: *)
VerificationTest[
    {
        formatted[ "**bold**text and text**bold**" ],
        formatted[ "*a*b*c*" ],
        formatted[ "2*3*4" ]
    },
    {
        { StyleBox[ "bold", FontWeight -> Bold ], "text and text", StyleBox[ "bold", FontWeight -> Bold ] },
        { StyleBox[ "a", FontSlant -> Italic ], "b", StyleBox[ "c", FontSlant -> Italic ] },
        { "2", StyleBox[ "3", FontSlant -> Italic ], "4" }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Emphasis-Intraword-Asterisks"
]

(* Multi-word emphasis and emphasis that is the whole response: *)
VerificationTest[
    {
        formatted[ "*multi word italic phrase*" ],
        formatted[ "**multi word bold phrase**" ],
        formatted[ "**Note:** text" ],
        formatted[ "**Note**: Use `Plot`." ]
    },
    {
        { StyleBox[ "multi word italic phrase", FontSlant -> Italic ] },
        { StyleBox[ "multi word bold phrase", FontWeight -> Bold ] },
        { StyleBox[ "Note:", FontWeight -> Bold ], " text" },
        { StyleBox[ "Note", FontWeight -> Bold ], ": Use ", refLinkCell[ "Plot" ], "." }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Emphasis-Multiple-Words"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Underscores*)

(* Underscores only mark emphasis at word boundaries (see also Markdown-Underscore-Emphasis and
   Markdown-Intraword-Underscores in Formatting.wlt). An opening or closing underscore next to a letter is literal: *)
VerificationTest[
    formatted /@ { "__bold__text", "text__bold__", "_a_b", "a_b_ c", "___a___b", "snake_case_name and x_1" },
    { { "__bold__text" }, { "text__bold__" }, { "_a_b" }, { "a_b_ c" }, { "___a___b" }, { "snake_case_name and x_1" } },
    SameTest -> MatchQ,
    TestID   -> "Inline-Emphasis-Underscore-Word-Boundaries"
]

(* Punctuation next to the underscores is a word boundary, so emphasis is applied: *)
VerificationTest[
    formatted[ "(_a_) [_b_] \"_c_\" _d_." ],
    {
        "(",
        StyleBox[ "a", FontSlant -> Italic ],
        ") [",
        StyleBox[ "b", FontSlant -> Italic ],
        "] \"",
        StyleBox[ "c", FontSlant -> Italic ],
        "\" ",
        StyleBox[ "d", FontSlant -> Italic ],
        "."
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Emphasis-Underscore-Punctuation-Boundaries"
]

(* Python-style dunder names that are not in backticks become bold, as they do in CommonMark: *)
VerificationTest[
    formatted[ "file_name.txt and __main__.py and __init__" ],
    { "file_name.txt and ", StyleBox[ "main", FontWeight -> Bold ], ".py and ", StyleBox[ "init", FontWeight -> Bold ] },
    SameTest -> MatchQ,
    TestID   -> "Inline-Emphasis-Dunder-Names"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Strikethrough*)

(* Two tildes give strikethrough (via FontVariations). A single tilde is literal: *)
VerificationTest[
    {
        formatted[ "Some ~~struck~~ text" ],
        formatted[ "~~a~~b" ],
        formatted[ "~a~ single" ]
    },
    {
        { "Some ", StyleBox[ "struck", FontVariations -> { "StrikeThrough" -> True } ], " text" },
        { StyleBox[ "a", FontVariations -> { "StrikeThrough" -> True } ], "b" },
        { "~a~ single" }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Emphasis-Strikethrough"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Unmatched Markers*)

(* Markers without a partner are shown as is: *)
VerificationTest[
    formatted /@ { "**unclosed bold", "*unclosed italic", "~~unclosed", "__", "x * y", "a*b" },
    { { "**unclosed bold" }, { "*unclosed italic" }, { "~~unclosed" }, { "__" }, { "x * y" }, { "a*b" } },
    SameTest -> MatchQ,
    TestID   -> "Inline-Emphasis-Unmatched-Markers"
]

(* Emphasis never spans a line break (CommonMark allows it to span a single line break). Each rule explicitly requires
   text without "\n", so this looks intentional: it keeps a stray marker from pairing with one on a later line: *)
VerificationTest[
    formatted /@ {
        "**bold\nacross** lines",
        "*italic\nacross* lines",
        "~~strike\nacross~~ lines",
        "__bold\nacross__ lines",
        "***both\nacross*** lines"
    },
    {
        { "**bold\nacross** lines" },
        { "*italic\nacross* lines" },
        { "~~strike\nacross~~ lines" },
        { "__bold\nacross__ lines" },
        { "***both\nacross*** lines" }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Emphasis-Not-Across-Lines"
]

(* Emphasis on either side of a line break is formatted separately, and the line break is kept (a "\r\n" as "\n"): *)
VerificationTest[
    {
        formatted[ "**x**\n**y**" ],
        formatted[ "A\nB *it*\nC" ],
        formatted[ "Line one with *it*\r\nLine two with **bold**" ],
        formatted[ "Text\n\n**Bold paragraph**\n\nMore" ]
    },
    {
        { StyleBox[ "x", FontWeight -> Bold ], "\n", StyleBox[ "y", FontWeight -> Bold ] },
        { "A\nB ", StyleBox[ "it", FontSlant -> Italic ], "\nC" },
        { "Line one with ", StyleBox[ "it", FontSlant -> Italic ], "\nLine two with ", StyleBox[ "bold", FontWeight -> Bold ] },
        { "Text\n\n", StyleBox[ "Bold paragraph", FontWeight -> Bold ], "\n\nMore" }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Emphasis-Line-Breaks-Between"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Nested and Adjacent Emphasis*)

(* Emphasis that contains a single other emphasis is merged into one StyleBox with both styles: *)
VerificationTest[
    formatted /@ { "**_a_**", "__*a*__", "~~**both**~~", "**~~both~~**", "*~~a~~*", "~~*a*~~", "***~~all~~***" },
    {
        { StyleBox[ "a", OrderlessPatternSequence[ FontWeight -> Bold, FontSlant -> Italic ] ] },
        { StyleBox[ "a", OrderlessPatternSequence[ FontWeight -> Bold, FontSlant -> Italic ] ] },
        { StyleBox[ "both", OrderlessPatternSequence[ FontWeight -> Bold, FontVariations -> { "StrikeThrough" -> True } ] ] },
        { StyleBox[ "both", OrderlessPatternSequence[ FontWeight -> Bold, FontVariations -> { "StrikeThrough" -> True } ] ] },
        { StyleBox[ "a", OrderlessPatternSequence[ FontSlant -> Italic, FontVariations -> { "StrikeThrough" -> True } ] ] },
        { StyleBox[ "a", OrderlessPatternSequence[ FontSlant -> Italic, FontVariations -> { "StrikeThrough" -> True } ] ] },
        {
            StyleBox[
                "all",
                OrderlessPatternSequence[
                    FontWeight     -> Bold,
                    FontSlant      -> Italic,
                    FontVariations -> { "StrikeThrough" -> True }
                ]
            ]
        }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Emphasis-Nested-Combined-Styles"
]

(* Nesting the same style twice gives that style once (styleBox uses DeleteDuplicates): *)
VerificationTest[
    formatted /@ { "**__a__**", "*_a_*", "_*a*_", "\\textbf{**a**}" },
    {
        { StyleBox[ "a", FontWeight -> Bold ] },
        { StyleBox[ "a", FontSlant -> Italic ] },
        { StyleBox[ "a", FontSlant -> Italic ] },
        { StyleBox[ "a", FontWeight -> Bold ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Emphasis-Nested-Same-Style-Deduplicated"
]

(* Bold text can have italic text with the same marker in it: *)
VerificationTest[
    formatted[ "**Switch to the *main* branch** now" ],
    {
        StyleBox[ "Switch to the ", FontWeight -> Bold ],
        StyleBox[ "main", OrderlessPatternSequence[ FontWeight -> Bold, FontSlant -> Italic ] ],
        StyleBox[ " branch", FontWeight -> Bold ],
        " now"
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Emphasis-Italic-In-Bold-GH#764"
]

(* Markers with a space on the inner side are not emphasis: *)
VerificationTest[
    formatted /@ { "5 * 3 = 15 and 2 * 4 = 8", "2 ** 3 ** 4", "a **b ** c", "a ** b** c", "** **" },
    { { "5 * 3 = 15 and 2 * 4 = 8" }, { "2 ** 3 ** 4" }, { "a **b ** c" }, { "a ** b** c" }, { "** **" } },
    SameTest -> MatchQ,
    TestID   -> "Inline-Emphasis-Not-Next-To-Spaces-GH#764"
]

(* The asterisks of products, function arguments, numbers and comments are not markers, also with inline code between
   them. Emphasized text can start and end with its own brackets: *)
VerificationTest[
    formatted /@ {
        "Use a*b, `foo` and f(*args, **kwargs)",
        "Use **kwargs, `foo` and f(**opts)",
        "1.5*^3 + `foo` + 2*^4",
        "(* one *) `foo` (* two *)",
        "[a *] + [b* c]",
        "*(see `foo`)*"
    },
    {
        { "Use a*b, ", codeTemplateCell[ "foo" ], " and f(*args, **kwargs)" },
        { "Use **kwargs, ", codeTemplateCell[ "foo" ], " and f(**opts)" },
        { "1.5*^3 + ", codeTemplateCell[ "foo" ], " + 2*^4" },
        { "(* one *) ", codeTemplateCell[ "foo" ], " (* two *)" },
        { "[a *] + [b* c]" },
        {
            StyleBox[ "(see ", FontSlant -> Italic ],
            Append[ codeTemplateCell[ "foo" ], FontSlant -> Italic ],
            StyleBox[ ")", FontSlant -> Italic ]
        }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Emphasis-Not-Next-To-Outer-Brackets-GH#764"
]

(* An asterisk between a letter or digit and punctuation, code or math doesn't start italic text, but it can end it: *)
VerificationTest[
    formatted /@ { "A C*-algebra is a W*-algebra", "Let x*, `foo` and z* be", "2*`foo` + 3*`bar`", "*see `foo`*, *this*" },
    {
        { "A C*-algebra is a W*-algebra" },
        { "Let x*, ", codeTemplateCell[ "foo" ], " and z* be" },
        { "2*", codeTemplateCell[ "foo" ], " + 3*", codeTemplateCell[ "bar" ] },
        {
            StyleBox[ "see ", FontSlant -> Italic ],
            Append[ codeTemplateCell[ "foo" ], FontSlant -> Italic ],
            ", ",
            StyleBox[ "this", FontSlant -> Italic ]
        }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Emphasis-Not-Between-Letter-And-Punctuation-GH#764"
]

(* Adjacent emphasis spans stay separate: *)
VerificationTest[
    formatted /@ {
        "**bold** *italic*",
        "**bold**_italic_",
        "**a** **b**",
        "a **b** c **d** e",
        "***a*** and ***b***",
        "~~a~~~~b~~"
    },
    {
        { StyleBox[ "bold", FontWeight -> Bold ], " ", StyleBox[ "italic", FontSlant -> Italic ] },
        { StyleBox[ "bold", FontWeight -> Bold ], StyleBox[ "italic", FontSlant -> Italic ] },
        { StyleBox[ "a", FontWeight -> Bold ], " ", StyleBox[ "b", FontWeight -> Bold ] },
        { "a ", StyleBox[ "b", FontWeight -> Bold ], " c ", StyleBox[ "d", FontWeight -> Bold ], " e" },
        {
            StyleBox[ "a", OrderlessPatternSequence[ FontWeight -> Bold, FontSlant -> Italic ] ],
            " and ",
            StyleBox[ "b", OrderlessPatternSequence[ FontWeight -> Bold, FontSlant -> Italic ] ]
        },
        {
            StyleBox[ "a", FontVariations -> { "StrikeThrough" -> True } ],
            StyleBox[ "b", FontVariations -> { "StrikeThrough" -> True } ]
        }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Emphasis-Adjacent"
]

(* Non-ASCII text in emphasis and inline code: *)
VerificationTest[
    formatted[ "Unicode **\[EAcute]t\[EAcute]** and *\:65e5\:672c* and `\[Alpha]` and **\:2764**" ],
    {
        "Unicode ",
        StyleBox[ "\[EAcute]t\[EAcute]", FontWeight -> Bold ],
        " and ",
        StyleBox[ "\:65e5\:672c", FontSlant -> Italic ],
        " and ",
        codeTemplateCell[ "\[Alpha]" ],
        " and ",
        StyleBox[ "\:2764", FontWeight -> Bold ]
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Emphasis-Unicode"
]

(* Emphasis is applied at any position in a long line: *)
VerificationTest[
    formatted[ "Very long " <> StringRepeat[ "word ", 200 ] <> "**bold** end" ],
    { "Very long " <> StringRepeat[ "word ", 200 ], StyleBox[ "bold", FontWeight -> Bold ], " end" },
    SameTest -> MatchQ,
    TestID   -> "Inline-Emphasis-Long-Line"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Emphasis Containing Links and Code*)

(* Emphasis around a web link wraps the ButtonBox in a StyleBox: *)
VerificationTest[
    {
        formatted[ "*[link](https://example.com)*" ],
        formatted[ "**[ex](https://example.com)**" ]
    },
    {
        { StyleBox[ hyperlinkButton[ "link", "https://example.com" ], FontSlant -> Italic ] },
        { StyleBox[ hyperlinkButton[ "ex", "https://example.com" ], FontWeight -> Bold ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Emphasis-Around-Hyperlink"
]

(* Emphasis around a documentation link is dropped and only the link is shown (styleBox has a special case for
   TextRefLink cells): *)
VerificationTest[
    formatted[ "**[Plot](paclet:ref/Plot)**" ],
    { refLinkCell[ "Plot" ] },
    SameTest -> MatchQ,
    TestID   -> "Inline-Emphasis-Around-Ref-Link-Dropped"
]

(* In list items the whole item text goes through formatTextString, so emphasis around inline code is applied to the
   code cell: options are appended to the Cell. A documentation link drops the emphasis: *)
VerificationTest[
    bulletItemContent /@ { "- **`foo bar`**", "- *`foo`*", "- **`Plot[x]`**", "- **`Plot`**" },
    {
        {
            Cell[
                BoxData @ TemplateBox[ { Cell[ "foo bar", Background -> None ] }, "ChatCodeInlineTemplate" ],
                "ChatCodeActive",
                FontWeight -> Bold
            ]
        },
        { Append[ codeTemplateCell[ "foo" ], FontSlant -> Italic ] },
        { inlineWLCell[ RowBox @ { "Plot", "[", "x", "]" }, FontWeight -> Bold ] },
        { refLinkCell[ "Plot" ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Emphasis-Around-Inline-Code-In-List-Item"
]

(* The streaming display does not parse the code, but keeps the emphasis: *)
VerificationTest[
    bulletItemContent[ "- **`Plot[x]`**", "Streaming" ],
    { inlineWLCell[ "Plot[x]", FontWeight -> Bold ] },
    SameTest -> MatchQ,
    TestID   -> "Inline-Emphasis-Around-Inline-Code-In-List-Item-Streaming"
]

(* Text with inline code or links in it has the emphasis in each of its pieces, also in a documentation link: *)
VerificationTest[
    formatted /@ {
        "Use **the `main` branch** now",
        "*`foo`* and **see [the page](https://example.com) here**",
        "~~Old `Plot` name~~"
    },
    {
        {
            "Use ",
            StyleBox[ "the ", FontWeight -> Bold ],
            Append[ codeTemplateCell[ "main" ], FontWeight -> Bold ],
            StyleBox[ " branch", FontWeight -> Bold ],
            " now"
        },
        {
            Append[ codeTemplateCell[ "foo" ], FontSlant -> Italic ],
            " and ",
            StyleBox[ "see ", FontWeight -> Bold ],
            StyleBox[ hyperlinkButton[ "the page", "https://example.com" ], FontWeight -> Bold ],
            StyleBox[ " here", FontWeight -> Bold ]
        },
        {
            StyleBox[ "Old ", FontVariations -> { "StrikeThrough" -> True } ],
            Append[ refLinkCell[ "Plot" ], FontVariations -> { "StrikeThrough" -> True } ],
            StyleBox[ " name", FontVariations -> { "StrikeThrough" -> True } ]
        }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Emphasis-Around-Code-And-Links-GH#764"
]

(* The same in a list item, a heading, a block quote and a table cell: *)
VerificationTest[
    FirstCase[
        formatted @ StringReplace[ #, "text" -> "**the `main` branch**" ],
        TextData @ { ___, pieces: Repeated[ _, { 3 } ] } :> { pieces },
        $Failed,
        Infinity
    ] & /@ { "- text", "## text", "> text", "| a |\n|---|\n| text |" },
    ConstantArray[
        {
            StyleBox[ "the ", FontWeight -> Bold ],
            Append[ codeTemplateCell[ "main" ], FontWeight -> Bold ],
            StyleBox[ " branch", FontWeight -> Bold ]
        },
        4
    ],
    SameTest -> MatchQ,
    TestID   -> "Inline-Emphasis-Around-Code-In-Blocks-GH#764"
]

(* Asterisks in inline code are not markers, whether the code is in emphasized text or not: *)
VerificationTest[
    formatted /@ { "**the `a**b` operator**", "Use `**kwargs` and `**`", "Use `2 ** 3` or 2 ** 3" },
    {
        {
            StyleBox[ "the ", FontWeight -> Bold ],
            Append[ codeTemplateCell[ "a**b" ], FontWeight -> Bold ],
            StyleBox[ " operator", FontWeight -> Bold ]
        },
        { "Use ", codeTemplateCell[ "**kwargs" ], " and ", codeTemplateCell[ "**" ] },
        { "Use ", codeTemplateCell[ "2 ** 3" ], " or 2 ** 3" }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Emphasis-Asterisks-In-Code-GH#764"
]

(* The same in code with double backticks, and in a name with context marks: *)
VerificationTest[
    formatted /@ { "*use ``a*b`` here*", "Use **`Developer`ToPackedArray`**, then `foo` and **more**" },
    {
        {
            StyleBox[ "use ", FontSlant -> Italic ],
            Append[ codeTemplateCell[ "a*b" ], FontSlant -> Italic ],
            StyleBox[ " here", FontSlant -> Italic ]
        },
        {
            "Use ",
            Cell[ __, FontWeight -> Bold ],
            ", then ",
            codeTemplateCell[ "foo" ],
            " and ",
            StyleBox[ "more", FontWeight -> Bold ]
        }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Emphasis-Around-Whole-Code-Spans-GH#764"
]

(* Emphasis that isn't closed yet doesn't change the inline code after its marker: *)
VerificationTest[
    formatted[ #, "Streaming" ] & /@ { "Use **the `main` bra", "Use **the `main` branch*" },
    {
        { "Use **the ", codeTemplateCell[ "main" ], " bra" },
        { "Use **the ", codeTemplateCell[ "main" ], " branch*" }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Emphasis-Around-Code-Streaming-Unterminated-GH#764"
]

(* Emphasis, inline code and links give the same output while streaming as when finished: *)
VerificationTest[
    With[ { md = "Use `Plot` (see [docs](https://example.com)) and **bold**, *it*, ~~old~~ and `x`." },
        { formatted @ md, formatted[ md, "Streaming" ] }
    ],
    ConstantArray[
        {
            "Use ",
            refLinkCell[ "Plot" ],
            " (see ",
            hyperlinkButton[ "docs", "https://example.com" ],
            ") and ",
            StyleBox[ "bold", FontWeight -> Bold ],
            ", ",
            StyleBox[ "it", FontSlant -> Italic ],
            ", ",
            StyleBox[ "old", FontVariations -> { "StrikeThrough" -> True } ],
            " and ",
            codeTemplateCell[ "x" ],
            "."
        },
        2
    ],
    SameTest -> MatchQ,
    TestID   -> "Inline-Emphasis-Streaming-Same-As-Finished"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*TeX Text Commands*)

(* \textit{...} and \textbf{...} are formatted like markdown emphasis: *)
VerificationTest[
    {
        formatted[ "\\textit{italic text} and \\textbf{bold text}" ],
        formatted[ "\\textit{multiple words here}" ]
    },
    {
        { StyleBox[ "italic text", FontSlant -> Italic ], " and ", StyleBox[ "bold text", FontWeight -> Bold ] },
        { StyleBox[ "multiple words here", FontSlant -> Italic ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-TeX-Text-Commands"
]

(* Unlike markdown emphasis, the TeX commands can span a line break. They can be nested inside markdown emphasis (and
   the other way around), and adjacent commands stay separate: *)
VerificationTest[
    {
        formatted[ "\\textit{line\nbreak}" ],
        formatted[ "**\\textit{a}**" ],
        formatted[ "*\\textbf{a}*" ],
        formatted[ "\\textit{**bold**}" ],
        formatted[ "\\textbf{a}\\textbf{b}" ]
    },
    {
        { StyleBox[ "line\nbreak", FontSlant -> Italic ] },
        { StyleBox[ "a", OrderlessPatternSequence[ FontWeight -> Bold, FontSlant -> Italic ] ] },
        { StyleBox[ "a", OrderlessPatternSequence[ FontWeight -> Bold, FontSlant -> Italic ] ] },
        { StyleBox[ "bold", OrderlessPatternSequence[ FontWeight -> Bold, FontSlant -> Italic ] ] },
        { StyleBox[ "a", FontWeight -> Bold ], StyleBox[ "b", FontWeight -> Bold ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-TeX-Text-Commands-Line-Break-And-Nesting"
]

(* The commands are not formatted when the argument contains braces, is empty, or is not closed: *)
VerificationTest[
    formatted /@ { "\\textit{a{b}c}", "\\textit{unclosed", "\\textbf{x} \\textit{}" },
    { { "\\textit{a{b}c}" }, { "\\textit{unclosed" }, { StyleBox[ "x", FontWeight -> Bold ], " \\textit{}" } },
    SameTest -> MatchQ,
    TestID   -> "Inline-TeX-Text-Commands-Not-Formatted"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Inline Code*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*System Symbols*)

(* Inline code that is the name of a System symbol becomes a documentation link (see also Inline-Code-Ref-Link* and
   Markdown-Escaped-Dollar-In-Inline-Code in Formatting.wlt): *)
VerificationTest[
    formatted[ "Use `Plot`, `ListPlot3D`, and `$Version`." ],
    { "Use ", refLinkCell[ "Plot" ], ", ", refLinkCell[ "ListPlot3D" ], ", and ", refLinkCell[ "$Version" ], "." },
    SameTest -> MatchQ,
    TestID   -> "Inline-Code-System-Symbol"
]

(* A context-qualified System name keeps its context in the label, but links to the plain name: *)
VerificationTest[
    formatted[ "Use `System`Plot` or ``System`Plot``" ],
    { "Use ", refLinkCell[ "System`Plot", "Plot" ], " or ", refLinkCell[ "System`Plot", "Plot" ] },
    SameTest -> MatchQ,
    TestID   -> "Inline-Code-Context-Qualified-System-Symbol"
]

(* Inline code at the start or end of the text, and next to punctuation: *)
VerificationTest[
    {
        formatted[ "`Plot`" ],
        formatted[ "`Plot` at start" ],
        formatted[ "end with `Plot`" ],
        formatted[ "(`Plot`)" ],
        formatted[ "`Plot`/`ListPlot`" ]
    },
    {
        { refLinkCell[ "Plot" ] },
        { refLinkCell[ "Plot" ], " at start" },
        { "end with ", refLinkCell[ "Plot" ] },
        { "(", refLinkCell[ "Plot" ], ")" },
        { refLinkCell[ "Plot" ], "/", refLinkCell[ "ListPlot" ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Code-System-Symbol-Positions"
]

(* A paragraph break after inline code is kept when other text comes between them. (Directly after the code, it
   currently collapses to a single line break, which is a known bug and not tested.) *)
VerificationTest[
    { formatted[ "Use `Plot`.\n\nNext" ], formatted[ "Use **bold**\n\nNext" ] },
    { { "Use ", refLinkCell[ "Plot" ], ".\n\nNext" }, { "Use ", StyleBox[ "bold", FontWeight -> Bold ], "\n\nNext" } },
    SameTest -> MatchQ,
    TestID   -> "Inline-Code-Paragraph-Break"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Other Code*)

(* Names that are not System symbols (including other contexts, Chatbook's own symbols, and names that don't exist)
   are shown as verbatim code: *)
VerificationTest[
    formatted[ "Use `" <> # <> "` here" ] & /@ {
        "Wolfram",
        "CreateChatNotebook",
        "MyFunction",
        "Developer`ToPackedArray",
        "Global`x"
    },
    {
        { "Use ", codeTemplateCell[ "Wolfram" ], " here" },
        { "Use ", codeTemplateCell[ "CreateChatNotebook" ], " here" },
        { "Use ", codeTemplateCell[ "MyFunction" ], " here" },
        { "Use ", codeTemplateCell[ "Developer`ToPackedArray" ], " here" },
        { "Use ", codeTemplateCell[ "Global`x" ], " here" }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Code-Not-System-Symbol"
]

(* All-lowercase code is verbatim code too, instead of being shown like a variable in math: *)
VerificationTest[
    formatted[ "Use `x`, `integrate`, and `\[Alpha]`" ],
    { "Use ", codeTemplateCell[ "x" ], ", ", codeTemplateCell[ "integrate" ], ", and ", codeTemplateCell[ "\[Alpha]" ] },
    SameTest -> MatchQ,
    TestID   -> "Inline-Code-Lowercase"
]

(* Code with other characters (including underscores and spaces) is verbatim code. Markdown markers inside inline code
   are not formatted: *)
VerificationTest[
    formatted[ "Use `" <> # <> "` here" ] & /@ {
        "foo_bar",
        "foo bar",
        "INTEGRATE",
        "x -> 1",
        "f[x_] := x^2",
        "a*b*c",
        "x_y_z",
        "#",
        "Plot@x"
    },
    {
        { "Use ", codeTemplateCell[ "foo_bar" ], " here" },
        { "Use ", codeTemplateCell[ "foo bar" ], " here" },
        { "Use ", codeTemplateCell[ "INTEGRATE" ], " here" },
        { "Use ", codeTemplateCell[ "x -> 1" ], " here" },
        { "Use ", codeTemplateCell[ "f[x_] := x^2" ], " here" },
        { "Use ", codeTemplateCell[ "a*b*c" ], " here" },
        { "Use ", codeTemplateCell[ "x_y_z" ], " here" },
        { "Use ", codeTemplateCell[ "#" ], " here" },
        { "Use ", codeTemplateCell[ "Plot@x" ], " here" }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Code-Verbatim"
]

(* Code with "*" is never a System symbol, even though NameQ treats "*" as a wildcard (nameQ excludes it): *)
VerificationTest[
    formatted[ "Use `Plot*`, `P*`, `*` and `**` here" ],
    {
        "Use ",
        codeTemplateCell[ "Plot*" ],
        ", ",
        codeTemplateCell[ "P*" ],
        ", ",
        codeTemplateCell[ "*" ],
        " and ",
        codeTemplateCell[ "**" ],
        " here"
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Code-Wildcard-Names"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Wolfram Language Code*)

(* Code that starts with a System symbol and either ends with a bracketed argument list or continues with a rule is
   parsed with the front end and shown as syntax-colored input: *)
VerificationTest[
    formatted[ "Use `Plot[x, {x, 0, 1}]`, `Rule -> 1` and `Rule :> 1` here" ],
    {
        "Use ",
        inlineWLCell @ RowBox @ {
            "Plot",
            "[",
            RowBox @ { "x", ",", RowBox @ { "{", RowBox @ { "x", ",", "0", ",", "1" }, "}" } },
            "]"
        },
        ", ",
        inlineWLCell @ RowBox @ { "Rule", "->", "1" },
        " and ",
        inlineWLCell @ RowBox @ { "Rule", ":>", "1" },
        " here"
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Code-WL"
]

(* While streaming, the code is not parsed: *)
VerificationTest[
    formatted[ "Use `Plot[x, {x, 0, 1}]`, `Rule -> 1` and `Rule :> 1` here", "Streaming" ],
    {
        "Use ",
        inlineWLCell[ "Plot[x, {x, 0, 1}]" ],
        ", ",
        inlineWLCell[ "Rule -> 1" ],
        " and ",
        inlineWLCell[ "Rule :> 1" ],
        " here"
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Code-WL-Streaming"
]

(* Whitespace around a rule operator is optional, but the argument list must follow the name directly: *)
VerificationTest[
    formatted[ "Use `Rule->1` and `Plot [x]` here" ],
    { "Use ", inlineWLCell @ RowBox @ { "Rule", "->", "1" }, " and ", codeTemplateCell[ "Plot [x]" ], " here" },
    SameTest -> MatchQ,
    TestID   -> "Inline-Code-WL-Spacing"
]

(* Inline code that is a quoted string is shown as a WL string: *)
VerificationTest[
    { formatted[ "Use `\"a string\"` here" ], formatted[ "Use `\"a string\"` here", "Streaming" ] },
    ConstantArray[ { "Use ", inlineWLCell[ "\"a string\"" ], " here" }, 2 ],
    SameTest -> MatchQ,
    TestID   -> "Inline-Code-WL-String-Literal"
]

(* Inline code that contains \[FreeformPrompt] is WL code. A leading \[FreeformPrompt] is kept as a plain character,
   one anywhere else is replaced by the small colored \[FreeformPrompt] box: *)
VerificationTest[
    {
        formatted[ "Use `\[FreeformPrompt] population` here" ],
        formatted[ "Use `x \[FreeformPrompt] y` here" ],
        formatted[ "Use `\[FreeformPrompt]` here" ]
    },
    {
        { "Use ", inlineWLCell @ RowBox @ { "\[FreeformPrompt]", " ", "population" }, " here" },
        {
            "Use ",
            inlineWLCell @ RowBox @ {
                "x",
                " ",
                StyleBox[ "\[FreeformPrompt]", OrderlessPatternSequence[ FontColor -> _, FontSize -> 9 ] ],
                " ",
                "y"
            },
            " here"
        },
        { "Use ", inlineWLCell[ "\[FreeformPrompt]" ], " here" }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Code-FreeformPrompt"
]

(* While streaming, the code is not parsed, so a \[FreeformPrompt] that is not leading stays a plain character: *)
VerificationTest[
    {
        formatted[ "Use `\[FreeformPrompt] population` here", "Streaming" ],
        formatted[ "Use `x \[FreeformPrompt] y` here", "Streaming" ]
    },
    {
        { "Use ", inlineWLCell[ "\[FreeformPrompt] population" ], " here" },
        { "Use ", inlineWLCell[ "x \[FreeformPrompt] y" ], " here" }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Code-FreeformPrompt-Streaming"
]

(* ResourceFunction code is shown with the resource function box. Only the streaming display is tested here, since
   the finished display looks up the resource (network access): *)
VerificationTest[
    formatted[ "Use `ResourceFunction[\"Foo\"]` here", "Streaming" ],
    {
        "Use ",
        inlineWLCell[ b_ /; resourceFunctionBoxesQ[ b, "Foo" ] ],
        " here"
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Code-ResourceFunction-Streaming"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Backticks*)

(* Double backticks allow a backtick inside the code: *)
VerificationTest[
    {
        formatted[ "Use ``a`b`` here" ],
        formatted[ "Use ``x`` here" ],
        formatted[ "Use ``Plot`` here" ]
    },
    {
        { "Use ", codeTemplateCell[ "a`b" ], " here" },
        { "Use ", codeTemplateCell[ "x" ], " here" },
        { "Use ", refLinkCell[ "Plot" ], " here" }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Code-Double-Backticks"
]

(* Single backticks around a context name or a fully qualified symbol name include the context marks (the
   inlineSyntaxQ rule): *)
VerificationTest[
    formatted[ "Use `" <> # <> "` here" ] & /@ { "Wolfram`Chatbook`", "Global`", "Wolfram`Chatbook`FormatChatOutput" },
    {
        { "Use ", codeTemplateCell[ "Wolfram`Chatbook`" ], " here" },
        { "Use ", codeTemplateCell[ "Global`" ], " here" },
        { "Use ", codeTemplateCell[ "Wolfram`Chatbook`FormatChatOutput" ], " here" }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Code-Context-Names"
]

(* Triple backticks on a single line are inline code (autoCorrect rewrites them to double backticks): *)
VerificationTest[
    { formatted[ "Use ```inline triple``` here" ], formatted[ "Use ```Plot``` here" ] },
    { { "Use ", codeTemplateCell[ "inline triple" ], " here" }, { "Use ", refLinkCell[ "Plot" ], " here" } },
    SameTest -> MatchQ,
    TestID   -> "Inline-Code-Triple-Backticks-Single-Line"
]

(* Unlike CommonMark, an escaped backtick inside single backticks is part of the code: *)
VerificationTest[
    formatted[ "Use `a\\`b` and `\\$x` here" ],
    { "Use ", codeTemplateCell[ "a`b" ], " and ", codeTemplateCell[ "$x" ], " here" },
    SameTest -> MatchQ,
    TestID   -> "Inline-Code-Escaped-Backtick"
]

(* Backticks that are not closed on the same line, and empty backticks, are shown as is: *)
VerificationTest[
    formatted /@ { "Use `unclosed here", "Use `multi\nline` here", "Use `` here", "Use ``co" },
    { { "Use `unclosed here" }, { "Use `multi\nline` here" }, { "Use `` here" }, { "Use ``co" } },
    SameTest -> MatchQ,
    TestID   -> "Inline-Code-Not-Code"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Wolfram Language Responses*)

(* A text fragment that is entirely WL code (by the same test as inline code) is shown as syntax-colored input
   without needing backticks: *)
VerificationTest[
    formatted /@ { "Plot[x, {x, 0, 1}]", "Print[\"hello\"]", "Pi -> 3.14" },
    {
        {
            inlineWLCell @ RowBox @ {
                "Plot",
                "[",
                RowBox @ { "x", ",", RowBox @ { "{", RowBox @ { "x", ",", "0", ",", "1" }, "}" } },
                "]"
            }
        },
        { inlineWLCell @ RowBox @ { "Print", "[", "\"hello\"", "]" } },
        { inlineWLCell @ RowBox @ { "Pi", "->", "3.14" } }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-WL-Response"
]

VerificationTest[
    formatted[ #, "Streaming" ] & /@ { "Plot[x, {x, 0, 1}]", "Print[\"hello\"]", "Pi -> 3.14" },
    {
        { inlineWLCell[ "Plot[x, {x, 0, 1}]" ] },
        { inlineWLCell[ "Print[\"hello\"]" ] },
        { inlineWLCell[ "Pi -> 3.14" ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-WL-Response-Streaming"
]

(* Text that only starts with WL code, a bare System name, or code that doesn't start with a System symbol stays
   text. A quoted string is WL code only in backticks: *)
VerificationTest[
    formatted /@ { "Plot", "Plot[x] + 1", "Plot[x]\nmore", "x -> 1", "Plot[x, {x, 0, 1}] and more", "\"a string\"" },
    {
        { "Plot" },
        { "Plot[x] + 1" },
        { "Plot[x]\nmore" },
        { "x -> 1" },
        { "Plot[x, {x, 0, 1}] and more" },
        { "\"a string\"" }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-WL-Response-Not-Code"
]

(* A response that starts with \[FreeformPrompt] is WL code too: *)
VerificationTest[
    formatted[ "\[FreeformPrompt] population of France" ],
    { inlineWLCell @ RowBox @ { "\[FreeformPrompt]", " ", "population", " ", "of", " ", "France" } },
    SameTest -> MatchQ,
    TestID   -> "Inline-WL-Response-FreeformPrompt"
]

(* The same applies to the text of a list item or heading, and to emphasized text: *)
VerificationTest[
    {
        bulletItemContent[ "- Plot[x, {x, 0, 1}]" ],
        innerTextData[ "## Plot[x]" ],
        formatted[ "**Plot[x]**" ]
    },
    {
        {
            inlineWLCell @ RowBox @ {
                "Plot",
                "[",
                RowBox @ { "x", ",", RowBox @ { "{", RowBox @ { "x", ",", "0", ",", "1" }, "}" } },
                "]"
            }
        },
        { "InlineSection", { inlineWLCell @ RowBox @ { "Plot", "[", "x", "]" } } },
        { inlineWLCell[ RowBox @ { "Plot", "[", "x", "]" }, FontWeight -> Bold ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-WL-Response-In-Blocks"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Hyperlinks*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Web Links*)

(* Links to anything other than a paclet: URI become a ButtonBox with the "Hyperlink" style. The URL is used as is: *)
VerificationTest[
    formatted /@ {
        "See [Example](https://example.com) now",
        "See [Example](http://example.com/a?b=c&d=e#frag) now",
        "Link: [ex](www.example.com)",
        "Link: [ex](mailto:a@b.com)",
        "Link: [ex](#anchor)",
        "Link: [ex](/relative/path)"
    },
    {
        { "See ", hyperlinkButton[ "Example", "https://example.com" ], " now" },
        { "See ", hyperlinkButton[ "Example", "http://example.com/a?b=c&d=e#frag" ], " now" },
        { "Link: ", hyperlinkButton[ "ex", "www.example.com" ] },
        { "Link: ", hyperlinkButton[ "ex", "mailto:a@b.com" ] },
        { "Link: ", hyperlinkButton[ "ex", "#anchor" ] },
        { "Link: ", hyperlinkButton[ "ex", "/relative/path" ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Hyperlink-URL"
]

(* Several links, links next to punctuation, and links directly followed by text: *)
VerificationTest[
    formatted /@ {
        "See [one](https://a.com) and [two](https://b.com).",
        "See ([docs](https://example.com)).",
        "[link](https://example.com)text"
    },
    {
        { "See ", hyperlinkButton[ "one", "https://a.com" ], " and ", hyperlinkButton[ "two", "https://b.com" ], "." },
        { "See (", hyperlinkButton[ "docs", "https://example.com" ], ")." },
        { hyperlinkButton[ "link", "https://example.com" ], "text" }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Hyperlink-Multiple-And-Punctuation"
]

(* Emphasis in the label is formatted inside the button: *)
VerificationTest[
    formatted /@ { "See [*it*](https://example.com) now", "[**bold label**](https://example.com)" },
    {
        { "See ", hyperlinkButton[ StyleBox[ "it", FontSlant -> Italic ], "https://example.com" ], " now" },
        { hyperlinkButton[ StyleBox[ "bold label", FontWeight -> Bold ], "https://example.com" ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Hyperlink-Formatted-Label"
]

(* A label that's only partly formatted keeps its link and its styles, also in list items, where math is part of the
   label too: *)
VerificationTest[
    {
        formatted[ "See [**Plot** documentation](https://example.com) now" ],
        bulletItemContent[ "- [**Plot** documentation](https://example.com)" ],
        bulletItemContent[ "- [the $x^2$ term](https://example.com)" ],
        formatted[ "[**the _Plot_ function**](https://example.com)" ]
    },
    {
        {
            "See ",
            hyperlinkButton[ RowBox @ { StyleBox[ "Plot", FontWeight -> Bold ], " documentation" }, "https://example.com" ],
            " now"
        },
        { hyperlinkButton[ RowBox @ { StyleBox[ "Plot", FontWeight -> Bold ], " documentation" }, "https://example.com" ] },
        { hyperlinkButton[ RowBox @ { "the ", Cell[ BoxData[ _FormBox ] ], " term" }, "https://example.com" ] },
        {
            hyperlinkButton[
                RowBox @ {
                    StyleBox[ "the ", FontWeight -> Bold ],
                    StyleBox[ "Plot", OrderlessPatternSequence[ FontWeight -> Bold, FontSlant -> Italic ] ],
                    StyleBox[ " function", FontWeight -> Bold ]
                },
                "https://example.com"
            ]
        }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Hyperlink-Partly-Formatted-Label-GH#2096"
]

(* Labels can contain brackets: *)
VerificationTest[
    formatted /@ { "See [a [bracketed] label](https://example.com) now", "See [f[x]](https://example.com) now" },
    {
        { "See ", hyperlinkButton[ "a [bracketed] label", "https://example.com" ], " now" },
        { "See ", hyperlinkButton[ "f[x]", "https://example.com" ], " now" }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Hyperlink-Bracketed-Label"
]

(* Brackets before a link are not in its label: *)
VerificationTest[
    formatted[ "For x in [0, 1], see [f[[1]]](https://example.com)" ],
    { "For x in [0, 1], see ", hyperlinkButton[ "f[[1]]", "https://example.com" ] },
    SameTest -> MatchQ,
    TestID   -> "Inline-Hyperlink-Brackets-Before-GH#764"
]

(* Escapes are removed from the label and the URL: *)
VerificationTest[
    formatted /@ { "[a\\_b](https://example.com)", "[x](https://example.com/a\\_b)" },
    {
        { hyperlinkButton[ "a_b", "https://example.com" ] },
        { hyperlinkButton[ "x", "https://example.com/a_b" ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Hyperlink-Escaped-Characters"
]

(* Underscores in a URL are not emphasis, in links or bare URLs: *)
VerificationTest[
    {
        formatted[ "Visit [docs](https://example.com/some_page_name) for _details_" ],
        formatted[ "See https://example.com/some_page_name here" ]
    },
    {
        {
            "Visit ",
            hyperlinkButton[ "docs", "https://example.com/some_page_name" ],
            " for ",
            StyleBox[ "details", FontSlant -> Italic ]
        },
        { "See https://example.com/some_page_name here" }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Hyperlink-Underscores-In-URL"
]

(* Bare URLs are not turned into links: *)
VerificationTest[
    formatted[ "See https://example.com now" ],
    { "See https://example.com now" },
    SameTest -> MatchQ,
    TestID   -> "Inline-Hyperlink-Bare-URL"
]

(* Not links: an empty URL, a space between label and URL, and an unterminated link (e.g. while streaming): *)
VerificationTest[
    {
        formatted[ "See [label]() now" ],
        formatted[ "See [label] (https://example.com) now" ],
        formatted[ "See [link](https://exa", "Streaming" ],
        formatted[ "See [link](paclet:ref/Pl", "Streaming" ]
    },
    {
        { "See [label]() now" },
        { "See [label] (https://example.com) now" },
        { "See [link](https://exa" },
        { "See [link](paclet:ref/Pl" }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Hyperlink-Not-Links"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Documentation Links*)

(* Links to paclet: URIs become TextRefLink templates with the corresponding reference.wolfram.com URL: *)
VerificationTest[
    formatted /@ {
        "See [Plot](paclet:ref/Plot) now",
        "See [the guide](paclet:guide/ListManipulation) now",
        "Link: [ex](paclet:Wolfram/Chatbook/ref/CreateChatNotebook)"
    },
    {
        { "See ", refLinkCell[ "Plot" ], " now" },
        {
            "See ",
            Cell @ BoxData @ TemplateBox[
                {
                    "the guide",
                    "paclet:guide/ListManipulation",
                    "https://reference.wolfram.com/language/guide/ListManipulation.html"
                },
                "TextRefLink"
            ],
            " now"
        },
        {
            "Link: ",
            Cell @ BoxData @ TemplateBox[
                {
                    "ex",
                    "paclet:Wolfram/Chatbook/ref/CreateChatNotebook",
                    "https://reference.wolfram.com/language/Wolfram/Chatbook/ref/CreateChatNotebook.html"
                },
                "TextRefLink"
            ]
        }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Hyperlink-Paclet"
]

(* Whitespace and backticks around the label are trimmed. This also happens in list items, where the label is not
   rewritten first: *)
VerificationTest[
    {
        formatted[ "See [ Plot ](paclet:ref/Plot) now" ],
        formatted[ "See [`Plot`](paclet:ref/Plot) now" ],
        bulletItemContent[ "- [`Plot`](paclet:ref/Plot)" ],
        bulletItemContent[ "- [`code`](paclet:ref/Plot)" ]
    },
    {
        { "See ", refLinkCell[ "Plot" ], " now" },
        { "See ", refLinkCell[ "Plot" ], " now" },
        { refLinkCell[ "Plot" ] },
        { refLinkCell[ "code", "Plot" ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Hyperlink-Paclet-Label-Trimmed"
]

(* Escaped backticks in the label are literal characters, so they are kept: *)
VerificationTest[
    formatted[ "See [\\`Plot\\`](paclet:ref/Plot) now" ],
    { "See ", refLinkCell[ "`Plot`", "Plot" ], " now" },
    SameTest -> MatchQ,
    TestID   -> "Inline-Hyperlink-Paclet-Escaped-Backticks"
]

(* Text directly after a documentation link is not part of it: *)
VerificationTest[
    formatted /@ { "[Plot](paclet:ref/Plot)[x]", "See [Plot](paclet:ref/Plot), [ListPlot](paclet:ref/ListPlot)." },
    {
        { refLinkCell[ "Plot" ], "[x]" },
        { "See ", refLinkCell[ "Plot" ], ", ", refLinkCell[ "ListPlot" ], "." }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Hyperlink-Paclet-Adjacent-Text"
]

(* A fragment (e.g. a snippet URI) stays in the paclet: URI, which the documentation center resolves, and comes after
   ".html" in the web URL: *)
VerificationTest[
    formatted /@ {
        "See [Table](paclet:ref/Table#23775) now",
        "See [speed](paclet:ref/entity/TaxonomicSpecies#0a1b2c) now"
    },
    {
        {
            "See ",
            Cell @ BoxData @ TemplateBox[
                {
                    "Table",
                    "paclet:ref/Table#23775",
                    "https://reference.wolfram.com/language/ref/Table.html#23775"
                },
                "TextRefLink"
            ],
            " now"
        },
        {
            "See ",
            Cell @ BoxData @ TemplateBox[
                {
                    "speed",
                    "paclet:ref/entity/TaxonomicSpecies#0a1b2c",
                    "https://reference.wolfram.com/language/ref/entity/TaxonomicSpecies.html#0a1b2c"
                },
                "TextRefLink"
            ],
            " now"
        }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Hyperlink-Paclet-Fragment"
]

VerificationTest[
    MarkdownRoundTrip[ "See [Table](paclet:ref/Table#23775) now" ],
    "See [Table](paclet:ref/Table#23775) now",
    SameTest -> MatchQ,
    TestID   -> "Inline-RoundTrip-Paclet-Fragment"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Expression Links*)

(* Links to expression URIs become TextExpressionLink templates. A URI from another kernel session (e.g. one in a
   documentation page) has no expression to link to, so only its label is shown. It used to give a failure that went to
   the enclosing catchTop, which ended the chat: *)
VerificationTest[
    {
        formatted[ "See " <> StringDelete[ MakeExpressionURI[ "data", Range[ 3 ] ], StartOfString ~~ "!" ] <> " now" ],
        NormalizeTextData @ Wolfram`Chatbook`Common`catchTop @ FormatMarkdown[
            "See [plot](attachment://content-zzzzz) now",
            "Finished"
        ]
    },
    {
        {
            "See ",
            Cell[ BoxData @ TemplateBox[ { "\"data\"", _String }, "TextExpressionLink" ], Background -> None ],
            " now"
        },
        { "See plot now" }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Hyperlink-Expression-URI"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Links With Code Labels*)

(* A label that is entirely in backticks has the backticks removed before the link is formatted, so it renders as an
   ordinary link (web URL) or documentation link (paclet: URI): *)
VerificationTest[
    formatted /@ {
        "See [`code`](https://example.com) now",
        "See [`Plot`](https://example.com) now",
        "See [`Plot`](paclet:ref/Plot) now"
    },
    {
        { "See ", hyperlinkButton[ "code", "https://example.com" ], " now" },
        { "See ", hyperlinkButton[ "Plot", "https://example.com" ], " now" },
        { "See ", refLinkCell[ "Plot" ], " now" }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Link-Backticked-Label"
]

(* That rewrite only happens at the paragraph level, and only removes one backtick on each side. Otherwise, the label is
   shown in the code style, not in the cell of other inline code, since a click on a cell doesn't open the link: *)
VerificationTest[
    {
        bulletItemContent[ "- [`code`](https://example.com)" ],
        bulletItemContent[ "- [`foo bar`](https://example.com)" ],
        formatted[ "See [``code``](https://example.com) now" ],
        MarkdownRoundTrip[ "See [``code``](https://example.com) now" ]
    },
    {
        { hyperlinkButton[ codeLabel[ "code" ], "https://example.com" ] },
        { hyperlinkButton[ codeLabel[ "foo bar" ], "https://example.com" ] },
        { "See ", hyperlinkButton[ codeLabel[ "code" ], "https://example.com" ], " now" },
        "See [``code``](https://example.com) now"
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Link-Code-Label"
]

(* The same goes for WL code, which is code without backticks too, and for the name of a System symbol, which would be a
   documentation link of its own: *)
VerificationTest[
    {
        formatted[ "See [Plot[x]](https://example.com) now" ],
        formatted[ "See [`PlotRange -> All`](https://example.com) now" ],
        formatted[ "See [``Plot``](https://example.com) now" ],
        bulletItemContent[ "- [`Plot[x]`](https://example.com)" ],
        bulletItemContent[ "- [`Plot`](https://example.com)" ],
        bulletItemContent[ "- [**`Plot[x]`**](https://example.com)" ],
        bulletItemContent[ "- [**`Plot[x]`** docs](https://example.com)" ]
    },
    {
        { "See ", hyperlinkButton[ codeLabel[ "Plot[x]" ], "https://example.com" ], " now" },
        { "See ", hyperlinkButton[ codeLabel[ "PlotRange -> All" ], "https://example.com" ], " now" },
        { "See ", hyperlinkButton[ codeLabel[ "Plot" ], "https://example.com" ], " now" },
        { hyperlinkButton[ codeLabel[ "Plot[x]" ], "https://example.com" ] },
        { hyperlinkButton[ codeLabel[ "Plot" ], "https://example.com" ] },
        { hyperlinkButton[ codeLabel[ "Plot[x]", FontWeight -> Bold ], "https://example.com" ] },
        {
            hyperlinkButton[
                RowBox @ { codeLabel[ "Plot[x]", FontWeight -> Bold ], " docs" },
                "https://example.com"
            ]
        }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Link-WL-Code-Label-GH#2145"
]

(* While streaming, inline code is cached, but the code in a label is not shared with the same code outside of it: *)
VerificationTest[
    bulletItemContent[ #, "Streaming" ] & /@ {
        "- `Plot[x]` or [`Plot[x]`](https://example.com)",
        "- [`Plot[y]`](https://example.com) or `Plot[y]`"
    },
    {
        { inlineWLCell[ "Plot[x]" ], " or ", hyperlinkButton[ codeLabel[ "Plot[x]" ], "https://example.com" ] },
        { hyperlinkButton[ codeLabel[ "Plot[y]" ], "https://example.com" ], " or ", inlineWLCell[ "Plot[y]" ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Link-WL-Code-Label-Streaming-GH#2145"
]

(* Code next to other text in a label becomes plain text, so the link is kept, and the name of a System symbol isn't a
   documentation link inside of it: *)
VerificationTest[
    formatted[ "According to the [``Plot`` documentation](https://example.com/Plot.html), its default is ``Automatic``" ],
    {
        "According to the ",
        hyperlinkButton[ "Plot documentation", "https://example.com/Plot.html" ],
        ", its default is ",
        refLinkCell[ "Automatic" ]
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Link-Mixed-Code-Label-GH#2096"
]

VerificationTest[
    formatted /@ {
        "See [the `Plot` page](https://example.com) now",
        "See [the `Plot`](https://example.com) now",
        "See [`Plot` and `ListPlot`](https://example.com) now",
        "See [`Plot` docs](paclet:ref/Plot) now",
        "See [`Plot` and `ListPlot`](paclet:ref/Plot) now"
    },
    {
        { "See ", hyperlinkButton[ "the Plot page", "https://example.com" ], " now" },
        { "See ", hyperlinkButton[ "the Plot", "https://example.com" ], " now" },
        { "See ", hyperlinkButton[ "Plot and ListPlot", "https://example.com" ], " now" },
        { "See ", refLinkCell[ "Plot docs", "Plot" ], " now" },
        { "See ", refLinkCell[ "Plot and ListPlot", "Plot" ], " now" }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Link-Mixed-Code-Label-Positions-GH#2096"
]

VerificationTest[
    bulletItemContent /@ {
        "- [`Plot` docs](https://example.com)",
        "- [`f[x]` docs](https://example.com)",
        "- [`Plot` docs](paclet:ref/Plot)"
    },
    {
        { hyperlinkButton[ "Plot docs", "https://example.com" ] },
        { hyperlinkButton[ "f[x] docs", "https://example.com" ] },
        { refLinkCell[ "Plot docs", "Plot" ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Link-Mixed-Code-Label-In-List-Item-GH#2096"
]

(* Letters can be right next to the code: *)
VerificationTest[
    formatted /@ {
        "See [\:4f7f\:7528`Plot`\:51fd\:6570](https://example.com) now",
        "See [the `Integer`s page](https://example.com) now"
    },
    {
        { "See ", hyperlinkButton[ "\:4f7f\:7528Plot\:51fd\:6570", "https://example.com" ], " now" },
        { "See ", hyperlinkButton[ "the Integers page", "https://example.com" ], " now" }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Link-Mixed-Code-Label-Next-To-Letters-GH#2096"
]

(* A context mark doesn't end the code, so only the first label is mixed: *)
VerificationTest[
    {
        formatted[ "See [the ``Developer`ToPackedArray`` page](https://example.com) now" ],
        formatted[ "See [``Developer`ToPackedArray``](https://example.com) now" ],
        formatted[ "See [`Developer`ToPackedArray`](https://example.com) now" ],
        bulletItemContent[ "- [Wolfram`Chatbook`FormatChatOutput](paclet:Wolfram/Chatbook/ref/FormatChatOutput)" ]
    },
    {
        { "See ", hyperlinkButton[ "the Developer`ToPackedArray page", "https://example.com" ], " now" },
        { "See ", hyperlinkButton[ codeLabel[ "Developer`ToPackedArray" ], "https://example.com" ], " now" },
        { "See ", hyperlinkButton[ "Developer`ToPackedArray", "https://example.com" ], " now" },
        { Cell @ BoxData @ TemplateBox[ { "Wolfram`Chatbook`FormatChatOutput", __ }, "TextRefLink" ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Link-Context-Name-Label-GH#2096"
]

(* Brackets with code in them that aren't a link are left alone, and so is a link inside of code: *)
VerificationTest[
    formatted /@ {
        "See [the `Plot` page] (or `ListPlot`)",
        "Write ``[the `x` page](url)`` here"
    },
    {
        { "See [the ", refLinkCell[ "Plot" ], " page] (or ", refLinkCell[ "ListPlot" ], ")" },
        { "Write ", codeTemplateCell[ "[the `x` page](url)" ], " here" }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Link-Mixed-Code-Label-Not-Links-GH#2096"
]

(* A link whose label is ResourceFunction code is shown as the resource function box, with or without backticks around
   the label. The URL is dropped. Only the streaming display is tested here, since the finished display looks up the
   resource (network access): *)
VerificationTest[
    formatted[ #, "Streaming" ] & /@ {
        "See [`ResourceFunction[\"Foo\"]`](https://example.com/Foo) now",
        "See [ResourceFunction[\"Foo\"]](https://example.com/Foo) now"
    },
    ConstantArray[
        {
            "See ",
            inlineWLCell[ b_ /; resourceFunctionBoxesQ[ b, "Foo" ] ],
            " now"
        },
        2
    ],
    SameTest -> MatchQ,
    TestID   -> "Inline-Link-ResourceFunction-Streaming"
]

(* The same in emphasized text and in a list item: *)
VerificationTest[
    Cases[ formatted[ #, "Streaming" ], Cell[ BoxData[ b_ ], "InlineWL", ___ ] :> b, Infinity ] & /@ {
        "See [ResourceFunction[\"Foo\"]](https://example.com/Foo) now",
        "**[`ResourceFunction[\"Foo\"]`](https://example.com/Foo)** now",
        "- See [`ResourceFunction[\"Foo\"]`](https://example.com/Foo) now"
    },
    { { b_ }, { b_ }, { b_ } } /; resourceFunctionBoxesQ[ b, "Foo" ],
    SameTest -> MatchQ,
    TestID   -> "Inline-Link-ResourceFunction-Emphasis-And-List-Item-GH#764"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*FreeformPrompt*)

(* A \[FreeformPrompt] character in text becomes a small colored link to the natural language input guide: *)
VerificationTest[
    formatted[ "Ask \[FreeformPrompt] here" ],
    {
        "Ask ",
        Cell @ BoxData @ TemplateBox[
            {
                StyleBox[ "\[FreeformPrompt]", OrderlessPatternSequence[ FontColor -> _, FontSize -> 9 ] ],
                "paclet:guide/KnowledgeRepresentationAndAccess#203374175"
            },
            "HyperlinkPaclet"
        ],
        " here"
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-FreeformPrompt-Text"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Inline Formatting in Blocks*)

(* All inline constructs are formatted in list items: *)
VerificationTest[
    bulletItemContent[ "- Use `Plot` and **bold** and *it* and [ex](https://example.com)" ],
    {
        "Use ",
        refLinkCell[ "Plot" ],
        " and ",
        StyleBox[ "bold", FontWeight -> Bold ],
        " and ",
        StyleBox[ "it", FontSlant -> Italic ],
        " and ",
        hyperlinkButton[ "ex", "https://example.com" ]
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-In-List-Item"
]

(* List item text skips the inline code rules of the first pass, so formatTextString's own inline code rules handle
   double backticks, context names and verbatim code there, with the same results as in paragraphs: *)
VerificationTest[
    bulletItemContent[ "- Use ``a`b`` and `Wolfram`Chatbook`` and `foo bar` and ~~old~~" ],
    {
        "Use ",
        codeTemplateCell[ "a`b" ],
        " and ",
        codeTemplateCell[ "Wolfram`Chatbook`" ],
        " and ",
        codeTemplateCell[ "foo bar" ],
        " and ",
        StyleBox[ "old", FontVariations -> { "StrikeThrough" -> True } ]
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-In-List-Item-Code"
]

(* ... in headings: *)
VerificationTest[
    {
        innerTextData[ "## Using `Plot` with **bold**" ],
        innerTextData[ "## [Link](https://example.com) heading" ]
    },
    {
        { "InlineSection", { "Using ", refLinkCell[ "Plot" ], " with ", StyleBox[ "bold", FontWeight -> Bold ] } },
        { "InlineSection", { hyperlinkButton[ "Link", "https://example.com" ], " heading" } }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-In-Heading"
]

(* ... and in block quotes: *)
VerificationTest[
    innerTextData[ "> Quote with `Plot` and **bold** and _it_" ],
    {
        "BlockQuote",
        {
            "Quote with ",
            refLinkCell[ "Plot" ],
            " and ",
            StyleBox[ "bold", FontWeight -> Bold ],
            " and ",
            StyleBox[ "it", FontSlant -> Italic ]
        }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-In-Block-Quote"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Escaped Markdown*)

(* Escaped markers are shown without the backslash and don't format anything, while the other markers in the same
   text are still formatted: *)
VerificationTest[
    formatted /@ {
        "Escaped \\*not italic\\* and *italic*",
        "Escaped \\_not\\_ and _italic_",
        "Escaped \\`not code\\` and `code`"
    },
    {
        { "Escaped *not italic* and ", StyleBox[ "italic", FontSlant -> Italic ] },
        { "Escaped _not_ and ", StyleBox[ "italic", FontSlant -> Italic ] },
        { "Escaped `not code` and ", codeTemplateCell[ "code" ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Escaped-Markers"
]

(* An escape anywhere in the text doesn't change how the other inline constructs are formatted: *)
VerificationTest[
    formatted[ "Cost \\$5 and **bold** and `Plot` and [ex](https://example.com) and \\textit{it}" ],
    {
        "Cost $5 and ",
        StyleBox[ "bold", FontWeight -> Bold ],
        " and ",
        refLinkCell[ "Plot" ],
        " and ",
        hyperlinkButton[ "ex", "https://example.com" ],
        " and ",
        StyleBox[ "it", FontSlant -> Italic ]
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Escaped-With-Formatting"
]

(* A literal backslash that doesn't escape anything is kept: *)
VerificationTest[
    formatted[ "Text with \\\\ backslash and *italic*" ],
    { "Text with \\ backslash and ", StyleBox[ "italic", FontSlant -> Italic ] },
    SameTest -> MatchQ,
    TestID   -> "Inline-Escaped-Backslash"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Streaming*)

(* Unterminated inline constructs are shown as plain text while streaming. Constructs that are complete are
   formatted: *)
VerificationTest[
    formatted[ #, "Streaming" ] & /@ { "Use `Plo", "Use **bol", "Use *ita", "Use ~~str", "Use `Plot` and `Lis" },
    {
        { "Use `Plo" },
        { "Use **bol" },
        { "Use *ita" },
        { "Use ~~str" },
        { "Use ", refLinkCell[ "Plot" ], " and `Lis" }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Streaming-Unterminated"
]

(* A fence that has been started but has no language or code yet is not shown (formatTextString removes it): *)
VerificationTest[
    { formatted[ "Text\n```" ], formatted[ "Text\n```", "Streaming" ], formatted[ "```" ] },
    { { "Text" }, { "Text" }, { } },
    SameTest -> MatchQ,
    TestID   -> "Inline-Streaming-Dangling-Fence"
]

(* The same rule hides a stray extra fence after a code block, which is left over as a text fragment of its own: *)
VerificationTest[
    { formatted[ "```wl\n1+1\n```\n```" ], formatted[ "```wl\n1+1\n```\n```", "Streaming" ] },
    { { Cell[ _, "ChatCodeBlock", ___ ] }, { Cell[ _, "ChatCodeBlock", ___ ] } },
    SameTest -> MatchQ,
    TestID   -> "Inline-Stray-Fence-After-Code-Block"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Serialization*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Emphasis*)

(* Asterisk emphasis serializes back to the same markdown: *)
VerificationTest[
    MarkdownRoundTrip /@ {
        "Some ***bold italic*** text",
        "Some **bold** text",
        "Some *italic* text",
        "Some ~~struck~~ text",
        "un*frigging*believable",
        "a **b** c **d** e",
        "**x**\n**y**",
        "Text\n\n**Bold paragraph**\n\nMore"
    },
    {
        "Some ***bold italic*** text",
        "Some **bold** text",
        "Some *italic* text",
        "Some ~~struck~~ text",
        "un*frigging*believable",
        "a **b** c **d** e",
        "**x**\n**y**",
        "Text\n\n**Bold paragraph**\n\nMore"
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-RoundTrip-Emphasis"
]

(* Text with several pieces in it gets one pair of markers, so what is sent to the model is the original text: *)
VerificationTest[
    Select[
        {
            "**Start with $$u=x^3$$**, then $$v=u^2$$",
            "The volume is **$$8\\pi$$ cubic units**.",
            "Use **the ``main`` branch** now",
            "**Use ``main``:** now",
            "**Is it $$x$$?** Yes, *see ``main``,* now",
            "**Switch to the *main* branch**",
            "***the ``main`` branch* here**",
            "**See [the *Plot* page](https://example.com) and [Plot](paclet:ref/Plot) here**",
            "* **the ``main`` branch**: new\n* ~~the ``old`` one~~",
            "## The *``main`` branch*",
            "> Use **the ``main`` branch**",
            "| a                        |\n| ------------------------ |\n| **the *term* $$x^2$$** b |"
        },
        MarkdownRoundTrip @ # =!= # &
    ],
    { },
    SameTest -> MatchQ,
    TestID   -> "Inline-RoundTrip-Emphasis-Around-Code-And-Math-GH#764"
]

(* Underscores and TeX text commands serialize as asterisks, and combined styles serialize in a fixed order: *)
VerificationTest[
    MarkdownRoundTrip /@ {
        "Some ___bold italic___ text",
        "Some __bold__ text",
        "Some _italic_ text",
        "\\textit{italic text} and \\textbf{bold text}",
        "~~**both**~~",
        "**_a_**",
        "*~~a~~*"
    },
    {
        "Some ***bold italic*** text",
        "Some **bold** text",
        "Some *italic* text",
        "*italic text* and **bold text**",
        "**~~both~~**",
        "***a***",
        "*~~a~~*"
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-RoundTrip-Emphasis-Normalized"
]

(* Markers that were shown literally are escaped when serialized (except tildes): *)
VerificationTest[
    MarkdownRoundTrip /@ { "**unclosed bold", "*unclosed italic", "x * y", "Use `unclosed here", "~~unclosed" },
    { "\\*\\*unclosed bold", "\\*unclosed italic", "x \\* y", "Use \\`unclosed here", "~~unclosed" },
    SameTest -> MatchQ,
    TestID   -> "Inline-RoundTrip-Literal-Markers-Escaped"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Inline Code*)

(* System symbols serialize as documentation links, other inline code as double-backtick code: *)
VerificationTest[
    MarkdownRoundTrip /@ {
        "Use `Plot` here",
        "Use `System`Plot` here",
        "Use `x` here",
        "Use `foo bar` here",
        "Use `foo_bar` here",
        "Use ```inline triple``` here",
        "Use `Plot[x, {x, 0, 1}]` here",
        "Use `\"a string\"` here",
        "Use `x \[FreeformPrompt] y` here",
        "Plot[x, {x, 0, 1}]"
    },
    {
        "Use [Plot](paclet:ref/Plot) here",
        "Use [System`Plot](paclet:ref/Plot) here",
        "Use ``x`` here",
        "Use ``foo bar`` here",
        "Use ``foo_bar`` here",
        "Use ``inline triple`` here",
        "Use ``Plot[x, {x, 0, 1}]`` here",
        "Use ``\"a string\"`` here",
        "Use ``x \[FreeformPrompt] y`` here",
        "``Plot[x, {x, 0, 1}]``"
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-RoundTrip-Inline-Code"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Links*)

(* Links serialize as markdown links. Emphasis around a link serializes inside the label. Single backticks around a label
   without brackets are gone (see Inline-Link-Backticked-Label), and other code labels keep them: *)
VerificationTest[
    MarkdownRoundTrip /@ {
        "See [Example](https://example.com) now",
        "See [*it*](https://example.com) now",
        "*[link](https://example.com)*",
        "See [a [bracketed] label](https://example.com) now",
        "See [Plot](paclet:ref/Plot) now",
        "See [the guide](paclet:guide/ListManipulation) now",
        "See [`code`](https://example.com) now",
        "See [`Plot`](paclet:ref/Plot) now",
        "See [``Plot``](https://example.com) now",
        "See [`Import[\"a.csv\", \"Data\"]`](https://example.com) now",
        "## [`\"abc\"`](https://example.com)",
        "See [the `Plot` page](https://example.com) now",
        "See [**Plot** documentation](https://example.com) now"
    },
    {
        "See [Example](https://example.com) now",
        "See [*it*](https://example.com) now",
        "[*link*](https://example.com)",
        "See [a [bracketed] label](https://example.com) now",
        "See [Plot](paclet:ref/Plot) now",
        "See [the guide](paclet:guide/ListManipulation) now",
        "See [code](https://example.com) now",
        "See [Plot](paclet:ref/Plot) now",
        "See [``Plot``](https://example.com) now",
        "See [``Import[\"a.csv\", \"Data\"]``](https://example.com) now",
        "## [``\"abc\"``](https://example.com)",
        "See [the Plot page](https://example.com) now",
        "See [**Plot** documentation](https://example.com) now"
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-RoundTrip-Hyperlinks"
]

(* The \[FreeformPrompt] link serializes as a markdown link to its guide page: *)
VerificationTest[
    MarkdownRoundTrip[ "Ask \[FreeformPrompt] here" ],
    "Ask [\[FreeformPrompt]](paclet:guide/KnowledgeRepresentationAndAccess#203374175) here",
    SameTest -> MatchQ,
    TestID   -> "Inline-RoundTrip-FreeformPrompt"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Blocks*)

(* Inline formatting in list items, headings and block quotes serializes inside the block: *)
VerificationTest[
    MarkdownRoundTrip /@ {
        "- Use `Plot` and **bold** and *it* and [ex](https://example.com)",
        "- **`foo bar`**",
        "- [`foo bar`](https://example.com)",
        "## Using `Plot` with **bold**",
        "> Quote with `Plot` and **bold** and _it_"
    },
    {
        "* Use [Plot](paclet:ref/Plot) and **bold** and *it* and [ex](https://example.com)",
        "* **``foo bar``**",
        "* [``foo bar``](https://example.com)",
        "## Using [Plot](paclet:ref/Plot) with **bold**",
        "> Quote with [Plot](paclet:ref/Plot) and **bold** and *it*"
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-RoundTrip-Blocks"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Reformatting*)

(* Formatting the serialized markdown again gives the same output. This also holds where the serialized markdown
   escapes characters inside code or puts emphasis markers next to each other: *)
VerificationTest[
    Select[
        {
            "Some ~~struck~~ text",
            "**bold**_italic_",
            "\\textbf{a}\\textbf{b}",
            "**unclosed bold",
            "x * y",
            "Escaped \\*not italic\\* and *italic*",
            "Cost \\$5 and **bold** and `Plot`",
            "Use `Plot`, `ListPlot`, and `Table`.",
            "Use `f[x_] := x^2` here",
            "Use `Wolfram`Chatbook`` here",
            "Use `#` and `x_` here",
            "Use `a*b*c` here",
            "Use ``a`b`` here",
            "See [`code`](https://example.com) now"
        },
        formatted @ MarkdownRoundTrip @ # =!= formatted @ # &
    ],
    { },
    SameTest -> MatchQ,
    TestID   -> "Inline-RoundTrip-Reformat-Stable"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Four Backticks*)

(* Code in four backticks is inline code, in paragraphs as in list items and headings. autoCorrect rewrites ````x```` as
   ```x```, which is then inline code like ``x``: *)
VerificationTest[
    {
        formatted[ "Use ````foo bar```` here" ],
        formatted[ "Use ````Plot```` here" ],
        formatted[ "Use ````foo bar```` here", "Streaming" ],
        bulletItemContent[ "- Use ````foo bar```` here" ],
        innerTextData[ "## Use ````foo bar```` here" ]
    },
    {
        { "Use ", codeTemplateCell[ "foo bar" ], " here" },
        { "Use ", refLinkCell[ "Plot" ], " here" },
        { "Use ", codeTemplateCell[ "foo bar" ], " here" },
        { "Use ", codeTemplateCell[ "foo bar" ], " here" },
        { "InlineSection", { "Use ", codeTemplateCell[ "foo bar" ], " here" } }
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Code-Four-Backticks"
]

VerificationTest[
    MarkdownRoundTrip /@ { "Use ````foo bar```` here", "- Use ````foo bar```` here" },
    { "Use ``foo bar`` here", "* Use ``foo bar`` here" },
    SameTest -> MatchQ,
    TestID   -> "Inline-RoundTrip-Four-Backticks"
]

(* :!CodeAnalysis::EndBlock:: *)
