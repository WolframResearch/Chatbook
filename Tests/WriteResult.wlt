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
    $codeBlockResponse = StringJoin[
        "Define the matrix with `m = {{2, -1}, {-1, 2}}` first:\n\n",
        "```wl\nm = {{2, -1}, {-1, 2}};\nEigenvalues[m]\n```\n\n",
        "This is what an evaluation looks like:\n\n",
        "```wl\nIn[1]:= Eigenvalues[m]\nOut[1]= {3, 1}\n```\n\n",
        "The same thing in Python:\n\n",
        "```python\nimport numpy as np\nprint(np.linalg.eigvals([[2, -1], [-1, 2]]))\n```\n\n",
        "As JSON:\n\n```json\n{\"matrix\": [[2, -1], [-1, 2]]}\n```\n\n",
        "And as plain text:\n\n```\nlambda = 3, 1\n```\n\n",
        "That's all."
    ];

    $formatSettings = <|
        "AutoFormat" -> True,
        "ToolMethod" -> Automatic,
        "Data"       -> <| "Messages" -> { <| "Role" -> "User", "Content" -> "How do I get eigenvalues?" |> } |>
    |>;

    (* Evaluates `eval` without a front end. Notebook writes are collected in $staticWrites, and the front end parses
       of Wolfram Language code (one per code block, plus any inline code) are counted in $reparseCount. The chat's
       settings are given to the static writes the same way its handlers give them: *)
    withoutFrontEnd // Attributes = { HoldFirst };
    withoutFrontEnd[ eval_ ] := Block[
        {
            Wolfram`Chatbook`Formatting`Private`reparseBoxStructurePacket = ($reparseCount++; #1) &,
            Wolfram`Chatbook`Common`usingFrontEnd = Identity,
            Wolfram`Chatbook`SendChat`Private`$settings = $formatSettings,
            Wolfram`Chatbook`$ChatHandlerData = <| "ChatNotebookSettings" -> $formatSettings |>,
            NotebookRead  = Null &,
            NotebookWrite = (Internal`StuffBag[ $staticWrites, #2 ]; Null) &,
            $reparseCount = 0,
            $staticWrites = Internal`Bag[ ]
        },
        eval
    ];

    (* Replicates the static writes that are made while a response streams in, giving the static cells that were
       written and the full response string: *)
    streamResponse[ text_String ] := Module[ { dynamic = None, full = None, state = None, split },
        Scan[
            Function[
                dynamic = Wolfram`Chatbook`SendChat`Private`appendStringContent[ dynamic, #1 ];
                full    = Wolfram`Chatbook`SendChat`Private`appendStringContent[ full, #1 ];
                split   = Wolfram`Chatbook`Common`streamingSplit[ dynamic, state ];
                state   = Last @ split;
                If[ StringQ @ First @ split,
                    Wolfram`Chatbook`SendChat`Private`writeDynamicChunkAsStatic[
                        First @ split,
                        BoxObject[ FrontEndObject[ ], 1 ]
                    ];
                    dynamic = split[[ 2 ]]
                ]
            ],
            StringPartition[ text, UpTo[ 5 ] ]
        ];
        { Internal`BagPart[ $staticWrites, All ], StringTrim @ full }
    ];

    (* The final chat output cell: *)
    finalCell[ text_String ] := Block[ { Wolfram`Chatbook`Common`storeChatData = "chat-data-id" & },
        Wolfram`Chatbook`SendChat`Private`reformatCell[ $formatSettings, text, Inherited, True, None, Inherited, { }, "id" ]
    ];

    (* Evaluates `eval` as if there was no static code block cache: *)
    withoutCodeBlockCache // Attributes = { HoldFirst };
    withoutCodeBlockCache[ eval_ ] := Block[
        {
            Wolfram`Chatbook`Formatting`Private`cachedCodeBlockCell = Function[
                Block[ { Wolfram`Chatbook`Common`$useStaticCodeBlockCache = False },
                    Wolfram`Chatbook`Formatting`Private`makeCodeBlockCell[ #1, #2 ]
                ]
            ]
        },
        eval
    ];

    (* Debug log entries as they're received from a server: *)
    contentChunk[ text_String ] := <|
        "BodyChunk"          -> "data: "<>Developer`WriteRawJSONString[ <| "choices" -> { <| "delta" -> <| "content" -> text |> |> } |>, "Compact" -> True ]<>"\n\n",
        "BodyChunkProcessed" -> { <| "ContentChunk" -> text |> },
        "EventName"          -> "BodyChunkReceived"
    |>;

    rawChunk[ body_String ] := <| "BodyChunk" -> body, "BodyChunkProcessed" -> { }, "EventName" -> "BodyChunkReceived" |>;

    $taskFinished = <| "EventName" -> "TaskFinished", "TaskStatus" -> "Finished" |>;

    (* Runs writeResult on a debug log and gives what it wrote to the chat output cell along with the debug data: *)
    responseResult[ log_List, status_ ] := Module[ { container = <| "FullContent" -> "", "DynamicContent" -> "" |>, result },
        Block[
            {
                Wolfram`Chatbook`SendChat`Private`$debugLog              = Internal`Bag @ log,
                Wolfram`Chatbook`SendChat`Private`$lastFullResponseData  = None,
                Wolfram`Chatbook`SendChat`Private`$badResponse           = None,
                Wolfram`Chatbook`SendChat`Private`writeErrorCell         = (result = { "Error", #2 }; Null) &,
                Wolfram`Chatbook`Common`writeReformattedCell             = (result = "Reformatted"; Null) &,
                Wolfram`Chatbook`$AutomaticAssistance                    = False,
                Wolfram`Chatbook`$ChatNotebookEvaluation                 = True
            },
            Wolfram`Chatbook`SendChat`Private`writeResult[
                <| "BypassResponseChecking" -> False |>,
                Unevaluated @ container,
                CellObject[ 1 ],
                <| "StatusCode" -> status |>
            ];
            { result, Wolfram`Chatbook`SendChat`Private`$lastFullResponseData }
        ]
    ];
    ,
    Null,
    SameTest -> MatchQ,
    TestID   -> "Definitions"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Static Code Block Cache*)

(* Code blocks are formatted when they're written as static content during streaming, and the final cell reuses that
   formatting instead of doing it again: *)
VerificationTest[
    withoutFrontEnd @ Block[ { Wolfram`Chatbook`Common`$staticCodeBlockCache = <| |> },
        streamResponse @ $codeBlockResponse;
        Keys @ Wolfram`Chatbook`Common`$staticCodeBlockCache
    ],
    {
        { "wl", "m = {{2, -1}, {-1, 2}};\nEigenvalues[m]", False, False, False, False, True },
        { "wl", "In[1]:= Eigenvalues[m]\nOut[1]= {3, 1}", False, False, False, False, True },
        { "Python", "import numpy as np\nprint(np.linalg.eigvals([[2, -1], [-1, 2]]))", False, False, False, False, True },
        { "json", "{\"matrix\": [[2, -1], [-1, 2]]}", False, False, False, False, True },
        { "", "lambda = 3, 1", False, False, False, False, True }
    },
    SameTest -> MatchQ,
    TestID   -> "StaticCodeBlockCache-Populated-While-Streaming"
]

VerificationTest[
    withoutFrontEnd @ Block[ { Wolfram`Chatbook`Common`$staticCodeBlockCache = <| |> },
        Module[ { writes, full, cached, uncached, cachedParses, uncachedParses, sizes },
            { writes, full } = streamResponse @ $codeBlockResponse;
            sizes = { Length @ Wolfram`Chatbook`Common`$staticCodeBlockCache };
            $reparseCount = 0;
            cached = finalCell @ full;
            cachedParses = $reparseCount;
            AppendTo[ sizes, Length @ Wolfram`Chatbook`Common`$staticCodeBlockCache ];
            $reparseCount = 0;
            uncached = withoutCodeBlockCache @ finalCell @ full;
            uncachedParses = $reparseCount;
            {
                sizes,
                cached === uncached,
                (* The three Wolfram Language code parses are skipped for the final cell: *)
                uncachedParses - cachedParses,
                Count[ cached, Cell[ _, "ChatCodeBlock", ___ ], Infinity ],
                FreeQ[ cached, _Missing | _Failure | $Failed ]
            }
        ]
    ],
    { { 5, 5 }, True, 3, 5, True },
    SameTest -> MatchQ,
    TestID   -> "StaticCodeBlockCache-Final-Cell-Identical"
]

VerificationTest[
    withoutFrontEnd @ Module[ { cachedWrites, uncachedWrites },
        Block[ { Wolfram`Chatbook`Common`$staticCodeBlockCache = <| |> },
            streamResponse @ $codeBlockResponse;
            $staticWrites = Internal`Bag[ ];
            (* All code blocks are now cached: *)
            cachedWrites = First @ streamResponse @ $codeBlockResponse
        ];
        $staticWrites = Internal`Bag[ ];
        uncachedWrites = withoutCodeBlockCache @ First @ streamResponse @ $codeBlockResponse;
        { Length @ cachedWrites, cachedWrites === uncachedWrites }
    ],
    { 5, True },
    SameTest -> MatchQ,
    TestID   -> "StaticCodeBlockCache-Static-Writes-Identical"
]

(* The cache is only used for chat output, so other formatting is unaffected: *)
VerificationTest[
    withoutFrontEnd @ Block[ { Wolfram`Chatbook`Common`$staticCodeBlockCache = <| |> },
        FormatChatOutput @ $codeBlockResponse;
        FormatChatOutput[ $codeBlockResponse, <| "Status" -> "Streaming" |> ];
        Wolfram`Chatbook`Common`$staticCodeBlockCache
    ],
    <| |>,
    SameTest -> MatchQ,
    TestID   -> "StaticCodeBlockCache-Unused-Elsewhere"
]

VerificationTest[
    withoutFrontEnd @ Block[
        {
            Wolfram`Chatbook`Common`$staticCodeBlockCache    = <| |>,
            Wolfram`Chatbook`Common`$useStaticCodeBlockCache = True
        },
        Module[ { notebook, sidebar },
            notebook = Block[ { $SidebarChat = False }, FormatChatOutput[ "```python\nprint(1)\n```" ] ];
            sidebar  = Block[ { $SidebarChat = True  }, FormatChatOutput[ "```python\nprint(1)\n```" ] ];
            {
                Length @ Wolfram`Chatbook`Common`$staticCodeBlockCache,
                Cases[ notebook, TemplateBox[ _, name_String ] :> name, Infinity ],
                Cases[ sidebar, TemplateBox[ _, name_String ] :> name, Infinity ]
            }
        ]
    ],
    { 2, { "ChatCodeBlockTemplate" }, { "NotebookAssistant`Sidebar`ChatCodeBlockTemplate" } },
    SameTest -> MatchQ,
    TestID   -> "StaticCodeBlockCache-Separate-Chat-Modes"
]

(* Streaming formatting gives different code blocks, so it must not use or fill the cache, even when it runs while the
   cache is enabled for a static write (e.g. a preemptive update of the streaming display). The streaming result cache
   is cleared so that the code blocks are formatted here: *)
VerificationTest[
    withoutFrontEnd @ Block[
        {
            Wolfram`Chatbook`Common`$resultCellCache         = <| |>,
            Wolfram`Chatbook`Common`$staticCodeBlockCache    = <| |>,
            Wolfram`Chatbook`Common`$useStaticCodeBlockCache = True
        },
        Module[ { streaming },
            streaming = FormatChatOutput[ $codeBlockResponse, <| "Status" -> "Streaming" |> ];
            {
                Count[ streaming, Cell[ _, "ChatCodeBlock", ___ ], Infinity ],
                Wolfram`Chatbook`Common`$staticCodeBlockCache
            }
        ]
    ],
    { 5, <| |> },
    SameTest -> MatchQ,
    TestID   -> "StaticCodeBlockCache-Not-Used-While-Streaming"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Static Writes*)

(* An auto-assist chat's handlers run after its own evaluation has ended, possibly after another chat action has reset
   $ChatHandlerData. The static writes made while streaming use the chat's own settings: *)
VerificationTest[
    withoutFrontEnd @ Block[ { Wolfram`Chatbook`Common`$staticCodeBlockCache = <| |> },
        Module[ { expected, reset, plain },
            expected = First @ streamResponse @ $codeBlockResponse;
            $staticWrites = Internal`Bag[ ];
            reset = Block[ { $ChatHandlerData = <| |> }, First @ streamResponse @ $codeBlockResponse ];
            $staticWrites = Internal`Bag[ ];
            plain = Block[ { Wolfram`Chatbook`SendChat`Private`$settings = <| "AutoFormat" -> False |> },
                First @ streamResponse @ $codeBlockResponse
            ];
            {
                Length @ expected,
                reset === expected,
                Count[ expected, Cell[ _, "ChatCodeBlock", ___ ], Infinity ],
                Count[ plain, Cell[ _, "ChatCodeBlock", ___ ], Infinity ]
            }
        ]
    ],
    { 5, True, 5, 0 },
    SameTest -> MatchQ,
    TestID   -> "StaticWrites-Reset-Handler-Data-GH#1034"
]

(* Each static part is an inline cell before the streaming display, followed by a line break, so that the next part
   starts on a new line, as in the final cell (otherwise consecutive tool calls are next to each other). This is without
   work groups, which put the tool calls in a group (see InPlaceChatOutput.wlt): *)
VerificationTest[
    withoutFrontEnd @ Block[
        {
            Wolfram`Chatbook`Common`$workGroups                    = False,
            Wolfram`Chatbook`Common`$alwaysOpen                    = False,
            Wolfram`Chatbook`Common`$staticCodeBlockCache          = <| |>,
            Wolfram`Chatbook`SendChat`Private`$dynamicSplit        = True,
            Wolfram`Chatbook`SendChat`Private`openChatCell         = Function[ Null ]
        },
        Module[ { container, stream, toolCall, styles },
            container = <|
                "DynamicContent"   -> None,
                "FullContent"      -> None,
                "DynamicBoxObject" -> BoxObject[ FrontEndObject[ ], 1 ]
            |>;
            stream[ text_String ] := Scan[
                Wolfram`Chatbook`SendChat`Private`writeChunk0[ Dynamic @ container, None, #, # ] &,
                StringPartition[ text, UpTo[ 5 ] ]
            ];
            (* The model writes a tool call, and Chatbook appends the result after evaluating it: *)
            toolCall[ id_String ] := (
                stream[ "TOOLCALL: web_fetcher\n{\"url\":\"https://example.com\"}\nENDARGUMENTS" ];
                Wolfram`Chatbook`SendChat`Private`appendToolResult[ container, <| |>, "ok", id ]
            );
            styles[ cell_Cell ] := Cases[ cell, Cell[ _, s: "InlineToolCall"|"ChatCodeBlock", ___ ] :> s, Infinity ];
            toolCall[ "sw0001" ];
            toolCall[ "sw0002" ];
            stream[ "Here is the code:\n\n```wl\n1 + 1\n```\n\nDone with it." ];
            Replace[
                Internal`BagPart[ $staticWrites, All ],
                { RowBox[ { cell_Cell, "\n" } ] :> { styles @ cell, True }, cell_Cell :> { styles @ cell, False } },
                { 1 }
            ]
        ]
    ],
    { { { "InlineToolCall" }, True }, { { "InlineToolCall" }, True }, { { "ChatCodeBlock" }, True } },
    SameTest -> MatchQ,
    TestID   -> "StaticWrites-Line-Breaks"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Response Checking*)
VerificationTest[
    responseResult[ { contentChunk[ "Hello" ], contentChunk[ " world" ], $taskFinished }, 200 ],
    {
        "Reformatted",
        <|
            "Body"      -> StringJoin[
                "data: {\"choices\":[{\"delta\":{\"content\":\"Hello\"}}]}\n\n",
                "data: {\"choices\":[{\"delta\":{\"content\":\" world\"}}]}\n\n"
            ],
            "Processed" -> "Hello world",
            "Data"      -> Missing[ "NotAvailable" ]
        |>
    },
    SameTest -> MatchQ,
    TestID   -> "WriteResult-Normal-Response"
]

(* The body data is not extracted for a successful response until the debug data is inspected: *)
VerificationTest[
    Module[ { calls = 0, container = <| "FullContent" -> "", "DynamicContent" -> "" |>, result, before, data },
        Block[
            {
                Wolfram`Chatbook`SendChat`Private`$debugLog             = Internal`Bag @ { contentChunk[ "Hi" ], $taskFinished },
                Wolfram`Chatbook`SendChat`Private`$lastFullResponseData = None,
                Wolfram`Chatbook`SendChat`Private`extractBodyData       = (calls++; { "body", Missing[ "NotAvailable" ] }) &,
                Wolfram`Chatbook`SendChat`Private`writeErrorCell        = (result = { "Error", #2 }; Null) &,
                Wolfram`Chatbook`Common`writeReformattedCell            = (result = "Reformatted"; Null) &,
                Wolfram`Chatbook`$AutomaticAssistance                   = False,
                Wolfram`Chatbook`$ChatNotebookEvaluation                = True
            },
            Wolfram`Chatbook`SendChat`Private`writeResult[
                <| "BypassResponseChecking" -> False |>,
                Unevaluated @ container,
                CellObject[ 1 ],
                <| "StatusCode" -> 200 |>
            ];
            before = calls;
            data = Wolfram`Chatbook`SendChat`Private`$lastFullResponseData;
            data = Wolfram`Chatbook`SendChat`Private`$lastFullResponseData;
            { result, before, data, calls }
        ]
    ],
    { "Reformatted", 0, <| "Body" -> "body", "Processed" -> "Hi", "Data" -> Missing[ "NotAvailable" ] |>, 1 },
    SameTest -> MatchQ,
    TestID   -> "WriteResult-Normal-Response-Lazy-Body-Data"
]

VerificationTest[
    responseResult[ { $taskFinished }, 200 ],
    { { "Error", KeyValuePattern @ { "StatusCode" -> 200, "Error" -> "ServerResponseEmpty" } }, _ },
    SameTest -> MatchQ,
    TestID   -> "WriteResult-Empty-Response"
]

VerificationTest[
    responseResult[ { rawChunk[ "{\"error\": {\"message\": \"Invalid API key\"}}" ], $taskFinished }, 200 ],
    {
        {
            "Error",
            KeyValuePattern @ {
                "Body"     -> "{\"error\": {\"message\": \"Invalid API key\"}}",
                "BodyJSON" -> <| "error" -> <| "message" -> "Invalid API key" |> |>
            }
        },
        _
    },
    SameTest -> MatchQ,
    TestID   -> "WriteResult-Error-JSON"
]

VerificationTest[
    responseResult[
        { rawChunk[ "{\"error\": {\"message\": " ], rawChunk[ "\"Invalid API key\"}}" ], $taskFinished },
        200
    ],
    {
        {
            "Error",
            KeyValuePattern @ {
                "Body"     -> "{\"error\": {\"message\": \"Invalid API key\"}}",
                "BodyJSON" -> <| "error" -> <| "message" -> "Invalid API key" |> |>
            }
        },
        _
    },
    SameTest -> MatchQ,
    TestID   -> "WriteResult-Error-JSON-Split-Chunks"
]

VerificationTest[
    responseResult[
        { rawChunk[ "data: {\"error\": {\"message\": \"Rate limit exceeded\"}}\n\n" ], $taskFinished },
        200
    ],
    {
        {
            "Error",
            KeyValuePattern @ {
                "Body"     -> "{\"error\": {\"message\": \"Rate limit exceeded\"}}",
                "BodyJSON" -> <| "error" -> <| "message" -> "Rate limit exceeded" |> |>
            }
        },
        _
    },
    SameTest -> MatchQ,
    TestID   -> "WriteResult-Error-Event-Stream"
]

VerificationTest[
    responseResult[
        {
            rawChunk[ "<html><head><title>502 Bad Gateway</title></head>" ],
            rawChunk[ "<body><h1>502 Bad Gateway</h1></body></html>" ],
            $taskFinished
        },
        502
    ],
    {
        {
            "Error",
            KeyValuePattern @ {
                "StatusCode" -> 502,
                "Body"       -> "<html><head><title>502 Bad Gateway</title></head><body><h1>502 Bad Gateway</h1></body></html>"
            }
        },
        KeyValuePattern[ "Processed" -> "" ]
    },
    SameTest -> MatchQ,
    TestID   -> "WriteResult-Error-HTML"
]

VerificationTest[
    responseResult[
        {
            rawChunk[ "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n" ],
            rawChunk[ "<Error><Code>AccessDenied</Code><Message>Access Denied</Message></Error>" ],
            $taskFinished
        },
        403
    ],
    {
        {
            "Error",
            KeyValuePattern @ {
                "StatusCode" -> 403,
                "Body"       -> "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<Error><Code>AccessDenied</Code><Message>Access Denied</Message></Error>"
            }
        },
        KeyValuePattern[ "Processed" -> "" ]
    },
    SameTest -> MatchQ,
    TestID   -> "WriteResult-Error-XML"
]

(* A body without content that parses as XML data is an error even if the status code is OK: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`SendChat`Private`parseXMLResponse = <| "message" -> "502 Bad Gateway" |> & },
        responseResult[ { rawChunk[ "<html><body><h1>502 Bad Gateway</h1></body></html>" ], $taskFinished }, 200 ]
    ],
    {
        {
            "Error",
            KeyValuePattern @ {
                "Body"     -> "<html><body><h1>502 Bad Gateway</h1></body></html>",
                "BodyJSON" -> <| "message" -> "502 Bad Gateway" |>
            }
        },
        _
    },
    SameTest -> MatchQ,
    TestID   -> "WriteResult-Error-Parsed-XML"
]

(* A response with content is still an error if the status code is not OK: *)
VerificationTest[
    responseResult[ { contentChunk[ "Partial" ], rawChunk[ "{\"error\": \"Server error\"}" ], $taskFinished }, # ] & /@
        { 401, 500 },
    ConstantArray[
        {
            {
                "Error",
                KeyValuePattern @ {
                    "StatusCode" -> _Integer,
                    "Body"       -> "{\"error\": \"Server error\"}",
                    "BodyJSON"   -> <| "error" -> "Server error" |>
                }
            },
            KeyValuePattern[ "Processed" -> "Partial" ]
        },
        2
    ],
    SameTest -> MatchQ,
    TestID   -> "WriteResult-Error-Status-Code"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*API Errors*)

(* The text of the error cell for the chunks of a response, whose failures are given in the form in which LLMConnections
   reports them: *)
VerificationTest[
    apiErrorText[ chunks: { { __Failure }.. } ] := StringJoin @ Cases[
        { Wolfram`Chatbook`SendChat`Private`errorText @ Wolfram`Chatbook`Common`extractBodyChunksInBackground[
            <| "BodyChunkProcessed" -> # |> & /@ chunks
        ] },
        _String,
        Infinity
    ],
    Null,
    SameTest -> MatchQ,
    TestID   -> "APIErrors-Definitions"
]

(* OpenAI's errors have line breaks, which are processed as separate JSON values when the first chunk arrives: *)
VerificationTest[
    apiErrorText @ {
        ConstantArray[
            Failure[
                "APIError",
                <|
                    "Failure" -> Failure[
                        "BodyChunkProcessingFailure",
                        <|
                            "MessageTemplate"   -> "Unexpected result from processing: `1`",
                            "MessageParameters" :> { $Failed },
                            "HandlerData"       -> <| "BodyChunk" -> "{\n    \"error\": {\n        \"message\": \"Bad key\"\n    }\n}\n" |>
                        |>
                    ]
                |>
            ],
            4
        ],
        {
            Failure[
                "APIError",
                <|
                    "MessageTemplate"   -> "The service returned the following error message: `1`.",
                    "MessageParameters" -> { "Bad key" },
                    "StatusCode"        -> 401,
                    "Body"              -> <| "error" -> <| "message" -> "Bad key" |> |>
                |>
            ]
        }
    },
    "The service returned the following error message: Bad key.",
    SameTest -> MatchQ,
    TestID   -> "APIErrors-OpenAI-GH#2230"
]

(* The first form is an error response from Anthropic (or an error event), and the second one is an error event of the
   Responses API: *)
VerificationTest[
    apiErrorText @ { { Failure[ "APIError", # ] } } & /@ {
        <| "type" -> "authentication_error", "Message" -> "invalid x-api-key" |>,
        <| "Message" -> "Your input exceeds the context window.", "code" -> "context_length_exceeded" |>
    },
    {
        _String? (StringEndsQ[ "invalid x-api-key" ]),
        _String? (StringEndsQ[ "Your input exceeds the context window." ])
    },
    SameTest -> MatchQ,
    TestID   -> "APIErrors-Without-Status-Code-GH#2230"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Automatic Assistance*)

(* An auto-assist chat (AIAutoAssist or WidgetSend) writes its final output cell from its "TaskFinished" handler, which
   runs after the chat state of its own evaluation has ended. Creates the handlers of an auto-assist chat in `create`,
   runs the "TaskFinished" handler outside of it, and gives whether the final output cell was written: *)
VerificationTest[
    autoAssistResult[ create_ ] := Module[ { container, handlers, result = "NotWritten" },
        container = <| "FullContent" -> "Hello", "DynamicContent" -> "" |>;
        Block[
            {
                Wolfram`Chatbook`Common`$lastTask,
                Wolfram`Chatbook`Common`$lastCellObject,
                Wolfram`Chatbook`Common`appendCitations              = Null &,
                Wolfram`Chatbook`SendChat`Private`$debugLog          = Internal`Bag[ ],
                Wolfram`Chatbook`Common`getHandlerFunctions          = <| |> &,
                Wolfram`Chatbook`Common`dynamicSplitQ                = False &,
                Wolfram`Chatbook`Common`logUsage                     = Null &,
                Wolfram`Chatbook`SendChat`Private`feTaskQ            = False &,
                Wolfram`Chatbook`SendChat`Private`getToolFormatter   = None &,
                Wolfram`Chatbook`SendChat`Private`makeStopTokens     = None &,
                Wolfram`Chatbook`SendChat`Private`emulatedStopTokens = None &,
                Wolfram`Chatbook`SendChat`Private`checkFinishReason  = Null &,
                Wolfram`Chatbook`SendChat`Private`trimStopTokens     = Null &,
                Wolfram`Chatbook`SendChat`Private`refusalDetails     = None &,
                Wolfram`Chatbook`Common`writeReformattedCell         = (result = "Written"; Null) &,
                NotebookDelete                                       = Function[ Null, Null, HoldAll ]
            },
            handlers = create @ Block[ { Wolfram`Chatbook`$AutomaticAssistance = True },
                Wolfram`Chatbook`SendChat`Private`chatHandlers[
                    container,
                    CellObject[ "TestOutputCell" ],
                    <| "ToolsEnabled" -> False, "BypassResponseChecking" -> True |>
                ]
            ];
            handlers[ "TaskFinished" ][ $taskFinished ];
            result
        ]
    ];

    (* Like chatEvaluateHeadless (AgentEvaluate): *)
    headlessChatState = Function[
        eval,
        Block[ { Wolfram`Chatbook`Common`$headlessChat = True }, Wolfram`Chatbook`Common`withChatState @ eval ],
        HoldFirst
    ];
    ,
    Null,
    SameTest -> MatchQ,
    TestID   -> "AutoAssist-Handler-Definitions"
]

(* A headless chat only gives the response string, so it doesn't write the output cell: *)
VerificationTest[
    autoAssistResult /@ { Wolfram`Chatbook`Common`withChatState, headlessChatState },
    { "Written", "NotWritten" },
    SameTest -> SameQ,
    TestID   -> "AutoAssist-Handler-Final-Cell-GH#1717"
]

(* :!CodeAnalysis::EndBlock:: *)
