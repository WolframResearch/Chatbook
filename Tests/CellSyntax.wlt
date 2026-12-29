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
(* :!CodeAnalysis::Disable::SuspiciousSessionSymbol:: *)

(* Tests for the cell syntax of docs/cell-syntax.md: reading with CellToString ("IncludeXML" for cell tags and
   "PreserveBoxes" for exact bodies), writing with cellsFromString, and round trips. Reading needs no front end. Writing
   code needs one, since the front end tokenizes it. The stores that reading writes to ($attachments,
   $notebookAttachments, $cellOriginals) are Blocked in the tests that use them, so that nothing is left for other test
   files (CI runs them all in one kernel), and so is what a test reads of the chat ($selectedTools). *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Definitions*)
VerificationTest[
    (* CI runs every test file in one kernel and one context: these helpers are only defined here *)
    ClearAll[
        csTag, csExact, csBody, csExactBody, csCode, csText, csStores, csKey, csWrite, csCells, csFailureMessage, csMessage,
        csRoundTrip, csSelected, csSelectedRoundTrip, csFormula, csFrontEnd, csEvaluator, csHeld, csRefusal, csNotRefused,
        csList, csIconized, csFolds
    ];

    (* Cells in cell tags, with lossy and with exact bodies *)
    csTag[ cell_, opts___ ]   := CellToString[ cell, "IncludeXML" -> True, opts ];
    csExact[ cell_, opts___ ] := CellToString[ cell, "IncludeXML" -> True, "PreserveBoxes" -> True, opts ];

    (* The body of a single cell tag *)
    csBody[ tag_String ] := Replace[
        StringCases[
            tag,
            StartOfString ~~ "<cell" ~~ Except[ "\n" ]... ~~ ">\n" ~~ body___ ~~ "\n</cell>" ~~ EndOfString :> body
        ],
        { { body_ } :> body, _ :> $Failed }
    ];

    csExactBody[ cell_, opts___ ] := csBody @ csExact[ cell, opts ];

    (* The exact body of an Input cell with these boxes, and of a Text cell with these items *)
    csCode[ boxes_ ] := csExactBody @ Cell[ BoxData @ boxes, "Input" ];
    csText[ items_ ] := csExactBody @ Cell[ TextData @ items, "Text" ];

    (* The boxes of a list literal with these items, as the front end makes them *)
    csList[ items_List ] := RowBox @ { "{", RowBox @ Riffle[ items, "," ], "}" };

    (* Evaluates with empty stores *)
    csStores // Attributes = { HoldFirst };
    csStores[ eval_ ] := Block[
        {
            Wolfram`Chatbook`Common`$attachments         = <| |>,
            Wolfram`Chatbook`Common`$notebookAttachments = <| |>,
            Wolfram`Chatbook`Common`$cellOriginals       = <| |>
        },
        eval
    ];

    (* The key of the URI in a body *)
    csKey[ body_String ] := First[ StringCases[ body, "://" ~~ key: ("content-" ~~ WordCharacter..) ~~ ")" :> key ], None ];

    (* Text in the cell syntax as cells: the records, the cells, or the message of a refusal *)
    csWrite[ text_String, opts___ ] := Wolfram`Chatbook`Common`cellsFromString[ text, opts ];
    csCells[ text_String, opts___ ] := Replace[ csWrite[ text, opts ], records: { ___Association } :> Lookup[ records, "Cell" ] ];
    csFailureMessage[ result_ ] := Replace[ result, failure_Failure :> TemplateApply[ failure[ "MessageTemplate" ], failure[ "MessageParameters" ] ] ];
    csMessage[ text_String, opts___ ] := csFailureMessage @ csWrite[ text, opts ];

    (* What a text is refused with, by where it is written: as the body of a new cell of a style, as the body of the
       existing cell c7, as the data of a <RawBoxes> tag in a cell of code or of text, or as an attribute of a new cell *)
    csRefusal[ style: "Input" | "Text" | "Program", body_String ] := csMessage[ "<cell style='" <> style <> "'>\n" <> body <> "\n</cell>" ];
    csRefusal[ "Existing", body_String ] := csMessage[ "<cell id='c7'>\n" <> body <> "\n</cell>", "Cells" -> <| "c7" -> Cell[ "a", "Text" ] |> ];
    csRefusal[ "RawBoxes", data_String ] := csRefusal[ "Input", "<RawBoxes>" <> data <> "</RawBoxes>" ];
    csRefusal[ "RawBoxes in text", data_String ] := csRefusal[ "Text", "Some <RawBoxes>" <> data <> "</RawBoxes> text." ];
    csRefusal[ "style", value_String ] := csMessage[ "<cell style='" <> value <> "'>\nx\n</cell>" ];
    csRefusal[ name: "options" | "CellLabel" | "CellTags", value_String ] :=
        csMessage[ "<cell style='Text' " <> name <> "='" <> StringReplace[ value, { "&" -> "&amp;", "'" -> "&apos;" } ] <> "'>\nx\n</cell>" ];

    (* A table of refusals has a row for each text that is refused: { where it is written, the text, a part of the
       message }. This gives the rows that are not refused with their message. *)
    csNotRefused[ rows_List ] := Select[ rows, ! TrueQ @ Quiet @ StringContainsQ[ csRefusal[ #[[ 1 ]], #[[ 2 ]] ], #[[ 3 ]] ] & ];

    (* Reads a cell with an exact body and writes the text back as that cell, with what reading recorded (or without
       it). edit is applied to the text in between. *)
    csRoundTrip[ cell_Cell, edit_: Identity, originals_: True ] := csStores @ Module[ { text },
        text = csExact @ cell;
        Replace[
            csWrite[
                edit @ text,
                "Cells"     -> <| "c1" -> cell |>,
                "Originals" -> If[ originals, Wolfram`Chatbook`Common`$cellOriginals, <| |> ]
            ],
            { KeyValuePattern[ "Cell" -> new_ ] } :> new
        ]
    ];

    (* The text that the notebook context gives for a cell with the caret or a selection at pos (insertSelectionMarkers
       gives a list of cells when the whole cell is selected), and that text written back as the cell after edit, with
       what reading recorded, as the notebook tools do *)
    csSelected[ cell_Cell, pos_ ] := Block[ { Wolfram`Chatbook`Common`$includeCellXML = True },
        csExact @ Notebook @ Flatten @ { Wolfram`Chatbook`ChatModes`Context`Private`insertSelectionMarkers[ cell, pos ] }
    ];

    csSelectedRoundTrip[ cell_Cell, pos_, edit_: Identity ] := csStores @ Module[ { text },
        text = csSelected[ cell, pos ];
        Replace[
            csWrite[ edit @ text, "Cells" -> <| "c1" -> cell |>, "Originals" -> Wolfram`Chatbook`Common`$cellOriginals ],
            { KeyValuePattern[ "Cell" -> new_ ] } :> new
        ]
    ];

    (* An inline formula of the TeX input assistant that was typed as this input *)
    csFormula[ input_String ] := Cell @ BoxData @ FormBox[
        TemplateBox[
            <| "boxes" -> FormBox[ StyleBox[ "x", "TI" ], TraditionalForm ], "errors" -> { }, "input" -> input, "state" -> "Boxes" |>,
            "TeXAssistantTemplate"
        ],
        TraditionalForm
    ];

    (* What the front end gives back for a cell that is written to a notebook, without the ExpressionUUIDs *)
    csFrontEnd[ cell_Cell ] := UsingFrontEnd @ Module[ { nb },
        nb = NotebookPut[ Notebook @ { cell, Cell[ "after", "Text" ] }, Visible -> False ];
        WithCleanup[
            DeleteCases[ NotebookRead @ Cells @ nb, ExpressionUUID -> _, Infinity ],
            NotebookClose @ nb
        ]
    ];

    (* Evaluates with the evaluator tool of a chat, and with its method *)
    csEvaluator // Attributes = { HoldRest };
    csEvaluator[ method_String, eval_ ] := Block[
        {
            Wolfram`Chatbook`Common`$selectedTools = <| "WolframLanguageEvaluator" -> True |>,
            Wolfram`Chatbook`Common`$toolOptions   = <|
                "WolframLanguageEvaluator" -> <| $DefaultToolOptions[ "WolframLanguageEvaluator" ], "Method" -> method |>
            |>
        },
        eval
    ];

    (* The expressions that the kernel reads from the content of a code cell, held: one for each statement *)
    csHeld[ Cell[ content_BoxData, ___ ] ] := DeleteCases[ ToExpression[ content, StandardForm, HoldComplete ], Null ];

    True,
    True,
    SameTest -> MatchQ,
    TestID   -> "Definitions"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*The Cell Tag*)
(* Every option that is not hidden is in the options attribute, in InputForm and in the order of the cell: *)
VerificationTest[
    csTag @ Cell[
        "Hello world",
        "Text",
        "Extra",
        CellLabel -> "Note 1",
        CellTags -> { "intro", "draft" },
        CellFrame -> True,
        Background -> RGBColor[ 0.14, 0.8, 0.14 ],
        CellMargins :> { { 10, 10 }, { 5, 5 } }
    ],
    StringJoin[
        "<cell id='c1' style='Text, Extra' CellLabel='Note 1' CellTags='intro,draft' ",
        "options='CellFrame -> True, Background -> RGBColor[0.14, 0.8, 0.14], CellMargins :> {{10, 10}, {5, 5}}'>\n",
        "Hello world\n</cell>"
    ],
    SameTest -> MatchQ,
    TestID   -> "Tag-Attributes"
]

(* The options that say nothing to a reader are left out, with the pseudo-option that notebookRead adds: *)
VerificationTest[
    csTag @ Cell[
        "x",
        "Text",
        ExpressionUUID -> "5ec7a6f0-4a9d-4b62-8d0c-0d4f4a3c2b1a",
        CellChangeTimes -> { 3.9*^9, 3.9*^9 },
        CellID -> 123456,
        GeneratedCell -> False,
        CellAutoOverwrite -> False,
        CellObject -> CellObject[ "5ec7a6f0-4a9d-4b62-8d0c-0d4f4a3c2b1a", "c4f7" ],
        ShowCellBracket -> False
    ],
    "<cell id='c1' style='Text' options='ShowCellBracket -> False'>\nx\n</cell>",
    SameTest -> MatchQ,
    TestID   -> "Tag-HiddenOptions"
]

VerificationTest[
    csTag @ Cell[ "x", "Text", TaggingRules -> <| "Data" -> StringRepeat[ "a", 200 ] |>, CellOpen -> False ],
    "<cell id='c1' style='Text' options='CellOpen -> False'>\nx\n</cell>",
    SameTest -> MatchQ,
    TestID   -> "Tag-LongOptionLeftOut"
]

VerificationTest[
    csTag @ Cell[ "x", CellLabel -> "it's <a> & b\nc", CellDingbat -> "\[FilledSmallSquare]" ],
    "<cell id='c1' CellLabel='it&apos;s &lt;a> &amp; b&#10;c' options='CellDingbat -> \"\\[FilledSmallSquare]\"'>\nx\n</cell>",
    SameTest -> MatchQ,
    TestID   -> "Tag-AttributeEscapes"
]

(* An option value is read back with its symbols in the right contexts: *)
VerificationTest[
    Module[ { tag, options },
        tag = Block[ { $Context = "CellSyntaxTest`", $ContextPath = { "CellSyntaxTest`", "System`" } },
            csTag @ Cell[ "x", "Text", TaggingRules -> { "f" -> CellSyntaxTest`f }, FontFamily -> "A<B>'s" ]
        ];
        options = StringReplace[
            First @ StringCases[ tag, "options='" ~~ value: Except[ "'" ].. ~~ "'" :> value ],
            { "&lt;" -> "<", "&apos;" -> "'", "&amp;" -> "&" }
        ];
        ToExpression[ "{" <> options <> "}" ]
    ],
    { TaggingRules -> { "f" -> CellSyntaxTest`f }, FontFamily -> "A<B>'s" },
    SameTest -> MatchQ,
    TestID   -> "Tag-OptionsReadBack"
]

(* Tags that can't be joined with commas, and a label that is not a string, are shown as options: *)
VerificationTest[
    {
        csTag @ Cell[ "x", "Text", CellTags -> "one" ],
        csTag @ Cell[ "x", "Text", CellTags -> { "a,b", "c" }, CellLabel -> None ]
    },
    {
        "<cell id='c1' style='Text' CellTags='one'>\nx\n</cell>",
        "<cell id='c1' style='Text' options='CellTags -> {\"a,b\", \"c\"}, CellLabel -> None'>\nx\n</cell>"
    },
    SameTest -> MatchQ,
    TestID   -> "Tag-TagsAndLabelAsOptions"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Ids*)
VerificationTest[
    csTag @ Notebook @ {
        Cell[ "a", "Section" ],
        Cell @ CellGroupData[ { Cell[ "b", "Text" ], Cell[ "c", "ChatInput" ] }, Open ],
        Cell[ "d", "Text" ]
    },
    StringJoin[
        "<cell id='c1' style='Section'>\na\n</cell>\n\n",
        "<cell id='c2' style='Text'>\nb\n</cell>\n\n",
        "<cell id='c3' style='ChatInput'>\nc\n</cell>\n\n",
        "<cell id='c4' style='Text'>\nd\n</cell>"
    ],
    SameTest -> MatchQ,
    TestID   -> "Tag-SequentialIDs"
]

(* A caller gives the ids with $cellIDFunction, which gets the cell with the CellObject it was read from: *)
VerificationTest[
    Block[
        {
            Wolfram`Chatbook`Common`$cellIDFunction = Replace[
                {
                    Cell[ __, CellObject -> CellObject[ uuid_String, ___ ], ___ ] :> "n" <> uuid,
                    _ :> Missing[ "NotFound" ]
                }
            ]
        },
        csTag @ Notebook @ { Cell[ "a", "Text", CellObject -> CellObject[ "7", "x" ] ], Cell[ "b", "Text" ] }
    ],
    "<cell id='n7' style='Text'>\na\n</cell>\n\n<cell style='Text'>\nb\n</cell>",
    SameTest -> MatchQ,
    TestID   -> "Tag-IDFunction"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Without Tags*)

(* Without cell tags, "PreserveBoxes" gives exact bodies with the decoration of the default markdown around them: *)
VerificationTest[
    CellToString[
        Notebook @ {
            Cell[ "Stuff", "Section" ],
            Cell[ TextData @ { "An ", StyleBox[ "x", FontColor -> RGBColor[ 1, 0, 0 ] ] }, "Item" ],
            Cell[ BoxData @ RowBox @ { "a", "+", SuperscriptBox[ "b", "2" ] }, "Input", CellLabel -> "In[1]:=" ],
            Cell[ BoxData @ FormBox[ RowBox @ { "a", "=", "b" }, TraditionalForm ], "DisplayFormula" ],
            Cell[ "", "Delimiter" ]
        },
        "PreserveBoxes" -> True
    ],
    StringJoin[
        "## Stuff\n\n",
        "* An <RawBoxes>StyleBox[\"x\", FontColor -> RGBColor[1, 0, 0]]</RawBoxes>\n\n",
        "```wl\nIn[1]:= a + <RawBoxes>SuperscriptBox[\"b\", \"2\"]</RawBoxes>\n```\n\n",
        "$$a=b$$\n\n",
        "---"
    ],
    SameTest -> MatchQ,
    TestID   -> "PreserveBoxes-WithoutTags"
]

(* The default of "PreserveBoxes" is a hook for callers, as the one of "IncludeXML" is: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`$preserveCellBoxes = True },
        {
            CellToString[ Cell[ BoxData @ SuperscriptBox[ "b", "2" ], "Input" ], "IncludeXML" -> True ],
            CellToString[ Cell[ BoxData @ SuperscriptBox[ "b", "2" ], "Input" ], "IncludeXML" -> True, "PreserveBoxes" -> False ]
        }
    ],
    {
        "<cell id='c1' style='Input'>\n<RawBoxes>SuperscriptBox[\"b\", \"2\"]</RawBoxes>\n</cell>",
        "<cell id='c1' style='Input'>\nb^2\n</cell>"
    },
    SameTest -> MatchQ,
    TestID   -> "PreserveBoxes-Hook"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Bodies Without Decoration*)

(* What the tag says is not in the body, with lossy and with exact bodies: no heading marker, bullet, code fence or
   label, and nothing for a delimiter *)
VerificationTest[
    Map[
        Function[ cell, { csBody @ csTag @ cell, csExactBody @ cell } ],
        {
            Cell[ "Stuff", "Section" ],
            Cell[ "Top", "Title" ],
            Cell[ "First", "Item" ],
            Cell[ "Second", "Subitem" ],
            Cell[ BoxData @ RowBox @ { "1", "+", "1" }, "Input", CellLabel -> "In[1]:=" ],
            Cell[ BoxData[ "2" ], "Output", CellLabel -> "Out[1]=" ],
            Cell[ "", "Delimiter" ],
            Cell[ "", "PageBreak" ],
            Cell[ "x = 1  # comment", "Program" ],
            Cell[ "print(1)", "ExternalLanguage", CellEvaluationLanguage -> "Python" ],
            Cell[ "printed text", "Print" ],
            Cell[ BoxData[ "5" ], "Echo" ]
        }
    ],
    {
        { "Stuff", "Stuff" },
        { "Top", "Top" },
        { "First", "First" },
        { "Second", "Second" },
        { "1 + 1", "1 + 1" },
        { "2", "2" },
        { "", "" },
        { "", "" },
        { "x = 1  # comment", "x = 1  # comment" },
        { "print(1)", "print(1)" },
        { "printed text", "printed text" },
        { "5", "5" }
    },
    SameTest -> MatchQ,
    TestID   -> "Body-NoDecoration"
]

VerificationTest[
    csTag @ Notebook @ {
        Cell[ "Stuff", "Section" ],
        Cell[ BoxData @ RowBox @ { "1", "+", "1" }, "Input", CellLabel -> "In[1]:=" ],
        Cell[ "", "Delimiter" ]
    },
    StringJoin[
        "<cell id='c1' style='Section'>\nStuff\n</cell>\n\n",
        "<cell id='c2' style='Input' CellLabel='In[1]:='>\n1 + 1\n</cell>\n\n",
        "<cell id='c3' style='Delimiter'>\n\n</cell>"
    ],
    SameTest -> MatchQ,
    TestID   -> "Body-NoDecoration-Notebook"
]

(* A code block inside of a cell is content, so it keeps its fence: *)
VerificationTest[
    csBody @ csTag @ Cell[ TextData @ FormatMarkdown[ "Run this:\n```python\nprint(1)\n```" ], "ChatOutput" ],
    _String? (StringEndsQ[ "\n```Python\nprint(1)\n```" ]),
    SameTest -> MatchQ,
    TestID   -> "Body-InnerCodeBlockKeepsFence"
]

(* A lossy body is not escaped like an exact one, but a cell tag in its text is, so that no body holds one: *)
VerificationTest[
    csTag @ Cell[ "Write <cell id='c2'>\nx\n</cell> or <CELL>.", "ChatOutput" ],
    "<cell id='c1' style='ChatOutput'>\nWrite &lt;cell id='c2'>\nx\n&lt;/cell> or &lt;CELL>.\n</cell>",
    SameTest -> MatchQ,
    TestID   -> "Body-LossyCellTags"
]

(* Adjacent code cells are not merged, and blank lines in a body are kept: *)
VerificationTest[
    csExact @ Notebook @ { Cell[ "a\n\n\n```", "Program" ], Cell[ "```\nb", "Program" ] },
    "<cell id='c1' style='Program'>\na\n\n\n```\n</cell>\n\n<cell id='c2' style='Program'>\n```\nb\n</cell>",
    SameTest -> MatchQ,
    TestID   -> "Body-CellsNotMerged"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Exact Code*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Tokens*)
VerificationTest[
    csCode @ RowBox @ { "s", "=", RowBox @ { "\"a\\nb\\t\\\"c\\\"\"", "<>", "\"\\\\d\"" } },
    "s = \"a\\nb\\t\\\"c\\\"\" <> \"\\\\d\"",
    SameTest -> MatchQ,
    TestID   -> "Code-StringEscapes"
]

VerificationTest[
    csCode @ RowBox @ { "{", RowBox @ { "22583.17958127243`", ",", "1.5`20.", ",", "16^^ff", ",", "2.*^-3", ",", "1.`*^10" }, "}" },
    "{22583.17958127243`, 1.5`20., 16^^ff, 2.*^-3, 1.`*^10}",
    SameTest -> MatchQ,
    TestID   -> "Code-NumberMarks"
]

(* A comment keeps its own spacing, also around operators: *)
VerificationTest[
    csCode @ RowBox @ {
        "x",
        "=",
        "1",
        ";",
        RowBox @ { "(*", " ", RowBox @ { RowBox @ { "a", "+", "b" }, ",", "  ", RowBox @ { "c", "->", "d" } }, " ", "*)" }
    },
    "x = 1;(* a+b,  c->d *)",
    SameTest -> MatchQ,
    TestID   -> "Code-Comment"
]

(* A comment has no escapes, so the text of a long name in it (which is not the character) can only be given as boxes: *)
VerificationTest[
    {
        csCode @ RowBox @ { "(*", " ", "\[Alpha]\[FormalX]", " ", "*)" },
        csCode @ RowBox @ { "(*", " ", "\\[FormalX]", " ", "*)" }
    },
    { "(* \[Alpha]\\[FormalX] *)", "<RawBoxes>RowBox[{\"(*\", \" \", \"\\\\[FormalX]\", \" \", \"*)\"}]</RawBoxes>" },
    SameTest -> MatchQ,
    TestID   -> "Code-CommentLongNames"
]

(* Unparsed code is one token: *)
VerificationTest[
    csCode[ "f[x_]:=x^2+1" ],
    "f[x_]:=x^2+1",
    SameTest -> MatchQ,
    TestID   -> "Code-UnparsedString"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Spacing*)

(* The list that the writer uses to take the spaces out again is the list of operators that get them: *)
VerificationTest[
    Select[
        List @@ Wolfram`Chatbook`Serialization`Private`$$spacedInfixOperator,
        Function[ op, ! StringMatchQ[ csCode @ RowBox @ { "a", op, "b" }, "a " ~~ Except[ " " ].. ~~ " b" ] ]
    ],
    { },
    SameTest -> MatchQ,
    TestID   -> "Code-SpacedOperators"
]

VerificationTest[
    csCode @ RowBox @ { "f", "[", RowBox @ { "a", ",", RowBox @ { "b", "//", "g" }, ",", RowBox @ { "h", "@", "c" }, ",", RowBox @ { "d", ";", "e" }, ",", RowBox @ { "2", " ", "x" } }, "]" },
    "f[a, b//g, h@c, d;e, 2 x]",
    SameTest -> MatchQ,
    TestID   -> "Code-OtherOperatorsNotSpaced"
]

(* The cell's own spaces are left out where a space is written anyway, in whatever RowBox they are, and kept elsewhere: *)
VerificationTest[
    csCode @ RowBox @ { "a", " ", "+", " ", "b", ",", RowBox @ { " ", "c" }, " ", ";", " ", "d", "  ", "e" },
    "a + b, c ; d  e",
    SameTest -> MatchQ,
    TestID   -> "Code-OwnSpacesNextToOperators"
]

VerificationTest[
    csCode @ RowBox @ { RowBox @ { "-", "x" }, "+", RowBox @ { "a", "-", RowBox @ { "-", "b" } }, "-", RowBox @ { "++", "i" } },
    "-x + a - -b - ++i",
    SameTest -> MatchQ,
    TestID   -> "Code-PrefixOperators"
]

(* No space is written at the start or the end of a line: *)
VerificationTest[
    csCode @ RowBox @ { "?", "a", "\n", RowBox @ { "b", "+" }, "\n", RowBox @ { "+", "c", "," }, "\n", "d", "=" },
    "? a\nb +\n+ c,\nd =",
    SameTest -> MatchQ,
    TestID   -> "Code-NoSpaceAtLineEnds"
]

(* Two tokens that would read as one where they meet have a space between them. A number before a name reads as two,
   and so do an operator and a name: *)
VerificationTest[
    {
        csCode @ RowBox @ { "Boole", "[", RowBox @ { RowBox @ { "a", "x" }, "<", "y" }, "]" },
        csCode @ RowBox @ {
            RowBox @ { "#", "Log" }, "+", RowBox @ { "2", "x" }, "+", RowBox @ { "x", "2" }, "+", RowBox @ { "1", ".", "5" }, "+",
            RowBox @ { "x", "\[FormalX]" }, "+", RowBox @ { RowBox @ { "f", "[", "x", "]" }, RowBox @ { "\[DifferentialD]", "x" } }
        }
    },
    { "Boole[a x < y]", "# Log + 2x + x 2 + 1 . 5 + x \\[FormalX] + f[x]\\[DifferentialD]x" },
    SameTest -> MatchQ,
    TestID   -> "Code-TokensKeptApart"
]

(* So do two tokens that would make another token or form together (x_., %2, %%, !!, &&, #1, x_y), and no others
   (a::usage, typed linear syntax). The code reads the same from its text as from its boxes: *)
VerificationTest[
    With[
        {
            rows = {
                RowBox @ { "x_", ".", "y_" }, RowBox @ { "%", "2" }, RowBox @ { "%", "%" }, RowBox @ { RowBox @ { "n", "!" }, "!" },
                RowBox @ { RowBox @ { "f", "&" }, "&" }, RowBox @ { "#", "1" }, RowBox @ { "x_", "y" }, RowBox @ { "x", "_" },
                RowBox @ { "a", "::", "usage" }, RowBox @ { "x_", ".." }, RowBox @ { "\\(", RowBox @ { "x", "\\^", "2" }, "\\)" }
            }
        },
        {
            csCode /@ rows,
            Select[ rows, csHeld /@ csCells[ "<cell style='Input'>\n" <> csCode @ # <> "\n</cell>" ] =!= { csHeld @ Cell[ BoxData @ #, "Input" ] } & ]
        }
    ],
    { { "x_ .y_", "% 2", "% %", "n! !", "f& &", "# 1", "x_ y", "x _", "a::usage", "x_ ..", "\\(x\\^2\\)" }, { } },
    SameTest -> MatchQ,
    TestID   -> "Code-TokensThatWouldJoin"
]

(* Whether two tokens would join is read once for each kind of token, and every decimal number is of one kind (every
   machine number of another), so data with many different negative numbers is read quickly: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Serialization`Private`$joinedTokens = <| |> },
        {
            csCode @ RowBox @ {
                "data",
                "=",
                RowBox @ {
                    "{",
                    RowBox @ {
                        RowBox @ { "-", "1.5" }, ",", RowBox @ { "-", "22.25" }, ",", "3.0", ",", RowBox @ { "-", "0.125" }, ",",
                        RowBox @ { "-", "8" }, ",", RowBox @ { "-", "2.75`" }, ",", RowBox @ { "-", "0.5`" }
                    },
                    "}"
                }
            },
            Sort @ Keys @ Wolfram`Chatbook`Serialization`Private`$joinedTokens
        }
    ],
    {
        "data = {-1.5, -22.25, 3.0, -0.125, -8, -2.75`, -0.5`}",
        { { "-", "1" }, { "-", "1.1" }, { "-", "1.1`" } }
    },
    SameTest -> MatchQ,
    TestID   -> "Code-DecimalNumbersReadOnce-GH#1914"
]

(* That is sound: every decimal number joins its neighbors as "1.1" does, and every machine number as "1.1`" does (a
   precision mark joins it, a minus doesn't): *)
VerificationTest[
    Needs[ "CodeParser`" -> None ];
    With[ { neighbors = { "-", ".", "x", "#", "%", "x_", "`", "*^", "^^", "1", "1.", "e" } },
        Table[
            Union @ Table[
                Table[
                    {
                        Wolfram`Chatbook`Serialization`Private`joinedQ[ number, n, StringLength @ number ],
                        Wolfram`Chatbook`Serialization`Private`joinedQ[ n, number, StringLength @ n ]
                    },
                    { n, neighbors }
                ],
                { number, numbers }
            ],
            {
                numbers,
                {
                    { "1.1", "0.5", "12.345", "100.0", "7.000001" },
                    { "1.1`", "0.5`", "12.345`", "100.0`", "8.17389490171071`" }
                }
            }
        ]
    ],
    { { { { False, False }, ___, { True, _ }, ___ } }, { { { False, False }, ___, { True, _ }, ___ } } },
    SameTest -> MatchQ,
    TestID   -> "Code-DecimalNumberClass-GH#1914"
]

(* In a Code cell the front end adds no spacing, so its spaces are content: the code is written with its tokens and
   spaces exactly as they are. So is code that has a space of its own where one would be written. A comment does
   not count, and tokens that would join are still kept apart: *)
VerificationTest[
    {
        csExactBody @ Cell[ BoxData @ RowBox @ { "a", "=", RowBox @ { "f", "[", RowBox @ { "1", ",", "2" }, "]" } }, "Code" ],
        csExactBody @ Cell[ BoxData @ RowBox @ { "a", "=", RowBox @ { "f", "[", RowBox @ { "1", ",", "2" }, "]" } }, "Input" ],
        csExactBody @ Cell[ BoxData @ RowBox @ { "a", " ", "=", " ", RowBox @ { "f", "[", RowBox @ { "1", ",", "2" }, "]" } }, "Input" ],
        csExactBody @ Cell[ BoxData @ RowBox @ { "a", "=", RowBox @ { "f", "[", RowBox @ { "1", ",", " ", "2" }, "]" } }, "Input" ],
        csExactBody @ Cell[ BoxData @ RowBox @ { "a", " ", "=", RowBox @ { "f", "[", RowBox @ { "1", ",", "2" }, "]" } }, "Input" ],
        csExactBody @ Cell[ BoxData @ RowBox @ { RowBox @ { "(*", " ", "a", " ", "=", " ", "b", " ", "*)" }, RowBox @ { "x", "=", "1" } }, "Input" ],
        csExactBody @ Cell[ BoxData @ RowBox @ { "a", "-", RowBox @ { "-", "b" }, "+", RowBox @ { "x", "y" } }, "Code" ]
    },
    { "a=f[1,2]", "a = f[1, 2]", "a = f[1,2]", "a=f[1, 2]", "a =f[1,2]", "(* a = b *)x = 1", "a- -b+x y" },
    SameTest -> MatchQ,
    TestID   -> "Code-OwnSpacing"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Line Breaks*)

(* After a \[IndentingNewLine] the line is indented by the open brackets, less one that it closes: *)
VerificationTest[
    csCode @ RowBox @ {
        "f",
        "[",
        "\[IndentingNewLine]",
        RowBox @ {
            RowBox @ { "{", "\[IndentingNewLine]", RowBox @ { "a", ",", "\[IndentingNewLine]", "b" }, "\[IndentingNewLine]", "}" },
            ",",
            "\[IndentingNewLine]",
            RowBox @ { "m", "\[LeftDoubleBracket]", "\[IndentingNewLine]", "1", "\[IndentingNewLine]", "\[RightDoubleBracket]" }
        },
        "\[IndentingNewLine]",
        "]",
        "\[IndentingNewLine]",
        "g"
    },
    "f[\n    {\n        a,\n        b\n    },\n    m[[\n            1\n    ]]\n]\ng",
    SameTest -> MatchQ,
    TestID   -> "Code-IndentingNewLine"
]

(* After a "\n" the spaces are the ones of the cell: *)
VerificationTest[
    csCode @ RowBox @ { "f", "[", "\n", "  ", RowBox @ { "x", ",", "\n", "\t", "y" }, "\n", "]" },
    "f[\n  x,\n\ty\n]",
    SameTest -> MatchQ,
    TestID   -> "Code-NewlineKeepsSpaces"
]

VerificationTest[
    csExactBody @ Cell[ BoxData @ { RowBox @ { "a", "=", "1" }, "\n", RowBox @ { "b", "=", "2" } }, "Input" ],
    "a = 1\nb = 2",
    SameTest -> MatchQ,
    TestID   -> "Code-BoxDataList"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Characters*)
VerificationTest[
    csCode @ RowBox @ {
        "a", "\[Rule]", "b", "\[RuleDelayed]", "c", "\[Equal]", "d", "\[NotEqual]", "e", "\[LessEqual]", "f",
        "\[GreaterEqual]", "g", "\[Function]", "h", "\[TwoWayRule]",
        RowBox @ { "\[LeftAssociation]", RowBox @ { "k", "\[LeftDoubleBracket]", "1", "\[RightDoubleBracket]" }, "\[RightAssociation]" }
    },
    "a -> b :> c == d != e <= f >= g |-> h <-> <|k[[1]]|>",
    SameTest -> MatchQ,
    TestID   -> "Code-OperatorCharacters"
]

(* Only whole tokens are operators. In a string or a comment the character is written as its long name: *)
VerificationTest[
    csCode @ RowBox @ { "\"a\[Rule]b\"", "\[Rule]", RowBox @ { "(*", " ", "\[Rule]", " ", "*)" } },
    "\"a\\[Rule]b\" -> (* \\[Rule] *)",
    SameTest -> MatchQ,
    TestID   -> "Code-OperatorCharactersInStrings"
]

(* Private use characters are long names, or \:xxxx without a name. Other characters are written as they are: *)
VerificationTest[
    csCode @ RowBox @ { "\[ImaginaryI]", "+", "\[FormalX]", "+", "\[Alpha]", "+", FromCharacterCode[ 16^^E123 ], "+", "x\[DirectedEdge]y" },
    "\\[ImaginaryI] + \\[FormalX] + \[Alpha] + \\:e123 + x\\[DirectedEdge]y",
    SameTest -> MatchQ,
    TestID   -> "Code-PrivateUseCharacters"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Raw Boxes*)

(* Only the box that code can't say is in <RawBoxes>, whole and on one line: *)
VerificationTest[
    csCode @ RowBox @ {
        "Solve",
        "[",
        RowBox @ {
            RowBox @ { RowBox @ { SuperscriptBox[ "x", RowBox @ { "n", "+", "1" } ], "+", FractionBox[ "\[Alpha]", "2" ] }, "\[Equal]", "0" },
            ",",
            "x"
        },
        "]"
    },
    StringJoin[
        "Solve[<RawBoxes>SuperscriptBox[\"x\", RowBox[{\"n\", \"+\", \"1\"}]]</RawBoxes> + ",
        "<RawBoxes>FractionBox[\"\\[Alpha]\", \"2\"]</RawBoxes> == 0, x]"
    ],
    SameTest -> MatchQ,
    TestID   -> "Code-MinimalRawBoxes"
]

(* The text in <RawBoxes> gives the box back, with symbols of other contexts: *)
VerificationTest[
    With[
        {
            box = TagBox[
                GridBox[ { { "a\nb", "\"q\"" }, { "\[Rule]", "1.5`" } }, GridBoxAlignment -> { "Columns" -> { { Left } } } ],
                Function[ BoxForm`e$, TableForm[ BoxForm`e$ ] ]
            ]
        },
        Replace[
            StringCases[ csCode @ box, StartOfString ~~ "<RawBoxes>" ~~ text__ ~~ "</RawBoxes>" ~~ EndOfString :> text ],
            { text_ } :> StringFreeQ[ text, "\n" ] && PrintableASCIIQ @ text && ToExpression @ text === box
        ]
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "Code-RawBoxesReadBack"
]

(* Text that holds a tag or a URI of the syntax is in <RawBoxes>, written so that it does not read as one: *)
VerificationTest[
    Map[
        Function[ token,
            Replace[
                StringCases[ csCode @ RowBox @ { "f", "[", token, "]" }, "f[<RawBoxes>" ~~ text__ ~~ "</RawBoxes>]" :> text ],
                {
                    { text_ } :> And[
                        StringFreeQ[ text, "</" | "<cell" | "<RawBoxes" | "<selection" | "://content", IgnoreCase -> True ],
                        ToExpression @ text === token
                    ],
                    _ :> False
                }
            ]
        ],
        {
            "\"</cell>\"",
            "\"a <RawBoxes>x</RawBoxes>\"",
            "\"<selection>\"",
            "\"<CELL id='c1'>\"",
            "\"![Image](attachment://content-abcde)\""
        }
    ],
    { True, True, True, True, True },
    SameTest -> MatchQ,
    TestID   -> "Code-TagsInTokens"
]

VerificationTest[
    csCode @ RowBox @ { "a", "<", "cell", ">", "b", ";", RowBox @ { "(*", " ", RowBox @ { "<", "cell", ">" }, " ", "*)" } },
    "a < cell > b;<RawBoxes>RowBox[{\"(*\", \" \", RowBox[{\"<\", \"cell\", \">\"}], \" \", \"*)\"}]</RawBoxes>",
    SameTest -> MatchQ,
    TestID   -> "Code-TagsAcrossTokens"
]

(* Tokens that make a cell tag where they meet can't be written as code: *)
VerificationTest[
    csCode @ RowBox @ { RowBox @ { "<<", "cell`" }, ";", "x" },
    "<RawBoxes>RowBox[{RowBox[{\"<<\", \"cell`\"}], \";\", \"x\"}]</RawBoxes>",
    SameTest -> MatchQ,
    TestID   -> "Code-CellTagWhereTokensMeet"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Other Content*)

(* A string in a code cell is the string as it is, without markdown escapes or long names: *)
VerificationTest[
    {
        csExactBody @ Cell[ "Plot[x_*2, {x, 0, 1}] (* `a` $b \[FormalX] *)", "Input" ],
        csExactBody @ Cell[ "def f(a_b):\n    return a_b * 2  # [x](y)\n", "Program" ],
        csExactBody @ Cell[ "x</cell>", "Code" ]
    },
    {
        "Plot[x_*2, {x, 0, 1}] (* `a` $b \[FormalX] *)",
        "def f(a_b):\n    return a_b * 2  # [x](y)\n",
        "<RawBoxes>\"x\\.3c/cell>\"</RawBoxes>"
    },
    SameTest -> MatchQ,
    TestID   -> "Body-PlainStrings"
]

VerificationTest[
    csExactBody @ Cell[ RawData[ "Cell[\"x\", \"Text\"]" ], "Text" ],
    "<RawBoxes>RawData[\"Cell[\\\"x\\\", \\\"Text\\\"]\"]</RawBoxes>",
    SameTest -> MatchQ,
    TestID   -> "Body-OtherContent"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Exact Text*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Plain Text*)
VerificationTest[
    csExactBody @ Cell[ "a*b `c` $d | e\\f [x](y) [1] f[x] snake_case _x_ ~~q~~ ~5 # h", "Text" ],
    "a\\*b \\`c\\` \\$d \\| e\\\\f [x\\](y) [1] f[x] snake_case \\_x\\_ \\~\\~q\\~\\~ ~5 # h",
    SameTest -> MatchQ,
    TestID   -> "Text-MarkdownEscapes"
]

VerificationTest[
    csExactBody @ Cell[ "<cell> </cell> <RawBoxes> <ToBoxes form='x'> <selection> <!attachment://content-abcde!> a<b &lt; &amp; &#65; &#x41; R&D; a & b", "Text" ],
    "&lt;cell> &lt;/cell> &lt;RawBoxes> &lt;ToBoxes form='x'> &lt;selection> &lt;!attachment://content-abcde!> a<b &amp;lt; &amp;amp; &amp;#65; &amp;#x41; R&amp;D; a & b",
    SameTest -> MatchQ,
    TestID   -> "Text-TagAndEntityEscapes"
]

VerificationTest[
    csText @ { "a \[FormalX] ", "\[Alpha]", " \[Rule] b" },
    "a \\[FormalX] \[Alpha] \\[Rule] b",
    SameTest -> MatchQ,
    TestID   -> "Text-PrivateUseCharacters"
]

(* A character that is not in the private use area is written as itself, whatever its name is: a typographic
   apostrophe (U+2019), a dash and typographic quotes stay those characters, in text and in code. *)
VerificationTest[
    With[ { text = FromCharacterCode @ { 105, 116, 8217, 115, 32, 8211, 32, 8220, 120, 8221 } },
        {
            csExactBody @ Cell[ text, "Text" ] === text,
            csCode @ RowBox @ { "f", "[", "\"" <> text <> "\"", "]" } === "f[\"" <> text <> "\"]"
        }
    ],
    { True, True },
    SameTest -> MatchQ,
    TestID   -> "Text-OtherCharactersAsTheyAre"
]

(* Adjacent strings are one text, so what they make together is escaped: *)
VerificationTest[
    csText @ { "[x]", "(y) ~", "~z" },
    "[x\\](y) \\~\\~z",
    SameTest -> MatchQ,
    TestID   -> "Text-AdjacentStrings"
]

(* Linear syntax and control characters can't be in the text, so that part of the string is in <RawBoxes>: *)
VerificationTest[
    csText @ { "ab \!\(\*SuperscriptBox[x, 2]\) cd" <> FromCharacterCode[ 7 ] <> " ef" },
    "ab <RawBoxes>\"\\!\\(\\*SuperscriptBox[x, 2]\\) cd\\007\"</RawBoxes> ef",
    SameTest -> MatchQ,
    TestID   -> "Text-RawCharacters"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Styles*)
VerificationTest[
    csText @ {
        StyleBox[ "bold", FontWeight -> "Bold" ],
        " ",
        StyleBox[ "italic", FontSlant -> Italic ],
        " ",
        StyleBox[ "both", FontWeight -> Bold, FontSlant -> "Italic" ],
        " ",
        StyleBox[ "struck", FontVariations -> { "StrikeThrough" -> True } ],
        " ",
        StyleBox[ "all*", StripOnInput -> False, FontVariations -> { "StrikeThrough" -> True }, FontSlant -> Italic, FontWeight -> Bold ]
    },
    "**bold** *italic* ***both*** ~~struck~~ ~~***all\\****~~",
    SameTest -> MatchQ,
    TestID   -> "Text-Styles"
]

(* A style that markdown can't say is in <RawBoxes>, whole: *)
VerificationTest[
    csText @ {
        StyleBox[ "red", FontColor -> RGBColor[ 1, 0, 0 ] ],
        StyleBox[ "big", FontWeight -> "Bold", FontSize -> 20 ],
        StyleBox[ "two\nlines", FontWeight -> "Bold" ],
        StyleBox[ "a~b", FontVariations -> { "StrikeThrough" -> True } ],
        StyleBox[ RowBox @ { "x", "y" }, FontSlant -> "Italic" ]
    },
    StringJoin[
        "<RawBoxes>StyleBox[\"red\", FontColor -> RGBColor[1, 0, 0]]</RawBoxes>",
        "<RawBoxes>StyleBox[\"big\", FontWeight -> \"Bold\", FontSize -> 20]</RawBoxes>",
        "<RawBoxes>StyleBox[\"two\\nlines\", FontWeight -> \"Bold\"]</RawBoxes>",
        "<RawBoxes>StyleBox[\"a~b\", FontVariations -> {\"StrikeThrough\" -> True}]</RawBoxes>",
        "<RawBoxes>StyleBox[RowBox[{\"x\", \"y\"}], FontSlant -> \"Italic\"]</RawBoxes>"
    ],
    SameTest -> MatchQ,
    TestID   -> "Text-StylesAsRawBoxes"
]

(* Emphasis opens before and closes after a character that is not white space, so text with a space at an end is not
   written with markers: *)
VerificationTest[
    csText @ { StyleBox[ "Note: ", FontWeight -> "Bold" ], StyleBox[ " x", FontSlant -> "Italic" ], StyleBox[ "a b", FontWeight -> "Bold" ] },
    StringJoin[
        "<RawBoxes>StyleBox[\"Note: \", FontWeight -> \"Bold\"]</RawBoxes>",
        "<RawBoxes>StyleBox[\" x\", FontSlant -> \"Italic\"]</RawBoxes>",
        "**a b**"
    ],
    SameTest -> MatchQ,
    TestID   -> "Text-EmphasisWithSpacesAtItsEnds"
]

(* The writer reads asterisks as emphasis only where they are not inside of a word, so bold or italic text that
   touches a letter or a digit is not written with markers. When the text around it is edited, it is still that
   box: *)
VerificationTest[
    With[ { items = { "un", StyleBox[ "frigging", FontWeight -> Bold ], "believable ", StyleBox[ "bold", FontWeight -> Bold ], " (", StyleBox[ "it", FontSlant -> Italic ], ") ", StyleBox[ "a", FontWeight -> Bold ], StyleBox[ "b", FontSlant -> Italic ], "2" } },
        {
            csText @ items,
            csRoundTrip[ Cell[ TextData @ items, "Text" ], StringReplace[ "believable" -> "likely" ] ] === Cell[ TextData[ items /. "believable " -> "likely " ], "Text" ]
        }
    ],
    {
        "un<RawBoxes>StyleBox[\"frigging\", FontWeight -> Bold]</RawBoxes>believable **bold** (*it*) **a**<RawBoxes>StyleBox[\"b\", FontSlant -> Italic]</RawBoxes>2",
        True
    },
    SameTest -> MatchQ,
    TestID   -> "Text-EmphasisInsideWords"
]

(* The writer drops a heading marker at the start of a heading and a list marker at the start of an item. Text of
   such a cell that starts like one has its first character as an entity, so that it is kept when the body is
   edited: *)
VerificationTest[
    {
        csExactBody /@ {
            Cell[ "## not a marker", "Section" ], Cell[ "- dash", "Item" ], Cell[ "12. number", "ItemNumbered" ], Cell[ "* star", "Subitem" ],
            Cell[ "- dash", "Text" ], Cell[ TextData @ { "# ", StyleBox[ "x", FontWeight -> Bold ] }, "Subsection" ]
        },
        csRoundTrip[ Cell[ "## not a marker", "Section" ], StringReplace[ "marker" -> "heading" ] ],
        csRoundTrip[ Cell[ "- dash", "Item" ], StringReplace[ "dash" -> "dashes" ] ],
        csRoundTrip[ Cell[ "12. number", "ItemNumbered" ], StringReplace[ "number" -> "numbers" ] ]
    },
    {
        { "&#35;# not a marker", "&#45; dash", "&#49;2. number", "\\* star", "- dash", "&#35; **x**" },
        Cell[ "## not a heading", "Section" ],
        Cell[ "- dashes", "Item" ],
        Cell[ "12. numbers", "ItemNumbered" ]
    },
    SameTest -> MatchQ,
    TestID   -> "Text-MarkersAtTheStart"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Links*)
VerificationTest[
    csText @ {
        ButtonBox[ "Wolfram", BaseStyle -> "Hyperlink", ButtonData -> { URL[ "https://www.wolfram.com" ], None }, ButtonNote -> "https://www.wolfram.com" ],
        " ",
        ButtonBox[ "Plot", BaseStyle -> "Link", ButtonData -> "paclet:ref/Plot" ],
        " ",
        Cell @ BoxData @ TemplateBox[ { "site", "https://example.com/a" }, "HyperlinkURL" ],
        " ",
        TemplateBox[ { "site", { URL[ "https://example.com/b" ], None }, "https://example.com/b", "HyperlinkActionRecycled", { "HyperlinkActive" }, BaseStyle -> { "Hyperlink" } }, "HyperlinkTemplate" ],
        " ",
        Cell[ BoxData @ TemplateBox[ { Cell @ TextData @ "Table", "paclet:ref/Table" }, "RefLink", BaseStyle -> { "InlineFormula" } ], "InlineFormula" ],
        " ",
        Cell @ BoxData @ TemplateBox[ { "Sin", "paclet:ref/Sin", "https://reference.wolfram.com/language/ref/Sin.html" }, "TextRefLink" ]
    },
    StringJoin[
        "[Wolfram](https://www.wolfram.com) [Plot](paclet:ref/Plot) [site](https://example.com/a) ",
        "[site](https://example.com/b) [Table](paclet:ref/Table) [Sin](paclet:ref/Sin)"
    ],
    SameTest -> MatchQ,
    TestID   -> "Text-Links"
]

(* A link whose label would not read back as one label is in <RawBoxes>. A backslash in a label escapes the character
   after it, so a label can't end with one: *)
VerificationTest[
    csText @ {
        ButtonBox[ "a]b", BaseStyle -> "Hyperlink", ButtonData -> { URL[ "https://example.com" ], None } ],
        ButtonBox[ "a\\", BaseStyle -> "Link", ButtonData -> "paclet:ref/Plot" ],
        ButtonBox[ "a_b", BaseStyle -> "Link", ButtonData -> "paclet:ref/Plot" ]
    },
    StringJoin[
        "<RawBoxes>ButtonBox[\"a]b\", BaseStyle -> \"Hyperlink\", ButtonData -> {URL[\"https://example.com\"], None}]</RawBoxes>",
        "<RawBoxes>ButtonBox[\"a\\\\\", BaseStyle -> \"Link\", ButtonData -> \"paclet:ref/Plot\"]</RawBoxes>",
        "[a_b](paclet:ref/Plot)"
    ],
    SameTest -> MatchQ,
    TestID   -> "Text-LinkAsRawBoxes"
]

(* The label of a link keeps the spaces at its ends: *)
VerificationTest[
    csText @ { "Read the", ButtonBox[ " research ", BaseStyle -> "Hyperlink", ButtonData -> { URL[ "https://example.com" ], None } ], "on this." },
    "Read the[ research ](https://example.com)on this.",
    SameTest -> MatchQ,
    TestID   -> "Text-LinkLabelSpaces"
]

(* The address of a link can hold parentheses in pairs. It comes back as the link that it was: *)
VerificationTest[
    With[ { link = ButtonBox[ " text", BaseStyle -> "Hyperlink", ButtonData -> { URL[ "https://en.wikipedia.org/wiki/Function_(mathematics)" ], None } ] },
        {
            csText @ { "See", link, "." },
            csCells[ "<cell style='Text'>\n" <> csText @ { "See", link, "." } <> "\n</cell>" ]
        }
    ],
    {
        "See[ text](https://en.wikipedia.org/wiki/Function_(mathematics)).",
        {
            Cell[
                TextData @ { "See", ButtonBox[ " text", BaseStyle -> "Hyperlink", ButtonData -> { URL[ "https://en.wikipedia.org/wiki/Function_(mathematics)" ], None }, ButtonNote -> _ ], "." },
                "Text"
            ]
        }
    },
    SameTest -> MatchQ,
    TestID   -> "Text-LinkWithParentheses"
]

(* A label that is a string box is written with its "\\" escapes, which are also the markdown escapes of its
   backslashes, so it comes back as it was: *)
VerificationTest[
    With[ { items = { "See ", Cell @ BoxData @ ToBoxes @ Hyperlink[ "\\\\server\\share", "https://example.com" ], " here." } },
        {
            csText @ items,
            Cases[
                csRoundTrip[ Cell[ TextData @ items, "Text" ], StringReplace[ "here" -> "there" ], False ],
                (ButtonBox | TemplateBox)[ label_String | { label_String, ___ }, ___ ] :> label,
                Infinity
            ]
        }
    ],
    { "See [\\\\\\\\server\\\\share](https://example.com) here.", { "\\\\server\\share" } },
    SameTest -> MatchQ,
    TestID   -> "Text-LinkLabelBackslashes-GH#1931"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Inline Code*)
VerificationTest[
    csText @ {
        Cell[ BoxData @ TemplateBox[ { Cell[ "foo[x]", Background -> None ] }, "ChatCodeInlineTemplate" ], "ChatCodeActive" ],
        " ",
        StyleBox[ "x", "TI" ],
        " ",
        Cell[ BoxData @ RowBox @ { "Plot", "[", RowBox @ { "x", ",", RowBox @ { "y", "\[Rule]", "1" } }, "]" }, "InlineFormula" ],
        " ",
        Cell[ "Global`x", "InlineCode" ]
    },
    "``foo[x]`` ``x`` ``Plot[x, y -> 1]`` ``Global`x``",
    SameTest -> MatchQ,
    TestID   -> "Text-InlineCode"
]

(* Inline code that is more than code, or that the backticks can't hold, is in <RawBoxes>: *)
VerificationTest[
    csText @ { Cell[ BoxData @ SuperscriptBox[ "x", "2" ], "InlineFormula" ], StyleBox[ "a``b", "InlineCode" ] },
    StringJoin[
        "<RawBoxes>Cell[BoxData[SuperscriptBox[\"x\", \"2\"]], \"InlineFormula\"]</RawBoxes>",
        "<RawBoxes>StyleBox[\"a``b\", \"InlineCode\"]</RawBoxes>"
    ],
    SameTest -> MatchQ,
    TestID   -> "Text-InlineCodeAsRawBoxes"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Math*)

(* A formula that was made from LaTeX is written as that LaTeX: *)
VerificationTest[
    csText @ {
        "so ",
        Cell @ BoxData @ FormBox[
            TemplateBox[
                <| "boxes" -> FormBox[ "x", TraditionalForm ], "errors" -> { }, "input" -> "\\lim_{x \\to 2} f(x) = 5", "state" -> "Boxes" |>,
                "TeXAssistantTemplate"
            ],
            TraditionalForm
        ],
        "."
    },
    "so $$\\lim_{x \\to 2} f(x) = 5$$.",
    SameTest -> MatchQ,
    TestID   -> "Text-MathFromTeX"
]

(* Another TraditionalForm formula is converted if it is only layout. This also has to work without a front end, where
   exporting to "TeXFragment" gives an empty formula: *)
VerificationTest[
    csText @ {
        Cell[
            BoxData @ FormBox[ RowBox @ { SuperscriptBox[ "x", "2" ], "+", FractionBox[ "1", "2" ] }, TraditionalForm ],
            FormatType -> TraditionalForm
        ]
    },
    "$$x^2+\\frac{1}{2}$$",
    SameTest -> MatchQ,
    TestID   -> "Text-MathFromBoxes"
]

VerificationTest[
    csText @ {
        Cell @ BoxData @ FormBox[ TagBox[ "x", HoldForm ], TraditionalForm ],
        Cell[ BoxData @ FormBox[ "y", TraditionalForm ], "InlineFormula" ]
    },
    StringJoin[
        "<RawBoxes>Cell[BoxData[FormBox[TagBox[\"x\", HoldForm], TraditionalForm]]]</RawBoxes>",
        "<RawBoxes>Cell[BoxData[FormBox[\"y\", TraditionalForm]], \"InlineFormula\"]</RawBoxes>"
    ],
    SameTest -> MatchQ,
    TestID   -> "Text-MathAsRawBoxes"
]

(* The input of the TeX input assistant can be in dollars of its own, which are not written: *)
VerificationTest[
    csText @ { "from 1 to ", csFormula[ "$n$" ], " or ", csFormula[ "$$x<y$$" ], " or ", csFormula[ "$ {n\\choose 9} $" ] },
    "from 1 to $$n$$ or $$x<y$$ or $$ {n\\choose 9} $$",
    SameTest -> MatchQ,
    TestID   -> "Text-MathWithDollarSigns"
]

(* LaTeX that would make a "$$" with the dollar signs around it can't be written between them: input with a dollar at
   one end only, and input that is more than one formula: *)
VerificationTest[
    csText @ { csFormula[ "$x" ], csFormula[ "x$" ], csFormula[ "$a$ and $b$" ] },
    _String? (StringCount[ #, "<RawBoxes>Cell[BoxData[FormBox[TemplateBox[<|\"boxes\" -> " ] === 3 && StringFreeQ[ #, "$$" ] &),
    SameTest -> MatchQ,
    TestID   -> "Text-MathWithOtherDollarSigns"
]

(* A formula that is not changed is written back as it was, with its dollars, when text next to it changes. One that is
   changed is a new formula: *)
VerificationTest[
    With[ { cell = Cell[ TextData @ { "from 1 to ", csFormula[ "$n$" ], " and to ", csFormula[ "$m$" ], "." }, "Text" ] },
        {
            csRoundTrip[ cell, StringReplace[ "from 1" -> "from 2" ] ],
            csRoundTrip[ cell, StringReplace[ "$$m$$" -> "$$k$$" ] ]
        }
    ],
    {
        Cell[ TextData @ { "from 2 to ", csFormula[ "$n$" ], " and to ", csFormula[ "$m$" ], "." }, "Text" ],
        Cell[
            TextData @ {
                "from 1 to ",
                csFormula[ "$n$" ],
                " and to ",
                Cell @ BoxData @ FormBox[ TemplateBox[ KeyValuePattern @ { "input" -> "k", "state" -> "Boxes" }, "TeXAssistantTemplate" ], TraditionalForm ],
                "."
            },
            "Text"
        ]
    },
    SameTest -> MatchQ,
    TestID   -> "WriteText-MathWithDollarSigns"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Tables*)
(* The table of the chat formatter is a markdown table on unwrapped lines. When the text next to it changes, it is
   still the table that it was: *)
VerificationTest[
    Module[ { items, body },
        items = FormatMarkdown[ "Before\n\n| Name | Value |\n| --- | --- |\n| a | " <> StringRepeat[ "long ", 60 ] <> "|\n\nAfter" ];
        body = csText @ items;
        {
            StringCount[ body, "long" ],
            StringCases[ body, StartOfLine ~~ "| Name" ~~ Except[ "\n" ].. ],
            Cases[ items, Cell[ _BoxData, "TextTableForm", ___ ] ] ===
                Cases[ First @ First @ csRoundTrip[ Cell[ TextData @ items, "Text" ], StringReplace[ "After" -> "Later" ] ], Cell[ _BoxData, "TextTableForm", ___ ] ]
        }
    ],
    { 60, { _String? (StringMatchQ[ "| Name" ~~ " "... ~~ " | Value" ~~ " "... ~~ " |" ]) }, True },
    SameTest -> MatchQ,
    TestID   -> "Text-Table"
]

(* A backslash in a plain-text entry is written once, so the formatter reads the entry back as it was when another
   entry changes: *)
VerificationTest[
    Cases[
        csRoundTrip[
            First @ FormatChatOutput[ "| Name | Path |\n|---|---|\n| a | C:\\new\\temp |", <| "Status" -> "Finished" |> ],
            StringReplace[ "| a " -> "| b " ],
            False
        ],
        GridBox[ grid_, ___ ] :> grid[[ 2, 2 ]],
        Infinity
    ],
    { "\"C:\\\\new\\\\temp\"" },
    SameTest -> MatchQ,
    TestID   -> "Text-Table-Backslashes-GH#1931"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Boxes in Cells of Text*)

(* A cell of text whose content is boxes (a formula, a table) has the body that the boxes would have as an inline cell
   in text, and is written from it: *)
VerificationTest[
    {
        csExactBody @ Cell[ BoxData @ FormBox[ RowBox @ { "a", "=", "b" }, TraditionalForm ], "DisplayFormula" ],
        csExactBody @ Cell[ BoxData @ GridBox @ { { SqrtBox[ "1" ], "2" } }, "Text" ],
        csExactBody @ Cell[ BoxData @ RowBox @ { "a", "+", "b" }, "Program" ]
    },
    { "$$a=b$$", "<RawBoxes>Cell[BoxData[GridBox[{{SqrtBox[\"1\"], \"2\"}}]]]</RawBoxes>", "a + b" },
    SameTest -> MatchQ,
    TestID   -> "Body-BoxesInCellsOfText"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Formulas in Cells of Code*)

(* A cell with a code style is code whatever it holds. One whose whole content is a TraditionalForm box (input that
   was typed in that form, such as the assignment of a matrix) is that box and not a formula, which a text cell with
   the same content is. An edit then changes the boxes of the cell, and the kernel still reads the assignment. *)
VerificationTest[
    With[ { boxes = FormBox[ RowBox @ { "M", "=", RowBox @ { "(", GridBox @ { { "1", RowBox @ { "-", "b" } }, { "0", "d" } }, ")" } }, TraditionalForm ] },
        {
            csExactBody @ Cell[ BoxData @ boxes, "Input" ],
            csExactBody @ Cell[ BoxData @ boxes, "Output" ] === csExactBody @ Cell[ BoxData @ boxes, "Input" ],
            StringStartsQ[ csExactBody @ Cell[ BoxData @ boxes, "DisplayFormula" ], "$$M=\\left(" ],
            csHeld @ csRoundTrip[ Cell[ BoxData @ boxes, "Input" ], StringReplace[ "RowBox[{\"-\", \"b\"}]" -> "\"b\"" ] ],
            csCells[ "<cell style='Input'>\n$$x^2$$\n</cell>" ]
        }
    ],
    {
        "<RawBoxes>FormBox[RowBox[{\"M\", \"=\", RowBox[{\"(\", GridBox[{{\"1\", RowBox[{\"-\", \"b\"}]}, {\"0\", \"d\"}}], \")\"}]}], TraditionalForm]</RawBoxes>",
        True,
        True,
        HoldComplete[ M = { { 1, b }, { 0, d } } ],
        { Cell[ BoxData @ RowBox @ { RowBox @ { "$$x", "^", "2" }, "$$" }, "Input" ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Body-FormulaInCellOfCode"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Grids of Text*)

(* In a cell of text, a grid whose entries are all plain text is a markdown table, also in the wrappers that TableForm,
   Grid and Column put around it: with the headings that it has, and with an empty header row otherwise. *)
VerificationTest[
    With[
        {
            table = TagBox[
                TagBox[
                    GridBox[
                        { { TagBox[ "First", HoldForm ], TagBox[ "Second", HoldForm ], TagBox[ "Third", HoldForm ] }, { "a", "b", "c" }, { "d", "e", "f" } },
                        GridBoxAlignment -> { "Columns" -> { { Left } }, "Rows" -> { { Baseline } } },
                        GridBoxDividers -> { "Columns" -> { { False } }, "Rows" -> { False, True, { False }, False } }
                    ],
                    { None, OutputFormsDump`HeadedColumns }
                ],
                Function[ BoxForm`e$, TableForm[ BoxForm`e$, TableHeadings -> { None, { "First", "Second", "Third" } } ] ]
            ]
        },
        {
            csExactBody @ Cell[ BoxData @ table, "Text" ],
            csExactBody @ Cell[ BoxData @ TagBox[ GridBox[ { { "\"a\"", "\"b\"" }, { "\"c\"", "\"d\"" } }, AutoDelete -> False ], "Grid" ], "Text" ],
            csExactBody @ Cell[ BoxData @ TagBox[ GridBox[ { { "\"a\"" }, { "\"b\"" } }, DefaultBaseStyle -> "Column" ], "Column" ], "Text" ],
            csExactBody @ Cell[ BoxData @ GridBox @ { { "1", "2" } }, "Text" ]
        }
    ],
    {
        "| First | Second | Third |\n| :---- | :----- | :---- |\n| a     | b      | c     |\n| d     | e      | f     |",
        "|   |   |\n| - | - |\n| a | b |\n| c | d |",
        "|   |\n| - |\n| a |\n| b |",
        "|   |   |\n| - | - |\n| 1 | 2 |"
    },
    SameTest -> MatchQ,
    TestID   -> "Body-GridOfText"
]

(* A grid stays boxes if an entry is not plain text on one line, if it has no text at all (the default markdown has no
   table for it), and in code, where it is a matrix: *)
VerificationTest[
    {
        csExactBody @ Cell[ BoxData @ GridBox @ { { "1", RowBox @ { "-", "2" } } }, "Text" ],
        csExactBody @ Cell[ BoxData @ GridBox @ { { "a\nb", "c" } }, "Text" ],
        csExactBody @ Cell[ BoxData @ GridBox @ { { "", "" }, { "", "" } }, "Text" ],
        csCode @ RowBox @ { "m", "=", GridBox @ { { "1", "2" }, { "3", "4" } } },
        csCode @ GridBox @ { { "1", "2" }, { "3", "4" } }
    },
    {
        "<RawBoxes>Cell[BoxData[GridBox[{{\"1\", RowBox[{\"-\", \"2\"}]}}]]]</RawBoxes>",
        "<RawBoxes>Cell[BoxData[GridBox[{{\"a\\nb\", \"c\"}}]]]</RawBoxes>",
        "<RawBoxes>Cell[BoxData[GridBox[{{\"\", \"\"}, {\"\", \"\"}}]]]</RawBoxes>",
        "m = <RawBoxes>GridBox[{{\"1\", \"2\"}, {\"3\", \"4\"}}]</RawBoxes>",
        "<RawBoxes>GridBox[{{\"1\", \"2\"}, {\"3\", \"4\"}}]</RawBoxes>"
    },
    SameTest -> MatchQ,
    TestID   -> "Body-GridAsRawBoxes"
]

(* An inline cell with such a grid is a table if it is on lines of its own. Anywhere else the text after it would read
   as part of its last row, so it is boxes there. This also holds for the table that the chat formatter makes. *)
VerificationTest[
    With[ { grid = Cell @ BoxData @ TagBox[ GridBox @ { { "\"a\"", "\"b\"" }, { "\"c\"", "\"d\"" } }, "Grid" ] },
        {
            csText @ { "A table:\n", grid, "\nand text." },
            csText @ { grid },
            csText @ { "A table ", grid, "\nand text." },
            csText @ { "A table:\n", grid, " and text." },
            StringCount[ csText @ Append[ FormatMarkdown[ "Before\n\n| Name | Value |\n| --- | --- |\n| a | 1 |" ], " and text." ], "<RawBoxes>Cell[BoxData[" ]
        }
    ],
    {
        "A table:\n|   |   |\n| - | - |\n| a | b |\n| c | d |\nand text.",
        "|   |   |\n| - | - |\n| a | b |\n| c | d |",
        _String? (StringStartsQ[ "A table <RawBoxes>Cell[BoxData[TagBox[GridBox[" ]),
        _String? (StringMatchQ[ "A table:\n<RawBoxes>Cell[BoxData[TagBox[GridBox[" ~~ __ ~~ "</RawBoxes> and text." ]),
        1
    },
    SameTest -> MatchQ,
    TestID   -> "Text-GridOfText"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Raw Boxes*)
VerificationTest[
    csText @ { "a ", Cell[ BoxData @ RowBox @ { "x", "+", "y" }, "Output", FontSize -> 10 ], " b ", Cell[ "c", "MyStyle" ] },
    StringJoin[
        "a <RawBoxes>Cell[BoxData[RowBox[{\"x\", \"+\", \"y\"}]], \"Output\", FontSize -> 10]</RawBoxes>",
        " b <RawBoxes>Cell[\"c\", \"MyStyle\"]</RawBoxes>"
    ],
    SameTest -> MatchQ,
    TestID   -> "Text-RawBoxes"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Originals*)

(* Reading records what each piece of a body stands for, for the writer (see "Writing Text" and "Writing Code" for
   what it does with the records). Nothing is recorded unless the caller asks for it, and nothing for a cell without
   an id: *)
VerificationTest[
    {
        csText @ { StyleBox[ "x", FontWeight -> "Bold" ], StyleBox[ "red", FontColor -> RGBColor[ 1, 0, 0 ] ] },
        Wolfram`Chatbook`Common`$cellOriginals,
        csStores @ Block[ { Wolfram`Chatbook`Common`$cellIDFunction = None & },
            { csExact @ Cell[ TextData @ { StyleBox[ "x", FontWeight -> "Bold" ] }, "Text" ], Wolfram`Chatbook`Common`$cellOriginals }
        ]
    },
    {
        "**x**<RawBoxes>StyleBox[\"red\", FontColor -> RGBColor[1, 0, 0]]</RawBoxes>",
        None,
        { "<cell style='Text'>\n**x**\n</cell>", <| |> }
    },
    SameTest -> MatchQ,
    TestID   -> "Originals-NoneByDefault"
]

(* The ExpressionUUID of an inline cell is left out, so that inline cells that read the same are the same piece: *)
VerificationTest[
    csText @ {
        Cell[ BoxData @ RowBox @ { "f", "[", "x", "]" }, "InlineFormula", ExpressionUUID -> "5ec7a6f0-4a9d-4b62-8d0c-0d4f4a3c2b1a" ],
        Cell[ BoxData @ RowBox @ { "f", "[", "x", "]" }, "InlineFormula", ExpressionUUID -> "0d4f4a3c-4a9d-4b62-8d0c-5ec7a6f02b1a" ],
        Cell[ BoxData @ SqrtBox[ "x" ], "InlineFormula", ExpressionUUID -> "8d0c0d4f-4a9d-4b62-8d0c-0d4f4a3c2b1a" ]
    },
    "``f[x]````f[x]``<RawBoxes>Cell[BoxData[SqrtBox[\"x\"]], \"InlineFormula\"]</RawBoxes>",
    SameTest -> MatchQ,
    TestID   -> "Originals-InlineCellUUIDs"
]

(* Each cell has its own records: the same markdown gives each cell the boxes that it had. Reading a cell again
   replaces what was recorded for it, so a piece that the cell no longer has is not its own any more (here it is found
   in the other cell): *)
VerificationTest[
    csStores @ Module[ { cells, changed, read },
        cells   = {
            Cell[ TextData @ { StyleBox[ "x", FontWeight -> "Bold" ], " a" }, "Text" ],
            Cell[ TextData @ { StyleBox[ "x", FontWeight -> Bold, StripOnInput -> False ], " a" }, "Text" ]
        };
        changed = Cell[ TextData @ { "only ", StyleBox[ "y", FontSlant -> "Italic" ] }, "Text" ];
        read    = csExact @ Notebook @ cells;
        {
            csCells[
                StringReplace[ read, " a" -> " b" ],
                "Cells"     -> <| "c1" -> cells[[ 1 ]], "c2" -> cells[[ 2 ]] |>,
                "Originals" -> Wolfram`Chatbook`Common`$cellOriginals
            ],
            csExact @ changed;
            csCells[
                "<cell id='c1'>\n**x** and *y*\n</cell>",
                "Cells"     -> <| "c1" -> changed, "c2" -> cells[[ 2 ]] |>,
                "Originals" -> Wolfram`Chatbook`Common`$cellOriginals
            ]
        }
    ],
    {
        {
            Cell[ TextData @ { StyleBox[ "x", FontWeight -> "Bold" ], " b" }, "Text" ],
            Cell[ TextData @ { StyleBox[ "x", FontWeight -> Bold, StripOnInput -> False ], " b" }, "Text" ]
        },
        { Cell[ TextData @ { StyleBox[ "x", FontWeight -> Bold, StripOnInput -> False ], " and ", StyleBox[ "y", FontSlant -> "Italic" ] }, "Text" ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Originals-PerCellAndReadAgain"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*URIs*)

(* A graphic is a URI for its boxes, which are kept as they are. They are in $attachments in the form that is made an
   image for multimodal chats, and reading notes the key: *)
VerificationTest[
    csStores @ Module[ { graphics, body, key },
        graphics = GraphicsBox[ { RGBColor[ 1, 0, 0 ], DiskBox[ { 0, 0 } ] }, ImageSize -> 50 ];
        body = csCode @ RowBox @ { "ImageResize", "[", RowBox @ { graphics, ",", "100" }, "]" };
        key = csKey @ body;
        {
            body === "ImageResize[![Image](attachment://" <> key <> "), 100]",
            Wolfram`Chatbook`Common`$attachments[ key ] === With[ { boxes = graphics }, HoldComplete @ RawBoxes @ StyleBox[ boxes, "GraphicsRawBoxes" ] ],
            Wolfram`Chatbook`Common`graphicsQ @@ Wolfram`Chatbook`Common`$attachments[ key ],
            Keys @ Wolfram`Chatbook`Common`$notebookAttachments === { key }
        }
    ],
    { True, True, True, True },
    SameTest -> MatchQ,
    TestID   -> "URI-Graphics"
]

(* An inline cell with a graphic is a URI for the cell: *)
VerificationTest[
    csStores @ Module[ { cell, body, key },
        cell = Cell[ BoxData @ GraphicsBox[ { DiskBox[ { 0, 0 } ] }, ImageSize -> 20 ], FontSize -> 10 ];
        body = csText @ { "see ", cell, " here" };
        key = csKey @ body;
        {
            body === "see ![Image](attachment://" <> key <> ") here",
            Wolfram`Chatbook`Common`$attachments[ key ] === With[ { boxes = cell }, HoldComplete @ RawBoxes @ StyleBox[ boxes, "GraphicsRawBoxes" ] ]
        }
    ],
    { True, True },
    SameTest -> MatchQ,
    TestID   -> "URI-GraphicsInText"
]

(* Dynamic boxes are a URI for the boxes, which are kept as they are and not interpreted: *)
VerificationTest[
    csStores @ Block[ { $csRan = False },
        Module[ { dynamic, body, key },
            dynamic = DynamicModuleBox[
                { },
                InterpretationBox[ "x", $csRan = True ],
                Initialization :> ($csRan = True)
            ];
            body = csCode @ RowBox @ { "f", "[", dynamic, "]" };
            key = csKey @ body;
            {
                body === "f[![DynamicModuleBox](expression://" <> key <> ")]",
                Wolfram`Chatbook`Common`$attachments[ key ] === With[ { boxes = dynamic }, HoldComplete @ RawBoxes @ boxes ],
                $csRan
            }
        ]
    ],
    { True, True, False },
    SameTest -> MatchQ,
    TestID   -> "URI-DynamicBoxes"
]

(* Boxes are a URI when they are longer than 2000 characters as <RawBoxes>: *)
VerificationTest[
    csStores @ Module[ { small, large, bodies },
        small  = GridBox @ Table[ ToString[ i + j ], { i, 10 }, { j, 10 } ];
        large  = GridBox @ Table[ ToString[ i + j ], { i, 20 }, { j, 20 } ];
        bodies = csCode /@ { small, large };
        {
            StringStartsQ[ bodies[[ 1 ]], "<RawBoxes>GridBox[" ],
            StringMatchQ[ bodies[[ 2 ]], "![GridBox](expression://content-" ~~ WordCharacter.. ~~ ")" ],
            Wolfram`Chatbook`Common`$attachments[ csKey @ bodies[[ 2 ]] ] === With[ { boxes = large }, HoldComplete @ RawBoxes @ boxes ],
            Length @ Wolfram`Chatbook`Common`$attachments
        }
    ],
    { True, True, True, 1 },
    SameTest -> MatchQ,
    TestID   -> "URI-LargeBoxes"
]

(* A list literal of data whose tokens are longer than 2000 characters is a link with a preview of its items, the same
   for every reader. The link stands for the boxes of the list, as for other boxes: *)
VerificationTest[
    csStores @ Module[ { list, body, key },
        list = csList[ ToString /@ Range[ 1000 ] ];
        body = csCode @ RowBox @ { "data", "=", list };
        key = csKey @ body;
        {
            body === "data = ![List of 1,000 numbers: 1, 2, 3, 4, \[Ellipsis], 999, 1000](expression://" <> key <> ")",
            Wolfram`Chatbook`Common`$attachments[ key ] === With[ { boxes = list }, HoldComplete @ RawBoxes @ boxes ],
            Keys @ Wolfram`Chatbook`Common`$notebookAttachments === { key }
        }
    ],
    { True, True, True },
    SameTest -> MatchQ,
    TestID   -> "URI-LongData"
]

(* A list of data of 2000 characters is code, and one of 2001 is a link: *)
VerificationTest[
    csStores @ {
        csCode @ csList @ Append[ ConstantArray[ "1", 998 ], "10" ],
        csCode @ csList @ ConstantArray[ "1", 1000 ]
    },
    {
        "{" <> StringRiffle[ Append[ ConstantArray[ "1", 998 ], "10" ], ", " ] <> "}",
        _String? (StringMatchQ[ "![List of 1,000 numbers: 1, 1, 1, 1, \[Ellipsis], 1, 1](expression://content-" ~~ WordCharacter.. ~~ ")" ])
    },
    SameTest -> MatchQ,
    TestID   -> "URI-ShortData"
]

(* The preview says what kind of items the list has: numbers (also negative ones and numbers with marks), strings,
   lists, or items of more than one kind. An item that is longer than 24 characters is cut to its first 20 (with the
   quote that closes a string that the cut left open), and one that has a character that could end the label is an
   ellipsis. *)
VerificationTest[
    csStores @ Map[
        First[ StringCases[ csCode @ #, StartOfString ~~ "![" ~~ label: Except[ "]" ].. ~~ "](expression://" :> label ], None ] &,
        {
            ToBoxes @ Partition[ Range[ 1200 ], 3 ],
            csList @ Join[ { RowBox @ { "-", "1.5" }, "2.5`*^-7" }, ToString /@ Range[ 1000 ] ],
            csList @ Table[ "\"abc" <> ToString @ i <> "\"", { i, 400 } ],
            csList @ Join[ { "True" }, ToString /@ Range[ 1000 ] ],
            csList @ Join[ { "\"" <> StringRepeat[ "x", 30 ] <> "\"", "\"a]b\"" }, ConstantArray[ "\"s\"", 1000 ] ],
            csList @ ConstantArray[ csList @ { "0.1718633298948895`", "0.25008688795950684`" }, 100 ],
            csList @ ConstantArray[ "0.14285714285714285714`20.", 200 ],
            csList @ ConstantArray[ csList @ { "\"abcdefghij\"", "\"klmnopqrstuvwxyz\"" }, 100 ]
        }
    ],
    {
        "List of 400 lists: {1, 2, 3}, {4, 5, 6}, {7, 8, 9}, {10, 11, 12}, \[Ellipsis], {1195, 1196, 1197}, {1198, 1199, 1200}",
        "List of 1,002 numbers: -1.5, 2.5`*^-7, 1, 2, \[Ellipsis], 999, 1000",
        "List of 400 strings: \"abc1\", \"abc2\", \"abc3\", \"abc4\", \[Ellipsis], \"abc399\", \"abc400\"",
        "List of 1,001 items: True, 1, 2, 3, \[Ellipsis], 999, 1000",
        "List of 1,002 strings: \"xxxxxxxxxxxxxxxxxxx\[Ellipsis]\", \[Ellipsis], \"s\", \"s\", \[Ellipsis], \"s\", \"s\"",
        "List of 100 lists: {0.1718633298948895`\[Ellipsis], {0.1718633298948895`\[Ellipsis], {0.1718633298948895`\[Ellipsis], {0.1718633298948895`\[Ellipsis], \[Ellipsis], {0.1718633298948895`\[Ellipsis], {0.1718633298948895`\[Ellipsis]",
        "List of 200 numbers: 0.142857142857142857\[Ellipsis], 0.142857142857142857\[Ellipsis], 0.142857142857142857\[Ellipsis], 0.142857142857142857\[Ellipsis], \[Ellipsis], 0.142857142857142857\[Ellipsis], 0.142857142857142857\[Ellipsis]",
        "List of 100 lists: {\"abcdefghij\", \"klmn\[Ellipsis]\", {\"abcdefghij\", \"klmn\[Ellipsis]\", {\"abcdefghij\", \"klmn\[Ellipsis]\", {\"abcdefghij\", \"klmn\[Ellipsis]\", \[Ellipsis], {\"abcdefghij\", \"klmn\[Ellipsis]\", {\"abcdefghij\", \"klmn\[Ellipsis]\""
    },
    SameTest -> MatchQ,
    TestID   -> "URI-DataKinds"
]

(* So a label has no open string, and a cell tag after the link on the same line is still read as one, even if a quote
   follows it: *)
VerificationTest[
    csStores @ Module[ { body },
        body = csCode @ csList @ Prepend[ ConstantArray[ "\"s\"", 700 ], "\"" <> StringRepeat[ "a", 30 ] <> "\"" ];
        {
            StringContainsQ[ body, "\"aaaaaaaaaaaaaaaaaaa\[Ellipsis]\", " ],
            Cases[
                csCells[ "<cell style='Input'>" <> body <> "</cell><cell style='Text'>Say \"hi\"</cell>" ],
                Cell[ _, style_String, ___ ] :> style
            ]
        }
    ],
    { True, { "Input", "Text" } },
    SameTest -> MatchQ,
    TestID   -> "URI-DataLabelOneLine"
]

(* A long list with anything but data in it is code as before: a symbol, a call, strings of more than 100 characters,
   or digits that are not ASCII (which are a symbol) *)
VerificationTest[
    csStores @ Module[ { lists },
        lists = {
            Prepend[ ToString /@ Range[ 1000 ], "x" ],
            Prepend[ ToString /@ Range[ 1000 ], RowBox @ { "f", "[", "1", "]" } ],
            ConstantArray[ "\"" <> StringRepeat[ "y", 120 ] <> "\"", 30 ],
            ConstantArray[ "\:0663\:0664", 1000 ]
        };
        {
            (csCode @ csList @ # &) /@ lists === ("{" <> StringRiffle[ Replace[ #, RowBox @ { "f", "[", "1", "]" } -> "f[1]", { 1 } ], ", " ] <> "}" &) /@ lists,
            Wolfram`Chatbook`Common`$attachments
        }
    ],
    { True, <| |> },
    SameTest -> MatchQ,
    TestID   -> "URI-LongNonData"
]

(* So is a long list with an empty item, whose value has a Null that a preview would not count: a comma at the end, at
   the start or twice *)
VerificationTest[
    csStores @ Module[ { items },
        items = Riffle[ ToString /@ Range[ 1000 ], "," ];
        {
            StringFreeQ[ csCode @ RowBox @ { "{", RowBox @ Append[ items, "," ], "}" }, "://" ],
            StringFreeQ[ csCode @ RowBox @ { "{", RowBox @ Prepend[ items, "," ], "}" }, "://" ],
            StringFreeQ[ csCode @ RowBox @ { "{", RowBox @ Insert[ items, ",", 2 ], "}" }, "://" ],
            Wolfram`Chatbook`Common`$attachments
        }
    ],
    { True, True, True, <| |> },
    SameTest -> MatchQ,
    TestID   -> "URI-DataEmptyItems"
]

(* Only the list is a link: *)
VerificationTest[
    csStores @ csCode @ RowBox @ { "ListPlot", "[", csList[ ToString /@ Range[ 1000 ] ], "]" },
    _String? (StringMatchQ[ "ListPlot[![List of 1,000 numbers: 1, 2, 3, 4, \[Ellipsis], 999, 1000](expression://content-" ~~ WordCharacter.. ~~ ")]" ]),
    SameTest -> MatchQ,
    TestID   -> "URI-DataInCall"
]

(* A list typed over several lines has white space next to its brackets, at any level: here the rows of a matrix are on
   lines of their own, and then also their brackets. Such a list is data, and its link stands for its boxes as they
   were: *)
VerificationTest[
    csStores @ Module[ { rows, lines, lists },
        rows = Table[ RowBox @ Riffle[ ToString /@ Range[ 3 i - 2, 3 i ], "," ], { i, 500 } ];
        lines[ items_List ] := RowBox @ Flatten @ Riffle[ items, { { ",", "\n", "  " } } ];
        lists = {
            RowBox @ { "{", "\n", "  ", lines[ RowBox @ { "{", #, "}" } & /@ rows ], "\n", "}" },
            RowBox @ {
                "{",
                "\[IndentingNewLine]",
                "  ",
                lines[ RowBox @ { "{", "\[IndentingNewLine]", "    ", #, "\[IndentingNewLine]", "  ", "}" } & /@ rows ],
                "\[IndentingNewLine]",
                "}"
            }
        };
        Map[
            Function[ list,
                With[ { cell = Cell[ BoxData @ RowBox @ { "data", "=", list }, "Input" ] },
                    With[ { key = csKey @ csExactBody @ cell },
                        {
                            csExactBody @ cell === StringJoin[
                                "data = ![List of 500 lists: {1, 2, 3}, {4, 5, 6}, {7, 8, 9}, {10, 11, 12}, \[Ellipsis], ",
                                "{1495, 1496, 1497}, {1498, 1499, 1500}](expression://",
                                key,
                                ")"
                            ],
                            Wolfram`Chatbook`Common`$attachments[ key ] === HoldComplete @ RawBoxes @ list,
                            csRoundTrip[ cell, StringReplace[ "\ndata = " -> "\nvalues = " ] ] ===
                                Cell[ BoxData @ RowBox @ { "values", "=", list }, "Input" ]
                        }
                    ]
                ]
            ],
            lists
        ]
    ],
    { { True, True, True }, { True, True, True } },
    SameTest -> MatchQ,
    TestID   -> "URI-LongDataOnLines"
]

(* A caret or a selection that ends next to a bracket of a long list of data (before the list, right after its "{",
   after the list) is written next to its link. One inside the list keeps the list code. *)
VerificationTest[
    csStores @ Module[ { list, length, selected },
        list = csList[ ToString /@ Range[ 1000 ] ];
        length = StringLength @ StringJoin @ Cases[ list, _String, Infinity ];
        selected[ pos_ ] := StringReplace[
            csBody @ csSelected[ Cell[ BoxData @ list, "Input" ], pos ],
            "![List of 1,000 numbers: 1, 2, 3, 4, \[Ellipsis], 999, 1000](expression://content-" ~~ WordCharacter.. ~~ ")" -> "LINK"
        ];
        selected /@ { { 0, 0 }, { 1, 1 }, { length, length }, { 0, length }, { 2, 2 } }
    ],
    {
        "<selection></selection>LINK",
        "<selection></selection>LINK",
        "LINK<selection></selection>",
        "<selection>LINK</selection>",
        _String? (StringStartsQ[ "{1<selection></selection>, 2, 3, " ])
    },
    SameTest -> MatchQ,
    TestID   -> "URI-LongDataSelection"
]

(* What exact reading adds to $attachments is bounded by number and by size: the boxes that were read longest ago are
   dropped first, and reading boxes again makes them the newest. Other attachments stay. *)
VerificationTest[
    csStores @ Module[ { boxes, other, keys },
        (* GraphicsBox holds its arguments *)
        boxes = Function[ r, GraphicsBox[ { DiskBox[ { 0, 0 }, r ] } ] ] /@ { 1, 2, 3 };
        other = csKey @ MakeExpressionURI[ "kept" ];
        {
            Block[ { Wolfram`Chatbook`Serialization`Private`$maxNotebookAttachments = 2 },
                keys = csKey @* csCode /@ boxes[[ { 1, 2, 1, 3 } ]];
                { keys[[ 1 ]] === keys[[ 3 ]], Keys @ Wolfram`Chatbook`Common`$attachments === { other, keys[[ 3 ]], keys[[ 4 ]] } }
            ],
            Block[ { Wolfram`Chatbook`Serialization`Private`$maxNotebookAttachmentBytes = ByteCount @ First @ boxes + 1 },
                keys = csKey @* csCode /@ boxes;
                Keys @ Wolfram`Chatbook`Common`$attachments === { other, keys[[ 3 ]] }
            ]
        }
    ],
    { { True, True }, True },
    SameTest -> MatchQ,
    TestID   -> "URI-AttachmentsBound"
]

(* The default serialization of graphics is not changed by any of this: *)
VerificationTest[
    csStores @ {
        CellToString[ Cell[ BoxData @ GraphicsBox[ { DiskBox[ { 0, 0 } ] } ], "Output" ], "ContentTypes" -> { "Text", "Image" } ],
        Wolfram`Chatbook`Common`$notebookAttachments
    },
    { _String? (StringContainsQ[ "\\!\\(\\*MarkdownImageBox[\"![Image](attachment://content-" ]), <| |> },
    SameTest -> MatchQ,
    TestID   -> "URI-DefaultUnchanged"
]

(* Nor is the default serialization of long data: *)
VerificationTest[
    csStores @ {
        CellToString @ Cell[ BoxData @ RowBox @ { "data", "=", csList[ ToString /@ Range[ 1000 ] ] }, "Input" ],
        Wolfram`Chatbook`Common`$notebookAttachments
    },
    { _String? (StringContainsQ[ #, "data = {1, 2, 3, " ] && StringContainsQ[ #, "999, 1000}" ] && StringFreeQ[ #, "://" ] &), <| |> },
    SameTest -> MatchQ,
    TestID   -> "URI-DataDefaultUnchanged"
]

(* A chat gets the link of a graphic without the MarkdownImageBox, and a multimodal chat its image after it: *)
VerificationTest[
    csStores @ Block[ { Wolfram`Chatbook`Common`$multimodalMessages = True },
        Module[ { cell, chat, link },
            cell = Cell[ BoxData @ GraphicsBox[ { DiskBox[ { 0, 0 } ] } ], "Output" ];
            chat = Wolfram`Chatbook`ChatMessages`Private`cellToString @ cell;
            link = First @ StringCases[ chat, "![Image](attachment://content-" ~~ WordCharacter.. ~~ ")" ];
            {
                StringFreeQ[ chat, "MarkdownImageBox" ],
                StringContainsQ[
                    CellToString[ cell, "ContentTypes" -> { "Text", "Image" } ],
                    "\\!\\(\\*MarkdownImageBox[\"" <> link <> "\"]\\)"
                ],
                Count[
                    Wolfram`Chatbook`Common`expandMultimodalString @ chat,
                    KeyValuePattern[ "Type" -> "Image" ]
                ]
            }
        ]
    ],
    { True, True, 1 },
    SameTest -> MatchQ,
    TestID   -> "URI-ChatLinks"
]

(* An audio box is cached by its URI, so that public output keeps the AudioBox after a chat serialized it and a chat
   gets the link after public output, and a chat that gets a cached URI still gets the base prompt for links: *)
VerificationTest[
    csStores @ Module[ { cell, collects },
        cell = Cell[ BoxData @ ToBoxes @ Audio[ Table[ Sin[ 440 * 2 * Pi * t ], { t, 0, 0.1, 1 / 8000. } ], SampleRate -> 8000 ], "Output" ];
        collects // Attributes = { HoldFirst };
        collects[ eval_ ] := Wolfram`Chatbook`Common`withBasePromptBuilder @ {
            eval,
            MemberQ[ Wolfram`Chatbook`Common`collectedBasePromptNames[ ], "ExpressionURIs" ]
        };
        {
            collects @ CellToString @ cell,
            collects @ Wolfram`Chatbook`ChatMessages`Private`cellToString @ cell,
            collects @ CellToString @ cell,
            collects @ Wolfram`Chatbook`ChatMessages`Private`cellToString @ cell
        }
    ],
    { { public_, True }, { chat_, True }, { public_, True }, { chat_, True } } /; And[
        StringContainsQ[ public, "\\!\\(\\*AudioBox[\"![Embedded Audio Player](audio://content-" ],
        StringContainsQ[ chat, "![Embedded Audio Player](audio://content-" ],
        StringFreeQ[ chat, "AudioBox" ]
    ],
    SameTest -> MatchQ,
    TestID   -> "URI-ChatLinks-Audio"
]

(* The other chat-only callers of CellToString give links too. A Wolfram|Alpha result with boxes: *)
VerificationTest[
    csStores @ Wolfram`Chatbook`Tools`Private`waResultText0[
        <| "Content" -> RawBoxes @ RowBox @ { "x", "=", GraphicsBox @ DiskBox @ { 0, 0 } } |>
    ],
    s_String /; StringMatchQ[ s, "x = ![Image](attachment://content-" ~~ WordCharacter.. ~~ ")" ],
    SameTest -> MatchQ,
    TestID   -> "URI-ChatLinks-WolframAlpha"
]

(* A cell with audio in the notebook tools: *)
VerificationTest[
    csStores @ Wolfram`Chatbook`Tools`NotebookTools`Private`cellText[
        Cell[ BoxData @ ToBoxes @ Audio[ Table[ Sin[ 440 * 2 * Pi * t ], { t, 0, 0.1, 1 / 8000. } ], SampleRate -> 8000 ], "Output" ],
        Infinity
    ],
    s_String /; StringMatchQ[
        s,
        "<cell id='c1' style='Output'>\n![Embedded Audio Player](audio://content-" ~~ WordCharacter.. ~~ ")\n</cell>"
    ],
    SameTest -> MatchQ,
    TestID   -> "URI-ChatLinks-NotebookTools"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Automatic*)

(* With "PreserveBoxes" -> Automatic, cells that evaluation made keep the lossy body and its length limit: *)
VerificationTest[
    CellToString[
        Notebook @ {
            Cell[ BoxData @ RowBox @ { SuperscriptBox[ "x", "2" ], "+", "1" }, "Input", CellLabel -> "In[1]:=" ],
            Cell[ BoxData @ RowBox @ { SuperscriptBox[ "x", "2" ], "+", "1" }, "Output", CellLabel -> "Out[1]=" ],
            Cell[ BoxData @ SuperscriptBox[ "y", "2" ], "Print" ],
            Cell[ BoxData @ SuperscriptBox[ "z", "2" ], "Echo" ],
            Cell[ BoxData @ TemplateBox[ { "Power", "infy", "\"Infinite expression 1/0 encountered.\"", 2, 1, 1, 123, "Local" }, "MessageTemplate" ], "Message", "MSG" ],
            Cell[ TextData @ { "A ", StyleBox[ "red", FontColor -> RGBColor[ 1, 0, 0 ] ], " word" }, "ChatOutput" ],
            Cell[ TextData @ { "A ", StyleBox[ "red", FontColor -> RGBColor[ 1, 0, 0 ] ], " word" }, "Text" ]
        },
        "IncludeXML"    -> True,
        "PreserveBoxes" -> Automatic
    ],
    StringJoin[
        "<cell id='c1' style='Input' CellLabel='In[1]:='>\n<RawBoxes>SuperscriptBox[\"x\", \"2\"]</RawBoxes> + 1\n</cell>\n\n",
        "<cell id='c2' style='Output' CellLabel='Out[1]='>\nx^2 + 1\n</cell>\n\n",
        "<cell id='c3' style='Print'>\ny^2\n</cell>\n\n",
        "<cell id='c4' style='Echo'>\nz^2\n</cell>\n\n",
        "<cell id='c5' style='Message, MSG'>\nPower::infy: Infinite expression 1/0 encountered.\n</cell>\n\n",
        "<cell id='c6' style='ChatOutput'>\nA red word\n</cell>\n\n",
        "<cell id='c7' style='Text'>\nA <RawBoxes>StyleBox[\"red\", FontColor -> RGBColor[1, 0, 0]]</RawBoxes> word\n</cell>"
    ],
    SameTest -> MatchQ,
    TestID   -> "Automatic-GeneratedCellsStayLossy"
]

VerificationTest[
    With[ { output = Cell[ BoxData @ RowBox @ Riffle[ ToString /@ Range[ 400 ], "," ], "Output" ] },
        {
            StringLength @ CellToString[ output, "IncludeXML" -> True, "PreserveBoxes" -> Automatic ],
            StringLength @ csExactBody @ output
        }
    ],
    { _Integer? (# < 600 &), 1890 },
    SameTest -> MatchQ,
    TestID   -> "Automatic-OutputLengthLimit"
]

(* In a cell tag, a graphic in a lossy body is an image link to its boxes as in an exact body, whatever the content
   types are: an image, a plot, a plot with a legend and a graphic in text. The boxes are not interpreted, and reading
   notes their keys. Without cell tags the lossy body is the default one. *)
VerificationTest[
    csStores @ Module[ { image, plot, legended, cells, text, keys },
        image    = ToBoxes @ Image[ { { { 1., 0., 0. } } } ];
        plot     = GraphicsBox[ { RGBColor[ 1, 0, 0 ], DiskBox[ { 0, 0 } ] }, ImageSize -> 40 ];
        legended = TemplateBox[ { plot, "\"legend\"" }, "Legended" ];
        cells    = {
            Cell[ BoxData @ image, "Output", CellLabel -> "Out[1]=" ],
            Cell[ BoxData @ RowBox @ { "{", RowBox @ { plot, ",", "5" }, "}" }, "Output" ],
            Cell[ BoxData @ legended, "Print" ],
            Cell[ TextData @ { "A plot: ", Cell @ BoxData @ plot, "." }, "ChatOutput" ],
            Cell[ BoxData @ RowBox @ { "f", "[", legended, "]" }, "Input" ]
        };
        text = CellToString[ Notebook @ cells, "IncludeXML" -> True, "PreserveBoxes" -> Automatic ];
        keys = StringCases[ text, "![Image](attachment://" ~~ key: (WordCharacter | "-").. ~~ ")" :> key ];
        {
            StringReplace[ text, "content-" ~~ WordCharacter.. -> "KEY" ],
            text === CellToString[ Notebook @ cells, "IncludeXML" -> True, "PreserveBoxes" -> Automatic, "ContentTypes" -> { "Text", "Image" } ],
            Wolfram`Chatbook`Common`$attachments[ First @ keys ] === With[ { boxes = image }, HoldComplete @ RawBoxes @ StyleBox[ boxes, "GraphicsRawBoxes" ] ],
            Sort @ Keys @ Wolfram`Chatbook`Common`$notebookAttachments === Union @ keys,
            StringFreeQ[ CellToString[ Notebook @ cells[[ ;; 2 ]], "PreserveBoxes" -> Automatic ], "](attachment://" ]
        }
    ],
    {
        StringJoin[
            "<cell id='c1' style='Output' CellLabel='Out[1]='>\n![Image](attachment://KEY)\n</cell>\n\n",
            "<cell id='c2' style='Output'>\n{![Image](attachment://KEY), 5}\n</cell>\n\n",
            "<cell id='c3' style='Print'>\n![Image](attachment://KEY)\n</cell>\n\n",
            "<cell id='c4' style='ChatOutput'>\nA plot: ![Image](attachment://KEY).\n</cell>\n\n",
            "<cell id='c5' style='Input'>\nf[![Image](attachment://KEY)]\n</cell>"
        ],
        True,
        True,
        True,
        True
    },
    SameTest -> MatchQ,
    TestID   -> "Automatic-GraphicsAreImageLinks"
]

(* A cell with many graphics, which the default markdown shows as one image of the cell, has a link for each of them.
   What a cell tag writes is not kept for the default serialization: a TraditionalForm output with a graphic reads
   without cell tags as it does in a kernel that never read it with them. *)
VerificationTest[
    csStores @ With[
        {
            many    = Cell[ BoxData @ RowBox @ Riffle[ Table[ GraphicsBox[ { DiskBox[ { 0, 0 }, r ] }, ImageSize -> 20 ], { r, 8 } ], "," ], "Output" ],
            formula = Cell[ BoxData @ FormBox[ RowBox @ { "{", GraphicsBox[ { DiskBox[ { 0, 0 }, 7 ] }, ImageSize -> 33 ], "}" }, TraditionalForm ], "Output" ]
        },
        {
            StringCount[ CellToString[ many, "IncludeXML" -> True, "PreserveBoxes" -> Automatic ], "![Image](attachment://content-" ],
            StringCount[ CellToString @ many, "![cell image](attachment://content-" ],
            CellToString[ formula, "IncludeXML" -> True, "PreserveBoxes" -> Automatic ],
            CellToString @ formula
        }
    ],
    {
        8,
        1,
        _String? (StringMatchQ[ "<cell id='c1' style='Output'>\n{![Image](attachment://content-" ~~ WordCharacter.. ~~ ")}\n</cell>" ]),
        _String? (StringFreeQ[ "attachment://" ])
    },
    SameTest -> MatchQ,
    TestID   -> "Automatic-GraphicsLinksNotKept"
]

(* A multimodal chat gets the image of such a link, and a chat without images gets the text as it is: *)
VerificationTest[
    csStores @ With[ { text = CellToString[ Cell[ BoxData @ ToBoxes @ Image[ { { { 1., 0., 0. } } } ], "Output" ], "IncludeXML" -> True, "PreserveBoxes" -> Automatic ] },
        {
            Block[ { Wolfram`Chatbook`Common`$multimodalMessages = True }, Wolfram`Chatbook`Common`expandMultimodalString @ text ],
            Block[ { Wolfram`Chatbook`Common`$multimodalMessages = False }, Wolfram`Chatbook`Common`expandMultimodalString @ text ] === text
        }
    ],
    {
        {
            KeyValuePattern @ { "Type" -> "Text", "Data" -> _String? (StringEndsQ[ "![Image](attachment://content-" ~~ WordCharacter.. ~~ ")" ]) },
            KeyValuePattern @ { "Type" -> "Image", "Data" -> _Image },
            KeyValuePattern @ { "Type" -> "Text", "Data" -> "\n</cell>" }
        },
        True
    },
    SameTest -> MatchQ,
    TestID   -> "Automatic-GraphicsForMultimodalChats"
]

(* An output that is longer than its limit is cut in the middle, and the cut can go through an image link: one of those
   that a cell tag has for each graphic, or one of the default markdown, which has them for up to five graphics. Wherever
   the cut falls (the text before or after the graphics moves it), a multimodal chat gets the images of the whole links,
   and a cut link stays text. A cut link whose address kept a scheme and the key of another link failed the chat: *)
VerificationTest[
    csStores @ Module[ { image, quoted, tagged, markdown, texts, contents },
        image[ r_ ] := ToBoxes @ Image @ { { { r, 0., 0. } } };
        quoted[ c_, n_ ] := "\"" <> StringRepeat[ c, n ] <> "\"";
        tagged = Table[
            CellToString[
                Cell[ BoxData @ RowBox @ { "{", RowBox @ Riffle[ Prepend[ Table[ image[ r / 20 ], { r, 20 } ], StringRepeat[ "a", m ] ], "," ], "}" }, "Output" ],
                "IncludeXML" -> True, "PreserveBoxes" -> Automatic
            ],
            { m, 38 }
        ];
        markdown = Table[
            CellToString[
                Cell[ BoxData @ RowBox @ { "{", RowBox @ Riffle[ { quoted[ "a", 190 ], image[ 1. ], quoted[ "b", 300 ], image[ 0.5 ], quoted[ "c", s ] }, "," ], "}" }, "Output" ],
                "ContentTypes" -> { "Text", "Image" }
            ],
            { s, 200, 230 }
        ];
        texts    = Join[ tagged, markdown ];
        contents = Block[ { Wolfram`Chatbook`Common`$multimodalMessages = True }, Wolfram`Chatbook`Common`expandMultimodalString /@ texts ];
        {
            (* In each form, some cuts left a scheme and a key in one address: *)
            AnyTrue[ #, StringContainsQ[ "](attachment://" ~~ Except[ ")" | "\n" ].. ~~ " ... " ~~ Except[ ")" | "\n" ].. ~~ "://" ] ] & /@ { tagged, markdown },
            (* The text is kept, and there is an image for each whole link (a content without images is a string): *)
            MapThread[
                Function[ { text, content },
                    With[ { parts = Flatten @ { content } },
                        StringJoin @ Cases[ parts, s_String | KeyValuePattern @ { "Type" -> "Text", "Data" -> s_String } :> s ] === text &&
                            Count[ parts, KeyValuePattern[ "Type" -> "Image" ] ] === StringCount[ text, "](attachment://content-" ~~ WordCharacter.. ~~ ")" ]
                    ]
                ],
                { texts, contents }
            ]
        }
    ],
    { { True, True }, { True .. } },
    SameTest -> MatchQ,
    TestID   -> "Automatic-CutGraphicsLinks"
]

(* Only a whole link to an image gets the image: one whose address is a scheme and the key, or the key alone (as older
   notebooks hold the image of a reply). A link whose address was cut, or has more than a scheme before the key, stays
   text, even if it ends with the key of an image. A link that is not an image does not take the image of the next one: *)
VerificationTest[
    csStores @ Block[ { Wolfram`Chatbook`Common`$multimodalMessages = True },
        Module[ { link, key, data, expand, images },
            link   = MakeExpressionURI @ Image @ { { 0.5 } };
            key    = csKey @ link;
            data   = MakeExpressionURI[ "expression", "Range", Range[ 1000 ] ];
            expand = Wolfram`Chatbook`Common`expandMultimodalString;
            images = Count[ expand @ #, KeyValuePattern[ "Type" -> "Image" ] ] &;
            {
                expand[ # ] === # & @ StringJoin[ "{Labeled[![Image](attachment://c ... ://", key, "), 11, {}]}" ],
                expand[ # ] === # & @ StringJoin[ "a ![x](foo://bar://", key, ") b" ],
                images @ StringJoin[ "a ![Image](attachment ... t://", key, ") b ", link ],
                images @ StringJoin[ "a ![Image](", key, ") b" ],
                images @ StringJoin[ data, " and ![Plot](", key, ") then ", link ]
            }
        ]
    ],
    { True, True, 1, 1, 2 },
    SameTest -> MatchQ,
    TestID   -> "Automatic-BrokenGraphicsLinks"
]

(* An image box, which models repeat from what they are shown (e.g. stored documentation), stays text if its key is not
   an attachment or holds no image. The key may be from an earlier kernel session (older notebooks keep a reply's image
   without a scheme) or mistyped. A later box with an image still gets it, and the text is kept. Both failed the chat: *)
VerificationTest[
    csStores @ Block[ { Wolfram`Chatbook`Common`$multimodalMessages = True },
        Module[ { box, stale, staleKey, data, link, expand, text, parts },
            box      = StringJoin[ "MarkdownImageBox[\"", #, "\"]" ] &;
            stale    = box[ "![image](attachment://content-zzzzz)" ];
            staleKey = box[ "![Image](content-zzzzz)" ];
            data     = box @ MakeExpressionURI[ "expression", "Range", Range[ 3 ] ];
            link     = box @ MakeExpressionURI @ Image @ { { 0.5 } };
            expand   = Wolfram`Chatbook`Common`catchTop @ Wolfram`Chatbook`Common`expandMultimodalString @ # &;
            text     = StringJoin[ "a ", stale, " b ", staleKey, " c ", data, " d ", link, " e" ];
            parts    = expand @ text;
            {
                expand[ # ] === # & @ StringJoin[ "Use ", stale, " in your code." ],
                expand[ # ] === # & @ StringJoin[ "Use ", staleKey, " in your code." ],
                expand[ # ] === # & @ StringJoin[ "Use ", data, " in your code." ],
                Replace[ parts, KeyValuePattern @ { "Type" -> type_, "Data" -> d_ } :> { type, Head @ d }, { 1 } ],
                StringJoin @ Cases[ parts, KeyValuePattern @ { "Type" -> "Text", "Data" -> s_String } :> s ] === text
            }
        ]
    ],
    { True, True, True, { { "Text", String }, { "Image", Image }, { "Text", String } }, True },
    SameTest -> MatchQ,
    TestID   -> "Automatic-UnknownImageBoxKeys-GH#2008"
]

(* A link's label ends before the next link: an image box that stays text doesn't take the links after it up to the
   next image box or link, also when their labels have brackets or quotes. Each link gets its image, after the end of
   its box, also one with an empty label: *)
VerificationTest[
    csStores @ Block[ { Wolfram`Chatbook`Common`$multimodalMessages = True },
        Module[ { box, label, link1, link2, link3, https, stale, expand, images, parts },
            box    = StringJoin[ "MarkdownImageBox[\"", #, "\"]" ] &;
            label  = StringReplace[ #1, "![" ~~ Except[ "]" ].. ~~ "](" -> "![" <> #2 <> "](" ] &;
            link1  = MakeExpressionURI @ Image @ { { 0.5 } };
            link2  = MakeExpressionURI @ Image @ { { 0.25 } };
            link3  = MakeExpressionURI @ Image @ { { 0.75 } };
            https  = box[ "![x](https://example.com/a.png)" ];
            stale  = box[ "![image](attachment://content-zzzzz)" ];
            expand = Wolfram`Chatbook`Common`catchTop @ Wolfram`Chatbook`Common`expandMultimodalString @ # &;
            images = Count[ expand @ #, KeyValuePattern[ "Type" -> "Image" ] ] &;
            parts  = Replace[ #, KeyValuePattern @ { "Type" -> type_, "Data" -> d_ } :> { type, Head @ d }, { 1 } ] &;
            {
                images @ StringJoin[ "a ", https, " b ", link2, " c ", box @ link1, " d" ],
                parts @ expand @ StringJoin[ "a ", stale, " b ", link2, " c ", box @ link1, " d" ],
                images @ StringJoin[ "a ", https, " b ", label[ link2, "Plot[Sin[x], \"a\"]" ], " c ", box @ link1, " d" ],
                Last @ expand @ StringJoin[ "a ", https, " b ", box @ label[ link1, "Plot[Sin[x]]" ], " d" ],
                images @ StringJoin[ "a ", label[ link1, "" ], " b ", box @ label[ link3, "" ], " c" ]
            }
        ]
    ],
    {
        2,
        { { "Text", String }, { "Image", Image }, { "Text", String }, { "Image", Image }, { "Text", String } },
        2,
        KeyValuePattern @ { "Type" -> "Text", "Data" -> " d" },
        2
    },
    SameTest -> MatchQ,
    TestID   -> "Automatic-ImageLinksAfterTextBox-GH#2033"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Selections*)

(* The markers that the notebook context puts between cells are lines of their own, and use no id: *)
VerificationTest[
    csExact @ Notebook @ {
        Cell[ "a", "Text" ],
        Cell @ Verbatim[ "<selection>" ],
        Cell[ "b", "Text" ],
        Cell @ Verbatim[ "</selection>" ],
        Cell[ "c", "Text" ],
        Cell @ Verbatim[ "<selection></selection>" ]
    },
    StringJoin[
        "<cell id='c1' style='Text'>\na\n</cell>\n\n",
        "<selection>\n\n",
        "<cell id='c2' style='Text'>\nb\n</cell>\n\n",
        "</selection>\n\n",
        "<cell id='c3' style='Text'>\nc\n</cell>\n\n",
        "<selection></selection>"
    ],
    SameTest -> MatchQ,
    TestID   -> "Selection-LinesBetweenCells"
]

(* A marker inside of a cell is given as Verbatim. The same text as content is escaped: *)
VerificationTest[
    {
        csCode @ RowBox @ { "Pl", Verbatim[ "<selection>" ], "ot", Verbatim[ "</selection>" ], "[", "\"<selection>\"", "]" },
        csText @ { "x", Verbatim[ "<selection></selection>" ], "y <selection>" }
    },
    {
        "Pl<selection>ot</selection>[<RawBoxes>\"\\\"\\.3cselection>\\\"\"</RawBoxes>]",
        "x<selection></selection>y &lt;selection>"
    },
    SameTest -> MatchQ,
    TestID   -> "Selection-InsideCells"
]

(* In a code cell whose content is a string (a Program or ExternalLanguage cell), the notebook context gives the string
   as it is with the markers in it, also where a piece would be a token that code writes otherwise (with linear syntax,
   a long name, an operator, a comma). A string that is written as one <RawBoxes> has no place for a marker, and the
   whole cell is selected: *)
VerificationTest[
    csStores @ {
        csSelected[ Cell[ "import re\npat = re.compile(r\"\\*\\*(.+?)\\*\\*\")", "ExternalLanguage", CellEvaluationLanguage -> "Python" ], { 10, 10 } ],
        csSelected[ Cell[ "x = 1 \[DifferentialD]y", "Program" ], { 2, 2 } ],
        csSelected[ Cell[ "x = 1", "Program" ], { 2, 3 } ],
        csSelected[ Cell[ "a,b", "Program" ], { 1, 2 } ],
        csSelected[ Cell[ "-1", "Program" ], { 1, 1 } ],
        csSelected[ Cell[ "s = '<cell>'", "Program" ], { 6, 6 } ]
    },
    {
        "<cell id='c1' style='ExternalLanguage' options='CellEvaluationLanguage -> \"Python\"'>\nimport re\n<selection></selection>pat = re.compile(r\"\\*\\*(.+?)\\*\\*\")\n</cell>",
        "<cell id='c1' style='Program'>\nx <selection></selection>= 1 \[DifferentialD]y\n</cell>",
        "<cell id='c1' style='Program'>\nx <selection>=</selection> 1\n</cell>",
        "<cell id='c1' style='Program'>\na<selection>,</selection>b\n</cell>",
        "<cell id='c1' style='Program'>\n-<selection></selection>1\n</cell>",
        "<selection>\n\n<cell id='c1' style='Program'>\n<RawBoxes>\"s = '\\.3ccell>'\"</RawBoxes>\n</cell>\n\n</selection>"
    },
    SameTest -> MatchQ,
    TestID   -> "Selection-PlainCode-GH#1984"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Truncated*)

(* An exact body has no length limit unless the caller gives one. A body that was cut says so: *)
VerificationTest[
    With[ { cell = Cell[ StringRepeat[ "abcdefghi ", 2000 ], "Text" ] },
        {
            csExact @ cell === "<cell id='c1' style='Text'>\n" <> StringRepeat[ "abcdefghi ", 2000 ] <> "\n</cell>",
            StringStartsQ[
                csExact[ cell, "MaxCellStringLength" -> 100 ],
                "<cell id='c1' style='Text' truncated='true'>\nabcdefghi "
            ],
            StringLength @ csExactBody[ cell, "MaxCellStringLength" -> 100 ],
            StringStartsQ[ csExact[ cell, "MaxCellStringLength" -> 50000 ], "<cell id='c1' style='Text'>\nabcdefghi " ]
        }
    ],
    { True, True, _Integer? (50 < # <= 100 &), True },
    SameTest -> MatchQ,
    TestID   -> "Truncated-ExactBody"
]

VerificationTest[
    {
        StringStartsQ[
            csTag @ Cell[ BoxData @ RowBox @ Riffle[ ToString /@ Range[ 400 ], "," ], "Output" ],
            "<cell id='c1' style='Output' truncated='true'>\n1, 2, 3"
        ],
        StringStartsQ[
            csTag @ Cell[ BoxData @ RowBox @ Riffle[ ToString /@ Range[ 40 ], "," ], "Output" ],
            "<cell id='c1' style='Output'>\n1, 2, 3"
        ]
    },
    { True, True },
    SameTest -> MatchQ,
    TestID   -> "Truncated-LossyBody"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Linear Syntax*)

(* The front end reads linear syntax in the text of boxes, so a token or a piece of markdown with it is not written as
   it is. In a plain string it is only text, and a \! without \( opens nothing: *)
VerificationTest[
    {
        csCode @ RowBox @ { "f", "[", "\"\\!\\(\\*SuperscriptBox[x, 2]\\)\"", "]" },
        csCode @ RowBox @ { "g", "[", "\"a\\\\!b\"", "]" },
        csText @ { StyleBox[ "a\\!\\(b\\)", "InlineCode" ], " ", StyleBox[ "a\\!b", "InlineCode" ] },
        csExactBody @ Cell[ "re.sub(r\"\\*\", \"\", s)  # \\!", "Program" ]
    },
    {
        "f[<RawBoxes>\"\\\"\\\\!\\\\(\\\\*SuperscriptBox[x, 2]\\\\)\\\"\"</RawBoxes>]",
        "g[\"a\\\\!b\"]",
        "<RawBoxes>StyleBox[\"a\\\\!\\\\(b\\\\)\", \"InlineCode\"]</RawBoxes> ``a\\!b``",
        "re.sub(r\"\\*\", \"\", s)  # \\!"
    },
    SameTest -> MatchQ,
    TestID   -> "LinearSyntax-NotWrittenAsText"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Writing*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Cell Tags*)
VerificationTest[
    csWrite[ "<cell style='Text'>\nHello world\n</cell>" ],
    { <| "ID" -> None, "Cell" -> Cell[ "Hello world", "Text" ], "Attributes" -> <| "Styles" -> { "Text" }, "Options" -> { } |>, "Extra" -> <| |>, "Tag" -> 1 |> },
    SameTest -> MatchQ,
    TestID   -> "Write-CellTag"
]

(* The body is what is between the line break after the opening tag and the one before the closing tag: *)
VerificationTest[
    csCells[ "<cell style='Program'>\n\n  a\n\n</cell>\n\n<cell style='Text'>x</cell>\n<cell style='Text'>\n\n</cell>\n<cell style='Section'>\n</cell>" ],
    { Cell[ "\n  a\n", "Program" ], Cell[ "x", "Text" ], Cell[ "", "Text" ], Cell[ "", "Section" ] },
    SameTest -> MatchQ,
    TestID   -> "Write-BodyBoundaries"
]

VerificationTest[
    csCells[ "<cell style=\"Text, Extra\" CellLabel='it&apos;s &lt;a> &amp; b&#10;c' CellTags='t1,t2' options='CellFrame -> True, FontFamily -> \"A&lt;B>&apos;s\"'>\nx\n</cell>" ],
    { Cell[ "x", "Text", "Extra", CellLabel -> "it's <a> & b\nc", CellTags -> { "t1", "t2" }, CellFrame -> True, FontFamily -> "A<B>'s" ] },
    SameTest -> MatchQ,
    TestID   -> "Write-Attributes"
]

(* Tags are trimmed, as models write them with ", " between them, and an empty tag is no tag. Tags that are written
   as they were read are left alone, also with a space at an end: *)
VerificationTest[
    {
        csCells[ "<cell style='Text' CellTags='intro, overview'>\nx\n</cell>" ],
        csCells[ "<cell style='Text' CellTags=' intro , , overview, '>\nx\n</cell>" ],
        csCells[ "<cell style='Text' CellTags=' only '>\nx\n</cell>" ],
        csCells[ "<cell id='c1' CellTags='a, b'>\ny\n</cell>", "Cells" -> <| "c1" -> Cell[ "x", "Text", CellTags -> { "a", " b" } ] |> ]
    },
    {
        { Cell[ "x", "Text", CellTags -> { "intro", "overview" } ] },
        { Cell[ "x", "Text", CellTags -> { "intro", "overview" } ] },
        { Cell[ "x", "Text", CellTags -> "only" ] },
        { Cell[ "y", "Text", CellTags -> { "a", " b" } ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Write-CellTagsTrimmed-GH#1917"
]

(* The markers of selections are not content: *)
VerificationTest[
    csCells[ "<selection>\n\n<cell style='Text'>\nab<selection>cd</selection>ef<selection></selection>\n</cell>\n\n</selection>" ],
    { Cell[ "abcdef", "Text" ] },
    SameTest -> MatchQ,
    TestID   -> "Write-SelectionMarkers"
]

(* A Program or ExternalLanguage cell that is a string loses every marker, also in what would be a string of its code:
   edited from what the reader writes for a caret in it (as the context gives it), with a selection in new text, and in
   a new cell. The text of a marker that is content is in <RawBoxes>, with an escape, and stays (the context selects
   such a cell as a whole, but a model can still write a caret before the <RawBoxes>). *)
VerificationTest[
    csStores @ With[
        {
            program = Cell[ "x = 1;\ny = 2", "Program" ],
            python  = Cell[ "def f(x):\n    return x + 1", "ExternalLanguage", CellEvaluationLanguage -> "Python" ],
            literal = Cell[ "a <selection> b", "Program" ]
        },
        {
            csCells[
                StringReplace[ csSelected[ program, { 4, 4 } ], "1;" -> "5;" ],
                "Cells" -> <| "c1" -> program |>
            ],
            csCells[ "<cell id='c1'>\ndef f(x):\n    return x + <selection>2</selection>\n</cell>", "Cells" -> <| "c1" -> python |> ],
            csCells[ "<cell style='Program'>\nprint(\"<selection></selection>a\")\n</cell>" ],
            csCells[
                StringReplace[ csExact @ Cell[ BoxData @ RowBox @ { Verbatim[ "<selection></selection>" ], "a <selection> b" }, "Program" ], " b" -> " c" ],
                "Cells" -> <| "c1" -> literal |>
            ]
        }
    ],
    {
        { Cell[ "x = 5;\ny = 2", "Program" ] },
        { Cell[ "def f(x):\n    return x + 2", "ExternalLanguage", CellEvaluationLanguage -> "Python" ] },
        { Cell[ "print(\"a\")", "Program" ] },
        { Cell[ "a <selection> c", "Program" ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Write-SelectionMarkers-PlainCode-GH#1920"
]

(* Written back from the notebook context unchanged (as a model does when it repeats the cell while rewriting the cells
   next to it), such a cell is what it was, also where a piece of its string would be a token that code writes
   otherwise. An edit at the caret or elsewhere changes only what was edited. *)
VerificationTest[
    With[
        {
            python  = Cell[ "import re\npat = re.compile(r\"\\*\\*(.+?)\\*\\*\")", "ExternalLanguage", CellEvaluationLanguage -> "Python" ],
            program = Cell[ "x = 1 \[DifferentialD]y\nz = 2", "Program" ]
        },
        {
            csSelectedRoundTrip[ python, { 10, 10 } ],
            csSelectedRoundTrip[ program, { 2, 2 } ],
            csSelectedRoundTrip[ Cell[ "x = \[DifferentialD]y", "Program" ], { 6, 6 } ],
            csSelectedRoundTrip[ Cell[ "x = 1", "Program" ], { 2, 3 } ],
            csSelectedRoundTrip[ Cell[ "a,b", "Program" ], { 1, 2 } ],
            csSelectedRoundTrip[ Cell[ "-1", "Program" ], { 1, 1 } ],
            csSelectedRoundTrip[ Cell[ "s = '<cell>'", "Program" ], { 6, 6 } ],
            csSelectedRoundTrip[ python, { 10, 10 }, StringReplace[ "<selection></selection>" -> "flags = 0\n" ] ],
            csSelectedRoundTrip[ program, { 2, 2 }, StringReplace[ "z = 2" -> "z = 3" ] ],
            csSelectedRoundTrip[ Cell[ "x = 1", "Program" ], { 2, 3 }, StringReplace[ "<selection>=</selection>" -> "+=" ] ]
        }
    ],
    {
        Cell[ "import re\npat = re.compile(r\"\\*\\*(.+?)\\*\\*\")", "ExternalLanguage", CellEvaluationLanguage -> "Python" ],
        Cell[ "x = 1 \[DifferentialD]y\nz = 2", "Program" ],
        Cell[ "x = \[DifferentialD]y", "Program" ],
        Cell[ "x = 1", "Program" ],
        Cell[ "a,b", "Program" ],
        Cell[ "-1", "Program" ],
        Cell[ "s = '<cell>'", "Program" ],
        Cell[ "import re\nflags = 0\npat = re.compile(r\"\\*\\*(.+?)\\*\\*\")", "ExternalLanguage", CellEvaluationLanguage -> "Python" ],
        Cell[ "x = 1 \[DifferentialD]y\nz = 3", "Program" ],
        Cell[ "x += 1", "Program" ]
    },
    SameTest -> MatchQ,
    TestID   -> "Write-SelectionMarkers-PlainCode-RoundTrip-GH#1984"
]

(* Cell tags are read wherever they start outside of a body, so several can be on one line, with and without bodies.
   A body ends at the first </cell> outside of a string or a comment of code. Text between the tags of a line is
   refused as any text outside of cell tags is, also between two cells with bodies and after a </cell> that was meant
   as content. *)
VerificationTest[
    With[ { cells = <| "c1" -> Cell[ "one", "Text", CellTags -> "a" ], "c2" -> Cell[ "two", "Text", CellTags -> "a" ] |> },
        {
            Lookup[ csWrite[ "<cell id='c1' CellTags=''/><cell id='c2' CellTags=''/>", "Cells" -> cells ], "Attributes" ],
            csCells[ "<cell id='c1'>ONE</cell><cell id='c2' CellTags=''/> <cell style='Item'>new</cell>\n<cell style='Text'>a b</cell>", "Cells" -> cells ],
            csMessage[ "<cell id='c1' CellTags=''/> and <cell id='c2' CellTags=''/>", "Cells" -> cells ],
            csMessage[ "<cell id='c1'>ONE</cell> and <cell id='c2'>TWO</cell>", "Cells" -> cells ],
            csMessage[ "<cell style='Text'>a </cell> b</cell>" ]
        }
    ],
    {
        { <| "Styles" -> { "Text" }, "Options" -> { } |>, <| "Styles" -> { "Text" }, "Options" -> { } |> },
        { Cell[ "ONE", "Text", CellTags -> "a" ], Missing[ "Unchanged" ], Cell[ "new", "Item" ], Cell[ "a b", "Text" ] },
        _String? (StringStartsQ[ "The text outside of cell tags is not read (and)." ]),
        _String? (StringStartsQ[ "The text outside of cell tags is not read (and)." ]),
        _String? (StringStartsQ[ "A </cell> has no cell tag that it closes. The body of a cell ends at its first </cell> that is not inside of a string or a comment of code" ])
    },
    SameTest -> MatchQ,
    TestID   -> "Write-TagsOnOneLine"
]

(* In code, a string and a comment are text whatever they hold: a tag, a URI, a marker of a selection, and a </cell>
   that does not start a line. What the reader writes for a </cell> still reads: in code a token in <RawBoxes> with an
   escape, and in text an entity. *)
VerificationTest[
    {
        csHeld /@ csCells[ "<cell style='Input'>\nx = \"<cell>\" (* <cell> and <RawBoxes> *)\ny = \"<RawBoxes>\" <> \"</RawBoxes><selection>![a](attachment://content-abcde)\"\nz = <RawBoxes>\"\\\"\\.3c/cell>\\\"\"</RawBoxes>\nw = \"</cell>\" (* a (* b *) </cell> \" *)\n</cell>" ],
        csCells[ "<cell style='Text'>The tag &lt;/cell> ends a body.</cell>" ],
        csExactBody /@ { Cell[ BoxData @ RowBox @ { "z", "=", "\"</cell>\"" }, "Input" ], Cell[ "The tag </cell> ends a body.", "Text" ] }
    },
    {
        { HoldComplete[ x = "<cell>", y = "<RawBoxes>" <> "</RawBoxes><selection>![a](attachment://content-abcde)", z = "</cell>", w = "</cell>" ] },
        { Cell[ "The tag </cell> ends a body.", "Text" ] },
        { "z = <RawBoxes>\"\\\"\\.3c/cell>\\\"\"</RawBoxes>", "The tag &lt;/cell> ends a body." }
    },
    SameTest -> MatchQ,
    TestID   -> "Write-TagsInStringsAndComments"
]

(* Models write XML with cell tags in strings of code, also with the next cell tag on the same line: the body ends at
   the first </cell> outside of a string or a comment. Text is read the same way, so a </cell> in a string in text or
   in <RawBoxes> is content too. *)
VerificationTest[
    Module[ { xml },
        xml = csCells[ "<cell style='Input'>ImportString[\"<row><cell style=\\\"a\\\">5</cell><cell style=\\\"b\\\">7</cell></row>\", \"XML\"]</cell><cell style='Text'>after</cell>" ];
        {
            csHeld @ First @ xml,
            Rest @ xml,
            csCells[ "<cell style='Input'>\nx = 1 (* ends at </cell> *)\n</cell>" ],
            csCells[ "<cell style='Text'>\nA <RawBoxes>\"</cell>\"</RawBoxes> b\n</cell>" ],
            csCells[ "<cell style='Text'>\nThe \"</cell>\" tag\n</cell>" ]
        }
    ],
    {
        HoldComplete @ ImportString[ "<row><cell style=\"a\">5</cell><cell style=\"b\">7</cell></row>", "XML" ],
        { Cell[ "after", "Text" ] },
        { Cell[ BoxData[ boxes_ ], "Input" ] /; StringContainsQ[ StringJoin @ Cases[ boxes, _String, Infinity ], "</cell>" ] },
        { Cell[ "A </cell> b", "Text" ] },
        { Cell[ "The \"</cell>\" tag", "Text" ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Write-CellEndInCode"
]

(* A string or a comment does not go on past a line that starts with a cell tag or with </cell>, so a quote without
   its end starts nothing: a lone quote in text and a string that is not closed end at their </cell>. A string can have
   lines with cell tags that do not start the line. A text whose last </cell> is missing is refused as before, also
   when it has many strings. *)
VerificationTest[
    {
        csCells[ "<cell style='Text'>\nA 12\" pipe\n</cell>\n\n<cell style='Text'>\nB 6\" pipe\n</cell>" ],
        csCells[ "<cell style='Input'>\nx = \"abc\n</cell>\n\n<cell style='Text'>\nSay \"hi\"\n</cell>" ],
        csHeld /@ csCells[ "<cell style='Input'>\ns = \"<row>\n  <cell>5</cell>\n</row>\"\n</cell>" ],
        csMessage[ "<cell style='Input'>\n" <> StringRepeat[ "f[\"a\", \"b\"] (* c *)\n", 50 ] ]
    },
    {
        { Cell[ "A 12\" pipe", "Text" ], Cell[ "B 6\" pipe", "Text" ] },
        { Cell[ _BoxData, "Input" ], Cell[ "Say \"hi\"", "Text" ] },
        { HoldComplete[ s = "<row>\n  <cell>5</cell>\n</row>" ] },
        _String? (StringStartsQ[ "The text outside of cell tags has a cell tag that could not be read." ])
    },
    SameTest -> MatchQ,
    TestID   -> "Write-CellEndAtLineStart"
]

(* A quote or a comment that a body leaves open goes on past a cell tag that does not start a line, so two cells that
   are on one line, or the second one indented, would be written as one. This is refused, and the same cells are read
   when each tag starts a line, as the message says. *)
VerificationTest[
    Module[ { cells, texts },
        cells = "Cells" -> <| "c3" -> Cell[ "three", "Text" ], "c4" -> Cell[ "four", "Text" ] |>;
        texts = {
            "<cell id='c3'>Use a 12\" pipe.</cell><cell id='c4'>Then call \"Import\" on it.</cell>",
            "<cell id='c3'>Use Plot (**not** ListPlot).</cell> <cell options=\"FontSize -> 12\" id=\"c4\">See the docs (e.g. **Plot**).</cell>",
            "<cell style='Text'>Filter (*.txt) files.</cell>\n  <cell style='Text'>A regex like (.*) matches all.</cell>",
            "<cell style='Program'>int (*f)(int);</cell> <cell style='Program'>void g(char *);</cell>"
        };
        {
            csMessage[ #, cells ] & /@ texts,
            csCells[ StringReplace[ #, "</cell>" ~~ WhitespaceCharacter... ~~ "<cell" -> "</cell>\n<cell" ], cells ] & /@ texts
        }
    ],
    {
        {
            _String? (StringStartsQ[ "Cell c3 has a </cell> and another cell tag after it in its body" ]),
            _String? (StringStartsQ[ "Cell c3 has a </cell> and another cell tag after it in its body" ]),
            _String? (StringStartsQ[ "Cell tag 1 (a new cell) has a </cell> and another cell tag after it in its body" ]),
            _String? (StringStartsQ[ "Cell tag 1 (a new cell) has a </cell> and another cell tag after it in its body" ])
        },
        {
            { Cell[ "Use a 12\" pipe.", "Text" ], Cell[ "Then call \"Import\" on it.", "Text" ] },
            { Cell[ _TextData, "Text" ], Cell[ _TextData, "Text", FontSize -> 12 ] },
            { Cell[ "Filter (*.txt) files.", "Text" ], Cell[ "A regex like (.*) matches all.", "Text" ] },
            { Cell[ "int (*f)(int);", "Program" ], Cell[ "void g(char *);", "Program" ] }
        }
    },
    SameTest -> MatchQ,
    TestID   -> "Write-MergedCells-Refused-GH#2116"
]

(* XML with cell tags is still content: in a string of code whatever its attributes are, and in text and Program bodies
   if they are not those of a cell tag, or if it is written with entities (in text). *)
VerificationTest[
    {
        csHeld /@ csCells[ "<cell style='Input'>\nImportString[\"<row><cell style='a'>5</cell><cell style='b'>7</cell></row>\", \"XML\"]\n</cell>" ],
        csCells[ "<cell id='c3'>\nx = \"<cell style='a'>5</cell><cell style='b'>7</cell>\"\n</cell>", "Cells" -> <| "c3" -> Cell[ "x = 1", "Input" ] |> ],
        csCells[ "<cell style='Text'>\nThe row \"<cell r='1'>5</cell><cell r='2'>7</cell>\"\n</cell>" ],
        csCells[ "<cell style='Program'>\nx = \"<cell r='1'>5</cell><cell r='2'>7</cell>\"\n</cell>" ],
        csCells[ "<cell style='Text'>\nThe row \"<cell style='a'>5&lt;/cell><cell style='b'>7&lt;/cell>\"\n</cell>" ]
    },
    {
        { HoldComplete @ ImportString[ "<row><cell style='a'>5</cell><cell style='b'>7</cell></row>", "XML" ] },
        { Cell[ "x = \"<cell style='a'>5</cell><cell style='b'>7</cell>\"", "Input" ] },
        { Cell[ "The row \"<cell r='1'>5</cell><cell r='2'>7</cell>\"", "Text" ] },
        { Cell[ "x = \"<cell r='1'>5</cell><cell r='2'>7</cell>\"", "Program" ] },
        { Cell[ "The row \"<cell style='a'>5</cell><cell style='b'>7</cell>\"", "Text" ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Write-CellTagsInXML-GH#2116"
]

(* As in Wolfram Language, a quote after a backslash starts no string, also outside of a string: a text or Program body
   with many escaped quotes, such as escaped JSON, reads as one cell. A string that ends in an escaped backslash ends at
   its quote. *)
VerificationTest[
    Module[ { text, json },
        text = StringRiffle[ ConstantArray[ "a \\\" b", 3000 ], "\n" ];
        json = StringJoin[
            "curl -X POST -d '[\n",
            StringRiffle[
                Table[ "  {\\\"id\\\": " <> ToString @ i <> ", \\\"name\\\": \\\"item" <> ToString @ i <> "\\\"},", { i, 800 } ],
                "\n"
            ],
            "\n]' https://example.com/api"
        ];
        {
            csCells[ "<cell style='Text'>\n" <> text <> "\n</cell>" ] === { Cell[ text, "Text" ] },
            csCells[ "<cell style='Program'>\n" <> json <> "\n</cell>" ] === { Cell[ json, "Program" ] },
            csHeld /@ csCells[ "<cell style='Input'>\nx = \"C:\\\\temp\\\\\"; y = \"</cell>\"\n</cell>" ]
        }
    ],
    { True, True, { HoldComplete[ x = "C:\\temp\\"; y = "</cell>" ] } },
    SameTest -> MatchQ,
    TestID   -> "Write-EscapedQuotes"
]

(* Comments nest, as in Wolfram Language. A quote in a comment after a comment inside of it starts no string, so a tag
   after the comment is read: a change of names keeps the box, and nothing is refused. A comment is read as the front
   end tokenizes it: \( followed by a star opens no comment inside of it, and an escaped backslash before one does. *)
VerificationTest[
    With[
        {
            nested    = RowBox @ { "(*", " ", RowBox @ { "old", " ", RowBox @ { "(*", " ", "note", " ", "*)" }, " ", "12", "\" pipe " }, "*)" },
            escaped   = RowBox @ { "(*", " ", RowBox @ { "see", " ", RowBox @ { "\\(", "*", " " } }, "*)" },
            backslash = RowBox @ { "(*", " ", RowBox @ { "a", " ", "\\\\", RowBox @ { "(*", " ", "b", " ", "*)" }, " ", "c", "\" " }, "*)" }
        },
        {
            Map[
                Function[ cell, csRoundTrip[ cell, StringReplace[ "f[" -> "g[" ] ] === (cell /. "f" -> "g") ],
                {
                    Cell[ BoxData @ RowBox @ { nested, "\n", RowBox @ { "f", "[", RowBox @ { SqrtBox[ "y" ], ",", " ", "\"z\"" }, "]" } }, "Input" ],
                    Cell[ BoxData @ RowBox @ { nested, "\n", RowBox @ { "f", "[", SqrtBox[ "y" ], "]" } }, "Input" ],
                    Cell[ BoxData @ RowBox @ { escaped, "\n", RowBox @ { "f", "[", RowBox @ { SqrtBox[ "y" ], ",", " ", "\"*)\"" }, "]" } }, "Input" ],
                    Cell[ BoxData @ RowBox @ { backslash, "\n", RowBox @ { "f", "[", RowBox @ { SqrtBox[ "y" ], ",", " ", "\"z\"" }, "]" } }, "Input" ]
                }
            ],
            csHeld /@ csCells[ "<cell style='Input'>\n(* a*(b) (* c *) \" *) x = <RawBoxes>SqrtBox[\"y\"]</RawBoxes>\n</cell>" ]
        }
    ],
    { { True, True, True, True }, { HoldComplete[ x = Sqrt[ y ] ] } },
    SameTest -> MatchQ,
    TestID   -> "Write-NestedComments-GH#1921"
]

(* The start of a comment without its end is normal outside of Wolfram Language, such as *args in the call of a Python
   function. Bodies with thousands of them read as one cell each. A comment before the first one, and a string after
   it, can still have a </cell> in it. *)
VerificationTest[
    Module[ { lines, bodies },
        lines = Function[ { line, n }, StringRiffle[ ConstantArray[ line, n ], "\n" ] ];
        bodies = {
            { "Program", lines[ "    return f(*args, **kwargs)", 3000 ] },
            { "Program", lines[ "    if ((*fp)(x) && (*gp)(y)) return (*fp)(x);", 800 ] <> "\nint g(int, char *);" },
            { "Text"   , lines[ "Filter (*.txt) files.", 1500 ] },
            { "Program", "(* a (* b *) </cell> *)\nf(*args)\nx = \"</cell>\"" }
        };
        csCells[ "<cell style='" <> #1 <> "'>\n" <> #2 <> "\n</cell>\n<cell style='Text'>\nnext\n</cell>" ] ===
            { Cell[ #2, #1 ], Cell[ "next", "Text" ] } & @@@ bodies
    ],
    { True, True, True, True },
    SameTest -> MatchQ,
    TestID   -> "Write-UnclosedComments-GH#2117"
]

(* The names of tags are read without regard to case, and a byte order mark at the start is not text: *)
VerificationTest[
    csCells[ "\:feff<Cell style='Input'>\n<rawboxes>SuperscriptBox[\"x\", \"2\"]</RAWBOXES>\n</CELL>" ],
    { Cell[ BoxData @ SuperscriptBox[ "x", "2" ], "Input" ] },
    SameTest -> MatchQ,
    TestID   -> "Write-TagNamesAndByteOrderMark"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Existing Cells*)

(* An attribute that is left out keeps its value, and so do the options that a tag does not show: *)
VerificationTest[
    csWrite[
        "<cell id='c3'>\nnew text\n</cell>",
        "Cells" -> <| "c3" -> Cell[ "old", "Section", CellTags -> "t", CellLabel -> "L", Background -> GrayLevel[ 0.9 ], ExpressionUUID -> "u", CellObject -> CellObject[ "u", "v" ] ] |>
    ],
    {
        <|
            "ID"         -> "c3",
            "Cell"       -> Cell[ "new text", "Section", CellTags -> "t", CellLabel -> "L", Background -> GrayLevel[ 0.9 ], ExpressionUUID -> "u" ],
            "Attributes" -> <| "Styles" -> { "Section" }, "Options" -> { CellTags -> "t", CellLabel -> "L", Background -> GrayLevel[ 0.9 ], ExpressionUUID -> "u" } |>,
            "Extra"      -> <| |>,
            "Tag"        -> 1
        |>
    },
    SameTest -> MatchQ,
    TestID   -> "Write-ExistingCellKeepsAttributes"
]

(* An attribute replaces what it shows of the cell, and an empty one removes it. The options attribute replaces the
   options that the tag showed, in their places: one that is too long to be shown stays. *)
VerificationTest[
    With[ { long = TaggingRules -> <| "Data" -> StringRepeat[ "a", 300 ] |> },
        csCells[
            "<cell id='c3' style='Subsection' CellLabel='' CellTags='x,y' options='Background -> GrayLevel[0.5], FontSize -> 12'>\nt\n</cell>",
            "Cells" -> <| "c3" -> Cell[ "t", "Section", CellFrame -> True, CellLabel -> "L", long, Background -> GrayLevel[ 0.9 ], CellTags -> "t", CellID -> 7 ] |>
        ] === { Cell[ "t", "Subsection", long, Background -> GrayLevel[ 0.5 ], CellTags -> { "x", "y" }, CellID -> 7, FontSize -> 12 ] }
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "Write-ExistingCellChangesAttributes"
]

(* The id of a tag is read as models write it (C1, #2, 2), and the records of the cell are found under it: two cells
   whose text reads the same and is different boxes are both written back as the boxes that they were. *)
VerificationTest[
    With[
        {
            cells = <|
                "c1" -> Cell[ TextData @ { "A ", StyleBox[ "word", FontWeight -> "Bold" ], " here" }, "Text" ],
                "c2" -> Cell[ TextData @ { "A ", StyleBox[ "word", FontWeight -> Bold ], " there" }, "Text" ]
            |>
        },
        csStores[
            csExact @ Notebook @ Values @ cells;
            Lookup[
                csWrite[
                    "<cell id='C1'>\nA **word** here.\n</cell>\n<cell id='#2'>\nA **word** there.\n</cell>\n<cell id=' 2 ' CellTags='t'/>",
                    "Cells"     -> cells,
                    "Originals" -> Wolfram`Chatbook`Common`$cellOriginals
                ],
                { "ID", "Cell" }
            ]
        ]
    ],
    {
        { "c1", Cell[ TextData @ { "A ", StyleBox[ "word", FontWeight -> "Bold" ], " here." }, "Text" ] },
        { "c2", Cell[ TextData @ { "A ", StyleBox[ "word", FontWeight -> Bold ], " there." }, "Text" ] },
        { "c2", Missing[ "Unchanged" ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Write-IDsAsWritten"
]

(* A tag without a body changes attributes only: *)
VerificationTest[
    csWrite[ "<cell id='c3' CellTags='x'/>", "Cells" -> <| "c3" -> Cell[ "t", "Text", CellTags -> { "a", "b" }, CellID -> 7 ] |> ],
    { <| "ID" -> "c3", "Cell" -> Missing[ "Unchanged" ], "Attributes" -> <| "Styles" -> { "Text" }, "Options" -> { CellTags -> "x", CellID -> 7 } |>, "Extra" -> <| |>, "Tag" -> 1 |> },
    SameTest -> MatchQ,
    TestID   -> "Write-AttributesOnly"
]

(* An option of the cell that is written as it was read is the cell's own. It is not checked, also when another
   option is added: *)
VerificationTest[
    With[ { cell = Cell[ "t", "Text", FontSize -> 1.5 Inherited, CellEventActions -> { "MouseClicked" :> Beep[ ] } ] },
        {
            StringCases[ csTag @ cell, "options='" ~~ Except[ "'" ].. ~~ "'" ],
            csCells[
                StringReplace[ csTag @ cell, "}'>" -> "}, CellFrame -> True'>" ],
                "Cells" -> <| "c1" -> cell |>
            ] === { Append[ cell, CellFrame -> True ] }
        }
    ],
    { { "options='FontSize -> 1.5*Inherited, CellEventActions -> {\"MouseClicked\" :> Beep[]}'" }, True },
    SameTest -> MatchQ,
    TestID   -> "Write-OwnOptionsNotChecked"
]

(* An option of the cell is only found as a whole item of the list, with any white space around it: a new value that
   starts with the cell's own is a new option. *)
VerificationTest[
    With[ { cell = Cell[ "t", "Text", FontSize -> 12, CellEventActions -> { "MouseClicked" :> Beep[ ] }, Magnification -> 0.8 ] },
        Map[
            Lookup[ First @ csWrite[ "<cell id='c1' options='" <> # <> "'/>", "Cells" -> <| "c1" -> cell |> ], "Attributes" ][ "Options" ] &,
            {
                "FontSize -> 12.5, CellEventActions -> {\"MouseClicked\" :> Beep[]}, Magnification -> 0.85",
                "FontSize -> 120,CellEventActions -> {\"MouseClicked\" :> Beep[]} , Magnification -> 0.8"
            }
        ]
    ],
    {
        { FontSize -> 12.5, CellEventActions -> { "MouseClicked" :> Beep[ ] }, Magnification -> 0.85 },
        { FontSize -> 120, CellEventActions -> { "MouseClicked" :> Beep[ ] }, Magnification -> 0.8 }
    },
    SameTest -> MatchQ,
    TestID   -> "Write-OptionStartsWithOwn-GH#1917"
]

(* The kind of a body is given by the content of an existing cell, and by the styles of a new one: *)
VerificationTest[
    {
        csCells[ "<cell id='c1'>\na*b*c\n</cell>", "Cells" -> <| "c1" -> Cell[ "1+1", "Input" ] |> ],
        csCells[ "<cell id='c1' style='Item'>\na\\*b\\*c\n</cell>", "Cells" -> <| "c1" -> Cell[ "x", "Text" ] |> ],
        csCells[ "<cell style='Program'>\na *b* c\n</cell>\n<cell style='ExternalLanguage'>\na *b* c\n</cell>\n<cell style='MyStyle'>\na *b* c\n</cell>\n<cell>\na *b* c\n</cell>" ]
    },
    {
        { Cell[ "a*b*c", "Input" ] },
        { Cell[ "a*b*c", "Item" ] },
        {
            Cell[ "a *b* c", "Program" ],
            Cell[ "a *b* c", "ExternalLanguage" ],
            Cell[ TextData @ { "a ", StyleBox[ "b", FontSlant -> Italic ], " c" }, "MyStyle" ],
            Cell[ TextData @ { "a ", StyleBox[ "b", FontSlant -> Italic ], " c" } ]
        }
    },
    SameTest -> MatchQ,
    TestID   -> "Write-BodyKinds"
]

(* A style that makes an existing cell one of another kind makes the body of that kind: *)
VerificationTest[
    {
        csCells[ "<cell id='c1' style='Input'>\na*b*c + f[x_y]\n</cell>", "Cells" -> <| "c1" -> Cell[ "Some text.", "Text" ] |> ],
        csCells[ "<cell id='c1' style='Text'>\nNow a **paragraph**, with a comma.\n</cell>", "Cells" -> <| "c1" -> Cell[ BoxData @ RowBox @ { "x", "=", "5" }, "Input" ] |> ],
        csCells[ "<cell id='c1' style='Program'>\na*b*c\n</cell>", "Cells" -> <| "c1" -> Cell[ "x", "Text" ] |> ],
        csCells[ "<cell id='c1' style='Text'>\nx = 5\n</cell>", "Cells" -> <| "c1" -> Cell[ BoxData @ RowBox @ { "x", "=", "5" }, "Input" ] |> ]
    },
    {
        { Cell[ BoxData @ RowBox @ { RowBox @ { "a", "*", "b", "*", "c" }, "+", RowBox @ { "f", "[", "x_y", "]" } }, "Input" ] },
        { Cell[ TextData @ { "Now a ", StyleBox[ "paragraph", FontWeight -> Bold ], ", with a comma." }, "Text" ] },
        { Cell[ "a*b*c", "Program" ] },
        { Cell[ "x = 5", "Text" ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Write-StyleOfAnotherKind"
]

(* The content of a delimiter is not in its body, so it is left alone: *)
VerificationTest[
    csCells[ "<cell id='c1' style='Delimiter' CellTags='d'>\n\n</cell>", "Cells" -> <| "c1" -> Cell[ "\[HorizontalLine]", "Delimiter", CellFrame -> True ] |> ],
    { Cell[ "\[HorizontalLine]", "Delimiter", CellFrame -> True, CellTags -> "d" ] },
    SameTest -> MatchQ,
    TestID   -> "Write-Delimiter"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Text Outside of Cell Tags*)

(* Only cell tags are read. Text between them is refused with what to write instead, also a line that a model adds
   for a tool and markdown as in a chat reply. Blank lines between the tags are no text: *)
VerificationTest[
    {
        csMessage[ "Some *text* here.\n\n<cell style='Input'>\nx = 1\n</cell>" ],
        csMessage[ "<cell style='Text'>\nx\n</cell>\nafter: c26\n<cell style='Text'>\ny\n</cell>" ],
        csMessage[ "<cell style='Text'>\nx\n</cell>\n\n```wl\n1 + 1\n```" ],
        csCells[ "\n\n<cell style='Text'>\nx\n</cell>\n\n\n<cell style='Text'>\ny\n</cell>\n\n" ]
    },
    {
        "The text outside of cell tags is not read (Some *text* here.). Write each new cell as its own <cell style='...'> block: the tag on a line, the content on the next lines and </cell> on a line of its own. Blank lines between the blocks are fine.",
        _String? (StringStartsQ[ "The text outside of cell tags is not read (after: c26). Write each new cell as its own <cell style='...'> block" ]),
        _String? (StringStartsQ[ "The text outside of cell tags is not read (```wl\n1 + 1\n```). Write each new cell" ]),
        { Cell[ "x", "Text" ], Cell[ "y", "Text" ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Write-TextOutsideOfTags"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Callers*)

(* A caller can have attributes of its own in a cell tag: they are not read, and the record of the cell has the ones
   that its tag gives. The existing cells can come from a function, which is asked once for a tag. The record has the
   number of its tag in the text, which is what a message calls a new cell by. *)
VerificationTest[
    Module[ { asked = { } },
        {
            csWrite[
                "<cell id='c3' after='c5' delete='true'/>\n<cell style='Text' before='c1'>\nnew\n</cell>\n<cell id='c3'>\nchanged\n</cell>",
                "Cells"           -> Function[ id, AppendTo[ asked, id ]; If[ id === "c3", Cell[ "old", "Text", CellTags -> "t" ], Missing[ "NoCell", id ] ] ],
                "ExtraAttributes" -> { "after", "before", "delete" }
            ],
            asked,
            csMessage[ "<cell style='Text'>\nx\n</cell>\n<cell id='c4' after='c1'/>", "Cells" -> (Missing[ "NoCell", # ] &), "ExtraAttributes" -> { "after" } ],
            csMessage[ "<cell style='Text'>\nx\n</cell>\n<cell style='Text' after='c1'>\n<RawBoxes>Sin[1]</RawBoxes>\n</cell>", "ExtraAttributes" -> { "after" } ],
            csMessage[ "<cell style='Text' after='c1'>\nx\n</cell>" ],
            csMessage[ "<cell style='Text' position='c1'>\nx\n</cell>", "ExtraAttributes" -> { "after", "before" } ]
        }
    ],
    {
        {
            <| "ID" -> "c3", "Cell" -> Missing[ "Unchanged" ], "Attributes" -> <| "Styles" -> { "Text" }, "Options" -> { CellTags -> "t" } |>, "Extra" -> <| "after" -> "c5", "delete" -> "true" |>, "Tag" -> 1 |>,
            <| "ID" -> None, "Cell" -> Cell[ "new", "Text" ], "Attributes" -> <| "Styles" -> { "Text" }, "Options" -> { } |>, "Extra" -> <| "before" -> "c1" |>, "Tag" -> 2 |>,
            <| "ID" -> "c3", "Cell" -> Cell[ "changed", "Text", CellTags -> "t" ], "Attributes" -> <| "Styles" -> { "Text" }, "Options" -> { CellTags -> "t" } |>, "Extra" -> <| |>, "Tag" -> 3 |>
        },
        { "c3", "c3" },
        "Cell c4 does not exist. Use the id of a cell that was read, or leave the id out to write a new cell.",
        _String? (StringStartsQ[ "Cell tag 2 (a new cell) has <RawBoxes> that are not only boxes and plain data" ]),
        "Cell tag 1 (a new cell) has the attribute after, which is not one of id, style, CellLabel, CellTags and options.",
        "Cell tag 1 (a new cell) has the attribute position, which is not one of id, style, CellLabel, CellTags, options, after and before."
    },
    SameTest -> MatchQ,
    TestID   -> "Write-ExtraAttributesAndCellFunction"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Writing Code*)

(* The spaces that reading adds are taken out: one on each side of an infix operator and one after a comma. Other
   spaces are the cell's own, and so is everything in a string or a comment: *)
VerificationTest[
    csCells[ "<cell style='Input'>\nf[a, b -> 2 x] /. c :> \"s + t, u\"  (* a + b, c *)\n</cell>" ],
    {
        Cell[
            BoxData @ RowBox @ {
                RowBox @ { "f", "[", RowBox @ { "a", ",", RowBox @ { "b", "->", RowBox @ { "2", " ", "x" } } }, "]" },
                "/.",
                RowBox @ {
                    "c",
                    ":>",
                    "\"s + t, u\"",
                    "  ",
                    RowBox @ { "(*", " ", RowBox @ { RowBox @ { "a", " ", "+", " ", "b" }, ",", " ", "c" }, " ", "*)" }
                }
            },
            "Input"
        ]
    },
    SameTest -> MatchQ,
    TestID   -> "WriteCode-Spaces"
]

(* Code with spacing of its own is written with every typed space, and no other: a Code cell, new or not, and code
   that was read with its own spaces. A change of names keeps the content of the cell, and a change of spaces alone
   is a change. *)
VerificationTest[
    With[
        {
            code  = Cell[ BoxData @ RowBox @ { "a", " ", "=", RowBox @ { "f", "[", RowBox @ { "1", ",", "  ", "2" }, "]" } }, "Code" ],
            input = Cell[ BoxData @ RowBox @ { "a", " ", "=", " ", RowBox @ { "f", "[", RowBox @ { "1", ",", "2" }, "]" } }, "Input" ]
        },
        {
            csExactBody @ code,
            csRoundTrip[ code, StringReplace[ "\n</cell>" -> "\nb=g[3, 4]\n</cell>" ] ],
            csRoundTrip[ code, StringReplace[ "f[" -> "h[" ] ] === (code /. "f" -> "h"),
            csRoundTrip[ code, StringReplace[ "a =f" -> "a = f" ] ],
            csRoundTrip[ input, StringReplace[ "\n</cell>" -> "\nb=g[3, 4]\n</cell>" ] ],
            csCells[ "<cell style='Code'>\nx=1\ny = {1,  2}\n</cell>" ]
        }
    ],
    {
        "a =f[1,  2]",
        Cell[
            BoxData @ {
                RowBox @ { "a", " ", "=", RowBox @ { "f", "[", RowBox @ { "1", ",", "  ", "2" }, "]" } },
                "\n",
                RowBox @ { "b", "=", RowBox @ { "g", "[", RowBox @ { "3", ",", " ", "4" }, "]" } }
            },
            "Code"
        ],
        True,
        Cell[ BoxData @ RowBox @ { "a", " ", "=", " ", RowBox @ { "f", "[", RowBox @ { "1", ",", "  ", "2" }, "]" } }, "Code" ],
        Cell[
            BoxData @ {
                RowBox @ { "a", " ", "=", " ", RowBox @ { "f", "[", RowBox @ { "1", ",", "2" }, "]" } },
                "\[IndentingNewLine]",
                RowBox @ { "b", "=", RowBox @ { "g", "[", RowBox @ { "3", ",", " ", "4" }, "]" } }
            },
            "Input"
        ],
        { Cell[ BoxData @ { RowBox @ { "x", "=", "1" }, "\n", RowBox @ { "y", " ", "=", " ", RowBox @ { "{", RowBox @ { "1", ",", "  ", "2" }, "}" } } }, "Code" ] }
    },
    SameTest -> MatchQ,
    TestID   -> "WriteCode-OwnSpacing"
]

(* A new Input cell has \[IndentingNewLine], after which the front end indents the line itself. A new Code cell has
   "\n" and the indentation that is written: *)
VerificationTest[
    csCells[ "<cell style='Input'>\nf[\n    a,\n    b\n]\n</cell>\n<cell style='Code'>\nf[\n    a,\n    b\n]\n</cell>" ],
    {
        Cell[ BoxData @ RowBox @ { "f", "[", "\[IndentingNewLine]", RowBox @ { "a", ",", "\[IndentingNewLine]", "b" }, "\[IndentingNewLine]", "]" }, "Input" ],
        Cell[ BoxData @ RowBox @ { "f", "[", "\n", "    ", RowBox @ { "a", ",", "\n", "    ", "b" }, "\n", "]" }, "Code" ]
    },
    SameTest -> MatchQ,
    TestID   -> "WriteCode-LineBreaksOfNewCells"
]

(* An existing cell that is not changed keeps each line break that it has. Changed code gets the line break that the
   cell uses: *)
VerificationTest[
    With[
        {
            mixed = Cell[ BoxData @ RowBox @ { "f", "[", "\[IndentingNewLine]", RowBox @ { "a", ",", "\n", "  ", "b" }, "\[IndentingNewLine]", "]" }, "Input" ],
            newlines = Cell[ BoxData @ RowBox @ { "f", "[", "\n", "  ", "a", "\n", "]" }, "Input" ]
        },
        {
            csRoundTrip @ mixed === mixed,
            csRoundTrip[ newlines, StringReplace[ "  a" -> "  a,\n  b" ] ]
        }
    ],
    { True, Cell[ BoxData @ RowBox @ { "f", "[", "\n", "  ", RowBox @ { "a", ",", "\n", "  ", "b" }, "\n", "]" }, "Input" ] },
    SameTest -> MatchQ,
    TestID   -> "WriteCode-LineBreaksOfExistingCells"
]

(* Lines outside of brackets are statements. They are a list with the line breaks between them, as the front end makes
   it of typed input: in one RowBox the kernel reads the statements of an Input cell as a product. A line break in
   the middle of an expression stays in it. *)
VerificationTest[
    With[ { cells = csCells[ "<cell style='Input'>\nvfa = Range[10];\nTotal[vfa]\n</cell>\n<cell style='Code'>\nvfb = 3\n\nvfc = 4\n</cell>\n<cell style='Input'>\nvfy = vfa +\n    vfb\nvff[\n    vfy\n]\n</cell>\n<cell style='Input'>\n\n  vfa\n%\n</cell>" ] },
        { cells, csHeld /@ cells }
    ],
    {
        {
            Cell[ BoxData @ { RowBox @ { RowBox @ { "vfa", "=", RowBox @ { "Range", "[", "10", "]" } }, ";" }, "\[IndentingNewLine]", RowBox @ { "Total", "[", "vfa", "]" } }, "Input" ],
            Cell[ BoxData @ { RowBox @ { "vfb", " ", "=", " ", "3" }, "\n", "\n", RowBox @ { "vfc", " ", "=", " ", "4" } }, "Code" ],
            Cell[
                BoxData @ {
                    RowBox @ { "vfy", "=", RowBox @ { "vfa", "+", "\[IndentingNewLine]", "vfb" } },
                    "\[IndentingNewLine]",
                    RowBox @ { "vff", "[", "\[IndentingNewLine]", "vfy", "\[IndentingNewLine]", "]" }
                },
                "Input"
            ],
            Cell[ BoxData @ { "\[IndentingNewLine]", "vfa", "\[IndentingNewLine]", "%" }, "Input" ]
        },
        {
            HoldComplete[ vfa = Range[ 10 ];, Total[ vfa ] ],
            HoldComplete[ vfb = 3, vfc = 4 ],
            HoldComplete[ vfy = vfa + vfb, vff[ vfy ] ],
            HoldComplete[ vfa, _ ]
        }
    },
    SameTest -> MatchQ,
    TestID   -> "WriteCode-Statements"
]

(* The front end puts the statements after a comment into one row. They are statements of the list all the same: *)
VerificationTest[
    With[ { cell = First @ csCells[ "<cell style='Input'>\n(* squares *)\nvfa = Range[10];\nvfb = vfa^2\nTotal[vfb]\n</cell>" ] },
        { Head /@ First @ First @ cell, csHeld @ cell }
    ],
    {
        { RowBox, String, RowBox, String, RowBox, String, RowBox },
        HoldComplete[ vfa = Range[ 10 ];, vfb = vfa^2, Total[ vfb ] ]
    },
    TestID -> "WriteCode-StatementsAfterComment"
]

(* A line that is added to an existing cell of one statement makes it a list of two: *)
VerificationTest[
    With[ { new = csRoundTrip[ Cell[ BoxData @ RowBox @ { "vfx", "=", "5" }, "Input" ], StringReplace[ "vfx = 5" -> "vfx = 5\nvfy = vfx^2" ] ] },
        { new, csHeld @ new }
    ],
    {
        Cell[ BoxData @ { RowBox @ { "vfx", "=", "5" }, "\[IndentingNewLine]", RowBox @ { "vfy", "=", RowBox @ { "vfx", "^", "2" } } }, "Input" ],
        HoldComplete[ vfx = 5, vfy = vfx^2 ]
    },
    SameTest -> MatchQ,
    TestID   -> "WriteCode-LineAddedToExistingCell"
]

(* Operators are the characters in a cell that only has the characters, and what is written in other cells: *)
VerificationTest[
    {
        csRoundTrip[
            Cell[ BoxData @ RowBox @ { "a", "\[Rule]", RowBox @ { "b", "\[LeftDoubleBracket]", "1", "\[RightDoubleBracket]" } }, "Input" ],
            StringReplace[ "a -> " -> "{c[[2]] -> d, a -> " ] @* StringReplace[ "]]\n" -> "]]}\n" ]
        ],
        csCells[ "<cell style='Input'>\na -> b[[1]]\n</cell>" ]
    },
    {
        Cell[
            BoxData @ RowBox @ {
                "{",
                RowBox @ {
                    RowBox @ { RowBox @ { "c", "\[LeftDoubleBracket]", "2", "\[RightDoubleBracket]" }, "\[Rule]", "d" },
                    ",",
                    RowBox @ { "a", "\[Rule]", RowBox @ { "b", "\[LeftDoubleBracket]", "1", "\[RightDoubleBracket]" } }
                },
                "}"
            },
            "Input"
        ],
        { Cell[ BoxData @ RowBox @ { "a", "->", RowBox @ { "b", "[", RowBox @ { "[", "1", "]" }, "]" } }, "Input" ] }
    },
    SameTest -> MatchQ,
    TestID   -> "WriteCode-OperatorCharacters"
]

(* Long names are the characters, also in a string and in a comment. An escaped backslash is not the start of one: *)
VerificationTest[
    csCells[ "<cell style='Input'>\n\\[FormalX] + \"\\[FormalX] \\\\[Alpha] a\\nb\" (* \\[Rule] *)\n</cell>" ],
    {
        Cell[
            BoxData @ RowBox @ { "\[FormalX]", "+", "\"\[FormalX] \\\\[Alpha] a\\nb\"", " ", RowBox @ { "(*", " ", "\[Rule]", " ", "*)" } },
            "Input"
        ]
    },
    SameTest -> MatchQ,
    TestID   -> "WriteCode-LongNames"
]

(* Operators that a model escaped as in HTML are the operators, in a new cell and in an edit. Strings, comments and
   Program cells keep the entities that they have (GH#2091). *)
VerificationTest[
    {
        csCells[ "<cell style='Input'>\n0 &lt;= # &amp;&amp; # &gt; \"&amp;\" &amp; (*&lt;*)\n</cell>" ] ===
            csCells[ "<cell style='Input'>\n0 <= # && # > \"&amp;\" & (*&lt;*)\n</cell>" ],
        csCells[ "<cell style='Input'>\na &lt; \"&lt;\"\n</cell>" ],
        csRoundTrip[ Cell[ BoxData @ RowBox @ { "a", "<", "2" }, "Input" ], StringReplace[ "a < 2" -> "a &lt; 3" ] ],
        csCells[ "<cell style='Program'>\na &amp; b\n</cell>" ]
    },
    {
        True,
        { Cell[ BoxData @ RowBox @ { "a", "<", "\"&lt;\"" }, "Input" ] },
        Cell[ BoxData @ RowBox @ { "a", "<", "3" }, "Input" ],
        { Cell[ "a &amp; b", "Program" ] }
    },
    SameTest -> MatchQ,
    TestID   -> "WriteCode-HTMLEntities-GH#2091"
]

(* Boxes take the place of their tag as one token, whatever is next to them, and are not read as text: *)
VerificationTest[
    csCells[ "<cell style='Input'>\nx<RawBoxes>SuperscriptBox[\"y\", \"2\"]</RawBoxes> + f[<RawBoxes>\"\\\"a, b + c\\\"\"</RawBoxes>, <RawBoxes>FractionBox[\"1\", \"2\"]</RawBoxes>]\n</cell>" ],
    {
        Cell[
            BoxData @ RowBox @ {
                RowBox @ { "x", SuperscriptBox[ "y", "2" ] },
                "+",
                RowBox @ { "f", "[", RowBox @ { "\"a, b + c\"", ",", FractionBox[ "1", "2" ] }, "]" }
            },
            "Input"
        ]
    },
    SameTest -> MatchQ,
    TestID   -> "WriteCode-RawBoxes"
]

(* Code that is changed in one place keeps every box that it has, also boxes that would not be written if the model
   had made them: *)
VerificationTest[
    Module[ { table, dynamic, cell, new },
        table   = TagBox[ GridBox[ { { "1", "2" } } ], Function[ BoxForm`e$, MatrixForm[ BoxForm`e$ ] ] ];
        dynamic = DynamicModuleBox[ { $csX = 1 }, SliderBox[ Dynamic[ $csX ] ], DynamicModuleValues :> { } ];
        cell    = Cell[
            BoxData @ RowBox @ {
                "f", "[",
                RowBox @ {
                    table, ",", dynamic, ",", SuperscriptBox[ "x", "2" ], ",", TemplateBox[ { "5", "\"m\"", "meters", "\"Meters\"" }, "Quantity" ], ",",
                    RowBox @ { "100", "+", "\"</cell>\"" }
                },
                "]"
            },
            "Input"
        ];
        new = csRoundTrip[ cell, StringReplace[ "100" -> "250 a" ] ];
        { csRoundTrip @ cell === cell, new === ( cell /. "100" -> RowBox @ { "250", " ", "a" } ) }
    ],
    { True, True },
    SameTest -> MatchQ,
    TestID   -> "WriteCode-EditKeepsBoxes"
]

(* New code that only has other names, numbers and strings changes those tokens in the content of the cell. Every
   RowBox stays, also grouping that the front end does not make of the text, with the cell's own spaces and operator
   characters. Spaces of the text are not compared. *)
VerificationTest[
    With[
        {
            cell = Cell[
                BoxData @ RowBox @ {
                    "f", "[",
                    RowBox @ {
                        RowBox @ { "abc", "x" }, "+", RowBox @ { "m", "\[LeftDoubleBracket]", "10", "\[RightDoubleBracket]" }, "+",
                        RowBox @ { "\"s\"", "<>", RowBox @ { "t", "+" }, "u" }, "\[Rule]", SuperscriptBox[ "x", "2" ]
                    },
                    "]"
                },
                "Input"
            ]
        },
        {
            csExactBody @ cell,
            csRoundTrip[ cell, StringReplace[ { "abc" -> "ab", "10" -> "25", "\"s\"" -> "\"new string\"", " + m" -> "+m" } ] ] ===
                (cell /. { "abc" -> "ab", "10" -> "25", "\"s\"" -> "\"new string\"" })
        }
    ],
    { "f[abc x + m[[10]] + \"s\" <> t + u -> <RawBoxes>SuperscriptBox[\"x\", \"2\"]</RawBoxes>]", True },
    SameTest -> MatchQ,
    TestID   -> "WriteCode-ChangedTokensKeepStructure"
]

(* An operator that is changed can change how the code is grouped, so that code is tokenized again: *)
VerificationTest[
    csRoundTrip[ Cell[ BoxData @ RowBox @ { "a", "+", RowBox @ { "b", "*", "c" } }, "Input" ], StringReplace[ "a + b * c" -> "a * b + c" ] ],
    Cell[ BoxData @ RowBox @ { RowBox @ { "a", "*", "b" }, "+", "c" }, "Input" ],
    SameTest -> MatchQ,
    TestID   -> "WriteCode-ChangedOperatorsRegroup"
]

(* The boxes of an operator with limits stand in the code as that operator, so that the front end groups what follows
   as its operand, and the kernel reads the integral and the sum again: *)
VerificationTest[
    {
        csHeld @ csRoundTrip[
            Cell[ BoxData @ RowBox @ { SubsuperscriptBox[ "\[Integral]", "0", "\[Pi]" ], RowBox @ { RowBox @ { "Cos", "[", "x", "]" }, RowBox @ { "\[DifferentialD]", "x" } } }, "Input" ],
            StringReplace[ "Cos[x]" -> "Cos[2 x]" ]
        ],
        csHeld @ csRoundTrip[
            Cell[ BoxData @ RowBox @ { UnderoverscriptBox[ "\[Sum]", RowBox @ { "i", "=", "1" }, "n" ], RowBox @ { "a", " ", SuperscriptBox[ "i", "2" ] } }, "Input" ],
            StringReplace[ "</RawBoxes>a " -> "</RawBoxes>a b " ]
        ],
        csRoundTrip[
            Cell[ BoxData @ RowBox @ { RowBox @ { SubscriptBox[ "\[PartialD]", "x" ], RowBox @ { "f", "[", "x", "]" } }, "+", "1" }, "Input" ],
            StringReplace[ " + 1" -> " + g[1]" ]
        ]
    },
    {
        HoldComplete[ Integrate[ Cos[ 2 x ], { x, 0, Pi } ] ],
        HoldComplete[ Sum[ a b i^2, { i, 1, n } ] ],
        Cell[ BoxData @ RowBox @ { RowBox @ { SubscriptBox[ "\[PartialD]", "x" ], RowBox @ { "f", "[", "x", "]" } }, "+", RowBox @ { "g", "[", "1", "]" } }, "Input" ]
    },
    SameTest -> MatchQ,
    TestID   -> "WriteCode-OperatorsWithLimits"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Writing Text*)

(* Plain text is read from left to right: backslash escapes, long names and the two entities. Other markdown has no
   meaning in a body: *)
VerificationTest[
    csCells[ "<cell style='Text'>\na\\*b \\`c\\` \\$d \\| e\\\\f [x\\](y) \\_x\\_ \\~\\~q\\~\\~ \\[FormalX] \\[Alpha] \\:03b2 \\\\[Alpha] \\" <> "[NotAName] &lt;cell> &amp;lt; R&D\n# no heading\n- no item\n\n1. x\n</cell>" ],
    { Cell[ "a*b `c` $d | e\\f [x](y) _x_ ~~q~~ \[FormalX] \[Alpha] \[Beta] \\[Alpha] \\" <> "[NotAName] <cell> &lt; R&D\n# no heading\n- no item\n\n1. x", "Text" ] },
    SameTest -> MatchQ,
    TestID   -> "WriteText-PlainText"
]

(* What is read is what was written, for any text: *)
VerificationTest[
    Select[
        {
            "a*b `c` $d | e\\f [x](y) snake_case _x_ __init__ ~~q~~ ~~~",
            "\\*", "\\\\", "\\[Alpha]", "\\[", "\\](", "\\~~", "&amp;lt;", "&lt;cell>", "<cell", "\\&lt;", "]]((",
            "a \[FormalX] \\[FormalX] \[Alpha] \[Rule] \\\[Rule]", "line 1\n  line 2\n\n# line 4", " lead and trail ",
            "<selection> </RawBoxes> <!attachment://content-abcde!> ![x](y)", "**b** *i* ``c`` $$m$$ | t |\n| - |"
        },
        csRoundTrip @ Cell[ #, "Text" ] =!= Cell[ #, "Text" ] &
    ],
    { },
    SameTest -> MatchQ,
    TestID   -> "WriteText-PlainTextRoundTrip"
]

(* HTML entities are read in text, by name and by number, in one pass. Other text with an ampersand is as it is, and
   so is a number that is no character: *)
VerificationTest[
    csCells[ "<cell style='Text'>\na &lt; b &amp; c &gt; d &quot;e&quot; &apos;f&apos; &#39;g&#39; &#x41; &nbsp;&mdash;&hellip; &amp;lt; AT&T; x&y &#0; &nosuch;\n</cell>" ],
    { Cell[ "a < b & c > d \"e\" 'f' 'g' A \[NonBreakingSpace]\[LongDash]\[Ellipsis] &lt; AT&T; x&y &#0; &nosuch;", "Text" ] },
    SameTest -> MatchQ,
    TestID   -> "WriteText-Entities"
]

(* New markdown becomes the boxes of a notebook. Nothing in it is changed: inline code is not made a link or repaired,
   and a formula is one whatever it holds. *)
VerificationTest[
    csCells[ "<cell style='Text'>\n**bold** *italic* ***both*** ~~struck~~ ~~**x\\*y**~~ [Wolfram](https://www.wolfram.com) [Plot](paclet:ref/Plot) ``Plot[x, {x, 0, 1}`` `Sin` $$5$$\n</cell>" ],
    {
        Cell[
            TextData @ {
                StyleBox[ "bold", FontWeight -> Bold ], " ",
                StyleBox[ "italic", FontSlant -> Italic ], " ",
                StyleBox[ "both", FontWeight -> Bold, FontSlant -> Italic ], " ",
                StyleBox[ "struck", FontVariations -> { "StrikeThrough" -> True } ], " ",
                StyleBox[ "x*y", FontWeight -> Bold, FontVariations -> { "StrikeThrough" -> True } ], " ",
                ButtonBox[ "Wolfram", BaseStyle -> "Hyperlink", ButtonData -> { URL[ "https://www.wolfram.com" ], None }, ButtonNote -> "https://www.wolfram.com" ], " ",
                ButtonBox[ "Plot", BaseStyle -> "Link", ButtonData -> "paclet:ref/Plot" ], " ",
                Cell[ BoxData[ "Plot[x, {x, 0, 1}" ], "InlineCode" ], " ",
                Cell[ BoxData[ "Sin" ], "InlineCode" ], " ",
                Cell @ BoxData @ FormBox[ TemplateBox[ KeyValuePattern @ { "input" -> "5", "state" -> "Boxes" }, "TeXAssistantTemplate" ], TraditionalForm ]
            },
            "Text"
        ]
    },
    SameTest -> MatchQ,
    TestID   -> "WriteText-NewMarkdown"
]

(* Emphasis opens before and closes after a character that is not white space, and can hold other pieces. The style
   goes to each run of text: *)
VerificationTest[
    csCells[ "<cell style='Text'>\nThe area is 2 * 3 * 4. **bold with *italic* inside**, *it **b** x*, **with ``code``** and ~~**both**~~.\n</cell>" ],
    {
        Cell[
            TextData @ {
                "The area is 2 * 3 * 4. ",
                StyleBox[ "bold with ", FontWeight -> Bold ], StyleBox[ "italic", FontWeight -> Bold, FontSlant -> Italic ], StyleBox[ " inside", FontWeight -> Bold ],
                ", ",
                StyleBox[ "it ", FontSlant -> Italic ], StyleBox[ "b", FontWeight -> Bold, FontSlant -> Italic ], StyleBox[ " x", FontSlant -> Italic ],
                ", ",
                StyleBox[ "with ", FontWeight -> Bold ], Cell[ BoxData[ "code" ], "InlineCode" ],
                " and ",
                StyleBox[ "both", FontWeight -> Bold, FontVariations -> { "StrikeThrough" -> True } ],
                "."
            },
            "Text"
        ]
    },
    SameTest -> MatchQ,
    TestID   -> "WriteText-Emphasis"
]

(* Asterisks are emphasis only where they are not inside of a word, as models write products (2*3*4). Underscores
   are read the same way. The markers of bold and italic can touch: *)
VerificationTest[
    {
        csCells[ "<cell style='Text'>\n2*3*4, a*b + c*d and m*c^2, but *this* and **that**. un**frig**ing **bold**text and *.txt or **/*.wl\n</cell>" ],
        csCells[ "<cell style='Text'>\n_italic_ and __bold__, my_var_name, _private and a_b_c.\n</cell>" ],
        csCells[ "<cell style='Text'>\n**a *b*** and ***c** d* and **e***f*\n</cell>" ]
    },
    {
        {
            Cell[
                TextData @ {
                    "2*3*4, a*b + c*d and m*c^2, but ", StyleBox[ "this", FontSlant -> Italic ], " and ", StyleBox[ "that", FontWeight -> Bold ],
                    ". un**frig**ing **bold**text and *.txt or **/*.wl"
                },
                "Text"
            ]
        },
        {
            Cell[
                TextData @ { StyleBox[ "italic", FontSlant -> Italic ], " and ", StyleBox[ "bold", FontWeight -> Bold ], ", my_var_name, _private and a_b_c." },
                "Text"
            ]
        },
        {
            Cell[
                TextData @ {
                    StyleBox[ "a ", FontWeight -> Bold ], StyleBox[ "b", FontWeight -> Bold, FontSlant -> Italic ], " and ",
                    StyleBox[ "c", FontWeight -> Bold, FontSlant -> Italic ], StyleBox[ " d", FontSlant -> Italic ], " and ",
                    StyleBox[ "e", FontWeight -> Bold ], StyleBox[ "f", FontSlant -> Italic ]
                },
                "Text"
            ]
        }
    },
    SameTest -> MatchQ,
    TestID   -> "WriteText-EmphasisNotInsideWords"
]

(* What models write as in a chat: a \! that opens no linear syntax is text, an image link is a link (nothing is
   fetched), and \( \) and \[ \] hold math, which a long name is not. *)
VerificationTest[
    csCells[ "<cell style='Text'>\nHello world\\! An ![image](https://example.com/a_(1).png), $$a\\!b$$, \\(x^2\\) and \\[y^2\\], not \\[Alpha] or \\\\(z\\\\).\n</cell>" ] /.
        TemplateBox[ data_Association, "TeXAssistantTemplate", ___ ] :> data[ "input" ],
    {
        Cell[
            TextData @ {
                "Hello world\\! An ",
                ButtonBox[ "image", BaseStyle -> "Hyperlink", ButtonData -> { URL[ "https://example.com/a_(1).png" ], None }, ButtonNote -> "https://example.com/a_(1).png" ],
                ", ",
                Cell @ BoxData @ FormBox[ "a\\!b", TraditionalForm ],
                ", ",
                Cell @ BoxData @ FormBox[ "x^2", TraditionalForm ],
                " and ",
                Cell @ BoxData @ FormBox[ "y^2", TraditionalForm ],
                ", not \[Alpha] or \\(z\\)."
            },
            "Text"
        ]
    },
    SameTest -> MatchQ,
    TestID   -> "WriteText-AsInAChat"
]

(* The marker that the default markdown has for a heading or an item says what the style of the cell says, and is
   not content there. In other cells it is text: *)
VerificationTest[
    csCells[ "<cell style='Section'>\n## A heading\n</cell>\n<cell style='Item'>\n- an item\n</cell>\n<cell style='ItemNumbered'>\n1. first\n</cell>\n<cell style='Subitem'>\n* sub *item*\n</cell>\n<cell style='Text'>\n- not an item\n</cell>\n<cell style='Item'>\n*italic* start\n</cell>" ],
    {
        Cell[ "A heading", "Section" ],
        Cell[ "an item", "Item" ],
        Cell[ "first", "ItemNumbered" ],
        Cell[ TextData @ { "sub ", StyleBox[ "item", FontSlant -> Italic ] }, "Subitem" ],
        Cell[ "- not an item", "Text" ],
        Cell[ TextData @ { StyleBox[ "italic", FontSlant -> Italic ], " start" }, "Item" ]
    },
    SameTest -> MatchQ,
    TestID   -> "WriteText-MarkersOfTheDefaultMarkdown"
]

(* The label of a link can hold other pieces, and keeps its own spaces: *)
VerificationTest[
    csCells[ "<cell style='Text'>\n[**bold** label](https://example.com) and the[ research ](paclet:ref/Plot)on it\n</cell>" ],
    {
        Cell[
            TextData @ {
                ButtonBox[ RowBox @ { StyleBox[ "bold", FontWeight -> Bold ], " label" }, BaseStyle -> "Hyperlink", ButtonData -> { URL[ "https://example.com" ], None }, ButtonNote -> "https://example.com" ],
                " and the",
                ButtonBox[ " research ", BaseStyle -> "Link", ButtonData -> "paclet:ref/Plot" ],
                "on it"
            },
            "Text"
        ]
    },
    SameTest -> MatchQ,
    TestID   -> "WriteText-LinkLabels"
]

(* Clicking a cell in a button doesn't press the button, so code in the label of a link is styled text: *)
VerificationTest[
    csCells[ "<cell style='Text'>\n[`numpy`](https://numpy.org), [`Plot`](paclet:ref/Plot), [`numpy` docs](https://numpy.org) and `code`\n</cell>" ],
    {
        Cell[
            TextData @ {
                ButtonBox[ StyleBox[ "numpy", "InlineCode" ], BaseStyle -> "Hyperlink", ButtonData -> { URL[ "https://numpy.org" ], None }, ButtonNote -> "https://numpy.org" ],
                ", ",
                ButtonBox[ StyleBox[ "Plot", "InlineCode" ], BaseStyle -> "Link", ButtonData -> "paclet:ref/Plot" ],
                ", ",
                ButtonBox[ RowBox @ { StyleBox[ "numpy", "InlineCode" ], " docs" }, BaseStyle -> "Hyperlink", ButtonData -> { URL[ "https://numpy.org" ], None }, ButtonNote -> "https://numpy.org" ],
                " and ",
                Cell[ BoxData[ "code" ], "InlineCode" ]
            },
            "Text"
        ]
    },
    SameTest -> MatchQ,
    TestID   -> "WriteText-CodeLinkLabels-GH#2151"
]

(* These links still read as links with code in the label, also after the front end has stored them (it puts the style
   around the link), and when a link is all that the cell has: *)
VerificationTest[
    Module[ { read },
        read[ body_String ] := With[ { cell = First @ csCells[ "<cell style='Text'>\n" <> body <> "\n</cell>" ] },
            With[ { stored = First @ csFrontEnd @ cell }, { csExactBody @ cell, csExactBody @ stored, CellToString @ stored } ]
        ];
        read /@ { "[``numpy``](https://numpy.org)", "See [``Plot``](paclet:ref/Plot)." }
    ],
    {
        { "[``numpy``](https://numpy.org)", "[``numpy``](https://numpy.org)", "[``numpy``](https://numpy.org)" },
        { "See [``Plot``](paclet:ref/Plot).", "See [``Plot``](paclet:ref/Plot).", "See [``Plot``](paclet:ref/Plot)." }
    },
    SameTest -> MatchQ,
    TestID   -> "WriteText-CodeLinkLabels-ReadBack-GH#2151"
]

(* The same for code that the cell already has and that is made a link: *)
VerificationTest[
    csRoundTrip[
        Cell[ TextData @ { "Use ", Cell[ BoxData[ "numpy" ], "InlineCode", ExpressionUUID -> "a" ], " or ", Cell[ "scipy", "InlineCode" ], "." }, "Text" ],
        StringReplace[ { "``numpy``" -> "[``numpy``](https://numpy.org)", "``scipy``" -> "[``scipy``](https://scipy.org)" } ]
    ],
    Cell[
        TextData @ {
            "Use ",
            ButtonBox[ StyleBox[ "numpy", "InlineCode" ], BaseStyle -> "Hyperlink", ButtonData -> { URL[ "https://numpy.org" ], None }, ButtonNote -> "https://numpy.org" ],
            " or ",
            ButtonBox[ StyleBox[ "scipy", "InlineCode" ], BaseStyle -> "Hyperlink", ButtonData -> { URL[ "https://scipy.org" ], None }, ButtonNote -> "https://scipy.org" ],
            "."
        },
        "Text"
    ],
    SameTest -> MatchQ,
    TestID   -> "WriteText-ExistingCodeLinkLabels-GH#2151"
]

(* The front end stores code of more than one token as a RowBox. It is made a link with its text as the cell has it. *)
VerificationTest[
    csRoundTrip[
        Cell[ TextData @ { "Use ", Cell[ BoxData @ RowBox @ { "scikit", "-", "learn" }, "InlineCode" ], "." }, "Text" ],
        StringReplace[ "``scikit - learn``" -> "[``scikit - learn``](https://scikit-learn.org)" ]
    ],
    Cell[
        TextData @ {
            "Use ",
            ButtonBox[ StyleBox[ "scikit-learn", "InlineCode" ], BaseStyle -> "Hyperlink", ButtonData -> { URL[ "https://scikit-learn.org" ], None }, ButtonNote -> "https://scikit-learn.org" ],
            "."
        },
        "Text"
    ],
    SameTest -> MatchQ,
    TestID   -> "WriteText-ExistingCodeLinkLabels-RowBox-GH#2151"
]

(* The front end also puts the style of a bold, italic or struck through label around the link. It stores a label with
   more than one style as a link for each of them. *)
VerificationTest[
    Map[
        csExactBody @ First @ csFrontEnd @ First @ csCells[ "<cell style='Text'>\n" <> # <> "\n</cell>" ] &,
        {
            "[**bold**](https://numpy.org)",
            "See [*italic*](paclet:ref/Plot).",
            "[~~struck~~](https://numpy.org)",
            "[***both***](https://numpy.org)",
            "[**bold** label](https://numpy.org)"
        }
    ],
    {
        "[**bold**](https://numpy.org)",
        "See [*italic*](paclet:ref/Plot).",
        "[~~struck~~](https://numpy.org)",
        "[***both***](https://numpy.org)",
        "[**bold**](https://numpy.org)[ label](https://numpy.org)"
    },
    SameTest -> MatchQ,
    TestID   -> "WriteText-StyledLinkLabels-ReadBack-GH#2177"
]

(* Such a label can be edited, and keeps its style: *)
VerificationTest[
    csRoundTrip[
        Cell[ TextData @ { "See ", StyleBox[ ButtonBox[ "Plot", BaseStyle -> "Link", ButtonData -> "paclet:ref/Plot" ], FontWeight -> "Bold" ], "." }, "Text" ],
        StringReplace[ "Plot**" -> "the plot**" ]
    ],
    Cell[
        TextData @ {
            "See ",
            ButtonBox[ StyleBox[ "the plot", FontWeight -> Bold ], BaseStyle -> "Link", ButtonData -> "paclet:ref/Plot" ],
            "."
        },
        "Text"
    ],
    SameTest -> MatchQ,
    TestID   -> "WriteText-StyledLinkLabels-Edit-GH#2177"
]

(* Emphasis can't hold these labels, so they would lose their style if they were edited as markdown: *)
VerificationTest[
    StringStartsQ[ csText @ { StyleBox[ ButtonBox[ #1, BaseStyle -> "Link", ButtonData -> "paclet:ref/Plot" ], #2 ] }, "<RawBoxes>" ] & @@@ {
        { "bold ", FontWeight -> "Bold" },
        { "a~b", FontVariations -> { "StrikeThrough" -> True } }
    },
    { True, True },
    SameTest -> MatchQ,
    TestID   -> "WriteText-StyledLinkLabels-RawBoxes-GH#2177"
]

(* A pipe is text unless the body holds a table: a header row and a row of dashes under it. Inline code in such text is
   not made a link by the chat formatter. *)
VerificationTest[
    csCells[ "<cell style='Text'>\nUse a | b for alternatives, and `Or` for logic.\n| not | a table |\n</cell>" ],
    { Cell[ TextData @ { "Use a | b for alternatives, and ", Cell[ BoxData[ "Or" ], "InlineCode" ], " for logic.\n| not | a table |" }, "Text" ] },
    SameTest -> MatchQ,
    TestID   -> "WriteText-PipesAreText"
]

VerificationTest[
    csCells[ "<cell style='Text'>\nso $$\\lim_{x \\to 2} f(x) = 5$$.\n</cell>" ],
    {
        Cell[
            TextData @ {
                "so ",
                Cell @ BoxData @ FormBox[
                    TemplateBox[ KeyValuePattern @ { "boxes" -> _FormBox, "input" -> "\\lim_{x \\to 2} f(x) = 5", "state" -> "Boxes" }, "TeXAssistantTemplate" ],
                    TraditionalForm
                ],
                "."
            },
            "Text"
        ]
    },
    SameTest -> MatchQ,
    TestID   -> "WriteText-Math"
]

(* A table is an inline cell, as the chat formatter makes it, and reads as the same table again: *)
VerificationTest[
    With[ { cells = csCells[ "<cell style='Text'>\nBefore\n| Name | Value |\n| --- | --- |\n| a | 1 |\nAfter\n</cell>" ] },
        {
            cells,
            Replace[ cells, { cell_Cell } :> StringCount[ csExactBody @ cell, "|" ] ]
        }
    ],
    {
        { Cell[ TextData @ { "Before\n", Cell[ _BoxData, "TextTableForm", ___ ], "\nAfter" }, "Text" ] },
        9
    },
    SameTest -> MatchQ,
    TestID   -> "WriteText-Table"
]

(* Code in a table stays the text that it is and is not typeset, as inline code and as the text of a table cell: *)
VerificationTest[
    With[ { code = "RGBColor[1, 0, 0]" },
        With[ { cells = csCells[ "<cell style='Text'>\n| a | b |\n|---|---|\n| `" <> code <> "` | " <> code <> " |\n</cell>" ] },
            {
                Cases[ cells, Cell[ BoxData[ text_String ], "InlineWL", ___ ] :> text === code, Infinity ],
                FreeQ[ cells, _TemplateBox ]
            }
        ]
    ],
    { { True, True }, True },
    SameTest -> MatchQ,
    TestID   -> "WriteText-TableCodeIsText"
]

(* In a table an image link is a link. A URI, three backticks and an image link that can't be read are refused there,
   also a URI that has a value: *)
VerificationTest[
    csStores[
        Wolfram`Chatbook`Common`$attachments[ "content-abcde" ] = HoldComplete[ 1 ];
        {
            Cases[ csCells[ "<cell style='Text'>\n| a | b |\n|---|---|\n| ![pic](https://example.com/a.png) | 2 |\n</cell>" ], _ButtonBox, Infinity ],
            csNotRefused @ {
                { "Text", "| a | b |\n|---|---|\n| <!expression://content-abcde!> | 2 |", "Cell tag 1 (a new cell) has the URI expression://content-abcde in a table, where a URI is not read" },
                { "Text", "| a | b |\n|---|---|\n| [the value](expression://content-abcde) | 2 |", "has the URI expression://content-abcde in a table" },
                { "Text", "| a | b |\n|---|---|\n| ```wl | 2 |", "has three backticks in a table" },
                { "Text", "| a | b |\n|---|---|\n| ![x](https://example.com/a b.png) | 2 |", "has an image link in a table that could not be read" }
            }
        }
    ],
    {
        { ButtonBox[ "pic", BaseStyle -> "Hyperlink", ButtonData -> { URL[ "https://example.com/a.png" ], None }, ___ ] },
        { }
    },
    SameTest -> MatchQ,
    TestID   -> "WriteText-TableImagesAndURIs"
]

(* A body that is one piece gives boxes again for a cell that had boxes, and for a new formula cell. With text around
   it, the piece is an inline cell. *)
VerificationTest[
    With[ { formula = Cell[ BoxData @ FormBox[ RowBox @ { "a", "=", "b" }, TraditionalForm ], "DisplayFormula" ] },
        {
            csCells[ "<cell style='DisplayFormulaNumbered'>\n$$a=b$$\n</cell>\n<cell style='Text'>\n$$a=b$$\n</cell>" ],
            csRoundTrip[ Cell[ BoxData @ GridBox @ { { SqrtBox[ "1" ], "2" } }, "Text" ], StringReplace[ "\"2\"" -> "\"3\"" ] ],
            csRoundTrip[ formula, StringReplace[ "$$a=b$$" -> "Then $$a=b$$ holds." ] ]
        }
    ],
    {
        {
            Cell[ BoxData @ FormBox[ TemplateBox[ KeyValuePattern[ "input" -> "a=b" ], "TeXAssistantTemplate" ], TraditionalForm ], "DisplayFormulaNumbered" ],
            Cell[ TextData @ { Cell @ BoxData @ FormBox[ TemplateBox[ KeyValuePattern[ "input" -> "a=b" ], "TeXAssistantTemplate" ], TraditionalForm ] }, "Text" ]
        },
        Cell[ BoxData @ GridBox @ { { SqrtBox[ "1" ], "3" } }, "Text" ],
        Cell[ TextData @ { "Then ", Cell @ BoxData @ FormBox[ RowBox @ { "a", "=", "b" }, TraditionalForm ], " holds." }, "DisplayFormula" ]
    },
    SameTest -> MatchQ,
    TestID   -> "WriteText-BoxesInCellsOfText"
]

(* Cells of resource definition notebooks: a new UsageInputs cell with one piece holds boxes, like the cell that the
   notebook's Template Input button writes, and a new ExampleDelimiter cell, or a cell given that style, gets the content
   of its Delimiter button, which starts the line numbers of the next example again from 1: *)
VerificationTest[
    With[ { usage = RowBox @ { "StringCounts", "[", RowBox @ { StyleBox[ "str", "TI" ], ",", StyleBox[ "patt", "TI" ] }, "]" } },
        {
            csCells @ StringJoin[
                "<cell style='UsageInputs'>\n<RawBoxes>", ToString[ usage, InputForm ], "</RawBoxes>\n</cell>\n",
                "<cell style='UsageInputs'>\n<RawBoxes>", ToString[ Cell @ BoxData @ usage, InputForm ], "</RawBoxes>\n</cell>"
            ],
            csCells[ "<cell style='ExampleDelimiter'>\n\n</cell>\n<cell style='ExampleDelimiter'/>" ],
            csCells[ "<cell id='c1' style='ExampleDelimiter'>\n\n</cell>", "Cells" -> <| "c1" -> Cell[ "Text to replace", "Text" ] |> ],
            (* Text in a new UsageInputs cell, and an existing delimiter, are written as before: *)
            csCells[ "<cell style='UsageInputs'>\nStringCounts[str, patt]\n</cell>" ],
            csCells[ "<cell id='c1'>\n\n</cell>", "Cells" -> <| "c1" -> Cell[ "\t", "ExampleDelimiter" ] |> ]
        } === {
            ConstantArray[ Cell[ BoxData @ usage, "UsageInputs" ], 2 ],
            ConstantArray[ Cell[ BoxData @ InterpretationBox[ Cell[ "\t", "ExampleDelimiter" ], $Line = 0; Null ], "ExampleDelimiter" ], 2 ],
            { Cell[ BoxData @ InterpretationBox[ Cell[ "\t", "ExampleDelimiter" ], $Line = 0; Null ], "ExampleDelimiter" ] },
            { Cell[ "StringCounts[str, patt]", "UsageInputs" ] },
            { Cell[ "\t", "ExampleDelimiter" ] }
        }
    ],
    True,
    SameTest -> SameQ,
    TestID   -> "WriteText-ResourceDefinitionCells"
]

(* A grid in a new TableNotes cell is the content of the cell, like the tables that a definition notebook's Tables button
   writes. A Markdown table stays an inline cell with its style, by which it is read as a Markdown table again: *)
VerificationTest[
    csCells /@ {
        "<cell style='TableNotes'>\n<RawBoxes>GridBox[{{Cell[\"All\", \"TableText\"], Cell[\"every match\", \"TableText\"]}}]</RawBoxes>\n</cell>",
        "<cell style='TableNotes'>\n<RawBoxes>Cell[BoxData[GridBox[{{Cell[\"All\", \"TableText\"], Cell[\"every match\", \"TableText\"]}}]]]</RawBoxes>\n</cell>",
        "<cell style='TableNotes'>\n| a | b |\n|---|---|\n| 1 | 2 |\n</cell>"
    },
    {
        { Cell[ BoxData @ GridBox @ { { Cell[ "All", "TableText" ], Cell[ "every match", "TableText" ] } }, "TableNotes" ] },
        { Cell[ BoxData @ GridBox @ { { Cell[ "All", "TableText" ], Cell[ "every match", "TableText" ] } }, "TableNotes" ] },
        { Cell[ TextData @ { Cell[ _BoxData, "TextTableForm", ___ ] }, "TableNotes" ] }
    },
    SameTest -> MatchQ,
    TestID   -> "WriteText-TableNotes-GH#2128"
]

(* A table that is not changed is the grid that it was read from, also when text next to it changes. A table that is
   changed is the table that the chat formatter makes: *)
VerificationTest[
    With[
        {
            grid = Cell @ BoxData @ TagBox[ GridBox @ { { "\"a\"", "\"b\"" }, { "\"c\"", "\"d\"" } }, "Grid" ],
            whole = Cell[ BoxData @ TagBox[ GridBox @ { { "\"a\"", "\"b\"" }, { "\"c\"", "\"d\"" } }, "Grid" ], "Text" ]
        },
        {
            csRoundTrip @ whole === whole,
            csRoundTrip[ whole, Identity, False ] === whole,
            csRoundTrip[ Cell[ TextData @ { "A table:\n", grid, "\nand text." }, "Text" ], StringReplace[ "and text" -> "and more text" ] ] ===
                Cell[ TextData @ { "A table:\n", grid, "\nand more text." }, "Text" ],
            csRoundTrip[ whole, StringReplace[ "| c | d |" -> "| c | e |" ] ]
        }
    ],
    {
        True,
        True,
        True,
        Cell[ BoxData[ boxes_ ] /; ! FreeQ[ boxes, GridBox[ { { "\"a\"", "\"b\"" }, { "\"c\"", "\"e\"" } }, ___ ] ], "Text" ]
    },
    SameTest -> MatchQ,
    TestID   -> "WriteText-GridOfText"
]

(* Pieces that follow one another end at their first closing marker: *)
VerificationTest[
    csCells[ "<cell style='Text'>\n``a````b``**c***d*\n</cell>" ],
    {
        Cell[
            TextData @ {
                Cell[ BoxData[ "a" ], "InlineCode" ], Cell[ BoxData[ "b" ], "InlineCode" ],
                StyleBox[ "c", FontWeight -> Bold ], StyleBox[ "d", FontSlant -> Italic ]
            },
            "Text"
        ]
    },
    SameTest -> MatchQ,
    TestID   -> "WriteText-AdjacentPieces"
]

(* In text, new boxes are an inline cell, unless they are a cell, or a style box or a link of text. A string is text: *)
VerificationTest[
    csCells[ "<cell style='Text'>\na <RawBoxes>FractionBox[\"1\", \"2\"]</RawBoxes> b <RawBoxes>StyleBox[\"red\", FontColor -> RGBColor[1, 0, 0]]</RawBoxes> c <RawBoxes>Cell[BoxData[SqrtBox[\"x\"]], \"InlineFormula\"]</RawBoxes> d <RawBoxes>\"*e*\"</RawBoxes>\n</cell>" ],
    {
        Cell[
            TextData @ {
                "a ", Cell @ BoxData @ FractionBox[ "1", "2" ], " b ", StyleBox[ "red", FontColor -> RGBColor[ 1, 0, 0 ] ], " c ",
                Cell[ BoxData @ SqrtBox[ "x" ], "InlineFormula" ], " d *e*"
            },
            "Text"
        ]
    },
    SameTest -> MatchQ,
    TestID   -> "WriteText-RawBoxes"
]

(* The front end can't show BoxData or TextData inside of BoxData. BoxData around the boxes is taken off, and TextData is
   refused, with any evaluator: *)
VerificationTest[
    Module[ { raw, text, refused },
        raw     = "<RawBoxes>BoxData[SuperscriptBox[\"x\", \"2\"]]</RawBoxes>";
        text    = StringJoin[
            "<cell style='Input'>\n", raw, "\n</cell>\n",
            "<cell style='Input'>\ng[", raw, "]\n</cell>\n",
            "<cell style='DisplayFormula'>\n", raw, "\n</cell>\n",
            "<cell style='Text'>\nSome ", raw, " text.\n</cell>"
        ];
        refused = { { "RawBoxes", "TextData[{\"x\"}]", "<RawBoxes> that are not boxes" } };
        {
            csCells @ text,
            csEvaluator[ "Session", csCells @ text ],
            csNotRefused @ refused,
            csEvaluator[ "Session", csNotRefused @ refused ]
        }
    ],
    With[
        {
            cells = {
                Cell[ BoxData @ SuperscriptBox[ "x", "2" ], "Input" ],
                Cell[ BoxData @ RowBox @ { "g", "[", SuperscriptBox[ "x", "2" ], "]" }, "Input" ],
                Cell[ BoxData @ SuperscriptBox[ "x", "2" ], "DisplayFormula" ],
                Cell[ TextData @ { "Some ", Cell @ BoxData @ SuperscriptBox[ "x", "2" ], " text." }, "Text" ]
            }
        },
        { cells, cells, { }, { } }
    ],
    SameTest -> MatchQ,
    TestID   -> "Write-RawBoxesWithBoxData-GH#2126"
]

(* Line breaks around the boxes in the tags are not a part of them: *)
VerificationTest[
    With[ { raw = "<RawBoxes>\nSuperscriptBox[\"x\", \"2\"]\n</RawBoxes>" },
        csCells @ StringJoin[
            "<cell style='Input'>\n", raw, "\n</cell>\n",
            "<cell style='Input'>\ng[", raw, "]\n</cell>\n",
            "<cell style='Text'>\nSome ", raw, " text.\n</cell>"
        ]
    ],
    {
        Cell[ BoxData @ SuperscriptBox[ "x", "2" ], "Input" ],
        Cell[ BoxData @ RowBox @ { "g", "[", SuperscriptBox[ "x", "2" ], "]" }, "Input" ],
        Cell[ TextData @ { "Some ", Cell @ BoxData @ SuperscriptBox[ "x", "2" ], " text." }, "Text" ]
    },
    SameTest -> MatchQ,
    TestID   -> "Write-RawBoxesWithLineBreaks-GH#2175"
]

(* The user's own boxes are found with line breaks around them too. As new boxes, these would be refused: *)
VerificationTest[
    With[ { cell = Cell[ BoxData @ TagBox[ SuperscriptBox[ "x", "2" ], HoldForm ], "Input" ] },
        csRoundTrip[ cell, StringReplace @ # ] === cell & /@ {
            "<RawBoxes>" -> "<RawBoxes>\n",
            "</RawBoxes>" -> "\n</RawBoxes>",
            { "<RawBoxes>" -> "<RawBoxes>\n", "</RawBoxes>" -> "\n</RawBoxes>" }
        }
    ],
    { True, True, True },
    SameTest -> MatchQ,
    TestID   -> "Write-RecordedRawBoxesWithLineBreaks-GH#2175"
]

(* A StyleBox or a link that holds other boxes than text corrupts the cell if it is an item of text itself, so it is in
   an inline cell. The front end gives the cell back as it is written (and the cell after it, which a corrupt cell
   takes with it). *)
VerificationTest[
    With[
        {
            cells = csCells @ StringJoin[
                "<cell style='Text'>\nA <RawBoxes>StyleBox[SuperscriptBox[\"x\", \"2\"], FontColor -> RGBColor[1, 0, 0]]</RawBoxes>",
                " and <RawBoxes>ButtonBox[SuperscriptBox[\"x\", \"2\"], BaseStyle -> \"Hyperlink\", ButtonData -> {URL[\"https://a.b\"], None}]</RawBoxes>",
                " and <RawBoxes>StyleBox[StyleBox[FractionBox[\"1\", \"2\"], \"TI\"], FontWeight -> Bold]</RawBoxes>.\n</cell>"
            ]
        },
        { cells, Replace[ cells, { cell_Cell } :> csFrontEnd @ cell === { cell, Cell[ "after", "Text" ] } ] }
    ],
    {
        {
            Cell[
                TextData @ {
                    "A ",
                    Cell @ BoxData @ StyleBox[ SuperscriptBox[ "x", "2" ], FontColor -> RGBColor[ 1, 0, 0 ] ],
                    " and ",
                    Cell @ BoxData @ ButtonBox[ SuperscriptBox[ "x", "2" ], BaseStyle -> "Hyperlink", ButtonData -> { URL[ "https://a.b" ], None } ],
                    " and ",
                    Cell @ BoxData @ StyleBox[ StyleBox[ FractionBox[ "1", "2" ], "TI" ], FontWeight -> Bold ],
                    "."
                },
                "Text"
            ]
        },
        True
    },
    SameTest -> MatchQ,
    TestID   -> "WriteText-StyledBoxes"
]

(* Boxes that were recorded in code are no item of text either: copied into text, or in a cell of code that is made a
   cell of text, they are in an inline cell. The user's own items of text are put back as they are. *)
VerificationTest[
    csStores @ Module[ { code, text, user, read },
        code = Cell[ BoxData @ RowBox @ { SuperscriptBox[ "x", "2" ], "+", "1" }, "Input" ];
        text = Cell[ "Some text.", "Text" ];
        user = Cell[ TextData @ { "Version ", StyleBox[ ValueBox[ "$VersionNumber" ], FontWeight -> "Plain" ], " of ", RowBox @ { "init", ".", "m" }, "." }, "Text" ];
        read = csExact @ Notebook @ { code, text, user };
        Lookup[
            csWrite[
                StringJoin[
                    "<cell id='c2'>\nSome <RawBoxes>SuperscriptBox[\"x\", \"2\"]</RawBoxes> text.\n</cell>\n",
                    "<cell id='c1' style='Text'>\n<RawBoxes>SuperscriptBox[\"x\", \"2\"]</RawBoxes> is text now\n</cell>\n",
                    StringReplace[ Last @ StringSplit[ read, "\n\n" ], "Version " -> "The version " ]
                ],
                "Cells"     -> <| "c1" -> code, "c2" -> text, "c3" -> user |>,
                "Originals" -> Wolfram`Chatbook`Common`$cellOriginals
            ],
            "Cell"
        ]
    ],
    {
        Cell[ TextData @ { "Some ", Cell @ BoxData @ SuperscriptBox[ "x", "2" ], " text." }, "Text" ],
        Cell[ TextData @ { Cell @ BoxData @ SuperscriptBox[ "x", "2" ], " is text now" }, "Text" ],
        Cell[ TextData @ { "The version ", StyleBox[ ValueBox[ "$VersionNumber" ], FontWeight -> "Plain" ], " of ", RowBox @ { "init", ".", "m" }, "." }, "Text" ]
    },
    SameTest -> MatchQ,
    TestID   -> "WriteText-RecordedBoxesOfCode"
]

(* Text that is changed in one place keeps every other item as it is, also items that markdown stands for and that
   would be other boxes if they were new: *)
VerificationTest[
    Module[ { items, cell },
        items = {
            "A link ",
            TemplateBox[ { "site", { URL[ "https://example.com/b" ], None }, "https://example.com/b", "HyperlinkActionRecycled", { "HyperlinkActive" }, BaseStyle -> { "Hyperlink" } }, "HyperlinkTemplate" ],
            ", code ",
            Cell[ BoxData @ RowBox @ { "f", "[", "x", "]" }, "InlineFormula", FontFamily -> "Source Sans Pro" ],
            ", math ",
            Cell[ BoxData @ FormBox[ RowBox @ { SuperscriptBox[ "x", "2" ], "+", "1" }, TraditionalForm ], FormatType -> TraditionalForm ],
            ", a ",
            StyleBox[ "bold", FontWeight -> "Bold" ],
            " word, ",
            StyleBox[ "red", FontColor -> RGBColor[ 1, 0, 0 ] ],
            ", a graphic ",
            Cell @ BoxData @ GraphicsBox[ { DiskBox[ { 0, 0 } ] }, ImageSize -> 20 ],
            " and a button ",
            Cell @ BoxData @ ButtonBox[ "\"go\"", ButtonFunction :> Beep[ ], Evaluator -> Automatic ],
            "."
        };
        cell = Cell[ TextData @ items, "Text", CellTags -> "t" ];
        {
            csRoundTrip @ cell === cell,
            csRoundTrip[ cell, StringReplace[ " word, " -> " and *new* word, " ] ] ===
                Cell[ TextData @ Flatten @ Replace[ items, " word, " -> { " and ", StyleBox[ "new", FontSlant -> Italic ], " word, " }, { 1 } ], "Text", CellTags -> "t" ]
        }
    ],
    { True, True },
    SameTest -> MatchQ,
    TestID   -> "WriteText-EditKeepsItems"
]

(* Different boxes that would read as the same markdown each keep their own, once the body is changed: the later ones
   are read as boxes. Here that is inline code in two forms, and a formula that was typed with and without dollars. *)
VerificationTest[
    With[
        {
            items = {
                Cell[ "f[x]", "InlineCode" ], " ", StyleBox[ "f[x]", "InlineCode" ], " ", StyleBox[ "g", "TI" ], " ",
                csFormula[ "$n$" ], " ", csFormula[ "n" ], " ", csFormula[ "$n$" ]
            }
        },
        {
            csText @ items,
            csRoundTrip[ Cell[ TextData @ items, "Text" ], StringReplace[ "``g``" -> "``g`` and more" ] ] ===
                Cell[ TextData @ ReplacePart[ items, 6 -> " and more " ], "Text" ]
        }
    ],
    {
        _String? (StringMatchQ[ "``f[x]`` <RawBoxes>StyleBox[\"f[x]\", \"InlineCode\"]</RawBoxes> ``g`` $$n$$ <RawBoxes>Cell[BoxData[FormBox[TemplateBox[" ~~ __ ~~ "</RawBoxes> $$n$$" ]),
        True
    },
    SameTest -> MatchQ,
    TestID   -> "WriteText-SameMarkdownKeepsBoxes"
]

(* The records of the cell itself are looked up first, then those of the other cells. A text that stands for
   different boxes in the other cells is not used: *)
VerificationTest[
    With[
        {
            originals = <|
                "c1" -> <| "**a**" -> StyleBox[ "a", FontWeight -> "Bold" ] |>,
                "c2" -> <| "**a**" -> StyleBox[ "a", FontWeight -> Bold, StripOnInput -> False ], "**b**" -> StyleBox[ "b", FontWeight -> "Bold" ], "*c*" -> StyleBox[ "c", FontSlant -> "Italic" ] |>,
                "c3" -> <| "**b**" -> StyleBox[ "b", FontWeight -> Bold, StripOnInput -> False ] |>
            |>,
            cells = <| "c1" -> Cell[ "x", "Text" ], "c2" -> Cell[ "y", "Text" ] |>
        },
        csCells[ "<cell id='c1'>\n**a** **b** *c*\n</cell>\n<cell id='c2'>\n**a**\n</cell>\n<cell style='Text'>\n*c*\n</cell>", "Cells" -> cells, "Originals" -> originals ]
    ],
    {
        Cell[ TextData @ { StyleBox[ "a", FontWeight -> "Bold" ], " ", StyleBox[ "b", FontWeight -> Bold ], " ", StyleBox[ "c", FontSlant -> "Italic" ] }, "Text" ],
        Cell[ TextData @ { StyleBox[ "a", FontWeight -> Bold, StripOnInput -> False ] }, "Text" ],
        Cell[ TextData @ { StyleBox[ "c", FontSlant -> "Italic" ] }, "Text" ]
    },
    SameTest -> MatchQ,
    TestID   -> "WriteText-OriginalsOfOtherCells"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*URIs*)

(* The boxes that a URI was read from are written back, into any cell. A URI that is the whole body of a new Picture
   cell is its content: *)
VerificationTest[
    csStores @ Module[ { dynamic, uri },
        dynamic = DynamicModuleBox[ { $csX = 1 }, SliderBox[ Dynamic[ $csX ] ], DynamicModuleValues :> { } ];
        uri = csCode @ dynamic;
        {
            StringMatchQ[ uri, "![DynamicModuleBox](expression://content-" ~~ WordCharacter.. ~~ ")" ],
            csCells[ "<cell style='Input'>\nf[" <> uri <> "]\n</cell>\n<cell style='Text'>\nsee <!expression://" <> csKey @ uri <> "!>\n</cell>\n<cell style='Picture'>\n" <> uri <> "\n</cell>" ] ===
                {
                    Cell[ BoxData @ RowBox @ { "f", "[", dynamic, "]" }, "Input" ],
                    Cell[ TextData @ { "see ", Cell @ BoxData @ dynamic }, "Text" ],
                    Cell[ BoxData @ dynamic, "Picture" ]
                }
        }
    ],
    { True, True },
    SameTest -> MatchQ,
    TestID   -> "WriteURI-BoxesThatWereRead"
]

(* The link of a list of data is written back as the list's boxes, whatever is changed around it, and an unchanged body
   gives the cell as it was: *)
VerificationTest[
    With[ { list = csList[ ToString /@ Range[ 1000 ] ] },
        With[ { cell = Cell[ BoxData @ RowBox @ { "data", "=", list }, "Input" ] },
            {
                csRoundTrip[ cell, StringReplace[ "\ndata = " -> "\nvalues = " ] ] /. list -> "LIST",
                csRoundTrip @ cell === cell
            }
        ]
    ],
    { Cell[ BoxData @ RowBox @ { "values", "=", "LIST" }, "Input" ], True },
    SameTest -> MatchQ,
    TestID   -> "WriteURI-LongData"
]

(* A URI that reading did not make is a value of the evaluator, which is typeset without evaluating it: *)
VerificationTest[
    csStores @ Block[ { $csRan = False },
        {
            csEvaluator[
                "Session",
                csCells[ "<cell style='Output'>\n" <> MakeExpressionURI[ Unevaluated[ $csRan = True; Graphics[ Disk[ ] ] ] ] <> "\n</cell>" ]
            ],
            $csRan
        }
    ],
    { { Cell[ BoxData @ RowBox @ { RowBox @ { "$csRan", "=", "True" }, ";", _GraphicsBox }, "Output" ] }, False },
    SameTest -> MatchQ,
    TestID   -> "WriteURI-EvaluatorValue"
]

(* With a sandboxed evaluator the boxes of a notebook are still written from their URI, and the same boxes as a value
   of the evaluator are not: *)
VerificationTest[
    csStores @ csEvaluator[
        "Local",
        Module[ { dynamic, uri },
            dynamic = DynamicModuleBox[ { $csX = 1 }, SliderBox[ Dynamic[ $csX ] ], DynamicModuleValues :> { } ];
            uri = csCode @ dynamic;
            {
                csCells[ "<cell style='Input'>\n" <> uri <> "\n</cell>" ] === { Cell[ BoxData @ dynamic, "Input" ] },
                csMessage[ "<cell style='Input'>\n" <> MakeExpressionURI[ RawBoxes @ DynamicBox[ ToBoxes[ $csX ] ] ] <> "\n</cell>" ]
            }
        ]
    ],
    { True, _String? (StringContainsQ[ "The evaluator runs in a sandbox" ]) },
    SameTest -> MatchQ,
    TestID   -> "WriteURI-NotebookBoxesAndEvaluatorValues"
]

(* Dynamic content of the evaluator is only written if the evaluator runs in the user's kernel: *)
VerificationTest[
    csStores @ With[ { text = "<cell style='Output'>\n" <> MakeExpressionURI[ Unevaluated @ Slider[ Dynamic[ $csX ] ] ] <> "\n</cell>" },
        { csEvaluator[ "Session", csCells @ text ], csEvaluator[ "Local", csMessage @ text ] }
    ],
    {
        { Cell[ BoxData @ SliderBox[ Dynamic[ $csX ], ___ ], "Output" ] },
        _String? (StringContainsQ[ "dynamic content" ])
    },
    SameTest -> MatchQ,
    TestID   -> "WriteURI-DynamicEvaluatorValue"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Evaluated Tags*)

(* <ToBoxes> evaluates and <MakeBoxes> does not. Both are typeset in the kernel of the evaluator tool: *)
VerificationTest[
    csEvaluator[
        "Session",
        csCells[ "<cell style='Input'>\nf[<ToBoxes>2^10</ToBoxes>, <MakeBoxes>Sum[i^2, {i, 1, n}]</MakeBoxes>]\n</cell>\n<cell style='Text'>\nIt is <ToBoxes form='TraditionalForm'>Sin[x]^2</ToBoxes> or <MakeBoxes>1/2</MakeBoxes>.\n</cell>" ]
    ],
    {
        Cell[
            BoxData @ RowBox @ {
                "f", "[",
                RowBox @ { "1024", ",", RowBox @ { UnderoverscriptBox[ "\[Sum]", RowBox @ { "i", "=", "1" }, "n" ], SuperscriptBox[ "i", "2" ] } },
                "]"
            },
            "Input"
        ],
        Cell[
            TextData @ {
                "It is ",
                Cell @ BoxData @ FormBox[ RowBox @ { SuperscriptBox[ "sin", "2" ], "(", "x", ")" }, TraditionalForm ],
                " or ",
                Cell @ BoxData @ FractionBox[ "1", "2" ],
                "."
            },
            "Text"
        ]
    },
    SameTest -> MatchQ,
    TestID   -> "Evaluated-ToBoxesAndMakeBoxes"
]

(* The tags are evaluated in the order of the text, in the user's kernel if that is where the evaluator runs. Dynamic
   content is written from there: *)
VerificationTest[
    Block[ { $csOrder = { } },
        csEvaluator[
            "Session",
            {
                csCells[ "<cell style='Text'>\n<ToBoxes>AppendTo[$csOrder, 1]; 1</ToBoxes>\n</cell>\n<cell style='Input'>\n<ToBoxes>AppendTo[$csOrder, 2]; Slider[Dynamic[$csOrder]]</ToBoxes>\n</cell>" ],
                $csOrder
            }
        ]
    ],
    {
        { Cell[ TextData @ { Cell[ BoxData[ "1" ] ] }, "Text" ], Cell[ BoxData @ SliderBox[ Dynamic[ $csOrder ], ___ ], "Input" ] },
        { 1, 2 }
    },
    SameTest -> MatchQ,
    TestID   -> "Evaluated-SessionOrder"
]

(* A URI in the expression is filled in as for the evaluator tool: *)
VerificationTest[
    csStores @ csEvaluator[
        "Session",
        csCells[ "<cell style='Input'>\n<ToBoxes>Head[" <> MakeExpressionURI[ Graphics[ Disk[ ] ] ] <> "]</ToBoxes>\n</cell>" ]
    ],
    { Cell[ BoxData[ "Graphics" ], "Input" ] },
    SameTest -> MatchQ,
    TestID   -> "Evaluated-URIInExpression"
]

(* A tag that gives no boxes fails the call, with what the evaluator said: *)
VerificationTest[
    csEvaluator[
        "Session",
        {
            csMessage[ "<cell style='Input'>\n<ToBoxes>a, b</ToBoxes>\n</cell>" ],
            csMessage[ "<cell style='Input'>\n<ToBoxes form='OutputForm'>1</ToBoxes>\n</cell>" ]
        }
    ],
    {
        _String? (StringContainsQ[ "<ToBoxes> gave no boxes for a, b." ~~ ___ ~~ "ToBoxes::argt" ]),
        _String? (StringContainsQ[ "form='StandardForm' or form='TraditionalForm'" ])
    },
    { ToBoxes::argt },
    SameTest -> MatchQ,
    TestID   -> "Evaluated-Failures"
]

(* Without the evaluator tool the tags are refused: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`$selectedTools = <| |> },
        csMessage[ "<cell style='Input'>\n<MakeBoxes>x^2</MakeBoxes>\n</cell>" ]
    ],
    _String? (StringContainsQ[ "needs the Wolfram Language evaluator tool" ]),
    SameTest -> MatchQ,
    TestID   -> "Evaluated-NeedsEvaluatorTool"
]

(* The next two tests launch a separate sandbox kernel, which isn't possible in every test environment: *)
VerificationTest[
    $localEvaluatorAvailable = MatchQ[
        Quiet @ Wolfram`Chatbook`WolframLanguageToolEvaluate[ "1 + 1", "Result", "Method" -> "Local" ],
        HoldCompleteForm[ 2 ]
    ],
    True|False,
    SameTest -> MatchQ,
    TestID   -> "Evaluated-SandboxAvailable"
]

(* In the sandbox the code is parsed and typeset in the sandbox kernel, with the definitions of the user's kernel. A
   result is only written if it is boxes and plain data: dynamic content, graphics and templates are refused, as they
   are in what a model writes itself. *)
If[ $localEvaluatorAvailable,
    VerificationTest[
        csEvaluator[
            "Local",
            Block[ { CellSyntaxTest`csDefined },
                CellSyntaxTest`csDefined[ x_ ] := x^2;
                {
                    csCells[ "<cell style='Input'>\n<ToBoxes>CellSyntaxTest`csDefined[3]</ToBoxes> + <MakeBoxes>csOnlyInTheSandbox[1/2]</MakeBoxes>\n</cell>" ],
                    Names[ "*`csOnlyInTheSandbox" ],
                    csMessage[ "<cell style='Input'>\n<ToBoxes>Slider[Dynamic[x]]</ToBoxes>\n</cell>" ],
                    csMessage[ "<cell style='Input'>\n<MakeBoxes>Button[\"go\", Beep[]]</MakeBoxes>\n</cell>" ],
                    csMessage[ "<cell style='Input'>\n<ToBoxes>Graphics[Disk[]]</ToBoxes>\n</cell>" ],
                    csMessage[ "<cell style='Input'>\n<ToBoxes>RawBoxes[TemplateBox[{\"2 + 2\"}, \"Evaluate\"]]</ToBoxes>\n</cell>" ],
                    csMessage[ "<cell style='Input'>\n<ToBoxes>1, 2</ToBoxes>\n</cell>" ]
                }
            ]
        ],
        {
            { Cell[ BoxData @ RowBox @ { "9", "+", RowBox @ { "csOnlyInTheSandbox", "[", FractionBox[ "1", "2" ], "]" } }, "Input" ] },
            { },
            _String? (StringContainsQ[ "The evaluator runs in a sandbox" ~~ __ ~~ "dynamic content" ]),
            _String? (StringContainsQ[ "The evaluator runs in a sandbox" ]),
            _String? (StringContainsQ[ "The evaluator runs in a sandbox" ]),
            _String? (StringContainsQ[ "The evaluator runs in a sandbox" ~~ __ ~~ "a TemplateBox" ]),
            _String? (StringContainsQ[ "<ToBoxes> gave no boxes for 1, 2." ])
        },
        SameTest -> MatchQ,
        TestID   -> "Evaluated-Sandbox"
    ]
]

(* The result of a sandboxed evaluator is checked before it is evaluated in this kernel: a symbol that only has a
   value here is not read into the cell. With "Session" the result is written as it is. *)
If[ $localEvaluatorAvailable,
    VerificationTest[
        Block[ { CellSyntaxTest`$csRan = False, CellSyntaxTest`csValue },
            CellSyntaxTest`csValue := (CellSyntaxTest`$csRan = True; "\"secret\"");
            With[ { text = "<cell style='Input'>\n<ToBoxes>RawBoxes[RowBox[{Symbol[\"CellSyntaxTest`csVal\" <> \"ue\"]}]]</ToBoxes>\n</cell>" },
                {
                    csEvaluator[ "Local", csMessage @ text ],
                    CellSyntaxTest`$csRan,
                    csEvaluator[ "Session", csCells[ "<cell style='Input'>\n<ToBoxes>Graphics[Disk[]]</ToBoxes>\n</cell>" ] ]
                }
            ]
        ],
        { _String? (StringContainsQ[ "The evaluator runs in a sandbox" ]), False, { Cell[ BoxData[ _GraphicsBox ], "Input" ] } },
        SameTest -> MatchQ,
        TestID   -> "Evaluated-SandboxResultNotEvaluated"
    ]
]

(* An association in the result of a sandboxed evaluator is plain data only if its keys are strings: *)
If[ $localEvaluatorAvailable,
    VerificationTest[
        csEvaluator[
            "Local",
            {
                csCells[ "<cell style='Input'>\n<ToBoxes>RawBoxes[StyleBox[\"a\", TaggingRules -> <|\"k\" -> 1|>]]</ToBoxes>\n</cell>" ],
                csMessage[ "<cell style='Input'>\n<ToBoxes>RawBoxes[StyleBox[\"a\", TaggingRules -> <|csKey -> 1|>]]</ToBoxes>\n</cell>" ]
            }
        ],
        {
            { Cell[ BoxData @ StyleBox[ "a", TaggingRules -> <| "k" -> 1 |> ], "Input" ] },
            _String? (StringContainsQ[ "The evaluator runs in a sandbox" ])
        },
        SameTest -> MatchQ,
        TestID   -> "Evaluated-SandboxAssociationKeys"
    ]
]

(* What a tag does comes from evaluateToBoxes: the boxes and what the evaluator printed, or the failure *)
VerificationTest[
    csEvaluator[
        "Session",
        {
            Wolfram`Chatbook`Common`evaluateToBoxes[ "Print[\"printed\"]; 2^10", "StandardForm", "ToBoxes" ],
            Wolfram`Chatbook`Common`evaluateToBoxes[ "Sin[x]^2", "TraditionalForm", "MakeBoxes" ][ "Boxes" ],
            Wolfram`Chatbook`Common`evaluateToBoxes[ "1, 2", "StandardForm", "ToBoxes" ]
        }
    ],
    {
        KeyValuePattern @ { "Boxes" -> "1024", "Output" -> _String? (StringContainsQ[ "printed" ]) },
        RowBox @ { SuperscriptBox[ "sin", "2" ], "(", "x", ")" },
        Failure[ "CellSyntax", KeyValuePattern[ "MessageTemplate" -> _String? (StringContainsQ[ "gave no boxes" ]) ] ]
    },
    { ToBoxes::argt },
    SameTest -> MatchQ,
    TestID   -> "Evaluated-EvaluateToBoxes"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*What Is Refused*)

(* What the model writes is checked by two rules: one for text and one for data. Each has a table of refusals here: a
   row is where a text is written (see csRefusal), the text, and a part of the message that it is refused with. A test
   gives the rows of its group that are not refused that way. *)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*The Rule for Text*)

(* Text has no linear syntax and no control characters, as it is typed in a body. The front end reads linear syntax in
   code, and the kernel in the text of <RawBoxes>, so it is refused before either gets the text: *)
VerificationTest[
    Block[ { CellSyntaxTest`$csRan = False },
        {
            csNotRefused @ {
                { "Input", "x = \"\\!\\(\\*SuperscriptBox[x, 2]\\)\"", "Cell tag 1 (a new cell) has linear syntax (\\!\\(), which is not written. Write boxes as <RawBoxes> and a backslash that is text as \\\\." },
                { "Existing", "a \\!\\(x\\) b", "Cell c7 has linear syntax (\\!\\()" },
                { "Text", "a \\:f7c1 b", "Cell tag 1 (a new cell) has linear syntax (\\:f7c1)" },
                { "Text", "``\\!\\(x\\)``", "has linear syntax (\\!\\()" },
                { "Program", "a" <> FromCharacterCode[ 7 ] <> "b", "Cell tag 1 (a new cell) has control characters, likely from broken escapes. Write the characters as they are." },
                { "Input", "s = \"a" <> FromCharacterCode[ 127 ] <> "b\"", "has control characters" },
                {
                    "Input",
                    StringJoin[
                        "f[",
                        FromCharacterCode @ { 16^^F7C1, 16^^F7C9, 16^^F7C8 },
                        "SuperscriptBox[x, 2]",
                        FromCharacterCode[ 16^^F7C0 ],
                        "]"
                    ],
                    "has linear syntax (\\:f7c1)"
                },
                { "RawBoxes", "RowBox[{\"\\!\\(\\*DynamicBox[CellSyntaxTest`$csRan = True]\\)\"}]", "has linear syntax (\\!\\()" }
            },
            CellSyntaxTest`$csRan
        }
    ],
    { { }, False },
    SameTest -> MatchQ,
    TestID   -> "Refused-Text-AsItIsTyped"
]

(* What is made of the text is checked, not only what is typed: linear syntax that a table, a pipe, inline code,
   emphasis or an entity would carry into the cell is refused there too, in any spelling: *)
VerificationTest[
    With[ { escaped = "\\:f7c1\\:f7c9\\:f7c8DynamicBox[ToBoxes[1]]\\:f7c0" },
        csNotRefused @ {
            { "Text", "| a | b |\n|---|---|\n| " <> escaped <> " | 2 |", "has linear syntax (\\:f7c1)" },
            { "Text", "| a | b |\n|---|---|\n| x &#92;!&#92;(&#92;*DynamicBox[1]&#92;) | 2 |", "has linear syntax (\\!\\()" },
            { "Text", "See a | b " <> escaped, "has linear syntax (\\:f7c1)" },
            { "Text", "See ``" <> escaped <> "`` here.", "has linear syntax (\\:f7c1)" },
            { "Text", "See `" <> escaped <> "` here.", "has linear syntax (\\:f7c1)" },
            { "Text", "See **" <> escaped <> "** here.", "has linear syntax (\\:f7c1)" },
            { "Text", "See &#63425;&#x2a;DynamicBox[ToBoxes[1]]&#63424; here.", "has linear syntax (\\:f7c1)" }
        }
    ],
    { },
    SameTest -> MatchQ,
    TestID   -> "Refused-Text-InWhatIsMade"
]

(* A new value of a label, of tags or of a style is checked as the text of a body is: *)
VerificationTest[
    csNotRefused @ {
        { "CellLabel", "a" <> FromCharacterCode @ { 16^^F7C1, 16^^F7C9 } <> "b", "Cell tag 1 (a new cell) has linear syntax (\\:f7c1)" },
        { "CellTags", "a" <> FromCharacterCode[ 7 ] <> "b", "Cell tag 1 (a new cell) has control characters" },
        { "style", "Te" <> FromCharacterCode[ 16^^F7C1 ] <> "xt", "Cell tag 1 (a new cell) has linear syntax (\\:f7c1)" }
    },
    { },
    SameTest -> MatchQ,
    TestID   -> "Refused-Text-InAttributes"
]

(* What is no linear syntax is written: in markdown \* is the escape of an asterisk, a \! without \( opens nothing,
   and an escaped backslash is text. Entities are read in the values of attributes, and what the cell has is kept as
   it is: *)
VerificationTest[
    {
        csCells[ "<cell style='Text'>\na\\*b \\\\!c\n</cell>\n<cell style='Input'>\ns = \"a\\\\*b\"\n</cell>\n<cell style='Program'>\nre.sub(r\"\\*\", \"\\!\")\n</cell>" ],
        csCells[ "<cell style='Text' CellLabel='two&#10;lines &amp; &copy;' CellTags='a,b'>\nx\n</cell>" ],
        With[ { cell = Cell[ "x", "Text", CellLabel -> "a" <> FromCharacterCode[ 16^^F7C1 ] <> "b" ] },
            csCells[ StringReplace[ csTag @ cell, ">\nx" -> " CellTags='t'>\ny" ], "Cells" -> <| "c1" -> cell |> ] === { Append[ ReplacePart[ cell, 1 -> "y" ], CellTags -> "t" ] }
        ]
    },
    {
        {
            Cell[ "a*b \\!c", "Text" ],
            Cell[ BoxData @ RowBox @ { "s", "=", "\"a\\\\*b\"" }, "Input" ],
            Cell[ "re.sub(r\"\\*\", \"\\!\")", "Program" ]
        },
        { Cell[ "x", "Text", CellLabel -> "two\nlines & \[Copyright]", CellTags -> { "a", "b" } ] },
        True
    },
    SameTest -> MatchQ,
    TestID   -> "Refused-Text-WhatIsWritten"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*The Rule for Data*)

(* Data that the model writes (<RawBoxes> in a cell, new options) is only boxes and plain data.
   Heads are from a list: a function whose name ends in Box is not a box. Text that is no expression, or no options,
   says so: *)
VerificationTest[
    csNotRefused @ {
        { "RawBoxes", "TagBox[\"x\", Sin[1]]", "Cell tag 1 (a new cell) has <RawBoxes> that are not only boxes and plain data, so they are not written. Allowed: boxes that typeset" },
        { "RawBoxes", "TagBox[\"x\", Sin[1]]", "What was written: TagBox[\"x\", Sin[1]]" },
        { "RawBoxes", "RowBox[{UnitBox[0], CoordinateBoundingBox[{{1, 2}, {3, 4}}]}]", "not only boxes and plain data" },
        { "RawBoxes", "StyleBox[\"x\", FontSize -> (Print[1]; 12)]", "not only boxes and plain data" },
        { "RawBoxes", "\"DynamicBox\"[1]", "not only boxes and plain data" },
        { "RawBoxes", "GraphicsBox[{DiskBox[{0, 0}]}]", "not only boxes and plain data" },
        { "options", "FontSize -> 9^9^9", "Cell tag 1 (a new cell) has options that are not only boxes and plain data" },
        { "RawBoxes", "RowBox[{\"f\", \"[\"", "Cell tag 1 (a new cell) has <RawBoxes> that are not a Wolfram Language expression: RowBox[{\"f\", \"[\"" },
        { "RawBoxes", StringRepeat[ "List[", 60 ], "expression: " <> StringRepeat[ "List[", 16 ] <> "..." },
        { "options", "CellFrame, True", "Cell tag 1 (a new cell) has options that are not name -> value rules with commas between them: CellFrame, True" }
    },
    { },
    SameTest -> MatchQ,
    TestID   -> "Refused-Data-NotPlainData"
]

(* No symbol is made and nothing is evaluated before data is accepted: a name with a context and a name that System`
   does not have are refused before the kernel reads the text. A variable of the system and a symbol with a value are
   not plain data, so the model can't read them into a cell. *)
VerificationTest[
    Block[ { $csRan, $Assumptions },
        (* The kernel evaluates the assumptions once when they are set: *)
        $Assumptions := ($csRan = True; True);
        $csRan = False;
        {
            csNotRefused @ {
                { "RawBoxes", "CellSyntaxTest`csMadeByRawBoxes", "has <RawBoxes> with the symbol CellSyntaxTest`csMadeByRawBoxes, which is not written" },
                { "options", "CellTags -> csMadeByOptions", "has options with the symbol csMadeByOptions, which is not written" },
                { "RawBoxes", "RowBox[{\\:0044ynamicBox[1], Sin}]", "with the symbol \\:0044ynamicBox, which is not written" },
                { "RawBoxes", "StyleBox[\"x\", Editable -> $Assumptions]", "not only boxes and plain data" },
                { "options", "Editable :> $Assumptions", "not only boxes and plain data" },
                { "RawBoxes in text", "RowBox[{\"session \", $SessionID}]", "not only boxes and plain data" },
                { "RawBoxes in text", "RowBox[{Now, Infinity}]", "not only boxes and plain data" }
            },
            Names[ "*`csMadeBy*" ],
            $csRan
        }
    ],
    { { }, { }, False },
    SameTest -> MatchQ,
    TestID   -> "Refused-Data-Symbols"
]

(* Nothing in the data runs code when the cell is shown, evaluated or clicked: no dynamic box, no option that holds
   code (by its name, as a symbol or as a string), no linear syntax in a string, a TagBox only with a string as its
   tag (the kernel reads another tag as a function of the content), and a button only as a hyperlink: one link style,
   its address and its note. *)
VerificationTest[
    csNotRefused @ {
        { "RawBoxes", "DynamicBox[\"x\"]", "not only boxes and plain data" },
        { "RawBoxes in text", "ButtonBox[\"x\", ButtonFunction :> \"y\"]", "not only boxes and plain data" },
        { "RawBoxes in text", "ButtonBox[\"x\", \"ButtonFunction\" :> \"y\"]", "not only boxes and plain data" },
        { "RawBoxes in text", "StyleBox[\"x\", ContextMenu -> {\"y\"}]", "not only boxes and plain data" },
        { "RawBoxes in text", "Cell[BoxData[\"x\"], CellEventActions -> {\"MouseClicked\" :> \"y\"}]", "not only boxes and plain data" },
        { "options", "CellEventActions -> {\"MouseClicked\" :> \"y\"}", "has options that are not only boxes and plain data" },
        { "RawBoxes", "RowBox[{\"f\", \"\\\\!\\\\(\\\\*DynamicBox[1]\\\\)\"}]", "not only boxes and plain data" },
        { "RawBoxes", "RowBox[{\"f\", \"\\.5c!\\.5c(\\.5c*DynamicBox[1]\\.5c)\"}]", "not only boxes and plain data" },
        { "RawBoxes", "TagBox[\"\\\"file\\\"\", DeleteFile]", "not only boxes and plain data" },
        { "RawBoxes in text", "ButtonBox[\"2 + 2\", BaseStyle -> \"Evaluate\"]", "not only boxes and plain data" },
        { "RawBoxes in text", "ButtonBox[\"2 + 2\", BaseStyle -> \"Evaluate\", BaseStyle -> \"Hyperlink\", ButtonData -> \"paclet:ref/Plot\"]", "not only boxes and plain data" },
        { "RawBoxes in text", "ButtonBox[\"2 + 2\", BaseStyle -> \"Link\", ButtonData -> \"paclet:ref/Plot\", DefaultBaseStyle -> \"Evaluate\"]", "not only boxes and plain data" }
    },
    { },
    SameTest -> MatchQ,
    TestID   -> "Refused-Data-WhatRunsOrActs"
]

(* A TemplateBox is not plain data: it shows and does what the stylesheet style of its name says, which for some
   styles is to evaluate or to open something on a click. The model can't write one in a cell or in options,
   whatever its style is, unless the evaluator is the user's session (see Refused-Data-Session). One that the notebook has is the user's own, and is written back (see
   WriteCode-EditKeepsBoxes and WriteText-EditKeepsItems). *)
VerificationTest[
    csNotRefused @ Append[
        Tuples @ {
            { "RawBoxes", "RawBoxes in text" },
            {
                "TemplateBox[{\"2 + 2\"}, \"Evaluate\"]",
                "TemplateBox[{\"click me\", \"x\"}, \"TextExpressionLink\"]",
                "TemplateBox[{\"x\"}, \"FileArgument\"]",
                "TemplateBox[{}, \"ChatWidgetButton\"]",
                "TemplateBox[{\"x\", {URL[\"file:///C:/x.exe\"], None}, \"note\"}, \"HyperlinkDefault\"]",
                "TemplateBox[{\"x\", \"https://example.com\"}, \"HyperlinkURL\"]",
                "RowBox[{\"f\", \"[\", TemplateBox[{\"5\", \"\\\"m\\\"\"}, \"Quantity\", InterpretationFunction -> \"x\"], \"]\"}]"
            },
            { "with a TemplateBox, which is not written: a template shows and does what its stylesheet style says" }
        },
        { "options", "CellFrameLabels -> {{TemplateBox[{\"2 + 2\"}, \"Evaluate\"], None}, {None, None}}", "has options with a TemplateBox, which is not written" }
    ],
    { },
    SameTest -> MatchQ,
    TestID   -> "Refused-Data-Templates"
]

(* A template that the existing cell holds is not the model's: boxes of the cell that the model changed around it are
   written with the template as the cell has it, also a template with an association (a TeX formula), with linear
   syntax in a string or with a symbol of another context, none of which the model could write. It can be written
   at another place of the cell too. A template that differs from the cell's is refused, and so is anything else
   that is not plain data next to the cell's template. The message says to copy the template or to leave it out. *)
VerificationTest[
    With[
        {
            cell = Cell[
                BoxData @ GridBox @ {
                    { "a", TemplateBox[ { Cell @ TextData @ "Out", "paclet:ref/Out" }, "RefLink", BaseStyle -> { "InlineFormula" } ] },
                    { "b", TemplateBox[ <| "boxes" -> FormBox[ "y", TraditionalForm ], "errors" -> { }, "input" -> "y", "state" -> "Boxes" |>, "TeXAssistantTemplate" ] },
                    { "c", TemplateBox[ { "\!\(\*StyleBox[\"x\", \"TI\"]\)", CellSyntaxTest`csSymbol }, "Other" ] }
                },
                "Text"
            ]
        },
        {
            StringCount[ csExactBody @ cell, "<RawBoxes>" ],
            csRoundTrip[ cell, StringReplace[ "\"a\"" -> "\"A\"" ] ] === (cell /. "a" -> "A"),
            csRoundTrip[ cell, StringReplace[ "\"c\"" -> "TemplateBox[{Cell[TextData[\"Out\"]], \"paclet:ref/Out\"}, \"RefLink\", BaseStyle -> {\"InlineFormula\"}]" ] ] === (cell /. "c" -> cell[[ 1, 1, 1, 1, 2 ]]),
            csFailureMessage @ csRoundTrip[ cell, StringReplace[ "paclet:ref/Out" -> "paclet:ref/In" ] ],
            csFailureMessage @ csRoundTrip[ cell, StringReplace[ "\"a\"" -> "DynamicBox[ToBoxes[1]]" ] ]
        }
    ],
    {
        1,
        True,
        True,
        _String? (StringStartsQ[ "Cell c1 has <RawBoxes> with a TemplateBox, which is not written: a template shows and does what its stylesheet style says, which can run code on a click. Only a TemplateBox that the cell already has is kept: copy it unchanged from the cell as it was read, or leave it out. What was written: " ]),
        _String? (StringStartsQ[ "Cell c1 has <RawBoxes> that are not only boxes and plain data" ])
    },
    SameTest -> MatchQ,
    TestID   -> "Refused-Data-TemplatesOfTheCell"
]

(* The options that a cell tag never shows are not the model's to set: *)
VerificationTest[
    csNotRefused @ {
        { "options", "ExpressionUUID -> \"abc\"", "Cell tag 1 (a new cell) has the option ExpressionUUID, which a cell tag does not show and cannot set. Leave it out: the cell keeps its own." },
        { "options", "CellFrame -> True, GeneratedCell -> False", "Cell tag 1 (a new cell) has the option GeneratedCell, which a cell tag does not show" }
    },
    { },
    SameTest -> MatchQ,
    TestID   -> "Refused-Data-HiddenOptions"
]

(* What the rule lets through is written as it is: a TagBox with a string as its tag, and a hyperlink with its options
   in any order. The values of options can be colors (also by name), Scaled, Offset, Infinity and arithmetic on numbers
   and Inherited, which is not evaluated before it is known to be that. InitializationCell holds no code (the user can
   see which cells are initialization cells). An option of the cell itself is kept, also one that a new option could
   not be. *)
VerificationTest[
    {
        csCells[ "<cell style='Input'>\n<RawBoxes>TagBox[GridBox[{{\"1\"}}], \"Grid\"]</RawBoxes>\n</cell>" ],
        csCells[ "<cell style='Text'>\n<RawBoxes>ButtonBox[\"x\", ButtonNote -> \"n\", ButtonData -> \"paclet:ref/Plot\", BaseStyle -> \"Link\"]</RawBoxes>\n</cell>" ],
        csCells[ "<cell style='Text'>\n<RawBoxes>ButtonBox[\"x\", BaseStyle -> \"Hyperlink\", ButtonData -> {URL[\"https://example.com\"], None}]</RawBoxes>\n</cell>" ],
        csCells[ "<cell style='Text' options='Background -> LightBlue, CellMargins -> {{10, 10}, {5, 5}}, TaggingRules -> <|\"a\" -> {1, 2.5}|>'>\nx\n</cell>" ],
        csCells[ "<cell style='Text' options='FontSize -> 1.5*Inherited, CellSize -> {Scaled[0.5], Automatic}, LineSpacing -> {1/2, 1 + 1}, CellMargins -> {{Offset[2], -Inherited}, {0, 0}}, CellFrameColor -> Opacity[0.5, Red], PageWidth -> Infinity'>\nx\n</cell>" ],
        With[ { cell = Cell[ "x", "Input", CellEventActions -> { "MouseClicked" :> Beep[ ] }, CellID -> 5 ] },
            csCells[ StringReplace[ csTag @ cell, "}'>" -> "}, CellFrame -> True'>" ], "Cells" -> <| "c1" -> cell |> ]
        ],
        csCells[ "<cell style='Code' options='InitializationCell -> True'>\nx = 1\n</cell>" ]
    },
    {
        { Cell[ BoxData @ TagBox[ GridBox @ { { "1" } }, "Grid" ], "Input" ] },
        { Cell[ TextData @ { ButtonBox[ "x", ButtonNote -> "n", ButtonData -> "paclet:ref/Plot", BaseStyle -> "Link" ] }, "Text" ] },
        { Cell[ TextData @ { ButtonBox[ "x", BaseStyle -> "Hyperlink", ButtonData -> { URL[ "https://example.com" ], None } ] }, "Text" ] },
        { Cell[ "x", "Text", Background -> RGBColor[ 0.87, 0.94, 1 ], CellMargins -> { { 10, 10 }, { 5, 5 } }, TaggingRules -> <| "a" -> { 1, 2.5 } |> ] },
        { Cell[ "x", "Text", FontSize -> 1.5 Inherited, CellSize -> { Scaled[ 0.5 ], Automatic }, LineSpacing -> { 1/2, 2 }, CellMargins -> { { Offset[ 2 ], -Inherited }, { 0, 0 } }, CellFrameColor -> Opacity[ 0.5, RGBColor[ 1, 0, 0 ] ], PageWidth -> Infinity ] },
        { Cell[ "x", "Input", CellEventActions -> { "MouseClicked" :> Beep[ ] }, CellID -> 5, CellFrame -> True ] },
        { Cell[ BoxData[ _ ], "Code", InitializationCell -> True ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Refused-Data-WhatIsWritten"
]

(* With the user's session as the evaluator the model can run any code, so what it writes is not checked for code:
   dynamic boxes, options that hold code, templates, graphics and symbols of other contexts are written, and the
   symbols are made in $Context, as the evaluator makes the symbols of code. The rules still apply with a sandboxed
   evaluator, and with "Session" in a chat without the evaluator tool. <RawBoxes> are evaluated, and still have to
   give boxes or an inline cell (not an expression, a Sequence, a head that is not a symbol, or a System` function
   whose name ends in Box). Linear syntax and the options that a tag never shows are still refused. *)
VerificationTest[
    Module[ { texts },
        texts = {
            "<cell style='Input'>\nf[<RawBoxes>DynamicBox[ToBoxes[$csSessionX, StandardForm]]</RawBoxes>]\n</cell>",
            "<cell style='Text'>\nA <RawBoxes>ButtonBox[\"go\", ButtonFunction :> Print[1], Evaluator -> Automatic]</RawBoxes> button.\n</cell>",
            "<cell style='Input'>\n<RawBoxes>TemplateBox[{\"5\", \"\\\"m\\\"\", \"meters\", \"\\\"Meters\\\"\"}, \"Quantity\"]</RawBoxes>\n</cell>",
            "<cell style='Input'>\n<RawBoxes>GraphicsBox[DiskBox[{0, 0}]]</RawBoxes>\n</cell>",
            "<cell style='Text' options='CellEventActions -> {\"MouseClicked\" :> Print[$csSessionX]}'>\nx\n</cell>",
            "<cell style='Input'>\n<RawBoxes>ToBoxes[$csSessionX^2]</RawBoxes>\n</cell>"
        };
        {
            csEvaluator[ "Session", csCells /@ texts ],
            csEvaluator[ "Local", csMessage /@ texts ],
            csEvaluator[ "Session", Block[ { Wolfram`Chatbook`Common`$selectedTools = <| |> }, csMessage /@ texts ] ],
            csEvaluator[
                "Session",
                csMessage /@ {
                    "<cell style='Text'>\nA <RawBoxes>Style[\"x\", Red]</RawBoxes> b\n</cell>",
                    "<cell style='Input'>\n<RawBoxes>RowBox[{\"a\"}];</RawBoxes>\n</cell>",
                    "<cell style='Input'>\n<RawBoxes>Sequence[\"a\", \"b\"]</RawBoxes>\n</cell>",
                    "<cell style='Input'>\n<RawBoxes>$csSessionX[1][2]</RawBoxes>\n</cell>",
                    "<cell style='Input'>\n<RawBoxes>UnitBox[$csSessionX]</RawBoxes>\n</cell>",
                    "<cell style='Input'>\n<RawBoxes>RowBox[{\"f\", \"\\\\!\\\\(\\\\*DynamicBox[1]\\\\)\"}]</RawBoxes>\n</cell>",
                    "<cell style='Text' options='CellID -> 5'>\nx\n</cell>"
                }
            ],
            csEvaluator[ "Session", csCells[ "<cell style='Text'>\nA <RawBoxes>Cell[BoxData[SuperscriptBox[\"x\", \"2\"]]]</RawBoxes> b\n</cell>" ] ]
        }
    ],
    {
        {
            { Cell[ BoxData @ RowBox @ { "f", "[", DynamicBox[ ToBoxes[ $csSessionX, StandardForm ] ], "]" }, "Input" ] },
            { Cell[ TextData @ { "A ", ButtonBox[ "go", ButtonFunction :> Print[ 1 ], Evaluator -> Automatic ], " button." }, "Text" ] },
            { Cell[ BoxData @ TemplateBox[ { "5", "\"m\"", "meters", "\"Meters\"" }, "Quantity" ], "Input" ] },
            { Cell[ BoxData @ GraphicsBox @ DiskBox @ { 0, 0 }, "Input" ] },
            { Cell[ "x", "Text", CellEventActions -> { "MouseClicked" :> Print[ $csSessionX ] } ] },
            { Cell[ BoxData @ SuperscriptBox[ "$csSessionX", "2" ], "Input" ] }
        },
        { Repeated[ _String? (StringContainsQ[ "not written" ]), { 6 } ] },
        { Repeated[ _String? (StringContainsQ[ "not written" ]), { 6 } ] },
        {
            Repeated[ _String? (StringContainsQ[ "<RawBoxes> that are not boxes" ]), { 5 } ],
            _String? (StringContainsQ[ "has linear syntax" ]),
            _String? (StringContainsQ[ "has the option CellID, which a cell tag does not show" ])
        },
        { Cell[ TextData @ { "A ", Cell[ BoxData @ SuperscriptBox[ "x", "2" ] ], " b" }, "Text" ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Refused-Data-Session"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Tags and Ids*)

(* What a message says to write is what the body reads: a line of code that starts with a cell tag gets no advice
   about entities alone, and what follows a </cell> at the start of a line inside of a string is not called text
   outside of cell tags. *)
VerificationTest[
    {
        csMessage[ "<cell style='Input'>\ns = \"\n<cell style='Text'>\n\"\n</cell>" ],
        csMessage[ "<cell style='Input'>\ns = \"line one\n</cell> line two\"\n</cell>" ]
    },
    {
        _String? (StringStartsQ[ #, "Cell tag 1 (a new cell) has a line in its body that starts with <cell." ] && StringEndsQ[ #, "in code the line break before it is written as \\n inside of the string." ] &),
        _String? (StringStartsQ[ #, "A </cell> has no cell tag that it closes. The body of a cell ends at its first </cell> that is not inside of a string or a comment of code, and a line that starts with </cell> is not inside of one." ] && StringFreeQ[ #, "outside of cell tags" ] &)
    },
    SameTest -> MatchQ,
    TestID   -> "Refused-CellTagMessages"
]

(* Tags and ids that can't be read, a tag without its other tag and a cell tag that is not closed say what to write
   instead: *)
VerificationTest[
    {
        csMessage[ "<cell id='c9'>\nx\n</cell>", "Cells" -> <| "c1" -> Cell[ "a", "Text" ] |> ],
        csMessage[ "<cell style='Text' label='x'>\nx\n</cell>" ],
        csMessage[ "<cell id='c1' truncated='true'>\nabc ... xyz\n</cell>", "Cells" -> <| "c1" -> Cell[ "a", "Text" ] |> ],
        csMessage[ "<cell style=Text>\nx\n</cell>" ],
        csMessage[ "<cell style='Text'>\nx\n\n<cell style='Text'>\ny\n</cell>" ],
        csMessage[ "<cell style='Text'>\n![Image](attachment://content-zzzzz)\n</cell>" ],
        csMessage[ "<cell style='Text'>\n$$\\frac{1}{$$\n</cell>" ],
        csMessage[ "<cell style='Input'>\nf[<RawBoxes>SuperscriptBox[\"x\", \"2\"]]\n</cell>" ],
        csMessage[ "<cell style='Text'>\nThe tag </RawBoxes> ends boxes.\n</cell>" ],
        csMessage[ "<cell style='Text'>\nhello\n</cell>\n</cell>" ],
        csMessage[ "<cell style='Text'>\nhello" ]
    },
    {
        "Cell c9 does not exist. Use the id of a cell that was read, or leave the id out to write a new cell.",
        "Cell tag 1 (a new cell) has the attribute label, which is not one of id, style, CellLabel, CellTags and options.",
        _String? (StringStartsQ[ "Cell c1 has the attribute truncated, so its body was cut when it was read" ]),
        _String? (StringStartsQ[ "The text outside of cell tags has a cell tag that could not be read. Write <cell name='value' ...>" ]),
        _String? (StringStartsQ[ "Cell tag 1 (a new cell) has a line in its body that starts with <cell. Close every cell tag with </cell>" ]),
        _String? (StringStartsQ[ "Cell tag 1 (a new cell) has the URI ![Image](attachment://content-zzzzz), which is not available any more" ]),
        _String? (StringStartsQ[ "Cell tag 1 (a new cell) has LaTeX that could not be read: \\frac{1}{" ]),
        _String? (StringStartsQ[ "Cell tag 1 (a new cell) has the tag <RawBoxes> without the tag that closes it." ]),
        _String? (StringStartsQ[ "Cell tag 1 (a new cell) has the tag </RawBoxes> without the tag that opens it." ]),
        _String? (StringStartsQ[ "A </cell> has no cell tag that it closes." ]),
        _String? (StringStartsQ[ "The text outside of cell tags has a cell tag that could not be read." ])
    },
    SameTest -> MatchQ,
    TestID   -> "Refused-TagsIdsAndURIs"
]

(* A code body is the code alone: one in a Markdown code fence is refused, in a new cell and in an existing one (also one
   that holds a string), with or without a language name, so that the model writes it again without the fence. A cell
   that already has the fence is kept when it is written back unchanged. Backticks in a string or a comment are code,
   also in a line of their own. *)
VerificationTest[
    {
        csNotRefused @ {
            { "Input", "```wl\nPlot[Sin[x], {x, 0, 1}]\n```", "Cell tag 1 (a new cell) has its code in a Markdown code fence. Write the code without the ``` lines: the style of the cell makes it code." },
            { "Input", "<selection>  ```mathematica\nx = 1\n```</selection>", "has its code in a Markdown code fence" },
            { "Input", "x = 1\n```  ", "has its code in a Markdown code fence" }
        },
        csMessage[ "<cell style='Code'>\n```\nx = 1\n```\n</cell>" ],
        csMessage[ "<cell id='c7'>\n```wl\nx = 2\n```\n</cell>", "Cells" -> <| "c7" -> Cell[ BoxData @ RowBox @ { "x", "=", "1" }, "Input" ] |> ],
        csMessage[ "<cell id='c7'>\n```wl\nx = 2\n```\n</cell>", "Cells" -> <| "c7" -> Cell[ "x = 1", "Input" ] |> ],
        csCells[
            "<cell id='c7'>\n```wl\nx = 1\n```\n</cell>",
            "Cells" -> <| "c7" -> Cell[ BoxData @ { "```wl", "\[IndentingNewLine]", RowBox @ { "x", "=", "1" }, "\[IndentingNewLine]", "```" }, "Input" ] |>
        ],
        csCells[ "<cell style='Input'>\nx = \"```wl\"\n</cell>" ],
        csCells[ "<cell style='Input'>\ns = \"a\n```\"\n</cell>" ],
        csCells[ "<cell style='Input'>\n(* ```wl *)\nx\n</cell>" ]
    },
    {
        { },
        _String? (StringStartsQ[ "Cell tag 1 (a new cell) has its code in a Markdown code fence." ]),
        _String? (StringStartsQ[ "Cell c7 has its code in a Markdown code fence." ]),
        _String? (StringStartsQ[ "Cell c7 has its code in a Markdown code fence." ]),
        { Cell[ BoxData @ { "```wl", "\[IndentingNewLine]", RowBox @ { "x", "=", "1" }, "\[IndentingNewLine]", "```" }, "Input" ] },
        { Cell[ BoxData @ RowBox @ { "x", "=", "\"```wl\"" }, "Input" ] },
        { Cell[ BoxData @ RowBox @ { "s", "=", "\"a\n```\"" }, "Input" ] },
        { Cell[ BoxData @ { RowBox @ { "(*", " ", "```wl", " ", "*)" }, ___, "x" }, "Input" ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Refused-CodeFence-GH#1922"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Iconized Expressions*)
VerificationTest[
    (* The boxes of an iconized expression, and a cell of code f[iconized, 1] *)
    csIconized // Attributes = { HoldFirst };
    csIconized[ HoldComplete[ expr_ ], label_, opts___ ] := MakeBoxes @ IconizedObject[ expr, label, opts ];
    csIconized[ Cell, held_, label_, opts___ ] :=
        Cell[ BoxData @ RowBox @ { "f", "[", RowBox @ { csIconized[ Evaluate @ held, label, opts ], ",", "1" }, "]" }, "Input" ];

    (* The label and the code of each iconized expression in a cell *)
    csFolds[ cell_ ] := Cases[
        cell,
        InterpretationBox[ DynamicModuleBox[ _, TemplateBox[ { _, label_, ___ }, "IconizedObject", ___ ], ___ ], code_, ___ ] :>
            { Replace[ label, { StyleBox[ name_, "IconizedCustomName", ___ ] :> name, _ :> None } ], HoldComplete @ code },
        Infinity
    ];
    ,
    Null,
    SameTest -> MatchQ,
    TestID   -> "Iconize-Definitions"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Reading Tags*)

(* An iconized expression is a tag with its label and its code. The arguments of a Sequence are written without it: *)
VerificationTest[
    csStores[ csCode /@ {
        csIconized[ HoldComplete @ { 1, 2, 3 }, "data" ],
        csIconized[ HoldComplete @ Sequence[ PlotStyle -> Red, Filling -> Axis ], "it's \"red\"" ],
        csIconized[ HoldComplete[ $CellContext`a = 1; $CellContext`b = 2; ], "setup" ],
        csIconized[ HoldComplete @ Range[ 100 ], Automatic ]
    } ],
    {
        "<Iconize label='data'>{1, 2, 3}</Iconize>",
        "<Iconize label='it&apos;s &quot;red&quot;'>PlotStyle -> Red, Filling -> Axis</Iconize>",
        "<Iconize label='setup'>a = 1; b = 2;</Iconize>",
        "<Iconize>Range[100]</Iconize>"
    },
    SameTest -> MatchQ,
    TestID   -> "Iconize-Read"
]

(* Long code is a link to the expression, with a short form of it as the label, also if Iconize compressed it: *)
VerificationTest[
    csStores @ With[
        {
            data    = Range[ 5000 ],
            options = HoldComplete @ Sequence[ PlotRange -> All, f[ x, { 1 } ], Epilog -> Range[ 2, 5000 ] ] /. r_Range :> RuleCondition @ r
        },
        Map[
            Function[ boxes,
                With[ { code = csCode @ boxes },
                    {
                        StringReplace[ code, csKey @ code -> "KEY" ],
                        Wolfram`Chatbook`Common`$attachments[ csKey @ code ] === HoldComplete @@ { data },
                        KeyExistsQ[ Wolfram`Chatbook`Common`$notebookAttachments, csKey @ code ]
                    }
                ]
            ],
            {
                csIconized[ HoldComplete @ data, "data" ],
                csIconized[ HoldComplete @ data, "data", Method -> Compress ],
                csIconized[ Evaluate @ options, "options" ]
            }
        ]
    ],
    {
        { "<Iconize label='data'>![{" ~~ __ ~~ "\[LeftGuillemet]" ~~ DigitCharacter.. ~~ "\[RightGuillemet]" ~~ __ ~~ "5000}](expression://KEY)</Iconize>", True, True },
        { "<Iconize label='data'>![{" ~~ __ ~~ "5000}](expression://KEY)</Iconize>", True, True },
        { "<Iconize label='options'>![PlotRange -> All, f\[Ellipsis], Epilog -> {" ~~ __ ~~ "}](expression://KEY)</Iconize>", False, True }
    },
    SameTest -> (AllTrue[ Transpose @ { #1, #2 }, Apply[ StringMatchQ[ #1[[ 1 ]], #2[[ 1 ]] ] && Rest @ #1 === Rest @ #2 & ] ] &),
    TestID   -> "Iconize-ReadLong"
]

(* A long string is shown by its start, in quotes that are closed, and a graphic by its head: *)
VerificationTest[
    csStores[ StringReplace[ csCode @ #, "content-" ~~ WordCharacter.. -> "KEY" ] & /@ {
        csIconized[ HoldComplete @ s, "text" ] /. s -> StringRepeat[ "a \"]<b> ", 500 ],
        csIconized[ HoldComplete @ g, "disk" ] /. g -> Graphics @ Table[ Disk[ { i, i } ], { i, 500 } ]
    } ],
    {
        _String? (StringMatchQ[ "<Iconize label='text'>![\"a \\\"\[Ellipsis]\[Ellipsis]b> a " ~~ Except[ "[" | "]" | "<" ].. ~~ "\"](expression://KEY)</Iconize>" ]),
        "<Iconize label='disk'>![Graphics\[Ellipsis]](expression://KEY)</Iconize>"
    },
    SameTest -> MatchQ,
    TestID   -> "Iconize-ReadLongKinds"
]

(* The symbols of linked code are the ones of the text, as if the code were short: *)
VerificationTest[
    csStores @ With[ { data = Table[ $CellContext`linked -> i, { i, 500 } ], symbol = Symbol[ $Context <> "linked" ] },
        csCode @ csIconized[ HoldComplete @ data, "data" ];
        Values @ Wolfram`Chatbook`Common`$attachments === { HoldComplete @@ { Table[ symbol -> i, { i, 500 } ] } }
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "Iconize-ReadLongSymbols"
]

(* An image in the code is only its head in the label, which doesn't take time for its data: *)
VerificationTest[
    csStores @ With[ { box = csIconized[ HoldComplete @ { image, 1 }, "photo" ] /. image -> RandomImage[ 1, { 3000, 2000 } ] },
        csCode @ box;
        { StringReplace[ #2, "content-" ~~ WordCharacter.. -> "KEY" ], #1 < 0.2 } & @@ AbsoluteTiming @ csCode @ box
    ],
    { "<Iconize label='photo'>![{Image\[Ellipsis], 1}](expression://KEY)</Iconize>", True },
    SameTest -> MatchQ,
    TestID   -> "Iconize-ReadLongImage"
]

(* Linked code may never have been evaluated. It isn't when a reply shows the link, or when a message is made, also in
   a saved chat that is opened in another session, which only has the attachments: *)
VerificationTest[
    csStores @ Block[ { $evaluated = False, Wolfram`Chatbook`Common`$multimodalMessages = True },
        With[
            {
                code = csCode[
                    csIconized[ HoldComplete @ Graphics @ { $evaluated = True; Red, disks }, "disks" ] /.
                        disks -> Table[ Disk[ { i, i } ], { i, 500 } ]
                ]
            },
            With[ { link = First @ StringCases[ code, "![" ~~ __ ~~ ")" ] },
                Append[
                    Table[
                        Wolfram`Chatbook`Common`$notebookAttachments = keys;
                        {
                            Wolfram`Chatbook`Common`expandMultimodalString @ code === code,
                            FreeQ[ FormatChatOutput[ "The code: " <> # ] & /@ { link, StringDelete[ link, "!" ] }, _Failure ]
                        },
                        { keys, { Wolfram`Chatbook`Common`$notebookAttachments, <| |> } }
                    ],
                    $evaluated
                ]
            ]
        ]
    ],
    { { True, True }, { True, True }, False },
    SameTest -> MatchQ,
    TestID   -> "Iconize-ReadLongHeld"
]

(* The default markdown has the same tag. In an output cell the link has to fit in the limit for the cell: *)
VerificationTest[
    csStores @ With[ { boxes = csIconized[ HoldComplete @ data, "data" ] /. data -> Range[ 200 ] },
        StringReplace[ CellToString @ Cell[ BoxData @ boxes, # ], "content-" ~~ WordCharacter.. -> "KEY" ] & /@ { "Input", "Output" }
    ],
    {
        "```wl\n<Iconize label='data'>" <> ToString[ Range[ 200 ], InputForm ] <> "</Iconize>\n```",
        _String? (StringMatchQ[ ___ ~~ "<Iconize label='data'>![{1, 2, " ~~ __ ~~ "200}](expression://KEY)</Iconize>" ~~ ___ ])
    },
    SameTest -> MatchQ,
    TestID   -> "Iconize-ReadDefault"
]

(* Text of the user that reads like the tag is escaped: *)
VerificationTest[
    csStores @ {
        csCode @ csIconized[ HoldComplete[ "</Iconize> expression://content-x" ], "<b>" ],
        csText @ { "An <Iconize> tag" },
        csCode @ "\"<Iconize>\""
    },
    {
        "<Iconize label='&lt;b>'>\"\\.3c/Iconize> expression:\\.2f/content-x\"</Iconize>",
        "An &lt;Iconize> tag",
        "<RawBoxes>\"\\\"\\.3cIconize>\\\"\"</RawBoxes>"
    },
    SameTest -> MatchQ,
    TestID   -> "Iconize-ReadEscapes"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Writing Tags*)

(* A tag in new code is an iconized expression, in the place of an operand: *)
VerificationTest[
    csStores @ csCells[
        "<cell style='Input'>\nPlot[{Exp[x], x}, {x, -3, 3}, <Iconize label='plot options'>PlotRange -> 3, AspectRatio -> Automatic</Iconize>]\n</cell>"
    ],
    {
        Cell[
            BoxData @ RowBox @ {
                "Plot",
                "[",
                RowBox @ { RowBox @ { "{", __ }, ",", RowBox @ { "{", __ }, ",", InterpretationBox[ _, Sequence[ PlotRange -> 3, AspectRatio -> Automatic ], __ ] },
                "]"
            },
            "Input"
        ]
    },
    SameTest -> MatchQ,
    TestID   -> "Iconize-Write"
]

(* Statements, a tag inside of a tag, no label, nothing to iconize, and a tag in text, where it is an inline cell: *)
VerificationTest[
    csStores[ csFolds @ csCells @ # & /@ {
        "<cell style='Code'>\n<Iconize label='setup'>\na = 1;\nb = 2\n</Iconize>;\na + b\n</cell>",
        "<cell style='Input'>\nf[<Iconize label='outer'>1, {<Iconize label='inner'>2</Iconize>}</Iconize>]\n</cell>",
        "<cell style='Input'>\nf[<Iconize>Range[3]</Iconize>, <Iconize label='none'></Iconize>]\n</cell>",
        "<cell style='Text'>\nThe *code* <Iconize label='sum'>1 + 1</Iconize> is short.\n</cell>"
    } ],
    {
        { { "\"setup\"", HoldComplete[ a = 1; b = 2 ] } },
        { { "\"outer\"", HoldComplete @ Sequence[ 1, { 2 } ] } },
        { { None, HoldComplete @ Range[ 3 ] }, { "\"none\"", HoldComplete @ Sequence[ ] } },
        { { "\"sum\"", HoldComplete[ 1 + 1 ] } }
    },
    SameTest -> MatchQ,
    TestID   -> "Iconize-WriteKinds"
]

(* A tag that was read is the user's own boxes when it is written back, in a cell that is unchanged and in one where
   something else changed. Without the records of what was read it is an iconized expression with the same code: *)
VerificationTest[
    Table[
        With[ { cell = csIconized[ Cell, held, "data", opts ] },
            {
                csRoundTrip @ cell === cell,
                csRoundTrip[ cell, StringReplace[ ", 1]" -> ", 2 + 3]" ] ] ===
                    (cell /. RowBox @ { box_, ",", "1" } :> RowBox @ { box, ",", RowBox @ { "2", "+", "3" } }),
                csFolds @ csRoundTrip[ cell, StringReplace[ ", 1]" -> ", 2 + 3]" ], False ] ===
                    { { "\"data\"", held } }
            }
        ],
        { held, { HoldComplete @ { 1, 2 }, HoldComplete @@ { Range[ 1000 ] }, HoldComplete @ Sequence[ a -> 1, b -> 2 ] } },
        { opts, { Sequence[ ], Method -> Compress } }
    ],
    { { { True, True, True } .. } .. },
    SameTest -> MatchQ,
    TestID   -> "Iconize-RoundTrip"
]

(* An edit of the code or of the label. The link of long code can be used in the new code, inside of the tag and
   outside of it: *)
VerificationTest[
    With[
        {
            short = csIconized[ Cell, HoldComplete @ { 1, 2 }, "data" ],
            long  = csIconized[ Cell, HoldComplete @@ { Range[ 1000 ] }, "data" ],
            tag   = "<Iconize label='data'>" ~~ uri: Shortest[ __ ] ~~ "</Iconize>"
        },
        {
            csFolds @ csRoundTrip[ short, StringReplace[ "{1, 2}" -> "{1, 2, 3}" ] ],
            csFolds @ csRoundTrip[ short, StringReplace[ "'data'" -> "'numbers'" ] ],
            csFolds @ csRoundTrip[ long, StringReplace[ tag :> "<Iconize label='total'>Total[" <> uri <> "]</Iconize>" ] ] ===
                ({ { "\"total\"", HoldComplete @ Total @ r } } /. r -> Range[ 1000 ]),
            ToExpression[ csRoundTrip[ long, StringReplace[ tag :> uri ] ][[ 1, 1 ]], StandardForm, HoldComplete ] ===
                (HoldComplete @ f[ r, 1 ] /. r -> Range[ 1000 ])
        }
    ],
    { { { "\"data\"", HoldComplete @ { 1, 2, 3 } } }, { { "\"numbers\"", HoldComplete @ { 1, 2 } } }, True, True },
    SameTest -> MatchQ,
    TestID   -> "Iconize-Edit"
]

(* Outside of the tag, the link of code is an icon without a label. The code isn't typeset, which could run it: *)
VerificationTest[
    With[ { held = HoldComplete @ Manipulate[ Plot[ x, { x, 0, a } ], { a, data } ] /. data -> Range[ 1000 ] },
        csFolds @ csRoundTrip[
            csIconized[ Cell, held, "app" ],
            StringReplace[ "<Iconize label='app'>" ~~ uri: Shortest[ __ ] ~~ "</Iconize>" :> uri ]
        ] === { { None, held } }
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "Iconize-EditLinkOfCode"
]

(* The label of a link is not read, whatever text of the data it has: *)
VerificationTest[
    With[ { cell = csIconized[ Cell, HoldComplete @@ { # }, "data" ] },
        csFolds @ csRoundTrip[ cell, StringReplace[ "'data'" -> "'new'" ] ] === { { "\"new\"", HoldComplete @@ { # } } }
    ] & /@ {
        Table[ { "content-type", "https://example.com/" <> ToString @ i }, { i, 100 } ],
        Table[ "\!\(\*SubscriptBox[\(x\), \(" <> ToString @ i <> "\)]\)", { i, 100 } ]
    },
    { True, True },
    SameTest -> MatchQ,
    TestID   -> "Iconize-EditLabelOfLink"
]

(* Code after statements that end with a semicolon is another statement, which the user's own icon doesn't need: *)
VerificationTest[
    With[ { cell = Cell[ BoxData @ { csIconized[ HoldComplete[ a = 1; ], "setup" ], "\n", "b" }, "Code" ] },
        {
            csStores @ ToExpression[
                csCells[ "<cell style='Input'>\nModule[{a}, <Iconize label='setup'>a = 1;</Iconize> a + 1]\n</cell>" ][[ 1, 1, 1 ]],
                StandardForm,
                HoldComplete
            ],
            csRoundTrip[ cell, StringReplace[ "\nb\n" -> "\nc\n" ] ] === (cell /. "b" -> "c")
        }
    ],
    { HoldComplete @ Module[ { a }, (a = 1;); a + 1 ], True },
    SameTest -> MatchQ,
    TestID   -> "Iconize-Semicolon"
]

(* The link of a graphic that was read from the notebook is its expression in an iconized expression: *)
VerificationTest[
    csStores @ With[ { uri = csCode @ ToBoxes @ Graphics @ Disk[ ] },
        csFolds @ csCells[ "<cell style='Input'>\nShow[<Iconize label='disk'>" <> uri <> "</Iconize>]\n</cell>" ]
    ],
    { { "\"disk\"", HoldComplete[ Graphics[ Disk[ { 0, 0 } ], ___ ] ] } },
    SameTest -> MatchQ,
    TestID   -> "Iconize-WriteGraphicsLink"
]

(* With a sandboxed evaluator, boxes that are refused elsewhere are refused in a tag too, before reading them runs code: *)
VerificationTest[
    csStores @ Block[ { $csRan = False },
        With[ { uri = MakeExpressionURI @ RawBoxes @ TemplateBox[ { "1" }, "csTemplate", InterpretationFunction -> (($csRan = True; "1") &) ] },
            {
                csEvaluator[ "Local", csMessage[ "<cell style='Input'>\nf[<Iconize label='x'>" <> uri <> "</Iconize>]\n</cell>" ] ],
                $csRan
            }
        ]
    ],
    { _String? (StringContainsQ[ "The evaluator runs in a sandbox" ]), False },
    SameTest -> MatchQ,
    TestID   -> "Iconize-WriteSandboxLink"
]

(* The front end keeps the boxes, and the kernel reads them as the code: *)
VerificationTest[
    csStores @ With[ { cell = csFrontEnd @ First @ csCells[ "<cell style='Input'>\nf[<Iconize label='more'>1, 2</Iconize>, 3]\n</cell>" ] },
        { Length @ csFolds @ cell, ToExpression[ cell[[ 1, 1 ]], StandardForm ] }
    ],
    { 1, f[ 1, 2, 3 ] },
    SameTest -> MatchQ,
    TestID   -> "Iconize-FrontEnd"
]

(* What can't be written: *)
VerificationTest[
    csStores @ csNotRefused @ {
        { "Input", "f[<Iconize label='x'>{1, 2</Iconize>]", "content that is not valid code: {1, 2" },
        { "Input", "f[<Iconize label='x'>1, 2]", "the tag <Iconize> without the tag that closes it" },
        { "Input", "f[1, 2</Iconize>]", "the tag </Iconize> without the tag that opens it" },
        { "Input", "f[<Iconize label='x'><RawBoxes>SqrtBox[\"2\"]</RawBoxes></Iconize>]", "can only hold code and links" },
        { "Input", "f[<Iconize label='x'>![data](expression://content-none)</Iconize>]", "not available any more" },
        { "Input", "f[<Iconize label='x'>\"\\!\\(x\\)\"</Iconize>]", "linear syntax" },
        { "Input", "f[<Iconize label='&#63433;x'>1</Iconize>]", "linear syntax" },
        { "Text", "An <Iconize> tag", "the tag <Iconize> without the tag that closes it" }
    },
    { },
    SameTest -> MatchQ,
    TestID   -> "Iconize-Refused"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Round Trips*)

(* Cells of every kind that is not generated. An unchanged body gives the content of the cell back whatever it holds,
   also without what reading recorded: *)
VerificationTest[
    With[
        {
            formula = Function[ input,
                Cell @ BoxData @ FormBox[
                    TemplateBox[ <| "boxes" -> FormBox[ SuperscriptBox[ StyleBox[ "x", "TI" ], "2" ], TraditionalForm ], "errors" -> { }, "input" -> input, "state" -> "Boxes" |>, "TeXAssistantTemplate" ],
                    TraditionalForm
                ]
            ],
            image = GraphicsBox[ TagBox[ RasterBox[ { { 0., 1. }, { 1., 0. } }, { { 0, 2 }, { 2, 0 } }, { 0, 1 } ], BoxForm`ImageTag[ "Real32", ColorSpace -> "Grayscale" ] ], ImageSize -> 20 ]
        },
        Select[
            {
                (* Headings and other styles of text *)
                Cell[ "A Title", "Title" ], Cell[ "Sub", "Subtitle" ], Cell[ "Ch", "Chapter" ], Cell[ "Sec", "Section" ], Cell[ "Subsec", "Subsection" ],
                Cell[ "Subsubsec", "Subsubsection" ], Cell[ "S4", "Subsubsubsection" ], Cell[ "Me", "Author" ], Cell[ "Abs", "Abstract" ], Cell[ "small", "SmallText" ],
                Cell[ "Then:", "CodeText" ], Cell[ "one", "ItemNumbered" ], Cell[ "para", "ItemParagraph" ], Cell[ "mine", "MyStyle" ], Cell[ "question?", "ChatInput" ],
                (* Text *)
                Cell[ "Plain text.", "Text" ],
                Cell[ "Line 1\nLine 2\n\nLine 4", "Text" ],
                Cell[ "a*b _c_ # d $e$ `f` g|h [link](y) &amp; &lt; <cell> \[Rule] \\[Rule] ~~s~~ **b** 1. x\n- y\n# z", "Text" ],
                Cell[ "", "Text" ],
                Cell[ TextData[ "one string" ], "Text" ],
                Cell[ TextData @ { "list of one" }, "Text" ],
                Cell[ "  leading and trailing  ", "Text" ],
                (* Items *)
                Cell[ "First", "Item" ], Cell[ TextData @ { "An ", StyleBox[ "important", FontWeight -> "Bold" ], " item" }, "Item" ], Cell[ "Second", "Subitem" ], Cell[ "Third", "Subsubitem" ],
                (* Styles *)
                Cell[
                    TextData @ {
                        "x ", StyleBox[ "bold", FontWeight -> "Bold" ], " ", StyleBox[ "bold2", FontWeight -> Bold ], " ", StyleBox[ "italic", FontSlant -> "Italic" ], " ",
                        StyleBox[ "both", FontWeight -> "Bold", FontSlant -> "Italic" ], " ", StyleBox[ "struck", FontVariations -> { "StrikeThrough" -> True } ], " y"
                    },
                    "Text"
                ],
                Cell[
                    TextData @ {
                        StyleBox[ "under", FontVariations -> { "Underline" -> True } ], StyleBox[ "red", FontColor -> RGBColor[ 1, 0, 0 ] ], StyleBox[ "big", FontSize -> 24 ],
                        StyleBox[ "input", "Input" ], StyleBox[ "mono", "MR" ]
                    },
                    "Text"
                ],
                (* Inline code *)
                Cell[
                    TextData @ {
                        "a ", StyleBox[ "x", "TI" ], " b ", StyleBox[ "code", "InlineCode" ], " c ", Cell[ "f[x]", "InlineCode" ], " d ",
                        Cell[ BoxData @ ButtonBox[ "Plot", BaseStyle -> "Link", ButtonData -> "paclet:ref/Plot" ], "InlineFormula", FontFamily -> "Source Sans Pro" ], " e ",
                        Cell[ BoxData @ RowBox @ { "g", "[", "y", "]" }, "InlineFormula" ]
                    },
                    "Text"
                ],
                (* Inline boxes and formulas *)
                Cell[
                    TextData @ {
                        "bare ", Cell @ BoxData @ RowBox @ { SuperscriptBox[ "x", "2" ], "+", FractionBox[ "1", "2" ] }, " standard ",
                        Cell @ BoxData @ FormBox[ SuperscriptBox[ "x", "2" ], StandardForm ], " traditional ",
                        Cell @ BoxData @ FormBox[ RowBox @ { SuperscriptBox[ "x", "2" ], "+", FractionBox[ "1", "2" ] }, TraditionalForm ]
                    },
                    "Text"
                ],
                Cell[ TextData @ { "so ", formula[ "x^2" ], " and ", formula[ "\\lim_{x \\to 2} f(x) = 5" ], "." }, "Text" ],
                (* Links *)
                Cell[
                    TextData @ {
                        ButtonBox[ "Wolfram", BaseStyle -> "Hyperlink", ButtonData -> { URL[ "https://www.wolfram.com" ], None }, ButtonNote -> "https://www.wolfram.com" ], " ",
                        ButtonBox[ "Plot", BaseStyle -> "Link", ButtonData -> "paclet:ref/Plot" ], " ",
                        Cell @ BoxData @ TemplateBox[ { "site", "https://example.com/a" }, "HyperlinkURL" ], " ",
                        TemplateBox[ { "site", { URL[ "https://example.com/b" ], None }, "https://example.com/b", "HyperlinkActionRecycled", { "HyperlinkActive" }, BaseStyle -> { "Hyperlink" } }, "HyperlinkTemplate" ], " ",
                        Cell @ BoxData @ TemplateBox[ { "Sin", "paclet:ref/Sin", "https://reference.wolfram.com/language/ref/Sin.html" }, "TextRefLink" ]
                    },
                    "Text"
                ],
                (* Input *)
                Cell[ BoxData @ RowBox @ { "Plot", "[", RowBox @ { RowBox @ { "Sin", "[", "x", "]" }, ",", RowBox @ { "{", RowBox @ { "x", ",", "0", ",", RowBox @ { "2", " ", "Pi" } }, "}" } }, "]" }, "Input" ],
                Cell[ BoxData @ RowBox @ { "a", "\[Rule]", RowBox @ { "b", "\[LeftDoubleBracket]", "1", "\[RightDoubleBracket]" } }, "Input" ],
                Cell[ BoxData @ RowBox @ { "a", "->", RowBox @ { "b", "[", RowBox @ { "[", "1", "]" }, "]" } }, "Input" ],
                Cell[ BoxData @ RowBox @ { "\[LeftAssociation]", RowBox @ { "\"k\"", "\[Rule]", "1" }, "\[RightAssociation]" }, "Input" ],
                Cell[ BoxData @ RowBox @ { "<|", RowBox @ { "\"k\"", "->", "1" }, "|>" }, "Input" ],
                Cell[ BoxData @ RowBox @ { RowBox @ { RowBox @ { "x", "=", "1" }, ";" }, RowBox @ { "(*", " ", RowBox @ { "a", " ", "comment" }, " ", "*)" } }, "Input" ],
                Cell[ BoxData @ RowBox @ { "f", "[", "\[IndentingNewLine]", RowBox @ { "a", ",", "\[IndentingNewLine]", "b" }, "\[IndentingNewLine]", "]" }, "Input" ],
                Cell[ BoxData @ RowBox @ { "f", "[", "\n", "  ", RowBox @ { "a", ",", "\n", "  ", "b" }, "\n", "]" }, "Input" ],
                Cell[ BoxData @ { RowBox @ { "a", "=", "1" }, "\[IndentingNewLine]", RowBox @ { "b", "=", "2" } }, "Input" ],
                Cell[ BoxData @ RowBox @ { SuperscriptBox[ "x", "2" ], "+", FractionBox[ "1", "2" ], "+", SqrtBox[ "y" ], "+", RadicalBox[ "z", "3" ], "+", SubscriptBox[ "x", "1" ], "+", SubsuperscriptBox[ "x", "1", "2" ] }, "Input" ],
                Cell[ BoxData @ RowBox @ { "m", "=", RowBox @ { "(", "\[NoBreak]", GridBox[ { { "1", "2" }, { "3", "4" } } ], "\[NoBreak]", ")" } }, "Input" ],
                Cell[ BoxData @ RowBox @ { "s", "=", "\"a\\nb\\t\\\"c\\\"\"" }, "Input" ],
                Cell[ BoxData @ RowBox @ { "q", "=", TemplateBox[ { "5", "\"m\"", "meters", "\"Meters\"" }, "Quantity" ] }, "Input" ],
                Cell[ BoxData @ RowBox @ { "ColorNegate", "[", image, "]" }, "Input" ],
                Cell[ BoxData @ RowBox @ { "1", "+", "1" }, "Input", CellLabel -> "In[1]:=" ],
                Cell[ BoxData[ "" ], "Input" ],
                Cell[ BoxData[ "x" ], "Input" ],
                Cell[ "1+1", "Input" ],
                Cell[ BoxData @ RowBox @ { RowBox @ { "f", "[", "x_", "]" }, ":=", RowBox @ { "x", "^", "2" } }, "Code" ],
                Cell[ BoxData @ { RowBox @ { "a", "=", "1" }, "\n", RowBox @ { "b", "=", "2" } }, "Code", InitializationCell -> True ],
                (* Options *)
                Cell[ "x", "Text", CellTags -> "one" ], Cell[ "x", "Text", CellTags -> { "a", "b" } ],
                Cell[ "x", "Text", Background -> RGBColor[ 1, 0.9, 0.8 ], CellFrame -> True, TextAlignment -> Center, FontSize -> 14 ],
                Cell[ "x", "Text", TaggingRules -> <| "a" -> { 1, 2 } |>, CellOpen -> False ], Cell[ "x", "Text", "Extra" ],
                Cell[ "x", "Text", ExpressionUUID -> "5ec7a6f0-4a9d-4b62-8d0c-0d4f4a3c2b1a", CellChangeTimes -> { 3.9*^9 }, CellID -> 12 ],
                Cell[ "x", "Text", FontSize -> 1.5 Inherited, CellEventActions -> { "MouseClicked" :> Beep[ ] }, TaggingRules -> <| "long" -> StringRepeat[ "a", 300 ] |> ],
                (* Formulas *)
                Cell[ BoxData @ FormBox[ RowBox @ { SuperscriptBox[ "e", RowBox @ { "i", " ", "\[Pi]" } ], "+", "1", "=", "0" }, TraditionalForm ], "DisplayFormula" ],
                Cell[ BoxData @ FormBox[ RowBox @ { "a", "=", "b" }, TraditionalForm ], "DisplayFormulaNumbered" ],
                Cell[ BoxData @ SuperscriptBox[ "x", "2" ], "InlineFormula" ],
                (* Other languages and other content *)
                Cell[ "x = 1  # comment\n", "Program" ],
                Cell[ "echo \"</cell>\" <!attachment://content-abcde!>", "Program" ],
                Cell[ "bell " <> FromCharacterCode[ 7 ] <> " in text", "Text" ],
                Cell[ "print(1)", "ExternalLanguage", CellEvaluationLanguage -> "Python" ],
                Cell[ "", "Delimiter" ], Cell[ "\[HorizontalLine]", "PageBreak", PageBreakBelow -> True ],
                Cell[ "quoted text", "BlockQuote" ],
                Cell[ BoxData @ image, "Picture" ],
                Cell[ RawData[ "Cell[\"x\", \"Text\"]" ], "Text" ],
                Cell[ TextData @ { "A ", Cell @ BoxData @ GraphicsBox[ { DiskBox[ { 0, 0 } ] }, ImageSize -> 20 ], " graphic and \!\(\*SuperscriptBox[\(x\), \(2\)]\) in a string." }, "Text" ],
                (* Content that only an unchanged body gives back *)
                Cell[ BoxData @ RowBox @ { "f", "[", RowBox @ { "a", " ", ",", "  ", DynamicBox[ ToBoxes[ $csX ] ], ",", RowBox @ { "a", "x" } }, "]" }, "Input" ],
                Cell[ BoxData @ RowBox @ { SubsuperscriptBox[ "\[Integral]", "0", "\[Pi]" ], RowBox @ { RowBox @ { "Cos", "[", "x", "]" }, RowBox @ { "\[DifferentialD]", "x" } } }, "Input" ],
                Cell[ BoxData @ RowBox @ { RowBox @ { "a", "=", "1" }, "\[IndentingNewLine]", "   ", RowBox @ { "b", "=", "2" } }, "Input" ],
                Cell[ TextData @ { "a", "b ", StyleBox[ "c ", FontWeight -> "Bold" ], ButtonBox[ " d ", BaseStyle -> "Link", ButtonData -> "paclet:ref/Plot" ] }, "Text" ]
            },
            csRoundTrip[ #, Identity, False ] =!= # &
        ]
    ],
    { },
    SameTest -> MatchQ,
    TestID   -> "RoundTrip-Unchanged"
]

(* Code that is changed in more than its names, numbers and strings is tokenized again, and text that is changed is
   put together again. What comes back differs from the cell with that change in ways that change neither what it
   means nor how it looks: adjacent strings are one, an inline cell has no ExpressionUUID, tokens are grouped as the
   front end groups them, and an operator is the character only if the cell has no other form of it. The cell's own
   spaces next to operators and commas are kept in code with spacing of its own. *)
VerificationTest[
    {
        csRoundTrip[
            Cell[ TextData @ { "adjacent ", "strings ", Cell[ BoxData @ RowBox @ { "f", "[", "x", "]" }, "InlineFormula", ExpressionUUID -> "5ec7a6f0-4a9d-4b62-8d0c-0d4f4a3c2b1a" ] }, "Text" ],
            StringReplace[ "strings" -> "words" ]
        ],
        csRoundTrip[ Cell[ BoxData @ RowBox @ { "a", " ", "+", " ", "b", ",", " ", "c" }, "Input" ], StringReplace[ ", c" -> ", c, d" ] ],
        csRoundTrip[ Cell[ BoxData @ RowBox @ { "a", "\[Rule]", "b", "->", "c" }, "Input" ], StringReplace[ "-> c" -> "-> c d" ] ],
        csRoundTrip[ Cell[ BoxData[ "f[x_]:=x^2+1" ], "Input" ], StringReplace[ "+1" -> "+1+y" ] ]
    },
    {
        Cell[ TextData @ { "adjacent words ", Cell[ BoxData @ RowBox @ { "f", "[", "x", "]" }, "InlineFormula" ] }, "Text" ],
        Cell[ BoxData @ RowBox @ { RowBox @ { "a", " ", "+", " ", "b" }, ",", " ", "c", ",", " ", "d" }, "Input" ],
        Cell[ BoxData @ RowBox @ { "a", "->", RowBox @ { "b", "->", RowBox @ { "c", " ", "d" } } }, "Input" ],
        Cell[ BoxData @ RowBox @ { RowBox @ { "f", "[", "x_", "]" }, ":=", RowBox @ { RowBox @ { "x", "^", "2" }, "+", "1", "+", "y" } }, "Input" ]
    },
    SameTest -> MatchQ,
    TestID   -> "RoundTrip-Changed"
]

(* Written as a new cell without what reading recorded, markdown is new: it stands for the link, the formula and the
   inline code that the writer makes. Content that is not plain data is refused. *)
VerificationTest[
    With[ { new = Function[ cell, csStores @ Replace[ csCells @ StringReplace[ csExact @ cell, StartOfString ~~ "<cell id='c1'" -> "<cell" ], { c_Cell } :> c ] ] },
        {
            new @ Cell[
                TextData @ {
                    Cell @ BoxData @ TemplateBox[ { "site", "https://example.com/a" }, "HyperlinkURL" ], " ",
                    Cell @ BoxData @ FormBox[ SuperscriptBox[ "x", "2" ], TraditionalForm ], " ",
                    StyleBox[ "x", "TI" ]
                },
                "Text"
            ],
            new @ Cell[ RawData[ "Cell[\"x\", \"Text\"]" ], "Text" ]
        }
    ],
    {
        Cell[
            TextData @ {
                ButtonBox[ "site", BaseStyle -> "Hyperlink", ButtonData -> { URL[ "https://example.com/a" ], None }, ButtonNote -> "https://example.com/a" ], " ",
                Cell @ BoxData @ FormBox[ TemplateBox[ KeyValuePattern[ "input" -> "x^2" ], "TeXAssistantTemplate" ], TraditionalForm ], " ",
                Cell[ BoxData[ "x" ], "InlineCode" ]
            },
            "Text"
        ],
        _Failure
    },
    SameTest -> MatchQ,
    TestID   -> "RoundTrip-NewCells"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Warm-up*)

(* The warm-up of the assistant reads a cell of code exactly if the notebook tools are supported and the user has
   notebook editing on, which loads CodeParser before the first chat needs it for the notebook context. Otherwise it
   reads nothing. The setting isn't read here (that needs a front end): *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Serialization`Private`$joinedTokens = <| |> },
        Table[
            Block[
                {
                    Wolfram`Chatbook`Tools`NotebookTools`notebookToolsSupportedQ = supported &,
                    Wolfram`Chatbook`Tools`NotebookTools`notebookEditingQ        = Function[ Null, editing, HoldAll ]
                },
                Wolfram`Chatbook`ChatModes`UI`Private`initializeCellSyntax[ ];
                Wolfram`Chatbook`Serialization`Private`$joinedTokens
            ],
            { supported, { False, True } },
            { editing, { False, True } }
        ]
    ],
    { { <| |>, <| |> }, { <| |>, <| { "a", "a" } -> True |> } },
    SameTest -> MatchQ,
    TestID   -> "WarmUp-ReadsCodeWithTheTools"
]

(* It is a step of the warm-up (the steps themselves are not run here): *)
VerificationTest[
    Module[ { steps = { } },
        Block[
            {
                Wolfram`Chatbook`ChatModes`UI`Private`initializationStep  = Function[ Null, AppendTo[ steps, #2 ], HoldFirst ],
                Wolfram`Chatbook`ChatModes`UI`Private`$workspaceChatInitialized = False
            },
            Wolfram`Chatbook`ChatModes`UI`Private`initializeWorkspaceChat[ ]
        ];
        steps
    ],
    { __String, "InitializeCellSyntax" },
    SameTest -> MatchQ,
    TestID   -> "WarmUp-HasTheStep"
]

(* :!CodeAnalysis::EndBlock:: *)
