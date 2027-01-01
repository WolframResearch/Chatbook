(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Initialization*)
VerificationTest[
    Needs[ "Wolfram`ChatbookTests`", FileNameJoin @ { DirectoryName[ $TestFileName ], "Common.wl" } ],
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

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*TeX Escapes*)

(* Inside math the escape belongs to TeX rather than markdown, so the backslash has to reach the TeX parser
   intact for it to render a literal dollar sign: *)
VerificationTest[
    FirstCase[
        FormatChatOutput[ "Here is some TeX: $$\\$123.45 / \\$6.78$$" ],
        TemplateBox[ as_Association, "TeXAssistantTemplate" ] :> as,
        $Failed,
        Infinity
    ],
    KeyValuePattern @ {
        "input" -> "\\$123.45 / \\$6.78",
        "boxes" -> FormBox[ RowBox @ { "$123.45", "/", "$6.78" }, TraditionalForm ],
        "state" -> "Boxes"
    },
    SameTest -> MatchQ,
    TestID   -> "TeX-Escaped-Dollar"
]

(* The same holds for the other characters markdown escapes: *)
VerificationTest[
    FirstCase[
        FormatChatOutput[ "$$a \\_ b \\# c$$" ],
        TemplateBox[ as_Association, "TeXAssistantTemplate" ] :> as,
        $Failed,
        Infinity
    ],
    KeyValuePattern @ {
        "input" -> "a \\_ b \\# c",
        "boxes" -> FormBox[
            RowBox @ { StyleBox[ "a", "TI" ], "_", StyleBox[ "b", "TI" ], "#", StyleBox[ "c", "TI" ] },
            TraditionalForm
        ],
        "state" -> "Boxes"
    },
    SameTest -> MatchQ,
    TestID   -> "TeX-Escaped-Underscore-And-Hash"
]

VerificationTest[
    FirstCase[
        FormatChatOutput[ "Before \\[x^2\\] after" ],
        TemplateBox[ as_Association, "TeXAssistantTemplate" ] :> as,
        $Failed,
        Infinity
    ],
    KeyValuePattern @ {
        "input" -> "x^2",
        "state" -> "Boxes"
    },
    SameTest -> MatchQ,
    TestID   -> "TeX-Whitespace-Delimited-Brackets"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*TeX Serialization*)

(* Formatted assistant math as it is stored in a chat notebook serializes back to the TeX it was created from: *)
VerificationTest[
    CellToString @ Cell[
        TextData @ {
            "The value of ",
            Cell @ BoxData @ FormBox[
                TemplateBox[
                    <|
                        "boxes"  -> FormBox[ RowBox @ { "sin", StyleBox[ "x", "TI" ] }, TraditionalForm ],
                        "errors" -> { },
                        "input"  -> "\\sin{x}",
                        "state"  -> "Boxes"
                    |>,
                    "TeXAssistantTemplate"
                ],
                TraditionalForm
            ],
            " is shown."
        },
        "ChatOutput"
    ],
    "The value of $$\\sin{x}$$ is shown.",
    SameTest -> MatchQ,
    TestID   -> "TeX-Serialization-Stored-Boxes"
]

(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::PrivateContextSymbol:: *)

(* Display and inline math (including math nested in other formatting) use their stored TeX, so serializing them does
   not need serializeTraditionalForm: *)
VerificationTest[
    Module[ { count = 0, strings },
        strings = Block[
            { Wolfram`Chatbook`Serialization`Private`serializeTraditionalForm = (count++; "EXPORTED") & },
            CellToString /@ {
                Cell[
                    FormatChatOutput[
                        "Then $$\\int_0^1 x^2 \\, dx = \\frac{1}{3}$$ and \\(a+b\\) follow, with $\\sin{x}$ too."
                    ][[ 1, 1 ]],
                    "ChatOutput"
                ],
                Cell[ FormatChatOutput[ "- item with $\\alpha$ math" ][[ 1, 1 ]], "ChatOutput" ]
            }
        ];
        { strings, count }
    ],
    {
        {
            "Then $$\\int_0^1 x^2 \\, dx = \\frac{1}{3}$$ and $$a+b$$ follow, with $$\\sin{x}$$ too.",
            "* item with $$\\alpha$$ math"
        },
        0
    },
    SameTest -> MatchQ,
    TestID   -> "TeX-Serialization-Skips-TeX-Export"
]

