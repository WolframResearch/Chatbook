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
(*Results as Text*)
VerificationTest[
    Wolfram`Chatbook`Tools`Private`nestKeySequences @ {
        { "a", "b" }         -> 1,
        { "a", "Data", 2 }   -> Hold[ 1 + 1 ],
        { "c" }              -> <| "d" -> 2 |>,
        { "a", "Data", 1 }   -> { 3 }
    },
    <| "a" -> <| "b" -> 1, "Data" -> <| 2 -> Hold[ 1 + 1 ], 1 -> { 3 } |> |>, "c" -> <| "d" -> 2 |> |>,
    TestID -> "NestKeySequences"
]

(* The data that WolframAlpha gives for a query has a rule for each property of each pod (with index 0) and subpod: *)
VerificationTest[
    Wolfram`Chatbook`Tools`Private`wolframAlphaToolEvaluate0[
        "test",
        False,
        {
            { { "Input", 0 }, "Title" }      -> "Input interpretation",
            { { "Input", 1 }, "Plaintext" }  -> "population of France",
            { { "Input", 1 }, "Cell" }       -> Cell[ "not used" ],
            { { "Result", 0 }, "Title" }     -> "Results",
            { { "Result", 1 }, "Plaintext" } -> "66.4 million people",
            { { "Result", 2 }, "Plaintext" } -> "(2023 estimate)"
        }
    ],
    text_String /; StringMatchQ[
        text,
        "# Input interpretation\n" ~~ __ ~~ "# Results\n" ~~ __ ~~ "66.4 million people" ~~ __ ~~ "(2023 estimate)" ~~ ___
    ] && StringFreeQ[ text, "not used" ],
    SameTest -> MatchQ,
    TestID   -> "WolframAlpha-Result-Text"
]

(* :!CodeAnalysis::EndBlock:: *)
