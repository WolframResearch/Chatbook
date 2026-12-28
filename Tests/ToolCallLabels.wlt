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

(* Tool call labels: the model gives each call of some built-in tools ("LabelFunction" -> Automatic) a short title,
   which is shown in the tool call's header (see Source/Chatbook/Tools/ToolCallLabels.wl). *)
VerificationTest[
    $evaluatorTool = $DefaultTools[ "WolframLanguageEvaluator" ];
    $alphaTool     = $DefaultTools[ "WolframAlpha" ];
    $userTool      = LLMTool[ { "user_tool", "A user tool" }, { "x" -> "String" }, #x & ];
    $labelUserTool = LLMTool[ { "label_tool", "A user tool with its own label" }, { "label" -> "String" }, #label & ];

    (* Labels are used unless the "ToolCallLabels" base prompt is excluded (headless chats, unformatted output, exported
       configurations, the "ToolCallLabels" setting). Tests that depend on it say so, since a test file that runs before
       this one in the same kernel (as CI runs them) can leave $excludedBasePrompts set: *)
    SetAttributes[ withLabels, HoldRest ];
    withLabels[ labels_, eval_ ] := Block[
        { Wolfram`Chatbook`Common`$excludedBasePrompts = If[ TrueQ @ labels, { }, { "ToolCallLabels" } ] },
        eval
    ];

    schemaProperties[ tool_ ] := Keys @ tool[ "JSONSchema" ][ "properties" ];

    (* The system prompt of a Notebook Assistant chat with gpt-4o: *)
    systemPrompt[ settings_Association ] := Wolfram`Chatbook`Common`withChatState @ Module[ { resolved },
        resolved = Wolfram`Chatbook`Common`resolveAutoSettings @ Wolfram`Chatbook`Common`mergeChatSettings @ {
            Wolfram`Chatbook`Common`$defaultChatSettings,
            <|
                "LLMEvaluator"     -> "CodeAssistant",
                "Model"            -> <| "Service" -> "OpenAI", "Name" -> "gpt-4o" |>,
                "PromptGenerators" -> { },
                settings
            |>
        };
        Block[ { $CurrentChatSettings = resolved },
            First[ Wolfram`Chatbook`Common`constructMessages[ resolved, { Cell[ "Hello", "ChatInput" ] } ] ][ "Content" ]
        ]
    ];

    $labelPromptText = "Some tools take a label for each call";

    nativeCallText[ method_String, request_ ] := Block[
        {
            Wolfram`Chatbook`$ChatHandlerData         = <| "ChatNotebookSettings" -> <| "ToolMethod" -> method |> |>,
            Wolfram`Chatbook`Common`$receivedToolCall = False
        },
        Wolfram`Chatbook`LLMUtilities`Private`toolRequestToString @ request
    ];

    { $evaluatorTool, $alphaTool, $userTool, $labelUserTool },
    { _LLMTool, _LLMTool, _LLMTool, _LLMTool },
    SameTest -> MatchQ,
    TestID   -> "Definitions"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Tool Definitions*)

(* Labelled tools get an optional "label" parameter, first, so that models write it before the other arguments: *)
VerificationTest[
    withLabels[ True,
        With[ { labelled = Wolfram`Chatbook`Common`labelledTool @ $evaluatorTool },
            {
                schemaProperties @ labelled,
                labelled[ "JSONSchema" ][ "required" ],
                schemaProperties @ Wolfram`Chatbook`Common`labelledTool @ $alphaTool
            }
        ]
    ],
    { { "label", "code" }, { "code" }, { "label", "query", "steps" } },
    SameTest -> MatchQ,
    TestID   -> "LabelledTool-Schema"
]

(* User tools are not labelled, since the base prompt about labels could confuse a "label" parameter of their own, and
   neither are built-in tools without "LabelFunction" -> Automatic, or any tool when labels are not used: *)
VerificationTest[
    {
        withLabels[ True, Wolfram`Chatbook`Common`labelledTool /@ { $userTool, $labelUserTool } ] === { $userTool, $labelUserTool },
        withLabels[ True, Wolfram`Chatbook`Common`labelledTool @ $DefaultTools[ "DocumentationLookup" ] ] === $DefaultTools[ "DocumentationLookup" ],
        withLabels[ False, Wolfram`Chatbook`Common`labelledTool @ $evaluatorTool ] === $evaluatorTool
    },
    { True, True, True },
    SameTest -> MatchQ,
    TestID   -> "LabelledTool-Unlabelled"
]

(* The model labels the calls of open-ended tools, where the label says what the call is for. The other built-in tools
   show their default labels (e.g. "Checked documentation"): *)
VerificationTest[
    Sort @ Keys @ Select[ Wolfram`Chatbook`Common`$defaultChatTools, Wolfram`Chatbook`Common`labelledToolQ ],
    Sort @ {
        "DocumentationSearcher",
        "EditInCell",
        "SearchNotebook",
        "WebFetcher",
        "WebImageSearcher",
        "WebSearcher",
        "WolframAlpha",
        "WolframLanguageEvaluator",
        "WriteCells"
    },
    SameTest -> MatchQ,
    TestID   -> "LabelledTool-LabelFunction"
]

(* The labelled tool is created once for each tool (this runs for every request), and created again when the tool
   changes, which replaces its entry: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Tools`Private`$labelledToolCache = <| |> },
        withLabels[ True,
            Wolfram`Chatbook`Common`labelledTool @ $evaluatorTool;
            Wolfram`Chatbook`Tools`Private`$labelledToolCache[ "wolfram_language_evaluator" ] = { $evaluatorTool, "kept" };
            {
                Wolfram`Chatbook`Common`labelledTool @ $evaluatorTool,
                schemaProperties @ Wolfram`Chatbook`Common`labelledTool @ Replace[
                    $evaluatorTool,
                    HoldPattern @ LLMTool[ as_, rest___ ] :> LLMTool[ <| as, "Description" -> "Changed" |>, rest ]
                ],
                Length @ Wolfram`Chatbook`Tools`Private`$labelledToolCache
            }
        ]
    ],
    { "kept", { "label", "code" }, 1 },
    SameTest -> MatchQ,
    TestID   -> "LabelledTool-Cache"
]

(* The Notebook Assistant creates the labelled tools in its warm-up, for the same tool objects that its chats use. Its
   evaluator runs code in the user's kernel: *)
VerificationTest[
    Block[
        {
            Wolfram`Chatbook`Tools`Private`$labelledToolCache = <| |>,
            Wolfram`Chatbook`Common`$toolOptions =
                Wolfram`Chatbook`ChatModes`Common`$notebookAssistanceWorkspaceSettings[ "ToolOptions" ]
        },
        Wolfram`Chatbook`Common`initializeToolCallLabels[ ];
        {
            First @ Wolfram`Chatbook`Tools`Private`$labelledToolCache[ "wolfram_language_evaluator" ] ===
                Wolfram`Chatbook`Common`sessionEvaluatorTool @ $evaluatorTool,
            schemaProperties @ Last @ Wolfram`Chatbook`Tools`Private`$labelledToolCache[ "wolfram_language_evaluator" ]
        }
    ],
    { True, { "label", "code" } },
    SameTest -> MatchQ,
    TestID   -> "LabelledTool-WarmUp"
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
    { ___String, "InitializeToolCallLabels", ___String },
    SameTest -> MatchQ,
    TestID   -> "LabelledTool-WarmUpStep"
]

(* The model gets the labelled tools: with native tool calls (the "Service" method), and in the tool listing of the
   methods that describe tools in the system prompt (the listing has the label parameter's description). Tools without
   labels keep their own parameters: *)
VerificationTest[
    {
        Wolfram`Chatbook`Common`withChatState @ Module[ { resolved },
            resolved = Wolfram`Chatbook`Common`resolveAutoSettings @ Wolfram`Chatbook`Common`mergeChatSettings @ {
                Wolfram`Chatbook`Common`$defaultChatSettings,
                <|
                    "LLMEvaluator"     -> "CodeAssistant",
                    "Model"            -> <| "Service" -> "Anthropic", "Name" -> "claude-sonnet-4-5" |>,
                    "ToolMethod"       -> "Service",
                    "PromptGenerators" -> { }
                |>
            };
            Association[
                #[ "Name" ] -> First @ schemaProperties @ # & /@
                    Wolfram`Chatbook`SendChat`Private`makeLLMConfiguration0[ resolved ][ "Tools" ]
            ]
        ],
        StringContainsQ[
            systemPrompt @ <| "Model" -> <| "Service" -> "Anthropic", "Name" -> "claude-sonnet-4-5" |>, "ToolMethod" -> "Textual" |>,
            "Short title for this tool call, shown to the user"
        ]
    },
    {
        KeyValuePattern @ {
            "wolfram_language_evaluator" -> "label",
            "documentation_searcher"     -> "label",
            "documentation_lookup"       -> "ids"
        },
        True
    },
    SameTest -> MatchQ,
    TestID   -> "LabelledTool-Requests"
]

