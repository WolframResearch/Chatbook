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
VerificationTest[
    (* A server-sent event of the responses endpoint, as it appears in the raw body chunks: *)
    sseEvent[ data_Association ] :=
        "event: " <> data[ "type" ] <> "\ndata: " <> Developer`WriteRawJSONString[ data, "Compact" -> True ] <> "\n\n";

    startEvent[ name_String, type_String: "function_call" ] := sseEvent @ <|
        "type"            -> "response.output_item.added",
        "sequence_number" -> 5,
        "output_index"    -> 1,
        "item"            -> <|
            "type"      -> type,
            "id"        -> "fc_1",
            "call_id"   -> "call_1",
            "name"      -> name,
            "arguments" -> "",
            "status"    -> "in_progress"
        |>
    |>;

    deltaEvent[ delta_String ] := sseEvent @ <|
        "type"         -> "response.function_call_arguments.delta",
        "output_index" -> 1,
        "delta"        -> delta
    |>;

    textEvent[ text_String ] := sseEvent @ <|
        "type"         -> "response.output_text.delta",
        "output_index" -> 0,
        "delta"        -> text
    |>;

    messageStartEvent = sseEvent @ <|
        "type"         -> "response.output_item.added",
        "output_index" -> 0,
        "item"         -> <| "type" -> "message", "id" -> "msg_1", "role" -> "assistant", "content" -> { } |>
    |>;

    (* The processed chunk for the start of a tool call: *)
    startChunk[ name_String ] := <| "ResponseID" -> "resp_1", "ToolRequestStartChunk" -> { <| "Name" -> name |> } |>;

    toolRequestsChunk[ requests__ ] := <| "ResponseID" -> "resp_1", "ToolRequestsChunk" -> { requests } |>;

    (* Body chunks with only processed chunks: *)
    processed[ chunks___ ] := <| "BodyChunk" -> "", "BodyChunkProcessed" -> { chunks } |>;

    $settings = <| "ToolsEnabled" -> True, "ToolMethod" -> "Service" |>;

    (* Gives the text that is extracted from each of the given body chunks with the toolCallStartHandler for `settings`,
       like the "BodyChunkReceived" handler in chatHandlers does: *)
    extracted[ settings_, chunks_List ] :=
        Block[
            {
                Wolfram`Chatbook`Common`$receivedToolCall = False,
                Wolfram`Chatbook`$ChatHandlerData = <| "ChatNotebookSettings" -> settings |>
            },
            With[ { handler = Wolfram`Chatbook`SendChat`Private`toolCallStartHandler @ settings },
                Wolfram`Chatbook`SendChat`Private`addExtractedBodyChunks[ handler @ # ][ "ExtractedBodyChunks" ] & /@
                    chunks
            ]
        ];

    extracted[ chunks_List ] := extracted[ $settings, chunks ];

    (* The text for a tool request, as it's written without the toolCallStartHandler: *)
    fullText[ requests__ ] :=
        Block[
            {
                Wolfram`Chatbook`Common`$receivedToolCall = False,
                Wolfram`Chatbook`$ChatHandlerData = <| "ChatNotebookSettings" -> $settings |>
            },
            StringJoin @ Wolfram`Chatbook`Common`toolRequestsToStrings @ { requests }
        ];

    $request = LLMToolRequest[ "lookup_value", { "name" -> "a" }, "RequestID" -> "call_1" ];
    ,
    Null,
    SameTest -> MatchQ,
    TestID   -> "Definitions"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*toolCallStartHandler*)

(* The start of the tool call is written when it starts, and the rest when its request arrives, which gives the same
   text as before: *)
VerificationTest[
    Module[ { out },
        out = extracted @ {
            processed @ <| "ContentChunk" -> "Looking." |>,
            processed @ startChunk[ "lookup_value" ],
            processed[ ],
            processed @ toolRequestsChunk @ $request
        };
        { out[[ 2 ]], StringJoin @ Flatten @ out === "Looking." <> fullText @ $request }
    ],
    { { "\nTOOLCALL: lookup_value\n{" }, True },
    SameTest -> MatchQ,
    TestID   -> "ToolCallStartHandler-HeaderThenRest"
]

(* Only the first pending call is streamed. The others are written during tool evaluation (see the chat test below): *)
VerificationTest[
    Module[ { second = LLMToolRequest[ "lookup_value", { "name" -> "b" }, "RequestID" -> "call_2" ], out },
        out = extracted @ {
            processed @ startChunk[ "lookup_value" ],
            processed @ toolRequestsChunk @ $request,
            processed @ startChunk[ "lookup_value" ],
            processed @ toolRequestsChunk @ second
        };
        { out[[ 3 ;; ]], StringJoin @ Flatten @ out === fullText @ $request }
    ],
    { { { }, { } }, True },
    SameTest -> MatchQ,
    TestID   -> "ToolCallStartHandler-ParallelCalls"
]

(* A start that's given twice (e.g. by LLMConnections and by scanToolCallStarts) is only written once: *)
VerificationTest[
    Module[ { out },
        out = extracted @ {
            <| "BodyChunk" -> startEvent[ "lookup_value" ], "BodyChunkProcessed" -> { startChunk[ "lookup_value" ] } |>,
            processed @ toolRequestsChunk @ $request
        };
        { First @ out, StringJoin @ Flatten @ out === fullText @ $request }
    ],
    { { "\nTOOLCALL: lookup_value\n{" }, True },
    SameTest -> MatchQ,
    TestID   -> "ToolCallStartHandler-StartGivenTwice"
]

(* A tool without parameters is written with "{}", so its start is the start of its text: *)
VerificationTest[
    Module[ { request = LLMToolRequest[ "get_time", { }, "RequestID" -> "call_1" ] },
        {
            fullText @ request,
            StringJoin @ Flatten @ extracted @ {
                processed @ startChunk[ "get_time" ],
                processed @ toolRequestsChunk @ request
            }
        }
    ],
    { "\nTOOLCALL: get_time\n{}\nENDARGUMENTS", "\nTOOLCALL: get_time\n{}\nENDARGUMENTS" },
    SameTest -> MatchQ,
    TestID   -> "ToolCallStartHandler-NoParameters"
]

(* The simple tool method writes tool calls in another form, and nothing is needed without tools: *)
VerificationTest[
    Wolfram`Chatbook`SendChat`Private`toolCallStartHandler /@ {
        <| "ToolsEnabled" -> True , "ToolMethod" -> "Simple"  |>,
        <| "ToolsEnabled" -> False, "ToolMethod" -> "Service" |>
    },
    { Identity, Identity },
    SameTest -> MatchQ,
    TestID   -> "ToolCallStartHandler-NotUsed"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*scanToolCallStarts*)

(* TODO: These tests are for a temporary workaround (see scanToolCallStarts in SendChat.wl), and can be removed with it. *)

(* An event can be split across body chunks: *)
VerificationTest[
    Module[ { carry = "", event = startEvent[ "lookup_value" ] },
        {
            Wolfram`Chatbook`SendChat`Private`scanToolCallStarts[ carry, textEvent[ "Hi" ] <> StringTake[ event, 60 ] ],
            Wolfram`Chatbook`SendChat`Private`scanToolCallStarts[ carry, StringDrop[ event, 60 ] <> deltaEvent[ "{\"" ] ],
            carry
        }
    ],
    { { }, { <| "ToolRequestStartChunk" -> { <| "Name" -> "lookup_value" |> } |> }, "" },
    SameTest -> MatchQ,
    TestID   -> "ScanToolCallStarts-SplitEvent"
]

VerificationTest[
    Module[ { carry = "" },
        Wolfram`Chatbook`SendChat`Private`scanToolCallStarts[
            carry,
            messageStartEvent <> startEvent[ "CreateNotebook", "custom_tool_call" ]
        ]
    ],
    { <| "ToolRequestStartChunk" -> { <| "Name" -> "CreateNotebook" |> } |> },
    SameTest -> MatchQ,
    TestID   -> "ScanToolCallStarts-CustomTool"
]

(* The text that's kept for an incomplete event is limited, e.g. for a stream that has no "\n\n": *)
VerificationTest[
    Module[ { carry = "" },
        Do[
            Wolfram`Chatbook`SendChat`Private`scanToolCallStarts[ carry, StringReplace[ textEvent[ "Hi" ], "\n" -> "\r\n" ] ],
            { 500 }
        ];
        StringLength @ carry <= Wolfram`Chatbook`SendChat`Private`$maxToolCallStartCarry
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "ScanToolCallStarts-LimitedCarry"
]

(* The starts that are found are added after the body chunk's processed chunks, so a start that's in the same body chunk
   as its request is not written: *)
VerificationTest[
    extracted @ {
        <|
            "BodyChunk"          -> startEvent[ "lookup_value" ] <> deltaEvent[ "{}" ],
            "BodyChunkProcessed" -> { toolRequestsChunk @ $request }
        |>
    },
    { { fullText @ $request } },
    SameTest -> MatchQ,
    TestID   -> "ScanToolCallStarts-StartAndRequestInOneChunk"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Chat*)

(* In a chat (with the service replaced by a script), the start of the tool call is written in the body chunk where it
   starts, after the reasoning summary before it is closed, and all three calls get results in one follow-up.
   The start is only in the raw text of the body chunks (see scanToolCallStarts): *)
VerificationTest[
    Module[
        { calls = 0, written = { }, evaluated = { }, tool, submit, start, chunks, result, text, sent, requests, responses, history },

        tool = LLMTool[
            { "lookup_value", "Looks up a value." },
            { "name" -> "String" },
            Function[ AppendTo[ evaluated, #name ]; "Value " <> #name ]
        ];
        start = startEvent[ "lookup_value" ];

        chunks = {
            {
                <|
                    "BodyChunk"          -> textEvent[ "Looking." ],
                    "BodyChunkProcessed" -> { <| "ContentChunk" -> "Looking." |>, <| "ReasoningChunk" -> "Thinking." |> }
                |>,
                <| "BodyChunk" -> StringTake[ start, 60 ], "BodyChunkProcessed" -> { } |>,
                <| "BodyChunk" -> StringDrop[ start, 60 ] <> deltaEvent[ "{\"" ], "BodyChunkProcessed" -> { } |>,
                <| "BodyChunk" -> deltaEvent[ "name\":\"a\"}" ], "BodyChunkProcessed" -> { } |>,
                processed @ toolRequestsChunk @ $request,
                processed @ startChunk[ "lookup_value" ],
                processed @ toolRequestsChunk[
                    LLMToolRequest[ "lookup_value", { "name" -> "b" }, "RequestID" -> "call_2" ],
                    LLMToolRequest[ "lookup_value", { "name" -> "c" }, "RequestID" -> "call_3" ]
                ],
                processed @ <| "FinishReason" -> "completed" |>
            },
            { processed @ <| "ContentChunk" -> "Done" |> }
        };

        submit[ messages_, config_, opts___ ] :=
            Module[ { handlers },
                handlers = Lookup[ { opts }, HandlerFunctions ];
                calls++;
                sent = messages;
                Scan[ handlers[ "BodyChunkReceived" ], chunks[[ calls ]] ];
                handlers[ "TaskFinished" ][ <| "TaskStatus" -> "Finished", "EventName" -> "TaskFinished", "StatusCode" -> 200 |> ];
                None
            ];

        (* Tool evaluation writes the task to the output cell, which doesn't exist here. The tool box is restored, since
           a tool that is given in the settings stays in it for the session: *)
        result = Quiet[
            Block[ { Wolfram`Chatbook`Common`$responsesAPIAvailable = True },
                Internal`InheritedBlock[ { Wolfram`Chatbook`Tools`Private`$toolBox },
                    Wolfram`Chatbook`AgentEvaluate[
                        "Hello",
                        <|
                            "Model"               -> <| "Service" -> "OpenAI", "Name" -> "gpt-5.2" |>,
                            "Authentication"      -> Automatic,
                            "LLMEvaluator"        -> "PlainChat",
                            "RequestMethod"       -> "Responses",
                            "ToolMethod"          -> "Service",
                            "ToolsEnabled"        -> True,
                            "Tools"               -> { tool },
                            "HandlerFunctions"    -> <|
                                "BodyChunkReceived" -> Function[ If[ calls === 1, AppendTo[ written, #ExtractedBodyChunks ] ] ]
                            |>,
                            "ProcessingFunctions" -> <| "ChatSubmit" -> submit |>
                        |>
                    ]
                ]
            ],
            { FrontEndObject::notavail, General::stop }
        ];

        (* The reasoning summary has a random ID: *)
        text = StringDelete[ StringJoin @ Flatten @ written, "<think" ~~ Shortest[ ___ ] ~~ "</think>\n" ];

        requests  = Flatten @ Lookup[ sent, "ToolRequests", { } ];
        responses = Flatten @ Lookup[ sent, "ToolResponses", { } ];

        (* The next turn rebuilds the batch from the notebook text, where each call is next to its own result. *)
        history = Block[ { Wolfram`Chatbook`$AvailableTools = <| "lookup_value" -> tool |> },
            Wolfram`Chatbook`SendChat`Private`rewriteServiceToolCalls[
                <| "Model" -> <| "Service" -> "OpenAI", "Name" -> "gpt-5.2" |>, "RequestMethod" -> "Responses" |>,
                { <| "Role" -> "Assistant", "Content" -> result |> }
            ]
        ];

        {
            calls,
            Wolfram`Chatbook`$ChatHandlerData[ "Usage", "Requests" ],
            evaluated,
            Cases[ #, KeyValuePattern[ "ToolRequests" -> reqs_ ] :> Length @ reqs ] & /@ { sent, history },
            #[ "Output" ] & /@ responses,
            DuplicateFreeQ[ #[ "RequestID" ] & /@ requests ],
            (#[ "RequestID" ] & /@ requests) === (#[ "Request" ][ "RequestID" ] & /@ responses),
            StringCount[ result, "ENDRESULT(" ],
            StringJoin /@ written[[ 2 ;; 3 ]],
            text === "Looking." <> fullText @ $request,
            StringQ @ result && StringEndsQ[ result, "Done" ]
        }
    ],
    {
        2, 2, { "a", "b", "c" }, { { 3 }, { 3 } }, { "Value a", "Value b", "Value c" }, True, True, 3,
        { "", "\n</think>\n\nTOOLCALL: lookup_value\n{" }, True, True
    },
    SameTest -> MatchQ,
    TestID   -> "ToolCallStart-Chat"
]

(* :!CodeAnalysis::EndBlock:: *)
