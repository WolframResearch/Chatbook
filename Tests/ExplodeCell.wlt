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
(* :!CodeAnalysis::Disable::PrivateContextSymbol:: *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Empty Content*)

(* Content with no cells explodes to no cells instead of an internal failure: *)
VerificationTest[
    ExplodeCell @ Cell[ TextData @ { }, "ChatOutput" ],
    { },
    SameTest -> MatchQ,
    TestID   -> "ExplodeCell-EmptyTextData-GH#1583"
]

(* What FormatChatOutput gives for newline-only text, which is how the CreateNotebook tool calls ExplodeCell: *)
VerificationTest[
    ExplodeCell @ FormatChatOutput[ "\n", <| "Status" -> "Finished" |> ],
    { },
    SameTest -> MatchQ,
    TestID   -> "ExplodeCell-NewlineOnly-GH#1583"
]

(* Cells removed in post-processing (missing images) can also leave nothing: *)
VerificationTest[
    ExplodeCell @ Cell[ TextData @ { Cell[ BoxData @ TemplateBox[ { }, "ImageNotFound" ], "Picture" ] }, "ChatOutput" ],
    { },
    SameTest -> MatchQ,
    TestID   -> "ExplodeCell-OnlyMissingImage-GH#1583"
]

VerificationTest[
    Block[ { NotebookPut = Identity },
        Wolfram`Chatbook`Tools`Private`createNotebook @ <| "content" -> "" |>
    ],
    KeyValuePattern[ "Result" -> Notebook[ { } ] ],
    SameTest -> MatchQ,
    TestID   -> "CreateNotebook-EmptyContent-GH#1583"
]

(* Non-empty content still explodes as before: *)
VerificationTest[
    ExplodeCell @ Cell[ TextData @ { "Hello" }, "ChatOutput" ],
    { Cell[ TextData @ { "Hello" }, "Text" ] },
    SameTest -> MatchQ,
    TestID   -> "ExplodeCell-Text"
]

(* The text of a heading is a string in boxes. Something else that starts and ends with a quote is text: *)
VerificationTest[
    {
        ExplodeCell @ FormatChatOutput[ "# A \\\\ b", <| "Status" -> "Finished" |> ],
        ExplodeCell @ Cell[
            TextData @ { Cell[ BoxData @ PaneBox @ StyleBox[ "\"a\" <> \"b\"", "Section" ], "InlineSection" ] },
            "ChatOutput"
        ]
    },
    { { Cell[ _? (Not @* FreeQ[ "A \\ b" ]), "Title" ] }, { Cell[ "\"a\" <> \"b\"", "Section" ] } },
    SameTest -> MatchQ,
    TestID   -> "ExplodeCell-Quoted-Text"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*List Items*)

(* An item keeps all of its content, with or without inline formatting: *)
VerificationTest[
    ExplodeCell @ FormatChatOutput[
        "* An **important** item\n* plain\n  * A *nested* one with `code`",
        <| "Status" -> "Finished" |>
    ],
    {
        Cell[ TextData @ { "An ", StyleBox[ "important", FontWeight -> Bold ], " item" }, "Item" ],
        Cell[ TextData @ { "plain" }, "Item" ],
        Cell[ TextData @ { "A ", StyleBox[ "nested", FontSlant -> Italic ], " one with ", _ }, "Subitem" ]
    },
    SameTest -> MatchQ,
    TestID   -> "ExplodeCell-ItemsWithInlineFormatting"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Inline Code*)

