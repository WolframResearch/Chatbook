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

(* Formatting reads $ChatHandlerData (e.g. for the tool method and the short names of tools). Chats leave it set
   globally on purpose, so it can be left over from other test files that ran in the same kernel: *)
VerificationTest[
    Wolfram`Chatbook`$ChatHandlerData = <| |>,
    <| |>,
    SameTest -> MatchQ,
    TestID   -> "ResetChatHandlerData"
]

(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::SuspiciousSessionSymbol:: *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Definitions*)

(* Characterization tests for markdown backslash escapes. The characters \ ` $ * _ # | [ ] can be escaped with a
   backslash. When the response contains any of these escapes, reformatTextData0 replaces them with private-use
   placeholders before HTML entities are decoded, and the text is then split with the normal rules. The parts that keep
   their raw text (code blocks, tool calls, think tags and speech input) get their escapes back (restoreRawText), and in
   the output of every other part the placeholders become the plain characters (or TeX escapes in math). Inline code
   keeps the backslash of \\, \[ and \] ($codeUnescapeRules).
   Whitespace-delimited \[...\] is display math, which is only possible when the text has escapes.
   Many tests below compare a document that contains an escaped dollar sign "\$" with the same document using a plain
   "$" (both display "$"), since the two should give the same visible result. *)
VerificationTest[
    ClearAll[
        escPair, escSameQ, escCodeBlock, escToolCall, escItem, escSubitem, escSection, escInlineCode, escRefLink,
        escLink, escTeX, escQuote, escThoughts, escThinking, escDelimiter, escPreformatted, escDiscardedContent,
        escReformat, escToolCallText, escToolCallText2, escSpeechStub
    ];

    (* Formats the same document twice, with "{$}" replaced by an escaped dollar sign "\$" and by a plain "$". Both
       display "$", but only the first one contains an escape: *)
    escPair[ md_String, status_String: "Finished" ] := {
        FormatMarkdown[ StringReplace[ md, "{$}" -> "\\$" ], status ],
        FormatMarkdown[ StringReplace[ md, "{$}" -> "$"   ], status ]
    };

    (* Whether both give the same result, apart from invisible differences (e.g. " \n" versus "\n"): *)
    escSameQ[ md_String, status_String: "Finished" ] := SameQ @@ (NormalizeTextData /@ escPair[ md, status ]);

    (* A code block, with the language name that is shown in its frame: *)
    escCodeBlock[ lang_ ] := Cell[ BoxData @ TemplateBox[ { _, lang }, "ChatCodeBlockTemplate" ], "ChatCodeBlock" ];

    escToolCall  = Cell[ _, "InlineToolCall", ___ ];
    escDelimiter = Cell[ _, "MarkdownDelimiter", ___ ];

    (* Bullet list items (top level and nested), as they are after NormalizeTextData (which joins the strings in the
       item, so the tests don't depend on how the item text is split): *)
    escItem[ content___ ] :=
        Cell[ TextData @ NormalizeTextData @ { StyleBox[ "\[Bullet]", ___ ], " ", content }, "InlineItem" ];
    escSubitem[ ws_String, content___ ] :=
        Cell[ TextData @ NormalizeTextData @ { ws, StyleBox[ "\[Bullet]", ___ ], " ", content }, "InlineSubitem" ];

    (* A heading with its section style and font size: *)
    escSection[ content_, style_String, size_ ] := Cell[
        BoxData @ PaneBox[
            StyleBox[
                content,
                style,
                OrderlessPatternSequence[ CellFrame -> 0, FontSize -> size, ShowStringCharacters -> False ]
            ],
            ImageMargins -> _
        ],
        "InlineSection",
        Background -> None
    ];

    (* Inline code shown verbatim: *)
    escInlineCode[ code_ ] := Cell[
        BoxData @ TemplateBox[ { Cell[ code, Background -> None ] }, "ChatCodeInlineTemplate" ],
        "ChatCodeActive"
    ];

    (* A documentation link: *)
    escRefLink[ name_String ] := Cell @ BoxData @ TemplateBox[ { name, "paclet:ref/" <> name, _String }, "TextRefLink" ];

    (* A web link: *)
    escLink[ label_, url_String ] := ButtonBox[
        label,
        OrderlessPatternSequence[ BaseStyle -> "Hyperlink", ButtonData -> { URL @ url, None }, ButtonNote -> url ]
    ];

    (* Math, with the TeX that is passed to the TeX parser (and used for serialization): *)
    escTeX[ input_String ] := Cell @ BoxData @ FormBox[
        TemplateBox[ KeyValuePattern @ { "input" -> input, "state" -> "Boxes" }, "TeXAssistantTemplate" ],
        TraditionalForm
    ];

    escQuote[ content_ ] := Cell[ BoxData @ GridBox[ { { PaneBox[ content, ___ ] } }, ___ ], "BlockQuote", ___ ];

    (* A finished think tag, with its formatted content, its serialization metadata and the boxes of its preview (the
       first line of the thoughts as plain text): *)
    escThoughts[ content_, meta_, preview_ ] := Cell[
        BoxData @ TemplateBox[ { content, _, meta, preview }, "ThoughtsOpener" ],
        "ThoughtsOpener",
        Background -> None
    ];

    (* An unterminated think tag while streaming, which only shows the boxes of its preview: *)
    escThinking[ preview_ ] :=
        Cell[ BoxData @ TemplateBox[ { preview }, "StreamingThoughts" ], "StreamingThoughts", Background -> None ];

    (* The text of plain text code blocks (e.g. ```text): *)
    escPreformatted[ md_String ] :=
        Cases[ FormatMarkdown @ md, Cell[ code_String, "ChatPreformatted", ___ ] :> code, Infinity ];

    (* The content of a "Discarded material" opener, which is compressed until it's viewed: *)
    escDiscardedContent[ items_ ] := FirstCase[
        items,
        HoldPattern @ BaseDecode[ b64_String ] :> BinaryDeserialize @ BaseDecode @ b64,
        $Failed,
        Infinity
    ];

    (* Formats the serialized output again: *)
    escReformat[ md_String ] := NormalizeTextData @ FormatMarkdown @ MarkdownRoundTrip @ md;

    (* Tool calls in the simple format and in the TOOLCALL format: *)
    escToolCallText  = "/wl\n1+1\n/exec\nRESULT\nOut[1]= 2\nENDRESULT(abc123)";
    escToolCallText2 = StringJoin[
        "TOOLCALL: wolfram_language_evaluator\n{\"code\":\"1+1\"}\nENDARGUMENTS\nENDTOOLCALL\n",
        "RESULT\n2\nENDRESULT(def456)"
    ];,
    Null,
    SameTest -> MatchQ,
    TestID   -> "Escapes-Definitions"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Escapable Characters*)

(* Each escapable character is shown without its backslash: *)
VerificationTest[
    FormatMarkdown /@ {
        "a \\\\ b",
        "a \\` b",
        "a \\$ b",
        "a \\* b",
        "a \\_ b",
        "a \\# b",
        "a \\| b",
        "a \\[ b",
        "a \\] b"
    },
    {
        { "a \\ b" },
        { "a ` b" },
        { "a $ b" },
        { "a * b" },
        { "a _ b" },
        { "a # b" },
        { "a | b" },
        { "a [ b" },
        { "a ] b" }
    },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Each-Character"
]

(* Escapes at the start or end of the response, and responses that are only escapes: *)
VerificationTest[
    FormatMarkdown /@ { "\\*start", "end\\*", "\\$", "\\\\", "\\*\\_\\#\\|\\`" },
    { { "*start" }, { "end*" }, { "$" }, { "\\" }, { "*_#|`" } },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Start-And-End"
]

