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

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Definitions*)
VerificationTest[
    (* Resolved chat settings contain both the tokenizer name and the tokenizer itself: *)
    tokenizerSettings[ name_String ] := <|
        "TokenizerName"    -> name,
        "Tokenizer"        -> Wolfram`Chatbook`Common`getTokenizer @ <| "TokenizerName" -> name |>,
        "MaxContextTokens" -> 2000
    |>;

    (* Evaluates `eval` with an empty token count cache: *)
    withTokenCountCache // Attributes = { HoldFirst };
    withTokenCountCache[ eval_ ] := Block[ { Wolfram`Chatbook`ChatMessages`Private`$tokenCountCache = <| |> }, eval ];

    (* Evaluates `eval` as if token counts were never cached: *)
    withoutTokenCountCache // Attributes = { HoldFirst };
    withoutTokenCountCache[ eval_ ] := withTokenCountCache @ Block[
        { Wolfram`Chatbook`ChatMessages`Private`tokenCountCacheKey = None & },
        eval
    ];

    tokenCountCacheSize[ ] := Length @ Wolfram`Chatbook`ChatMessages`Private`$tokenCountCache;

    countTokens[ settings_, messages_List ] :=
        Wolfram`Chatbook`ChatMessages`Private`tokenCount[ settings, # ] & /@ messages;

    $tokenizerNames = { "gpt-4o", "claude-3", "generic", "gpt-4", "chat-bison" };

    $longText = StringRiffle[
        Table[
            "Paragraph " <> ToString @ i <> ": The quick brown fox jumps over the lazy dog. " <>
                "```wl\nTable[Prime[n]^2, {n, " <> ToString @ i <> "}]\n```",
            { i, 50 }
        ],
        "\n\n"
    ];

    (* Messages that have text content, which can be cached: *)
    $textMessages = {
        "Hello world",
        "",
        "[Cell Excised]",
        "Gr\[UDoubleDot]\[SZ]e \:65e5\:672c\:8a9e \[Alpha] + \[Beta] \[Rule] \[Infinity] \|01f600",
        $longText,
        <| "Role" -> "User"     , "Content" -> "How do I compute eigenvalues?" |>,
        <| "Role" -> "System"   , "Content" -> $longText |>,
        <| "Role" -> "Assistant", "Content" -> { "First part.", "Second part." } |>,
        <| "Role" -> "User"     , "Content" -> { <| "Type" -> "Text", "Data" -> "Typed text content" |> } |>
    };

    (* Messages that are counted without using the cache: *)
    $otherMessages = {
        <| "Role" -> "User", "Content" -> "This message already has a count", "TokenCount" -> 42 |>,
        <|
            "Role"    -> "Assistant",
            "Content" -> {
                <| "Type" -> "Reasoning", "Data" -> "Encrypted reasoning is not counted" |>,
                <| "Type" -> "Text"     , "Data" -> "The answer is 391." |>
            }
        |>
    };

    $imageMessage = <|
        "Role"    -> "User",
        "Content" -> { "What is in this image?", Image @ ConstantArray[ 0.5, { 40, 60 } ] }
    |>;
    ,
    Null,
    SameTest -> MatchQ,
    TestID   -> "Definitions"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*tokenCount*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Cached Counts*)
VerificationTest[
    Table[
        Module[ { settings, messages, expected, cold, warm, size },
            settings = tokenizerSettings @ name;
            messages = Join[ $textMessages, $otherMessages ];
            expected = withoutTokenCountCache @ countTokens[ settings, messages ];
            { cold, warm, size } = withTokenCountCache @ {
                countTokens[ settings, messages ],
                countTokens[ settings, messages ],
                tokenCountCacheSize[ ]
            };
            { MatchQ[ expected, { __Integer } ], cold === expected, warm === expected, size }
        ],
        { name, $tokenizerNames }
    ],
    (* Only the distinct text contents are cached ("" and "[Cell Excised]" have the same content): *)
    ConstantArray[ { True, True, True, 7 }, Length @ $tokenizerNames ],
    SameTest -> MatchQ,
    TestID   -> "CachedCountsMatchUncached"
]

VerificationTest[
    Table[
        Module[ { settings, expected },
            settings = tokenizerSettings @ name;
            expected = withoutTokenCountCache @ countTokens[ settings, { $imageMessage, $imageMessage } ];
            withTokenCountCache @ {
                MatchQ[ expected, { n_Integer, n_Integer } ],
                countTokens[ settings, { $imageMessage, $imageMessage } ] === expected,
                tokenCountCacheSize[ ]
            }
        ],
        { name, { "gpt-4o", "claude-3", "generic" } }
    ],
    ConstantArray[ { True, True, 0 }, 3 ],
    SameTest -> MatchQ,
    TestID   -> "ImageContentNotCached"
]

VerificationTest[
    withTokenCountCache @ Module[ { text, gpt, bison },
        text  = "Different tokenizers must never share cached counts: \[Alpha]\[Beta]\[Gamma]";
        gpt   = tokenizerSettings[ "gpt-4o" ];
        bison = tokenizerSettings[ "chat-bison" ];
        {
            Wolfram`Chatbook`ChatMessages`Private`tokenCount[ gpt, text ],
            Wolfram`Chatbook`ChatMessages`Private`tokenCount[ bison, text ],
            Wolfram`Chatbook`ChatMessages`Private`tokenCount[ gpt, text ],
            Wolfram`Chatbook`ChatMessages`Private`tokenCount[ bison, text ],
            Length @ ToCharacterCode[ text, "UTF8" ],
            withoutTokenCountCache @ Wolfram`Chatbook`ChatMessages`Private`tokenCount[ gpt, text ],
            tokenCountCacheSize[ ]
        }
    ],
    { a_Integer, b_Integer, a_, b_, b_, a_, 2 } /; a =!= b,
    SameTest -> MatchQ,
    TestID   -> "SeparateTokenizers"
]

VerificationTest[
    Module[ { settings, text, calls, count },
        settings = tokenizerSettings[ "gpt-4o" ];
        text     = "A cached count does not apply the tokenizer again";
        (* Counts the same text three times and returns the counts and the number of times the tokenizer was applied: *)
        count[ ] := Block[
            { calls = 0, Wolfram`Chatbook`ChatMessages`Private`applyTokenizer0 = (calls++; #1[ #2 ]) & },
            { Table[ Wolfram`Chatbook`ChatMessages`Private`tokenCount[ settings, text ], 3 ], calls }
        ];
        { withoutTokenCountCache @ count[ ], withTokenCountCache @ count[ ] }
    ],
    { { { n_Integer, n_, n_ }, 3 }, { { n_, n_, n_ }, 1 } },
    SameTest -> MatchQ,
    TestID   -> "CacheHitSkipsTokenizer"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Custom Tokenizers*)
VerificationTest[
    withTokenCountCache @ Module[ { text, custom, mismatched },
        text   = "Custom tokenizers are not cached";
        custom = <| "TokenizerName" -> "Custom", "Tokenizer" -> (ConstantArray[ 0, StringLength @ # ] &) |>;
        (* A custom tokenizer that does not correspond to the given tokenizer name: *)
        mismatched = <| custom, "TokenizerName" -> "gpt-4o" |>;
        {
            Wolfram`Chatbook`ChatMessages`Private`tokenCount[ tokenizerSettings[ "gpt-4o" ], text ],
            Wolfram`Chatbook`ChatMessages`Private`tokenCount[ custom, text ],
            Wolfram`Chatbook`ChatMessages`Private`tokenCount[ mismatched, text ],
            StringLength @ text,
            tokenCountCacheSize[ ]
        }
    ],
    { a_Integer, n_Integer, n_, n_, 1 } /; a =!= n,
    SameTest -> MatchQ,
    TestID   -> "CustomTokenizerNotCached"
]

VerificationTest[
    withTokenCountCache @ Module[ { i = 0, settings },
        settings = <| "TokenizerName" -> "Custom", "Tokenizer" -> Function[ ConstantArray[ 0, ++i ] ] |>;
        {
            Table[ Wolfram`Chatbook`ChatMessages`Private`tokenCount[ settings, "Same text" ], 3 ],
            tokenCountCacheSize[ ]
        }
    ],
    { { 1, 2, 3 }, 0 },
    SameTest -> MatchQ,
    TestID   -> "NonDeterministicTokenizerNotCached"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Cache Size*)
VerificationTest[
    withTokenCountCache @ Block[ { Wolfram`Chatbook`ChatMessages`Private`$maxTokenCountCacheSize = 10 },
        Module[ { settings, messages, sizes, keys },
            settings = tokenizerSettings[ "gpt-4o" ];
            messages = Table[ "Message number " <> ToString @ i <> StringRepeat[ " word", i ], { i, 25 } ];
            sizes    = Table[
                Wolfram`Chatbook`ChatMessages`Private`tokenCount[ settings, message ];
                tokenCountCacheSize[ ],
                { message, messages }
            ];
            keys = Keys @ Wolfram`Chatbook`ChatMessages`Private`$tokenCountCache;
            {
                sizes,
                (* The oldest half of the entries is discarded when the cache is full: *)
                keys === ({ "gpt-4o", True, Hash @ # } & /@ Take[ messages, -10 ]),
                countTokens[ settings, messages ] === withoutTokenCountCache @ countTokens[ settings, messages ],
                tokenCountCacheSize[ ] <= 10
            }
        ]
    ],
    { Join[ Range[ 10 ], Range[ 6, 10 ], Range[ 6, 10 ], Range[ 6, 10 ] ], True, True, True },
    SameTest -> MatchQ,
    TestID   -> "CacheSizeIsBounded"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*tokenCheckedMessage*)
VerificationTest[
    Module[ { settings, messages, run, uncached, cold, warm },

        settings = tokenizerSettings[ "gpt-4o" ];
        (* The last message is too large for the remaining budget, so it gets truncated: *)
        messages = Join[ $textMessages, { <| "Role" -> "User", "Content" -> StringRepeat[ $longText, 4 ] |> } ];

        run[ ] := Block[
            {
                Wolfram`Chatbook`Common`$tokenBudget             = 2000,
                Wolfram`Chatbook`Common`$tokenPressure           = 0.0,
                Wolfram`Chatbook`Common`$initialCellStringBudget = 10000,
                Wolfram`Chatbook`Common`$cellStringBudget        = 10000,
                Wolfram`Chatbook`Common`$tokenBudgetLog          = Internal`Bag[ ]
            },
            {
                Wolfram`Chatbook`ChatMessages`Private`tokenCheckedMessage[ settings, # ] & /@ messages,
                Wolfram`Chatbook`Common`$tokenBudget,
                Wolfram`Chatbook`Common`$tokenPressure,
                Wolfram`Chatbook`Common`$cellStringBudget,
                Internal`BagPart[ Wolfram`Chatbook`Common`$tokenBudgetLog, All ]
            }
        ];

        uncached = withoutTokenCountCache @ run[ ];
        { cold, warm } = withTokenCountCache @ { run[ ], run[ ] };

        {
            cold === uncached,
            warm === uncached,
            Length @ Last @ uncached === Length @ messages,
            Last @ First @ uncached =!= Last @ messages
        }
    ],
    { True, True, True, True },
    SameTest -> MatchQ,
    TestID   -> "BudgetSideEffects"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*logUsage*)
