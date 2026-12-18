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
(*Summary requests*)
(* Counting one token per character makes the budget independent of the model and the estimator. *)
$settings = <|
    "Model"                -> <| "Service" -> "OpenAI", "Name" -> "gpt-5.4" |>,
    "Authentication"       -> "LLMKit",
    "Tokenizer"            -> Characters,
    "MaxContextTokens"     -> 4000,
    "TokenBudgetMultiplier" -> 1
|>;

$system = <| "Role" -> "System", "Content" -> "System instructions" |>;
$user = <| "Role" -> "User", "Content" -> "Continue the analysis." |>;
$notebook = <| "Role" -> "System", "Content" -> "Original notebook", "NotebookContext" -> True, "Temporary" -> True |>;
$history = {
    $system,
    <| "Role" -> "User", "Content" -> "Start here." |>,
    $notebook,
    <| "Role" -> "Assistant", "Content" -> StringRepeat[ "some earlier work ", 200 ] |>,
    $user
};

compact[ messages_, settings_: $settings ] := Wolfram`Chatbook`Common`compactContext[ settings, messages ];

withSummary // Attributes = { HoldFirst };
withSummary[ eval_ ] := Block[
    {
        Wolfram`Chatbook`Common`$compactChatContext = True,
        Wolfram`Chatbook`ChatMessages`Private`$contextSummaries = <| |>,
        Wolfram`Chatbook`Common`$headlessChat = False,
        (* Simulate a front end with an older Chatbook that lacks the new label. *)
        Wolfram`Chatbook`Common`trRaw = ($Failed &),
        Wolfram`Chatbook`Common`$progressContainer = HoldComplete @ display,
        Wolfram`Chatbook`Common`llmSynthesize,
        display = "pending tool call", seen = { }, result = "Previous work complete."
    },
    Wolfram`Chatbook`Common`llmSynthesize[ prompt_, config_, ___ ] := (
        AppendTo[ seen, { prompt, config, display } ];
        result
    );
    eval
];

VerificationTest[
    withSummary @ Module[ { first, again, edited },
        first = compact @ $history;
        again = compact @ Append[ Most @ $history, <| "Role" -> "User", "Content" -> "New question" |> ];
        edited = compact @ ReplacePart[ $history, { 2, "Content" } -> "Revised task" ];
        {
            first[[ { 1, 2, -1 } ]] === { $system, $notebook, $user },
            Most @ first === Most @ again,
            Length @ seen,
            StringContainsQ[ seen[[ 2, 1 ]], "Revised task" ],
            seen[[ 1, 2, "Model" ]] === $settings[ "Model" ],
            seen[[ 1, 2, "Authentication" ]],
            MatchQ[ seen[[ 1, 3 ]], _Deploy ] && ! FreeQ[ seen[[ 1, 3 ]], "Compacting conversation history" ],
            display
        }
    ],
    { True, True, 2, True, True, "LLMKit", True, "pending tool call" },
    SameTest -> SameQ,
    TestID   -> "Compaction-ReuseEditAndProgress-GH#2131"
]

VerificationTest[
    withSummary @ Module[ { request },
        result = Failure[ "TimedOut", <| |> ];
        request = compact @ $history;
        {
            StringStartsQ[ request[[ 3, "Content" ]], "Excerpts from earlier conversation" ],
            Last @ request === $user,
            Total[ StringLength /@ Lookup[ request, "Content" ] ] <= 3400,
            display
        }
    ],
    { True, True, True, "pending tool call" },
    SameTest -> SameQ,
    TestID   -> "Compaction-FailedSummaryRestoresDisplay-GH#2131"
]

VerificationTest[
    withSummary @ Module[ { short = { $system, $user }, unlimited },
        unlimited = <| $settings, "MaxContextTokens" -> Infinity |>;
        { compact @ short === short, compact[ $history, unlimited ] === $history, seen }
    ],
    { True, True, { } },
    SameTest -> SameQ,
    TestID   -> "Compaction-NoRequestWhenHistoryFits-GH#2131"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Custom submissions*)
VerificationTest[
    withSummary @ Module[ { custom, request },
        custom = <| $settings, "ProcessingFunctions" -> <| "ChatSubmit" -> (Null &) |> |>;
        request = compact[ $history, custom ];
        { StringStartsQ[ request[[ 3, "Content" ]], "Excerpts from earlier conversation" ], seen }
    ],
    { True, { } },
    SameTest -> SameQ,
    TestID   -> "Compaction-DoesNotBypassCustomSubmit-GH#2131"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Tool loop*)
VerificationTest[
    withSummary @ Module[ { calls, live, response, request },
        calls = "/wl\n1+1\n/exec\nRESULT\n" <> StringRepeat[ "data ", 900 ] <> "\nENDRESULT(abcdefghi)\n\n";
        live = <| "Role" -> "Assistant", "Content" -> calls <> "/wl\n2+3\n/exec", "ToolRequest" -> True |>;
        response = <| "Role" -> "User", "Content" -> "5", "ToolResponse" -> True |>;
        request = compact @ { $system, $user, live, response };
        {
            StringContainsQ[ seen[[ 1, 1 ]], "ENDRESULT(abcdefghi)" ],
            Take[ request, -3 ] === { $user, <| live, "Content" -> "\n\n/wl\n2+3\n/exec" |>, response },
            Length @ seen
        }
    ],
    { True, True, 1 },
    SameTest -> SameQ,
    TestID   -> "Compaction-CompleteToolExchanges-GH#2131"
]

VerificationTest[
    withSummary @ Module[ { call, response, request },
        call = <| "Role" -> "Assistant", "Content" -> "batch", "ToolRequest" -> True |>;
        response = <| "Role" -> "Tool", "Content" -> "", "ToolResponse" -> True,
            "ToolResponses" -> { <| "Output" -> StringRepeat[ "a", 2000 ] |>, <| "Output" -> StringRepeat[ "b", 2000 ] |> }
        |>;
        request = compact @ { $system, $user, call, response };
        {
            FreeQ[ request, KeyValuePattern[ "ToolResponse"|"ToolRequest" -> True ] ],
            Last @ request === $user,
            StringContainsQ[ seen[[ 1, 1 ]], "aaaa" ~~ ___ ~~ "bbbb" ]
        }
    ],
    { True, True, True },
    SameTest -> SameQ,
    TestID   -> "Compaction-OversizedBatch-GH#2131"
]

(* :!CodeAnalysis::EndBlock:: *)