(* The same holds for math in tables and headings: *)
VerificationTest[
    Module[ { count = 0, strings },
        strings = Block[
            { Wolfram`Chatbook`Serialization`Private`serializeTraditionalForm = (count++; "EXPORTED") & },
            CellToString @ Cell[ FormatChatOutput[ # ][[ 1, 1 ]], "ChatOutput" ] & /@ {
                "| a | b |\n|---|---|\n| $z^2$ | $\\frac{1}{2}$ |",
                "### Heading with $\\pi r^2$\n\nmore"
            }
        ];
        { strings, count }
    ],
    {
        {
            _String? (StringContainsQ[ "| $$z^2$$ | $$\\frac{1}{2}$$ |" ]),
            "### Heading with $$\\pi r^2$$\n\nmore"
        },
        0
    },
    SameTest -> MatchQ,
    TestID   -> "TeX-Serialization-Table-And-Heading"
]

(* TeX boxes that do not have their TeX source still go through serializeTraditionalForm: *)
VerificationTest[
    Module[ { count = 0, string },
        string = Block[
            { Wolfram`Chatbook`Serialization`Private`serializeTraditionalForm = (count++; "EXPORTED") & },
            CellToString @ Cell[
                TextData @ {
                    "Old ",
                    Cell @ BoxData @ FormBox[
                        TemplateBox[
                            <| "boxes" -> FormBox[ "x", TraditionalForm ], "state" -> "Boxes" |>,
                            "TeXAssistantTemplate"
                        ],
                        TraditionalForm
                    ],
                    " box"
                },
                "ChatOutput"
            ]
        ];
        { string, count }
    ],
    { "Old EXPORTED box", 1 },
    SameTest -> MatchQ,
    TestID   -> "TeX-Serialization-Without-Input"
]

(* Other TraditionalForm boxes are written as they are, without exporting them to "TeXFragment" (which gave no LaTeX
   for them, and started a front end in a kernel without one). The text of a formula doesn't depend on where it was
   seen first, and a formula with line breaks keeps its lines (the export gave only the LaTeX line separator for it): *)
VerificationTest[
    With[ { formula = FormBox[ RowBox @ { SuperscriptBox[ StyleBox[ "q", "TI" ], "3" ], "+", FractionBox[ "1", "2" ] }, TraditionalForm ] },
        Block[ { ExportString = Function[ Null, Throw[ "exported", "ExportString" ], HoldAll ] },
            Catch[
                CellToString /@ {
                    Cell[ TextData @ { "Code ", Cell[ BoxData @ formula, "InlineFormula" ] }, "Text" ],
                    Cell[ TextData @ { "Typed ", Cell @ BoxData @ formula, " here" }, "Text" ],
                    Cell[ TextData @ { "Code ", Cell[ BoxData @ formula, "InlineFormula" ] }, "Text" ],
                    Cell[ BoxData @ FormBox[ RowBox @ { "a", "\n", "b" }, TraditionalForm ], "DisplayFormula" ]
                },
                "ExportString"
            ]
        ]
    ],
    { "Code ``q^3 + (1/2)``", "Typed ``q``^3 + (1/2) here", "Code ``q^3 + (1/2)``", "a\nb" },
    SameTest -> MatchQ,
    TestID   -> "TeX-Serialization-No-TeX-Export"
]

(* The math prompt is requested every time the math is serialized, not only the first time: *)
VerificationTest[
    Table[
        Block[ { Wolfram`Chatbook`Prompting`Private`$collectedPromptComponents = <| |> },
            CellToString @ Cell[ FormatChatOutput[ "Math $y^3$ here" ][[ 1, 1 ]], "ChatOutput" ];
            KeyExistsQ[ Wolfram`Chatbook`Prompting`Private`$collectedPromptComponents, "Math" ]
        ],
        2
    ],
    { True, True },
    SameTest -> MatchQ,
    TestID   -> "TeX-Serialization-Math-Prompt"
]

(* :!CodeAnalysis::EndBlock:: *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Markdown Escapes*)

(* Outside of math the backslash only marks the escape, so it is dropped instead of being kept: *)
VerificationTest[
    FormatChatOutput[ "Cost: \\$5 and \\$6" ],
    RawBoxes @ Cell @ TextData @ { "Cost: $5 and $6" },
    SameTest -> MatchQ,
    TestID   -> "Markdown-Escaped-Dollar"
]

(* Escapes have to be restored before inline code is formatted. Otherwise the escape sentinel is still
   embedded in the string when the symbol name is looked up, so the code renders as ordinary inline code
   instead of resolving to a documentation link: *)
VerificationTest[
    FormatChatOutput[ "Try `\\$Failed` next" ],
    RawBoxes @ Cell @ TextData @ {
        "Try ",
        Cell @ BoxData @ TemplateBox[ { "$Failed", "paclet:ref/$Failed", _String }, "TextRefLink" ],
        " next"
    },
    SameTest -> MatchQ,
    TestID   -> "Markdown-Escaped-Dollar-In-Inline-Code"
]

(* Text right before a code block is still formatted as markdown when the response contains an escape: *)
VerificationTest[
    Cases[
        FormatChatOutput[ "## Heading\n\n- Item\n\n---\n\nCost: \\$5\n\n```wl\n1 + 1\n```" ],
        Cell[ _, style: "InlineSection"|"InlineItem"|"MarkdownDelimiter"|"ChatCodeBlock", ___ ] :> style,
        Infinity
    ],
    { "InlineSection", "InlineItem", "MarkdownDelimiter", "ChatCodeBlock" },
    SameTest -> MatchQ,
    TestID   -> "Markdown-Escaped-Blocks-Before-Code-Block"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Markdown Emphasis*)

(* Underscores inside words (e.g. tool names) do not mark emphasis: *)
VerificationTest[
    FormatChatOutput[ "Use the wolfram_language_evaluator tool with snake__case__name or x___y___z." ],
    RawBoxes @ Cell @ TextData @ { "Use the wolfram_language_evaluator tool with snake__case__name or x___y___z." },
    SameTest -> MatchQ,
    TestID   -> "Markdown-Intraword-Underscores"
]

VerificationTest[
    FormatChatOutput[ "Some _italic_, __bold__, and ___both___ text (_in parentheses_)." ],
    RawBoxes @ Cell @ TextData @ {
        "Some ",
        StyleBox[ "italic", FontSlant -> Italic ],
        ", ",
        StyleBox[ "bold", FontWeight -> Bold ],
        ", and ",
        StyleBox[ "both", FontWeight -> Bold, FontSlant -> Italic ],
        " text (",
        StyleBox[ "in parentheses", FontSlant -> Italic ],
        ")."
    },
    SameTest -> MatchQ,
    TestID   -> "Markdown-Underscore-Emphasis"
]

(* Underscores inside words are not escaped when serialized, since they can't mark emphasis: *)
VerificationTest[
    CellToString /@ {
        Cell[ FormatChatOutput[ "Use the wolfram_language_evaluator tool." ][[ 1, 1 ]], "ChatOutput" ],
        Cell[ "Rename my__var to _private or __init__", "Text" ]
    },
    { "Use the wolfram_language_evaluator tool.", "Rename my__var to \\_private or \\_\\_init\\_\\_" },
    SameTest -> MatchQ,
    TestID   -> "Markdown-Intraword-Underscores-Serialization"
]

(* Asterisks can still mark emphasis inside words: *)
VerificationTest[
    FormatChatOutput[ "un*frigging*believable" ],
    RawBoxes @ Cell @ TextData @ { "un", StyleBox[ "frigging", FontSlant -> Italic ], "believable" },
    SameTest -> MatchQ,
    TestID   -> "Markdown-Intraword-Asterisks"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Inline Documentation Links*)

(* Models sometimes wrap a documentation link in backticks. The link is what was meant, so it renders as a
   link rather than as code displaying the markdown verbatim: *)
VerificationTest[
    FormatChatOutput[ "See `[Table](paclet:ref/Table)` for details" ],
    RawBoxes @ Cell @ TextData @ {
        "See ",
        Cell @ BoxData @ TemplateBox[ { "Table", "paclet:ref/Table", _String }, "TextRefLink" ],
        " for details"
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Code-Ref-Link"
]

(* The same holds when the symbol name inside the link was escaped: *)
VerificationTest[
    FormatChatOutput[ "See `[\\$Failed](paclet:ref/\\$Failed)` for details" ],
    RawBoxes @ Cell @ TextData @ {
        "See ",
        Cell @ BoxData @ TemplateBox[ { "$Failed", "paclet:ref/$Failed", _String }, "TextRefLink" ],
        " for details"
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Code-Ref-Link-Escaped-Name"
]

(* Only a self-referential link is rewritten this way. A label that disagrees with the reference carries
   information that the link alone would lose, so it stays as code: *)
VerificationTest[
    FormatChatOutput[ "See `[Foo](paclet:ref/Bar)` for details" ],
    RawBoxes @ Cell @ TextData @ {
        "See ",
        Cell[
            BoxData @ TemplateBox[
                { Cell[ "[Foo](paclet:ref/Bar)", Background -> None ] },
                "ChatCodeInlineTemplate"
            ],
            "ChatCodeActive"
        ],
        " for details"
    },
    SameTest -> MatchQ,
    TestID   -> "Inline-Code-Ref-Link-Mismatched-Name"
]

(* Combination of link around the function head and escaped brackets around the arguments. *)
VerificationTest[
    Cases[
        FormatChatOutput[ "In Wolfram Language, use [Factorial2](paclet:ref/Factorial2)\\[42\\]." ],
        s_String /; StringContainsQ[ s, "[42]" ] :> s,
        Infinity
    ],
    { "[42]." },
    SameTest -> MatchQ,
    TestID   -> "Markdown-Escaped-Brackets-After-Link"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*ASCII art versus tool calls*)

VerificationTest[
    StringReplace[
        FirstCase[ FormatChatOutput[ "/\\\\_/\\\\\n( o.o )\n > ^ <" ], s_String :> s, $Failed, Infinity ],
        "\r\n" -> "\n"
    ],
    "/\\_/\\\n( o.o )\n > ^ <",
    SameTest -> MatchQ,
    TestID   -> "Markdown-ASCII-Art-Backslashes"
]

VerificationTest[
    ToCharacterCode /@ StringReplace[
        Cases[
            FormatChatOutput[ "```text\n /\\\\_/\\\\\\\\\n( o.o )\n > ^ <\n```" ],
            Cell[ code_, "ChatPreformatted", ___ ] :> code,
            Infinity
        ],
        "\r\n" -> "\n"
    ],
    ToCharacterCode /@ { " /\\_/\\\\\n( o.o )\n > ^ <" },
    SameTest -> MatchQ,
    TestID   -> "Markdown-TextFence-Unescapes-ASCII-Art"
]

VerificationTest[
    StringReplace[
        Cases[
            FormatChatOutput[ "```python\nprint('\\\\')\n```" ],
            Cell[ code_, "ExternalLanguage", ___ ] :> code,
            Infinity
        ],
        "\r\n" -> "\n"
    ],
    { "print('\\\\')" },
    SameTest -> MatchQ,
    TestID   -> "Markdown-CodeFence-Preserves-Code-Backslashes"
]

VerificationTest[
    Cases[
        FormatChatOutput[ "/\\\\_/\\\\\n( o.o )\n > ^ <" ],
        Cell[ _, "InlineToolCall", ___ ],
        Infinity
    ],
    { },
    SameTest -> MatchQ,
    TestID   -> "Markdown-ASCII-Art-Not-ToolCall"
]

VerificationTest[
    Cases[
        FormatChatOutput[ "/external-tool.v1\n{}\nRESULT\nok\nENDRESULT(abc123)" ],
        Cell[ _, "InlineToolCall", ___ ],
        Infinity
    ],
    { _Cell },
    SameTest -> MatchQ,
    TestID   -> "Markdown-External-Slash-ToolCall"
]

VerificationTest[
    ToCharacterCode @ StringReplace[
        FirstCase[
            FormatChatOutput[ "<thinking>/\\\\_/\\\\\n( o.o )\n > ^ <</thinking>" ],
            TemplateBox[ { text_, _, ___ }, "ThoughtsOpener" ] :> CellToString @ Cell[ text, "Text" ],
            $Failed,
            Infinity
        ],
        "\r\n" -> "\n"
    ],
    (* Thoughts are formatted as markdown, so escaped backslashes are displayed the same way as in chat output: *)
    ToCharacterCode @ "/\\_/\\\n( o.o )\n > ^ <",
    SameTest -> MatchQ,
    TestID   -> "Thinking-Preserves-ASCII-Art"
]

VerificationTest[
    FirstCase[
        FormatChatOutput[ "<THINKING>fish &amp; chips /\\\\_/\\\\</THINKING>" ],
        TemplateBox[ { text_, _, ___ }, "ThoughtsOpener" ] :> CellToString @ Cell[ text, "Text" ],
        $Failed,
        Infinity
    ],
    "fish & chips /\\_/\\",
    SameTest -> MatchQ,
    TestID   -> "Thinking-Escapes-Ignore-Case-And-Import-HTML"
]

VerificationTest[
    Cases[
        FormatChatOutput[
            "Sure:\n\n```text\n /\\\\_/\\\\\\\\\n( o.o )\n > ^ <\n```\n\nAnother one:\n\n```text\n /\\\\_/\\\\  \n( -.- ) \n > ~ <\n```"
        ],
        TextData[ data_ ] :> Replace[
            data,
            { ___, "Sure: \n", _Cell, "\nAnother one: \n", _Cell, ___ } :> True
        ],
        Infinity
    ],
    { True },
    SameTest -> MatchQ,
    TestID   -> "Markdown-TextFence-Block-Separators"
]

VerificationTest[
    Cases[
        FormatChatOutput[ "Here is some code:\n\n```text\n1+1\n```" ],
        TextData[ { "Here is some code: \n", Cell[ _, "ChatCodeBlock", ___ ] } ] :> True,
        Infinity
    ],
    { True },
    SameTest -> MatchQ,
    TestID   -> "Markdown-TextFence-Text-Before-Code"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Tool Calls with Escaped Markdown*)

(* An escaped character anywhere in the response must not split up tool calls whose results contain code blocks
   (e.g. documentation search results), and the raw tool call text is kept as is: *)
VerificationTest[
    With[
        {
            toolCall = StringJoin[
                "/doc_search\nmessages\n/exec\nRESULT\nSee ``\\$MessageGroups``:\n",
                "```wl\nIn[1]:= Quiet[1/0]\n```\nENDRESULT(abc123)"
            ]
        },
        Cases[
            FormatChatOutput[ toolCall <> "\nThe price is \\$5." ],
            Cell[ _, "InlineToolCall", ___, TaggingRules -> KeyValuePattern[ "ToolCall" -> s_String ], ___ ] :>
                s === toolCall,
            Infinity
        ]
    ],
    { True },
    SameTest -> MatchQ,
    TestID   -> "Markdown-Escaped-ToolCall-Code-Block-Result"
]

(* Escapes are only removed from the text around tool calls, not from the tool call itself: *)
VerificationTest[
    With[ { toolCall = "/wl\nStringReplace[s, \"\\\\$\" -> \"\"]\n/exec\nRESULT\nOut[1]= x\nENDRESULT(abc123)" },
        Cases[
            FormatChatOutput[ toolCall <> "\nCost \\$5." ],
            Cell[ _, "InlineToolCall", ___, TaggingRules -> KeyValuePattern[ "ToolCall" -> s_String ], ___ ] :>
                s === toolCall,
            Infinity
        ]
    ],
    { True },
    SameTest -> MatchQ,
    TestID   -> "Markdown-Escaped-ToolCall-Raw-Text"
]

(* Tool calls keep the same line breaks around them as they do in text without escapes: *)
VerificationTest[
    With[
        {
            toolCalls = StringJoin[
                "/wl\n1+1\n/exec\nRESULT\n```wl\nIn[1]:= 1+1\n```\nOut[1]= 2\nENDRESULT(abc123)\n\n\n",
                "/wl\n2+2\n/exec\nRESULT\nOut[1]= 4\nENDRESULT(def456)\n"
            ]
        },
        UnwrapWorkGroups @ FormatChatOutput[ "Cost " <> # <> "5:\n\n" <> toolCalls <> "Done." ][[ 1, 1, 1 ]] & /@ { "\\$", "$" }
    ],
    {
        { "Cost $5: \n", Cell[ _, "InlineToolCall", ___ ], "\n", Cell[ _, "InlineToolCall", ___ ], "\nDone." },
        { "Cost $5: \n", Cell[ _, "InlineToolCall", ___ ], "\n", Cell[ _, "InlineToolCall", ___ ], "\nDone." }
    },
    SameTest -> MatchQ,
    TestID   -> "Markdown-Escaped-ToolCall-Line-Breaks"
]

(* A bad tool call is discarded by /retry, and escapes are still handled in the discarded text: *)
VerificationTest[
    With[
        {
            boxes = FormatChatOutput @ StringJoin[
                "/wl\n1+1\n/exec\nRESULT\n```wl\nIn[1]:= 1+1\n```\nOut[1]= error\nENDRESULT(abc123)\n",
                "Oops, that cost \\$5.\n/retry\n",
                "/wl\n2+2\n/exec\nRESULT\nOut[1]= 4\nENDRESULT(def456)\nCost \\$5."
            ]
        },
        {
            UnwrapWorkGroups @ boxes[[ 1, 1, 1 ]],
            (* The discarded material is compressed until it's viewed: *)
            FirstCase[
                boxes,
                HoldPattern @ BaseDecode[ b64_String ] :> BinaryDeserialize @ BaseDecode @ b64,
                $Failed,
                Infinity
            ]
        }
    ],
    {
        { Cell[ _, "DiscardedMaterial", ___ ], "\n", Cell[ _, "InlineToolCall", ___ ], "\nCost $5." },
        Column[ { RawBoxes @ Cell[ TextData @ { Cell[ _, "InlineToolCall", ___ ], "\nOops, that cost $5." }, ___ ] }, ___ ]
    },
    SameTest -> MatchQ,
    TestID   -> "Markdown-Escaped-ToolCall-Retry"
]

(* Consecutive discarded tool calls are grouped into a single opener, with one row per tool call: *)
VerificationTest[
    With[
        {
            boxes = FormatChatOutput @ StringJoin[
                "/wl\n0\n/exec\nRESULT\nOut[1]= 0\nENDRESULT(aaa111)\nBad one.\n/retry\n",
                "/wl\n1\n/exec\nRESULT\nOut[1]= 1\nENDRESULT(bbb222)\nBad two.\n/retry\n",
                "/wl\n2\n/exec\nRESULT\nOut[1]= 2\nENDRESULT(ccc333)\nDone."
            ]
        },
        {
            Count[ boxes, Cell[ _, "DiscardedMaterial", ___ ], Infinity ],
            FirstCase[
                boxes,
                HoldPattern @ BaseDecode[ b64_String ] :> BinaryDeserialize @ BaseDecode @ b64,
                $Failed,
                Infinity
            ]
        }
    ],
    {
        1,
        Column[
            {
                RawBoxes @ Cell[ TextData @ { Cell[ _, "InlineToolCall", ___ ], "\nBad one." }, ___ ],
                RawBoxes @ Cell[ TextData @ { Cell[ _, "InlineToolCall", ___ ], "\nBad two." }, ___ ]
            },
            ___
        ]
    },
    SameTest -> MatchQ,
    TestID   -> "Discarded-ToolCalls-Grouped"
]

(* Tool calls give the template the name of their "ToolIconCall<name>" resource, falling back to the generic icon: *)
VerificationTest[
    Union @ Cases[
        FormatChatOutput @ StringJoin[
            "TOOLCALL: web_fetcher\n{\n\t\"url\":\"https://example.com\"\n}\nENDARGUMENTS\nENDTOOLCALL\nRESULT\nok\nENDRESULT(abcd1234)\n\n",
            "TOOLCALL: made_up_tool\n{\n\t\"x\":\"1\"\n}\nENDARGUMENTS\nENDTOOLCALL\nRESULT\nok\nENDRESULT(efgh5678)\n\nDone."
        ],
        TemplateBox[ { name_String, __ }, "ChatToolCall", ___ ] :> name,
        Infinity
    ],
    { "GenericTool", "WebFetcher" },
    SameTest -> MatchQ,
    TestID   -> "ToolCall-Opener-Icons"
]

(* Front-end-evaluated tool call buttons (in the stylesheet's "ChatToolCall" and "ChatToolCallPending" templates)
   return Null, otherwise the front end reports 'Could not process unknown packet "True"' each time one is toggled: *)
VerificationTest[
    Union @ Cases[
        Cases[
            Import[ FileNameJoin @ { ParentDirectory @ DirectoryName @ $TestFileName, "FrontEnd", "StyleSheets", "Chatbook.nb" }, "NB" ],
            Cell[ StyleData[ "ChatToolCall" | "ChatToolCallPending" ], ___ ],
            Infinity
        ],
        ButtonBox[ ___, ButtonFunction :> f_, ___, Evaluator -> None, ___ ] :> MatchQ[ HoldComplete @ f, HoldComplete[ _; Null ] ],
        Infinity
    ],
    { True },
    SameTest -> MatchQ,
    TestID   -> "ToolCall-Opener-Null-ButtonFunction"
]

(* The tool call templates work while the main kernel is busy (e.g. while the response streams) or has quit: everything
   they evaluate themselves runs in the front end or its "System" kernel. Only the input and output (#3, #4) may have
   dynamic content that needs the main kernel. It's updated asynchronously, otherwise opening a tool call waits for the
   main kernel. *)
(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::UnscopedObjectError:: *)
VerificationTest[
    $toolCallStyles = Cases[
        Import[ FileNameJoin @ { ParentDirectory @ DirectoryName @ $TestFileName, "FrontEnd", "StyleSheets", "Chatbook.nb" }, "NB" ],
        Cell[ StyleData[ "ChatToolCall" | "ChatToolCallPending" ], ___ ],
        Infinity
    ];
    {
        Length @ $toolCallStyles,
        Union @ Cases[ $toolCallStyles, ( DynamicBox | Dynamic )[ _, opts___ ] :> Lookup[ { opts }, Evaluator, Automatic ], Infinity ],
        Union @ Cases[ $toolCallStyles, ButtonBox[ ___, Evaluator -> e_, ___ ] :> e, Infinity ],
        Count[ $toolCallStyles, StyleBox[ Slot[ 3 | 4 ], ___, DynamicBoxOptions -> { SynchronousUpdating -> False }, ___ ], Infinity ]
    },
    { 2, { "System", None }, { None }, 3 },
    SameTest -> MatchQ,
    TestID   -> "ToolCall-Templates-No-Main-Kernel"
]

(* A pending tool call can be opened while its tool is evaluated: its open view has the input (#3) and a progress
   indicator for the output. The progress indicators are only in explicitly selected panes (the front end keeps
   animating content in a hidden default pane): *)
VerificationTest[
    With[ { pending = FirstCase[ $toolCallStyles, Cell[ StyleData[ "ChatToolCallPending" ], ___ ] ] },
        {
            Cases[ pending, PaneSelectorBox[ { r: (True|False -> _).. }, ___ ] :> { r }[[ All, 1 ]], Infinity ],
            Count[ pending, TagBox[ _, "ChatbookActiveToolProgress" ], Infinity ],
            Cases[ pending, PaneSelectorBox[ panes_List, _, default: Except[ _Rule ], ___ ] :> default, Infinity ],
            Cases[
                pending,
                PaneSelectorBox[ { False -> closed_, True -> open_ }, ___ ] :> {
                    Count[ closed, TagBox[ _, "ChatbookActiveToolProgress" ], Infinity ],
                    Count[ open, TagBox[ _, "ChatbookActiveToolProgress" ], Infinity ],
                    ! FreeQ[ open, Slot[ 3 ] ]
                },
                Infinity
            ]
        }
    ],
    { { { False, True } }, 2, { }, { { 1, 1, True } } },
    SameTest -> MatchQ,
    TestID   -> "ToolCall-Pending-Template-Opens"
]

(* The Raw tab shows the tool call string from the last argument of the template (see makeToolCallTemplate): *)
VerificationTest[
    Sort @ Cases[
        $toolCallStyles,
        Cell[ StyleData[ name_ ], args___ ] :> { name, Cases[ { args }, HoldPattern @ Replace[ Slot[ n_ ], _ ] :> n, Infinity ] }
    ],
    { { "ChatToolCall", { 6 } }, { "ChatToolCallPending", { 4 } } },
    SameTest -> MatchQ,
    TestID   -> "ToolCall-Raw-Tab-Argument-GH#2138"
]
(* :!CodeAnalysis::EndBlock:: *)

(* A FEPrivate` expression among the primitives of a graphic isn't evaluated: it's drawn as an invalid directive (the
   chevrons were black, and the front end reported 'FEPrivate`If[...] is not a Graphics primitive or directive'). So a row
   has a chevron with a fixed color for each of its own colors, which is selected by the row's FontColor: *)
VerificationTest[
    {
        Union @ Cases[ $toolCallStyles, GraphicsBox[ { c_, ___ }, ___ ] :> Head @ Unevaluated @ c, Infinity ],
        Cases[
            $toolCallStyles,
            StyleBox[
                GridBox[
                    { {
                        StyleBox[ _, TemplateBoxOptions -> { DisplayFunction -> Dynamic[
                            _[ _, { FEPrivate`If[ _[ _, d_ ], _GraphicsBox, FEPrivate`If[ _[ _, h_ ], _GraphicsBox, _GraphicsBox ] ] } ],
                            ___
                        ] } ],
                        ___
                    } },
                    ___
                ],
                FontColor -> Dynamic[ FEPrivate`If[ _, FEPrivate`If[ _, _, hover_ ], default_ ], ___ ],
                ___
            ] :> { d, h } === { default, hover },
            Infinity
        ]
    },
    { { LightDarkSwitched }, { True, True, True, True, True, True } },
    SameTest -> MatchQ,
    TestID   -> "ToolCall-Chevron-Dynamic-Color"
]

(* The rows have no DynamicModule. When the front end deleted a cell with a "System" Dynamic in one, e.g. for New Chat in
   the assistant window, it asked the main kernel for the module's variables, which opened the Messages window: *)
VerificationTest[
    With[
        {
            templates = Cases[
                Import[ FileNameJoin @ { ParentDirectory @ DirectoryName @ $TestFileName, "FrontEnd", "StyleSheets", "Chatbook.nb" }, "NB" ],
                Cell[
                    StyleData @ Alternatives[
                        "ChatToolCall", "ChatToolCallPending",
                        "ChatWorkGroupHeader", "ChatWorkGroupActiveHeader", "ChatWorkGroupHide",
                        "ThoughtsOpener", "ThinkingOpener"
                    ],
                    ___
                ],
                Infinity
            ]
        },
        { Length @ templates, FreeQ[ templates, DynamicModuleBox ] }
    ],
    { 7, True },
    SameTest -> MatchQ,
    TestID   -> "Row-Templates-No-DynamicModule-GH#1924"
]

(* The templates of finished tool calls, thoughts and work groups have no DynamicBoxes either. The front end lays out the
   cell again for each of them when an answer is copied, which could take minutes (see dynamicTemplateBox): *)
VerificationTest[
    With[
        {
            templates = Cases[
                Import[ FileNameJoin @ { ParentDirectory @ DirectoryName @ $TestFileName, "FrontEnd", "StyleSheets", "Chatbook.nb" }, "NB" ],
                Cell[
                    StyleData @ Alternatives[
                        "ChatToolCall", "ChatWorkGroupHeader", "ChatWorkGroupHide", "ThoughtsOpener", "ThinkingOpener", "EmptyThoughts"
                    ],
                    ___
                ],
                Infinity
            ]
        },
        (* OptionsPattern[ ] leaves out the DynamicBox[ boxes_, ___ ] pattern in the code of thoughtsRowLabel: *)
        { Length @ templates, Cases[ templates, DynamicBox[ _, OptionsPattern[ ] ], Infinity ] }
    ],
    { 6, { } },
    SameTest -> MatchQ,
    TestID   -> "Finished-Templates-No-DynamicBox-GH#2228"
]

(* dynamicTemplateBox is drawn like a DynamicBox, also when it uses the slots of the template that it's in: *)
VerificationTest[
    UsingFrontEnd @ First @ MathLink`CallFrontEnd @ FrontEnd`ExportPacket[
        Cell[
            BoxData @ TemplateBox[
                { "Tool" },
                "DynamicTemplateBoxTest",
                DisplayFunction -> Function @ Evaluate @ Wolfram`Chatbook`Common`dynamicTemplateBox[
                    FEPrivate`StringJoin[ "Used ", #1 ],
                    Evaluator -> None
                ]
            ],
            "Text"
        ],
        "PlainText"
    ],
    "Used Tool",
    SameTest -> MatchQ,
    TestID   -> "DynamicTemplateBox-Slots-GH#2228"
]

(* The thoughts templates are built from the tool call parts, so the same rules apply: buttons return Null, and everything
   the templates evaluate runs in the front end or its "System" kernel. Only finished thoughts can be opened, and the
   progress indicator of streaming thoughts (which dynamicProgressIndicatorQ relies on) isn't in a hidden default pane.
   "ThinkingOpener" boxes saved by earlier versions have no preview (#4), so they're drawn with their label (#2) and can be
   opened: *)
(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::UnscopedObjectError:: *)
VerificationTest[
    $thoughtsStyles = KeySort @ Association @ Cases[
        Import[ FileNameJoin @ { ParentDirectory @ DirectoryName @ $TestFileName, "FrontEnd", "StyleSheets", "Chatbook.nb" }, "NB" ],
        cell: Cell[ StyleData[ name: "ThoughtsOpener" | "EmptyThoughts" | "StreamingThoughts" | "ThinkingOpener" ], ___ ] :>
            name -> cell,
        Infinity
    ];
    {
        Keys @ $thoughtsStyles,
        Union @ Cases[
            $thoughtsStyles,
            ButtonBox[ ___, ButtonFunction :> f_, ___, Evaluator -> None, ___ ] :> MatchQ[ HoldComplete @ f, HoldComplete[ _; Null ] ],
            Infinity
        ],
        Union @ Cases[
            $thoughtsStyles,
            ( DynamicBox | Dynamic )[ _, opts: OptionsPattern[ ] ] :> Lookup[ { opts }, Evaluator, Automatic ],
            Infinity
        ],
        Union @ Cases[ $thoughtsStyles, ButtonBox[ ___, Evaluator -> e_, ___ ] :> e, Infinity ],
        ! FreeQ[ #, _ButtonBox ] & /@ $thoughtsStyles,
        Count[ #, TagBox[ _, "ChatbookActiveToolProgress" ], Infinity ] & /@ $thoughtsStyles,
        Cases[ $thoughtsStyles, PaneSelectorBox[ panes_List, _, default: Except[ _Rule ], ___ ] :> default, Infinity ],
        (* A named argument, since a slot pattern in a pure function would be one of its slots: *)
        Map[ Function[ style, Union @ Cases[ style, Slot[ n_ ] :> n, Infinity ] ], $thoughtsStyles ]
    },
    {
        { "EmptyThoughts", "StreamingThoughts", "ThinkingOpener", "ThoughtsOpener" },
        { True },
        { "System", None },
        { None },
        <| "EmptyThoughts" -> False, "StreamingThoughts" -> False, "ThinkingOpener" -> True, "ThoughtsOpener" -> True |>,
        <| "EmptyThoughts" -> 0, "StreamingThoughts" -> 1, "ThinkingOpener" -> 0, "ThoughtsOpener" -> 0 |>,
        { },
        <| "EmptyThoughts" -> { 2 }, "StreamingThoughts" -> { 1 }, "ThinkingOpener" -> { 1, 2 }, "ThoughtsOpener" -> { 1, 2, 4 } |>
    },
    SameTest -> MatchQ,
    TestID   -> "Thoughts-Templates-Like-Tool-Calls"
]

(* The streaming and collapsed rows show the preview; the expanded row shows the duration and thoughts. *)
VerificationTest[
    {
        ! FreeQ[ $thoughtsStyles[ "StreamingThoughts" ], Slot[ 1 ] ],
        Cases[
            $thoughtsStyles[ "ThoughtsOpener" ],
            PaneSelectorBox[ { False -> closed_, True -> open_ }, ___ ] :>
                { ! FreeQ[ closed, Slot[ 4 ] ], ! FreeQ[ open, Slot[ 2 ] ], ! FreeQ[ open, Slot[ 1 ] ] },
            Infinity
        ],
        And @@ ( ! FreeQ[ #, "ThoughtsIcon" ] & /@ Values @ $thoughtsStyles )
    },
    { True, { { True, True, True } }, True },
    SameTest -> MatchQ,
    TestID   -> "Thoughts-Labels-And-Icon"
]

(* The brain takes the row's font color in both themes. The chevron has its own resting color and shares the
   label's hover and pressed colors. Check the generated templates, including the live and finished group headers. *)
VerificationTest[
    Module[ { groups, interactive, static, states, chevrons, normal, caret, hover, pressed },
        groups = Cases[
            Import[ FileNameJoin @ { ParentDirectory @ DirectoryName @ $TestFileName, "FrontEnd", "StyleSheets", "Chatbook.nb" }, "NB" ],
            Cell[ StyleData[ "ChatWorkGroupHeader" | "ChatWorkGroupActiveHeader" ], ___ ],
            Infinity
        ];
        interactive = Join[ groups, Lookup[ $thoughtsStyles, { "ThoughtsOpener", "ThinkingOpener" } ] ];
        static = Lookup[ $thoughtsStyles, { "EmptyThoughts", "StreamingThoughts" } ];
        states[ style_ ] := DeleteDuplicates @ Cases[
            style,
            Dynamic[ FEPrivate`If[ _, FEPrivate`If[ CurrentValue[ "MouseButtonTest" ], p_, h_ ], d_ ], ___ ] :> { d, h, p },
            Infinity
        ];
        chevrons[ style_ ] := DeleteDuplicates @ Cases[
            style,
            FEPrivate`If[ FEPrivate`SameQ[ _, d_ ], box1_, FEPrivate`If[ FEPrivate`SameQ[ _, h_ ], box2_, box3_ ] ] :>
                { d -> box1[[ 1, 1 ]], h -> box2[[ 1, 1 ]], box3[[ 1, 1 ]] },
            Infinity
        ];
        normal  = LightDarkSwitched[ GrayLevel[ 0.5342 ], GrayLevel[ 0.651 ] ];
        caret   = LightDarkSwitched[ GrayLevel[ 0.6728 ], GrayLevel[ 0.5859 ] ];
        hover   = LightDarkSwitched[ GrayLevel[ 0.749 ], GrayLevel[ 0.8 ] ];
        pressed = LightDarkSwitched[ GrayLevel[ 0.537 ], GrayLevel[ 0.667 ] ];
        And[
            Length @ groups === 2,
            AllTrue[ interactive, states[ # ] === { { normal, hover, pressed } } & ],
            AllTrue[ interactive, chevrons[ # ] === { { normal -> caret, hover -> hover, pressed } } & ],
            AllTrue[ static, Cases[ #, StyleBox[ _GridBox, ___, FontColor -> c_, ___ ] :> c, Infinity ] === { normal } & ],
            Count[
                $thoughtsStyles,
                { _StyleBox | _GraphicsBox, PaneBox[ icon_, ___ ], ___ } /; ! FreeQ[
                    icon,
                    HoldPattern @ FEPrivate`FrontEndResource[ "ChatbookExpressions", "ThoughtsIcon" ][ CurrentValue[ FontColor ] ]
                ],
                Infinity
            ] === 6
        ]
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "Thoughts-And-WorkGroup-Colors"
]

VerificationTest[
    With[
        { icon = Get @ FileNameJoin @ { ParentDirectory @ DirectoryName @ $TestFileName, "Developer", "Resources", "FrontEndResources", "ToolIcons", "ThoughtsIcon.wl" } },
        With[ { boxes = icon @ GrayLevel[ 0.5342 ] },
            { Head @ boxes, ! FreeQ[ boxes, _FilledCurveBox ], ! FreeQ[ boxes, _DiskBox ], ! FreeQ[ boxes, GrayLevel[ 0.5342 ] ] }
        ]
    ],
    { GraphicsBox, True, True, True },
    SameTest -> MatchQ,
    TestID   -> "Thoughts-Brain-Resource"
]
(* :!CodeAnalysis::EndBlock:: *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Placeholders*)

(* Placeholder["description"] in WL code gets its StandardForm typesetting so it displays as a proper placeholder
   instead of plain code: *)
VerificationTest[
    FirstCase[
        StringToBoxes[ "data = Placeholder[\"your data\"];\ndoTheThing[data]", "WL" ],
        TagBox[ b_FrameBox, "Placeholder" ] :> b,
        $Failed,
        Infinity
    ],
    FrameBox[ "\"your data\"" ],
    SameTest -> MatchQ,
    TestID   -> "Placeholder-Boxes"
]

(* Placeholder allows arbitrary label expressions, so these are formatted too by wrapping the already-parsed
   label boxes (avoiding a ToExpression round trip that could create symbols with unwanted contexts): *)
VerificationTest[
    FirstCase[
        StringToBoxes[ "DateListPlot[Placeholder[your data]]", "WL" ],
        TagBox[ b_FrameBox, "Placeholder" ] :> b,
        $Failed,
        Infinity
    ],
    FrameBox @ RowBox @ { "your", " ", "data" },
    SameTest -> MatchQ,
    TestID   -> "Placeholder-Expression-Label"
]

(* String labels can contain escaped quotes: *)
VerificationTest[
    FirstCase[
        StringToBoxes[
            "data = Placeholder[\"{{\\\"Feb 12 2026\\\", 10}, {\\\"Mar 05 2026\\\", 14}, ...}\"];\nDateListPlot[data]",
            "WL"
        ],
        TagBox[ b_FrameBox, "Placeholder" ] :> b,
        $Failed,
        Infinity
    ],
    FrameBox[ "\"{{\\\"Feb 12 2026\\\", 10}, {\\\"Mar 05 2026\\\", 14}, ...}\"" ],
    SameTest -> MatchQ,
    TestID   -> "Placeholder-Escaped-Quotes"
]

(* Placeholder takes at most one argument, so empty or multiple arguments are not valid labels and are left as-is: *)
VerificationTest[
    StringToBoxes[ "f[Placeholder[a, b], Placeholder[]]", "WL" ],
    boxes_ /; FreeQ[ boxes, TagBox[ _, "Placeholder", ___ ] ],
    SameTest -> MatchQ,
    TestID   -> "Placeholder-Invalid-Arguments-Unchanged"
]

(* The full formatting path renders the placeholder in finished chat output: *)
VerificationTest[
    FirstCase[
        FormatChatOutput[ "```wl\ndata = Placeholder[\"your data\"];\ndoTheThing[data]\n```\n" ],
        TagBox[ b_FrameBox, "Placeholder" ] :> b,
        $Failed,
        Infinity
    ],
    FrameBox[ "\"your data\"" ],
    SameTest -> MatchQ,
    TestID   -> "Placeholder-Formatted-Output"
]

(* While streaming, code is rendered from plain strings, so the placeholder appears as embedded linear syntax: *)
VerificationTest[
    Position[
        FormatChatOutput[
            "```wl\ndata = Placeholder[\"your data\"];\ndoTheThing[data]\n```\n",
            <| "Status" -> "Streaming" |>
        ],
        s_String /; StringContainsQ[ s, "TagBox" ] && StringContainsQ[ s, "Placeholder" ]
    ],
    { __ },
    SameTest -> MatchQ,
    TestID   -> "Placeholder-Streaming"
]

(* A placeholder that has not finished streaming in yet is still rendered: *)
VerificationTest[
    Position[
        FormatChatOutput[ "```wl\ndata = Placeholder[\"your da", <| "Status" -> "Streaming" |> ],
        s_String /; StringContainsQ[ s, "TagBox" ] && StringContainsQ[ s, "Placeholder" ]
    ],
    { __ },
    SameTest -> MatchQ,
    TestID   -> "Placeholder-Streaming-Partial"
]

(* Serializing the formatted boxes back to text for the LLM recovers the original code instead of losing the
   Placeholder head: *)
VerificationTest[
    CellToString @ Cell[
        BoxData @ RowBox @ { "data", "=", TagBox[ FrameBox[ "\"your data\"" ], "Placeholder" ], ";" },
        "Input"
    ],
    "```wl\ndata = Placeholder[\"your data\"];\n```",
    SameTest -> MatchQ,
    TestID   -> "Placeholder-Serialization-RoundTrip"
]

(* Expression labels round-trip through serialization as well: *)
VerificationTest[
    CellToString @ Cell[
        BoxData @ RowBox @ { "DateListPlot", "[", TagBox[ FrameBox @ RowBox @ { "your", " ", "data" }, "Placeholder" ], "]" },
        "Input"
    ],
    "```wl\nDateListPlot[Placeholder[your data]]\n```",
    SameTest -> MatchQ,
    TestID   -> "Placeholder-Serialization-RoundTrip-Expression-Label"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Code Folding*)
VerificationTest[
    (* The code and the label of each fold in formatted boxes: *)
    foldedCode[ boxes_ ] := Cases[
        boxes,
        InterpretationBox[
            DynamicModuleBox[ _, TemplateBox[ { _, label_, ___ }, "IconizedObject", ___ ], ___ ],
            code_,
            ___
        ] :> { HoldComplete @ code, label },
        Infinity
    ];

    $optionsLabel = StyleBox[ "\"options\"", "IconizedCustomName", ___ ];
    ,
    Null,
    SameTest -> MatchQ,
    TestID   -> "CodeFolding-Definitions"
]

(* Code that's folded with an <Iconize> tag is displayed like an iconized selection in a notebook, with the code as its
   interpretation: *)
VerificationTest[
    foldedCode @ StringToBoxes[
        "Plot[Sin[x], {x, 0, 10}, <Iconize label='options'>PlotStyle -> Red, Filling -> Axis</Iconize>]",
        "WL"
    ],
    { { HoldComplete @ Sequence[ PlotStyle -> Red, Filling -> Axis ], $optionsLabel } },
    SameTest -> MatchQ,
    TestID   -> "CodeFolding-Boxes"
]

(* The label is optional: *)
VerificationTest[
    foldedCode @ StringToBoxes[ "Total[<Iconize>Range[100]</Iconize>]", "WL" ],
    { { HoldComplete @ Range[ 100 ], Except[ _StyleBox ] } },
    SameTest -> MatchQ,
    TestID   -> "CodeFolding-No-Label"
]

(* Without a label, the icon shows the head of the code if that's a symbol. Other code has the icon of a sequence: *)
VerificationTest[
    foldedCode @ StringToBoxes[
        "{<Iconize>Range[10]</Iconize>, <Iconize>f[x][y]</Iconize>, <Iconize>Evaluate[{1, 2}]</Iconize>}",
        "WL"
    ],
    {
        { HoldComplete @ Range[ 10 ], RowBox @ { "Range", __ } },
        { HoldComplete[ f[ x ][ y ] ], "SequenceIcon" },
        { HoldComplete @ Evaluate @ { 1, 2 }, "SequenceIcon" }
    },
    SameTest -> MatchQ,
    TestID   -> "CodeFolding-Heads"
]

(* The label can be in either kind of quotes, and has HTML entities: *)
VerificationTest[
    foldedCode @ StringToBoxes[ "{<Iconize label=\"a > b\">1</Iconize>, <iconize label='it&apos;s'>2</iconize>}", "WL" ],
    { { HoldComplete[ 1 ], StyleBox[ "\"a > b\"", __ ] }, { HoldComplete[ 2 ], StyleBox[ "\"it's\"", __ ] } },
    SameTest -> MatchQ,
    TestID   -> "CodeFolding-Label"
]

(* A fold inside of a fold is only its code: *)
VerificationTest[
    foldedCode @ StringToBoxes[
        "f[<Iconize label='outer'>{1, <Iconize label='inner'>2, 3</Iconize>}, <Iconize>4</Iconize></Iconize>, 5]",
        "WL"
    ],
    { { HoldComplete @ Sequence[ { 1, 2, 3 }, 4 ], StyleBox[ "\"outer\"", __ ] } },
    SameTest -> MatchQ,
    TestID   -> "CodeFolding-Nested"
]

(* The formatted code evaluates the same as the code that was folded, including code that's spread over several lines: *)
VerificationTest[
    ToExpression[
        StringToBoxes[
            "{\n    1,\n    <Iconize label='more'>\n        2,\n        3\n    </Iconize>,\n    2 * <Iconize>1 + 1</Iconize>\n}",
            "WL"
        ],
        StandardForm
    ],
    { 1, 2, 3, 4 },
    SameTest -> MatchQ,
    TestID   -> "CodeFolding-Evaluation"
]

(* Statements on separate lines stay separate statements, although a line break inside of brackets doesn't end one: *)
VerificationTest[
    foldedCode @ StringToBoxes[ "<Iconize label='setup'>\na = 1 (* one *)\nb = 2;\nf[x_] :=\n    x\n</Iconize>;\na + b", "WL" ],
    { { HoldComplete[ a = 1; b = 2; f[ x_ ] := x ], _ } },
    SameTest -> MatchQ,
    TestID   -> "CodeFolding-Statements"
]

(* The lines of one expression stay together, also in code that has statements: *)
VerificationTest[
    First @ First @ foldedCode @ StringToBoxes[ "f[<Iconize label='formula'>\n" <> # <> "\n</Iconize>, x]", "WL" ] & /@ {
        "3 x^2\n+ 2 x\n- 5 == 0",
        "u v +\nu Cos[0]\n  v w",
        "a = u\n  + v;\nb = 2\n++b"
    },
    { HoldComplete[ 3 x^2 + 2 x - 5 == 0 ], HoldComplete[ u v + u Cos[ 0 ] v w ], HoldComplete[ a = u + v; b = 2; ++b ] },
    SameTest -> MatchQ,
    TestID   -> "CodeFolding-MultilineExpressions"
]

(* Code after a fold that ends with a semicolon is another statement, also if a comment follows the semicolon, and
   nothing is added where no code follows: *)
VerificationTest[
    ToExpression[ StringToBoxes[ #, "WL" ], StandardForm, HoldComplete ] & /@ {
        "Module[{a}, <Iconize label='setup'>a = 1;</Iconize>\n a + 1]",
        "Module[{a, b}, <Iconize label='setup'>a = 1; (* one *)\nb = 2; (* two *)</Iconize>\n a + b]",
        "{<Iconize>a = 1;</Iconize>, 2}"
    },
    {
        HoldComplete @ Module[ { a }, (a = 1;); a + 1 ],
        HoldComplete @ Module[ { a, b }, (a = 1; b = 2;); a + b ],
        HoldComplete @ { a = 1;, 2 }
    },
    SameTest -> MatchQ,
    TestID   -> "CodeFolding-Semicolon"
]

(* A link in a fold is its expression, also if that has strings with linear syntax or isn't available anymore: *)
VerificationTest[
    With[ { data = Table[ "\!\(\*SubscriptBox[\(x\), \(" <> ToString @ i <> "\)]\)", { i, 3 } ] },
        foldedCode @ StringToBoxes[ "Length[<Iconize label='options'>" <> # <> "</Iconize>]", "WL" ] & /@ {
            MakeExpressionURI @ data,
            "![data](expression://content-zzzzz)"
        }
    ],
    { { { HoldComplete @ { __String }, $optionsLabel } }, { { HoldComplete @ _Failure, $optionsLabel } } },
    SameTest -> MatchQ,
    TestID   -> "CodeFolding-Links"
]

(* Tags in strings and comments are text, also inside of a fold: *)
VerificationTest[
    foldedCode @ StringToBoxes[ "{\"<Iconize>1</Iconize>\", (* <Iconize> *) <Iconize>\"</Iconize>\"</Iconize>}", "WL" ],
    { { HoldComplete[ "</Iconize>" ], _ } },
    SameTest -> MatchQ,
    TestID   -> "CodeFolding-Strings"
]

(* Code that can't be folded is displayed without the tag: code with embedded boxes, code that isn't complete, a link to
   an object whose summary box can't be read, and code with a label that isn't a string: *)
VerificationTest[
    With[ { large = MakeExpressionURI[ "large", Interpolation @ RandomReal[ 1, 10^5 ] ] },
        Map[
            Function[ code,
                With[ { boxes = StringToBoxes[ code, "WL" ] },
                    { foldedCode @ boxes, FreeQ[ boxes, _String? (StringContainsQ[ "conize" | "foldedCode" ]) ] }
                ]
            ],
            {
                "{<Iconize label='math'>\\!\\(x\\^2\\)</Iconize>, <Iconize label='open'>f[1</Iconize>]}",
                "f[<Iconize label='data'>" <> large <> "</Iconize>]",
                "Wolfram`Chatbook`Common`foldedCode[f[x], 1]"
            }
        ]
    ],
    { { { }, True }, { { }, True }, { { }, True } },
    SameTest -> MatchQ,
    TestID   -> "CodeFolding-Not-Folded"
]

(* Chats that were saved before the tag was used have code that was folded with IconizedObject: *)
VerificationTest[
    foldedCode @ StringToBoxes[
        "f[IconizedObject[Sequence[PlotStyle -> Red, Filling -> Axis], \"options\"], IconizedObject[1, 2]]",
        "WL"
    ],
    {
        { HoldComplete @ Sequence[ PlotStyle -> Red, Filling -> Axis ], $optionsLabel },
        { HoldComplete @ Sequence[ 1, 2 ], Except[ _StyleBox ] }
    },
    SameTest -> MatchQ,
    TestID   -> "CodeFolding-Saved-Chats"
]

(* The full formatting path folds code in finished chat output: *)
VerificationTest[
    foldedCode @ FormatChatOutput[
        "```wl\nPlot[Sin[x], {x, 0, 10}, <Iconize label='options'>PlotStyle -> Red, Filling -> Axis</Iconize>]\n```\n"
    ],
    { { HoldComplete @ Sequence[ PlotStyle -> Red, Filling -> Axis ], $optionsLabel } },
    SameTest -> MatchQ,
    TestID   -> "CodeFolding-Formatted-Output"
]

(* While streaming, a fold is hidden behind an icon, up to the end of the code until the tag is closed: *)
VerificationTest[
    Table[
        Cases[
            FormatChatOutput[ "```wl\nPlot[Sin[x], {x, 0, 10}, " <> rest, <| "Status" -> "Streaming" |> ],
            s_String /; StringStartsQ[ s, "Plot[Sin[x], {x, 0, 10}, " ] :> {
                StringContainsQ[ s, "TemplateBox" ~~ __ ~~ "\"IconizedObject\"" ],
                StringFreeQ[ s, "<" | "PlotStyle" ],
                StringEndsQ[ s, "];\nmore" ]
            },
            Infinity
        ],
        {
            rest,
            {
                "<Iconize",
                "<Iconize label='options'>PlotStyle -> Red, Fill",
                "<Iconize label='options'>PlotStyle -> Red, Filling -> Axis</Iconize>];\nmore"
            }
        }
    ],
    { { { True, True, False } }, { { True, True, False } }, { { True, True, True } } },
    SameTest -> MatchQ,
    TestID   -> "CodeFolding-Streaming"
]

(* Serializing the formatted boxes back to text for the LLM gives the code that it wrote: *)
VerificationTest[
    With[
        {
            code = "{<Iconize label='it&apos;s'>PlotStyle -> Red, Filling -> Axis</Iconize>, <Iconize>Range[100]</Iconize>, \
<Iconize label='setup'>a = 1; b = 2;</Iconize>}"
        },
        CellToString @ Cell[ BoxData @ StringToBoxes[ code, "WL" ], "Input" ] === "```wl\n" <> code <> "\n```"
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "CodeFolding-Serialization-RoundTrip"
]

(* Turning off the formatting of a reply gives long folded code in full, since a link is no use after the session: *)
VerificationTest[
    With[ { code = "```wl\ndata = <Iconize label='data'>" <> ToString @ Range[ 1000 ] <> "</Iconize>\n```" },
        Wolfram`Chatbook`Actions`Private`toggleFormatting0 @ Cell[
            TextData @ Wolfram`Chatbook`Common`reformatTextData @ code,
            "ChatOutput"
        ] === Cell[ code, "ChatOutput" ]
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "CodeFolding-ToggleFormatting"
]

(* A model without prompt cache optimization gets its reply from the formatted cell. It has the folded code in full, but
   data from a link is a link again: *)
VerificationTest[
    With[ { options = StringRiffle[ Table[ "PlotStyle -> {Red, Thickness[" <> ToString @ i <> "]}", { i, 100 } ], ", " ] },
        Map[
            Function[ code,
                With[ { text = "```wl\nf[<Iconize label='options'>" <> code <> "</Iconize>]\n```" },
                    StringReplace[
                        CellToChatMessage[
                            Cell[ TextData @ Wolfram`Chatbook`Common`reformatTextData @ text, "ChatOutput" ],
                            <| "PromptCacheOptimization" -> False |>
                        ][ "Content" ],
                        { options -> "OPTIONS", "![{" ~~ Shortest[ __ ] ~~ "}](expression://content-" ~~ WordCharacter.. ~~ ")" -> "LINK" }
                    ]
                ]
            ],
            { options, MakeExpressionURI @ RandomReal[ 1, 3000 ] }
        ]
    ],
    { "```wl\nf[<Iconize label='options'>OPTIONS</Iconize>]\n```", "```wl\nf[<Iconize label='options'>LINK</Iconize>]\n```" },
    SameTest -> MatchQ,
    TestID   -> "CodeFolding-ChatHistory"
]

(* Expressions that the user iconized are given in the same way. Without an interpretation there is only the label: *)
VerificationTest[
    With[ { boxes = ToBoxes @ Iconize[ { 1, 2, 3 }, "data" ] },
        CellToString @ Cell[ BoxData @ #, "Input" ] & /@ { boxes, FirstCase[ boxes, _TemplateBox, None, Infinity ] }
    ],
    {
        "```wl\n<Iconize label='data'>{1, 2, 3}</Iconize>\n```",
        "```wl\n<Iconize label='data'>\[Ellipsis]</Iconize>\n```"
    },
    SameTest -> MatchQ,
    TestID   -> "CodeFolding-Serialization-Iconized"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Color Swatches*)

(* Color constructors with literal numeric arguments get their StandardForm typesetting, so they display as interactive
   color swatches instead of plain code: *)
VerificationTest[
    StringToBoxes[ "RGBColor[1, 0, 0]", "WL" ],
    TemplateBox[ KeyValuePattern[ "color" -> RGBColor[ 1, 0, 0 ] ], "RGBColorSwatchTemplate", ___ ],
    SameTest -> MatchQ,
    TestID   -> "ColorSwatch-RGBColor"
]

(* Every supported color model is converted: *)
VerificationTest[
    Cases[
        StringToBoxes[
            "{CMYKColor[0, 1, 1, 0], GrayLevel[0.5], Hue[0.3], LABColor[50, 20, 30], LCHColor[50, 20, 30], LUVColor[50, 20, 30], XYZColor[0.5, 0.5, 0.5]}",
            "WL"
        ],
        TemplateBox[ KeyValuePattern[ "color" -> color_ ], name_String, ___ ] :> { name, color },
        Infinity
    ],
    {
        { "CMYKColorSwatchTemplate"     , CMYKColor[ 0, 1, 1, 0 ]   },
        { "GrayLevelColorSwatchTemplate", GrayLevel[ 0.5 ]          },
        { "HueColorSwatchTemplate"      , Hue[ 0.3 ]                },
        { "LABColorSwatchTemplate"      , LABColor[ 50, 20, 30 ]    },
        { "LCHColorSwatchTemplate"      , LCHColor[ 50, 20, 30 ]    },
        { "LUVColorSwatchTemplate"      , LUVColor[ 50, 20, 30 ]    },
        { "XYZColorSwatchTemplate"      , XYZColor[ 0.5, 0.5, 0.5 ] }
    },
    SameTest -> MatchQ,
    TestID   -> "ColorSwatch-All-Color-Models"
]

(* LightDarkSwitched and ThemeColor typeset to their own template boxes rather than a "...ColorSwatchTemplate": *)
VerificationTest[
    Cases[
        StringToBoxes[ "{LightDarkSwitched[RGBColor[1, 0, 0], RGBColor[0, 1, 0]], LightDarkSwitched[RGBColor[1, 0, 0]]}", "WL" ],
        TemplateBox[ as_Association, name_String, ___ ] :> { name, as },
        Infinity
    ],
    {
        { "LightDarkSwitched" , KeyValuePattern @ { "light" -> RGBColor[ 1, 0, 0 ], "dark" -> RGBColor[ 0, 1, 0 ] } },
        { "LightDarkSwitched1", KeyValuePattern[ "light" -> RGBColor[ 1, 0, 0 ] ] }
    },
    SameTest -> MatchQ,
    TestID   -> "ColorSwatch-LightDarkSwitched"
]

VerificationTest[
    Cases[
        StringToBoxes[ "{ThemeColor[\"Background\"], ThemeColor[{0.3 -> \"Foreground\", 0.7 -> \"Background\"}]}", "WL" ],
        TemplateBox[ as_Association, name_String, ___ ] :> { name, as },
        Infinity
    ],
    {
        { "ThemeColor"       , KeyValuePattern[ "name" -> "Background" ] },
        { "ThemeColorBlended", KeyValuePattern @ { "frac1" -> 0.3, "name1" -> "Foreground", "frac2" -> 0.7, "name2" -> "Background" } }
    },
    SameTest -> MatchQ,
    TestID   -> "ColorSwatch-ThemeColor"
]

(* Swatches are substituted in place inside larger expressions: *)
VerificationTest[
    StringToBoxes[ "Graphics[{RGBColor[1, 0, 0], Disk[]}]", "WL" ],
    RowBox @ {
        "Graphics",
        "[",
        RowBox @ {
            "{",
            RowBox @ {
                TemplateBox[ KeyValuePattern[ "color" -> RGBColor[ 1, 0, 0 ] ], "RGBColorSwatchTemplate", ___ ],
                ",",
                RowBox @ { "Disk", "[", "]" }
            },
            "}"
        },
        "]"
    },
    SameTest -> MatchQ,
    TestID   -> "ColorSwatch-Nested-In-Expression"
]

(* Arguments that are not literal numbers (symbols, patterns, unevaluated expressions) do not typeset as swatches in the
   front end either, so the code is left as-is: *)
VerificationTest[
    StringToBoxes[ "{RGBColor[Red, Green, Blue], Hue[N[1/3]], RGBColor[1, 0], Cases[expr, RGBColor[r_, g_, b_]]}", "WL" ],
    boxes_ /; FreeQ[ boxes, _TemplateBox ],
    SameTest -> MatchQ,
    TestID   -> "ColorSwatch-Non-Numeric-Arguments-Unchanged"
]

(* When a color is not converted, special boxes inside its arguments are still formatted: *)
VerificationTest[
    StringToBoxes[ "RGBColor[Placeholder[\"red\"], 0, 0]", "WL" ],
    RowBox @ { "RGBColor", "[", RowBox @ { TagBox[ FrameBox[ "\"red\"" ], "Placeholder" ], ",", "0", ",", "0" }, "]" },
    SameTest -> MatchQ,
    TestID   -> "ColorSwatch-Inner-Special-Boxes-Still-Formatted"
]

(* The full formatting path renders swatches in finished chat output, both in code and in sandbox output rows: *)
VerificationTest[
    Cases[
        FormatChatOutput[ "```wl\nIn[1]:= RGBColor[1, 0, 0]\nOut[1]= RGBColor[1, 0, 0]\n```\n" ],
        Cell[ BoxData[ swatch_TemplateBox ], style: "ChatCode"|"Output", ___ ] :> { style, swatch },
        Infinity
    ],
    {
        { "ChatCode", TemplateBox[ KeyValuePattern[ "color" -> RGBColor[ 1, 0, 0 ] ], "RGBColorSwatchTemplate", ___ ] },
        { "Output"  , TemplateBox[ KeyValuePattern[ "color" -> RGBColor[ 1, 0, 0 ] ], "RGBColorSwatchTemplate", ___ ] }
    },
    SameTest -> MatchQ,
    TestID   -> "ColorSwatch-Formatted-Output"
]

(* Serializing the formatted boxes back to text for the LLM recovers the original code: *)
VerificationTest[
    CellToString @ Cell[
        BoxData @ StringToBoxes[ "{RGBColor[1, 0, 0], Hue[0.3], GrayLevel[0.5]}", "WL" ],
        "Output"
    ],
    "```wl\n{RGBColor[1, 0, 0], Hue[0.3], GrayLevel[0.5]}\n```",
    SameTest -> MatchQ,
    TestID   -> "ColorSwatch-Serialization-RoundTrip"
]

(* LightDarkSwitched and ThemeColor, including their one-argument and blended variants, round-trip as well: *)
VerificationTest[
    CellToString @ Cell[
        BoxData @ StringToBoxes[
            "{LightDarkSwitched[RGBColor[1, 0, 0], RGBColor[0, 1, 0]], LightDarkSwitched[RGBColor[1, 0, 0]], ThemeColor[\"Background\"], ThemeColor[{0.3 -> \"Foreground\", 0.7 -> \"Background\"}]}",
            "WL"
        ],
        "Output"
    ],
    "```wl\n{LightDarkSwitched[RGBColor[1, 0, 0], RGBColor[0, 1, 0]], LightDarkSwitched[RGBColor[1, 0, 0]], ThemeColor[\"Background\"], ThemeColor[{0.3 -> \"Foreground\", 0.7 -> \"Background\"}]}\n```",
    SameTest -> MatchQ,
    TestID   -> "ColorSwatch-Serialization-RoundTrip-LightDarkSwitched-ThemeColor"
]

(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::PrivateContextSymbol:: *)

(* Those template boxes have precomputed serialization rules, so they do not need the front end stylesheet lookup that
   undeclared template boxes fall back to: *)
VerificationTest[
    Wolfram`Chatbook`Serialization`Private`$templateBoxRules[ #1 ][ #2 ] & @@@ {
        { "LightDarkSwitched" , <| "light" -> RGBColor[ 1, 0, 0 ], "dark" -> RGBColor[ 0, 1, 0 ] |> },
        { "LightDarkSwitched1", <| "light" -> RGBColor[ 1, 0, 0 ] |> },
        { "ThemeColor"        , <| "name" -> "Background" |> },
        { "ThemeColorBlended" , <| "frac1" -> 0.3, "name1" -> "Foreground", "frac2" -> 0.7, "name2" -> "Background" |> }
    },
    {
        "LightDarkSwitched[RGBColor[1, 0, 0], RGBColor[0, 1, 0]]",
        "LightDarkSwitched[RGBColor[1, 0, 0]]",
        "ThemeColor[\"Background\"]",
        "ThemeColor[{0.3 -> \"Foreground\", 0.7 -> \"Background\"}]"
    },
    SameTest -> MatchQ,
    TestID   -> "ColorSwatch-Serialization-Precomputed-Rules"
]

(* :!CodeAnalysis::EndBlock:: *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Dynamic Attachments*)

(* Each insertion of dynamic content needs fresh boxes. Reusing cached Manipulate boxes aliases their generated
   DynamicModule identities, so a second reference to the same expression does not work independently: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Formatting`Private`$boxCache = <| |> },
        With[ { uri = MakeExpressionURI @ Manipulate[ x, { x, 0, 1 } ] },
            FormatChatOutput @ StringRiffle[ { uri, uri }, "\n\n" ]
        ];
        Wolfram`Chatbook`Formatting`Private`$boxCache
    ],
    <| |>,
    SameTest -> MatchQ,
    TestID   -> "Manipulate-Boxes-Are-Not-Cached"
]

(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::PrivateContextSymbol:: *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Dynamic Progress Indicators*)
VerificationTest[
    Wolfram`Chatbook`Formatting`Private`activeToolProgressIndicator[ ],
    RawBoxes @ TagBox[ _, "ChatbookActiveToolProgress" ],
    SameTest -> MatchQ,
    TestID   -> "ActiveToolProgressIndicator-Tagged"
]

VerificationTest[
    Block[
        {
            Wolfram`Chatbook`$ChatHandlerData =
                <| "ChatNotebookSettings" -> <| "ToolMethod" -> "Textual" |> |>
        },
        Wolfram`Chatbook`SendChat`Private`dynamicProgressIndicatorQ[ "Streaming text", "Formatted text" ]
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "DynamicProgressIndicator-OrdinaryText"
]

(* A pending tool call already shows progress: the "ChatToolCallPending" template, or the cloud's opener with a tagged
   progress indicator: *)
VerificationTest[
    Block[
        {
            Wolfram`Chatbook`$ChatHandlerData =
                <| "ChatNotebookSettings" -> <| "ToolMethod" -> "Textual" |> |>
        },
        {
            Wolfram`Chatbook`SendChat`Private`dynamicProgressIndicatorQ[
                "Partial tool call",
                RawBoxes @ TagBox[ "Progress", "ChatbookActiveToolProgress" ]
            ],
            Wolfram`Chatbook`SendChat`Private`dynamicProgressIndicatorQ[
                "Partial tool call",
                RawBoxes @ Cell @ TextData @ { Cell[ BoxData @ TemplateBox[ { "GenericTool", "T", "\"in\"" }, "ChatToolCallPending" ], "InlineToolCall" ] }
            ]
        }
    ],
    { False, False },
    SameTest -> MatchQ,
    TestID   -> "DynamicProgressIndicator-ActiveTool"
]

(* Streaming thoughts already show progress in their "StreamingThoughts" box, but closed thoughts don't: *)
VerificationTest[
    Block[
        {
            Wolfram`Chatbook`$ChatHandlerData = <| "ChatNotebookSettings" -> <| "ToolMethod" -> "Textual" |> |>,
            Wolfram`Chatbook`Common`$thinkingStart   = None,
            Wolfram`Chatbook`Common`$thinkingEnd     = None,
            Wolfram`Chatbook`Common`$resultCellCache = <| |>
        },
        Map[
            Wolfram`Chatbook`SendChat`Private`dynamicProgressIndicatorQ[ #, FormatChatOutput[ #, <| "Status" -> "Streaming" |> ] ] &,
            { "<think>Still going", "<think>Done</think>\nAnswer" }
        ]
    ],
    { False, True },
    SameTest -> MatchQ,
    TestID   -> "DynamicProgressIndicator-StreamingThoughts"
]

VerificationTest[
    Block[
        {
            Wolfram`Chatbook`$ChatHandlerData =
                <| "ChatNotebookSettings" -> <| "ToolMethod" -> "Textual" |> |>
        },
        Wolfram`Chatbook`SendChat`Private`dynamicProgressIndicatorQ[ "", "" ]
    ],
    False,
    SameTest -> MatchQ,
    TestID   -> "DynamicProgressIndicator-EmptyContent"
]

(* Block clears the definitions of the two functions and restores them afterwards. (ClearAll inside of
   Internal`InheritedBlock does not: the definitions given here stayed for the rest of the session, so that no response
   was taken to have a tool call with the simple method, and every response with the other methods.) *)
VerificationTest[
    Block[
        {
            Wolfram`Chatbook`SendChat`Private`simpleToolFreeQ,
            Wolfram`Chatbook`SendChat`Private`toolFreeQ0
        },
        Wolfram`Chatbook`SendChat`Private`simpleToolFreeQ[ _String ] := True;
        Wolfram`Chatbook`SendChat`Private`toolFreeQ0[ _String ] := False;
        Block[
            {
                Wolfram`Chatbook`$ChatHandlerData =
                    <| "ChatNotebookSettings" -> <| "ToolMethod" -> "Simple" |> |>
            },
            Wolfram`Chatbook`SendChat`Private`dynamicProgressIndicatorQ[ "text", "Formatted text" ]
        ]
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "DynamicProgressIndicator-MethodAware"
]

(* :!CodeAnalysis::EndBlock:: *)

VerificationTest[
    Cases[
        FormatChatOutput[
            "TOOLCALL: WFRSearch\n{\n\t\"query\":\"ASCII art image to text animal function repository\"\n}\nENDARGUMENTS\nENDTOOLCALL\nRESULT\n\nENDRESULT(eqpuy6jhv)\n\nHere are a few:\n\n```text\n /\\_/\\\\\n( o.o )\n > ^ <\n```"
        ],
        Cell[ _, "InlineToolCall", ___ ],
        Infinity
    ],
    { _Cell },
    SameTest -> MatchQ,
    TestID   -> "Markdown-ToolCall-Before-Escaped-CodeBlock"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Line Endings*)

(* "\r\n" and a lone "\r" are line breaks, so a response written with either one formats exactly like the same response
   written with "\n", when finished, while streaming, and serialized. These are the responses that don't: *)
VerificationTest[
    Select[
        Tuples @ {
            {
                "Line one\nLine two\n\nPara two",
                "## Heading\n\nText\n- item\n- item2\n  - nested\n\n1. one\n2. two",
                "> a\n> b\n\n---\n\nAfter",
                "| a | b |\n|---|---|\n| 1 | 2 |\n\nAfter",
                "Text\n\n```python\na = 1\nb = 2\n```\n\n```wl\na = 1;\nb = 2\n```\n\nAfter",
                StringJoin[
                    "A\n\nTOOLCALL: web_fetcher\n{\"url\":\"https://example.com\"}\nENDARGUMENTS\nENDTOOLCALL\n",
                    "RESULT\nok\nENDRESULT(crlf0001)\n\nB"
                ],
                "Before\n<think>\nSome thoughts\n- a\n- b\n</think>\nAfter",
                "Text\n$$x^2$$\nMore with *it*\nand \\$5"
            },
            { "\r\n", "\r" }
        },
        Function[
            With[ { md = #[[ 1 ]], other = StringReplace[ #[[ 1 ]], "\n" -> #[[ 2 ]] ] },
                Or[
                    FormatMarkdown @ other =!= FormatMarkdown @ md,
                    FormatMarkdown[ other, "Streaming" ] =!= FormatMarkdown[ md, "Streaming" ],
                    MarkdownRoundTrip @ other =!= MarkdownRoundTrip @ md
                ]
            ]
        ]
    ],
    { },
    SameTest -> MatchQ,
    TestID   -> "Markdown-Line-Endings-Same-As-LF"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*TeX Conversion Re-entrancy*)

(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::PrivateContextSymbol:: *)

(* Calling makeTeXBoxes from inside the conversion stands in for a preemptive evaluation that interrupts it: *)
VerificationTest[
    Module[ { calls = 0, nested, id, reentered },
        (* The inputs include $ModuleNumber so that they haven't been converted before in the session: *)
        id = ToString @ $ModuleNumber;
        reentered = "reentered-" <> id;
        Block[ { InputAssistant`TeXAssistant },
            InputAssistant`TeXAssistant[ input_String ] := (
                calls++;
                If[ calls === 1, nested = Wolfram`Chatbook`Common`makeTeXBoxes @ reentered ];
                RawBoxes @ TemplateBox[
                    <| "boxes" -> "x", "errors" -> { }, "input" -> input, "state" -> "Boxes" |>,
                    "TeXAssistantTemplate"
                ]
            );
            {
                Wolfram`Chatbook`Common`makeTeXBoxes[ "outer-" <> id ],
                calls,
                nested,
                Wolfram`Chatbook`Common`makeTeXBoxes @ reentered,
                calls
            }
        ]
    ],
    { _RawBoxes, 1, $Failed, _RawBoxes, 2 },
    SameTest -> MatchQ,
    TestID   -> "TeX-Reentrant-Conversion-Skipped-Not-Cached-GH#1796"
]

VerificationTest[
    Module[ { id, math, cached, nested },
        id = ToString @ $ModuleNumber;
        math = "x^{" <> id <> "}";
        cached = Wolfram`Chatbook`Common`makeTeXBoxes @ math;
        Block[ { InputAssistant`TeXAssistant },
            InputAssistant`TeXAssistant[ input_String ] := (
                nested = Wolfram`Chatbook`Common`makeTeXBoxes @ math;
                RawBoxes @ TemplateBox[
                    <| "boxes" -> "x", "errors" -> { }, "input" -> input, "state" -> "Boxes" |>,
                    "TeXAssistantTemplate"
                ]
            );
            Wolfram`Chatbook`Common`makeTeXBoxes[ "cached-outer-" <> id ];
            { MatchQ[ cached, _RawBoxes ], nested === cached }
        ]
    ],
    { True, True },
    SameTest -> MatchQ,
    TestID   -> "TeX-Reentrant-Conversion-Uses-Cache-GH#1796"
]

(* The guard is released when a conversion fails or is interrupted: *)
VerificationTest[
    With[ { id = ToString @ $ModuleNumber },
        Block[ { InputAssistant`TeXAssistant },
            InputAssistant`TeXAssistant[ _String ] := Throw[ "interrupted", "gh1796" ];
            Catch[ Wolfram`Chatbook`Common`makeTeXBoxes[ "throws-" <> id ], "gh1796" ];
            InputAssistant`TeXAssistant[ input_String ] := RawBoxes @ TemplateBox[
                <| "boxes" -> "x", "errors" -> { }, "input" -> input, "state" -> "Boxes" |>,
                "TeXAssistantTemplate"
            ];
            Wolfram`Chatbook`Common`makeTeXBoxes[ "after-throw-" <> id ]
        ]
    ],
    _RawBoxes,
    SameTest -> MatchQ,
    TestID   -> "TeX-Conversion-Guard-Released-After-Throw-GH#1796"
]

(* :!CodeAnalysis::EndBlock:: *)
