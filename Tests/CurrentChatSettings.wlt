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

VerificationTest[
    Context @ CurrentChatSettings,
    "Wolfram`Chatbook`",
    SameTest -> MatchQ,
    TestID   -> "CurrentChatSettingsContext"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*CurrentChatSettings*)
VerificationTest[
    CurrentChatSettings[ ],
    KeyValuePattern[ (Rule|RuleDelayed)[ "Model", _ ] ],
    SameTest -> MatchQ,
    TestID   -> "CurrentChatSettings"
]

VerificationTest[
    CurrentChatSettings[ "Model" ],
    KeyValuePattern @ { "Service" -> _String, "Name" -> _String | Automatic } | _String | Automatic,
    SameTest -> MatchQ,
    TestID   -> "CurrentChatSettings-Model"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Scoped*)
VerificationTest[
    UsingFrontEnd @ CurrentChatSettings[ $FrontEnd, "Model" ],
    KeyValuePattern @ { "Service" -> _String, "Name" -> _String | Automatic } | _String | Automatic,
    SameTest -> MatchQ,
    TestID   -> "CurrentChatSettings-FrontEnd"
]

VerificationTest[
    UsingFrontEnd @ CurrentChatSettings[ $FrontEndSession, "Model" ],
    KeyValuePattern @ { "Service" -> _String, "Name" -> _String | Automatic } | _String | Automatic,
    SameTest -> MatchQ,
    TestID   -> "CurrentChatSettings-FrontEndSession"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Notebook Settings*)
VerificationTest[
    WithTestNotebook[
        CurrentChatSettings[ $TestNotebook, "Model" ],
        { "Model" -> "MyModelName" }
    ],
    "MyModelName",
    SameTest -> MatchQ,
    TestID   -> "CurrentChatSettings-Notebooks"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Chat Blocks*)
