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
(*Chat Output Data*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*asyncChatSubmitQ*)

(* Only the default streaming submit returns before the response is processed: *)
VerificationTest[
    Block[ { $AutomaticAssistance = False },
        Wolfram`Chatbook`SendChat`Private`asyncChatSubmitQ @ Wolfram`Chatbook`Common`resolveAutoSettings @ <|
            Wolfram`Chatbook`Common`$defaultChatSettings,
            #
        |> & /@ {
            <| "Model" -> <| "Service" -> "OpenAI", "Name" -> "gpt-4o" |> |>,
            <| "Model" -> <| "Service" -> "OpenAI", "Name" -> "o3" |> |>,
            <| "Model" -> <| "Service" -> "OpenAI", "Name" -> "gpt-4o" |>, "ForceSynchronous" -> True |>,
            <| "Model" -> <| "Service" -> "OpenAI", "Name" -> "gpt-4o" |>, "ProcessingFunctions" -> <| "ChatSubmit" -> (Null &) |> |>
        }
    ],
    { True, False, False, False },
    SameTest -> MatchQ,
    TestID   -> "AsyncChatSubmitQ"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*sendChat*)

(* Runs sendChat with the front end and LLM calls stubbed out, and returns the order in which the "ChatPre" handler,
   the chat submit, and the output cell settings writes occur: *)
VerificationTest[
    sendChatEvents[ settings_Association ] := Module[ { log, evalCell, outputCell, messages, task },
        log        = Internal`Bag[ ];
        evalCell   = CellObject[ "TestEvaluationCell" ];
        outputCell = CellObject[ "TestOutputCell" ];
        messages   = { <| "Role" -> "System", "Content" -> "System prompt" |>, <| "Role" -> "User", "Content" -> "Hello" |> };
        task       = "TestTask";
        Block[
            {
                CurrentValue                                                = Inherited &,
                Wolfram`Chatbook`$AutomaticAssistance                       = False,
                Wolfram`Chatbook`$WorkspaceChat                             = True,
                Wolfram`Chatbook`Common`$cloudNotebooks                     = False,
                Wolfram`Chatbook`Common`$useLLMServices                     = True,
                Wolfram`Chatbook`Common`$lastTask                           = None,
                Wolfram`Chatbook`Common`$lastCellObject                     = None,
                Wolfram`Chatbook`Common`$progressContainer                  = None,
                Wolfram`Chatbook`Common`resolveInlineReferences             = Null &,
                Wolfram`Chatbook`Common`withApproximateProgress             = Identity &,
                Wolfram`Chatbook`Common`setProgressDisplay                  = Null &,
                Wolfram`Chatbook`Common`addHandlerArguments                 = Null &,
                Wolfram`Chatbook`SendChat`Private`selectChatCells           = { evalCell } &,
                Wolfram`Chatbook`SendChat`Private`chatHistoryCellsAndTarget = { { evalCell }, None } &,
                Wolfram`Chatbook`SendChat`Private`activeAIAssistantCell     = Cell[ "", "ChatOutput" ] &,
                Wolfram`Chatbook`SendChat`Private`createNewChatOutput       = outputCell &,
                Wolfram`Chatbook`SendChat`Private`prepareMessagesForLLM     = #2 &,
                Wolfram`Chatbook`Common`constructMessages = Function[
                    Sow[ <| "Messages" -> messages |>, Wolfram`Chatbook`Common`$chatDataTag ];
                    messages
                ],
                Wolfram`Chatbook`Common`applyHandlerFunction = Function[
                    If[ #2 === "ChatPre", Internal`StuffBag[ log, "ChatPre" ] ]
                ],
                Wolfram`Chatbook`SendChat`Private`chatSubmit = Function[
                    Internal`StuffBag[ log, { "ChatSubmit", #4[ "Data" ] } ];
                    task
                ],
                Wolfram`Chatbook`Settings`Private`setCurrentChatSettings = Function[
                    Internal`StuffBag[ log, { ## } ]
                ]
            },
            <|
                "Result" -> Wolfram`Chatbook`Common`sendChat[ evalCell, NotebookObject[ "TestNotebook" ], None, settings ],
                "Events" -> Internal`BagPart[ log, All ]
            |>
        ]
    ];
    $baseSettings = <|
        "ForceSynchronous"     -> False,
        "IncludeHistory"       -> False,
        "ProcessingFunctions"  -> <| "ChatSubmit" -> Automatic |>,
        "ResolvedAutoSettings" -> True
    |>;
    $expectedData = <|
        "Messages" -> { <| "Role" -> "System", "Content" -> "System prompt" |>, <| "Role" -> "User", "Content" -> "Hello" |> }
    |>,
    _Association,
    SameTest -> MatchQ,
    TestID   -> "SendChat-Definitions"
]