(* Whitespace around the response is trimmed as usual, and line breaks between escaped characters are kept: *)
VerificationTest[
    FormatMarkdown /@ { "\n\n\\*\n\n", "  \\$5 text  ", "\\*\n\\*\n\\*", "\\# a\n\\# b" },
    { { "*" }, { "$5 text" }, { "*\n*\n*" }, { "# a\n# b" } },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Whitespace-And-Line-Breaks"
]

(* A backslash before anything else is not an escape and is shown as typed, with or without escapes elsewhere in the
   text: *)
VerificationTest[
    FormatMarkdown /@ {
        "a \\x b",
        "a \\ b",
        "trailing \\",
        "C:\\Users\\me",
        "Use \\n for a newline, \\$5",
        "a \\x b \\*"
    },
    {
        { "a \\x b" },
        { "a \\ b" },
        { "trailing \\" },
        { "C:\\Users\\me" },
        { "Use \\n for a newline, $5" },
        { "a \\x b *" }
    },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Non-Escapable-Backslash"
]

(* Escapes are read from left to right, so an escaped backslash does not escape the character after it: *)
VerificationTest[
    FormatMarkdown /@ { "a\\\\*b*", "a\\\\\\*b*", "a \\\\\\\\ b", "\\\\\\\\\\\\" },
    {
        { "a\\", StyleBox[ "b", FontSlant -> Italic ] },
        { "a\\*b*" },
        { "a \\\\ b" },
        { "\\\\\\" }
    },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Backslash-Pairs"
]

