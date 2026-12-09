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

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*FractionBox*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Compound Terms*)
VerificationTest[
    CellToString @ FractionBox[ "1", RowBox @ { "2", "+", "3" } ],
    "(1/(2 + 3))",
    SameTest -> MatchQ,
    TestID   -> "FractionBox-CompoundDenominator"
]

VerificationTest[
    CellToString @ FractionBox[ RowBox @ { "1", "+", "2" }, "3" ],
    "((1 + 2)/3)",
    SameTest -> MatchQ,
    TestID   -> "FractionBox-CompoundNumerator"
]

VerificationTest[
    CellToString @ FractionBox[ "1", RowBox @ { "2", " ", "x" } ],
    "(1/(2 x))",
    SameTest -> MatchQ,
    TestID   -> "FractionBox-ImplicitTimesDenominator"
]

VerificationTest[
    CellToString @ FractionBox[ "1", TagBox[ RowBox @ { "2", "+", "3" }, HoldForm ] ],
    "(1/(2 + 3))",
    SameTest -> MatchQ,
    TestID   -> "FractionBox-WrappedCompoundDenominator"
]

VerificationTest[
    CellToString @ Cell[ BoxData @ FractionBox[ "1", RowBox @ { "2", "+", "3" } ], "Input" ],
    "```wl\n(1/(2 + 3))\n```",
    SameTest -> MatchQ,
    TestID   -> "FractionBox-InputCell"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Single Terms*)
VerificationTest[
    CellToString @ FractionBox[ "a", "b" ],
    "(a/b)",
    SameTest -> MatchQ,
    TestID   -> "FractionBox-Strings"
]

VerificationTest[
    CellToString @ FractionBox[ "1", RowBox @ { "(", RowBox @ { "2", "+", "3" }, ")" } ],
    "(1/(2 + 3))",
    SameTest -> MatchQ,
    TestID   -> "FractionBox-AlreadyParenthesized"
]

VerificationTest[
    CellToString @ FractionBox[ RowBox @ { "f", "[", "x", "]" }, RowBox @ { "g", "[", RowBox @ { "x", ",", "y" }, "]" } ],
    "(f[x]/g[x, y])",
    SameTest -> MatchQ,
    TestID   -> "FractionBox-FunctionApplication"
]

VerificationTest[
    CellToString @ FractionBox[ SuperscriptBox[ "x", "2" ], SqrtBox[ "y" ] ],
    "(x^2/Sqrt[y])",
    SameTest -> MatchQ,
    TestID   -> "FractionBox-MathBoxes"
]

VerificationTest[
    CellToString @ FractionBox[ FractionBox[ "1", "2" ], FractionBox[ "3", "4" ] ],
    "((1/2)/(3/4))",
    SameTest -> MatchQ,
    TestID   -> "FractionBox-Nested"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Value*)
VerificationTest[
    ToExpression[
        CellToString @ FractionBox[ RowBox @ { "1", "+", "2" }, RowBox @ { "2", " ", RowBox @ { "(", RowBox @ { "3", "+", "4" }, ")" } } ],
        InputForm
    ],
    ToExpression @ FractionBox[ RowBox @ { "1", "+", "2" }, RowBox @ { "2", " ", RowBox @ { "(", RowBox @ { "3", "+", "4" }, ")" } } ],
    SameTest -> MatchQ,
    TestID   -> "FractionBox-PreservesValue"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Scripts and Radicals*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Exponents*)
VerificationTest[
    CellToString @ SuperscriptBox[ "x", RowBox @ { "a", "+", "b" } ],
    "x^(a + b)",
    SameTest -> MatchQ,
    TestID   -> "SuperscriptBox-CompoundExponent-GH#1807"
]

VerificationTest[
    CellToString @ SuperscriptBox[ "x", RowBox @ { "a", " ", "b" } ],
    "x^(a b)",
    SameTest -> MatchQ,
    TestID   -> "SuperscriptBox-ImplicitTimesExponent-GH#1807"
]