(* The messages are in the settings of the request, and aren't written to the output cell: *)
VerificationTest[
    sendChatEvents @ $baseSettings,
    <|
        "Result" -> "TestTask",
        "Events" -> {
            "ChatPre",
            { "ChatSubmit", $expectedData },
            { CellObject[ "TestOutputCell" ], "CellObject", CellObject[ "TestOutputCell" ] },
            { CellObject[ "TestOutputCell" ], "Task"      , "TestTask" }
        }
    |>,
    SameTest -> SameQ,
    TestID   -> "SendChat-Messages-Not-Written-GH#2138"
]

(* StopChat writes the output cell with the settings of its last request. They're available before the request is submitted,
   since a synchronous one is processed before it returns. A chat without an output cell doesn't replace them: *)
VerificationTest[
    Module[ { container = <| "UUID" -> "test-container" |>, submitted },
        Block[
            {
                Wolfram`Chatbook`Common`$chatOutputSettings = <| "previous" -> <| |> |>,
                Wolfram`Chatbook`SendChat`Private`chatSubmit0 = (submitted = Wolfram`Chatbook`Common`$chatOutputSettings) &
            },
            {
                Wolfram`Chatbook`SendChat`Private`chatSubmit[ container, { }, CellObject[ "TestOutputCell" ], <| "Data" -> $expectedData |> ];
                submitted,
                Wolfram`Chatbook`SendChat`Private`chatSubmit[ container, { }, None, <| "Data" -> <| |> |> ];
                Wolfram`Chatbook`Common`$chatOutputSettings
            }
        ]
    ],
    ConstantArray[ <| "test-container" -> <| "Data" -> $expectedData |> |>, 2 ],
    SameTest -> SameQ,
    TestID   -> "ChatSubmit-Output-Settings-GH#2138"
]

(* When external LLM connectivity is disabled, the chat fails before building messages or sending a request: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`allowExternalLLMConnectivityQ = False & },
        sendChatEvents @ $baseSettings
    ],
    <|
        "Result" -> Failure[ "ExternalLLMConnectivityDisabled", KeyValuePattern[ "MessageTemplate" -> _String ] ],
        "Events" -> { }
    |>,
    SameTest -> MatchQ,
    TestID   -> "SendChat-ExternalLLMConnectivityDisabled"
]

(* The same goes for a chat when internet access is not allowed, which would only give messages like ServiceSubmit::isrv: *)
(* The failure's text comes from the front end in its language, so it's only checked to be a string: *)
VerificationTest[
    Block[ { $AllowInternet = False },
        sendChatEvents @ $baseSettings
    ],
    <|
        "Result" -> Failure[ "InternetDisabled", KeyValuePattern[ "MessageTemplate" -> _String ] ],
        "Events" -> { }
    |>,
    SameTest -> MatchQ,
    TestID   -> "SendChat-InternetDisabled"
]

(* The connectivity setting is reported if both settings block the request: *)
VerificationTest[
    Block[ { $AllowInternet = False, Wolfram`Chatbook`Common`allowExternalLLMConnectivityQ = False & },
        sendChatEvents @ $baseSettings
    ],
    <| "Result" -> Failure[ "ExternalLLMConnectivityDisabled", _ ], "Events" -> { } |>,
    SameTest -> MatchQ,
    TestID   -> "SendChat-ExternalLLMConnectivityAndInternetDisabled"
]

(* The message is defined for every language: *)
VerificationTest[
    Select[
        FileNames[ "ChatbookStrings.tr", FileNameJoin @ { ParentDirectory @ DirectoryName @ $TestFileName, "FrontEnd", "TextResources" }, 2 ],
        StringFreeQ[ ReadString @ #, "\"PreferencesContentAIDisabled\" ->" ] &
    ],
    { },
    SameTest -> MatchQ,
    TestID   -> "ExternalLLMConnectivityDisabled-TextResources"
]

(* If the front end doesn't have the text resource (e.g. it uses an older Chatbook's resources), the English text is used: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`trRaw = $Failed & },
        Wolfram`Chatbook`Common`llmRequestsBlockedFailure[ "ExternalLLMConnectivityDisabled", "PreferencesContentAIDisabled" ]
    ],
    Failure[
        "ExternalLLMConnectivityDisabled",
        KeyValuePattern[ "MessageTemplate" -> "AI features have been disabled. \[RightGuillemet]" ]
    ],
    SameTest -> MatchQ,
    TestID   -> "LLMRequestsBlockedFailure-FallbackText"
]

(* Clicking the message in the error cell opens the preferences page with the setting that blocked the request. The cell
   can be opened in a later session, so the button loads Chatbook if it's needed: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`trRaw = "Message" & },
        Cases[
            Wolfram`Chatbook`SendChat`Private`errorCell @ Wolfram`Chatbook`Common`llmRequestsBlockedFailure[ #, "Message" ],
            ButtonBox[ _, ___, ButtonFunction :> f_, ___ ] :> HoldForm @ f,
            Infinity
        ] & /@ { "ExternalLLMConnectivityDisabled", "InternetDisabled" }
    ],
    {
        {
            ___,
            HoldForm @ CompoundExpression[
                Needs[ "Wolfram`Chatbook`" -> None ],
                Symbol[ "Wolfram`Chatbook`ChatbookAction" ][ "OpenPreferences", "Services", "AllowAI" ]
            ],
            ___
        },
        { ___, HoldForm @ NotebookTools`OpenPreferencesDialog[ "InternetConnectivity", "AllowDownloads" ], ___ }
    },
    SameTest -> MatchQ,
    TestID   -> "ErrorCell-LLMRequestsBlocked-PreferencesButtons"
]

(* Other errors don't open the preferences: *)
VerificationTest[
    {
        FreeQ[ #, NotebookTools`OpenPreferencesDialog ],
        FreeQ[ #, "OpenPreferences" ]
    } & @ Wolfram`Chatbook`SendChat`Private`errorCell @ Failure[ "Other", <| "MessageTemplate" -> "Message", "MessageParameters" -> { } |> ],
    { True, True },
    SameTest -> MatchQ,
    TestID   -> "ErrorCell-OtherFailures-NoPreferencesButton"
]

(* Embedded boxes in the service's message are shown as text, also if the message isn't formatted as markdown: *)
VerificationTest[
    With[
        {
            cell = Function[
                { code, message },
                Wolfram`Chatbook`SendChat`Private`errorCell @ <|
                    "BodyJSON" -> <| "error" -> <| "code" -> code, "message" -> message |> |>
                |>
            ]
        },
        SameQ[
            cell[ #, "At most \!\(\*SuperscriptBox[10, 6]\) tokens" ],
            cell[ #, "At most \\!\\(\\*SuperscriptBox[10, 6]\\) tokens" ]
        ] & /@ { "context_length_exceeded", "model_not_found", "other" }
    ],
    { True, True, True },
    SameTest -> MatchQ,
    TestID   -> "ErrorCell-Linear-Syntax"
]

(* The action that the button calls opens the Services page at the setting: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`openPreferencesPage = HoldForm @ openPreferencesPage[ ## ] & },
        Wolfram`Chatbook`ChatbookAction[ "OpenPreferences", "Services", "AllowAI" ]
    ],
    HoldForm @ openPreferencesPage[ "Services", "AllowAI" ],
    SameTest -> MatchQ,
    TestID   -> "ChatbookAction-OpenPreferences"
]

VerificationTest[
    Block[ { Wolfram`Chatbook`Common`allowExternalLLMConnectivityQ = False &, Wolfram`Chatbook`Common`resolveAutoSettings },
        Wolfram`Chatbook`Common`resolveAutoSettings[ ___ ] := Throw[ "UnexpectedSettingsResolution" ];
        Wolfram`Chatbook`AgentEvaluate[ "Hello" ]
    ],
    Failure[ "Chatbook`AgentEvaluate::ExternalLLMConnectivityDisabled" | "AgentEvaluate::ExternalLLMConnectivityDisabled", _ ],
    { AgentEvaluate::ExternalLLMConnectivityDisabled },
    SameTest -> MatchQ,
    TestID   -> "AgentEvaluate-ExternalLLMConnectivityDisabled"
]

VerificationTest[
    Block[ { $AllowInternet = False, Wolfram`Chatbook`Common`resolveAutoSettings },
        Wolfram`Chatbook`Common`resolveAutoSettings[ ___ ] := Throw[ "UnexpectedSettingsResolution" ];
        Wolfram`Chatbook`AgentEvaluate[ "Hello" ]
    ],
    Failure[ "Chatbook`AgentEvaluate::InternetDisabled" | "AgentEvaluate::InternetDisabled", _ ],
    { AgentEvaluate::InternetDisabled },
    SameTest -> MatchQ,
    TestID   -> "AgentEvaluate-InternetDisabled"
]

(* LLM requests made outside of a chat (e.g. content suggestions or chat titles) also check before sending anything: *)
VerificationTest[
    Block[ { $AllowInternet = False, Wolfram`LLMFunctions`Common`LLMKitCheck },
        Wolfram`LLMFunctions`Common`LLMKitCheck[ ] := Throw[ "UnexpectedLLMKitCheck" ];
        Wolfram`Chatbook`Common`catchAlways @ Wolfram`Chatbook`Common`llmKitCheck[ ]
    ],
    Failure[ "InternetDisabled", _ ],
    SameTest -> MatchQ,
    TestID   -> "LLMKitCheck-InternetDisabled"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Multimodal Messages*)

(* The settings keep the images for the requests that follow tool calls, but they're removed from the chat data of the
   output cell: *)
VerificationTest[
    Module[ { image, data },
        image = <| "Type" -> "Image", "Data" -> ConstantImage[ Red, { 8, 8 } ] |>;
        data  = <| "Messages" -> { <| "Role" -> "User", "Content" -> { "What color is this image?", image } |> } |>;
        Block[ { Wolfram`Chatbook`Common`$cloudNotebooks = False },
            Wolfram`Chatbook`SendChat`Private`makeCompactChatData[ "Red", Inherited, <| "Data" -> data |> ]
        ][ "Data", "Messages" ]
    ],
    {
        <| "Role" -> "User", "Content" -> "What color is this image?" |>,
        <| "Role" -> "Assistant", "Content" -> "Red" |>
    },
    SameTest -> SameQ,
    TestID   -> "ChatData-RemovesImages"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Previous Page*)

(* When a chat input is evaluated again, the previous response becomes a page that keeps the icon of its persona. The
   persona comes from the output cell (not from a tool call in it), or from the chat data that cells written by earlier
   versions have: *)
VerificationTest[
    Module[ { toolCall, previousPage },
        toolCall = Cell[ BoxData[ "tool" ], "InlineToolCall", TaggingRules -> <| "ID" -> "abc" |> ];
        previousPage[ rules_ ] := Block[
            {
                Wolfram`Chatbook`Common`$cloudNotebooks  = False,
                Wolfram`Chatbook`Common`cellPrint        = CellObject[ "new" ] &,
                Wolfram`Chatbook`Common`setCurrentValue  = Function[ $pageData = #3 ],
                NotebookRead = Function[ Cell[ TextData @ { toolCall, "Answer" }, "ChatOutput", TaggingRules -> rules ] ],
                $pageData
            },
            Wolfram`Chatbook`SendChat`Private`prepareChatOutputPage[ CellObject[ "old" ], Cell[ "", "ChatOutput" ] ];
            BinaryDeserialize @ BaseDecode @ $pageData[ "Pages", 1 ]
        ];
        previousPage /@ {
            <| "ChatDataID" -> "id", "LLMEvaluator" -> "Birdnardo" |>,
            <| "ChatData" -> BaseEncode @ BinarySerialize @ <| "LLMEvaluator" -> "Birdnardo" |> |>
        }
    ],
    {
        <| "Response" -> TextData @ { _Cell, "Answer" }, "LLMEvaluator" -> "Birdnardo", "ChatDataID" -> "id"      |>,
        <| "Response" -> TextData @ { _Cell, "Answer" }, "LLMEvaluator" -> "Birdnardo", "ChatDataID" -> Inherited |>
    },
    SameTest -> MatchQ,
    TestID   -> "PreviousPage-Persona-GH#2138"
]

(* Other generated cells between a chat input and its answer (e.g. a message) don't hide the previous answer. The search
   for it ends at the next cell that isn't generated. If there are several answers (the chat button of a message writes
   one below it), only the first one is used: *)
VerificationTest[
    WithTestNotebook[
        Module[ { cells, historyAndTarget },
            cells = Cells @ $TestNotebook;
            historyAndTarget[ n_ ] := Wolfram`Chatbook`SendChat`Private`chatHistoryCellsAndTarget @
                Wolfram`Chatbook`SendChat`Private`selectChatCells[ <| |>, cells[[ n ]], $TestNotebook, None ];
            Replace[ historyAndTarget /@ { 1, 5, 7 }, cell_CellObject :> First @ FirstPosition[ cells, cell ], { 2, 3 } ]
        ],
        { {
            Cell[ "Question 1", "ChatInput" ],
            Cell[ "Message"   , "Message"   , GeneratedCell -> True, CellAutoOverwrite -> True ],
            Cell[ "Print"     , "Print"     , GeneratedCell -> True, CellAutoOverwrite -> True ],
            Cell[ "Answer 1"  , "ChatOutput", GeneratedCell -> True, CellAutoOverwrite -> True ],
            Cell[ "Question 2", "ChatInput" ],
            Cell[ "Message"   , "Message"   , GeneratedCell -> True, CellAutoOverwrite -> True ],
            Cell[ "Question 3", "ChatInput" ],
            Cell[ "Answer 3"  , "ChatOutput", GeneratedCell -> True, CellAutoOverwrite -> True ],
            Cell[ "Message"   , "Message"   , GeneratedCell -> True, CellAutoOverwrite -> True ],
            Cell[ "Feedback"  , "AssistantOutput", GeneratedCell -> True, CellAutoOverwrite -> True ]
        } }
    ],
    { { { 1 }, 4 }, { { 1, 2, 3, 4, 5 }, None }, { { 1, 2, 3, 4, 5, 6, 7 }, 8 } },
    SameTest -> MatchQ,
    TestID   -> "PreviousPage-Other-Generated-Cells-GH#2161"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*StopChat*)

(* Runs StopChat on an output cell with the front end stubbed out, where `settings` are the settings of its request (None
   if they aren't available), `pageData` is its "PageData" tagging rule, and the response so far is "Partial response".
   The cell itself only has the settings that an active cell has, and inherits the default settings. Returns the
   TaggingRules of the final cell that StopChat writes: *)
VerificationTest[
    stopChatTaggingRules[ settings_, pageData_: Inherited ] := Module[ { written, result },
        written = Internal`Bag[ ];
        Block[
            {
                FinishDynamic                                             = Null &,
                Wolfram`Chatbook`$AutomaticAssistance                     = False,
                Wolfram`Chatbook`$WorkspaceChat                           = False,
                Wolfram`Chatbook`$SidebarChat                             = False,
                Wolfram`Chatbook`Common`$cloudNotebooks                   = False,
                Wolfram`Chatbook`Common`$lastTask                         = None,
                Wolfram`Chatbook`Common`parentCell                        = None &,
                Wolfram`Chatbook`Common`cellOpenQ                         = True &,
                Wolfram`Chatbook`Common`setCurrentValue                   = Null &,
                Wolfram`Chatbook`Common`usingFrontEnd                     = Function[ eval, eval, HoldFirst ],
                Wolfram`Chatbook`Actions`Private`ensureChatOutputCell     = # &,
                Wolfram`Chatbook`Common`chatOutputCellQ                   = MatchQ[ CellObject[ "TestOutputCell" ] ],
                Wolfram`Chatbook`SendChat`Private`waitForLastChatOutput   = Null &,
                (* StopChat sets these while it writes the final cell: *)
                Wolfram`Chatbook`$ChatHandlerData = <| |>,
                Wolfram`Chatbook`Common`$lastChatString,
                Wolfram`Chatbook`SendChat`Private`$lastChatOutput,
                Wolfram`Chatbook`SendChat`Private`$lastOpen,
                Wolfram`Chatbook`SendChat`Private`$reformattedCell,
                CurrentValue = Replace[
                    { ## },
                    { { _, { TaggingRules, "PageData" } } :> pageData, _ :> Inherited }
                ] &,
                Wolfram`Chatbook`Common`$chatOutputSettings = If[ AssociationQ @ settings,
                    <| "test-container" -> <| settings, "AutoFormat" -> $stopChatAutoFormat |> |>,
                    <| |>
                ],
                Wolfram`Chatbook`Common`currentChatSettings = <|
                    Wolfram`Chatbook`Common`$defaultChatSettings,
                    "AutoFormat" -> $stopChatAutoFormat,
                    "Container"  -> <| "FullContent" -> $stopChatContent, "UUID" -> "test-container" |>,
                    "Task"       -> None
                |> &,
                Wolfram`Chatbook`Common`applyProcessingFunction = Function[
                    If[ #2 === "WriteChatOutputCell", Internal`StuffBag[ written, #3 ] ]
                ]
            },
            result = Wolfram`Chatbook`ChatbookAction[ "StopChat", CellObject[ "TestOutputCell" ] ];
            $stopChatWrittenCells = Internal`BagPart[ written, All ];
            If[ FailureQ @ result,
                result,
                Replace[
                    $stopChatWrittenCells,
                    HoldComplete[ _, Cell[ __, TaggingRules -> rules_, ___ ], _ ] :> rules,
                    { 1 }
                ]
            ]
        ]
    ];
    $stopChatAutoFormat = False;
    $stopChatContent = "Partial response";
    (* The sorted TaggingRules keys of each final cell: *)
    stopChatTaggingRuleKeys[ args__ ] :=
        Replace[ stopChatTaggingRules @ args, rules: { ___Association } :> Map[ Sort @* Keys, rules ] ];
    $stopChatData = <| "Messages" -> { <| "Role" -> "User", "Content" -> "Hello" |> } |>;
    $stopChatPageData = <|
        "Pages"       -> <| 1 -> BaseEncode @ BinarySerialize @ TextData @ "Previous response" |>,
        "PageCount"   -> 1,
        "CurrentPage" -> 1
    |>,
    _Association,
    SameTest -> MatchQ,
    TestID   -> "StopChat-ChatOutputData-Definitions"
]

VerificationTest[
    stopChatTaggingRuleKeys @ <| Wolfram`Chatbook`Common`$defaultChatSettings, "Data" -> $stopChatData |>,
    { { "CellToStringData", "ChatDataID", "LLMEvaluator" } },
    SameTest -> SameQ,
    TestID   -> "StopChat-ChatOutputData"
]

(* The chat data ends with the response so far: *)
VerificationTest[
    Replace[
        stopChatTaggingRules @ <| Wolfram`Chatbook`Common`$defaultChatSettings, "Data" -> $stopChatData |>,
        rules: { ___Association } :> Map[
            Wolfram`Chatbook`Common`getChatData[ CellObject[ "TestOutputCell" ], #[ "ChatDataID" ] ][ "Data", "Messages" ] &,
            rules
        ]
    ],
    {
        {
            <| "Role" -> "User"     , "Content" -> "Hello"            |>,
            <| "Role" -> "Assistant", "Content" -> "Partial response" |>
        }
    },
    SameTest -> SameQ,
    TestID   -> "StopChat-ChatOutputData-Messages"
]

(* The final cell also has the records of the chat that are kept with its messages: *)
VerificationTest[
    stopChatTaggingRules @ <|
        Wolfram`Chatbook`Common`$defaultChatSettings,
        "Data" -> <| $stopChatData, "PromptCacheID" -> "test-id", "Compaction" -> <| "Summary" -> "S", "After" -> "abc" |> |>
    |>,
    { KeyValuePattern @ { "PromptCacheID" -> "test-id", "Compaction" -> <| "Summary" -> "S", "After" -> "abc" |> } },
    SameTest -> MatchQ,
    TestID   -> "StopChat-ChatOutputData-Records-GH#2138"
]

(* The settings aren't available if another chat's request has replaced them. There's no chat data for the final cell
   then: *)
VerificationTest[
    stopChatTaggingRuleKeys @ None,
    { { "CellToStringData", "LLMEvaluator" } },
    SameTest -> SameQ,
    TestID   -> "StopChat-ChatOutputData-Not-Written-GH#1709"
]

(* The same goes for a regenerated chat, which still gets its new page: *)
VerificationTest[
    stopChatTaggingRuleKeys[ None, $stopChatPageData ],
    { { "CellToStringData", "LLMEvaluator", "PageData" } },
    SameTest -> SameQ,
    TestID   -> "StopChat-ChatOutputData-Not-Written-Paged-GH#1709"
]

(* A tool call that was stopped before it has a result doesn't show that it's still in progress: *)
VerificationTest[
    Block[
        {
            $stopChatAutoFormat = True,
            $stopChatContent = "Before\n\nTOOLCALL: web_fetcher\n{\"url\":\"https://example.com\"}\nENDARGUMENTS\nENDTOOLCALL"
        },
        stopChatTaggingRules @ Wolfram`Chatbook`Common`$defaultChatSettings;
        {
            FreeQ[ $stopChatWrittenCells, TemplateBox[ { __, "Cancelled", _ }, "ChatToolCall", ___ ] ],
            FreeQ[ $stopChatWrittenCells, TemplateBox[ _, "ChatToolCallPending", ___ ] ],
            FreeQ[ $stopChatWrittenCells, "ChatbookActiveToolProgress" ]
        }
    ],
    { False, True, True },
    SameTest -> SameQ,
    TestID   -> "StopChat-Tool-Call-Cancelled-GH#575"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*initializeChatSubmit*)

(* Loading what the first request needs must not send anything: *)
VerificationTest[
    Module[ { requests = 0 },
        Block[ { URLSubmit = (requests++; None) &, ServiceSubmit = (requests++; None) &, URLRead = (requests++; None) & },
            {
                Wolfram`Chatbook`Common`initializeChatSubmit @ <|
                    "Model"         -> <| "Service" -> "OpenAI", "Name" -> "gpt-4o" |>,
                    "RequestMethod" -> "ChatCompletions"
                |>,
                Wolfram`Chatbook`Common`initializeChatSubmit @ Missing[ "NotAuthenticated" ],
                requests
            }
        ]
    ],
    { Null, Null, 0 },
    TestID -> "InitializeChatSubmit"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*toolRequestParser*)

(* A turn that ends with an answer after a long tool result has no tool call, and is answered without a
   RegularExpression::maxrec message. A call at the end is still found after a long result: *)
VerificationTest[
    Module[ { result, call },
        result = StringRiffle[ Table[ "- line " <> ToString @ i <> " of a long tool result, with `code`.", { i, 1000 } ], "\n" ];
        call   = "TOOLCALL: read_file\n{\"path\": \"a.md\"}\nENDARGUMENTS\nENDTOOLCALL\nRESULT\n" <> result <> "\nENDRESULT\n";
        {
            Wolfram`Chatbook`Common`toolRequestParser[ call <> "The file says what to do." ],
            Wolfram`Chatbook`Common`toolRequestParser[ call <> "TOOLCALL: write_cells\n{\"cells\": \"x\"}\nENDARGUMENTS\n" ]
        }
    ],
    { None, { { _Integer, _Integer }, HoldPattern @ LLMToolRequest[ KeyValuePattern[ "Name" -> "write_cells" ] ] } },
    SameTest -> MatchQ,
    TestID   -> "ToolRequestParser-LongResultWithoutCall"
]

(* The position is that of the last call, also when the same call was made before. It leaves out whitespace after the
   call, except with the "Simple" tool method, where that is part of the call: *)
VerificationTest[
    Module[ { json, simple, content, position },
        json   = "TOOLCALL: read_file\n{\"path\": \"a.md\"}\nENDARGUMENTS";
        simple = "/wl\n1 + 1\n";
        {
            content  = json <> "\nENDTOOLCALL\nRESULT\nx\nENDRESULT\n\n" <> json <> " \n\n";
            position = First @ Wolfram`Chatbook`Common`toolRequestParser @ content;
            { position, StringTake[ content, position ] === json },
            content  = simple <> "/exec\nRESULT\n2\nENDRESULT\n\n" <> simple;
            position = First @ Wolfram`Chatbook`Common`simpleToolRequestParser @ content;
            { position, StringTake[ content, position ] === simple }
        }
    ],
    { { { 83, 131 }, True }, { { 37, 46 }, True } },
    SameTest -> SameQ,
    TestID   -> "ToolRequestParser-CallPosition"
]

(* Parsing a call with long arguments, such as the contents of a file, takes time in proportion to its length. Each of
   these took about 3 s when the position was found with StringPosition: *)
VerificationTest[
    Module[ { code },
        code = StringRepeat[ "Table[ f @ i, { i, 10 } ]; ", 4000 ];
        Wolfram`Chatbook`Common`simpleToolRequestParser[ "/wl\n1 + 1" ]; (* Looks up the tools *)
        {
            First @ AbsoluteTiming @ Wolfram`Chatbook`Common`toolRequestParser[
                "TOOLCALL: write_file\n{\"content\": \"" <> code <> "\"}\nENDARGUMENTS\n"
            ],
            First @ AbsoluteTiming @ Wolfram`Chatbook`Common`simpleToolRequestParser[ "/wl\n" <> code ]
        }
    ],
    { _? (LessThan[ 1 ]), _? (LessThan[ 1 ]) },
    SameTest -> MatchQ,
    TestID   -> "ToolRequestParser-LongArguments"
]

(* :!CodeAnalysis::EndBlock:: *)