VerificationTest[
    Module[ { settings, messages, response, run, uncached, cold, warm },

        settings = tokenizerSettings[ "gpt-4o" ];
        messages = Select[ $textMessages, AssociationQ ];
        response = "The eigenvalues can be computed with `Eigenvalues`.";

        (* First request, then a second request after a tool call: *)
        run[ ] := Block[ { $ChatHandlerData = <| |> },
            Wolfram`Chatbook`Common`logUsage[ settings, messages, response, <| |> ];
            Wolfram`Chatbook`Common`logUsage[
                settings,
                Append[ messages, <| "Role" -> "Assistant", "Content" -> response |> ],
                "Done.",
                <| |>
            ];
            $ChatHandlerData[ "Usage" ]
        ];

        uncached = withoutTokenCountCache @ run[ ];
        { cold, warm } = withTokenCountCache @ { run[ ], run[ ] };

        { uncached, cold === uncached, warm === uncached }
    ],
    { KeyValuePattern @ { "Prompt" -> _Integer, "Completion" -> _Integer, "Requests" -> 2 }, True, True },
    SameTest -> MatchQ,
    TestID   -> "LogUsage"
]

(* An auto-assist chat's handlers run after its own evaluation has ended, possibly in the middle of another chat's
   evaluation that has replaced $ChatHandlerData. The "TaskFinished" handler still logs the usage of its own chat, and
   so do the handlers of the request that it submits for a tool call, which only count the text of their own response: *)