(* With the "ToolCallLabels" setting off, the model doesn't get labelled tools: *)
VerificationTest[
    Wolfram`Chatbook`Common`withChatState @ Module[ { resolved },
        resolved = Wolfram`Chatbook`Common`resolveAutoSettings @ Wolfram`Chatbook`Common`mergeChatSettings @ {
            Wolfram`Chatbook`Common`$defaultChatSettings,
            <|
                "LLMEvaluator"     -> "CodeAssistant",
                "Model"            -> <| "Service" -> "Anthropic", "Name" -> "claude-sonnet-4-5" |>,
                "ToolMethod"       -> "Service",
                "PromptGenerators" -> { },
                "ToolCallLabels"   -> False
            |>
        };
        {
            Wolfram`Chatbook`Common`toolCallLabelsQ[ ],
            FreeQ[
                schemaProperties /@ Wolfram`Chatbook`SendChat`Private`makeLLMConfiguration0[ resolved ][ "Tools" ],
                "label"
            ]
        }
    ],
    { False, True },
    SameTest -> MatchQ,
    TestID   -> "LabelledTool-Requests-Off-GH#2040"
]

(* The setting's default, Automatic, resolves to True, unless the model or its service has its own default: *)
VerificationTest[
    resolvedLabels[ ] := Wolfram`Chatbook`Common`withChatState @ With[
        {
            resolved = Wolfram`Chatbook`Common`resolveAutoSettings @ Wolfram`Chatbook`Common`mergeChatSettings @ {
                Wolfram`Chatbook`Common`$defaultChatSettings,
                <| "LLMEvaluator" -> "CodeAssistant", "Model" -> <| "Service" -> "OpenAI", "Name" -> "gpt-4o" |> |>
            }
        },
        { resolved[ "ToolCallLabels" ], Wolfram`Chatbook`Common`toolCallLabelsQ[ ] }
    ];
    {
        Wolfram`Chatbook`Common`$defaultChatSettings[ "ToolCallLabels" ],
        resolvedLabels[ ],
        Internal`InheritedBlock[
            { Wolfram`Chatbook`Settings`Private`$modelAutoSettings, Wolfram`Chatbook`Common`autoModelSetting },
            (* Clear any cached "ToolCallLabels" values: *)
            DownValues[ Wolfram`Chatbook`Common`autoModelSetting ] = Select[
                DownValues @ Wolfram`Chatbook`Common`autoModelSetting,
                FreeQ[ First @ #, "ToolCallLabels" ] &
            ];
            Wolfram`Chatbook`Settings`Private`$modelAutoSettings[ "OpenAI", Automatic, "ToolCallLabels" ] = False;
            resolvedLabels[ ]
        ]
    },
    { Automatic, { True, True }, { False, False } },
    SameTest -> MatchQ,
    TestID   -> "ToolCallLabels-Automatic-GH#2066"
]

(* An auto-assist chat requests its tool responses from its handlers, which run outside of its chat state, so they keep
   whether it uses labels: *)
VerificationTest[
    Module[ { labels = { }, container = <| "FullContent" -> "", "DynamicContent" -> "" |>, handlers },
        Block[
            {
                Wolfram`Chatbook`Common`$lastTask,
                Wolfram`Chatbook`Common`$lastCellObject,
                Wolfram`Chatbook`SendChat`Private`$debugLog          = Internal`Bag[ ],
                Wolfram`Chatbook`Common`getHandlerFunctions          = <| |> &,
                Wolfram`Chatbook`Common`dynamicSplitQ                = False &,
                Wolfram`Chatbook`SendChat`Private`feTaskQ            = False &,
                Wolfram`Chatbook`SendChat`Private`getToolFormatter   = None &,
                Wolfram`Chatbook`SendChat`Private`makeStopTokens     = None &,
                Wolfram`Chatbook`SendChat`Private`emulatedStopTokens = None &,
                Wolfram`Chatbook`SendChat`Private`checkFinishReason  = Null &,
                Wolfram`Chatbook`SendChat`Private`trimStopTokens     = Null &,
                Wolfram`Chatbook`Common`logUsage                     = Null &,
                (* Stands in for the tool evaluation, which requests the tool response: *)
                Wolfram`Chatbook`SendChat`Private`checkResponse = Function[
                    AppendTo[ labels, Wolfram`Chatbook`Common`toolCallLabelsQ[ ] ]
                ]
            },
            handlers = withLabels[ False, Wolfram`Chatbook`SendChat`Private`chatHandlers[ container, None, <| |> ] ];
            withLabels[ True, handlers[ "TaskFinished" ][ <| "StatusCode" -> 200 |> ] ]
        ];
        labels
    ],
    { False },
    SameTest -> MatchQ,
    TestID   -> "ToolCallLabels-Handlers-GH#2040"
]

