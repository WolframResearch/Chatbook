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
(*Exact Replacements*)
(* Faster definitions in the formatter that give the same results as the ones they replaced. formatTextString evaluates
   the right-hand sides of $stringFormatRules after the split, and drops a "" at either end as StringSplit does: *)
VerificationTest[
    Wolfram`Chatbook`Formatting`Private`formatTextString /@ { "**```**", "**```** a", "**a _```_**", "a **```** b" },
    { { }, { " a" }, { StyleBox[ "a ", FontWeight -> Bold ] }, { "a ", "", " b" } },
    TestID -> "DeferredRules-EmptyEnds"
]

(* $$mdRow2 matches the same substrings as the old table row pattern, on random strings: *)
VerificationTest[
    Module[ { old, new, strings },
        old = Except[ "\n" ].. ~~ Repeated[ ("|" ~~ Except[ "\n" ]...), { 2, Infinity } ] ~~ EndOfLine;
        new = Wolfram`Chatbook`Formatting`Private`$$mdRow2;
        strings = BlockRandom[ StringJoin /@ RandomChoice[ Characters[ "a ||\n" ], { 500, 12 } ], RandomSeeding -> 1 ];
        SameQ @@ (Union /@ StringPosition[ strings, #, Overlaps -> All ] & /@ { old, new })
    ],
    True,
    TestID -> "TableRow-SameMatches"
]

(* A fenced table with text after it fails to match right away. When the rows could backtrack, this ran into the recursion
   limit from about 15 rows on (RegularExpression::maxrec, about 150 ms), as did every update of a streaming table that
   ended in the middle of a row: *)
VerificationTest[
    StringMatchQ[
        "| a | b |\n|---|---|\n" <> StringRepeat[ "| 1 | 2 |\n", 100 ] <> # & /@ { "| 3", "text" },
        Wolfram`Chatbook`Formatting`Private`$$mdFencedTable
    ],
    { True, False },
    TestID -> "FencedTable-NoBacktracking"
]

(* A 10 KB line with bold text formats in well under a second (it took about 4 s with the old definitions): *)
VerificationTest[
    First @ AbsoluteTiming @ FormatChatOutput @ StringRepeat[ "some words **bold** and more words ", 300 ],
    _? (LessThan[ 1 ]),
    SameTest -> MatchQ,
    TestID   -> "LongLine-Timing"
]

(* The search for bold text stops right away if it has no end, as while it streams, because the pattern can't backtrack.
   With backtracking, it ran into the recursion limit (RegularExpression::maxrec, about 180 ms): *)
VerificationTest[
    First @ AbsoluteTiming @ StringFreeQ[
        "**" <> StringRepeat[ "bold with `code`, $$x^2$$ and *italic* ", 100 ],
        Wolfram`Chatbook`Formatting`Private`$$bold
    ],
    _? (LessThan[ 0.1 ]),
    SameTest -> MatchQ,
    TestID   -> "UnclosedBold-Timing-GH#764"
]

(* $$...$$ math ends at the next "$$". With a greedy pattern, the condition of the math rules was tested at every "$$"
   back from the end of the text, which took over a second for 500 inline spans (it now takes a few milliseconds): *)
VerificationTest[
    With[ { pattern = Wolfram`Chatbook`Formatting`Private`$$dollarDisplayMath },
        First @ AbsoluteTiming @ StringSplit[
            StringRepeat[ "The point $$x_1 + y^2 = 1$$ is on the curve. ", 500 ],
            pattern /; StringFreeQ[ Wolfram`Chatbook`Formatting`Private`math, "$$" ] :> 0
        ]
    ],
    _? (LessThan[ 0.2 ]),
    SameTest -> MatchQ,
    TestID   -> "DisplayMath-Timing"
]

(* almostCertainlyWLCodeQ only tests the text before the first "[", whitespace, "-" or ":" as a System name. The old
   definition tested every prefix of up to 50 characters: *)
VerificationTest[
    Module[ { oldQ, inputs },
        oldQ[ wl_, inline_ ] := TrueQ @ Or[
            If[ TrueQ @ inline, StringContainsQ, StringStartsQ ][ wl, "\[FreeformPrompt]" ],
            StringMatchQ[
                wl,
                (name: Repeated[ _, { 1, 50 } ] /; Wolfram`Chatbook`Formatting`Private`systemNameQ @ name) ~~
                    Alternatives[ "[" ~~ ___ ~~ "]", Shortest[ WhitespaceCharacter... ] ~~ ("->"|":>") ~~ __ ]
            ],
            TrueQ @ inline && StringMatchQ[ wl, "\"" ~~ ___ ~~ "\"" ]
        ];
        inputs = Join[
            Tuples @ { Flatten @ Outer[ StringJoin, Names[ "System`*" ], { "[x]", " -> 1", ":>x" } ], { False } },
            Tuples @ { { "", "[x]", "Plus", "Plus[", "Plus[x", "Plus[x] y", "Plus [x]", "Plus->1", "Plus\t:> 1",
                "Plus\n-> 1", "Plus->", "Plus-1", "Plus:x", "Plus::usage", "plus[x]", "System`Plus[x]", "`Plus[x]",
                "Plu*[x]", "Plus@x", "f[Plus[x]]", "Plus[x][y]", "x -> Plus", "NotASystemName[x]", "\[Pi][x]",
                "$Line -> 1", StringRepeat[ "a", 60 ] <> "[x]", StringRepeat[ "Plus", 13 ] <> "[x]", "Sin[x]-1",
                "\[FreeformPrompt] x", "x \[FreeformPrompt]", "\"Plus\"", "\"Plus\"[x]" }, { True, False } }
        ];
        Select[ inputs, oldQ @@ # =!= Wolfram`Chatbook`Formatting`Private`almostCertainlyWLCodeQ @@ # & ]
    ],
    { },
    TestID -> "AlmostCertainlyWLCodeQ-SameAsBefore"
]

(* :!CodeAnalysis::EndBlock:: *)