VerificationTest[
    Module[ { settings, other, messages, container, handlers, followUp, checked = 0, expected, actual },

        settings  = tokenizerSettings[ "gpt-4o" ];
        other     = tokenizerSettings[ "chat-bison" ];
        messages  = Select[ $textMessages, AssociationQ ];
        container = <| "FullContent" -> ProgressIndicator[ ], "DynamicContent" -> "" |>;

        expected = Block[ { $ChatHandlerData = <| |> },
            Wolfram`Chatbook`Common`logUsage[ settings, messages, "Hello there", <| |> ];
            Wolfram`Chatbook`Common`logUsage[ settings, messages, "Hello there", <| |> ];
            $ChatHandlerData[ "Usage" ]
        ];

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
                (* Stands in for an auto-assist chat's tool evaluation, which submits the next request from inside
                   the handler: *)
                Wolfram`Chatbook`SendChat`Private`checkResponse = Function[
                    checked++;
                    followUp = Wolfram`Chatbook`SendChat`Private`chatHandlers[ container, None, settings ];
                    container[ "FullContent" ] = "Hello thereHello there";
                ]
            },
            (* The chat's handlers are created after its settings and messages are added to the handler data: *)
            handlers = Wolfram`Chatbook`Common`withChatState[
                Wolfram`Chatbook`Common`addHandlerArguments @ <|
                    "ChatNotebookSettings" -> settings,
                    "Messages"             -> messages
                |>;
                Wolfram`Chatbook`SendChat`Private`chatHandlers[ container, None, settings ]
            ];
            container[ "FullContent" ] = "Hello there";
            (* The other chat has resolved its settings, but hasn't added its messages yet: *)
            actual = Block[ { $ChatHandlerData = <| "ChatNotebookSettings" -> other |> },
                handlers[ "TaskFinished" ][ <| "StatusCode" -> 200 |> ];
                followUp[ "TaskFinished" ][ <| "StatusCode" -> 200 |> ];
                $ChatHandlerData[ "Usage" ]
            ]
        ];

        { checked, actual === expected, expected }
    ],
    { 2, True, KeyValuePattern @ { "Prompt" -> _Integer, "Completion" -> _Integer, "Requests" -> 2 } },
    SameTest -> MatchQ,
    TestID   -> "LogUsage-Late-Handler-GH#1033"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Usage Reported by Services*)