(* The tools that are invoked don't have the parameter, so the label never reaches a tool's function: *)
VerificationTest[
    With[
        {
            response = GenerateLLMToolResponse[
                LLMConfiguration @ <| "Tools" -> { $userTool } |>,
                LLMToolRequest[ "user_tool", { "label" -> "Echo some text", "x" -> "hi" }, "call" ]
            ]
        },
        { response[ "InterpretedParameterValues" ], response[ "Output" ] }
    ],
    { <| "x" -> "hi" |>, "hi" },
    SameTest -> MatchQ,
    TestID   -> "Invocation-DropsLabel"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Prompts*)

(* The base prompt is included with labelled tools. It's left out without tools, and in exported configurations, which
   are not shown in tool call boxes: *)
VerificationTest[
    {
        StringContainsQ[ systemPrompt @ <| |>, $labelPromptText ],
        StringContainsQ[ systemPrompt @ <| "ToolsEnabled" -> False |>, $labelPromptText ],
        StringContainsQ[ systemPrompt @ <| "AutoFormat" -> False |>, $labelPromptText ],
        StringContainsQ[ systemPrompt @ <| "ToolCallLabels" -> False |>, $labelPromptText ],
        StringContainsQ[ GenerateLLMConfiguration[ "CodeAssistant" ][ "Prompts" ][[ 1 ]], $labelPromptText ]
    },
    { True, False, False, False, False },
    SameTest -> MatchQ,
    TestID   -> "BasePrompt-ToolCallLabels"
]

(* The base prompt's example labels are for the selected tools, at most two, in a fixed order whatever the order of the
   tools. Without examples (e.g. with only user tools), the sentence goes on without them: *)
VerificationTest[
    Table[
        Block[ { Wolfram`Chatbook`Common`$selectedTools = KeyTake[ Join[ $DefaultTools, <| "user_tool" -> $userTool |> ], tools ] },
            StringCases[
                Wolfram`Chatbook`Common`$basePromptComponents[ "ToolCallLabels" ],
                "at most 8 words" ~~ examples: Shortest[ ___ ] ~~ ". Write it in" :> examples
            ]
        ],
        { tools, { { "WolframAlpha" }, { "WolframAlpha", "WebSearcher", "WolframLanguageEvaluator" }, { "user_tool" } } }
    ],
    {
        { ", such as \"Look up the population of France\"" },
        { ", such as \"Plot the time series data\" or \"Search the web for recent eclipse dates\"" },
        { "" }
    },
    SameTest -> MatchQ,
    TestID   -> "BasePrompt-ToolCallLabels-Examples-GH#2064"
]

(* The Notebook Assistant doesn't have web search, so its system prompt has no example label for it. PlainChat's has,
   which is checked with the whole example, since its tool listing describes the web searcher as "Search the web."
   anyway. Every labelled built-in tool has an example: *)
VerificationTest[
    {
        StringContainsQ[ systemPrompt @ <| "LLMEvaluator" -> "NotebookAssistant" |>, "Search the web" ],
        StringContainsQ[
            systemPrompt @ <| "LLMEvaluator" -> "PlainChat" |>,
            "such as \"Search the web for recent eclipse dates\""
        ],
        Sort @ Keys @ Wolfram`Chatbook`Prompting`Private`$toolCallLabelExamples ===
            Sort @ Keys @ Select[ $DefaultTools, Wolfram`Chatbook`Common`labelledToolQ ]
    },
    { False, True, True },
    SameTest -> MatchQ,
    TestID   -> "BasePrompt-ToolCallLabels-SelectedTools-GH#2064"
]

(* The Simple tool method (gpt-4o) describes where the label goes, for the commands that take one, since its tool
   listing doesn't have the label, and its examples have labels, unless the "ToolCallLabels" setting is off: *)
VerificationTest[
    Table[
        With[ { prompt = systemPrompt @ <| "ToolCallLabels" -> labels |> },
            {
                StringCases[ prompt, "Write the label of a call of " ~~ commands: Shortest[ __ ] ~~ " on the line after" :> commands ],
                StringContainsQ[ prompt, "/wl\nlabel: " ],
                StringContainsQ[ prompt, "/wl\n" ]
            }
        ],
        { labels, { True, False } }
    ],
    {
        { { commands_String /; StringContainsQ[ commands, "/wl" ] && StringFreeQ[ commands, "/doc_lookup" ] }, True, True },
        { { }, False, True }
    },
    SameTest -> MatchQ,
    TestID   -> "SimpleToolPrompt-ToolCallLabels"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Simple Tool Method*)

(* With the Simple tool method, the label is a first line "label: ...", which doesn't take the place of a parameter
   value, so multi-line code stays whole. A tool's own "label" parameter is not a tool call label: *)
VerificationTest[
    {
        Wolfram`Chatbook`Common`parseSimpleToolCallParameterStrings[ { "code" }, "label: Add numbers\nx = 1;\nx + 1" ],
        Wolfram`Chatbook`Common`parseSimpleToolCallParameterStrings[ { }, "label: List notebooks" ],
        Wolfram`Chatbook`Common`parseSimpleToolCallParameterStrings[ { "query", "steps" }, "label: Ask\npi\ntrue" ],
        Wolfram`Chatbook`Common`parseSimpleToolCallParameterStrings[ { "code" }, "label = 1;\nlabel" ],
        Wolfram`Chatbook`Common`parseSimpleToolCallParameterStrings[ { "label", "x" }, "label: a\nx: b" ]
    },
    {
        <| "label" -> "Add numbers", "code" -> "x = 1;\nx + 1" |>,
        <| "label" -> "List notebooks" |>,
        <| "label" -> "Ask", "query" -> "pi", "steps" -> "true" |>,
        <| "code" -> "label = 1;\nlabel" |>,
        <| "label" -> "a", "x" -> "b" |>
    },
    SameTest -> MatchQ,
    TestID   -> "SimpleToolCall-Label"
]

(* With the hybrid tool method, a native call is written as a Simple tool call, which keeps its label: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`$selectedTools = <| "WolframLanguageEvaluator" -> $evaluatorTool |> },
        With[
            {
                text = nativeCallText[
                    "Simple",
                    LLMToolRequest[ "wolfram_language_evaluator", <| "label" -> "Add numbers", "code" -> "x = 1;\nx + 1" |> ]
                ]
            },
            { text, Association @ Last[ Wolfram`Chatbook`Common`simpleToolRequestParser @ text ][ "ParameterValues" ] }
        ]
    ],
    {
        "\n/wl\nlabel: Add numbers\nx = 1;\nx + 1",
        <| "label" -> "Add numbers", "code" -> "x = 1;\nx + 1" |>
    },
    SameTest -> MatchQ,
    TestID   -> "SimpleToolCall-NativeCall-Label"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Displayed Labels*)