(* Non-ASCII text and tabs next to escapes are kept: *)
VerificationTest[
    FormatMarkdown /@ { "Unicode \:00fc \\* \:65e5\:672c \\$", "Tab\t\\*\tafter" },
    { { "Unicode \:00fc * \:65e5\:672c $" }, { "Tab\t*\tafter" } },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Unicode-And-Tabs"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Escapes and Emphasis*)

(* Escaped markers don't format anything: *)
VerificationTest[
    FormatMarkdown /@ {
        "\\*not italic\\*",
        "\\*\\*not bold\\*\\*",
        "\\_not italic\\_",
        "\\_\\_not bold\\_\\_",
        "a\\*b\\*c",
        "\\`not code\\` here"
    },
    {
        { "*not italic*" },
        { "**not bold**" },
        { "_not italic_" },
        { "__not bold__" },
        { "a*b*c" },
        { "`not code` here" }
    },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Emphasis-Markers-Literal"
]

(* Escaped markers inside emphasis are part of the emphasized text: *)
VerificationTest[
    FormatMarkdown /@ {
        "**bold \\* star**",
        "*italic \\* star*",
        "__bold \\_ under__",
        "***both \\* star***",
        "**\\*\\*double\\*\\***",
        "~~struck \\* out~~"
    },
    {
        { StyleBox[ "bold * star", FontWeight -> Bold ] },
        { StyleBox[ "italic * star", FontSlant -> Italic ] },
        { StyleBox[ "bold _ under", FontWeight -> Bold ] },
        { StyleBox[ "both * star", OrderlessPatternSequence[ FontWeight -> Bold, FontSlant -> Italic ] ] },
        { StyleBox[ "**double**", FontWeight -> Bold ] },
        { StyleBox[ "struck * out", FontVariations -> { "StrikeThrough" -> True } ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Inside-Emphasis"
]

(* An escaped marker right next to an emphasis marker is a literal character inside or next to the emphasis: *)
VerificationTest[
    FormatMarkdown /@ { "**\\***", "*\\**", "**bold**\\*", "\\***bold**", "\\**italic*" },
    {
        { StyleBox[ "*", FontWeight -> Bold ] },
        { StyleBox[ "*", FontSlant -> Italic ] },
        { StyleBox[ "bold", FontWeight -> Bold ], "*" },
        { "*", StyleBox[ "bold", FontWeight -> Bold ] },
        { "*", StyleBox[ "italic", FontSlant -> Italic ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Adjacent-To-Emphasis"
]

(* Escaped underscores inside words are plain underscores, like unescaped ones: *)
VerificationTest[
    FormatMarkdown[ "Word\\_with\\_escapes and snake_case" ],
    { "Word_with_escapes and snake_case" },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Underscore-Intraword"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Escapes in Block Constructs*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Headings*)

(* Escapes in headings are unescaped, and other formatting in the same heading still works: *)
VerificationTest[
    FormatMarkdown /@ {
        "# Heading \\# with hash",
        "## Heading with \\*stars\\* and **bold**",
        "### `code` and \\$5",
        "#### Level four \\_x\\_"
    },
    {
        { escSection[ "\"Heading # with hash\"", "Title", 26 ] },
        {
            escSection[
                Cell[ TextData @ { "Heading with *stars* and ", StyleBox[ "bold", FontWeight -> Bold ] }, Background -> None ],
                "Section",
                22
            ]
        },
        { escSection[ Cell[ TextData @ { escInlineCode[ "code" ], " and $5" }, Background -> None ], "Subsection", Inherited ] },
        { escSection[ "\"Level four _x_\"", "Subsubsection", Inherited ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Headings"
]

(* An escaped "#" at the start of a line is not a heading: *)
VerificationTest[
    FormatMarkdown /@ { "\\# Not a heading", "\\## Not a heading\n\nText", "Text\n\\# Not a heading" },
    { { "# Not a heading" }, { "## Not a heading\n\nText" }, { "Text\n# Not a heading" } },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Heading-Marker"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Lists*)

(* Escapes in list items are unescaped, including nested items: *)
VerificationTest[
    NormalizeTextData @ FormatMarkdown[ "- \\*not italic\\* item\n- *italic* item\n  - sub \\$5" ],
    {
        escItem[ "*not italic* item" ],
        "\n",
        escItem[ StyleBox[ "italic", FontSlant -> Italic ], " item" ],
        "\n",
        escSubitem[ "  ", "sub $5" ]
    },
    SameTest -> MatchQ,
    TestID   -> "Escapes-List-Items"
]

(* An escaped "*" at the start of a line is not a bullet, but an escaped "*" after the bullet marker is item text.
   Numbered list text is unescaped too: *)
VerificationTest[
    NormalizeTextData @* FormatMarkdown /@ { "\\* not a bullet", "* \\* item", "1. one \\* star" },
    { { "* not a bullet" }, { escItem[ "* item" ] }, { "1. one * star" } },
    SameTest -> MatchQ,
    TestID   -> "Escapes-List-Markers"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Block Quotes*)

(* Escapes in block quotes are unescaped, also on later lines of the quote, and other formatting still works: *)
VerificationTest[
    FormatMarkdown /@ { "> \\*quoted\\* text and **bold**", "> quote \\* star", "> line \\* one\n> line \\_two" },
    {
        {
            escQuote @ Cell[
                TextData @ { "*quoted* text and ", StyleBox[ "bold", FontWeight -> Bold ] },
                Background -> None
            ]
        },
        { escQuote[ "\"quote * star\"" ] },
        { escQuote[ "\"line * one\\nline _two\"" ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Block-Quote"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Delimiters*)

(* Escaped asterisks or underscores on their own line are not a delimiter, while an unescaped delimiter in escaped text
   still is: *)
VerificationTest[
    NormalizeTextData @* FormatMarkdown /@ {
        "Text\n\n\\*\\*\\*\n\nMore",
        "Text\n\n\\_\\_\\_\n\nMore",
        "Text\n\n***\n\nMore \\$5"
    },
    {
        { "Text\n\n***\n\nMore" },
        { "Text\n\n___\n\nMore" },
        { "Text\n", escDelimiter, "\nMore $5" }
    },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Delimiter-Rows"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Tables*)

(* Escapes in table cells are unescaped, and other formatting in the cells still works: *)
VerificationTest[
    Cases[
        FormatMarkdown[ "| a | b |\n|---|---|\n| \\$5 | x\\_y |\n| \\*star\\* | **bold** |" ],
        GridBox[ rows_, ___ ] :> rows,
        Infinity
    ],
    {
        {
            { TagBox[ "\"a\"", HoldForm ], TagBox[ "\"b\"", HoldForm ] },
            { "\"$5\"", "\"x_y\"" },
            { "\"*star*\"", StyleBox[ "bold", FontWeight -> Bold ] }
        }
    },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Table-Cells"
]

(* Tables, block quotes and delimiters after escaped text look the same as without escapes: *)
VerificationTest[
    escSameQ /@ {
        "Para {$}5\n\n| a | b |\n|---|---|\n| 1 | 2 |\n\nAfter",
        "Para {$}5\n\n> quote\n\nAfter",
        "Para {$}5\n\n---\n\nAfter"
    },
    { True, True, True },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Blocks-After-Escaped-Text"
]

(* The table keeps the line breaks around it: *)
VerificationTest[
    NormalizeTextData @ FormatMarkdown[ "Para \\$5\n\n| a | b |\n|---|---|\n| 1 | 2 |\n\nAfter" ],
    { "Para $5\n", Cell[ _, "TextTableForm", ___ ], "\nAfter" },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Table-After-Escaped-Text"
]

(* A table in a code fence is still a table when the text has escapes: *)
VerificationTest[
    Cases[ #, GridBox[ rows_, ___ ] :> rows, Infinity ] & /@ escPair[
        "Intro {$}5\n\n```\n| a | b |\n|---|---|\n| 1 | 2 |\n```\n\nAfter"
    ],
    {
        x: { { { TagBox[ "\"a\"", HoldForm ], TagBox[ "\"b\"", HoldForm ] }, { "\"1\"", "\"2\"" } } },
        x_
    },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Fenced-Table"
]

(* Escapes in the cells of a table in a code fence are handled as in a table without a fence: *)
VerificationTest[
    Cases[ FormatMarkdown @ #, GridBox[ rows_, ___ ] :> rows, Infinity ] & /@ {
        "```\n| a \\| b | \\* |\n|---|---|\n| 1 | 2 |\n```",
        "| a \\| b | \\* |\n|---|---|\n| 1 | 2 |"
    },
    {
        x: { { { TagBox[ "\"a | b\"", HoldForm ], TagBox[ "\"*\"", HoldForm ] }, { "\"1\"", "\"2\"" } } },
        x_
    },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Fenced-Table-Cell-Escapes"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Links*)

(* Escapes in link labels and URLs are unescaped: *)
VerificationTest[
    FormatMarkdown /@ {
        "[a\\_b](https://example.com/a\\_b) end",
        "[label \\*star\\*](https://example.com) end",
        "[\\[bracketed\\]](https://example.com) end"
    },
    {
        { escLink[ "a_b", "https://example.com/a_b" ], " end" },
        { escLink[ "label *star*", "https://example.com" ], " end" },
        { escLink[ "[bracketed]", "https://example.com" ], " end" }
    },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Link-Label-And-URL"
]

(* Escaped brackets don't make a link: *)
VerificationTest[
    FormatMarkdown[ "\\[not a link\\](https://example.com) end" ],
    { "[not a link](https://example.com) end" },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Escaped-Link-Brackets"
]

(* Documentation links work with escapes in their label and elsewhere in the text: *)
VerificationTest[
    FormatMarkdown /@ { "See [\\$Failed](paclet:ref/$Failed) here", "[Plot](paclet:ref/Plot) and \\$5" },
    { { "See ", escRefLink[ "$Failed" ], " here" }, { escRefLink[ "Plot" ], " and $5" } },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Paclet-Link-Label"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Inline Code*)

(* Escaped dollar signs and backticks in inline code are unescaped (models often write `\$Failed`): *)
VerificationTest[
    FormatMarkdown /@ { "Use `\\$x` and \\$5", "Use ``a\\`b`` here" },
    { { "Use ", escInlineCode[ "$x" ], " and $5" }, { "Use ", escInlineCode[ "a`b" ], " here" } },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Inline-Code-Dollar-And-Backtick"
]

(* Backslashes in inline code that are not markdown escapes are kept: *)
VerificationTest[
    FormatMarkdown[ "Use `\\n` and `C:\\Users` here \\$" ],
    { "Use ", escInlineCode[ "\\n" ], " and ", escInlineCode[ "C:\\Users" ], " here $" },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Inline-Code-Other-Backslashes"
]

(* Inline code keeps the backslash of \\, \[ and \], since code spans have no escapes in CommonMark, also when \\ comes
   before a $. This includes inline code in table cells: *)
VerificationTest[
    {
        FormatMarkdown[ "Use `\\[Alpha]` and `a\\\\b` and `\\[x\\]` and `a\\\\$b` here" ],
        Cases[ FormatMarkdown[ "| a |\n|---|\n| `\\[Alpha]` |" ], Cell[ "\\[Alpha]", ___ ], Infinity ]
    },
    {
        {
            "Use ", escInlineCode[ "\\[Alpha]" ],
            " and ", escInlineCode[ "a\\\\b" ],
            " and ", escInlineCode[ "\\[x\\]" ],
            " and ", escInlineCode[ "a\\\\$b" ],
            " here"
        },
        { Cell[ "\\[Alpha]", Background -> None ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Inline-Code-Backslashes-Kept-GH#1794"
]

(* The same for inline code that is shown as Wolfram Language input, where a lost backslash would also end a string
   early (e.g. "\\" -> "/"): *)
VerificationTest[
    FormatMarkdown /@ { "Use `RegularExpression[\"\\\\d+\"]` here", "Use `StringReplace[s, \"\\\\\" -> \"/\"]` here" },
    {
        {
            "Use ",
            Cell[ BoxData @ RowBox @ { "RegularExpression", "[", "\"\\\\d+\"", "]" }, "InlineWL", ___ ],
            " here"
        },
        {
            "Use ",
            Cell[
                BoxData @ RowBox @ {
                    "StringReplace",
                    "[",
                    RowBox @ { "s", ",", RowBox @ { "\"\\\\\"", "->", "\"/\"" } },
                    "]"
                },
                "InlineWL",
                ___
            ],
            " here"
        }
    },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Inline-WL-Code-Backslashes-Kept-GH#1794"
]

(* Serialized inline code (which is what is copied, and what the model sees in later messages) keeps its backslashes: *)
VerificationTest[
    MarkdownRoundTrip[ "Use `\"C:\\\\Users\\\\me\"` and `\\[Alpha]` here" ],
    "Use ``\"C:\\\\Users\\\\me\"`` and ``\\[Alpha]`` here",
    SameTest -> MatchQ,
    TestID   -> "Escapes-RoundTrip-Inline-Code-Backslashes-GH#1794"
]

(* Inline code that is almost certainly Wolfram Language code is shown as syntax-colored input, with an escaped dollar
   sign unescaped first, the same as without escapes: *)
VerificationTest[
    escPair[ "Use `Plot[{$}x, {x, 0, 1}]` here" ],
    {
        x: {
            "Use ",
            Cell[ BoxData @ RowBox @ { "Plot", "[", RowBox @ { "$x", ___ }, "]" }, "InlineWL", ___ ],
            " here"
        },
        x_
    },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Inline-WL-Code"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Code Blocks*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Code Block Content*)

(* Code blocks get their escapes back, so their content keeps its backslashes: *)
VerificationTest[
    escPreformatted /@ { "```markdown\n\\*x\\* a\\\\b\n```", "```\na\\\\b \\*\n```" },
    { { "\\*x\\* a\\\\b" }, { "a\\\\b \\*" } },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Code-Block-Content-Kept"
]

(* Wolfram Language code blocks keep their backslashes too, and serialize with them (the invisible space before a line
   break is not checked): *)
VerificationTest[
    StringReplace[ MarkdownRoundTrip[ "Cost \\$5:\n\n```wl\nx = \"a\\\\b\"\n```" ], " \n" -> "\n" ],
    "Cost \\$5:\n\n```wl\nx = \"a\\\\b\"\n```",
    SameTest -> MatchQ,
    TestID   -> "Escapes-WL-Code-Block-Content-Kept"
]

(* Plain text code blocks ("text" or "plaintext", in any case) turn escaped backslashes into single backslashes, which
   models write in ASCII art. Other escapes are kept: *)
VerificationTest[
    escPreformatted /@ {
        "```text\na\\\\b \\* c\n```",
        "```plaintext\na\\\\b\n```",
        "```TEXT\na\\\\b\n```",
        "```text\na\\\\\\\\b\n```"
    },
    { { "a\\b \\* c" }, { "a\\b" }, { "a\\b" }, { "a\\\\b" } },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Plaintext-Code-Unescapes-Backslashes"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Text Before Code Blocks*)

(* Text that ends with a blank line before a code block keeps a line break (with a space before it, which helps the
   front end wrap the text before the inline code block cell), like it does without escapes: *)
VerificationTest[
    escPair[ "Text {$}5:\n\n```wl\n1+1\n```" ],
    { x: { "Text $5: \n", escCodeBlock[ "Wolfram" ] }, x_ },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Text-Before-Code-Block"
]

(* Three line breaks before a code block give "\n\n", which shows an extra blank line, like without escapes: *)
VerificationTest[
    escPair[ "Text {$}5:\n\n\n```wl\n1+1\n```" ],
    { x: { "Text $5:\n\n", escCodeBlock[ "Wolfram" ] }, x_ },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Text-Before-Code-Block-Extra-Newlines"
]

(* Math in the text before a code block is formatted, with the line break kept, like without escapes: *)
VerificationTest[
    escPair[ "Cost {$}5 and $x^2$:\n\n```wl\n1\n```" ],
    { x: { "Cost $5 and ", escTeX[ "x^2" ], ": \n", escCodeBlock[ "Wolfram" ] }, x_ },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Text-Before-Code-Block-Math"
]

(* Headings and list items before a code block are the same with and without escapes: *)
VerificationTest[
    Map[ NormalizeTextData, escPair /@ { "## Heading {$}5\n\n```wl\n1\n```", "- item {$}5\n\n```wl\n1\n```" }, { 2 } ],
    {
        { x: { escSection[ "\"Heading $5\"", "Section", 22 ], "\n", escCodeBlock[ "Wolfram" ] }, x_ },
        { y: { escItem[ "item $5" ], "\n", escCodeBlock[ "Wolfram" ] }, y_ }
    },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Blocks-Before-Code-Block"
]

(* Trailing blank lines after the last code block, and untagged code blocks, are the same with and without escapes: *)
VerificationTest[
    escPair /@ { "Text {$}5\n\n```wl\n1+1\n```\n\n", "Text {$}5\n\n```\nplain\n```" },
    {
        { x: { "Text $5 \n", escCodeBlock[ "Wolfram" ] }, x_ },
        { y: { "Text $5 \n", escCodeBlock[ "" ] }, y_ }
    },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Code-Block-At-End"
]

(* Leading whitespace of the first text part is trimmed, while indentation of text between code blocks is kept, like
   without escapes: *)
VerificationTest[
    escPair /@ { "   Leading {$}5\n\n```wl\n1\n```", "```wl\n1\n```\n\n   Middle {$}5\n\n```wl\n2\n```" },
    {
        { x: { "Leading $5 \n", escCodeBlock[ "Wolfram" ] }, x_ },
        { y: { escCodeBlock[ "Wolfram" ], "\n   Middle $5 \n", escCodeBlock[ "Wolfram" ] }, y_ }
    },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Text-Before-Code-Block-Indentation"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Text After Code Blocks*)

(* Text after a code block starts on the next line, like without escapes: *)
VerificationTest[
    escPair /@ { "```wl\n1+1\n```\n\nAfter {$}5", "```wl\n1+1\n```\nAfter {$}5" },
    {
        { x: { escCodeBlock[ "Wolfram" ], "\nAfter $5" }, x_ },
        { y: { escCodeBlock[ "Wolfram" ], "\nAfter $5" }, y_ }
    },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Text-After-Code-Block"
]

(* Text between two code blocks keeps the line breaks on both sides: *)
VerificationTest[
    FormatMarkdown[ "Before \\$5\n\n```wl\n1\n```\n\nMiddle\n\n```wl\n2\n```\n\nAfter" ],
    {
        "Before $5 \n",
        escCodeBlock[ "Wolfram" ],
        "\nMiddle \n",
        escCodeBlock[ "Wolfram" ],
        "\nAfter"
    },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Text-Between-Code-Blocks"
]

(* A blank line between two code blocks gives a line break between them, like without escapes: *)
VerificationTest[
    escPair[ "```wl\n1\n```\n\n```wl\n2\n```\n\n{$}5" ],
    { x: { escCodeBlock[ "Wolfram" ], "\n", escCodeBlock[ "Wolfram" ], "\n$5" }, x_ },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Blank-Line-Between-Code-Blocks"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Streaming*)

(* An unterminated code block while streaming: *)
VerificationTest[
    escPair[ "Text {$}5\n\n```wl\n1+", "Streaming" ],
    {
        x: {
            "Text $5 \n",
            Cell[ BoxData @ TemplateBox[ { Cell[ BoxData[ "1+" ], "ChatCodeActive", ___ ], "wl" }, "ChatCodeBlockTemplate" ], "ChatCodeBlock" ]
        },
        x_
    },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Unterminated-Code-Block-Streaming"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Think Tags*)

(* Think tags get their raw text back, and their content is formatted on its own with its escapes handled (for the
   preview, see Escapes-Thoughts-Preview): *)
VerificationTest[
    FormatMarkdown[ "<think>a \\* b and **bold**</think>\n\nAnswer" ],
    {
        escThoughts[ TextData @ { "a * b and ", StyleBox[ "bold", FontWeight -> Bold ] }, <| "Type" -> "Literal" |>, _String ],
        _String? (StringMatchQ[ "\n".. ~~ "Answer" ])
    },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Thoughts-Content"
]

(* Escapes in the thoughts and in the answer are each handled: *)
VerificationTest[
    FormatMarkdown[ "<think>x \\_y\\_</think>\n\nAnswer \\$5 and *it*" ],
    {
        escThoughts[ TextData @ { "x _y_" }, <| "Type" -> "Literal" |>, _String ],
        _String? (StringMatchQ[ "\n".. ~~ "Answer $5 and " ]),
        StyleBox[ "it", FontSlant -> Italic ]
    },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Thoughts-And-Answer"
]

(* Blocks inside a think tag are formatted when its content has escapes: *)
VerificationTest[
    Cases[
        FormatMarkdown[ "<think>a \\$5\n- item \\*\n## head</think>\n\nAnswer" ],
        escThoughts[ TextData[ content_List ], _, _String ] :> NormalizeTextData @ content,
        Infinity
    ],
    {
        { "a $5\n", escItem[ "item *" ], "\n", escSection[ "\"head\"", "Section", 22 ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Thoughts-Blocks"
]

(* The content of a think tag is formatted the same with and without escapes: *)
VerificationTest[
    Cases[ escPair[ "<think>a {$}5 *b*</think>\n\nAnswer" ], escThoughts[ content_, _, _String ] :> content, Infinity ],
    { x: TextData @ { "a $5 ", StyleBox[ "b", FontSlant -> Italic ] }, x_ },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Thoughts-Same-In-Both-Paths"
]

(* The preview of the thoughts (their first line as plain text) has the escaped characters without the backslashes, so
   the same thoughts with and without an escape give the same preview: *)
VerificationTest[
    {
        FormatMarkdown[ "<think>a \\* b and **bold**\nmore</think>\n\nAnswer" ],
        Cases[ escPair[ "<think>a {$}5 *b*</think>\n\nAnswer" ], escThoughts[ _, _, preview_ ] :> preview, Infinity ]
    },
    {
        {
            escThoughts[
                TextData @ { "a * b and ", StyleBox[ "bold", FontWeight -> Bold ], "\nmore" },
                <| "Type" -> "Literal" |>,
                ToBoxes[ "a * b and bold" ]
            ],
            _String? (StringMatchQ[ "\n".. ~~ "Answer" ])
        },
        { ToBoxes[ "a $5 *b*" ], ToBoxes[ "a $5 *b*" ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Thoughts-Preview"
]

(* Reasoning summaries keep their metadata: *)
VerificationTest[
    FormatMarkdown[ "<think type='summary' id='rs_1'>sum \\* mary</think>\n\nAnswer" ],
    {
        escThoughts[ TextData @ { "sum * mary" }, <| "Type" -> "Summary", "ID" -> "rs_1" |>, _String ],
        _String? (StringMatchQ[ "\n".. ~~ "Answer" ])
    },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Reasoning-Summary"
]

(* An unterminated think tag is formatted like a closed one when finished. While streaming, it only shows its preview: *)
VerificationTest[
    FormatMarkdown[ "<think>partial \\* thinking", # ] & /@ { "Finished", "Streaming" },
    {
        { escThoughts[ TextData @ { "partial * thinking" }, <| "Type" -> "Literal" |>, ToBoxes[ "partial * thinking" ] ] },
        { escThinking @ ToBoxes[ "partial * thinking" ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Thinking-Unterminated"
]

(* The other think tag forms in escaped text: a closed <thinking> tag, and unterminated <thinking> and reasoning summary
   tags (in a finished response): *)
VerificationTest[
    {
        FormatMarkdown[ "<thinking>a \\* b</thinking>\n\nAnswer" ],
        FormatMarkdown[ "<thinking>partial \\* x" ],
        FormatMarkdown[ "<think type='summary' id='rs_1'>partial \\* sum" ]
    },
    {
        {
            escThoughts[ TextData @ { "a * b" }, <| "Type" -> "Literal" |>, _String ],
            _String? (StringMatchQ[ "\n".. ~~ "Answer" ])
        },
        { escThoughts[ TextData @ { "partial * x" }, <| "Type" -> "Literal" |>, _String ] },
        { escThoughts[ TextData @ { "partial * sum" }, <| "Type" -> "Summary", "ID" -> "rs_1" |>, _String ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Thinking-Tag-Variants"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Tool Calls*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Tool Call Spacing*)

(* Tool calls get the same line breaks as without escapes: *)
VerificationTest[
    Select[
        {
            escToolCallText <> "\nAfter {$}5",
            escToolCallText <> "\n\nAfter {$}5",
            escToolCallText <> "After {$}5",
            "Before {$}5\n" <> escToolCallText,
            "Before {$}5\n\n" <> escToolCallText,
            "Before {$}5\n" <> escToolCallText <> "\nAfter",
            "Before {$}5\n\n\n" <> escToolCallText <> "\n\n\nAfter",
            "Before {$}5\n\n" <> escToolCallText2 <> "\n\nAfter",
            "Before {$}5\n" <> escToolCallText <> "\n\n```wl\n1\n```",
            "Text {$}5\n\n```wl\n1\n```\n\n" <> escToolCallText <> "\n\nAfter",
            escToolCallText2 <> "\n\n```wl\n1\n```\n\n" <> escToolCallText <> "\nEnd {$}5",
            escToolCallText2 <> "\n" <> escToolCallText <> "\nAfter {$}5",
            escToolCallText2 <> "\n\n" <> escToolCallText <> "\n\nAfter {$}5",
            "  " <> escToolCallText <> "  \n  After {$}5",
            "- item {$}5\n" <> escToolCallText <> "\n- item two",
            "## Head {$}5\n" <> escToolCallText <> "\n## Next",
            "<think>a {$}5</think>\n" <> escToolCallText <> "\nAfter"
        },
        ! (SameQ @@ escPair[ # ] && SameQ @@ escPair[ #, "Streaming" ]) &
    ],
    { },
    SameTest -> MatchQ,
    TestID   -> "Escapes-ToolCall-Spacing-Same-As-Plain"
]

(* Extra blank lines next to a tool call: *)
VerificationTest[
    FormatMarkdown[ "Before \\$5\n\n\n" <> escToolCallText <> "\n\n\nAfter" ],
    { "Before $5 \n", escToolCall, "\n\nAfter" },
    SameTest -> MatchQ,
    TestID   -> "Escapes-ToolCall-Extra-Blank-Lines"
]

(* Text directly after a tool call, and whitespace that is not a line break: *)
VerificationTest[
    FormatMarkdown /@ { escToolCallText <> "After \\$5", "  " <> escToolCallText <> "  \n  After \\$5" },
    { { escToolCall, "After $5" }, { escToolCall, "  \n  After $5" } },
    SameTest -> MatchQ,
    TestID   -> "Escapes-ToolCall-Adjacent-Text"
]

(* Tool calls separated only by whitespace get a single line break between them: *)
VerificationTest[
    FormatMarkdown[ escToolCallText2 <> "\n\n" <> escToolCallText <> "\n\nAfter \\$5" ],
    { escToolCall, "\n", escToolCall, "\nAfter $5" },
    SameTest -> MatchQ,
    TestID   -> "Escapes-ToolCall-Between-Tool-Calls"
]

(* Tool calls between list items and headings: *)
VerificationTest[
    NormalizeTextData @* FormatMarkdown /@ {
        "- item \\$5\n" <> escToolCallText <> "\n- item two",
        "## Head \\$5\n" <> escToolCallText <> "\n## Next"
    },
    {
        { escItem[ "item $5" ], "\n", escToolCall, "\n", escItem[ "item two" ] },
        { escSection[ "\"Head $5\"", "Section", 22 ], "\n", escToolCall, "\n", escSection[ "\"Next\"", "Section", 22 ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Escapes-ToolCall-Between-Blocks"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Discarded Material*)

(* Text in discarded material has its escapes handled, and the discarded content is the same as without escapes: *)
VerificationTest[
    Module[ { escaped, plain },
        { escaped, plain } = escDiscardedContent /@ escPair[
            escToolCallText <> "\nOops, *that* cost {$}5.\n/retry\n" <> escToolCallText <> "\nDone."
        ];
        { escaped, escaped === plain }
    ],
    {
        Column[
            {
                RawBoxes @ Cell[
                    TextData @ { escToolCall, "\nOops, ", StyleBox[ "that", FontSlant -> Italic ], " cost $5." },
                    "Text",
                    ___
                ]
            },
            ___
        ],
        True
    },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Discarded-Material-Content"
]

(* The spacing around discarded material is the same as without escapes, also with text before it: *)
VerificationTest[
    escPair[ "Start {$}5\n" <> escToolCallText <> "\nOops.\n/retry\n" <> escToolCallText <> "\nDone." ],
    { x: { "Start $5 \n", Cell[ _, "DiscardedMaterial", ___ ], "\n", escToolCall, "\nDone." }, x_ },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Discarded-Material-Spacing"
]

(* While streaming, discarded material is a closed placeholder opener: *)
VerificationTest[
    escPair[ escToolCallText <> "\nOops {$}5.\n/retry\n" <> escToolCallText <> "\nDone.", "Streaming" ],
    { x: { Cell[ _, "DiscardedMaterial", ___ ], "\n", escToolCall, "\nDone." }, x_ },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Discarded-Material-Streaming"
]

(* Discarded material is left out when serialized: *)
VerificationTest[
    MarkdownRoundTrip[ escToolCallText <> "\nOops \\$5.\n/retry\n" <> escToolCallText <> "\nDone \\$5." ],
    escToolCallText <> "\nDone \\$5.",
    SameTest -> MatchQ,
    TestID   -> "Escapes-Discarded-Material-Serialization"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Raw Text*)

(* Code blocks, tool calls, think tags and speech input keep the exact text they were written with, including every
   escape, when the text has escapes elsewhere: *)
VerificationTest[
    escPreformatted[ "Cost \\$5\n\n```\na \\\\ \\` \\$ \\* \\_ \\# \\| \\[ \\] b\n```" ],
    { "a \\\\ \\` \\$ \\* \\_ \\# \\| \\[ \\] b" },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Raw-Text-Code-Block"
]

(* The tool call text is kept in the tool call cell: *)
VerificationTest[
    Cases[
        FormatMarkdown[ "Cost \\$5\n" <> # ],
        cell: Cell[ _, "InlineToolCall", ___ ] :> Wolfram`Chatbook`Common`toolCallCellData[ cell ][ "ToolCall" ],
        Infinity
    ] & /@ {
        "/wl\nStringJoin[\"a\\\\b\", \"\\$x \\* \\[Alpha]\"]\n/exec\nRESULT\nOut[1]= 2\nENDRESULT(abc123)",
        "TOOLCALL: wolfram_language_evaluator\n{\"code\":\"\\\\$x \\* \\\\[Alpha]\"}\nENDARGUMENTS\nENDTOOLCALL\nRESULT\n2\nENDRESULT(def456)"
    },
    {
        { "/wl\nStringJoin[\"a\\\\b\", \"\\$x \\* \\[Alpha]\"]\n/exec\nRESULT\nOut[1]= 2\nENDRESULT(abc123)" },
        { "TOOLCALL: wolfram_language_evaluator\n{\"code\":\"\\\\$x \\* \\\\[Alpha]\"}\nENDARGUMENTS\nENDTOOLCALL\nRESULT\n2\nENDRESULT(def456)" }
    },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Raw-Text-Tool-Call"
]

(* The content of a think tag is formatted from its raw text, so a code block in it keeps its escapes: *)
VerificationTest[
    escPreformatted[ "Cost \\$5\n<think>a \\* b\n\n```\na \\\\ \\` \\$ \\* \\_ \\# \\| \\[ \\] b\n```\n</think>\n\nAnswer" ],
    { "a \\\\ \\` \\$ \\* \\_ \\# \\| \\[ \\] b" },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Raw-Text-Thoughts"
]

(* The same for an unterminated think tag when finished. While streaming, the thoughts aren't formatted, and only the
   preview (their first line) is shown: *)
VerificationTest[
    {
        Cases[
            FormatMarkdown[ "Cost \\$5\n<think>a \\* b\n\n```\na \\\\ \\` \\$ \\* \\_ \\# \\| \\[ \\] b\n```" ],
            Cell[ code_String, "ChatPreformatted", ___ ] :> code,
            Infinity
        ],
        Cases[
            FormatMarkdown[ "Cost \\$5\n<think>a \\* b\n\n```\na \\\\ \\` \\$ \\* \\_ \\# \\| \\[ \\] b\n```", "Streaming" ],
            _Cell,
            Infinity
        ]
    },
    { { "a \\\\ \\` \\$ \\* \\_ \\# \\| \\[ \\] b" }, { escThinking @ ToBoxes[ "a * b" ] } },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Raw-Text-Thinking"
]

(* A speech input element is passed to formatSpeechInput as written (it's replaced by a stub here, since it fails in
   tests, see FormattingThinking.wlt): *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`formatSpeechInput = escSpeechStub },
        FormatMarkdown[ "Cost \\$5 <speech-input>a \\\\ \\` \\$ \\* \\_ \\# \\| \\[ \\] b</speech-input>" ]
    ],
    { "Cost $5 ", escSpeechStub[ "<speech-input>a \\\\ \\` \\$ \\* \\_ \\# \\| \\[ \\] b</speech-input>" ] },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Raw-Text-Speech"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Escaped and Plain Paths*)

(* A key invariant: a document with an escape looks the same as the equivalent document without one. These documents
   give the same result with and without the escape (apart from invisible whitespace), when finished and while
   streaming: *)
VerificationTest[
    Select[
        {
            "Line one {$}5\nLine two",
            "  {$}5 text  ",
            "A {$}5\n\n\n\nB",
            "\n\n{$}5\n\n",
            "$$x^2$$ costs {$}5",
            "Some *italic* and {$}5 **bold** `Plot` and `code here`",
            "[label {$}5](https://example.com) and [Plot](paclet:ref/Plot)",
            "Text {$}5 `inline` text",
            "**`Plot` and {$}5**",
            "Text {$}5\n\n```\nplain\n```",
            "Text {$}5\n\n```wl\n1+1\n```\n\n",
            "## Heading {$}5\n\n```wl\n1\n```",
            "- item {$}5\n\n```wl\n1\n```",
            "## Steps {$}5\n\n1. First\n2. Second\n\n```wl\nx\n```",
            "Para {$}5\n\n| a | b |\n|---|---|\n| 1 | 2 |\n\nAfter",
            "Para {$}5\n\n> quote\n\nAfter",
            "Para {$}5\n\n---\n\nAfter",
            "# Title {$}5\n\nBody\n\n## Section\n\n- a\n- b\n  - c\n\n1. one\n2. two\n\n***\n\nEnd"
        },
        ! (escSameQ[ # ] && escSameQ[ #, "Streaming" ]) &
    ],
    { },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Paths-Equivalent"
]

(* A larger document with several block types: *)
VerificationTest[
    NormalizeTextData /@ escPair[ "# Title {$}5\n\nBody\n\n## Section\n\n- a\n- b\n  - c\n\n1. one\n2. two\n\n***\n\nEnd" ],
    {
        x: {
            escSection[ "\"Title $5\"", "Title", 26 ],
            "\nBody\n",
            escSection[ "\"Section\"", "Section", 22 ],
            "\n",
            escItem[ "a" ],
            "\n",
            escItem[ "b" ],
            "\n",
            escSubitem[ "  ", "c" ],
            "\n1. one\n2. two\n",
            escDelimiter,
            "\nEnd"
        },
        x_
    },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Paths-Equivalent-Document"
]

(* The same for line breaks next to code blocks, think tags, fenced tables and tool calls, and for whitespace-delimited
   \[...\] math (compared with the same math written as $$...$$): *)
VerificationTest[
    Select[
        Join[
            { StringReplace[ #, "{$}" -> "\\$" ], StringReplace[ #, "{$}" -> "$" ] } & /@ {
                "Cost {$}5\n\n```wl\n1+1\n```\n\n- a",
                "Cost {$}5\n\n```wl\n1+1\n```\n\nText",
                "Cost {$}5\n\n```wl\n1+1\n```\n\n## After",
                "Before {$}5\n\n```python\nx\n```\n\nAfter",
                "Text {$}5:\n```wl\n1+1\n```",
                "1. Step {$}5\n   ```wl\n   1+1\n   ```\n2. Next",
                "Text {$}5:\n\n\n```wl\n1+1\n```",
                "Line one {$}5\n\n\n\n```wl\n1\n```\n\n\n\nLine two",
                "Text {$}5\n\n```wl\n1\n```\nText right after",
                "```wl\n1\n```\n```wl\n2\n```\n{$}5",
                "Text {$}5\n\n```wl\n1\n```\n\n```wl\n2\n```\n\nEnd",
                "```wl\n1\n```\n\n   After {$}5",
                "Text {$}5\r\n\r\n```wl\r\n1+1\r\n```\r\n\r\nAfter",
                "- item {$}5\n  ```wl\n  1\n  ```\n- next",
                "## Head {$}5\n```wl\n1\n```\nText",
                "> quote {$}5\n\n```wl\n1\n```\n\nAfter",
                "| a | b |\n|---|---|\n| {$}5 | 2 |\n\n```wl\n1\n```\n\nAfter",
                "Text {$}5\n\n---\n\n```wl\n1\n```",
                "**Bold {$}5**\n\n```wl\n1\n```",
                "Text `code` {$}5\n\n```wl\nx\n```\n\nMore `code`",
                "Intro {$}5\n\n```\n| a | b |\n|---|---|\n| 1 | 2 |\n```\n\nAfter",
                "Answer {$}5\n\n<think>more</think>\n\nEnd",
                "<think>thoughts</think>\n\nAnswer {$}5",
                "<think>a\n```wl\n1\n```\nb {$}5</think>\n\nAnswer",
                "<think>a {$}5\n\n```wl\n1\n```\n\nb</think>\n\nAnswer",
                "Price {$}5 <think>x</think> done",
                "{$}5\n<think>**bold**</think>\nafter",
                "```wl\n1\n```\n\n<think>t</think>\n\n{$}5",
                "<think>partial {$}5\n\n```wl\n1",
                "Before {$}5\n" <> escToolCallText <> "\n\n```wl\n1\n```\n\nAfter",
                "Text {$}5 and [link](https://example.com)\n\n```wl\n1\n```"
            },
            {
                { "Display \\[x^2\\] here", "Display $$x^2$$ here" },
                { "Formula:\n\n\\[x^2\\]\n\nDone", "Formula:\n\n$$x^2$$\n\nDone" },
                { "Here:\n\\[\n\\frac{a}{b}\n\\]\nDone", "Here:\n$$\n\\frac{a}{b}\n$$\nDone" },
                { "\\[a\\] and \\[b\\]", "$$a$$ and $$b$$" },
                { "- item \\[x^2\\] end", "- item $$x^2$$ end" },
                { "## Heading \\[x^2\\]", "## Heading $$x^2$$" }
            }
        ],
        Function[ pair,
            ! AllTrue[
                { "Finished", "Streaming" },
                Function[ status, SameQ @@ Map[ NormalizeTextData @ FormatMarkdown[ #, status ] &, pair ] ]
            ]
        ]
    ],
    { },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Paths-Equivalent-Spacing"
]

(* Both serialize to the same markdown: *)
VerificationTest[
    Select[
        {
            "Cost {$}5 and *x*",
            "## Heading {$}5\n\n- item\n\nText",
            "Text {$}5\n\n```wl\n1+1\n```",
            "Before {$}5\n" <> escToolCallText <> "\nAfter",
            escToolCallText <> "\nOops {$}5.\n/retry\n" <> escToolCallText <> "\nDone."
        },
        Apply[ UnsameQ ] @ Map[
            MarkdownRoundTrip,
            { StringReplace[ #, "{$}" -> "\\$" ], StringReplace[ #, "{$}" -> "$" ] }
        ] &
    ],
    { },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Paths-Same-Serialization"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Math Interactions*)

(* Escaped dollar signs don't start or end math: *)
VerificationTest[
    FormatMarkdown /@ { "\\$x$ not math", "\\$\\$x\\$\\$ literal", "Escaped \\$x+y\\$ is not math" },
    { { "$x$ not math" }, { "$$x$$ literal" }, { "Escaped $x+y$ is not math" } },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Math-Escaped-Dollars"
]

(* Escaped dollar signs and math in the same text, and an escaped backslash before math: *)
VerificationTest[
    FormatMarkdown /@ { "Price \\$5 and $x^2$ here", "\\\\$x^2$ after backslash" },
    {
        { "Price $5 and ", escTeX[ "x^2" ], " here" },
        { "\\", escTeX[ "x^2" ], " after backslash" }
    },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Math-Mixed"
]

(* Inside math, escapes go back to the TeX parser as backslash sequences, while escapes outside are removed: *)
VerificationTest[
    FormatMarkdown /@ { "Math $$a \\\\ b$$ end", "Math \\(a \\_ b\\) end \\*", "$\\alpha\\_1$ inline" },
    {
        { "Math ", escTeX[ "a \\\\ b" ], " end" },
        { "Math ", escTeX[ "a \\_ b" ], " end *" },
        { escTeX[ "\\alpha\\_1" ], " inline" }
    },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Math-TeX-Escapes"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*HTML Entities*)

(* HTML entities are decoded in escaped text too: *)
VerificationTest[
    FormatMarkdown /@ { "fish &amp; chips \\$5", "&lt;b&gt; and \\*", "&amp;\\$ mixed" },
    { { "fish & chips $5" }, { "<b> and *" }, { "&$ mixed" } },
    SameTest -> MatchQ,
    TestID   -> "Escapes-HTML-Entities"
]

(* A backslash from an HTML entity is a literal backslash, also in text with escapes (escapes are replaced before
   entities are decoded): *)
VerificationTest[
    FormatMarkdown /@ { "&#92;* entity", "&#92;* entity \\$5" },
    { { "\\* entity" }, { "\\* entity $5" } },
    SameTest -> MatchQ,
    TestID   -> "Escapes-HTML-Entity-Backslash"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Backslashes in Code and Boxes*)

(* Text that is Wolfram Language code keeps the backslashes of the code, like inline code: *)
VerificationTest[
    MarkdownRoundTrip /@ { "- Plot[Sin[\\[Theta]], {\\[Theta], 0, 2 Pi}]", "StringReplace[s, \"\\\\\" -> \"/\"]" },
    { "* ``Plot[Sin[\[Theta]], {\[Theta], 0, 2 Pi}]``", "``StringReplace[s, \"\\\\\" -> \"/\"]``" },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Text-WL-Code"
]

(* The tooltip of an image and the label of a link to an expression are strings in boxes: *)
VerificationTest[
    With[ { key = Last @ StringSplit[ MakeExpressionURI[ "k", Graphics @ Disk[ ] ], "://" | ")" ] },
        Cases[
            FormatMarkdown[ # <> key <> ")" ],
            TooltipBox[ _, label_ ] | TemplateBox[ { label_, _ }, "TextExpressionLink" ] :> label,
            Infinity
        ] & /@ { "![C:\\\\temp \\*](attachment://", "[C:\\\\temp \\*](expression://" }
    ],
    { { "\"C:\\\\temp *\"" }, { "\"C:\\\\temp *\"" } },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Image-Tooltip-Expression-Link"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Linear Syntax*)

(* A string can have embedded boxes (linear syntax). In a response they're shown as they were written: *)
VerificationTest[
    With[
        { string = "\!\(\*SuperscriptBox[\"x\", \"2\"]\)", text = "\\!\\(\\*SuperscriptBox[\"x\", \"2\"]\\)" },
        {
            NormalizeTextData @* FormatMarkdown /@ {
                "a " <> string <> " **" <> string <> "**",
                "- " <> string,
                "a `b " <> string <> "`",
                "```text\n" <> string <> "\n```"
            },
            NormalizeTextData @ FormatMarkdown[ "a " <> string, "Streaming" ],
            MarkdownRoundTrip[ "a " <> string ]
        } /. s_String :> RuleCondition @ StringReplace[ s, text -> "TEXT" ]
    ],
    {
        {
            { "a TEXT ", StyleBox[ "TEXT", FontWeight -> Bold ] },
            { escItem[ "TEXT" ] },
            { "a ", escInlineCode[ "b TEXT" ] },
            { _? (Not @* FreeQ[ Cell[ "TEXT", "ChatPreformatted", ___ ] ]) }
        },
        { "a TEXT" },
        "a TEXT"
    },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Linear-Syntax"
]

(* Headings, quotes and table cells have their text in boxes, where a backslash is written as two: *)
VerificationTest[
    With[
        { text = "a \\!\\(\\*SuperscriptBox[\"x\", \"2\"]\\)" },
        { boxes = ToBoxes @ text },
        Map[
            Function[ md, ! FreeQ[ FormatMarkdown @ md, boxes ] ],
            Flatten @ Outer[
                StringReplace[ #1, "TEXT" -> #2 ] &,
                { "## TEXT", "> TEXT", "| TEXT | b |\n|---|---|\n| c | d |", "| c | d |\n|---|---|\n| TEXT | b |" },
                { "a \!\(\*SuperscriptBox[\"x\", \"2\"]\)", StringReplace[ text, "\\" -> "\\\\" ] }
            ]
        ]
    ],
    { True .. },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Linear-Syntax-Boxes"
]

(* The characters are written the same way if they come from entities: *)
VerificationTest[
    FormatMarkdown @ "&#xF7C1;&#63433; &#xE9;",
    { "\\!\\( \[EAcute]" },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Linear-Syntax-HTML-Entities"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Serialization*)

(* CellToString escapes ` $ * _ # | in text again, so escaped characters serialize back to their escapes. A backslash
   and brackets are not escaped: *)
VerificationTest[
    MarkdownRoundTrip /@ {
        "a \\\\ b",
        "a \\` b",
        "a \\$ b",
        "a \\* b",
        "a \\_ b",
        "a \\# b",
        "a \\| b",
        "a \\[ b",
        "a \\] b"
    },
    { "a \\ b", "a \\` b", "a \\$ b", "a \\* b", "a \\_ b", "a \\# b", "a \\| b", "a [ b", "a ] b" },
    SameTest -> MatchQ,
    TestID   -> "Escapes-RoundTrip-Each-Character"
]

VerificationTest[
    MarkdownRoundTrip /@ {
        "**bold \\* star**",
        "*italic \\* star*",
        "\\*\\*not bold\\*\\*",
        "__bold \\_ under__",
        "\\*not italic\\* and *italic*"
    },
    {
        "**bold \\* star**",
        "*italic \\* star*",
        "\\*\\*not bold\\*\\*",
        "**bold \\_ under**",
        "\\*not italic\\* and *italic*"
    },
    SameTest -> MatchQ,
    TestID   -> "Escapes-RoundTrip-Emphasis"
]

VerificationTest[
    MarkdownRoundTrip /@ {
        "## Heading with \\*stars\\* and **bold**",
        "- \\*not italic\\* item\n- *italic* item",
        "\\# Not a heading",
        "[label \\*star\\*](https://example.com) end"
    },
    {
        "## Heading with \\*stars\\* and **bold**",
        "* \\*not italic\\* item\n* *italic* item",
        "\\# Not a heading",
        "[label \\*star\\*](https://example.com) end"
    },
    SameTest -> MatchQ,
    TestID   -> "Escapes-RoundTrip-Blocks-And-Links"
]

(* Inline code with markdown characters serializes as double-backtick code, and the code looks the same after a round
   trip. (The markdown characters in the code are currently escaped too, e.g. ``x\*y``, which is reported as a quirk, so
   backslashes are removed before comparing. Formatting unescapes them again, which is why the round trip works.) *)
VerificationTest[
    With[ { md = "Use `x*y` and `a|b` and `#x` and `$y` here" },
        { StringDelete[ MarkdownRoundTrip @ md, "\\" ], escReformat @ md === NormalizeTextData @ FormatMarkdown @ md }
    ],
    { "Use ``x*y`` and ``a|b`` and ``#x`` and ``$y`` here", True },
    SameTest -> MatchQ,
    TestID   -> "Escapes-RoundTrip-Inline-Code"
]

(* Think tag content is escaped too: *)
VerificationTest[
    MarkdownRoundTrip[ "<think>a \\* b</think>\n\nAnswer \\$5" ],
    "<think>\na \\* b\n</think>\n\nAnswer \\$5",
    SameTest -> MatchQ,
    TestID   -> "Escapes-RoundTrip-Thoughts"
]

(* Code block content is not escaped. Plain text code blocks serialize with their unescaped backslashes and the
   "Plaintext" language: *)
VerificationTest[
    MarkdownRoundTrip /@ { "```markdown\n\\*x\\* a\\\\b\n```", "```text\na\\\\b \\* c\n```" },
    { "```markdown\n\\*x\\* a\\\\b\n```", "```Plaintext\na\\b \\* c\n```" },
    SameTest -> MatchQ,
    TestID   -> "Escapes-RoundTrip-Code-Blocks"
]

(* Math serializes with its TeX escapes, and the text around it with markdown escapes: *)
VerificationTest[
    MarkdownRoundTrip[ "Math $$a \\_ b$$ and \\_" ],
    "Math $$a \\_ b$$ and \\_",
    SameTest -> MatchQ,
    TestID   -> "Escapes-RoundTrip-Math"
]

(* Formatting the serialized output again gives the same result: *)
VerificationTest[
    Select[
        {
            "Cost \\$5, \\*not italic\\*, **bold \\* star**, \\_x\\_, \\# hash, a \\| pipe, and \\`tick\\`.",
            "[label \\*star\\*](https://example.com) and `\\$x`",
            "<think>a \\* b</think>\n\nAnswer \\$5",
            "Text \\$5\n\n```wl\n1+1\n```\n\nAfter",
            "Literal backslash \\\\ here",
            "Math $$a \\_ b$$ and \\_",
            "- \\*not italic\\* item\n- *italic* item"
        },
        NormalizeTextData @ FormatMarkdown @ # =!= escReformat @ # &
    ],
    { },
    SameTest -> MatchQ,
    TestID   -> "Escapes-RoundTrip-Reformat-Stable"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Streaming*)

(* Escaped text without code blocks, math, or tool calls is formatted the same while streaming: *)
VerificationTest[
    Select[
        {
            "\\*not italic\\* and **bold \\* star**",
            "## H \\$5\n\n- a \\_b\\_\n\n> q \\#1",
            "[label \\*star\\*](https://example.com) and `\\$x`",
            "| a | b |\n|---|---|\n| \\$5 | x\\_y |"
        },
        FormatMarkdown[ #, "Streaming" ] =!= FormatMarkdown @ # &
    ],
    { },
    SameTest -> MatchQ,
    TestID   -> "Escapes-Streaming-Same-As-Finished"
]

(* :!CodeAnalysis::EndBlock:: *)