VerificationTest[
    CellToString @ SuperscriptBox[ "x", TagBox[ RowBox @ { "a", "+", "b" }, HoldForm ] ],
    "x^(a + b)",
    SameTest -> MatchQ,
    TestID   -> "SuperscriptBox-WrappedCompoundExponent-GH#1807"
]

VerificationTest[
    CellToString @ FractionBox[ "1", SuperscriptBox[ "x", RowBox @ { "a", "+", "b" } ] ],
    "(1/x^(a + b))",
    SameTest -> MatchQ,
    TestID   -> "SuperscriptBox-CompoundExponentInFraction-GH#1807"
]

VerificationTest[
    CellToString @ SuperscriptBox[ "x", RowBox @ { "(", RowBox @ { "a", "+", "b" }, ")" } ],
    "x^(a + b)",
    SameTest -> MatchQ,
    TestID   -> "SuperscriptBox-AlreadyParenthesizedExponent-GH#1807"
]

VerificationTest[
    CellToString /@ {
        SuperscriptBox[ "x", "2" ],
        SuperscriptBox[ "x", SuperscriptBox[ "y", "z" ] ],
        SuperscriptBox[ "x", RowBox @ { "f", "[", "y", "]" } ],
        SuperscriptBox[ "x", SqrtBox[ "y" ] ],
        SuperscriptBox[ "x", TagBox[ "2", HoldForm ] ]
    },
    { "x^2", "x^y^z", "x^f[y]", "x^Sqrt[y]", "x^2" },
    SameTest -> MatchQ,
    TestID   -> "SuperscriptBox-SingleTermExponents-GH#1807"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Bases*)
VerificationTest[
    CellToString @ SuperscriptBox[ RowBox @ { "a", "+", "b" }, "2" ],
    "(a + b)^2",
    SameTest -> MatchQ,
    TestID   -> "SuperscriptBox-CompoundBase-GH#1807"
]

VerificationTest[
    CellToString @ SuperscriptBox[ RowBox @ { "-", "1" }, "2" ],
    "(-1)^2",
    SameTest -> MatchQ,
    TestID   -> "SuperscriptBox-NegativeBase-GH#1807"
]

VerificationTest[
    CellToString @ SuperscriptBox[ SuperscriptBox[ "x", "y" ], "z" ],
    "(x^y)^z",
    SameTest -> MatchQ,
    TestID   -> "SuperscriptBox-PowerBase-GH#1807"
]

VerificationTest[
    CellToString @ SuperscriptBox[ TagBox[ SuperscriptBox[ "x", "y" ], HoldForm ], "z" ],
    "(x^y)^z",
    SameTest -> MatchQ,
    TestID   -> "SuperscriptBox-WrappedPowerBase-GH#1807"
]

VerificationTest[
    CellToString /@ {
        SuperscriptBox[ SqrtBox[ "y" ], "2" ],
        SuperscriptBox[ FractionBox[ "a", "b" ], "2" ],
        SuperscriptBox[ RowBox @ { "f", "[", "x", "]" }, "2" ],
        SuperscriptBox[ SubscriptBox[ "x", "1" ], "2" ]
    },
    { "Sqrt[y]^2", "(a/b)^2", "f[x]^2", "Subscript[x, 1]^2" },
    SameTest -> MatchQ,
    TestID   -> "SuperscriptBox-SingleTermBases-GH#1807"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Radicals*)
VerificationTest[
    CellToString @ RadicalBox[ RowBox @ { "a", "+", "b" }, "3" ],
    "(a + b)^(1/(3))",
    SameTest -> MatchQ,
    TestID   -> "RadicalBox-CompoundRadicand-GH#1807"
]

VerificationTest[
    CellToString @ RadicalBox[ SuperscriptBox[ "x", "2" ], "3" ],
    "(x^2)^(1/(3))",
    SameTest -> MatchQ,
    TestID   -> "RadicalBox-PowerRadicand-GH#1807"
]

VerificationTest[
    CellToString @ RadicalBox[ "x", "3" ],
    "x^(1/(3))",
    SameTest -> MatchQ,
    TestID   -> "RadicalBox-SingleTermRadicand-GH#1807"
]