(* A label is one short line of plain text: *)
VerificationTest[
    withLabels[ True,
        Wolfram`Chatbook`Common`toolCallLabels[ $evaluatorTool, # ] & /@ {
            "Plot the data",
            "  Plot the data.\nand more",
            "`Plot` **the** data",
            "Search the documentation...",
            StringRepeat[ "word ", 30 ]
        }
    ],
    {
        { "Plot the data", "Plot the data" },
        { "Plot the data", "Plot the data" },
        { "Plot the data", "Plot the data" },
        { "Search the documentation", "Search the documentation" },
        { label_String, label_String } /; StringLength @ label === 80 && StringEndsQ[ label, "\[Ellipsis]" ]
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCallLabels-Clean"
]

(* Without a label, built-in tools have default labels (text resources), some with one for while the arguments are
   being written. User tools have none (they show "Using <tool>" and "Used <tool>"), and their own "label" parameter is
   not a tool call label. A label that the model writes for a tool that doesn't take one isn't shown: *)
VerificationTest[
    withLabels[ True,
        {
            Wolfram`Chatbook`Common`toolCallLabels[ $evaluatorTool, Missing[ ] ],
            Wolfram`Chatbook`Common`toolCallLabels[ $evaluatorTool, "   " ],
            Wolfram`Chatbook`Common`toolCallLabels[ $evaluatorTool, Missing[ ], "Writing" ],
            Wolfram`Chatbook`Common`toolCallLabels[ $evaluatorTool, "Plot the data", "Writing" ],
            Wolfram`Chatbook`Common`toolCallLabels[ $alphaTool, Missing[ ], "Writing" ],
            Wolfram`Chatbook`Common`toolCallLabels[ $userTool, Missing[ ] ],
            Wolfram`Chatbook`Common`toolCallLabels[ $userTool, "Echo some text" ],
            Wolfram`Chatbook`Common`toolCallLabels[ $labelUserTool, "Not a tool call label" ],
            Wolfram`Chatbook`Common`toolCallLabels[ $DefaultTools[ "DocumentationLookup" ], "Look up Plot" ]
        }
    ],
    {
        { _[ "ChatbookStrings", "FormattingToolLabelActiveWolframLanguageEvaluator" ], _[ "ChatbookStrings", "FormattingToolLabelDoneWolframLanguageEvaluator" ] },
        { _[ "ChatbookStrings", "FormattingToolLabelActiveWolframLanguageEvaluator" ], _[ "ChatbookStrings", _ ] },
        { _[ "ChatbookStrings", "FormattingToolLabelWritingWolframLanguageEvaluator" ], _[ "ChatbookStrings", "FormattingToolLabelDoneWolframLanguageEvaluator" ] },
        { "Plot the data", "Plot the data" },
        { _[ "ChatbookStrings", "FormattingToolLabelActiveWolframAlpha" ], _[ "ChatbookStrings", "FormattingToolLabelDoneWolframAlpha" ] },
        _Missing,
        _Missing,
        _Missing,
        { _[ "ChatbookStrings", "FormattingToolLabelActiveDocumentationLookup" ], _[ "ChatbookStrings", "FormattingToolLabelDoneDocumentationLookup" ] }
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCallLabels-Defaults"
]