(* The body chunks of a streamed response. An event can be split across chunks: *)
bodyChunks[ events__ ] := Map[
    <| "BodyChunk" -> # |> &,
    StringPartition[ StringJoin[ "data: " <> Developer`WriteRawJSONString[ #, "Compact" -> True ] <> "\n\n" & /@ { events } ], UpTo[ 50 ] ]
];

(* The "Usage" handler argument after requests with the given responses (body chunks, or the result of a synchronous request): *)
usageAfter[ responses__ ] := Block[ { $ChatHandlerData = <| |> },
    Wolfram`Chatbook`Common`logUsage[
        tokenizerSettings[ "gpt-4o" ],
        Select[ $textMessages, AssociationQ ],
        "Hello there",
        Wolfram`Chatbook`Common`reportedUsage @ #
    ] & /@ { responses };
    $ChatHandlerData[ "Usage" ]
];

$estimatedUsage := $estimatedUsage = usageAfter @ { };

$completionsUsage = <|
    "prompt_tokens"             -> 100,
    "completion_tokens"         -> 20,
    "prompt_tokens_details"     -> <| "cached_tokens" -> 60 |>,
    "completion_tokens_details" -> <| "reasoning_tokens" -> 5 |>
|>;

$completionsResponse = bodyChunks[
    <| "choices" -> { <| "delta" -> <| "content" -> "\"usage\":{" |> |> }, "usage" -> Null |>,
    <| "choices" -> { }, "usage" -> $completionsUsage |>
];

$responsesUsage = <|
    "input_tokens"          -> 100,
    "input_tokens_details"  -> <| "cache_write_tokens" -> 30, "cached_tokens" -> 60 |>,
    "output_tokens"         -> 20,
    "output_tokens_details" -> <| "reasoning_tokens" -> 5 |>
|>;

(* A tool can have a parameter named "usage": *)
$usageTool = <| "parameters" -> <| "properties" -> <| "usage" -> <| "type" -> "string" |> |> |> |>;

(* Unlike for the other services, the input tokens don't include cached tokens. The output tokens at the start of a response
   aren't final: *)
$anthropicStart = <|
    "type"    -> "message_start",
    "message" -> <|
        "usage" -> <|
            "input_tokens"                -> 10,
            "cache_creation_input_tokens" -> 30,
            "cache_read_input_tokens"     -> 60,
            "output_tokens"               -> 1,
            "service_tier"                -> "standard"
        |>
    |>
|>;

$anthropicEnd = <|
    "type"  -> "message_delta",
    "usage" -> <| "input_tokens" -> 10, "output_tokens" -> 20, "output_tokens_details" -> <| "thinking_tokens" -> 5 |> |>
|>;

VerificationTest[
    usageAfter @ $completionsResponse,
    <|
        "Prompt"       -> 40,
        "Completion"   -> 15,
        "CacheRead"    -> 60,
        "Reasoning"    -> 5,
        "Requests"     -> 1,
        "RawUsageData" -> { $completionsUsage }
    |>,
    SameTest -> MatchQ,
    TestID   -> "LogUsage-Reported-ChatCompletions"
]

VerificationTest[
    usageAfter @ bodyChunks[
        <| "type" -> "response.created"  , "response" -> <| "tools" -> { $usageTool }, "usage" -> Null            |> |>,
        <| "type" -> "response.completed", "response" -> <| "tools" -> { $usageTool }, "usage" -> $responsesUsage |> |>
    ],
    <|
        "Prompt"       -> 10,
        "Completion"   -> 15,
        "CacheWrite"   -> 30,
        "CacheRead"    -> 60,
        "Reasoning"    -> 5,
        "Requests"     -> 1,
        "RawUsageData" -> { $responsesUsage }
    |>,
    SameTest -> MatchQ,
    TestID   -> "LogUsage-Reported-Responses"
]

VerificationTest[
    usageAfter @ bodyChunks[ $anthropicStart, $anthropicEnd ],
    KeyValuePattern @ {
        "Prompt"       -> 10,
        "Completion"   -> 15,
        "CacheWrite"   -> 30,
        "CacheRead"    -> 60,
        "Reasoning"    -> 5,
        "Requests"     -> 1,
        "RawUsageData" -> { KeyValuePattern @ { "service_tier" -> "standard", "output_tokens" -> 20 } }
    },
    SameTest -> MatchQ,
    TestID   -> "LogUsage-Reported-Anthropic"
]

(* The results of synchronous requests have the raw response, which is in "Response" for chat completions: *)
VerificationTest[
    KeyTake[
        usageAfter[
            <| "RawResponseWXF" -> BinarySerialize @ <| "Response" -> <| "usage" -> $completionsUsage |>, "N" -> 1 |> |>,
            <| "RawResponseWXF" -> BinarySerialize @ <| "usage" -> $responsesUsage |> |>
        ],
        { "Prompt", "Completion", "CacheWrite", "CacheRead", "Requests", "RawUsageData" }
    ],
    <|
        "Prompt"       -> 50,
        "Completion"   -> 30,
        "CacheWrite"   -> 30,
        "CacheRead"    -> 120,
        "Requests"     -> 2,
        "RawUsageData" -> { $completionsUsage, $responsesUsage }
    |>,
    SameTest -> MatchQ,
    TestID   -> "LogUsage-Reported-Synchronous"
]

(* What a service doesn't report is estimated: all of a request without usage data, and the completion of a response from
   Anthropic that was ended early (e.g. by an emulated stop token): *)
VerificationTest[
    {
        Keys @ $estimatedUsage,
        Lookup[ usageAfter[ $completionsResponse, { } ], { "Prompt", "Completion", "Requests" } ] -
            Lookup[ $estimatedUsage, { "Prompt", "Completion", "Requests" } ],
        usageAfter @ bodyChunks @ $anthropicStart
    },
    {
        { "Prompt", "Completion", "Requests" },
        { 40, 15, 1 },
        KeyValuePattern @ { "Prompt" -> 10, "Completion" -> $estimatedUsage[ "Completion" ], "CacheRead" -> 60 }
    },
    SameTest -> MatchQ,
    TestID   -> "LogUsage-Reported-Partial"
]

(* A synchronous chat: *)
VerificationTest[
    Block[
        {
            Wolfram`Chatbook`Common`setProgressDisplay                = Null &,
            Wolfram`Chatbook`SendChat`Private`synchronousChatRequest = <|
                "Content"        -> "Hello",
                "RawResponseWXF" -> BinarySerialize @ <| "usage" -> $responsesUsage |>
            |> &
        },
        {
            Wolfram`Chatbook`AgentEvaluate[
                "Hello",
                <|
                    "LLMEvaluator"     -> "PlainChat",
                    "Model"            -> <| "Service" -> "OpenAI", "Name" -> "gpt-4o" |>,
                    "Authentication"   -> Automatic,
                    "ForceSynchronous" -> True,
                    "PromptGenerators" -> { },
                    "ToolsEnabled"     -> False
                |>
            ],
            Lookup[ $ChatHandlerData[ "Usage" ], { "Prompt", "Completion", "RawUsageData" } ]
        }
    ],
    { "Hello", { 10, 15, { $responsesUsage } } },
    SameTest -> MatchQ,
    TestID   -> "LogUsage-Reported-Synchronous-Chat"
]

(* xAI's completion tokens don't include reasoning, so it must not be subtracted from them: *)
VerificationTest[
    Lookup[
        usageAfter @ bodyChunks @ <|
            "usage" -> <|
                "prompt_tokens"             -> 32,
                "completion_tokens"         -> 9,
                "total_tokens"              -> 135,
                "completion_tokens_details" -> <| "reasoning_tokens" -> 94 |>
            |>
        |>,
        { "Prompt", "Completion", "Reasoning" }
    ],
    { 32, 9, 94 },
    SameTest -> MatchQ,
    TestID   -> "LogUsage-Reported-xAI"
]

(* The numbers of a service don't always add up (OpenRouter gave these for MiniMax M3). That must not end the chat: *)
VerificationTest[
    Lookup[
        usageAfter @ bodyChunks @ <|
            "usage" -> <|
                "prompt_tokens"             -> 9098,
                "completion_tokens"         -> 36,
                "total_tokens"              -> 9134,
                "completion_tokens_details" -> <| "reasoning_tokens" -> 37 |>
            |>
        |>,
        { "Prompt", "Completion", "Reasoning" }
    ],
    { 9098, -1, 37 },
    SameTest -> MatchQ,
    TestID   -> "LogUsage-Reported-Inconsistent"
]

(* A tool call that a model writes as text ends the response early (see emulatedStopTokens), so its usage is estimated.
   That doesn't count the result of the tool: *)
VerificationTest[
    Module[ { replies = { "/lookup_value\na\n/exec", "/lookup_value\nb\n/exec", "Done." }, submit },
        submit[ _, _, opts___ ] := With[ { handlers = Lookup[ { opts }, HandlerFunctions ] },
            handlers[ "BodyChunkReceived" ] @ <|
                "BodyChunk"          -> "",
                "BodyChunkProcessed" -> { <| "ContentChunk" -> First @ replies |> }
            |>;
            replies = Rest @ replies;
            handlers[ "TaskFinished" ] @ <| "StatusCode" -> 200 |>;
            None
        ];
        (* Tool evaluation writes the task to the output cell, which doesn't exist here: *)
        Quiet[
            Internal`InheritedBlock[ { Wolfram`Chatbook`Tools`Private`$toolBox },
                Wolfram`Chatbook`AgentEvaluate[
                    "Hello",
                    <|
                        "LLMEvaluator"        -> "PlainChat",
                        "Model"               -> <| "Service" -> "OpenAI", "Name" -> "gpt-5.4" |>,
                        "Authentication"      -> Automatic,
                        "RequestMethod"       -> "ChatCompletions",
                        "PromptGenerators"    -> { },
                        "ToolsEnabled"        -> True,
                        "ToolMethod"          -> "Simple",
                        "Tools"               -> { LLMTool[ { "lookup_value", "" }, "name", StringRepeat[ "word ", 1000 ] & ] },
                        "ProcessingFunctions" -> <| "ChatSubmit" -> submit |>
                    |>
                ]
            ],
            { FrontEndObject::notavail, General::stop }
        ];
        Lookup[ $ChatHandlerData[ "Usage" ], { "Requests", "Completion" } ]
    ],
    { 3, _? (LessThan[ 50 ]) },
    SameTest -> MatchQ,
    TestID   -> "LogUsage-Emulated-Stop"
]

(* The handlers of two chats that stream at the same time only log the usage of their own response: *)
VerificationTest[
    Block[
        {
            $ChatHandlerData = <| |>,
            Wolfram`Chatbook`Common`$lastTask,
            Wolfram`Chatbook`Common`$lastCellObject,
            Wolfram`Chatbook`SendChat`Private`$debugLog          = Internal`Bag[ ],
            Wolfram`Chatbook`Common`getHandlerFunctions          = <| |> &,
            Wolfram`Chatbook`Common`dynamicSplitQ                = False &,
            Wolfram`Chatbook`SendChat`Private`feTaskQ            = False &,
            Wolfram`Chatbook`SendChat`Private`getToolFormatter   = None &,
            Wolfram`Chatbook`SendChat`Private`makeStopTokens     = None &,
            Wolfram`Chatbook`SendChat`Private`emulatedStopTokens = None &,
            Wolfram`Chatbook`SendChat`Private`trimStopTokens     = Null &,
            Wolfram`Chatbook`SendChat`Private`writeChunk         = Null &,
            Wolfram`Chatbook`SendChat`Private`checkResponse      = Null &
        },
        Module[ { settings, container, first, second, usage },
            settings  = tokenizerSettings[ "gpt-4o" ];
            container = <| "FullContent" -> "Hello there", "DynamicContent" -> "" |>;
            Wolfram`Chatbook`Common`addHandlerArguments @ <|
                "ChatNotebookSettings" -> settings,
                "Messages"             -> Select[ $textMessages, AssociationQ ]
            |>;
            { first, second } = Table[ Wolfram`Chatbook`SendChat`Private`chatHandlers[ container, None, settings ], 2 ];
            MapThread[
                (first[ "BodyChunkReceived" ][ #1 ]; second[ "BodyChunkReceived" ][ #2 ]) &,
                PadRight[
                    { $completionsResponse, bodyChunks[ $anthropicStart, $anthropicEnd ] },
                    Automatic,
                    <| "BodyChunk" -> "" |>
                ]
            ];
            usage[ handlers_ ] := (
                KeyDropFrom[ $ChatHandlerData, "Usage" ];
                handlers[ "TaskFinished" ][ <| "StatusCode" -> 200 |> ];
                Lookup[ $ChatHandlerData[ "Usage" ], { "Prompt", "CacheWrite", "Requests" }, None ]
            );
            { usage @ first, usage @ second }
        ]
    ],
    { { 40, None, 1 }, { 10, 30, 1 } },
    SameTest -> MatchQ,
    TestID   -> "LogUsage-Reported-Concurrent-Chats"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Token Count Estimates*)

(* The tokenizers of the current models estimate the token count of text, which doesn't need a NetEncoder: *)
VerificationTest[
    withTokenCountCache @ Block[
        {
            Wolfram`Chatbook`Common`$cachedTokenizers = KeyDrop[
                Wolfram`Chatbook`Common`$cachedTokenizers,
                { "gpt-4o-text", "claude", "gpt-2" }
            ]
        },
        {
            countTokens[ tokenizerSettings @ #, { $longText } ] & /@ { "gpt-4o", "claude-3", "generic" },
            Keys @ KeyTake[ Wolfram`Chatbook`Common`$cachedTokenizers, { "gpt-4o-text", "claude", "gpt-2" } ]
        }
    ],
    { { { n_Integer? Positive }, { n_ }, { n_ } }, { } },
    SameTest -> MatchQ,
    TestID   -> "Estimate-NoNetEncoder"
]

(* The estimate must not be below the exact counts for typical content, and not far above them: *)
VerificationTest[
    Module[ { texts, estimates, exact },
        texts = {
            $longText,
            "How do I compute the eigenvalues of a matrix, and which function plots them in the complex plane?",
            "Plot3D[Sin[x] Cos[y], {x, 0, 2 Pi}, {y, 0, 2 Pi}, PlotRange -> All, ColorFunction -> \"Rainbow\"]",
            StringRiffle[ Table[ ToString @ N[ Sqrt @ i, 10 ], { i, 200 } ], ", " ],
            StringRiffle[ "paclet:ref/" <> # <> "#" <> ToString @ Hash @ # & /@ Take[ Names[ "System`*Plot*" ], 60 ], "
" ],
            (* Russian, which the claude tokenizer counts at about four times the gpt-4o count: *)
            StringJoin[
                "\:0424\:0443\:043d\:043a\:0446\:0438\:044f Plot \:0440\:0438\:0441\:0443\:0435\:0442 ",
                "\:043a\:0440\:0438\:0432\:0443\:044e \:0434\:043b\:044f \:0444\:0443\:043d\:043a\:0446\:0438\:0438 ",
                "\:043e\:0434\:043d\:043e\:0439 \:043f\:0435\:0440\:0435\:043c\:0435\:043d\:043d\:043e\:0439. ",
                "\:0418\:0441\:043f\:043e\:043b\:044c\:0437\:0443\:0439\:0442\:0435 Plot[{Sin[x], Cos[x]}, {x, 0, 2 ",
                "Pi}], \:0447\:0442\:043e\:0431\:044b \:043f\:043e\:043a\:0430\:0437\:0430\:0442\:044c ",
                "\:043e\:0431\:0435 \:043a\:0440\:0438\:0432\:044b\:0435 \:043d\:0430 \:043e\:0434\:043d\:0438\:0445 ",
                "\:043e\:0441\:044f\:0445, \:0438 \:0434\:043e\:0431\:0430\:0432\:044c\:0442\:0435 PlotLegends, ",
                "\:0447\:0442\:043e\:0431\:044b \:043f\:043e\:0434\:043f\:0438\:0441\:0430\:0442\:044c \:0438\:0445."
            ],
            ExampleData @ { "Text", "DeclarationOfIndependence" }
        };
        estimates = Wolfram`Chatbook`Common`estimateTokenCount /@ texts;
        exact = Table[
            Length @ Wolfram`Chatbook`Common`cachedTokenizer[ name ][ text ],
            { name, { "gpt-4o-text", "claude" } },
            { text, texts }
        ];
        {
            And @@ Thread[ estimates >= Max /@ Transpose @ exact ],
            And @@ Thread[ estimates <= 1.6 * Max /@ Transpose @ exact ]
        }
    ],
    { True, True },
    TestID -> "Estimate-NotBelowExactCounts"
]

VerificationTest[
    {
        Wolfram`Chatbook`Common`estimateTokenCount[ "" ],
        Wolfram`Chatbook`Common`estimateTokenCount /@ { "a", " ", "
", "\[Alpha]", "\:65e5", "\|01f600", "7" },
        Length @ Wolfram`Chatbook`ChatMessages`Private`estimatedTokenizer[ "Hello world" ] === Wolfram`Chatbook`Common`estimateTokenCount[ "Hello world" ],
        (* Texts of the same kind are counted in proportion to their length: *)
        Wolfram`Chatbook`Common`estimateTokenCount @ StringRepeat[ $longText <> "

", 20 ] / Wolfram`Chatbook`Common`estimateTokenCount[ $longText <> "

" ]
    },
    { 0, { __Integer? Positive }, True, n_ /; 19.9 <= n <= 20.1 },
    SameTest -> MatchQ,
    TestID   -> "Estimate-EdgeCases"
]

(* Exact counts are still available, and the two kinds of counts are cached separately: *)
VerificationTest[
    withTokenCountCache @ Module[ { settings, estimated, exact },
        settings  = tokenizerSettings[ "gpt-4o" ];
        estimated = Wolfram`Chatbook`ChatMessages`Private`tokenCount[ settings, $longText ];
        exact     = Block[ { Wolfram`Chatbook`Common`$estimateTokenCounts = False }, Wolfram`Chatbook`ChatMessages`Private`tokenCount[ settings, $longText ] ];
        {
            estimated === Wolfram`Chatbook`Common`estimateTokenCount @ $longText,
            exact === Length @ Wolfram`Chatbook`Common`cachedTokenizer[ "gpt-4o-text" ][ $longText ],
            estimated =!= exact,
            Wolfram`Chatbook`ChatMessages`Private`tokenCount[ settings, $longText ] === estimated,
            Wolfram`Chatbook`ChatMessages`Private`tokenCount[ tokenizerSettings[ "gpt-4o-text" ], $longText ] === exact
        }
    ],
    { True, True, True, True, True },
    TestID -> "Estimate-ExactCounts"
]

(* A message is left empty when the remaining budget is too small for any of it: *)
VerificationTest[
    Table[
        Block[
            {
                Wolfram`Chatbook`Common`$tokenBudget             = budget,
                Wolfram`Chatbook`Common`$tokenPressure           = 0.0,
                Wolfram`Chatbook`Common`$initialCellStringBudget = 10000,
                Wolfram`Chatbook`Common`$cellStringBudget        = 10000,
                Wolfram`Chatbook`Common`$tokenBudgetLog          = Internal`Bag[ ]
            },
            StringLength @ Wolfram`Chatbook`ChatMessages`Private`tokenCheckedMessage[
                tokenizerSettings[ "gpt-4o" ],
                <| "Role" -> "User", "Content" -> $longText |>
            ][ "Content" ]
        ],
        { budget, { 0, 1, 5, 100 } }
    ],
    { 0, 0, 0, n_Integer /; n > 100 },
    SameTest -> MatchQ,
    TestID   -> "TinyBudget"
]

(* :!CodeAnalysis::EndBlock:: *)