VerificationTest[
    CellToString @ RadicalBox[ RowBox @ { "a", "+", "b" }, "3", SurdForm -> True ],
    "Surd[a + b, 3]",
    SameTest -> MatchQ,
    TestID   -> "RadicalBox-SurdForm-GH#1807"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Inline Scripts*)

(* Table cells are serialized as inline code. A grid needs at least two rows and columns to stay a table. *)
VerificationTest[
    tableCell[ box_ ] := StringTrim @ StringSplit[ StringSplit[ CellToString @ GridBox @ { { box, "h" }, { "c", "d" } }, "\n" ][[ 3 ]], "|" ][[ 1 ]],
    Null,
    SameTest -> MatchQ,
    TestID   -> "DefineTableCell"
]

VerificationTest[
    tableCell @ SubscriptBox[ "x", RowBox @ { "a", "+", "b" } ],
    "Subscript[x, a + b]",
    SameTest -> MatchQ,
    TestID   -> "SubscriptBox-InlineCompoundSubscript-GH#1807"
]

VerificationTest[
    tableCell @ SubscriptBox[ RowBox @ { "a", "+", "b" }, "1" ],
    "Subscript[a + b, 1]",
    SameTest -> MatchQ,
    TestID   -> "SubscriptBox-InlineCompoundBase-GH#1807"
]

VerificationTest[
    tableCell @ SubsuperscriptBox[ "x", RowBox @ { "a", "+", "b" }, "2" ],
    "Subsuperscript[x, a + b, 2]",
    SameTest -> MatchQ,
    TestID   -> "SubsuperscriptBox-InlineCompoundSubscript-GH#1807"
]

VerificationTest[
    tableCell /@ {
        SubscriptBox[ "x", "1" ],
        SubscriptBox[ StyleBox[ "x", "TI" ], StyleBox[ "i", "TI" ] ],
        SubsuperscriptBox[ "x", "i", "2" ]
    },
    { "x1", "xi", "xi2" },
    SameTest -> MatchQ,
    TestID   -> "ScriptBoxes-InlineTokensConcatenate-GH#1807"
]

VerificationTest[
    tableCell @ SubscriptBox[
        StyleBox[ "f", "TI" ],
        StyleBox[ RowBox @ { StyleBox[ "1", "TR" ], StyleBox[ "n", "TI" ] }, ZeroWidthTimes -> True ]
    ],
    "f1n",
    SameTest -> MatchQ,
    TestID   -> "SubscriptBox-InlineMultiIndex-GH#1807"
]

VerificationTest[
    tableCell /@ { SubscriptBox[ "x", RowBox @ { "i", ",", "j" } ], SubscriptBox[ "x", RowBox @ { "a", " ", "b" } ] },
    { "Subscript[x, i, j]", "Subscript[x, a b]" },
    SameTest -> MatchQ,
    TestID   -> "SubscriptBox-InlineRowsWithOperators-GH#1807"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Documentation Styles*)
VerificationTest[
    CellToString @ SuperscriptBox[ StyleBox[ "x", "TI" ], StyleBox[ "n", "TI" ] ],
    "``x``^``n``",
    SameTest -> MatchQ,
    TestID   -> "SuperscriptBox-StyledTermsNotParenthesized-GH#1807"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Value*)
