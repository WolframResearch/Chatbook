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

(* Evaluates eval with $settings bound to resolved chat settings that use a counting prompt generator: *)
withCacheSettings // Attributes = { HoldRest };
withCacheSettings[ extra_Association, eval_ ] := Wolfram`Chatbook`Common`withChatState @ Module[ { settings },
    $calls     = 0;
    $generator = LLMPromptGenerator[ "Generated prompt " <> ToString[ ++$calls ] &, "Messages" ];
    settings   = Wolfram`Chatbook`Common`resolveAutoSettings @ Wolfram`Chatbook`Common`mergeChatSettings @ {
        Wolfram`Chatbook`Common`$defaultChatSettings,
        <|
            "LLMEvaluator"     -> "PlainChat",
            "Model"            -> <| "Service" -> "OpenAI", "Name" -> "gpt-4o" |>,
            "PromptGenerators" -> { $generator },
            extra
        |>
    };
    Block[ { $CurrentChatSettings = settings, $settings = settings }, eval ]
];

(* Constructs the messages of a request and gives them along with the sown chat data: *)
constructWithData[ settings_, messages_ ] :=
    MapAt[
        Association @* Flatten,
        Reap[ Wolfram`Chatbook`Common`constructMessages[ settings, messages ], Wolfram`Chatbook`Common`$chatDataTag ],
        2
    ];

(* The parts of messages that are sent: *)
sentMessages[ messages_ ] := KeyTake[ messages, { "Role", "Content" } ];

(* The text of a message: *)
contentString[ message_ ] := StringJoin @ Flatten @ { message[ "Content" ] };

(* Constructs the request that follows a tool call, as toolEvaluation in SendChat.wl does: the messages of the first
   request come back in the settings' "Data" (toolLoopBaseMessages), and are followed by the tool request and the tool
   response (simplified here): *)
toolLoopMessages[ settings_, data_ ] :=
    Wolfram`Chatbook`Common`constructToolResponseMessages[
        <| settings, "Data" -> data |>,
        Join[
            Wolfram`Chatbook`SendChat`Private`toolLoopBaseMessages @ <| settings, "Data" -> data |>,
            {
                <| "Role" -> "Assistant", "Content" -> "/wl\n1 + 1\n/exec", "ToolRequest" -> True |>,
                <| "Role" -> "System", "Content" -> "2", "ToolResponse" -> True |>
            }
        ]
    ];

$firstMessages = {
    <| "Role" -> "System", "Content" -> "System prompt" |>,
    <| "Role" -> "User"  , "Content" -> "Hello"         |>
};

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Settings*)
VerificationTest[
    withCacheSettings[ <| |>, $settings[ "PromptCacheOptimization" ] ],
    True,
    SameTest -> MatchQ,
    TestID   -> "PromptCacheOptimization-Automatic"
]

VerificationTest[
    withCacheSettings[ <| "PromptCacheOptimization" -> False |>, $settings[ "PromptCacheOptimization" ] ],
    False,
    SameTest -> MatchQ,
    TestID   -> "PromptCacheOptimization-False"
]

(* Turn messages are system messages after the user message, which some services don't handle as needed. Anthropic gets
   them as user messages instead (see "Anthropic Cache Control" below): *)
VerificationTest[
    withCacheSettings[ <| "Model" -> # |>, $settings[ "PromptCacheOptimization" ] ] & /@ {
        <| "Service" -> "Anthropic", "Name" -> "claude-sonnet-4-5" |>,
        <| "Service" -> "MistralAI", "Name" -> "codestral-latest" |>,
        <| "Service" -> "TogetherAI", "Name" -> "mistralai/Mistral-7B-Instruct-v0.3" |>
    },
    { True, False, False },
    SameTest -> MatchQ,
    TestID   -> "PromptCacheOptimization-ModelDependent"
]

(* The prompt templates of several models in Ollama only work if the user's message is the last one. The context length is
   given, since it would be requested from the Ollama server otherwise: *)
VerificationTest[
    withCacheSettings[
        <| "Model" -> <| "Service" -> "Ollama", "Name" -> # |>, "MaxContextTokens" -> 8192 |>,
        Lookup[ First @ constructWithData[ $settings, $firstMessages ], "Role" ]
    ] & /@ { "llama3.2:1b", "gemma2:2b", "gpt-oss:20b" },
    ConstantArray[ { "System", "System", "User" }, 3 ],
    SameTest -> MatchQ,
    TestID   -> "PromptCacheOptimization-Ollama-GH#2232"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Turn Messages*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Placement*)

(* Generated prompts are appended after the user message instead of being inserted after the system message: *)
VerificationTest[
    withCacheSettings[ <| |>, sentMessages @ First @ constructWithData[ $settings, $firstMessages ] ],
    {
        <| "Role" -> "System", "Content" -> "System prompt"      |>,
        <| "Role" -> "User"  , "Content" -> "Hello"              |>,
        <| "Role" -> "System", "Content" -> "Generated prompt 1" |>
    },
    SameTest -> MatchQ,
    TestID   -> "TurnMessages-AfterUserMessage"
]

VerificationTest[
    withCacheSettings[
        <| "PromptCacheOptimization" -> False |>,
        sentMessages @ First @ constructWithData[ $settings, $firstMessages ]
    ],
    {
        <| "Role" -> "System", "Content" -> "System prompt"      |>,
        <| "Role" -> "System", "Content" -> "Generated prompt 1" |>,
        <| "Role" -> "User"  , "Content" -> "Hello"              |>
    },
    SameTest -> MatchQ,
    TestID   -> "TurnMessages-LegacyPosition"
]

(* The ID of the turn's record is sown as chat data, so it can be written to the output cell: *)
VerificationTest[
    withCacheSettings[ <| |>, Last @ constructWithData[ $settings, $firstMessages ] ],
    KeyValuePattern[ "PromptCacheID" -> _String ],
    SameTest -> MatchQ,
    TestID   -> "TurnMessages-RecordID"
]

VerificationTest[
    withCacheSettings[
        <| "PromptCacheOptimization" -> False |>,
        KeyExistsQ[ Last @ constructWithData[ $settings, $firstMessages ], "PromptCacheID" ]
    ],
    False,
    SameTest -> MatchQ,
    TestID   -> "TurnMessages-NoRecordIDLegacy"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Tool Loop*)

(* The request after a tool call only appends to the messages of the first request: *)
VerificationTest[
    withCacheSettings[
        <| |>,
        Module[ { first, data, second },
            { first, data } = constructWithData[ $settings, $firstMessages ];
            second = toolLoopMessages[ $settings, data ];
            {
                $calls,
                Take[ sentMessages @ second, Length @ first ] === sentMessages @ first,
                Length @ second - Length @ first
            }
        ]
    ],
    { 1, True, 2 },
    SameTest -> MatchQ,
    TestID   -> "TurnMessages-ToolLoopAppendsOnly"
]

(* Prompt generators do not run again after a tool call, even if they did not give anything the first time: *)
VerificationTest[
    withCacheSettings[
        <| "PromptGenerators" -> { LLMPromptGenerator[ (++$emptyCalls; "") &, "Messages" ] } |>,
        Module[ { first, data },
            $emptyCalls = 0;
            { first, data } = constructWithData[ $settings, $firstMessages ];
            toolLoopMessages[ $settings, data ];
            $emptyCalls
        ]
    ],
    1,
    SameTest -> MatchQ,
    TestID   -> "TurnMessages-ToolLoopNoRerun"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*History*)

(* Converts cells to messages for a request, as the history of a chat notebook is converted: *)
turnRequest[ settings_, cells_ ] := constructWithData[ settings, cells ];

(* The output cell of the first turn refers to the record, so its messages are sent again in the second turn and the
   first request is a prefix of the second one: *)
VerificationTest[
    withCacheSettings[
        <| |>,
        Module[ { first, data, output, second },
            { first, data } = turnRequest[ $settings, { Cell[ "Hello", "ChatInput" ] } ];
            output = Cell[ "Hi there", "ChatOutput", TaggingRules -> <| "PromptCacheID" -> data[ "PromptCacheID" ] |> ];
            second = First @ turnRequest[ $settings, { Cell[ "Hello", "ChatInput" ], output, Cell[ "Next", "ChatInput" ] } ];
            {
                Take[ sentMessages @ second, Length @ first ] === sentMessages @ first,
                Cases[ sentMessages @ Drop[ second, Length @ first ], KeyValuePattern[ "Content" -> c_ ] :> c ]
            }
        ]
    ],
    { True, { "Hi there", "Next", "Generated prompt 2" } },
    SameTest -> MatchQ,
    TestID   -> "TurnMessages-HistoryPrefix"
]

(* Without a record (e.g. after restarting the kernel), the history is converted from the cells only: *)
VerificationTest[
    withCacheSettings[
        <| |>,
        Cases[
            sentMessages @ First @ turnRequest[
                $settings,
                {
                    Cell[ "Hello", "ChatInput" ],
                    Cell[ "Hi there", "ChatOutput", TaggingRules -> <| "PromptCacheID" -> "not-a-record" |> ],
                    Cell[ "Next", "ChatInput" ]
                }
            ],
            KeyValuePattern[ "Content" -> c_String ] /; StringStartsQ[ c, "Generated prompt" ] :> c
        ]
    ],
    { "Generated prompt 1" },
    SameTest -> MatchQ,
    TestID   -> "TurnMessages-HistoryMissingRecord"
]

(* Records are only used with the PromptCacheOptimization setting: *)
VerificationTest[
    Module[ { data },
        data = withCacheSettings[ <| |>, Last @ turnRequest[ $settings, { Cell[ "Hello", "ChatInput" ] } ] ];
        withCacheSettings[
            <| "PromptCacheOptimization" -> False |>,
            Cases[
                sentMessages @ First @ turnRequest[
                    $settings,
                    {
                        Cell[ "Hello", "ChatInput" ],
                        Cell[ "Hi there", "ChatOutput", TaggingRules -> <| "PromptCacheID" -> data[ "PromptCacheID" ] |> ],
                        Cell[ "Next", "ChatInput" ]
                    }
                ],
                KeyValuePattern[ "Content" -> c_String ] /; StringStartsQ[ c, "Generated prompt" ] :> c
            ]
        ]
    ],
    { "Generated prompt 1" },
    SameTest -> MatchQ,
    TestID   -> "TurnMessages-HistoryLegacy"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Text-Based Tool Calls*)

(* The raw text of a tool call when it is evaluated: written by the model, where the stop token ended it ("ENDTOOLCALL"
   leaves the line break before it, and "\n/exec" the last argument line), or written by Chatbook for a call that the
   model made through the service API in hybrid mode (toolRequestToString in LLMUtilities.wl): *)
textToolCall[ "Simple", "Model" , code_ ] := "/wl\n" <> code;
textToolCall[ "Simple", "Hybrid", code_ ] := "\n/wl\n" <> code;
textToolCall[ _, "Model" , code_ ] := "TOOLCALL: wolfram_language_evaluator\n{\"code\":\"" <> code <> "\"}\nENDARGUMENTS\n";
textToolCall[ _, "Hybrid", code_ ] := "\nTOOLCALL: wolfram_language_evaluator\n{\"code\":\"" <> code <> "\"}\nENDARGUMENTS";

(* The requests after each of two tool calls in a turn, and the first request of the next turn. The requests after a
   tool call are built as toolEvaluation in SendChat.wl builds them, from the raw text of the response so far, and the
   tool results are appended to it with appendToolResult. The next turn's history comes from the formatted output cell.
   `between` is the text before the second tool call: *)
textToolTurnRequests[ method_, style_ ] := textToolTurnRequests[ method, style, "Now the next step.\n" ];

textToolTurnRequests[ method_, style_, between_String ] := withCacheSettings[
    <| "ToolMethod" -> method |>,
    Module[ { first, data, settings, response, toolCallRequest, requests, text, output },
        { first, data } = constructWithData[ $settings, { Cell[ "Hello", "ChatInput" ] } ];
        settings = <| $settings, "Data" -> data |>;
        response = <| "FullContent" -> "", "DynamicContent" -> "" |>;
        toolCallRequest[ before_, code_, result_, id_ ] := Module[ { request },
            response[ "FullContent" ] = response[ "FullContent" ] <> before <> textToolCall[ method, style, code ];
            request = Wolfram`Chatbook`SendChat`Private`prepareMessagesForLLM[
                settings,
                Wolfram`Chatbook`Common`constructToolResponseMessages[
                    settings,
                    Flatten @ {
                        Wolfram`Chatbook`SendChat`Private`toolLoopBaseMessages @ settings,
                        <|
                            "Role"        -> "Assistant",
                            "Content"     -> Wolfram`Chatbook`SendChat`Private`appendToolCallEndToken[
                                settings,
                                StringTrim @ response[ "FullContent" ]
                            ],
                            "ToolRequest" -> True
                        |>,
                        Wolfram`Chatbook`SendChat`Private`makeToolResponseMessage[ settings, result, None ]
                    }
                ]
            ];
            Wolfram`Chatbook`SendChat`Private`appendToolResult[ response, settings, result, id ];
            request
        ];
        requests = {
            toolCallRequest[ "Let me compute that.\n\n", "1+1", "2", "aaaaaaaaa" ],
            toolCallRequest[ between, "2+2", "4", "bbbbbbbbb" ]
        };
        text = response[ "FullContent" ] <> "The answer is 4.";
        output = Block[ { $ChatHandlerData = <| "ToolShortNames" -> <| "wl" -> $DefaultTools[ "WolframLanguageEvaluator" ] |> |> },
            Replace[ FormatChatOutput[ text, <| "Status" -> "Finished" |> ], RawBoxes @ Cell[ t_TextData, ___ ] :> t ]
        ];
        Append[
            requests,
            Wolfram`Chatbook`SendChat`Private`prepareMessagesForLLM[
                $settings,
                First @ constructWithData[
                    $settings,
                    {
                        Cell[ "Hello", "ChatInput" ],
                        Cell[ output, "ChatOutput", TaggingRules -> <| "PromptCacheID" -> data[ "PromptCacheID" ] |> ],
                        Cell[ "Thanks", "ChatInput" ]
                    }
                ]
            ]
        ]
    ]
];