(* With the "ToolCallLabels" setting off, a label that the model writes anyway (e.g. copied from earlier calls in the
   chat) isn't shown: *)
VerificationTest[
    {
        withLabels[ True, Wolfram`Chatbook`Common`toolCallLabels[ $evaluatorTool, "Plot the data" ] ],
        withLabels[ False, Wolfram`Chatbook`Common`toolCallLabels[ $evaluatorTool, "Plot the data" ] ]
    },
    {
        { "Plot the data", "Plot the data" },
        { _[ "ChatbookStrings", "FormattingToolLabelActiveWolframLanguageEvaluator" ], _[ "ChatbookStrings", _ ] }
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCallLabels-Off-GH#2040"
]

(* A tool's "LabelFunction" can be a function, which gives the labels from the tool call's parameters (and its result,
   once it's finished): one label for both, or { in progress, finished }. The model doesn't write these labels, and the
   default labels are used while the arguments are being written, or when the function doesn't give a label: *)
VerificationTest[
    Module[ { tool },
        tool = Replace[
            $userTool,
            HoldPattern @ LLMTool[ as_, rest___ ] :> LLMTool[
                <|
                    as,
                    "LabelFunction" -> Function @ Replace[
                        #Parameters[ "x" ],
                        {
                            "" -> None,
                            x_String :> { "Echoing " <> x, "Echoed " <> x <> Replace[ Lookup[ #, "Result" ], { r_String :> " to " <> r, _ -> "" } ] }
                        }
                    ]
                |>,
                rest
            ]
        ];
        {
            Wolfram`Chatbook`Common`labelledToolQ @ tool,
            Wolfram`Chatbook`Common`toolCallLabels[ tool, "Model label", "Complete", <| "Parameters" -> <| "x" -> "hi" |> |> ],
            Wolfram`Chatbook`Common`toolCallLabels[ tool, Missing[ ], "Complete", <| "Parameters" -> <| "x" -> "hi" |>, "Result" -> "out" |> ],
            Wolfram`Chatbook`Common`toolCallLabels[ tool, Missing[ ], "Writing", <| "Parameters" -> <| "x" -> "hi" |> |> ],
            Wolfram`Chatbook`Common`toolCallLabels[ tool, Missing[ ], "Complete", <| "Parameters" -> <| "x" -> "" |> |> ],
            Wolfram`Chatbook`Common`toolCallLabels[ tool, "Model label", "Complete", <| |> ]
        }
    ],
    {
        False,
        { "Echoing hi", "Echoed hi" },
        { "Echoing hi", "Echoed hi to out" },
        _Missing,
        _Missing,
        _Missing
    },
    SameTest -> MatchQ,
    TestID   -> "LabelFunction-Labels"
]

(* FileReader's labels show the path, without its start if it's long. Without a front end, they're in English: *)
VerificationTest[
    With[ { tool = Wolfram`Chatbook`Common`$defaultChatTools[ "FileReader" ], long = "/data/" <> StringRepeat[ "a", 80 ] <> "/report.csv" },
        {
            Wolfram`Chatbook`Common`toolCallLabels[ tool, Missing[ ], "Complete", <| "Parameters" -> <| "Path" -> "~/data/report.csv" |> |> ],
            Wolfram`Chatbook`Common`toolCallLabels[ tool, Missing[ ], "Complete", <| "Parameters" -> <| "Path" -> long |> |> ],
            Wolfram`Chatbook`Common`toolCallLabels[ tool, Missing[ ], "Complete", <| "Parameters" -> <| "Path" -> " " |> |> ]
        }
    ],
    {
        { "Reading ~/data/report.csv", "Read ~/data/report.csv" },
        { active_String, done_String } /; And[
            StringStartsQ[ active, "Reading \[Ellipsis]" ],
            StringEndsQ[ done, "aaa/report.csv" ],
            StringLength @ done === StringLength[ "Read " ] + 40
        ],
        { _[ "ChatbookStrings", "FormattingToolLabelActiveFileReader" ], _[ "ChatbookStrings", _ ] }
    },
    SameTest -> MatchQ,
    TestID   -> "LabelFunction-FileReader"
]

(* A label function gets the parameters of a JSON tool call once its arguments are complete (e.g. while its tool is
   evaluated), and the interpreted parameters and output once it's finished. The cell keeps the label: *)
VerificationTest[
    Module[ { tool, md, response },
        tool = Replace[
            $userTool,
            HoldPattern @ LLMTool[ as_, rest___ ] :> LLMTool[
                <| as, "LabelFunction" -> Function @ { "Echoing " <> #Parameters[ "x" ], "Echoed " <> ToString @ Lookup[ #, "Result", "" ] } |>,
                rest
            ]
        ];
        md = "TOOLCALL: user_tool\n{\"x\":\"hi\"}\nENDARGUMENTS\nENDTOOLCALL";
        response = GenerateLLMToolResponse[ LLMConfiguration @ <| "Tools" -> { tool } |>, LLMToolRequest[ "user_tool", { "x" -> "hi" }, md ] ];
        Block[
            {
                Wolfram`Chatbook`$ChatHandlerData              = <| |>,
                Wolfram`Chatbook`Common`$selectedTools         = <| "user_tool" -> tool |>,
                Wolfram`Chatbook`Common`$toolEvaluationResults = <| "lbf0001" -> response |>
            },
            {
                Block[ { Wolfram`Chatbook`Common`$pendingToolCall = True },
                    Wolfram`Chatbook`Formatting`Private`parseToolCallString[ "TOOLCALL: user_tool\n{\"x\":\"hi\"}" ][ "Label" ]
                ],
                Block[ { Wolfram`Chatbook`Common`$pendingToolCall = False },
                    Lookup[ Wolfram`Chatbook`Formatting`Private`parseToolCallString[ "TOOLCALL: user_tool\n{\"x\":\"h" ], "Label" ]
                ],
                Wolfram`Chatbook`Formatting`Private`parseToolCallString[ md <> "\nRESULT\nhi\nENDRESULT(lbf0001)" ][ "Label" ],
                (* A finished call whose response isn't known (e.g. from another session) has its result too: *)
                Wolfram`Chatbook`Formatting`Private`parseToolCallString[ md <> "\nRESULT\nold\nENDRESULT(lbf0002)" ][ "Label" ],
                (* The labels that were made when the tool was evaluated (see runToolCallLabels) are only used when the
                   label function gives none for the finished call: *)
                Block[ { Wolfram`Chatbook`Tools`Private`$runToolCallLabels = <| "lbf0001" -> { "Kept", "Kept too" } |> },
                    Wolfram`Chatbook`Formatting`Private`parseToolCallString[ md <> "\nRESULT\nhi\nENDRESULT(lbf0001)" ][ "Label" ]
                ]
            }
        ]
    ],
    { { "Echoing hi", "Echoed " }, _Missing, { "Echoing hi", "Echoed hi" }, { "Echoing hi", "Echoed old" }, { "Echoing hi", "Echoed hi" } },
    SameTest -> MatchQ,
    TestID   -> "LabelFunction-ToolCallString"
]

(* A finished call whose label function gives no labels with the response (as the notebook tools' do) shows the labels
   that were kept for it when its tool was evaluated (see runToolCallLabels). A finished call whose response isn't known
   (e.g. from another session) has its result with both the JSON and the Simple tool call formats, so its label
   function gives no labels either, and it shows the default labels: *)
VerificationTest[
    Module[ { tool, md, response, label },
        tool = Replace[
            $userTool,
            HoldPattern @ LLMTool[ as_, rest___ ] :> LLMTool[
                <| as, "LabelFunction" -> Function @ If[ KeyExistsQ[ #, "Result" ], None, { "Using now", "Used now" } ] |>,
                rest
            ]
        ];
        md = "TOOLCALL: user_tool\n{\"x\":\"hi\"}\nENDARGUMENTS\nENDTOOLCALL\nRESULT\nhi\nENDRESULT";
        response = GenerateLLMToolResponse[ LLMConfiguration @ <| "Tools" -> { tool } |>, LLMToolRequest[ "user_tool", { "x" -> "hi" }, md ] ];
        label[ data_, string_ ] := Block[ { Wolfram`Chatbook`$ChatHandlerData = data },
            Wolfram`Chatbook`Formatting`Private`parseToolCallString[ string ][ "Label" ]
        ];
        Block[
            {
                Wolfram`Chatbook`Common`$selectedTools            = <| "user_tool" -> tool |>,
                Wolfram`Chatbook`Common`$toolEvaluationResults    = <| "kpt0001" -> response |>,
                Wolfram`Chatbook`Tools`Private`$runToolCallLabels = <| "kpt0001" -> { "Using then", "Used then" } |>
            },
            {
                label[ <| |>, md <> "(kpt0001)" ],
                label[ <| |>, md <> "(kpt0002)" ],
                label[
                    <| "ToolShortNames" -> <| "ut" -> tool |>, "ChatNotebookSettings" -> <| "ToolMethod" -> "Simple" |> |>,
                    "/ut\nhi\n/exec\nRESULT\nhi\nENDRESULT(kpt0003)"
                ]
            }
        ]
    ],
    { { "Using then", "Used then" }, _Missing, _Missing },
    SameTest -> MatchQ,
    TestID   -> "LabelFunction-KeptLabels-ToolCallString"
]

(* A call in progress gets its labels once: the pending tool call shows the ones that toolEvaluation made for it
   ($pendingToolCallLabels), and the streaming display shows the default labels until then, also when the arguments
   are complete. The label function only runs for the finished call here: *)
VerificationTest[
    Module[ { calls = 0, tool, complete },
        tool = Replace[
            $userTool,
            HoldPattern @ LLMTool[ as_, rest___ ] :> LLMTool[
                <| as, "LabelFunction" -> Function[ calls++; { "Using " <> #Parameters[ "x" ], "Used " <> #Parameters[ "x" ] } ] |>,
                rest
            ]
        ];
        complete = "TOOLCALL: user_tool\n{\"x\":\"hi\"}\nENDARGUMENTS";
        Block[
            {
                Wolfram`Chatbook`$ChatHandlerData              = <| |>,
                Wolfram`Chatbook`Common`$selectedTools         = <| "user_tool" -> tool |>,
                Wolfram`Chatbook`Common`$toolEvaluationResults = <| |>
            },
            {
                Block[ { Wolfram`Chatbook`Common`$pendingToolCall = True, Wolfram`Chatbook`Common`$pendingToolCallLabels = { "Using made", "Used made" } },
                    Wolfram`Chatbook`Formatting`Private`parseToolCallString[ complete ][ "Label" ]
                ],
                Block[ { Wolfram`Chatbook`Common`$dynamicText = True, Wolfram`Chatbook`Common`$pendingToolCall = False },
                    Wolfram`Chatbook`Formatting`Private`parseToolCallString[ complete ][ "Label" ]
                ],
                Block[ { Wolfram`Chatbook`Common`$dynamicText = True, Wolfram`Chatbook`Common`$pendingToolCall = False },
                    Wolfram`Chatbook`Formatting`Private`parseToolCallString[ complete <> "\nENDTOOLCALL\nRESULT\nhi\nENDRESULT" ][ "Label" ]
                ],
                calls
            }
        ]
    ],
    { { "Using made", "Used made" }, _Missing, { "Using hi", "Used hi" }, 1 },
    SameTest -> MatchQ,
    TestID   -> "LabelFunction-PendingLabels"
]

(* toolEvaluation makes the labels of a tool with a label function once, before the pending tool call is written (which
   shows them) and the tool is evaluated, and keeps them for the call's tool ID, so a label from what was open then (here
   $labelState, which the tool changes) is the one that the finished call shows (the label function gives none for a
   finished call, as the notebook tools do). Two identical calls (the same arguments and result) get their own IDs, so
   each keeps its own labels (GH#2072): *)
VerificationTest[
    Module[ { calls = 0, pending = { }, ids = { }, tool, request, response, container },
        tool = Replace[
            $userTool,
            HoldPattern @ LLMTool[ as_, rest___ ] :> LLMTool[
                <| as, "LabelFunction" -> Function[ calls++; If[ KeyExistsQ[ #, "Result" ], None, { "Using " <> $labelState, "Used " <> $labelState } ] ] |>,
                rest
            ]
        ];
        request   = LLMToolRequest[ "user_tool", <| "x" -> "hi" |> ];
        response  = GenerateLLMToolResponse[ LLMConfiguration @ <| "Tools" -> { tool } |>, request ];
        container = <| "FullContent" -> "Calling a tool", "DynamicContent" -> "Calling a tool", "InPlace" -> True |>;
        Block[
            {
                $labelState                                               = "before",
                Wolfram`Chatbook`Common`$chatStopRequested                = False,
                Wolfram`Chatbook`Common`$lastTask                         = None,
                Wolfram`Chatbook`Common`$useLLMServices                   = True,
                Wolfram`Chatbook`Common`$toolEvaluationResults            = <| |>,
                Wolfram`Chatbook`Common`$selectedTools                    = <| "user_tool" -> tool |>,
                Wolfram`Chatbook`Tools`Private`$runToolCallLabels         = <| |>,
                Wolfram`Chatbook`Common`addHandlerArguments               = Null &,
                Wolfram`Chatbook`Common`removeBasePrompt                  = #1 &,
                Wolfram`Chatbook`Common`removeToolPreferencePrompt        = Identity,
                Wolfram`Chatbook`Common`allowedMultimodalRoles            = All &,
                Wolfram`Chatbook`Common`expandMultimodalString            = #1 &,
                Wolfram`Chatbook`Common`toolRequestParser                 = { None, request } &,
                Wolfram`Chatbook`Common`applyHandlerFunction              = Null &,
                Wolfram`Chatbook`SendChat`Private`checkForBadRetry        = #2 &,
                Wolfram`Chatbook`SendChat`Private`insertToolID            = #1 &,
                Wolfram`Chatbook`SendChat`Private`toolResponseString      = "Tool output" &,
                Wolfram`Chatbook`SendChat`Private`appendToolCallEndToken  = #2 &,
                Wolfram`Chatbook`SendChat`Private`checkMarkdownOutput     = Identity,
                Wolfram`Chatbook`SendChat`Private`makeToolResponseMessage = <| "Role" -> "User", "Content" -> #2 |> &,
                Wolfram`Chatbook`SendChat`Private`prepareMessagesForLLM   = #2 &,
                (* The ID that is written with the result: *)
                Wolfram`Chatbook`SendChat`Private`appendToolResult        = AppendTo[ ids, #4 ] &,
                Wolfram`Chatbook`SendChat`Private`sendToolResponseQ       = True &,
                Wolfram`Chatbook`Common`constructMessages                 = #2 &,
                Wolfram`Chatbook`SendChat`Private`chatSubmit              = "TestTask" &,
                Wolfram`Chatbook`Common`setCurrentValue                   = Null &,
                (* The pending tool call is written with the labels, which are already made: *)
                Wolfram`Chatbook`SendChat`Private`writePendingToolCallInPlace = AppendTo[ pending, { calls, Wolfram`Chatbook`Common`$pendingToolCallLabels } ] &,
                (* The tool changes what its label is made from: *)
                GenerateLLMToolResponse = Function[ $labelState = "after"; response ]
            },
            Do[
                (* Each call is the first one of its chat input, as with identical calls in different chats: *)
                Block[ { Wolfram`Chatbook`Common`$toolCallCount = 0 },
                    Wolfram`Chatbook`SendChat`Private`toolEvaluation[
                        <| "Data" -> <| "Messages" -> { <| "Role" -> "User", "Content" -> "Hello" |> } |> |>,
                        Unevaluated @ container,
                        CellObject[ "TestOutputCell" ],
                        <| |>
                    ]
                ],
                2
            ];
            {
                $labelState,
                pending,
                calls,
                StringMatchQ[ ids, Repeated[ LetterCharacter|DigitCharacter, { 9 } ] ],
                DuplicateFreeQ @ ids,
                Wolfram`Chatbook`Common`finishedToolCallLabels[ #, response ] & /@ ids
            }
        ]
    ],
    {
        "after",
        { { 1, { "Using before", "Used before" } }, { 2, { "Using after", "Used after" } } },
        2,
        { True, True },
        True,
        { { "Using before", "Used before" }, { "Using after", "Used after" } }
    },
    SameTest -> MatchQ,
    TestID   -> "RunToolCallLabels-ToolEvaluation"
]

(* The labels of the last $maxRunToolCallLabels calls are kept: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Tools`Private`$runToolCallLabels = <| |>, Wolfram`Chatbook`Tools`Private`$maxRunToolCallLabels = 3 },
        Do[ Wolfram`Chatbook`Common`keepToolCallLabels[ "id" <> ToString @ i, { "Using", "Used" } ], { i, 5 } ];
        Keys @ Wolfram`Chatbook`Tools`Private`$runToolCallLabels
    ],
    { "id3", "id4", "id5" },
    TestID -> "KeepToolCallLabels-Bound"
]

(* While JSON arguments stream, the label is known once its value is complete: *)
VerificationTest[
    Wolfram`Chatbook`Common`partialToolCallLabel /@ {
        "{\"label\": \"Plot \\\"x\\\" data\", \"code\": \"Plot[x",
        "{\"label\":\"Plot the da",
        "{\"code\": \"Plot[x, {x, 0, 1}]\"}"
    },
    { "Plot \"x\" data", _Missing, _Missing },
    SameTest -> MatchQ,
    TestID   -> "PartialToolCallLabel"
]

(* While the arguments stream, only their start is searched. Once they are complete (e.g. while the tool is evaluated),
   all of them are, but not the result after them, so a label after long code is found too (Claude Sonnet 5.5 writes it
   after the code): *)
VerificationTest[
    With[ { arguments = "{\"code\": \"" <> StringRepeat[ "x", 2400 ] <> "\", \"label\": \"Run the long script\"}" },
        {
            Wolfram`Chatbook`Common`partialToolCallLabel[ arguments, "Writing" ],
            Wolfram`Chatbook`Common`partialToolCallLabel[ arguments <> "\nENDARGUMENTS", "Complete" ],
            Wolfram`Chatbook`Common`partialToolCallLabel[
                "{\"code\": \"1\"}\nENDARGUMENTS\nENDTOOLCALL\nRESULT\n{\"label\": \"Not this\"}\nENDRESULT",
                "Complete"
            ]
        }
    ],
    { _Missing, "Run the long script", _Missing },
    SameTest -> MatchQ,
    TestID   -> "PartialToolCallLabel-Complete"
]

(* While the arguments of a call without a label stream, some tools show what they're writing. The arguments are
   complete once the tool is evaluated, even without the text that ends them (a stop token): *)
VerificationTest[
    Block[ { Wolfram`Chatbook`$ChatHandlerData = <| |> },
        {
            Block[ { Wolfram`Chatbook`Common`$pendingToolCall = False },
                Wolfram`Chatbook`Formatting`Private`parseToolCallString[ "TOOLCALL: wolfram_language_evaluator\n{\"code\":\"1+" ]
            ],
            Block[ { Wolfram`Chatbook`Common`$pendingToolCall = True },
                Wolfram`Chatbook`Formatting`Private`parseToolCallString[ "TOOLCALL: wolfram_language_evaluator\n{\"code\":\"1+1\"}" ]
            ]
        }[[ All, "Label", 1 ]]
    ],
    {
        _[ "ChatbookStrings", "FormattingToolLabelWritingWolframLanguageEvaluator" ],
        _[ "ChatbookStrings", "FormattingToolLabelActiveWolframLanguageEvaluator" ]
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCallLabels-Writing"
]

(* In a work group, the header of a tool call whose tool is evaluated shows the label of a running call, also with the
   Simple tool method, whose arguments end with a stop token ("/exec"), which isn't in the text: *)
VerificationTest[
    Block[
        {
            Wolfram`Chatbook`$ChatHandlerData = <|
                "ToolShortNames"       -> <| "wl" -> $evaluatorTool |>,
                "ChatNotebookSettings" -> <| "ToolMethod" -> "Simple" |>
            |>
        },
        Wolfram`Chatbook`Common`pendingToolCallLabel[ "/wl\n1+1" ]
    ],
    { _String, Style[ Dynamic[ _[ "ChatbookStrings", "FormattingToolLabelActiveWolframLanguageEvaluator" ] ], ___ ] },
    SameTest -> MatchQ,
    TestID   -> "ToolCallLabels-Pending-WorkGroup"
]

(* The header shows the label: while the tool call is streaming or its tool is evaluated, and when it's finished (the
   "ChatToolCall" templates show the "Label" tagging rule): *)
VerificationTest[
    withLabels[ True,
        Module[ { md, response, cells },
            md = "TOOLCALL: wolfram_language_evaluator\n{\"label\":\"Add numbers\",\"code\":\"1+1\"}\nENDARGUMENTS\nENDTOOLCALL";
            response = GenerateLLMToolResponse[
                LLMConfiguration @ <| "Tools" -> { $evaluatorTool } |>,
                LLMToolRequest[ "wolfram_language_evaluator", { "label" -> "Add numbers", "code" -> "1+1" }, md ]
            ];
            cells[ text_, status_ ] := Cases[ FormatMarkdown[ text, status ], Cell[ _, "InlineToolCall", ___ ], Infinity ];
            Block[
                {
                    Wolfram`Chatbook`$ChatHandlerData              = <| |>,
                    Wolfram`Chatbook`Common`$toolEvaluationResults = <| "lbl0001" -> response |>
                },
                {
                    (* Streaming: *)
                    FreeQ[ cells[ md, "Streaming" ], StyleBox[ "\"Add numbers\"", FontWeight -> "Plain", ___ ] ],
                    (* Finished, with the evaluation result: *)
                    Replace[
                        cells[ md <> "\nRESULT\nOut[1]= 2\nENDRESULT(lbl0001)", "Finished" ],
                        { Cell[ BoxData @ TemplateBox[ { _, _, input_, _, "Finished", data_ }, "ChatToolCall" ], ___, TaggingRules -> tags_, ___ ] } :>
                            { tags[ "Label" ], data[ "Parameters" ], FreeQ[ input, "label" ] }
                    ]
                }
            ]
        ]
    ],
    { False, { { "Add numbers", "Add numbers" }, <| "code" -> "1+1" |>, True } },
    SameTest -> MatchQ,
    TestID   -> "ToolCall-Header"
]

(* The "ChatToolCall" templates show the label with a function in the stylesheet (see toolCallLabel in Styles.wl), which
   is evaluated by the front end's "System" kernel. Without a label (cells from earlier versions), for cancelled calls,
   and for a default label that the front end doesn't have (e.g. an older Chatbook opening a newer notebook), it fills
   the tool name into the template instead: *)
VerificationTest[
    Module[ { labelFunction, name },
        labelFunction = FirstCase[
            Import[ FileNameJoin @ { ParentDirectory @ DirectoryName @ $TestFileName, "FrontEnd", "StyleSheets", "Chatbook.nb" }, "NB" ],
            Cell[ StyleData[ "ChatToolCall", ___ ], ___, TemplateBoxOptions -> KeyValuePattern[ DisplayFunction -> f_ ], ___ ] :>
                FirstCase[
                    f,
                    g: Function[ { Typeset`name, Typeset`template, Typeset`index, Typeset`label }, __ ] :> g,
                    Missing[ "LabelFunction" ],
                    Infinity,
                    Heads -> True
                ],
            Missing[ "ChatToolCall" ],
            Infinity
        ];
        name = Style[ "Web Searcher", FontWeight -> "Plain" ];
        (* The front end only has the default labels of the web searcher: *)
        Block[ { FrontEndResource },
            FrontEndResource[ "ChatbookStrings", "FormattingToolLabelActiveWebSearcher" ] = "Searching the web";
            FrontEndResource[ "ChatbookStrings", "FormattingToolLabelDoneWebSearcher"   ] = "Searched the web";
            FrontEndResource[ ___ ] = $Failed;
            {
                labelFunction[ name, "Used `1`", 2, { "Search for news", "Search for news" } ],
                labelFunction[ name, "Using `1`", 1, Wolfram`Chatbook`Common`toolCallLabels[ $DefaultTools[ "WebSearcher" ], Missing[ ] ] ],
                labelFunction[ name, "Used `1`", 2, Wolfram`Chatbook`Common`toolCallLabels[ $DefaultTools[ "WebSearcher" ], Missing[ ] ] ],
                labelFunction[ name, "Used `1`", 2, Wolfram`Chatbook`Common`toolCallLabels[ $evaluatorTool, Missing[ ] ] ],
                labelFunction[ name, "Used `1`", 2, Inherited ],
                labelFunction[ name, "Cancelled `1`", None, { "Search for news", "Search for news" } ],
                labelFunction[ name, $Failed, 2, Inherited ]
            }
        ]
    ],
    {
        Style[ Style[ "Search for news", FontWeight -> "Plain" ], ShowStringCharacters -> False ],
        Style[ Style[ "Searching the web", FontWeight -> "Plain" ], ShowStringCharacters -> False ],
        Style[ Style[ "Searched the web", FontWeight -> "Plain" ], ShowStringCharacters -> False ],
        Style[ Row @ { "Used ", Style[ "Web Searcher", FontWeight -> "Plain" ], "" }, ShowStringCharacters -> False ],
        Style[ Row @ { "Used ", Style[ "Web Searcher", FontWeight -> "Plain" ], "" }, ShowStringCharacters -> False ],
        Style[ Row @ { "Cancelled ", Style[ "Web Searcher", FontWeight -> "Plain" ], "" }, ShowStringCharacters -> False ],
        Style[ Style[ "Web Searcher", FontWeight -> "Plain" ], ShowStringCharacters -> False ]
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCall-Header-Template"
]

(* Every language has the default labels and label templates: *)
VerificationTest[
    With[
        {
            names = Join[
                Flatten @ Outer[
                    StringJoin,
                    { "FormattingToolLabelActive", "FormattingToolLabelDone" },
                    Wolfram`Chatbook`Tools`Private`$defaultToolCallLabelNames
                ],
                "FormattingToolLabelWriting" <> # & /@ Wolfram`Chatbook`Tools`Private`$writingToolCallLabelNames,
                (* The templates of label functions: *)
                Flatten @ Outer[
                    StringJoin[ #1, #2, "Template" ] &,
                    { "FormattingToolLabelActive", "FormattingToolLabelDone" },
                    { "Read", "Skill", "SkillFile", "Open", "Close", "ReadCells" }
                ]
            ]
        },
        Select[
            FileNames[ "ChatbookStrings.tr", FileNameJoin @ { ParentDirectory @ DirectoryName @ $TestFileName, "FrontEnd", "TextResources" }, 2 ],
            Function[ file, ! AllTrue[ names, StringContainsQ[ ReadString @ file, "\"" <> # <> "\" -> \"" ] & ] ]
        ]
    ],
    { },
    SameTest -> MatchQ,
    TestID   -> "DefaultLabels-TextResources"
]

(* :!CodeAnalysis::EndBlock:: *)