VerificationTest[
    Select[
        {
            SuperscriptBox[ "2", RowBox @ { "3", "+", "5" } ],
            SuperscriptBox[ "2", RowBox @ { "3", " ", "5" } ],
            SuperscriptBox[ "2", SuperscriptBox[ "3", "2" ] ],
            SuperscriptBox[ SuperscriptBox[ "2", "3" ], "2" ],
            SuperscriptBox[ RowBox @ { "3", "+", "5" }, "2" ],
            SuperscriptBox[ RowBox @ { "-", "3" }, "2" ],
            RadicalBox[ RowBox @ { "3", "+", "5" }, "3" ],
            RadicalBox[ SuperscriptBox[ "2", "3" ], "3" ],
            FractionBox[ "1", SuperscriptBox[ "2", RowBox @ { "1", "+", "2" } ] ]
        },
        ToExpression[ CellToString @ #, InputForm ] =!= ToExpression[ #, StandardForm ] &
    ],
    { },
    SameTest -> MatchQ,
    TestID   -> "ScriptBoxes-PreserveValue-GH#1807"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Tables*)

(* Long tables keep their first rows and drop the rest when the first rows alone use up the length limit: *)
VerificationTest[
    CellToString[ GridBox @ Table[ StringRepeat[ "x", 60 ], 10, 3 ], "MaxCellStringLength" -> 500 ],
    _String? (StringEndsQ[ "\[LeftGuillemet]9 rows removed\[RightGuillemet]" ]),
    SameTest -> MatchQ,
    TestID   -> "GridBox-FirstRowsExceedLimit-GH#1236"
]

VerificationTest[
    CellToString @ GridBox @ Table[ StringRepeat[ "x", 50 ], 10, 100 ],
    _String? (StringEndsQ[ "\[LeftGuillemet]9 rows removed\[RightGuillemet]" ]),
    SameTest -> MatchQ,
    TestID   -> "GridBox-WideTableDefaultLimit-GH#1236"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Backslash Escapes*)

(* Text, chat input and code keep "\n" and "\t" as written, instead of getting a real newline and tab: *)
VerificationTest[
    CellToString @ Cell[ "How do I split on \\n?", "ChatInput" ],
    "How do I split on \\n?",
    SameTest -> MatchQ,
    TestID   -> "BackslashEscapes-ChatInput-GH#1827"
]

VerificationTest[
    CellToString @ Cell[ "Use \\theta here.", "Text" ],
    "Use \\theta here.",
    SameTest -> MatchQ,
    TestID   -> "BackslashEscapes-Text-GH#1827"
]

VerificationTest[
    CellToString @ First @ FormatChatOutput[
        "Use `StringSplit[s, \"\\n\"]`, `\"C:\\\\temp\"` or `C:\\temp`. Type \\n.",
        <| "Status" -> "Finished" |>
    ],
    "Use ``StringSplit[s, \"\\n\"]``, ``\"C:\\\\temp\"`` or ``C:\\temp``. Type \\n.",
    SameTest -> MatchQ,
    TestID   -> "BackslashEscapes-InlineCode-GH#1827"
]

VerificationTest[
    CellToString @ First @ FormatChatOutput[ "```python\nprint(\"a\\nb\\tc\")\n```", <| "Status" -> "Finished" |> ],
    _String? (StringContainsQ[ "print(\"a\\nb\\tc\")" ]),
    SameTest -> MatchQ,
    TestID   -> "BackslashEscapes-CodeBlock-GH#1827"
]

VerificationTest[
    CellToString @ First @ FormatChatOutput[
        "| a | b |\n|---|---|\n| `StringSplit[s, \"\\n\"]` | `C:\\temp` |",
        <| "Status" -> "Finished" |>
    ],
    _String? (StringContainsQ[ #, "StringSplit[s, \"\\n\"]" ] && StringContainsQ[ #, "C:\\temp" ] &),
    SameTest -> MatchQ,
    TestID   -> "BackslashEscapes-Table-GH#1827"
]

VerificationTest[
    CellToString @ Cell[ BoxData @ RowBox @ { "x", "=", "\"C:\\\\temp\"" }, "Input" ],
    "```wl\nx = \"C:\\\\temp\"\n```",
    SameTest -> MatchQ,
    TestID   -> "BackslashEscapes-InputCell-GH#1827"
]

VerificationTest[
    CellToString @ Cell[ BoxData @ RowBox @ { "s", "=", "\"a\\nb\"" }, "Input" ],
    "```wl\ns = \"a\\nb\"\n```",
    SameTest -> MatchQ,
    TestID   -> "BackslashEscapes-InputCellNewline-GH#1827"
]

(* Output cells still show strings on several lines, but leave an escaped backslash alone: *)
VerificationTest[
    CellToString @ Cell[ BoxData[ "\"a\\nb\"" ], "Output" ],
    "```wl\n\"a\nb\"\n```",
    SameTest -> MatchQ,
    TestID   -> "BackslashEscapes-OutputMultilineString-GH#1827"
]

VerificationTest[
    CellToString @ Cell[ BoxData[ "\"C:\\\\temp\"" ], "Output" ],
    "```wl\n\"C:\\\\temp\"\n```",
    SameTest -> MatchQ,
    TestID   -> "BackslashEscapes-OutputEscapedBackslash-GH#1827"
]

VerificationTest[
    CellToString @ Cell[ BoxData[ "\"a\\nb\"" ], "Print" ],
    "```wl\n\"a\nb\"\n```",
    SameTest -> MatchQ,
    TestID   -> "BackslashEscapes-PrintMultilineString-GH#1827"
]

(* Echo cells lose their style before their contents are serialized: *)
VerificationTest[
    CellToString @ Cell[ BoxData[ "\"a\\nb\"" ], "Echo" ],
    "```wl\n>>\n\"a\nb\"\n```",
    SameTest -> MatchQ,
    TestID   -> "BackslashEscapes-EchoMultilineString-GH#1827"
]

VerificationTest[
    CellToString[ Cell[ BoxData[ "\"a\\nb\"" ], "Echo" ], "IncludeXML" -> True ],
    "<cell id='c1' style='Echo'>\n\"a\nb\"\n</cell>",
    SameTest -> MatchQ,
    TestID   -> "BackslashEscapes-EchoCellTagBody-GH#1827"
]

(* Cells inside of an output cell are treated as output too: *)
VerificationTest[
    CellToString @ Cell[ BoxData @ RowBox @ { "{", Cell @ BoxData[ "\"a\\nb\"" ], "}" }, "Output" ],
    "```wl\n{\"a\nb\"}\n```",
    SameTest -> MatchQ,
    TestID   -> "BackslashEscapes-NestedOutputCell-GH#1827"
]

(* A string with linear syntax is read with ToExpression, which already turns escapes into characters: *)
VerificationTest[
    CellToString @ Cell[ BoxData[ "\"C:\\\\temp \\!\\(\\*SuperscriptBox[\\\"x\\\", \\\"2\\\"]\\)\"" ], "Output" ],
    _String? (StringContainsQ[ #, "C:\\temp" ] && StringFreeQ[ #, "\t" ] &),
    SameTest -> MatchQ,
    TestID   -> "BackslashEscapes-StandardFormString-GH#1827"
]

(* A string token shown without its quotes, such as a plain-text entry of a formatted table or a heading, is written as
   the text it shows, so its backslashes and quotes aren't escaped: *)
VerificationTest[
    CellToString @ First @ FormatChatOutput[ "| Name | Path |\n|---|---|\n| a | C:\\Users\\x |", <| "Status" -> "Finished" |> ],
    "| Name | Path       |\n| ---- | ---------- |\n| a    | C:\\Users\\x |",
    SameTest -> MatchQ,
    TestID   -> "BackslashEscapes-TableText-GH#1931"
]

VerificationTest[
    CellToString @ First @ FormatChatOutput[
        "| a | b | c |\n|---|---|---|\n| say \"hi\" | C:\\temp\\new | x\\\"q |",
        <| "Status" -> "Finished" |>
    ],
    "| a        | b           | c    |\n| -------- | ----------- | ---- |\n| say \"hi\" | C:\\temp\\new | x\\\"q |",
    SameTest -> MatchQ,
    TestID   -> "BackslashEscapes-TableTextQuotes-GH#1931"
]

VerificationTest[
    CellToString @ First @ FormatChatOutput[ "## Path C:\\Users\\x\n\nText", <| "Status" -> "Finished" |> ],
    "## Path C:\\Users\\x\n\nText",
    SameTest -> MatchQ,
    TestID   -> "BackslashEscapes-Heading-GH#1931"
]

(* In an output cell, "\n" in such a string is still a line break, but an escaped backslash before "t" isn't a tab: *)
VerificationTest[
    CellToString @ Cell[ BoxData @ StyleBox[ "\"a\\nb C:\\\\temp\"", ShowStringCharacters -> False ], "Output" ],
    "```wl\na\nb C:\\temp\n```",
    SameTest -> MatchQ,
    TestID   -> "BackslashEscapes-OutputHiddenQuotes-GH#1931"
]

(* Text that isn't a string token keeps its backslashes: *)
VerificationTest[
    CellToString @ Cell[ TextData @ { "a ", StyleBox[ "\\\\server", ShowStringCharacters -> False ] }, "Text" ],
    "a \\\\server",
    SameTest -> MatchQ,
    TestID   -> "BackslashEscapes-UnquotedText-GH#1931"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Quotes*)

(* Text that ends or starts with a quote keeps it, unless it's a string token with quotes on both ends: *)
VerificationTest[
    CellToString @ First @ FormatChatOutput[ "| a | b |\n|---|---|\n| **x** \"y\" | 2 |", <| "Status" -> "Finished" |> ],
    "| a         | b |\n| --------- | - |\n| **x** \"y\" | 2 |",
    SameTest -> MatchQ,
    TestID   -> "Quotes-TableTextAfterBold-GH#1994"
]

VerificationTest[
    CellToString @ First @ FormatChatOutput[ "| a | b |\n|---|---|\n| \"**bold**\" | 2 |", <| "Status" -> "Finished" |> ],
    "| a          | b |\n| ---------- | - |\n| \"**bold**\" | 2 |",
    SameTest -> MatchQ,
    TestID   -> "Quotes-TableQuotedBold-GH#1994"
]

VerificationTest[
    CellToString @ First @ FormatChatOutput[
        "| a | b |\n|---|---|\n| [say \"hi\"](https://example.com) | 2 |",
        <| "Status" -> "Finished" |>
    ],
    "| a                               | b |\n| ------------------------------- | - |\n| [say \"hi\"](https://example.com) | 2 |",
    SameTest -> MatchQ,
    TestID   -> "Quotes-TableLinkLabel-GH#1994"
]

VerificationTest[
    CellToString @ First @ FormatChatOutput[ "## Say \"hi\"\n\nText", <| "Status" -> "Finished" |> ],
    "## Say \"hi\"\n\nText",
    SameTest -> MatchQ,
    TestID   -> "Quotes-Heading-GH#1994"
]

VerificationTest[
    CellToString @ First @ FormatChatOutput[ "## \"Hello, World\"\n\nText", <| "Status" -> "Finished" |> ],
    "## \"Hello, World\"\n\nText",
    SameTest -> MatchQ,
    TestID   -> "Quotes-QuotedHeading-GH#1994"
]

VerificationTest[
    CellToString @ First @ FormatChatOutput[ "## **Bold** \"quoted\"\n\nText", <| "Status" -> "Finished" |> ],
    "## **Bold** \"quoted\"\n\nText",
    SameTest -> MatchQ,
    TestID   -> "Quotes-HeadingAfterBold-GH#1994"
]

(* A heading is serialized once, so a backslash before a quote isn't unescaped a second time (prose gives the same): *)
VerificationTest[
    CellToString @ First @ FormatChatOutput[ "## x \\\\\" y\n\nText", <| "Status" -> "Finished" |> ],
    "## x \\\" y\n\nText",
    SameTest -> MatchQ,
    TestID   -> "Quotes-HeadingSerializedOnce-GH#1994"
]

(* A string token with linear syntax is split into pieces, so its quotes are removed before that: *)
VerificationTest[
    CellToString @ Cell[ TextData @ { "a ", StyleBox[ "\"[\!\(x\)]\"", ShowStringCharacters -> False ] }, "Text" ],
    "a [x]",
    SameTest -> MatchQ,
    TestID   -> "Quotes-HiddenStandardFormString-GH#1994"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Output Cells*)

(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::PrivateContextSymbol:: *)

(* An output cell is cut to "MaxOutputCellStringLength", so the InputForm string of a large Tabular in it is built no
   longer than that, with <<n>> in place of what doesn't fit. A Tabular from kernel boxes is atomic, so the ByteCount
   check doesn't shorten it, and its whole string is 236,000 characters, which went to the cache of long strings: *)
VerificationTest[
    Block[
        {
            Wolfram`Chatbook`Serialization`Private`$expressionStringCache     = <| |>,
            Wolfram`Chatbook`Serialization`Private`$longExpressionStringCache = <| |>
        },
        With[
            {
                string = CellToString @ Cell[
                    BoxData @ ToBoxes[ Tabular[ N @ Partition[ Range[ 10000 ], 5 ], { "a", "b", "c", "d", "e" } ] ],
                    "Output"
                ]
            },
            {
                StringContainsQ[ string, "\"ColumnProperties\"" ],
                StringContainsQ[ string, "<<" ~~ DigitCharacter.. ~~ ">>" ],
                Wolfram`Chatbook`Serialization`Private`$longExpressionStringCache
            }
        ]
    ],
    { True, True, <| |> },
    SameTest -> MatchQ,
    TestID   -> "OutputCell-TotalWidth-GH#2042"
]

(* Other cells are not cut to that length: *)
VerificationTest[
    CellToString @ Cell[
        BoxData @ ToBoxes @ Tabular[ N @ Partition[ Range[ 10000 ], 5 ], { "a", "b", "c", "d", "e" } ],
        "Input"
    ],
    _String? (StringContainsQ[ #, "10000." ] && StringFreeQ[ #, "<<" | "\:00ab" ] &),
    SameTest -> MatchQ,
    TestID   -> "OutputCell-TotalWidth-InputCell-GH#2042"
]

(* TotalWidth applies to a Tabular or a TabView over 32 KB (82 KB here), and to other expressions over 256 KB that
   inputFormString doesn't already shorten to Head[...] because they are atomic (a NumericArray of 400 KB here), but not
   to other expressions under 256 KB (a SparseArray of 72 KB here): *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Serialization`Private`$inputFormTotalWidth = 500 },
        StringContainsQ[
            Wolfram`Chatbook`Serialization`Private`inputFormString @ #,
            "<<" ~~ DigitCharacter.. ~~ ">>"
        ] & /@ {
            Tabular[ N @ Partition[ Range[ 10000 ], 5 ], { "a", "b", "c", "d", "e" } ],
            NumericArray[ N @ Range[ 100000 ], "Real32" ],
            SparseArray[ { i_, i_ } -> 1., { 3000, 3000 } ]
        }
    ],
    { True, True, False },
    SameTest -> MatchQ,
    TestID   -> "OutputCell-TotalWidth-Expressions-GH#2042"
]

(* At any width shorter than the whole string, TotalWidth drops short middle parts at every level, such as the
   dimensions of a SparseArray, so other expressions keep the start and the end of the whole string: *)
VerificationTest[
    CellToString @ Cell[ BoxData @ ToBoxes @ SparseArray[ { i_, i_ } -> 1., { 3000, 3000 } ], "Output" ],
    _String? (StringStartsQ[ "```wl\nSparseArray[Automatic, {3000, 3000}, 0., " ]),
    SameTest -> MatchQ,
    TestID   -> "OutputCell-TotalWidth-OtherExpression-GH#2042"
]

(* A width that the head of the expression doesn't fit in gives "-toobig-" (Format::toobig), so the whole string is
   built instead: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Serialization`Private`$inputFormTotalWidth = 10 },
        Wolfram`Chatbook`Serialization`Private`inputFormString @ Tabular[
            N @ Partition[ Range[ 10000 ], 5 ],
            { "a", "b", "c", "d", "e" }
        ]
    ],
    _String? (
        StringStartsQ[ #, "Tabular[" ] && StringContainsQ[ #, "10000." ] && StringFreeQ[ #, "<<" ] &
    ),
    SameTest -> MatchQ,
    TestID   -> "OutputCell-TotalWidth-TooSmall-GH#2042"
]

(* :!CodeAnalysis::EndBlock:: *)