(* Inline code is a text cell, so the notebook tools read it as code instead of boxes: *)
VerificationTest[
    With[ { cells = ExplodeCell @ FormatChatOutput[ "Set `loc` or `\"a\" -> b` first", <| "Status" -> "Finished" |> ] },
        { cells, CellToString[ #, "PreserveBoxes" -> Automatic ] & /@ cells }
    ],
    {
        {
            Cell[
                TextData @ { "Set ", Cell[ "loc", "InlineCode" ], " or ", Cell[ "\"a\" -> b", "InlineCode" ], " first" },
                "Text"
            ]
        },
        { "Set ``loc`` or ``\"a\" -> b`` first" }
    },
    SameTest -> MatchQ,
    TestID   -> "ExplodeCell-InlineCode"
]

(* Emphasis around inline code is an option of its cell: *)
VerificationTest[
    With[ { cells = ExplodeCell @ FormatChatOutput[ "- **`loc`**: the location\n- ~~`skyMap`~~", <| "Status" -> "Finished" |> ] },
        { cells, CellToString /@ cells }
    ],
    {
        {
            Cell[ TextData @ { Cell[ "loc", "InlineCode", FontWeight -> Bold ], ": the location" }, "Item" ],
            Cell[ TextData @ { Cell[ "skyMap", "InlineCode", FontVariations -> { "StrikeThrough" -> True } ] }, "Item" ]
        },
        { "* **``loc``**: the location", "* ~~``skyMap``~~" }
    },
    SameTest -> MatchQ,
    TestID   -> "ExplodeCell-InlineCode-Emphasis"
]

(* A documentation link in bold text becomes a plain link in a bold style box: *)
VerificationTest[
    ExplodeCell @ FormatChatOutput[ "**See `Plot` here**", <| "Status" -> "Finished" |> ],
    {
        Cell[
            TextData @ {
                StyleBox[ "See ", FontWeight -> Bold ],
                StyleBox[ ButtonBox[ "Plot", BaseStyle -> "Link", ButtonData -> "paclet:ref/Plot" ], FontWeight -> Bold ],
                StyleBox[ " here", FontWeight -> Bold ]
            },
            "Text"
        ]
    },
    SameTest -> MatchQ,
    TestID   -> "ExplodeCell-Link-In-Bold-Text-GH#764"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Line Breaks Next to Inline Formatting*)

(* The formatter has no numbered lists, so these items are text. The line break after the inline code still starts a
   new cell: *)
VerificationTest[
    ExplodeCell @ FormatChatOutput[ "1. step one with `Plot[x, {x, 0, 1}]`\n2. step *two*", <| "Status" -> "Finished" |> ],
    {
        Cell[ TextData @ { "1. step one with ", Cell[ _, "InlineWL", ___ ] }, "Text" ],
        Cell[ TextData @ { "2. step ", StyleBox[ "two", FontSlant -> Italic ] }, "Text" ]
    },
    SameTest -> MatchQ,
    TestID   -> "ExplodeCell-NumberedListWithInlineCode-GH#1927"
]

VerificationTest[
    ExplodeCell @ FormatChatOutput[ "**Note**\nSome text", <| "Status" -> "Finished" |> ],
    {
        Cell[ TextData @ { StyleBox[ "Note", FontWeight -> Bold ] }, "Text" ],
        Cell[ TextData @ { "Some text" }, "Text" ]
    },
    SameTest -> MatchQ,
    TestID   -> "ExplodeCell-LineBreakAfterBold-GH#1927"
]

VerificationTest[
    ExplodeCell @ FormatChatOutput[ "See [the docs](https://example.com)\n\nNext paragraph", <| "Status" -> "Finished" |> ],
    {
        Cell[ TextData @ { "See ", _ButtonBox }, "Text" ],
        Cell[ TextData @ { "Next paragraph" }, "Text" ]
    },
    SameTest -> MatchQ,
    TestID   -> "ExplodeCell-ParagraphBreakAfterLink-GH#1927"
]

VerificationTest[
    ExplodeCell @ FormatChatOutput[ "Some text\n`f[x]` more", <| "Status" -> "Finished" |> ],
    {
        Cell[ TextData @ { "Some text" | "Some text " }, "Text" ],
        Cell[ TextData @ { Cell[ _, "InlineWL"|"InlineCode", ___ ], " more" }, "Text" ]
    },
    SameTest -> MatchQ,
    TestID   -> "ExplodeCell-LineBreakBeforeInlineCode-GH#1927"
]

(* A line that only holds whitespace doesn't become a blank cell: *)
VerificationTest[
    ExplodeCell @ FormatChatOutput[ "1. Step `a`\n   \n2. Step `b`", <| "Status" -> "Finished" |> ],
    {
        Cell[ TextData @ { "1. Step ", _ }, "Text" ],
        Cell[ TextData @ { "2. Step ", _ }, "Text" ]
    },
    SameTest -> MatchQ,
    TestID   -> "ExplodeCell-WhitespaceLineAfterInlineCode-GH#1927"
]

(* Whitespace-only output still explodes to a cell, which the explode actions require: *)
VerificationTest[
    ExplodeCell @ FormatChatOutput[ " ", <| "Status" -> "Finished" |> ],
    { __Cell },
    SameTest -> MatchQ,
    TestID   -> "ExplodeCell-WhitespaceOnly-GH#1927"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Tool Calls*)

(* An evaluator call explodes to its code. The parameters are in the last argument of the template, and in the tagging
   rules in cells of earlier versions: *)
VerificationTest[
    With[
        {
            data = <| "ToolCall" -> "/wl\n1+1\n/exec", "Parameters" -> <| "code" -> "1+1" |> |>,
            name = <| "Name" -> "WolframLanguageEvaluator" |>,
            args = { "WolframLanguageEvaluator", "Wolfram Language Evaluator", "\"in\"", "\"out\"", "Finished" }
        },
        ExplodeCell @ Cell[ TextData @ { Cell[ BoxData @ TemplateBox[ #1, "ChatToolCall" ], "InlineToolCall", TaggingRules -> #2 ] }, "ChatOutput" ] & @@@ {
            { Append[ args, data ], name },
            { args, <| name, data |> }
        }
    ],
    { { Cell[ BoxData @ RowBox @ { "1", "+", "1" }, "Input" ] }, { Cell[ BoxData @ RowBox @ { "1", "+", "1" }, "Input" ] } },
    SameTest -> MatchQ,
    TestID   -> "ExplodeCell-ToolCall-Parameters-GH#2138"
]

(* :!CodeAnalysis::EndBlock:: *)
