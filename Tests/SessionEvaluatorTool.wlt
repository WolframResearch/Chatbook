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
(*Definitions*)

(* The evaluator tool's description says where its code runs, which depends on the tool's "Method" option (see
   sessionEvaluatorTool). *)
VerificationTest[
    $evaluatorTool = $DefaultTools[ "WolframLanguageEvaluator" ];

    kernelInDescription[ text_String ] := StringCases[
        text,
        "Evaluate Wolfram Language code for the user in " ~~ kernel: Except[ "." ].. ~~ "." :> kernel
    ];

    (* The resolved tool method of a chat, and the kernels that its request says the evaluator uses: in the tools for the
       service, or in the tool listing of the system prompt for the other tool methods. *)
    requestData[ settings_Association ] := Wolfram`Chatbook`Common`withChatState @ Module[ { resolved, prompt, tools },
        resolved = Wolfram`Chatbook`Common`resolveAutoSettings @ Wolfram`Chatbook`Common`mergeChatSettings @ {
            Wolfram`Chatbook`Common`$defaultChatSettings,
            <|
                "LLMEvaluator"     -> "NotebookAssistant",
                "Model"            -> <| "Service" -> "OpenAI", "Name" -> "gpt-4o" |>,
                "HybridToolMethod" -> False,
                "PromptGenerators" -> { },
                settings
            |>
        };
        prompt = Block[ { $CurrentChatSettings = resolved },
            First[ Wolfram`Chatbook`Common`constructMessages[ resolved, { Cell[ "Hello", "ChatInput" ] } ] ][ "Content" ]
        ];
        tools = Lookup[ Wolfram`Chatbook`Common`makeLLMConfiguration[ resolved ][ "Data" ], "Tools" ];
        <|
            "ToolMethod" -> resolved[ "ToolMethod" ],
            "Prompt"     -> kernelInDescription @ prompt,
            "Service"    -> Flatten @ Cases[ tools, tool_LLMTool :> kernelInDescription @ tool[ "Description" ] ]
        |>
    ];

    evaluatorMethod[ method_ ] := <| "ToolOptions" -> <| "WolframLanguageEvaluator" -> <| "Method" -> method |> |> |>;

    $evaluatorTool,
    _LLMTool,
    SameTest -> MatchQ,
    TestID   -> "Definitions"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Requests*)
VerificationTest[
    requestData @ <| evaluatorMethod @ #, "ToolMethod" -> "Service" |> & /@ { Automatic, "Local", "Session", None },
    {
        KeyValuePattern @ { "Prompt" -> { }, "Service" -> { "a separate kernel" } },
        KeyValuePattern @ { "Prompt" -> { }, "Service" -> { "a separate kernel" } },
        KeyValuePattern @ { "Prompt" -> { }, "Service" -> { "their kernel" } },
        KeyValuePattern @ { "Prompt" -> { }, "Service" -> { "their kernel" } }
    },
    SameTest -> MatchQ,
    TestID   -> "ServiceTools-GH#2170"
]

(* The "Simple" tool method is only used if all tools are the default ones, so the evaluator that is selected must not
   change with its description: *)
VerificationTest[
    requestData @ <| evaluatorMethod @ #, "ToolMethod" -> Automatic |> & /@ { Automatic, "Session" },
    {
        KeyValuePattern @ { "ToolMethod" -> "Simple", "Prompt" -> { "a separate kernel" }, "Service" -> { } },
        KeyValuePattern @ { "ToolMethod" -> "Simple", "Prompt" -> { "their kernel" }, "Service" -> { } }
    },
    SameTest -> MatchQ,
    TestID   -> "SimpleToolListing-GH#2170"
]

(* The settings of the Notebook Assistant's window and sidebar: *)
VerificationTest[
    requestData @ <| KeyTake[ #, "ToolOptions" ], "ToolMethod" -> "Service" |> & /@ {
        Wolfram`Chatbook`ChatModes`Common`$notebookAssistanceWorkspaceSettings,
        Wolfram`Chatbook`NotebookAssistanceSidebarSettings[ ]
    },
    { KeyValuePattern[ "Service" -> { "their kernel" } ], KeyValuePattern[ "Service" -> { "their kernel" } ] },
    SameTest -> MatchQ,
    TestID   -> "NotebookAssistance-GH#2170"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Other Tools*)

(* Only the built-in evaluator gets the other description, not another version of it (e.g. from a persona): *)
VerificationTest[
    With[
        {
            tools = {
                LLMTool[ { "wolfram_language_evaluator", "My own evaluator" }, { "code" -> "String" }, #code & ],
                $DefaultTools[ "WolframAlpha" ]
            }
        },
        Block[ { Wolfram`Chatbook`Common`$toolOptions = evaluatorMethod[ "Session" ][ "ToolOptions" ] },
            Wolfram`Chatbook`Common`sessionEvaluatorTool /@ tools === tools
        ]
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "OtherTools-GH#2170"
]

(* :!CodeAnalysis::EndBlock:: *)
