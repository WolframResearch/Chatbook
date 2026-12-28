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
    Context @ GenerateLLMConfiguration,
    "Wolfram`Chatbook`",
    SameTest -> MatchQ,
    TestID   -> "GenerateLLMConfigurationContext"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*GenerateLLMConfiguration*)
(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::PrivateContextSymbol:: *)
VerificationTest[
    config = Quiet[ GenerateLLMConfiguration[ ], LLMServices`Defaults`Private`LLMFunctions::llmrstrt ],
    HoldPattern @ LLMConfiguration[ _Association? AssociationQ, ___ ],
    SameTest -> MatchQ,
    TestID   -> "NoArgs"
]
(* :!CodeAnalysis::EndBlock:: *)

VerificationTest[
    SelectFirst[ config[ "Prompts" ], StringQ ],
    _String? (StringContainsQ[ "Wolfram AI Assistant" ]),
    SameTest -> MatchQ,
    TestID   -> "NoArgs-Prompt"
]

VerificationTest[
    SelectFirst[ GenerateLLMConfiguration[ "NotebookAssistant" ][ "Prompts" ], StringQ ],
    _String? (StringContainsQ[ "Notebook Assistant" ]),
    SameTest -> MatchQ,
    TestID   -> "Named-Prompt-1"
]

VerificationTest[
    SelectFirst[ GenerateLLMConfiguration[ "Birdnardo" ][ "Prompts" ], StringQ ],
    _String? (StringContainsQ[ "Birdnardo" ]),
    SameTest -> MatchQ,
    TestID   -> "Named-Prompt-2"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Tools*)
(* The persona requests the resource-function-authoring skill, which adds the skill tool and can need notebook editing
   (see Skills.wlt), and FileReader is only available from 15.1 on: *)
VerificationTest[
    Sort @ Map[
        #[ "Data" ][ "CanonicalName" ] &,
        GenerateLLMConfiguration[ "NotebookAssistant", <| "NotebookEditing" -> True |> ][ "Tools" ]
    ],
    {
        "ActivateSkill",
        "CreateNotebook",
        "DocumentationLookup",
        "DocumentationSearcher",
        If[ $VersionNumber >= 15.1, "FileReader", Nothing ],
        "WebFetcher",
        "WolframAlpha",
        "WolframLanguageEvaluator"
    },
    SameTest -> MatchQ,
    TestID   -> "Named-Tools"
]

VerificationTest[
    Map[
        #[ "Data" ][ "CanonicalName" ] &,
        GenerateLLMConfiguration[
            "NotebookAssistant",
            <| "NotebookEditing" -> True, "Tools" -> { "WebSearcher" } |>
        ][ "Tools" ]
    ],
    { "WebSearcher", "ActivateSkill" },
    SameTest -> MatchQ,
    TestID   -> "Named-Tools-Filtered"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Model/Service*)
VerificationTest[
    model = GenerateLLMConfiguration[ "NotebookAssistant" ][ "Model" ],
    KeyValuePattern[ "Authentication" -> "LLMKit" ],
    SameTest -> MatchQ,
    TestID   -> "Model"
]

VerificationTest[
    model[ "Service" ],
    _String? (StringStartsQ[ "LLMKit" ]),
    SameTest -> MatchQ,
    TestID   -> "Model-Service"
]

VerificationTest[
    model[ "Name" ],
    _String,
    SameTest -> MatchQ,
    TestID   -> "Model-Name"
]

(* Configurations are used for chat completions requests (e.g. by LLMSynthesize), so their default model is not one
   that needs the responses endpoint for its tools, even when a chat would use that model. gpt-6.1-sol isn't a
   preferred LLMKit model yet, so it's added here: *)
(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::PrivateContextSymbol:: *)
VerificationTest[
    Block[
        {
            Wolfram`Chatbook`Common`$responsesAPIAvailable = True,
            Wolfram`Chatbook`Models`Private`$llmKitPreferredModels = <| "Pro" -> { "gpt-6.1-sol", "gpt-5.4" } |>,
            Wolfram`Chatbook`Common`getLLMKitInfo = Function[
                <|
                    "accessLevel"     -> "Pro",
                    "availableModels" -> {
                        <| "model" -> "gpt-5.4"    , "type" -> "ChatCompletion" |>,
                        <| "model" -> "gpt-6.1-sol", "type" -> "ChatCompletion" |>
                    }
                |>
            ]
        },
        {
            Wolfram`Chatbook`Models`Private`defaultLLMKitModelName[ ],
            GenerateLLMConfiguration[ "NotebookAssistant" ][ "Model" ][ "Name" ]
        }
    ],
    { "gpt-6.1-sol", "gpt-5.4" },
    SameTest -> MatchQ,
    TestID   -> "Model-Name-ChatCompletions"
]
(* :!CodeAnalysis::EndBlock:: *)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Error Handling*)
VerificationTest[
    GenerateLLMConfiguration[ "DoesNotExist" ],
    Failure[ "GenerateLLMConfiguration::PersonaNotFound", _ ],
    { GenerateLLMConfiguration::PersonaNotFound },
    SameTest -> MatchQ,
    TestID   -> "Error-1"
]