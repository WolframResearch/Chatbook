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
(*GenerateChatTitle*)

(* Chats that don't use LLMKit send title requests to OpenAI directly. Titles used to fail there for every chat once
   OpenAI retired the model they were generated with (gpt-4.1-nano), which mocked tests can't notice: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`$llmKit = False },
        GenerateChatTitle @ {
            <| "Role" -> "User"     , "Content" -> "What is the 1000th prime number?" |>,
            <| "Role" -> "Assistant", "Content" -> "The 1000th prime number is 7919." |>
        }
    ],
    _String? (StringLength @ # > 0 &),
    SameTest       -> MatchQ,
    TimeConstraint -> 120,
    TestID         -> "GenerateChatTitle-OpenAI"
]

(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::PrivateContextSymbol:: *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*postProcessChatTitle*)

(* The length of a title is its number of characters, in any script: *)
VerificationTest[
    Wolfram`Chatbook`ChatTitle`Private`postProcessChatTitle[ 50, #, <| "StatusCode" -> 200 |> ] & /@ {
        "Plotting Sine and Cosine Functions with Fixed Axes",
        "Plotting Sine and Cosine Functions with Custom Axes",
        (* "Solving differential equations" in Russian (34 characters): *)
        "\:0420\:0435\:0448\:0435\:043d\:0438\:0435 \:0434\:0438\:0444\:0444\:0435\:0440\:0435\:043d\:0446\:0438\:0430\:043b\:044c\:043d\:044b\:0445 \:0443\:0440\:0430\:0432\:043d\:0435\:043d\:0438\:0439"
    },
    {
        "Plotting Sine and Cosine Functions with Fixed Axes",
        Failure[ "TitleLength", _ ],
        _String? (StringLength @ # === 34 &)
    },
    SameTest -> MatchQ,
    TestID   -> "PostProcessChatTitle-Length"
]

(* Embedded boxes in a title are text: *)
VerificationTest[
    Wolfram`Chatbook`ChatTitle`Private`postProcessChatTitle[
        50,
        "Plotting \!\(\*SuperscriptBox[x, 2]\)",
        <| "StatusCode" -> 200 |>
    ],
    "Plotting \\!\\(\\*SuperscriptBox[x, 2]\\)",
    SameTest -> MatchQ,
    TestID   -> "PostProcessChatTitle-Linear-Syntax"
]

(* :!CodeAnalysis::EndBlock:: *)