VerificationTest[
    If[ StringQ @ Environment[ "GITHUB_ACTIONS" ],
        Missing[ "TestSkipped" ],
        WithTestNotebook[
            CurrentChatSettings[ #, "Model" ] & /@ Cells @ $TestNotebook,
            { { "Hello", { Delimiter, "Model" -> "BlockModel" }, "Hello2" } }
        ]
    ],
    Alternatives[
        Missing[ "TestSkipped" ],
        {
            Except[ "BlockModel", KeyValuePattern @ { "Service" -> _String, "Name" -> _String | Automatic } ],
            "BlockModel",
            "BlockModel"
        }
    ],
    SameTest -> MatchQ,
    TestID   -> "CurrentChatSettings-ChatBlocks"
]

VerificationTest[
    If[ StringQ @ Environment[ "GITHUB_ACTIONS" ],
        Missing[ "TestSkipped" ],
        WithTestNotebook[
            CurrentChatSettings[ #, "Model" ] & /@ Cells @ $TestNotebook,
            { { "Hello", { Delimiter, "Model" -> "BlockModel" }, "Hello2" }, "Model" -> "NotebookModel" }
        ]
    ],
    Missing[ "TestSkipped" ] | { "NotebookModel", "BlockModel", "BlockModel" },
    SameTest -> MatchQ,
    TestID   -> "CurrentChatSettings-ChatBlocks-NotebookModel"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Regression Tests*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*#426*)
(* Without a cell argument, the scope is the front end and not the evaluation cell, so that it also works where there is
   no evaluation cell (e.g. in a docked cell). There's none either when a kernel started from a script uses a front end
   (as in CI): *)
VerificationTest[
    UsingFrontEnd @ CurrentChatSettings[ "Model" ],
    KeyValuePattern @ { "Service" -> _String, "Name" -> _String | Automatic } | _String | Automatic,
    SameTest -> MatchQ,
    TestID   -> "CurrentChatSettings-Regression#426"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*#592*)
VerificationTest[
    If[ StringQ @ Environment[ "GITHUB_ACTIONS" ],
        Missing[ "TestSkipped" ],
        CloudEvaluate[ CurrentChatSettings[ "Model" ] ]
    ],
    Except[ _? FailureQ ],
    SameTest -> MatchQ,
    TestID   -> "CurrentChatSettings-Regression#592"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*#1173*)
(* A model name without a service is an OpenAI model: *)
VerificationTest[
    Wolfram`Chatbook`Common`resolveAutoSettings[
        <| Wolfram`Chatbook`Common`$defaultChatSettings, "Model" -> "gpt-4" |>
    ][ "Model" ],
    KeyValuePattern @ { "Service" -> "OpenAI", "Name" -> "gpt-4", "ResolvedModel" -> True },
    SameTest -> MatchQ,
    TestID   -> "ResolveAutoSettings-StringModel-GH#1173"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*#1838*)
(* An explicit "Model" -> Automatic resolves the same as an unset "Model" ($DefaultModel). The LLM Kit info is stubbed
   as if not signed in, so the test doesn't send an LLM Kit request, which tries to sign in without credentials
   (GH#1967): *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`getLLMKitInfo = None & },
        {
            Wolfram`Chatbook`Common`resolveAutoSettings[
                <| Wolfram`Chatbook`Common`$defaultChatSettings, "Model" -> Automatic |>
            ][ "Model" ],
            Wolfram`Chatbook`Common`resolveAutoSettings[ Wolfram`Chatbook`Common`$defaultChatSettings ][ "Model" ]
        }
    ],
    { model_Association, model_ },
    SameTest -> MatchQ,
    TestID   -> "ResolveAutoSettings-AutomaticModel-GH#1838"
]

VerificationTest[
    Block[ { Wolfram`Chatbook`$DefaultModel = "gpt-4o" },
        Wolfram`Chatbook`Common`resolveAutoSettings[
            <| Wolfram`Chatbook`Common`$defaultChatSettings, "Model" -> Automatic |>
        ][ "Model" ]
    ],
    KeyValuePattern @ { "Service" -> "OpenAI", "Name" -> "gpt-4o", "ResolvedModel" -> True },
    SameTest -> MatchQ,
    TestID   -> "ResolveAutoSettings-AutomaticModel-StringDefault-GH#1838"
]

VerificationTest[
    Block[ { Wolfram`Chatbook`$DefaultModel = { "OpenAI", "gpt-4o" } },
        Wolfram`Chatbook`Common`resolveAutoSettings[
            <| Wolfram`Chatbook`Common`$defaultChatSettings, "Model" -> Automatic |>
        ][ "Model" ]
    ],
    KeyValuePattern @ { "Service" -> "OpenAI", "Name" -> "gpt-4o", "ResolvedModel" -> True },
    SameTest -> MatchQ,
    TestID   -> "ResolveAutoSettings-AutomaticModel-ListDefault-GH#1838"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*#1750*)
(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::PrivateContextSymbol:: *)
(* An Ollama model with an Automatic name has no specific model to query for its context length: *)
VerificationTest[
    Wolfram`Chatbook`Settings`Private`autoMaxContextTokens @ <|
        "Model" -> <| "Service" -> "Ollama", "Name" -> Automatic |>
    |>,
    _Integer? Positive,
    SameTest -> MatchQ,
    TestID   -> "AutoMaxContextTokens-OllamaAutomaticModel-GH#1750"
]
(* :!CodeAnalysis::EndBlock:: *)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*MaxToolResponses*)
(* An Automatic "MaxToolResponses" is 25 with prompt cache optimization and 5 without. An Automatic
   "PromptCacheOptimization" is resolved first (True for OpenAI models, False for Anthropic models). An explicit
   "MaxToolResponses" is kept: *)
VerificationTest[
    Function[
        Wolfram`Chatbook`Common`resolveAutoSettings[
            <| Wolfram`Chatbook`Common`$defaultChatSettings, # |>
        ][ "MaxToolResponses" ]
    ] /@ {
        <| "Model" -> { "OpenAI", "gpt-4o" } |>,
        <| "Model" -> { "Anthropic", "claude-sonnet-4-5" } |>,
        <| "Model" -> { "Anthropic", "claude-sonnet-4-5" }, "PromptCacheOptimization" -> True |>,
        <| "Model" -> { "OpenAI", "gpt-4o" }, "PromptCacheOptimization" -> False |>,
        <| "Model" -> { "OpenAI", "gpt-4o" }, "MaxToolResponses" -> 7 |>
    },
    { 25, 5, 25, 5, 7 },
    SameTest -> SameQ,
    TestID   -> "ResolveAutoSettings-MaxToolResponses"
]