(* Whether a request sent after a tool call is cached in the next request: the messages before its assistant message
   are the same, and the assistant message is a prefix of the next one. The tool response at the end of a request is
   in the assistant message of the next one instead, so the cache ends there: *)
cachedInNextQ[ request_, next_ ] := Module[ { a, b, n },
    a = sentMessages @ Most @ request;
    b = sentMessages @ next;
    n = Length @ a;
    Length @ b >= n && Take[ b, n - 1 ] === Most @ a && StringStartsQ[ contentString @ b[[ n ]], contentString @ Last @ a ]
];

(* The text that is sent during a turn has the same whitespace around tool calls as the text rebuilt from the output
   cell in later requests, so each request is cached in the next one: *)
VerificationTest[
    Table[
        With[ { requests = textToolTurnRequests[ method, style ] },
            MapThread[ cachedInNextQ, { Most @ requests, Rest @ requests } ]
        ],
        { method, { "Textual", "JSON", "Simple" } },
        { style, { "Model", "Hybrid" } }
    ],
    ConstantArray[ True, { 3, 2, 2 } ],
    SameTest -> MatchQ,
    TestID   -> "TextToolCalls-CachedInNextRequest-GH#1976"
]

(* Also when the second tool call follows the first, which the output cell has one line break after (GH#2045): *)
VerificationTest[
    Table[
        With[ { requests = textToolTurnRequests[ method, style, "" ] },
            MapThread[ cachedInNextQ, { Most @ requests, Rest @ requests } ]
        ],
        { method, { "Textual", "JSON", "Simple" } },
        { style, { "Model", "Hybrid" } }
    ],
    ConstantArray[ True, { 3, 2, 2 } ],
    SameTest -> MatchQ,
    TestID   -> "TextToolCalls-Consecutive-CachedInNextRequest-GH#2045"
]

(* Only the whitespace around tool calls in assistant messages is changed. Text that looks like a tool call elsewhere is
   left alone, and so is the indentation of the line after a tool result: *)
VerificationTest[
    Wolfram`Chatbook`SendChat`Private`prepareMessagesForLLM0[
        <| "ToolMethod" -> "Simple" |>,
        {
            <| "Role" -> "System", "Content" -> "Write this before a tool call:\n\n/command\narg" |>,
            <|
                "Role"    -> "Assistant",
                "Content" -> StringJoin[
                    "See /usr/bin, here:\n\n/usr/bin/python\nUse the syntax TOOLCALL: name.  \n\n/wl  \n1+1\n/exec\n",
                    "RESULT\n2\nENDRESULT(abcdefghi)\n\n    indented\n"
                ]
            |>
        }
    ],
    {
        <| "Role" -> "System", "Content" -> "Write this before a tool call:\n\n/command\narg" |>,
        <|
            "Role"    -> "Assistant",
            "Content" -> StringJoin[
                "See /usr/bin, here:\n\n/usr/bin/python\nUse the syntax TOOLCALL: name.\n/wl  \n1+1\n/exec\n",
                "RESULT\n2\nENDRESULT\n    indented"
            ]
        |>
    },
    SameTest -> SameQ,
    TestID   -> "TextToolCalls-Normalization-GH#1976"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Token Budget*)

(* Each request of a chat starts with a new chat state: *)
cacheRequest[ extra_, cells_ ] := withCacheSettings[ extra, constructWithData[ $settings, cells ] ];

(* Turn messages in the history that don't fit in the token budget are left out instead of being shortened. History
   is dropped in blocks, so of the 9 turn messages here either 1 (only the current turn), 5 or 9 are sent. The budget
   is inside the range that gives 5 (6500 to 8000 do, 6000 gives 1 and 9000 gives 9; the range moves with the size of
   the base prompt). A budget of 4000 only fit the current turn, which shows nothing about the history: *)
VerificationTest[
    Module[ { extra, cells, data, messages, kept },
        extra = <|
            "MaxContextTokens" -> 7500,
            "PromptGenerators" -> { LLMPromptGenerator[ StringRepeat[ "generated ", 300 ] &, "Messages" ] }
        |>;
        cells = { };
        Do[
            AppendTo[ cells, Cell[ "question " <> ToString @ i, "ChatInput" ] ];
            data = Last @ cacheRequest[ extra, cells ];
            AppendTo[
                cells,
                Cell[ "answer " <> ToString @ i, "ChatOutput", TaggingRules -> <| "PromptCacheID" -> data[ "PromptCacheID" ] |> ]
            ],
            { i, 8 }
        ];
        messages = First @ cacheRequest[ extra, Append[ cells, Cell[ "last question", "ChatInput" ] ] ];
        kept     = Cases[
            messages,
            KeyValuePattern @ { "PromptGenerated" -> True, "Content" -> content_ } :>
                StringTrim @ StringJoin @ Cases[ Flatten @ { content }, _String ]
        ];
        {
            MatchQ[ messages, { __Association } ],
            Length @ kept,
            (* The ones that are sent are complete: *)
            Union @ kept === { StringTrim @ StringRepeat[ "generated ", 300 ] }
        }
    ],
    { True, 5, True },
    SameTest -> MatchQ,
    TestID   -> "TurnMessages-HistoryOverBudget"
]

(* Turns without turn messages don't need a record: *)
VerificationTest[
    Module[ { data },
        data = Last @ cacheRequest[ <| "PromptGenerators" -> { } |>, { Cell[ "Hello", "ChatInput" ] } ];
        { StringQ @ data[ "PromptCacheID" ], Wolfram`Chatbook`PromptCache`Private`promptCacheRecord @ data[ "PromptCacheID" ] }
    ],
    { True, _Missing },
    SameTest -> MatchQ,
    TestID   -> "TurnMessages-NoEmptyRecords"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Base Prompt Hints*)

(* A prompt generator that makes base prompt components needed, like content of the conversation would: *)
needsGenerator[ names_ ] := LLMPromptGenerator[ (Wolfram`Chatbook`Common`needsBasePrompt /@ names; "Generated") &, "Messages" ];

$cellLabelsText = "NEVER include \"In[...]:=\"";
$uriText        = "Both stand for the thing itself";
$firstCells     = { Cell[ "Hello", "ChatInput" ] };

systemContent[ messages_ ] := contentString @ First @ messages;
hintCount[ messages_ ] := Total[ StringCount[ contentString @ #, "<system-hint>" ] & /@ messages ];

(* Components needed because of the content are sent as a hint after the user message instead of in the system prompt: *)
VerificationTest[
    withCacheSettings[
        <| "PromptGenerators" -> { needsGenerator @ { "CellLabels" } } |>,
        Module[ { messages },
            messages = First @ constructWithData[ $settings, $firstCells ];
            {
                StringContainsQ[ systemContent @ messages, $cellLabelsText ],
                Lookup[ messages, "Role" ],
                StringContainsQ[ contentString @ Last @ messages, "<system-hint>" ~~ ___ ~~ $cellLabelsText ]
            }
        ]
    ],
    { False, { "System", "User", "System" }, True },
    SameTest -> MatchQ,
    TestID   -> "BasePromptHints-NotInSystemPrompt"
]

VerificationTest[
    withCacheSettings[
        <| "PromptCacheOptimization" -> False, "PromptGenerators" -> { needsGenerator @ { "CellLabels" } } |>,
        Module[ { messages },
            messages = First @ constructWithData[ $settings, $firstCells ];
            { StringContainsQ[ systemContent @ messages, $cellLabelsText ], hintCount @ messages }
        ]
    ],
    { True, 0 },
    SameTest -> MatchQ,
    TestID   -> "BasePromptHints-Legacy"
]

(* The system prompt doesn't depend on the content of the conversation: *)
VerificationTest[
    Table[
        SameQ @@ Table[
            withCacheSettings[
                <| "LLMEvaluator" -> persona, "PromptGenerators" -> { needsGenerator @ names } |>,
                systemContent @ First @ constructWithData[ $settings, $firstCells ]
            ],
            { names, { { }, { "CellLabels" }, { "ExpressionURIs", "Checkboxes" } } }
        ],
        { persona, { "PlainChat", "CodeAssistant" } }
    ],
    { True, True },
    SameTest -> MatchQ,
    TestID   -> "BasePromptHints-SameSystemPrompt"
]

(* The notebook tools are part of the settings, so a chat that has them is told how to read their cell syntax in its
   system prompt, and not in a hint: *)
VerificationTest[
    Table[
        withCacheSettings[
            <| "LLMEvaluator" -> "CodeAssistant" |>,
            Block[ { Wolfram`Chatbook`Common`$selectedTools = KeyTake[ Wolfram`Chatbook`$DefaultTools, tools ] },
                With[ { messages = First @ constructWithData[ $settings, $firstCells ] },
                    StringContainsQ[ #, "Notebook cells are shown as <cell id='c3' style='Input'>" ] & /@
                        { systemContent @ messages, StringJoin[ contentString /@ Rest @ messages ] }
                ]
            ]
        ],
        { tools, { { "ReadCells" }, { "NotebookReader" } } }
    ],
    { { True, False }, { False, False } },
    SameTest -> MatchQ,
    TestID   -> "BasePromptHints-CellSyntaxInSystemPrompt"
]

(* A hint is sent once per conversation: *)
VerificationTest[
    Module[ { extra, first, data, second },
        extra = <| "PromptGenerators" -> { needsGenerator @ { "CellLabels" } } |>;
        { first, data } = cacheRequest[ extra, $firstCells ];
        second = First @ cacheRequest[
            extra,
            {
                Cell[ "Hello", "ChatInput" ],
                Cell[ "Hi there", "ChatOutput", TaggingRules -> <| "PromptCacheID" -> data[ "PromptCacheID" ] |> ],
                Cell[ "Next", "ChatInput" ]
            }
        ];
        {
            Take[ sentMessages @ second, Length @ first ] === sentMessages @ first,
            hintCount @ first,
            hintCount @ second
        }
    ],
    { True, 1, 1 },
    SameTest -> MatchQ,
    TestID   -> "BasePromptHints-OncePerConversation"
]

(* Components needed after a tool call are sent as a hint with the other turn messages, before the response: *)
VerificationTest[
    withCacheSettings[
        <| |>,
        Module[ { first, data, second, third },
            { first, data } = constructWithData[ $settings, $firstCells ];
            Wolfram`Chatbook`Common`needsBasePrompt[ "ExpressionURIs" ];
            second = toolLoopMessages[ $settings, data ];
            third  = toolLoopMessages[ $settings, data ];
            {
                systemContent @ second === systemContent @ first,
                Lookup[ second, "Role" ],
                StringContainsQ[ contentString @ second[[ 3 ]], "<system-hint>" ~~ ___ ~~ $uriText ],
                sentMessages @ third === sentMessages @ second,
                Length @ Wolfram`Chatbook`PromptCache`Private`promptCacheRecord[ data[ "PromptCacheID" ] ][ "Messages" ]
            }
        ]
    ],
    { True, { "System", "User", "System", "Assistant", "System" }, True, True, 2 },
    SameTest -> MatchQ,
    TestID   -> "BasePromptHints-ToolLoop"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Disabled Prompts*)

(* Instructions that are removed from the system prompt after a tool call without prompt cache optimization are disabled
   with a hint instead, once per turn: *)
VerificationTest[
    withCacheSettings[
        <| |>,
        Module[ { first, data, second, third },
            Wolfram`Chatbook`Common`needsBasePrompt[ "AutoAssistant" ];
            { first, data } = constructWithData[ $settings, $firstCells ];
            second = toolLoopMessages[ $settings, data ];
            third  = toolLoopMessages[ $settings, data ];
            {
                StringContainsQ[ systemContent @ first, "[INFO]" ],
                StringContainsQ[ contentString @ Last @ first, "[INFO]" ],
                StringCount[ contentString @ second[[ 3 ]], "already started this response" ],
                sentMessages @ third === sentMessages @ second
            }
        ]
    ],
    { False, True, 1, True },
    SameTest -> MatchQ,
    TestID   -> "DisabledPromptHints-AutoAssistant"
]

(* Instructions that are meant for one response are scoped to it, and sent again in each turn that needs them: *)
VerificationTest[
    Module[ { cells, data1, data2, second, third },
        data1 = withCacheSettings[
            <| |>,
            Wolfram`Chatbook`Common`needsBasePrompt[ "AutoAssistant" ];
            Last @ constructWithData[ $settings, $firstCells ]
        ];
        cells = {
            Cell[ "Hello", "ChatInput" ],
            Cell[ "[INFO] Hi there", "ChatOutput", TaggingRules -> <| "PromptCacheID" -> data1[ "PromptCacheID" ] |> ],
            Cell[ "Next", "ChatInput" ]
        };
        (* A turn without automatic assistance: *)
        { second, data2 } = withCacheSettings[
            <| |>,
            Module[ { d }, d = Last @ constructWithData[ $settings, cells ]; { toolLoopMessages[ $settings, d ], d } ]
        ];
        (* Another turn with automatic assistance: *)
        third = withCacheSettings[
            <| |>,
            Wolfram`Chatbook`Common`needsBasePrompt[ "AutoAssistant" ];
            First @ constructWithData[
                $settings,
                Join[
                    cells,
                    {
                        Cell[ "Ok", "ChatOutput", TaggingRules -> <| "PromptCacheID" -> data2[ "PromptCacheID" ] |> ],
                        Cell[ "Last", "ChatInput" ]
                    }
                ]
            ]
        ];
        {
            StringCount[ StringJoin[ contentString /@ second ], "already started this response" ],
            StringCount[ contentString @ Last @ third, "instructions for your response to the user's latest message" ],
            StringCount[ StringJoin[ contentString /@ third ], "ALWAYS begin your response" ]
        }
    ],
    { 0, 1, 2 },
    SameTest -> MatchQ,
    TestID   -> "BasePromptHints-PerTurn"
]

VerificationTest[
    withCacheSettings[
        <| "ToolCallFrequency" -> 1 |>,
        Module[ { first, data },
            { first, data } = constructWithData[ $settings, $firstCells ];
            {
                StringContainsQ[ systemContent @ first, "User Tool Call Preferences" ],
                StringCount[ contentString @ toolLoopMessages[ $settings, data ][[ 3 ]], "frequency preference" ]
            }
        ]
    ],
    { True, 1 },
    SameTest -> MatchQ,
    TestID   -> "DisabledPromptHints-ToolCallFrequency"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Tool Call Retry*)

(* The retry instructions are part of the system prompt instead of a temporary message after each tool response: *)
VerificationTest[
    withCacheSettings[
        <| "ToolCallRetryMessage" -> True |>,
        {
            StringContainsQ[ systemContent @ First @ constructWithData[ $settings, $firstCells ], "before retrying" ],
            Length @ Wolfram`Chatbook`SendChat`Private`makeToolResponseMessage[ $settings, "2", None ]
        }
    ],
    { True, 1 },
    SameTest -> MatchQ,
    TestID   -> "ToolCallRetry-SystemPrompt"
]

VerificationTest[
    withCacheSettings[
        <| "PromptCacheOptimization" -> False, "ToolCallRetryMessage" -> True |>,
        {
            StringContainsQ[ systemContent @ First @ constructWithData[ $settings, $firstCells ], "before retrying" ],
            Length @ Wolfram`Chatbook`SendChat`Private`makeToolResponseMessage[ $settings, "2", None ]
        }
    ],
    { False, 2 },
    SameTest -> MatchQ,
    TestID   -> "ToolCallRetry-Legacy"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Retry Markers*)

(* The model isn't asked to write /retry, which would leave the failed tool call out of later requests. Without prompt
   cache optimization, the service and text-based tool methods ask for it: *)
VerificationTest[
    withCacheSettings[
        <| "ToolMethod" -> #1, "PromptCacheOptimization" -> #2 |>,
        StringContainsQ[ systemContent @ First @ constructWithData[ $settings, $firstCells ], "/retry" ]
    ] & @@@ { { "Service", True }, { "Textual", True }, { "Service", False }, { "Textual", False } },
    { False, False, True, True },
    SameTest -> MatchQ,
    TestID   -> "RetryMarkers-SystemPrompt"
]

(* The evaluator's Retry hint for code that printed a message is left out in a chat with prompt cache optimization. The
   running chat's settings are in $ChatHandlerData during a tool call: *)
VerificationTest[
    Block[
        {
            Wolfram`Chatbook`$ChatHandlerData = <| "ChatNotebookSettings" -> <| "PromptCacheOptimization" -> # |> |>,
            Wolfram`Chatbook`Common`$toolOptions = <|
                "WolframLanguageEvaluator" -> <|
                    Wolfram`Chatbook`$DefaultToolOptions[ "WolframLanguageEvaluator" ],
                    "Method" -> "Session"
                |>
            |>
        },
        StringContainsQ[ Wolfram`Chatbook`Common`sandboxEvaluate[ "1/0" ][ "String" ], "/retry" ]
    ] & /@ { True, False },
    { False, True },
    { Power::infy, Power::infy },
    SameTest -> MatchQ,
    TestID   -> "RetryMarkers-EvaluatorHint"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*History Limits*)

(* The requests for a conversation with more and more history (each in its own chat state, like in a chat): *)
historyRequests[ extra_Association ] := Table[
    First @ cacheRequest[
        <| "MaxContextTokens" -> 20000, "MaxCellStringLength" -> 2000, "PromptGenerators" -> { }, extra |>,
        Flatten @ {
            Cell[ StringRepeat[ "first message ", 300 ], "ChatInput" ],
            Table[ { Cell[ StringRepeat[ "answer ", 400 ], "ChatOutput" ], Cell[ "question", "ChatInput" ] }, n ]
        }
    ],
    { n, 3 }
];

(* Each request is a prefix of the next one, since older messages are shortened by the same amount in every request: *)
VerificationTest[
    Table[
        With[ { requests = sentMessages /@ historyRequests @ <| "PromptCacheOptimization" -> cache |> },
            And @@ MapThread[ Take[ #2, Length @ #1 ] === #1 &, { Most @ requests, Rest @ requests } ]
        ],
        { cache, { True, False } }
    ],
    { True, False },
    SameTest -> MatchQ,
    TestID   -> "History-FixedCellStringLength"
]

(* The requests of a conversation that grows past the token budget, with answers of different lengths and turn
   messages, each request in its own chat state: *)
trimmedHistoryRequests[ ] := Module[ { extra, cells, requests, request, data },
    extra = <|
        "MaxContextTokens" -> 6000,
        "MaxCellStringLength" -> 2000,
        "PromptGenerators" -> { LLMPromptGenerator[ StringRepeat[ "doc ", 100 ] &, "Messages" ] }
    |>;
    cells    = { };
    requests = { };
    Do[
        AppendTo[ cells, Cell[ "question " <> ToString @ i, "ChatInput" ] ];
        { request, data } = cacheRequest[ extra, cells ];
        AppendTo[ requests, sentMessages @ request ];
        AppendTo[
            cells,
            Cell[
                StringRepeat[ "answer ", If[ OddQ @ i, 400, 40 ] ],
                "ChatOutput",
                TaggingRules -> <| "PromptCacheID" -> data[ "PromptCacheID" ] |>
            ]
        ],
        { i, 30 }
    ];
    requests
];

excisedCellCount[ messages_ ] := Total @ Flatten @ StringCases[
    Cases[ messages, KeyValuePattern[ "Content" -> s_String ] :> s ],
    "[" ~~ n: DigitCharacter.. ~~ " Cells Excised]" :> ToExpression @ n
];

(* Once the history doesn't fit, cells are left out in blocks counted from the start of the conversation, so the
   requests in between are prefixes of each other: *)
VerificationTest[
    Module[ { requests, counts, pairs },
        requests = trimmedHistoryRequests[ ];
        counts   = excisedCellCount /@ requests;
        pairs    = Select[
            Transpose @ { Most @ requests, Rest @ requests, Most @ counts, Rest @ counts },
            #[[ 3 ]] === #[[ 4 ]] && #[[ 3 ]] > 0 &
        ];
        {
            Max @ counts > 0,
            AllTrue[ counts, Divisible[ #, 8 ] & ],
            OrderedQ @ counts,
            Length @ pairs >= 2,
            AllTrue[ pairs, Take[ #[[ 2 ]], Length @ #[[ 1 ]] ] === #[[ 1 ]] & ]
        }
    ],
    { True, True, True, True, True },
    SameTest -> MatchQ,
    TestID   -> "History-BlockTrimming"
]

(* A history message that doesn't fit anymore is left out with all older ones instead of being shortened, which would
   give a different message in every request: *)
VerificationTest[
    Module[ { request },
        request = First @ cacheRequest[
            <| "MaxContextTokens" -> 9000, "MaxCellStringLength" -> 16000, "PromptGenerators" -> { } |>,
            {
                Cell[ "question 1", "ChatInput" ],
                Cell[ StringRepeat[ "y ", 50 ], "ChatOutput" ],
                Cell[ "question 2", "ChatInput" ],
                Cell[ StringRepeat[ "x ", 5500 ], "ChatOutput" ],
                Cell[ "question 3", "ChatInput" ]
            }
        ];
        {
            FreeQ[ request, s_String /; StringStartsQ[ s, "x x" ] ],
            FreeQ[ request, "question 1" ],
            excisedCellCount @ request
        }
    ],
    { True, True, 4 },
    SameTest -> MatchQ,
    TestID   -> "History-NoShortenedMessages"
]

(* Blocks are larger for larger budgets, so that a long history doesn't change more often: *)
VerificationTest[
    Wolfram`Chatbook`ChatMessages`Private`historyTrimBlockSize /@ {
        <| "MaxContextTokens" -> 6000 |>,
        <| "MaxContextTokens" -> 2^15 |>,
        <| "MaxContextTokens" -> 2^18 |>,
        <| "MaxContextTokens" -> Infinity |>
    },
    { 8, 8, 32, 8 },
    SameTest -> MatchQ,
    TestID   -> "History-BlockSize"
]

(* Cells that are serialized for something other than chat history (e.g. the notebook context) are shortened with the
   token budget like without prompt cache optimization, since they are only sent once: *)
VerificationTest[
    Table[
        withCacheSettings[
            <| "MaxContextTokens" -> 4000, "MaxCellStringLength" -> 2000, "PromptCacheOptimization" -> cache |>,
            StringLength /@ Lookup[
                Wolfram`Chatbook`Common`makeChatMessages[
                    $settings,
                    Table[ Cell[ StringRepeat[ "text ", 300 ], "Text" ], 12 ],
                    False
                ],
                "Content"
            ]
        ],
        { cache, { True, False } }
    ],
    { lengths_, lengths_ },
    SameTest -> MatchQ,
    TestID   -> "History-OnlyForChatHistory"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Complete Messages*)

$longText = StringRiffle[ Table[ "line " <> IntegerString[ i, 10, 4 ] <> " with some words", { i, 1500 } ], "\n" ];

(* A response with a tool call, as it's kept in the output cell's tagging rules: *)
$longResponse = StringJoin[
    "I'll check.\n/wl\nf[ ]\n/exec\nRESULT\n", $longText, "\nENDRESULT(a1b2c3)\n\nThe  result   has \"1500\" lines."
];

responseCell[ text_, rules___ ] :=
    Cell[ "The formatted response.", "ChatOutput", TaggingRules -> <| "CellToStringData" -> text, rules |> ];

historyContents[ extra_, cells_ ] := withCacheSettings[
    <| "PromptGenerators" -> { }, extra |>,
    contentString /@ Select[
        Wolfram`Chatbook`Common`constructMessages[ $settings, cells ],
        #[ "Role" ] =!= "System" &
    ]
];

(* Every message of the chat is sent in full, whether it's the current input or an earlier one: *)
VerificationTest[
    StringCount[
        historyContents[
            <| |>,
            {
                Cell[ $longText, "ChatInput" ],
                Cell[ $longText, "ChatOutput" ],
                Cell[ $longText, "Text" ],
                Cell[ $longText, "ChatInput" ]
            }
        ],
        "with some words"
    ],
    { 1500, 1500, 3000 },
    SameTest -> MatchQ,
    TestID   -> "History-Complete-GH#2129"
]

(* A limit that the user has set still applies: *)
VerificationTest[
    StringLength @ historyContents[
        <| "MaxCellStringLength" -> 5000 |>,
        { Cell[ $longText, "ChatInput" ], responseCell @ $longResponse, Cell[ $longText, "ChatInput" ] }
    ],
    { Repeated[ _? (LessThan[ 6000 ]), { 3 } ] },
    SameTest -> MatchQ,
    TestID   -> "History-Complete-ExplicitLimit-GH#2129"
]

(* An earlier message that is too long for any request is shortened to the same length in all of them, instead of leaving
   out the whole history: *)
VerificationTest[
    Module[ { cells, contents },
        cells = { Cell[ StringRepeat[ $longText, 10 ], "ChatInput" ], responseCell[ "Answer 1" ], Cell[ "Question 2", "ChatInput" ] };
        contents = historyContents[ <| "MaxContextTokens" -> 20000 |>, # ] & /@ {
            cells,
            Join[ cells, { responseCell[ "Answer 2" ], Cell[ "Question 3", "ChatInput" ] } ]
        };
        {
            StringLength @ First @ First @ contents,
            Rest @ First @ contents,
            First @ contents === Take[ Last @ contents, 3 ]
        }
    ],
    { _? (Between @ { 10000, 16384 }), { "Answer 1", "Question 2" }, True },
    SameTest -> MatchQ,
    TestID   -> "History-Complete-LongMessage-GH#2129"
]

(* The history only gets the tokens that the current message leaves. Each of these long messages fits in the budget, but
   not both of them: *)
VerificationTest[
    historyContents[
        <| "MaxContextTokens" -> 30000 |>,
        { Cell[ $longText, "ChatInput" ], responseCell[ "Answer 1" ], Cell[ $longText, "ChatInput" ] }
    ],
    { $longText },
    SameTest -> SameQ,
    TestID   -> "History-Complete-CurrentMessageCounted-GH#2129"
]

(* Without prompt cache optimization, an explicit setting also applies to everything else: *)
VerificationTest[
    withCacheSettings[
        <| "PromptCacheOptimization" -> #, "MaxCellStringLength" -> Infinity |>,
        Wolfram`Chatbook`Common`$initialCellStringBudget
    ] & /@ { True, False },
    { 16384, Infinity },
    SameTest -> MatchQ,
    TestID   -> "History-Complete-ExplicitInfinity-GH#2129"
]

(* What an evaluation has written to the notebook is not sent in full, while other cells that the user wrote are: *)
VerificationTest[
    Map[
        StringLength @ historyContents[
            <| "MergeMessages" -> False |>,
            { Cell[ "Hi", "ChatInput" ], Cell[ BoxData @ ToBoxes @ $longText, Sequence @@ # ], Cell[ "Thanks", "ChatInput" ] }
        ][[ 2 ]] &,
        {
            { "Output" }, { "Print" },
            { "PrintTemporary" }, { "Echo" }, { "Message", "MSG" }, { "MSG" }, { "Text", GeneratedCell -> True },
            { "Text" }, { "Input" }, { "ChatOutput", GeneratedCell -> True }
        }
    ],
    { Repeated[ _? (LessThan[ 1000 ]), { 2 } ], Repeated[ _? (LessThan[ 17000 ]), { 5 } ], Repeated[ _? (GreaterThan[ 40000 ]), { 3 } ] },
    SameTest -> MatchQ,
    TestID   -> "History-EvaluationOutput-GH#2129"
]

(* Only chat history is sent in full. Tool results and other text (e.g. the notebook context) still have limits: *)
VerificationTest[
    withCacheSettings[
        <| |>,
        {
            $settings[ "MaxCellStringLength" ],
            Wolfram`Chatbook`Common`$initialCellStringBudget,
            Wolfram`Chatbook`Common`$toolResultStringLength,
            Wolfram`Chatbook`ChatModes`Context`Private`notebookContextLimits[ $settings ][ "MaxCellStringLength" ]
        }
    ],
    { Infinity, 16384, 8192, 16384 },
    SameTest -> MatchQ,
    TestID   -> "History-Complete-OtherLimits-GH#2129"
]

(* Earlier responses are sent exactly as the model wrote them, instead of converting their formatted content: *)
VerificationTest[
    historyContents[
        <| "PromptCacheOptimization" -> # |>,
        { Cell[ "Hi", "ChatInput" ], responseCell @ $longResponse, Cell[ "Thanks", "ChatInput" ] }
    ][[ 2 ]] & /@ { True, False },
    { $longResponse, "The formatted response." },
    SameTest -> SameQ,
    TestID   -> "History-OriginalResponse-GH#2129"
]

(* The tagging rules have the text of the last page, so an earlier page is converted from the content it shows: *)
VerificationTest[
    historyContents[
        <| |>,
        {
            Cell[ "Hi", "ChatInput" ],
            responseCell[ "Second page", "PageData" -> <| "PageCount" -> 2, "CurrentPage" -> # |> ],
            Cell[ "Thanks", "ChatInput" ]
        }
    ][[ 2 ]] & /@ { 1, 2 },
    { "The formatted response.", "Second page" },
    SameTest -> SameQ,
    TestID   -> "History-OriginalResponse-Pages-GH#2129"
]

(* The front end sets GeneratedCell -> False when the user edits a response. A cell without the option is unedited: *)
VerificationTest[
    historyContents[
        <| |>,
        {
            Cell[ "Hi", "ChatInput" ],
            Join[ responseCell[ "The original response." ], # ],
            Cell[ "Thanks", "ChatInput" ]
        }
    ][[ 2 ]] & /@ { Cell[ ], Cell[ GeneratedCell -> True ], Cell[ GeneratedCell -> False ] },
    { "The original response.", "The original response.", "The formatted response." },
    SameTest -> SameQ,
    TestID   -> "History-EditedResponse-GH#2229"
]

(* An edited response also has links instead of images. The Anthropic API rejects images in the assistant's messages: *)
VerificationTest[
    historyContents[
        <| "Model" -> <| "Service" -> "Anthropic", "Name" -> "claude-sonnet-4-5" |>, "Multimodal" -> True |>,
        {
            Cell[ "Hi", "ChatInput" ],
            Cell[ "My plot: " <> MakeExpressionURI[ "image", Graphics @ Disk[ ] ], "ChatOutput", GeneratedCell -> False ],
            Cell[ "Thanks", "ChatInput" ]
        }
    ][[ 2 ]],
    _String? (StringStartsQ[ "My plot: ![image](attachment://" ]),
    SameTest -> MatchQ,
    TestID   -> "History-EditedResponse-Images-GH#2229"
]

(* The message for a response in a notebook, after something is done with its cell. The cell has formatted text, so that
   toggling the formatting changes it: *)
notebookResponse[ action_ ] := UsingFrontEnd @ Module[ { nbo, content },
    content = TextData @ { "The ", StyleBox[ "formatted", FontWeight -> "Bold" ], " response." };
    nbo = CreateDocument[
        {
            Cell[ "Hi", "ChatInput" ],
            Append[ ReplacePart[ responseCell[ "The original response." ], 1 -> content ], GeneratedCell -> True ],
            Cell[ "Thanks", "ChatInput" ]
        },
        StyleDefinitions -> "Chatbook.nb",
        Visible          -> False
    ];
    WithCleanup[
        action[ nbo, Cells[ nbo ][[ 2 ]] ];
        historyContents[ <| |>, Cells @ nbo ][[ 2 ]],
        NotebookClose @ nbo
    ]
];

(* What the user does to a response is seen by the model, but not what Chatbook does to it: *)
VerificationTest[
    notebookResponse /@ {
        Null &,
        ChatbookAction[ "ToggleFormatting", #2 ] &,
        (SelectionMove[ #2, After, CellContents ]; FrontEndTokenExecute[ #1, "DeletePrevious" ]) &
    },
    { "The original response.", "The original response.", "The **formatted** response" },
    SameTest -> SameQ,
    TestID   -> "History-EditedResponse-Notebook-GH#2229"
]

(* A chat that is restored from the history continues with the same text: *)
VerificationTest[
    historyContents[
        <| |>,
        {
            Cell[ "Hi", "ChatInput" ],
            ChatMessageToCell @ <| "Role" -> "Assistant", "Content" -> $longResponse |>,
            Cell[ "Thanks", "ChatInput" ]
        }
    ][[ 2 ]],
    $longResponse,
    SameTest -> SameQ,
    TestID   -> "History-OriginalResponse-Restored-GH#2129"
]

(* The model is told how to use the expression URIs of an earlier response, since a restored chat doesn't have the turn
   messages that explained them: *)
VerificationTest[
    withCacheSettings[
        <| "PromptGenerators" -> { } |>,
        StringContainsQ[
            contentString @ Last @ Wolfram`Chatbook`Common`constructMessages[
                $settings,
                { Cell[ "Hi", "ChatInput" ], responseCell @ #, Cell[ "Thanks", "ChatInput" ] }
            ],
            "<system-hint>" ~~ ___ ~~ "<!"
        ]
    ] & /@ { "![Plot](attachment://content-a1b2c)", "No links." },
    { True, False },
    SameTest -> SameQ,
    TestID   -> "History-OriginalResponse-ExpressionURIs-GH#2129"
]

(* A cell can also be converted outside of a chat, e.g. by SaveChat: *)
VerificationTest[
    CellToChatMessage[ responseCell[ "The answer." ], withCacheSettings[ <| |>, $settings ] ],
    KeyValuePattern @ { "Role" -> "Assistant", "Content" -> "The answer." },
    SameTest -> MatchQ,
    TestID   -> "History-OriginalResponse-OutsideChat-GH#2129"
]

(* Text that the model writes after a tool call doesn't change the result of the tool: *)
VerificationTest[
    With[ { result = "RESULT\n/wl \n<think>\n \\!\\(x\\)\nENDRESULT(a1b2c3)" },
        StringStartsQ[
            Fold[
                Wolfram`Chatbook`SendChat`Private`appendStringContent,
                "/wl\nf[ ]\n/exec\n" <> result,
                { "\n\nThe", " result", "\n" }
            ],
            "/wl\nf[ ]\n/exec\n" <> result
        ]
    ],
    True,
    SameTest -> SameQ,
    TestID   -> "History-OriginalResponse-ToolResult-GH#2129"
]


(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Records*)

(* The record ID is written to the output cell's tagging rules: *)
VerificationTest[
    Wolfram`Chatbook`SendChat`Private`makeReformattedCellTaggingRules[
        <| "Data" -> <| "Messages" -> { }, "PromptCacheID" -> "abc", "Compaction" -> <| "Summary" -> "S" |> |> |>,
        "Hi there",
        Inherited,
        TextData[ "Hi there" ],
        None
    ],
    KeyValuePattern @ { "PromptCacheID" -> "abc", "Compaction" -> <| "Summary" -> "S" |> },
    SameTest -> MatchQ,
    TestID   -> "Records-TaggingRules"
]

VerificationTest[
    KeyExistsQ[
        Wolfram`Chatbook`SendChat`Private`makeReformattedCellTaggingRules[
            <| "Data" -> <| "Messages" -> { } |> |>,
            "Hi there",
            Inherited,
            TextData[ "Hi there" ],
            None
        ],
        "PromptCacheID"
    ],
    False,
    SameTest -> MatchQ,
    TestID   -> "Records-NoTaggingRules"
]

(* The number of records kept in memory is bounded: *)
VerificationTest[
    Block[
        {
            Wolfram`Chatbook`PromptCache`Private`$promptCacheRecords    = <| |>,
            Wolfram`Chatbook`PromptCache`Private`$maxPromptCacheRecords = 10
        },
        Do[ Wolfram`Chatbook`PromptCache`Private`setPromptCacheRecord[ CreateUUID[ ], { } ], 25 ];
        Length @ Wolfram`Chatbook`PromptCache`Private`$promptCacheRecords
    ],
    _Integer? (# <= 10 &),
    SameTest -> MatchQ,
    TestID   -> "Records-Bounded"
]

(* Regenerated responses have pages, which use the other definition: *)
VerificationTest[
    Wolfram`Chatbook`SendChat`Private`makeReformattedCellTaggingRules[
        <|
            "Data" -> <|
                "Messages"      -> { <| "Role" -> "User", "Content" -> "Hello" |> },
                "PromptCacheID" -> "abc",
                "Compaction"    -> <| "Summary" -> "S" |>
            |>
        |>,
        "Hi there",
        Inherited,
        TextData[ "Hi there" ],
        <| "Pages" -> <| 1 -> "Previous page" |>, "PageCount" -> 1, "CurrentPage" -> 1 |>
    ],
    KeyValuePattern @ {
        "PromptCacheID" -> "abc",
        "Compaction"    -> <| "Summary" -> "S" |>,
        "PageData"      -> KeyValuePattern[ "PageCount" -> 2 ]
    },
    SameTest -> MatchQ,
    TestID   -> "Records-TaggingRulesPages"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Chat Data*)

(* The chat data that is stored for the output cell of the second turn: *)
secondTurnChatData[ ] := withCacheSettings[
    <| |>,
    Module[ { data, output, cells },
        data   = Last @ turnRequest[ $settings, { Cell[ "Hello", "ChatInput" ] } ];
        output = Cell[ "Hi there", "ChatOutput", TaggingRules -> <| "PromptCacheID" -> data[ "PromptCacheID" ] |> ];
        cells  = { Cell[ "Hello", "ChatInput" ], output, Cell[ "Next", "ChatInput" ] };
        Wolfram`Chatbook`SendChat`Private`makeCompactChatData[
            "Answer",
            Inherited,
            <| $settings, "Data" -> Last @ turnRequest[ $settings, cells ] |>
        ]
    ]
];

(* The chat data only has the current turn's turn messages, since the earlier turns' are in their records: *)
VerificationTest[
    Cases[ secondTurnChatData[ ][ "Data", "Messages" ], KeyValuePattern[ "Content" -> c_String ] :> c ],
    { _String, "Hello", "Hi there", "Next", "Generated prompt 2", "Answer" },
    SameTest -> MatchQ,
    TestID   -> "ChatData-CurrentTurnMessages"
]

(* Feedback without the chat history includes the user's message and the response, but not the turn messages: *)
VerificationTest[
    Module[ { feedback },
        feedback = <| "ChatData" -> secondTurnChatData[ ][ "Data" ] |>;
        Lookup[ Wolfram`Chatbook`Feedback`Private`dropChatHistory[ feedback ][ "ChatData", "Messages" ], { "Role", "Content" } ]
    ],
    { { "System", _ }, { "User", "Next" }, { "Assistant", "Answer" } },
    SameTest -> MatchQ,
    TestID   -> "ChatData-FeedbackWithoutHistory"
]

(* Turn messages can have the user role, and only the ones before the user's message are left out: *)
VerificationTest[
    Lookup[
        Wolfram`Chatbook`Common`dropReplayedTurnMessages @ {
            <| "Role" -> "System"   , "Content" -> "System prompt" |>,
            <| "Role" -> "User"     , "Content" -> "Hello" |>,
            <| "Role" -> "User"     , "Content" -> "Earlier", "Temporary" -> True, "PromptCache" -> True |>,
            <| "Role" -> "Assistant", "Content" -> "Hi there" |>,
            <| "Role" -> "User"     , "Content" -> "Next" |>,
            <| "Role" -> "User"     , "Content" -> "Current", "Temporary" -> True, "PromptCache" -> True |>
        },
        "Content"
    ],
    { "System prompt", "Hello", "Hi there", "Next", "Current" },
    SameTest -> MatchQ,
    TestID   -> "ChatData-UserRoleTurnMessages"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*System Prompt*)

(* "BasePrompt" -> None removes the base prompt components of the settings, like it does without prompt cache
   optimization: *)
VerificationTest[
    Table[
        withCacheSettings[
            <| "LLMEvaluator" -> "CodeAssistant", "BasePrompt" -> None, "PromptCacheOptimization" -> pco |>,
            systemContent @ First @ constructWithData[ $settings, $firstCells ]
        ],
        { pco, { True, False } }
    ],
    { prompt_, prompt_ },
    SameTest -> MatchQ,
    TestID   -> "SystemPrompt-BasePromptNone"
]

(* The system prompt doesn't change after a tool call, also when it has instructions that are disabled with a hint: *)
VerificationTest[
    withCacheSettings[
        <| "ToolCallFrequency" -> 1 |>,
        Module[ { first, data },
            { first, data } = constructWithData[ $settings, $firstCells ];
            systemContent @ toolLoopMessages[ $settings, data ] === systemContent @ first
        ]
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "SystemPrompt-ToolLoop"
]

(* The request after a tool call can be made outside the chat state of the first request (e.g. for automatic
   assistance), where other components have been collected. It gets its system prompt from the turn's record: *)
VerificationTest[
    Module[ { first, data, second },
        { first, data } = cacheRequest[ <| "PromptGenerators" -> { needsGenerator @ { "CellLabels" } } |>, $firstCells ];
        second = withCacheSettings[
            <| |>,
            Wolfram`Chatbook`Common`needsBasePrompt[ "ExpressionURIs" ];
            toolLoopMessages[ $settings, data ]
        ];
        systemContent @ second === systemContent @ first
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "SystemPrompt-OtherChatState"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Hint Contents*)

(* Hints include the components they depend on that weren't sent yet: *)
VerificationTest[
    Module[ { messages },
        messages = First @ cacheRequest[
            <| "PromptGenerators" -> { needsGenerator @ { "CheckboxesIndeterminate" } } |>,
            $firstCells
        ];
        Last[ messages ][ "BasePromptComponents" ]
    ],
    _? (SubsetQ[ #, { "Checkboxes", "CheckboxesIndeterminate" } ] &),
    SameTest -> MatchQ,
    TestID   -> "HintContents-Dependencies"
]

(* The notebook assistance instructions are sent in each turn that needs them, along with their heading: *)
VerificationTest[
    Module[ { first, data, second },
        { first, data } = cacheRequest[
            <| "PromptGenerators" -> { needsGenerator @ { "NotebookAssistanceGettingStarted" } } |>,
            $firstCells
        ];
        second = First @ cacheRequest[
            <| "PromptGenerators" -> { needsGenerator @ { "NotebookAssistanceErrorMessage" } } |>,
            {
                Cell[ "Hello", "ChatInput" ],
                Cell[ "Hi there", "ChatOutput", TaggingRules -> <| "PromptCacheID" -> data[ "PromptCacheID" ] |> ],
                Cell[ "Next", "ChatInput" ]
            }
        ];
        StringCount[ contentString /@ { Last @ first, Last @ second }, "Special Instructions for Notebook Assistance" ]
    ],
    { 1, 1 },
    SameTest -> MatchQ,
    TestID   -> "HintContents-NotebookAssistanceHeading"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Notebook Context*)

(* When the notebook context of a turn doesn't fit in the token budget, the history ends there, and its images are left
   out with it, so that the context is sent again (see notebookContextTurnMessages in ChatModes/Context.wl): *)
VerificationTest[
    Module[ { id, cells },
        id = Wolfram`Chatbook`PromptCache`Private`setPromptCacheRecord[
            CreateUUID[ ],
            {
                <|
                    "Role"                 -> "System",
                    "Content"              -> StringRepeat[ "notebook content ", 5000 ],
                    "Temporary"            -> True,
                    "PromptCache"          -> True,
                    "NotebookContext"      -> True,
                    "NotebookContextState" -> <| |>
                |>,
                <|
                    "Role"            -> "User",
                    "Content"         -> "IMAGES",
                    "Temporary"       -> True,
                    "PromptCache"     -> True,
                    "NotebookContext" -> True
                |>
            }
        ];
        cells = {
            Cell[ "Hello", "ChatInput" ],
            Cell[ "Hi there", "ChatOutput", TaggingRules -> <| "PromptCacheID" -> id |> ],
            Cell[ "Next", "ChatInput" ]
        };
        Cases[
            First @ cacheRequest[ <| "AllowSelectionContext" -> True, "MaxContextTokens" -> 8000, "MergeMessages" -> False |>, cells ],
            KeyValuePattern[ "Content" -> c_String ] :> c
        ]
    ],
    { _, "[2 Cells Excised]", "Next", "Generated prompt 1" },
    SameTest -> MatchQ,
    TestID   -> "NotebookContext-OrphanImages"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Notebook Context Without the Cache*)

(* Constructs the first request of a workspace chat without prompt cache optimization and the request after a tool call,
   with the extra settings, tools as the selected tools, and context[n] as the n-th notebook context that is made. Each
   context has an image: *)
cacheOffToolLoop[ extra_, tools_, context_ ] := withCacheSettings[
    <| "PromptCacheOptimization" -> False, "AllowSelectionContext" -> True, extra |>,
    Block[
        {
            $contexts                                  = 0,
            Wolfram`Chatbook`$WorkspaceChat            = True,
            Wolfram`Chatbook`Common`$selectedTools     = tools,
            Wolfram`Chatbook`Common`getWorkspacePrompt = Function[
                Wolfram`Chatbook`Common`$contextImages = { { "attachment://image", ConstantImage[ Red, { 8, 8 } ] } };
                context[ ++$contexts ]
            ]
        },
        Module[ { first, data, second },
            { first, data } = constructWithData[ $settings, $firstMessages ];
            second = toolLoopMessages[ $settings, data ];
            <| "Contexts" -> $contexts, "First" -> first, "Second" -> second |>
        ]
    ]
];

numberedContext[ n_ ] := "<notebook>NOTEBOOK-CONTEXT-" <> ToString @ n <> "</notebook>";
turnContextNoteQ[ messages_ ] := StringContainsQ[ systemContent @ messages, Wolfram`Chatbook`ChatMessages`Private`$turnContextNote ];
userMessage[ messages_ ] := SelectFirst[ messages, ! FreeQ[ #, "Hello" ] & ];

(* What the request after a tool call has of the notebook context: the number of contexts that were made, which context
   it shows, whether it has the note, whether the user's message is the same as in the first request, and the images in
   the user's message and in all messages: *)
toolLoopContext[ tools_ ] :=
    With[ { result = cacheOffToolLoop[ <| |>, tools, numberedContext ] },
        {
            result[ "Contexts" ],
            StringCount[ systemContent @ result[ "Second" ], "NOTEBOOK-CONTEXT-" <> # ] & /@ { "1", "2" },
            turnContextNoteQ @ result[ "Second" ],
            userMessage @ result[ "Second" ] === userMessage @ result[ "First" ],
            Count[ userMessage @ result[ "Second" ], _Image, Infinity ],
            Count[ result[ "Second" ], _Image, Infinity ]
        }
    ];

(* The notebook tools edit a hidden snapshot, so the request after a tool call keeps the turn's first notebook context
   and its image, with a note, instead of making it again from the user's notebook: *)
VerificationTest[
    toolLoopContext @ <| "EditInCell" -> True |>,
    { 1, { 1, 0 }, True, True, 1, 1 },
    SameTest -> MatchQ,
    TestID   -> "ToolLoop-KeepsNotebookContext-GH#1916"
]

(* A chat without the notebook tools makes the context again, as before: *)
VerificationTest[
    toolLoopContext @ <| "WolframLanguageEvaluator" -> True |>,
    { 2, { 0, 1 }, False, True, 1, 1 },
    SameTest -> MatchQ,
    TestID   -> "ToolLoop-RemakesNotebookContextWithoutNotebookTools-GH#1916"
]

(* Without a notebook context, the other added prompts are kept without the note: *)
VerificationTest[
    With[
        {
            result = cacheOffToolLoop[
                <| "UserInstructions" -> "Always answer in French." |>,
                <| "EditInCell" -> True |>,
                None &
            ]
        },
        {
            StringContainsQ[ systemContent @ result[ "First" ], "Always answer in French." ],
            systemContent @ result[ "Second" ] === systemContent @ result[ "First" ]
        }
    ],
    { True, True },
    SameTest -> MatchQ,
    TestID   -> "ToolLoop-NoNoteWithoutNotebookContext-GH#1916"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Anthropic Cache Control*)

(* Anthropic only caches prompts when the request has a "cache_control" parameter. These send real chats through
   LLMServices and LLMConnections, and capture the HTTP requests instead of sending them: *)
VerificationTest[
    capturedRequestBody[ model_Association ] := capturedRequestBody[ model, <| |> ];
    capturedRequestBody[ model_Association, settings_Association ] := Module[ { requests = Internal`Bag[ ] },
        Internal`InheritedBlock[ { URLRead, URLSubmit },
            Unprotect[ URLRead, URLSubmit ];
            PrependTo[
                DownValues @ URLSubmit,
                HoldPattern[ URLSubmit[ request_HTTPRequest, ___ ] ] :> (Internal`StuffBag[ requests, request ]; $Failed)
            ];
            PrependTo[
                DownValues @ URLRead,
                HoldPattern[ URLRead[ request_HTTPRequest, ___ ] ] :> (Internal`StuffBag[ requests, request ]; $Failed)
            ];
            Quiet @ Wolfram`Chatbook`AgentEvaluate[
                "Hello",
                <|
                    "Model"            -> model,
                    "Authentication"   -> <| "APIKey" -> "test" |>,
                    "LLMEvaluator"     -> "PlainChat",
                    "PromptGenerators" -> { },
                    "ToolsEnabled"     -> False,
                    settings
                |>
            ]
        ];
        Replace[
            Select[ Internal`BagPart[ requests, All ], StringEndsQ[ #[ "URL" ], "/messages" | "/chat/completions" ] & ],
            { { ___, request_ } :> Developer`ReadRawJSONString @ request[ "Body" ], _ :> $Failed }
        ]
    ],
    Null,
    SameTest -> MatchQ,
    TestID   -> "CacheControl-Definitions"
]

VerificationTest[
    capturedRequestBody @ <| "Service" -> "Anthropic", "Name" -> "claude-sonnet-5-5" |>,
    KeyValuePattern @ {
        "cache_control" -> <| "type" -> "ephemeral" |>,
        "model"         -> "claude-sonnet-5-5",
        "stream"        -> True
    },
    SameTest -> MatchQ,
    TestID   -> "CacheControl-Anthropic"
]

VerificationTest[
    KeyExistsQ[ capturedRequestBody @ <| "Service" -> "OpenAI", "Name" -> "gpt-4.1" |>, "cache_control" ],
    False,
    SameTest -> MatchQ,
    TestID   -> "CacheControl-OtherServices"
]

(* The parameters that make ServiceFramework send "cache_control" are only set during the request: *)
VerificationTest[
    { ServiceFramework`$AllowAnyParameter, ServiceFramework`$AdditionalParametersDestination },
    { Automatic, Automatic },
    SameTest -> MatchQ,
    TestID   -> "CacheControl-ParametersRestored"
]

(* A configuration that is used outside of a chat request would fail without them: *)
VerificationTest[
    KeyExistsQ[
        GenerateLLMConfiguration[ <| "Model" -> <| "Service" -> "Anthropic", "Name" -> "claude-sonnet-5-5" |> |> ][ "Data" ],
        "RawParameters"
    ],
    False,
    SameTest -> MatchQ,
    TestID   -> "CacheControl-NotInGeneratedConfiguration"
]

(* LLMConnections moves every system message into Anthropic's system prompt, so the turn messages are sent as user
   messages there, and the system prompt stays the same in later turns. Other services still get system messages: *)
VerificationTest[
    Module[ { settings, anthropic, openAI },
        settings  = <| "PromptGenerators" -> { LLMPromptGenerator[ "Generated prompt" &, "Messages" ] } |>;
        anthropic = capturedRequestBody[ <| "Service" -> "Anthropic", "Name" -> "claude-sonnet-5-5" |>, settings ];
        openAI    = capturedRequestBody[ <| "Service" -> "OpenAI", "Name" -> "gpt-4.1" |>, settings ];
        { StringContainsQ[ anthropic[ "system" ], "Generated prompt" ], anthropic[ "messages" ], Last @ openAI[ "messages" ] }
    ],
    {
        False,
        {
            KeyValuePattern @ {
                "role"    -> "user",
                "content" -> { KeyValuePattern[ "text" -> "Hello" ], KeyValuePattern[ "text" -> "Generated prompt" ] }
            }
        },
        KeyValuePattern @ { "role" -> "system", "content" -> { KeyValuePattern[ "text" -> "Generated prompt" ] } }
    },
    SameTest -> MatchQ,
    TestID   -> "CacheControl-UserTurnMessages"
]

(* Turn messages are sent to Anthropic as user messages, and they are not merged: LLMConnections gives each of them a
   content block, so a hint that is added after a tool call is a new block instead of changing the block that the first
   request ended with. System messages that are not turn messages, e.g. from system cells, keep their role: *)
VerificationTest[
    withCacheSettings[
        <| "Model" -> <| "Service" -> "Anthropic", "Name" -> "claude-sonnet-5-5" |> |>,
        Module[ { first, data, second, sent },
            { first, data } = constructWithData[
                $settings,
                { Cell[ "Be brief.", "ChatSystemInput" ], Cell[ "Hello", "ChatInput" ] }
            ];
            Wolfram`Chatbook`Common`needsBasePrompt[ "ExpressionURIs" ];
            second = toolLoopMessages[ $settings, data ];
            sent = sentMessages @ Wolfram`Chatbook`SendChat`Private`prepareMessagesForLLM[ $settings, # ] &;
            { Lookup[ sent @ first, "Role" ], Take[ sent @ second, Length @ first ] === sent @ first }
        ]
    ],
    { { "System", "System", "User", "User" }, True },
    SameTest -> MatchQ,
    TestID   -> "CacheControl-UnmergedTurnMessages"
]

(* The turn messages of earlier turns are not merged either, so the next turn starts with the same messages as the
   requests of the turn before, including a hint that was added after a tool call: *)
VerificationTest[
    withCacheSettings[
        <| "Model" -> <| "Service" -> "Anthropic", "Name" -> "claude-sonnet-5-5" |> |>,
        Module[ { first, data, toolLoop, output, second, sent, n },
            { first, data } = turnRequest[ $settings, { Cell[ "Hello", "ChatInput" ] } ];
            Wolfram`Chatbook`Common`needsBasePrompt[ "ExpressionURIs" ];
            toolLoop = toolLoopMessages[ $settings, data ];
            output = Cell[ "Hi there", "ChatOutput", TaggingRules -> <| "PromptCacheID" -> data[ "PromptCacheID" ] |> ];
            second = First @ turnRequest[ $settings, { Cell[ "Hello", "ChatInput" ], output, Cell[ "Next", "ChatInput" ] } ];
            sent = sentMessages @ Wolfram`Chatbook`SendChat`Private`prepareMessagesForLLM[ $settings, # ] &;
            (* The messages of the first request and the hint: *)
            n = Length @ first + 1;
            { Take[ sent @ second, n ] === Take[ sent @ toolLoop, n ], Lookup[ Take[ sent @ second, n ], "Role" ] }
        ]
    ],
    { True, { "System", "User", "User", "User" } },
    SameTest -> MatchQ,
    TestID   -> "CacheControl-UnmergedHistoryTurnMessages"
]

(* LLMConnections sends Anthropic both the tool response and the content of a tool message. The tool messages of
   earlier tool calls have no content, so text that is the same as the tool response's output is left out (it would be
   sent twice, and the next request would differ from this one). Other content is only in the content, so it's kept: *)
VerificationTest[
    Module[ { request, response, graphics, sent },
        request  = Wolfram`Chatbook`SendChat`Private`insertToolID[
            LLMToolRequest[ "wolfram_language_evaluator", { "code" -> "1+1" }, "" ],
            "aaaaaaaaa"
        ];
        response = Last @ Wolfram`Chatbook`SendChat`Private`toolStringSplit[
            <| |>,
            request,
            Wolfram`Chatbook`Common`getToolByName[ "wolfram_language_evaluator" ],
            "2"
        ];
        (* A tool that gives an expression instead of a string: *)
        graphics = Replace[ response, HoldPattern @ LLMToolResponse[ as_, a___ ] :> LLMToolResponse[ <| as, "Output" -> Graphics[ { } ] |>, a ] ];
        sent[ service_, content_, toolResponse_: response ] := Block[ { Wolfram`Chatbook`$ChatHandlerData = <| |> },
            Last[
                Wolfram`Chatbook`SendChat`Private`prepareMessagesForLLM[
                    <| "ToolMethod" -> "Service", "Model" -> <| "Service" -> service, "Name" -> "model" |> |>,
                    {
                        <| "Role" -> "User", "Content" -> "Hello" |>,
                        <| "Role" -> "Assistant", "Content" -> "", "ToolRequests" -> { request } |>,
                        <| "Role" -> "Tool", "Content" -> content, "ToolResponses" -> { toolResponse } |>
                    }
                ]
            ][ "Content" ]
        ];
        {
            sent[ "Anthropic", "2" ],
            sent[ "Anthropic", { "2", <| "Type" -> "Image", "Data" -> "image" |> } ],
            sent[ "Anthropic", "2\n\n(* A note for the model *)" ],
            sent[ "Anthropic", "![Image](attachment://content-abcde)", graphics ],
            sent[ "OpenAI", "2" ]
        }
    ],
    {
        "",
        { <| "Type" -> "Image", "Data" -> "image" |> },
        "2\n\n(* A note for the model *)",
        "![Image](attachment://content-abcde)",
        "2"
    },
    SameTest -> MatchQ,
    TestID   -> "CacheControl-ToolResponseText"
]

(* :!CodeAnalysis::EndBlock:: *)
