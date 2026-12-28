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

(* More than half of the token budget below: *)
$longText = StringTrim @ StringRepeat[ "The quick brown fox jumps over the lazy dog. ", 480 ];

$summary = "## Objective\nFind some values.\n\n## Next Steps\n1. Answer the question.";

$chatSettings = <|
    "Authentication"   -> Automatic,
    "LLMEvaluator"     -> "PlainChat",
    "MaxContextTokens" -> 12000,
    "Model"            -> <| "Service" -> "OpenAI", "Name" -> "gpt-4o" |>,
    "PromptGenerators" -> { },
    "ToolsEnabled"     -> True,
    "ToolMethod"       -> "Service"
|>;

(* Evaluates eval with $settings bound to resolved chat settings: *)
withSettings // Attributes = { HoldRest };
withSettings[ extra_Association, eval_ ] := Wolfram`Chatbook`Common`withChatState @ Module[ { settings },
    settings = Wolfram`Chatbook`Common`resolveAutoSettings @ Wolfram`Chatbook`Common`mergeChatSettings @ {
        Wolfram`Chatbook`Common`$defaultChatSettings,
        $chatSettings,
        extra
    };
    Block[ { $CurrentChatSettings = settings, $settings = settings }, eval ]
];

message[ role_, content_, rules___ ] := <| "Role" -> role, "Content" -> content, rules |>;

record[ summary_, after_: None ] := "Compaction" -> <| "Summary" -> summary, "After" -> after |>;

(* The messages that are sent, as { role, content }, with "<summary>" in place of the text around a summary: *)
compacted[ messages_, extra_: <| |> ] := withSettings[
    extra,
    Lookup[ Wolfram`Chatbook`Common`compactedMessages[ $settings, messages ], { "Role", "Content" } ] // ReplaceAll[
        s_String :> StringReplace[
            s,
            "<conversation-summary>" ~~ Shortest[ ___ ] ~~ "\n\n" ~~ text: Shortest[ ___ ] ~~ "\n</conversation-summary>" :>
                "<summary>" <> text
        ]
    ]
];

(* Why the simulated model's summaries end: *)
$finishReason = "stop";

(* The simulated service reports the output tokens of each request: *)
$usageEvent = "data: {\"usage\":{\"output_tokens\":1}}\n\n";

(* A simulated model. Requests for a summary get `summary`, and the first `steps` of the others get `parallel` tool calls.
   `chat` gives its result along with the messages of each request: *)
simulatedModel // Attributes = { HoldFirst };
simulatedModel[ calls_Symbol, steps_Integer, summary_, parallel_: 1 ] :=
    Module[ { requests = 0 },
        Function[
            Null,
            Module[ { messages, config, opts, handlers, reply },
                { messages, config, opts } = { #1, #2, { ##3 } };
                handlers = Lookup[ opts, HandlerFunctions ];
                AppendTo[ calls, <| "Summary" -> summaryRequestQ @ messages, "Messages" -> messages, "Tools" -> config[ "Tools" ] |> ];
                reply = Which[
                    summaryRequestQ @ messages,
                        { "ContentChunk" -> summary, "FinishReason" -> $finishReason },
                    ++requests <= steps,
                        "ToolRequestsChunk" -> Table[
                            LLMToolRequest[
                                "lookup_value",
                                { "name" -> "v" <> ToString @ requests },
                                "RequestID" -> "call_" <> ToString @ requests <> "_" <> ToString @ i
                            ],
                            { i, parallel }
                        ],
                    True,
                        "ContentChunk" -> "Done."
                ];
                handlers[ "BodyChunkReceived" ][
                    <| "BodyChunk" -> $usageEvent, "BodyChunkProcessed" -> { <| "CallID" -> "msg", "Type" -> "Text", reply |> } |>
                ];
                handlers[ "TaskFinished" ][
                    <| "TaskStatus" -> "Finished", "EventName" -> "TaskFinished", "StatusCode" -> 200 |>
                ];
                None
            ]
        ]
    ];

summaryRequestQ[ messages_ ] :=
    StringContainsQ[ messageText @ Last @ messages, "replaced with a summary that you write now" ];

messageText[ message_ ] := StringJoin @ Cases[ { message[ "Content" ] }, _String, Infinity ];

$lookupTool = LLMTool[
    { "lookup_value", "Looks up a value." },
    { "name" -> "String" },
    Function[ "Result for " <> #name <> ": " <> StringTake[ $longText, 3500 ] ]
];

chat[ extra_Association, steps_Integer: 7, summary_: $summary, parallel_: 1 ] :=
    Module[ { calls = { }, result },
        (* Tool evaluation writes the task to the output cell, which doesn't exist here: *)
        result = Quiet[
            Internal`InheritedBlock[ { Wolfram`Chatbook`Tools`Private`$toolBox },
                Wolfram`Chatbook`AgentEvaluate[
                    "What are the values?",
                    <|
                        $chatSettings,
                        "Tools"               -> { $lookupTool },
                        "ProcessingFunctions" -> <| "ChatSubmit" -> simulatedModel[ calls, steps, summary, parallel ] |>,
                        extra
                    |>
                ]
            ],
            { FrontEndObject::notavail, General::stop }
        ];
        <| "Result" -> result, "Calls" -> calls |>
    ];

(* The number of tool results in the messages of each request: *)
toolResultCounts[ calls_ ] := Count[ #[ "Messages" ], KeyValuePattern[ "Role" -> "Tool" ] ] & /@ calls;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Settings*)
VerificationTest[
    withSettings[ #, Wolfram`Chatbook`Common`contextCompactionQ @ $settings ] & /@ {
        <| |>,
        <| "ContextCompaction" -> False |>,
        (* Earlier messages are shortened instead: *)
        <| "PromptCacheOptimization" -> False |>,
        <| "PromptCacheOptimization" -> False, "ContextCompaction" -> True |>
    },
    { True, False, False, False },
    SameTest -> MatchQ,
    TestID   -> "Settings-GH#2131"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Messages*)

$conversation = {
    message[ "System"   , "System prompt" ],
    message[ "User"     , "Question 1"    ],
    message[ "Assistant", "Answer 1"      ],
    message[ "System"   , "More system"   ],
    message[ "User"     , "Question 2"    ],
    message[ "Assistant", "I'll check.\nRESULT\na\nENDRESULT(id1)\n\nNow b.\nRESULT\nb\nENDRESULT(id2)\n\nAnswer 2" ],
    message[ "User"     , "Question 3"    ]
};

(* A summary before a turn replaces everything up to the end of the last response: *)
VerificationTest[
    compacted @ MapAt[ Append @ record[ "S" ], $conversation, 6 ],
    {
        { "System", "System prompt" },
        { "System", "More system"   },
        { "User"  , "<summary>S"    },
        { "User"  , "Question 3"    }
    },
    SameTest -> MatchQ,
    TestID   -> "CompactedMessages-History-GH#2131"
]

(* A summary during a turn replaces everything up to the tool result, but not the messages that started the turn: *)
VerificationTest[
    compacted @ MapAt[ Append @ record[ "S", "id1" ], $conversation, 6 ],
    {
        { "System"   , "System prompt" },
        { "System"   , "More system"   },
        { "User"     , "Question 2"    },
        { "User"     , "<summary>S"    },
        { "Assistant", "Now b.\nRESULT\nb\nENDRESULT(id2)\n\nAnswer 2" },
        { "User"     , "Question 3"    }
    },
    SameTest -> MatchQ,
    TestID   -> "CompactedMessages-Turn-GH#2131"
]

(* Right after the summary is written, the response ends with the tool call, and its result is in the next message: *)
VerificationTest[
    compacted @ {
        Sequence @@ Take[ $conversation, 5 ],
        message[ "Assistant", "I'll check.\n/a\n/exec", "ToolRequest" -> True, record[ "S", "id1" ] ],
        message[ "System", "a", "ToolResponse" -> True ]
    },
    {
        { "System", "System prompt" },
        { "System", "More system"   },
        { "User"  , "Question 2"    },
        { "User"  , "<summary>S"    }
    },
    SameTest -> MatchQ,
    TestID   -> "CompactedMessages-ToolCall-GH#2131"
]

(* The last summary covers the earlier ones. One whose tool call isn't in the response is ignored: *)
VerificationTest[
    Last /@ compacted @ MapAt[
        Append @ record[ "S1" ],
        MapAt[ Append @ record[ "S2", # ], $conversation, 6 ],
        3
    ] & /@ { None, "missing" },
    {
        { "System prompt", "More system", "<summary>S2", "Question 3" },
        { "System prompt", "<summary>S1", "More system", "Question 2", $conversation[[ 6, "Content" ]], "Question 3" }
    },
    SameTest -> MatchQ,
    TestID   -> "CompactedMessages-LastRecord-GH#2131"
]

VerificationTest[
    compacted[ MapAt[ Append @ record[ "S" ], $conversation, 6 ], <| "ContextCompaction" -> False |> ],
    Lookup[ $conversation, { "Role", "Content" } ],
    SameTest -> SameQ,
    TestID   -> "CompactedMessages-Disabled-GH#2131"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Compaction during a Turn*)

(* The result of the sixth tool call makes the messages too long, so the next requests have a summary instead: *)
VerificationTest[
    $chat = chat @ <| |>;
    {
        Lookup[ $chat[ "Calls" ], "Summary" ],
        toolResultCounts @ $chat[ "Calls" ]
    },
    {
        { False, False, False, False, False, False, True, False, False },
        { 0, 1, 2, 3, 4, 5, 6, 0, 1 }
    },
    SameTest -> MatchQ,
    TestID   -> "ToolLoop-Requests-GH#2131"
]

(* The output still has everything: *)
VerificationTest[
    { StringCount[ $chat[ "Result" ], "Result for " ], StringEndsQ[ $chat[ "Result" ], "Done." ] },
    { 7, True },
    SameTest -> MatchQ,
    TestID   -> "ToolLoop-Result-GH#2131"
]

(* The request for the summary starts with the messages of the previous request, and has the same tools, so it's read from
   the provider's prompt cache. (The last message of the previous request is a tool result, which is sent the same way
   later, but has another form here.) *)
VerificationTest[
    With[ { before = $chat[ "Calls" ][[ 6 ]], summary = $chat[ "Calls" ][[ 7 ]] },
        {
            KeyDrop[ Most @ before[ "Messages" ], "ToolRequest" ] ===
                KeyDrop[ Take[ summary[ "Messages" ], Length @ before[ "Messages" ] - 1 ], "ToolRequest" ],
            summary[ "Tools" ] === before[ "Tools" ]
        }
    ],
    { True, True },
    SameTest -> MatchQ,
    TestID   -> "ToolLoop-SummaryRequest-Prefix-GH#2131"
]

(* What follows the summary: the system prompt and the user's message as before, and then the summary. The request after
   that starts with the same messages: *)
VerificationTest[
    Module[ { before, after, next },
        { before, after, next } = Lookup[ $chat[ "Calls" ][[ { 1, 8, 9 } ]], "Messages" ];
        {
            First @ after === First @ before,
            StringStartsQ[ messageText @ after[[ 2 ]], messageText @ before[[ 2 ]] <> "\n\n<conversation-summary>" ],
            StringContainsQ[ messageText @ after[[ 2 ]], $summary ],
            Length @ after,
            Take[ next, 2 ] === after
        }
    ],
    { True, True, True, 2, True },
    SameTest -> MatchQ,
    TestID   -> "ToolLoop-MessagesAfterSummary-GH#2131"
]

(* The chat goes on with all of its messages when there's no usable summary, and it's only tried once. The last summary is
   cut off by the output token limit: *)
VerificationTest[
    Function[ { summary, reason },
        Block[ { $finishReason = reason, calls },
            calls = chat[ <| |>, 7, summary ][ "Calls" ];
            { Lookup[ calls, "Summary" ], toolResultCounts @ calls }
        ]
    ] @@@ {
        { "I'll look up the next value.", "stop" },
        { "Here is the next value.\n\n## Step 1\nLook it up.", "stop" },
        { $summary, "max_tokens" }
    },
    ConstantArray[
        {
            { False, False, False, False, False, False, True, False, False },
            { 0, 1, 2, 3, 4, 5, 6, 6, 7 }
        },
        3
    ],
    SameTest -> MatchQ,
    TestID   -> "ToolLoop-NoSummary-GH#2131"
]

VerificationTest[
    Lookup[ chat[ # ][ "Calls" ], "Summary" ] & /@ {
        <| "ContextCompaction" -> False |>,
        <| "MaxContextTokens" -> 100000 |>
    },
    { { False .. }, { False .. } },
    SameTest -> MatchQ,
    TestID   -> "ToolLoop-NotNeeded-GH#2131"
]

(* The usage that handlers get counts the messages of every request: *)
VerificationTest[
    Module[ { calls, usage },
        calls = chat[ <| "MaxContextTokens" -> 100000 |>, 2 ][ "Calls" ];
        usage = Wolfram`Chatbook`$ChatHandlerData[ "Usage" ];
        withSettings[
            <| |>,
            {
                usage[ "Requests" ],
                usage[ "Prompt" ] - Total[ Wolfram`Chatbook`ChatMessages`Private`tokenCount[ $settings, #[ "Messages" ] ] & /@ calls ]
            }
        ]
    ],
    { 3, 0 },
    SameTest -> MatchQ,
    TestID   -> "ToolLoop-Usage-GH#2131"
]

(* That includes the request for a summary, also when the summary is cut off: *)
VerificationTest[
    Block[ { $finishReason = # },
        With[ { calls = chat[ <| |> ][ "Calls" ] },
            {
                AnyTrue[ calls, #[ "Summary" ] & ],
                Lookup[ Wolfram`Chatbook`$ChatHandlerData[ "Usage" ], { "Requests", "Completion" } ] - Length @ calls
            }
        ]
    ] & /@ { "stop", "max_tokens" },
    { { True, { 0, 0 } }, { True, { 0, 0 } } },
    SameTest -> MatchQ,
    TestID   -> "ToolLoop-Usage-Summary"
]

(* Text-based tool calls, whose results are part of the text. The system prompt has the tools, so its length can vary: *)
VerificationTest[
    Module[ { calls, counts, position },
        calls    = chat[ <| "ToolMethod" -> "Simple" |> ][ "Calls" ];
        counts   = StringCount[ StringJoin[ messageText /@ #[ "Messages" ] ], "Result for " ] & /@ calls;
        position = LengthWhile[ calls, ! #[ "Summary" ] & ] + 1;
        { Take[ counts, position ] === Range[ 0, position - 1 ], Take[ counts, { position + 1, position + 2 } ] }
    ],
    { True, { 0, 1 } },
    SameTest -> MatchQ,
    TestID   -> "ToolLoop-TextBasedTools-GH#2131"
]

(* Parallel tool calls, whose results are all in one message. Each call still has its result after the summary. The model is
   simulated, so this doesn't need the Responses API, which some versions don't have: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`$responsesAPIAvailable = True, calls, after },
        calls = chat[
            <| "Model" -> <| "Service" -> "OpenAI", "Name" -> "gpt-5.4" |>, "RequestMethod" -> "Responses" |>,
            6,
            $summary,
            2
        ][ "Calls" ];
        after = Drop[ calls, LengthWhile[ calls, ! #[ "Summary" ] & ] + 1 ];
        Table[
            Length @ Flatten @ Lookup[ call[ "Messages" ], key, { } ],
            { call, after },
            { key, { "ToolRequests", "ToolResponses" } }
        ]
    ],
    { { 0, 0 }, { 2, 2 }, { 4, 4 } },
    SameTest -> MatchQ,
    TestID   -> "ToolLoop-ParallelTools-GH#2131"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*compactionNeededQ*)

(* Text in some languages has more tokens than characters: *)
VerificationTest[
    withSettings[
        <| "Model" -> <| "Service" -> "Anthropic", "Name" -> "claude-sonnet-5-5" |> |>,
        Wolfram`Chatbook`Compaction`Private`compactionNeededQ[
            $settings,
            { message[ "User", StringRepeat[ FromCharacterCode @ { 36825, 26159, 19968, 20010, 38382, 39064, 12290 }, # ] ] },
            { }
        ]
    ] & /@ { 100, 800 },
    { False, True },
    SameTest -> MatchQ,
    TestID   -> "CompactionNeeded-MultiByteText-GH#2131"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*withActivityLabel*)

(* What a chat in the assistant window shows during `eval`, and after it. `work` is whether it has a work group: *)
activityLabel[ work_ ] := Module[ { container, label, shown },
    label     = If[ work, container[ "WorkGroup", "Label" ] &, container[ "DynamicContent" ] & ];
    container = <|
        "DynamicContent" -> "Some text",
        If[ work,
            "WorkGroup" -> <|
                "Start" -> 0,
                "Label" -> "Evaluating",
                "IDs"   -> <| "Header" -> "header" |>
            |>,
            Nothing
        ]
    |>;
    shown = Wolfram`Chatbook`Common`withActivityLabel[
        container,
        <| |>,
        CellObject[ "test-cell" ],
        "ProgressTextCompactingConversation",
        label[ ]
    ];
    { shown, label[ ] }
];

VerificationTest[
    activityLabel @ True,
    { _? (! FreeQ[ #, "ProgressTextCompactingConversation" ] &), "Evaluating" },
    SameTest -> MatchQ,
    TestID   -> "ActivityLabel-WorkGroup-GH#2131"
]

(* The front end only has the new string if it uses the text resources of this paclet: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`trRaw = # & }, activityLabel @ False ],
    { "Some text\n\n*ProgressTextCompactingConversation*", "Some text" },
    SameTest -> MatchQ,
    TestID   -> "ActivityLabel-Text-GH#2131"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Compaction before a Turn*)

outputCell[ text_, rules___ ] :=
    Cell[ text, "ChatOutput", TaggingRules -> <| "CellToStringData" -> text, rules |> ];

(* Constructs the messages for each of the inputs in a chat notebook, with a short answer after each of them. Gives the
   messages of the request for each input, the messages of the requests for summaries, and the records in the notebook: *)
notebookChat[ cells_List, inputs_List, summary_: $summary ] := UsingFrontEnd @ Module[ { nbo, calls = { }, turns },
    nbo = CreateDocument[ cells, Visible -> False ];
    WithCleanup[
        turns = Function[ input,
            SelectionMove[ nbo, After, Notebook ];
            NotebookWrite[ nbo, Cell[ input, "ChatInput" ] ];
            withSettings[
                <| "ProcessingFunctions" -> <| "ChatSubmit" -> simulatedModel[ calls, 0, summary ] |> |>,
                With[
                    {
                        messages = First @ Reap[
                            Wolfram`Chatbook`Common`constructTurnMessages[ $settings, Cells @ nbo ],
                            Wolfram`Chatbook`Common`$chatDataTag
                        ]
                    },
                    SelectionMove[ nbo, After, Notebook ];
                    NotebookWrite[ nbo, outputCell[ "Answer to " <> input ] ];
                    messages
                ]
            ]
        ] /@ inputs;
        <|
            "Turns"     -> turns,
            "Summaries" -> (#[ "Messages" ] & /@ calls),
            "Records"   -> CurrentValue[ Cells[ nbo, CellStyle -> "ChatOutput" ], { TaggingRules, "Compaction" } ]
        |>,
        NotebookClose @ nbo
    ]
];

$longChat = { Cell[ "Question 1", "ChatInput" ], outputCell @ $longText, Cell[ "Question 2", "ChatInput" ], outputCell[ "Answer 2" ] };

(* The conversation is summarized before the first turn. The second one starts with the same messages: *)
VerificationTest[
    $notebookChat = notebookChat[ $longChat, { "Question 3", "Question 4" } ];
    {
        Map[ messageText, Rest /@ $notebookChat[ "Turns" ], { 2 } ],
        Length @ $notebookChat[ "Summaries" ],
        $notebookChat[ "Records" ]
    },
    {
        With[ { first = _? (StringMatchQ[ "<conversation-summary>" ~~ __ ~~ $summary ~~ __ ~~ "\n\nQuestion 3" ]) },
            { { first }, { first, "Answer to Question 3", "Question 4" } }
        ],
        1,
        { Inherited, KeyValuePattern @ { "Summary" -> $summary, "After" -> None }, Inherited, Inherited }
    },
    SameTest -> MatchQ,
    TestID   -> "Turn-Notebook-GH#2131"
]

VerificationTest[
    Take[ Last @ $notebookChat[ "Turns" ], 2 ],
    First @ $notebookChat[ "Turns" ],
    SameTest -> SameQ,
    TestID   -> "Turn-Notebook-SamePrefix-GH#2131"
]

(* The summary covers the messages before the turn. The current question isn't part of it: *)
VerificationTest[
    messageText /@ First[ $notebookChat[ "Summaries" ] ][[ 2 ;; -2 ]],
    { "Question 1", $longText, "Question 2", "Answer 2" },
    SameTest -> SameQ,
    TestID   -> "Turn-Notebook-SummaryRequest-GH#2131"
]

VerificationTest[
    With[ { result = notebookChat[ $longChat, { "Question 3" }, "Not a summary" ] },
        { messageText /@ Rest @ First @ result[ "Turns" ], DeleteDuplicates @ result[ "Records" ] }
    ],
    { { "Question 1", $longText, "Question 2", "Answer 2", "Question 3" }, { Inherited } },
    SameTest -> SameQ,
    TestID   -> "Turn-Notebook-NoSummary-GH#2131"
]

(* A summary wouldn't help if the current question is what takes up the room: *)
VerificationTest[
    notebookChat[ { Cell[ "Question 1", "ChatInput" ], outputCell[ "Answer 1" ] }, { $longText } ][ "Summaries" ],
    { },
    SameTest -> MatchQ,
    TestID   -> "Turn-Notebook-LongQuestion-GH#2131"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Chat History*)

(* The cells that a summary replaces don't use up the token budget of the ones after it: *)
VerificationTest[
    withSettings[
        <| |>,
        messageText /@ Rest @ Wolfram`Chatbook`Common`constructMessages[
            $settings,
            {
                Cell[ $longText, "ChatInput" ],
                outputCell[ $longText, record @ $summary ],
                Cell[ $longText, "ChatInput" ],
                outputCell[ "Answer 2" ],
                Cell[ "Question 3", "ChatInput" ]
            }
        ]
    ],
    { _? (StringMatchQ[ __ ~~ $summary ~~ __ ~~ $longText ]), "Answer 2", "Question 3" },
    SameTest -> MatchQ,
    TestID   -> "History-TokenBudget-GH#2131"
]

(* A saved chat has the whole conversation and the summary, and continues with the summary when it's restored: *)
VerificationTest[
    withSettings[
        <| |>,
        Module[ { cells, saved, restored },
            cells = {
                Cell[ "Question 1", "ChatInput" ],
                outputCell[ "Answer 1", record @ $summary ],
                Cell[ "Question 2", "ChatInput" ]
            };
            Wolfram`Chatbook`Common`constructMessages[ $settings, cells ];
            saved = ChatObject @ Rest @ Wolfram`Chatbook`Common`$lastMessages;
            restored = DeleteCases[ ChatMessageToCell @ saved[ "Messages" ], Nothing ];
            {
                Length @ saved[ "Messages" ],
                SameQ @@ (Wolfram`Chatbook`Common`constructMessages[ $settings, # ] & /@ { cells, restored }),
                Cases[ restored, KeyValuePattern[ "Compaction" -> r_ ] :> r[ "Summary" ], Infinity ]
            }
        ]
    ],
    { 3, True, { $summary } },
    SameTest -> MatchQ,
    TestID   -> "History-SavedChat-GH#2131"
]

(* The summary that was written during a turn is kept in the output cell, and for the chat that is saved after the turn
   (see EvaluateChatInput): *)
VerificationTest[
    UsingFrontEnd @ Module[ { nbo, written },
        nbo = CreateDocument[ { Cell[ "", "ChatOutput" ] }, Visible -> False ];
        WithCleanup[
            withSettings[
                <| "ProcessingFunctions" -> <| "WriteChatOutputCell" -> Function[ written = #2 ] |> |>,
                Block[ { Wolfram`Chatbook`Common`$lastOutputData = <| |> },
                    Wolfram`Chatbook`Common`writeReformattedCell[
                        <| $settings, "Data" -> <| "Messages" -> { }, record[ $summary, "id1" ] |> |>,
                        "Answer 1",
                        First @ Cells @ nbo
                    ];
                    { written, Wolfram`Chatbook`Common`$lastOutputData }
                ]
            ],
            NotebookClose @ nbo
        ]
    ],
    { Cell[ __, TaggingRules -> KeyValuePattern @ { record[ $summary, "id1" ] }, ___ ], <| record[ $summary, "id1" ] |> },
    SameTest -> MatchQ,
    TestID   -> "History-SavedChat-Turn-GH#2131"
]

(* :!CodeAnalysis::EndBlock:: *)
