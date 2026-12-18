(* ::Section::Closed:: *)
(*Package Header*)
BeginPackage[ "Wolfram`Chatbook`SendChat`" ];
Begin[ "`Private`" ];

(* :!CodeAnalysis::BeginBlock:: *)

Needs[ "Wolfram`Chatbook`"          ];
Needs[ "Wolfram`Chatbook`Actions`"  ];
Needs[ "Wolfram`Chatbook`Common`"   ];
Needs[ "Wolfram`Chatbook`Personas`" ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Configuration*)
$headlessChat             := ! TrueQ @ $ChatNotebookEvaluation;
$resizeDingbats            = True;
$defaultHandlerKeys        = { "Body", "BodyChunk", "BodyChunkProcessed", "StatusCode", "TaskStatus", "EventName" };
$chatSubmitDroppedHandlers = { "ChatPost", "ChatPre", "Resolved" };

(* Images that one tool result attaches in a multimodal chat. Its other image links are text only: *)
$maxToolResponseImages = 5;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Severity Tag String Patterns*)
$$whitespace  = Longest[ WhitespaceCharacter... ];
$$severityTag = "ERROR"|"WARNING"|"INFO";
$$tagPrefix   = StartOfString~~$$whitespace~~"["~~$$whitespace~~$$severityTag~~$$whitespace~~"]"~~$$whitespace;
$maxTagLength = Max[ StringLength /@ (List @@ $$severityTag) ] + 2;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Initialization*)
$buffer = "";

(* State for emulated stop tokens (used when the model does not support server-side stop tokens): *)
$emulatedStopBuffer        = "";
$emulatedStopTriggered     = False;
$lastEmulatedStopDiscarded = None;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*AgentEvaluate*)
AgentEvaluate // beginDefinition;
AgentEvaluate // Options = { "LLMEvaluator" -> "AgentOne" };

AgentEvaluate[ messages_, opts: OptionsPattern[ ] ] :=
    catchMine @ chatEvaluateHeadless[ messages, optionsAssociation[ AgentEvaluate, opts ] ];

AgentEvaluate[ messages_, persona_String, opts: OptionsPattern[ ] ] :=
    catchMine @ AgentEvaluate[ messages, <| "LLMEvaluator" -> persona |>, opts ];

AgentEvaluate[ messages_, settings_Association, opts: OptionsPattern[ ] ] :=
    catchMine @ chatEvaluateHeadless[ messages, <| optionsAssociation[ AgentEvaluate, opts ], settings |> ];

AgentEvaluate // endExportedDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*chatEvaluateHeadless*)
chatEvaluateHeadless // beginDefinition;

chatEvaluateHeadless[ messages0_, settings_? AssociationQ ] := Enclose[
    Which[
        ! allowExternalLLMConnectivityQ[ ], throwFailure[ "ExternalLLMConnectivityDisabled" ],
        ! allowInternetQ[ ], throwFailure[ "InternetDisabled" ]
    ];
    Block[ { $headlessChat = True },
        ChatEvaluationBlock[
            Module[ { messages, as, container },
                messages = ConfirmMatch[ ensureChatMessages @ messages0, $$chatMessages, "Messages" ];
                as = ConfirmBy[ sendChatHeadless @ messages, AssociationQ, "SendChatHeadless" ];
                catchAlways @ waitForLastTask @ $CurrentChatSettings;
                showChatEdits[ ];
                container = ConfirmBy[ as[ "Container" ], AssociationQ, "Container" ];
                StringTrim @ ConfirmBy[ container[ "FullContent" ], StringQ, "ResultString" ]
            ],
            settings
        ]
    ],
    throwInternalFailure
];

chatEvaluateHeadless // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*sendChatHeadless*)
sendChatHeadless // beginDefinition;

sendChatHeadless[ messages_ ] :=
    sendChatHeadless[ messages, $CurrentChatSettings ];

sendChatHeadless[ messages0_, settings0_ ] := Enclose[
    Module[ { settings, container, cellObject, messages, data, persona, task },
        settings = ConfirmBy[ resolveAutoSettings @ settings0, AssociationQ, "ResolveSettings" ];

        $finishReason = None;
        $multimodalMessages = TrueQ @ settings[ "Multimodal" ];

        ConfirmBy[ initializeProgressContainer @ container, AssociationQ, "InitializeProgress" ];
        Quiet @ TaskRemove @ $lastTask;
        cellObject = None;

        { messages, data } = Reap[
            ConfirmMatch[
                LogChatTiming @ AugmentChatMessages[ messages0, settings ],
                { __Association },
                "ConstructMessages"
            ],
            $chatDataTag
        ];

        data = ConfirmBy[ Association @ Flatten @ data, AssociationQ, "Data" ];

        If[ data[ "RawOutput" ],
            persona = ConfirmBy[ GetCachedPersonaData[ "RawModel" ], AssociationQ, "NonePersona" ];
            If[ AssociationQ @ settings[ "LLMEvaluator" ],
                settings[ "LLMEvaluator" ] = Association[ settings[ "LLMEvaluator" ], persona ],
                settings = Association[ settings, persona ]
            ];
            $currentChatSettings = settings;
        ];

        AppendTo[ settings, "Data" -> data ];
        $debugLog = Internal`Bag[ ];

        applyHandlerFunction[
            settings,
            "ChatPre",
            <|
                "EvaluationCell" -> None,
                "Messages"       -> messages,
                "CellObject"     -> cellObject,
                "Container"      :> container
            |>
        ];

        task = $lastTask = chatSubmit[
            container,
            prepareMessagesForLLM[ settings, messages ],
            cellObject,
            settings
        ];

        addHandlerArguments[ "Task" -> task ];

        If[ FailureQ @ task, throwFailureToChatOutput @ task ];

        <|
            "TaskObject" -> task,
            "Container"  :> container
        |>
    ],
    throwInternalFailure
];

sendChatHeadless // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*SendChat*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*sendChat*)
sendChat // beginDefinition;

sendChat[ evalCell_CellObject, nbo_NotebookObject, appContainer_, settings0_ ] /; $useLLMServices := catchTopAs[ ChatbookAction ] @ Enclose[
    catchChatStopped @ Module[ { settings, cells0, cells, target, messages, data, deferData, persona, cellTags, cellExpr, cellObj, container, task },

        resolveInlineReferences @ evalCell;

        settings = ConfirmBy[ resolveAutoSettings @ settings0, AssociationQ, "ResolveSettings" ];
        cells0 = ConfirmMatch[ selectChatCells[ settings, evalCell, nbo, appContainer ], { __CellObject }, "SelectChatCells" ];

        { cells, target } = ConfirmMatch[
            chatHistoryCellsAndTarget @ cells0 // LogChatTiming[ "ChatHistoryCellsAndTarget" ],
            { { __CellObject }, _CellObject | None },
            "HistoryAndTarget"
        ];

        $finishReason = None;
        $multimodalMessages = TrueQ @ settings[ "Multimodal" ];
        $chatIndicatorSymbol = chatIndicatorSymbol @ settings;

        If[ TrueQ @ settings[ "EnableChatGroupSettings" ],
            AppendTo[ settings, "ChatGroupSettings" -> getChatGroupSettings @ evalCell ];
            $currentChatSettings = settings;
        ];

        ConfirmBy[ initializeProgressContainer @ container, AssociationQ, "InitializeProgress" ];

        $reformattedCell = None;
        cellTags = CurrentValue[ evalCell, CellTags ];
        cellExpr = activeAIAssistantCell[
            container,
            Association[ settings, "Container" :> container, "CellObject" :> cellObj, "Task" :> task ],
            cellTags
        ];

        Quiet[
            TaskRemove @ $lastTask;
            NotebookDelete @ $lastCellObject;
        ];

        throwIfChatStopped[ ];

        (* The output cell will refer to the container, so it has to outlive this evaluation (unless the chat was stopped
           before creating the cell): *)
        ClearAttributes[ container, Temporary ];

        cellObj = ConfirmMatch[
            createNewChatOutput[ settings, target, cellExpr ],
            _CellObject,
            "CreateOutput"
        ] // LogChatTiming[ "CreateChatOutput" ];

        (* StopChat stops the output cell (removing it or restoring its previous page) once it's in $lastCellObject, so
           it only needs to be stopped here if the chat was stopped before that. PreemptProtect keeps StopChat from
           running between the assignment and the check: *)
        If[ PreemptProtect[ $lastCellObject = cellObj; chatStopRequestedQ[ ] ],
            StopChat @ cellObj;
            throwIfChatStopped[ ]
        ];

        If[ ! Or[ TrueQ @ $WorkspaceChat, TrueQ @ $SidebarChat ],
            SelectionMove[ cellObj, After, Cell ] (* mimic the selection behavior of standard cell evaluations *)
        ];

        (* Fail before building the messages, since the request would be blocked anyway: *)
        If[ ! llmRequestsAllowedQ[ ], throwFailureToChatOutput @ llmRequestsBlockedFailure[ ] ];

        If[ ! settings[ "IncludeHistory" ], cells = { evalCell } ];

        { messages, data } = Reap[
            ConfirmMatch[
                constructMessages[ settings, cells ] // LogChatTiming[ "ConstructMessages" ],
                { __Association },
                "ConstructMessages"
            ],
            $chatDataTag
        ] // withApproximateProgress[ "CreatingMessages", 0.3 ];

        (* For example, stopped while waiting for the documentation search. StopChat has stopped the output cell: *)
        throwIfChatStopped[ ];

        data = ConfirmBy[ Association @ Flatten @ data, AssociationQ, "Data" ];

        If[ data[ "RawOutput" ],
            persona = ConfirmBy[ GetCachedPersonaData[ "RawModel" ], AssociationQ, "NonePersona" ];
            If[ AssociationQ @ settings[ "LLMEvaluator" ],
                settings[ "LLMEvaluator" ] = Association[ settings[ "LLMEvaluator" ], persona ],
                settings = Association[ settings, persona ]
            ];
            $currentChatSettings = settings;
        ];

        AppendTo[ settings, "Data" -> data ];

        (* A synchronous submit can process the entire response before returning, which may need the data from the
           output cell (e.g. StopChat), so writing it is only deferred until after submitting for async requests: *)
        deferData = asyncChatSubmitQ @ settings;
        If[ ! deferData, writeChatOutputData[ cellObj, data ] ];

        $resultCellCache = <| |>;
        $staticCodeBlockCache = <| |>;
        $debugLog = Internal`Bag[ ];

        (* If[ settings[ "SetCellDingbat" ] && ! TrueQ @ $cloudNotebooks && chatInputCellQ @ evalCell,
            SetOptions[
                evalCell,
                CellDingbat -> ReplaceAll[
                    CurrentValue[ evalCell, CellDingbat ],
                    TemplateBox[ { }, "ChatInputActiveCellDingbat" ] -> TemplateBox[ { }, "ChatInputCellDingbat" ]
                ]
            ] // LogChatTiming[ "SetCellDingbat" ]
        ]; *)

        applyHandlerFunction[
            settings,
            "ChatPre",
            <|
                "EvaluationCell" -> evalCell,
                "Messages"       -> messages,
                "CellObject"     -> cellObj,
                "Container"      :> container
            |>
        ];

        throwIfChatStopped[ ];

        task = $lastTask = chatSubmit[
            container,
            prepareMessagesForLLM[ settings, messages ],
            cellObj,
            settings
        ] // withApproximateProgress[ "SendingChat", 0.4 ];

        throwIfChatStopped @ task;

        addHandlerArguments[ "Task" -> task ];

        (* Nothing needs the data until the response arrives, so this keeps the front end write off the TTFT path: *)
        If[ deferData, writeChatOutputData[ cellObj, data ] ];
        CurrentChatSettings[ cellObj, "CellObject" ] = cellObj;
        CurrentChatSettings[ cellObj, "Task"       ] = task;

        If[ FailureQ @ task, throwTop @ writeErrorCell[ cellObj, task ] ];
        setProgressDisplay[ "WaitingForResponse", 1.0 ];

        If[ task === $Canceled, throwTop @ StopChat @ cellObj ];

        task
    ],
    throwInternalFailure
];


(* TODO: this definition is obsolete once LLMServices is widely available: *)
sendChat[ evalCell_CellObject, nbo_NotebookObject, appContainer_, settings0_ ] := catchTopAs[ ChatbookAction ] @ Enclose[
    Module[
        {
            settings, cells0, cells, target, id, key, messages, req, data, persona,
            cellTags, cell, cellObject, container, task
        },

        resolveInlineReferences @ evalCell;

        settings = ConfirmBy[ resolveAutoSettings @ settings0, AssociationQ, "ResolveSettings" ];
        cells0 = ConfirmMatch[ selectChatCells[ settings, evalCell, nbo, appContainer ], { __CellObject }, "SelectChatCells" ];

        { cells, target } = ConfirmMatch[
            chatHistoryCellsAndTarget @ cells0,
            { { __CellObject }, _CellObject | None },
            "HistoryAndTarget"
        ];

        $finishReason = None;
        $multimodalMessages = TrueQ @ settings[ "Multimodal" ];
        $chatIndicatorSymbol = chatIndicatorSymbol @ settings;

        If[ TrueQ @ settings[ "EnableChatGroupSettings" ],
            AppendTo[ settings, "ChatGroupSettings" -> getChatGroupSettings @ evalCell ];
            $currentChatSettings = settings;
        ];

        id  = Lookup[ settings, "ID" ];
        key = toAPIKey[ Automatic, id ];

        If[ ! settings[ "IncludeHistory" ], cells = { evalCell } ];

        If[ ! StringQ @ key, throwFailure[ "NoAPIKey" ] ];

        settings[ "OpenAIKey" ] = key;

        { req, data } = Reap[
            ConfirmMatch[
                makeHTTPRequest[ settings, messages = constructMessages[ settings, cells ] ],
                _HTTPRequest,
                "MakeHTTPRequest"
            ],
            $chatDataTag
        ];

        data = ConfirmBy[ Association @ Flatten @ data, AssociationQ, "Data" ];

        If[ data[ "RawOutput" ],
            persona = ConfirmBy[ GetCachedPersonaData[ "RawModel" ], AssociationQ, "NonePersona" ];
            If[ AssociationQ @ settings[ "LLMEvaluator" ],
                settings[ "LLMEvaluator" ] = Association[ settings[ "LLMEvaluator" ], persona ],
                settings = Association[ settings, persona ]
            ];
            $currentChatSettings = settings;
        ];

        AppendTo[ settings, "Data" -> data ];

        container = <|
            "DynamicContent" -> ProgressIndicator[ Appearance -> "Percolate" ],
            "FullContent"    -> ProgressIndicator[ Appearance -> "Percolate" ],
            "UUID"           -> createUUID[ ]
        |>;

        $reformattedCell = None;
        cellTags = CurrentValue[ evalCell, CellTags ];
        cell = activeAIAssistantCell[
            container,
            Association[
                settings,
                "Data"       -> frontEndChatData @ data,
                "Container"  :> container,
                "CellObject" :> cellObject,
                "Task"       :> task
            ],
            cellTags
        ];

        Quiet[
            TaskRemove @ $lastTask;
            NotebookDelete @ $lastCellObject;
        ];

        $resultCellCache = <| |>;
        $staticCodeBlockCache = <| |>;
        $debugLog = Internal`Bag[ ];

        If[ settings[ "SetCellDingbat" ] && ! TrueQ @ $cloudNotebooks && chatInputCellQ @ evalCell,
            SetOptions[
                evalCell,
                CellDingbat -> ReplaceAll[
                    CurrentValue[ evalCell, CellDingbat ],
                    TemplateBox[ { }, "ChatInputActiveCellDingbat" ] -> TemplateBox[ { }, "ChatInputCellDingbat" ]
                ]
            ]
        ];

        cellObject = $lastCellObject = ConfirmMatch[
            createNewChatOutput[ settings, target, cell ],
            _CellObject,
            "CreateOutput"
        ];

        applyHandlerFunction[
            settings,
            "ChatPre",
            <|
                "EvaluationCell" -> evalCell,
                "Messages"       -> messages,
                "CellObject"     -> cellObject,
                "Container"      :> container
            |>
        ];

        task = $lastTask = chatSubmit[ container, req, cellObject, settings ];

        addHandlerArguments[ "Task" -> task ];

        setCurrentValue[ cellObject, { TaggingRules, "ChatNotebookSettings", "CellObject" }, cellObject ];
        setCurrentValue[ cellObject, { TaggingRules, "ChatNotebookSettings", "Task"       }, task ];

        If[ FailureQ @ task, throwTop @ writeErrorCell[ cellObject, task ] ];

        If[ task === $Canceled, StopChat @ cellObject ];

        task
    ],
    throwInternalFailure
];

sendChat // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*asyncChatSubmitQ*)
asyncChatSubmitQ // beginDefinition;

(* True if chatSubmit only starts the request, so the response is processed later by the task's handler functions: *)
asyncChatSubmitQ[ settings_Association ] := And[
    ! TrueQ @ settings[ "ForceSynchronous" ],
    MatchQ[ settings[ "ProcessingFunctions", "ChatSubmit" ], $$unspecified ]
];

asyncChatSubmitQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*catchChatStopped*)
(* If the chat is stopped while it's evaluating (see chatStopRequestedQ), sendChat and toolEvaluation end without
   submitting another request, the same way as a chat that's stopped before its response starts: *)
catchChatStopped // beginDefinition;
catchChatStopped // Attributes = { HoldFirst };
catchChatStopped[ eval_ ] := Catch[ eval, $chatStoppedTag ];
catchChatStopped // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*throwIfChatStopped*)
throwIfChatStopped // beginDefinition;
throwIfChatStopped[ ] := If[ chatStopRequestedQ[ ], Throw[ Null, $chatStoppedTag ] ];

(* StopChat can't remove the task if it runs before the task is in $lastTask. The task can also be a failure, which
   waitForLastTask doesn't handle, so the chat ends with no task: *)
throwIfChatStopped[ task_ ] := If[ chatStopRequestedQ[ ], removeTask @ task; $lastTask = None; throwIfChatStopped[ ] ];
throwIfChatStopped // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*writeChatOutputData*)
writeChatOutputData // beginDefinition;

(* Cloud notebooks do not use the "Data" property so we skip storing it: *)
writeChatOutputData[ cell_CellObject, data_Association ] /; $cloudNotebooks := Null;

writeChatOutputData[ cell_CellObject, data_Association ] :=
    LogChatTiming[ CurrentChatSettings[ cell, "Data" ] = frontEndChatData @ data, "WriteChatOutputData" ];

writeChatOutputData // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*frontEndChatData*)
frontEndChatData // beginDefinition;

(* The messages keep their images for the requests that follow tool calls, but the output cell doesn't need them: *)
frontEndChatData[ data: KeyValuePattern[ "Messages" -> messages_List ] ] :=
    <| data, "Messages" -> revertMultimodalContent @ messages |>;

frontEndChatData[ data_Association ] := data;

frontEndChatData // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*makeHTTPRequest*)
makeHTTPRequest // beginDefinition;

makeHTTPRequest[ settings_Association? AssociationQ, messages: { __Association } ] :=
    Enclose @ Module[
        { key, stream, model, tokens, temperature, topP, freqPenalty, presPenalty, data, body, apiCompletionURL },

        key              = ConfirmBy[ Lookup[ settings, "OpenAIKey" ], StringQ ];
        stream           = True;
        apiCompletionURL = ConfirmBy[ Lookup[ settings, "OpenAIAPICompletionURL" ], StringQ ];

        (* model parameters *)
        model       = Lookup[ settings, "Model"           , $DefaultModel ];
        tokens      = Lookup[ settings, "MaxTokens"       , Automatic     ];
        temperature = Lookup[ settings, "Temperature"     , 0.7           ];
        topP        = Lookup[ settings, "TopP"            , 1             ];
        freqPenalty = Lookup[ settings, "FrequencyPenalty", 0.1           ];
        presPenalty = Lookup[ settings, "PresencePenalty" , 0.1           ];

        data = DeleteCases[
            <|
                "messages"          -> prepareMessagesForHTTPRequest[ settings, messages ],
                "temperature"       -> temperature,
                "max_tokens"        -> tokens,
                "top_p"             -> topP,
                "frequency_penalty" -> freqPenalty,
                "presence_penalty"  -> presPenalty,
                "model"             -> toModelName @ model,
                "stream"            -> stream,
                "stop"              -> makeStopTokens @ settings
            |>,
            Automatic|_Missing
        ];

        body = ConfirmBy[ Developer`WriteRawJSONString[ data, "Compact" -> True ], StringQ ];

        $lastHTTPParameters = data;
        $lastRequest = HTTPRequest[
            apiCompletionURL,
            <|
                "Headers" -> <|
                    "Content-Type"  -> "application/json",
                    "Authorization" -> "Bearer "<>key
                |>,
                "Body"   -> body,
                "Method" -> "POST"
            |>
        ]
    ];

makeHTTPRequest // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*prepareMessagesForLLM*)
prepareMessagesForLLM // beginDefinition;

prepareMessagesForLLM[ settings_, messages0_ ] := Enclose[
    Module[ { messages, cleanAdded, newRoles, replaced, split, noToolText, stringResults, noSources, cleanBase, reasoning },

        (* The time of each work group is only for restoring saved chats (see addWorkDurations): *)
        messages      = ConfirmMatch[
            prepareMessagesForLLM0[ settings, KeyDrop[ "WorkDurations" ] /@ messages0 ],
            { ___Association },
            "Messages"
        ];
        cleanAdded    = ConfirmMatch[ removeAddedPromptTags @ messages, { ___Association }, "CleanAdded" ];
        newRoles      = ConfirmMatch[ rewriteMessageRoles[ settings, cleanAdded ], { ___Association }, "NewRoles" ];
        replaced      = ConfirmMatch[ replaceUnicodeCharacters[ settings, newRoles ], { ___Association }, "Replaced" ];
        split         = ConfirmMatch[ splitToolResponses[ settings, replaced ], { ___Association }, "Split" ];
        stringResults = ConfirmMatch[ makeStringResults[ settings, split ], { ___Association }, "StringResults" ];
        noToolText    = ConfirmMatch[ dropToolResponseText[ settings, stringResults ], { ___Association }, "NoToolText" ];
        noSources     = ConfirmMatch[ removeSources @ noToolText, { ___Association }, "NoSources" ];
        cleanBase     = ConfirmMatch[ removeBasePromptTags @ noSources, { ___Association }, "CleanBase" ];
        reasoning     = ConfirmMatch[ convertReasoningMessages[ settings, cleanBase ], { ___Association }, "Reasoning" ];

        addHandlerArguments[ "SubmittedMessages" -> reasoning ];

        reasoning
    ],
    throwInternalFailure
];

prepareMessagesForLLM // endDefinition;


prepareMessagesForLLM0 // beginDefinition;

prepareMessagesForLLM0[ settings: KeyValuePattern[ "ToolMethod" -> "Service" ], messages: { ___Association } ] :=
    contentFlatten @ toCustomToolCalls[ settings, rewriteServiceToolCalls[ settings, messages ] ];

prepareMessagesForLLM0[ settings_, messages: { ___Association } ] :=
    contentFlatten[
        normalizeToolCallWhitespace /@ KeyDrop[ { "ToolRequests", "ToolResponses" } ] /@ ReplaceAll[
            messages,
            s_String :> RuleCondition @ StringTrim @ StringReplace[
                s,
                "\nENDRESULT(" ~~ (LetterCharacter|DigitCharacter).. ~~ ")\n" :>
                    "\nENDRESULT\n"
            ]
        ]
    ];

prepareMessagesForLLM0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*normalizeToolCallWhitespace*)
(* With a text-based tool method, the next turn rebuilds an assistant message from its output cell, whose text has
   different whitespace around tool calls than the text sent during the turn. The formatter adds a space before the line
   break that precedes a tool call (joinAdjacentStrings0 in Formatting/Pipeline.wl) and keeps one of the two line breaks
   after a tool result, while the request after a tool call trims the line break that the ENDTOOLCALL stop token leaves
   before the end token. The whitespace is normalized the same way in both, so that the text sent during a turn stays a
   prefix of the next turn's (GH#1976): *)
normalizeToolCallWhitespace // beginDefinition;

normalizeToolCallWhitespace[ message: KeyValuePattern[ "Role" -> "Assistant" ] ] :=
    MapAt[
        ReplaceAll[ s_String :> RuleCondition @ StringReplace[ s, $toolCallWhitespaceRules ] ],
        message,
        Key[ "Content" ]
    ];

normalizeToolCallWhitespace[ message_Association ] := message;

normalizeToolCallWhitespace // endDefinition;


$toolCallWhitespaceRules = {
    (* One line break after a tool result, keeping the indentation of the line that follows: *)
    "\nENDRESULT" ~~ ((" "|"\t")... ~~ "\n").. :> "\nENDRESULT\n",
    (* One line break before a line that starts or ends a tool call (TOOLCALL:, ENDTOOLCALL, or a Simple command such
       as /wl or /exec): *)
    WhitespaceCharacter... ~~ "\n" ~~
        line: ("TOOLCALL:" | "ENDTOOLCALL" | ("/" ~~ (WordCharacter|"_").. ~~ (" "|"\t")... ~~ "\n")) :>
            "\n" <> line
};

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*removeBasePromptTags*)
removeBasePromptTags // beginDefinition;

removeBasePromptTags[ messages_ ] := ReplaceAll[
    messages,
    s_String :> RuleCondition @ StringTrim @ StringReplace[
        s,
        Shortest[ "<base-prompt>"~~base___~~"</base-prompt>" ] :> base
    ]
];

removeBasePromptTags // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*removeSources*)
removeSources // beginDefinition;

removeSources[ messages_ ] := ReplaceAll[
    messages,
    s_String :> RuleCondition @ StringTrim @ StringDelete[ s, "<wolfram-sources>" ~~ ___ ~~ "</wolfram-sources>" ]
];

removeSources // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeStringResults*)
makeStringResults // beginDefinition;

makeStringResults[ _, messages_List ] := ReplaceAll[
    messages,
    HoldPattern @ LLMToolResponse[ as: KeyValuePattern[ "Output" -> KeyValuePattern[ "String" -> s_String ] ], a___ ] :>
        RuleCondition @ LLMToolResponse[ <| as, "Output" -> s |>, a ]
];

makeStringResults // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*splitToolResponses*)
splitToolResponses // beginDefinition;

splitToolResponses[ settings_Association, messages_ ] :=
    If[ TrueQ @ settings[ "SplitToolResponseMessages" ],
        (* Temporary workaround for bug 458548 *)
        Flatten[ splitToolResponse /@ messages ],
        messages
    ];

splitToolResponses // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*splitToolResponse*)
splitToolResponse // beginDefinition;

splitToolResponse[ msg: HoldPattern @ KeyValuePattern @ {
    "Role"         -> "Assistant",
    "Content"      -> content: Except[ "", _String ],
    "ToolRequests" -> { __LLMToolRequest }
} ] := { KeyDrop[ msg, "ToolRequests" ], <| msg, "Content" -> "" |> };

splitToolResponse[ msg_ ] := msg;

splitToolResponse // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*dropToolResponseText*)
(* LLMConnections sends both the tool responses and the content of a message to Anthropic, so the text of the newest tool
   result would be sent twice. The tool messages of earlier tool calls have no content (serviceToolMessageThread), so
   the text would also make the next request differ, and that request could not read this one from the prompt cache.
   Only text that is the same as the tool response's output is left out. Other content (e.g. images, or the text of a
   tool that doesn't give a string) is only sent here: *)
dropToolResponseText // beginDefinition;

dropToolResponseText[ settings_Association? anthropicServiceQ, messages_List ] := Replace[
    messages,
    message: KeyValuePattern @ {
        "ToolResponses" -> { HoldPattern @ LLMToolResponse[ KeyValuePattern[ "Output" -> output_String ], ___ ] },
        "Content"       -> content: Except[ "" ]
    } :> <|
        message,
        "Content" -> Replace[
            content,
            {
                s_String /; toolOutputTextQ[ s, output ] :> "",
                list_List :> DeleteCases[ list, s_String /; toolOutputTextQ[ s, output ] ]
            }
        ]
    |>,
    { 1 }
];

dropToolResponseText[ settings_, messages_ ] := messages;

dropToolResponseText // endDefinition;

(* The content was trimmed by constructMessages. StringTrim takes about 40 ns per character, so it's only used when the
   output is not the same already: *)
toolOutputTextQ // beginDefinition;
toolOutputTextQ[ text_String, output_String ] := text === output || text === StringTrim @ output;
toolOutputTextQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*replaceUnicodeCharacters*)
replaceUnicodeCharacters // beginDefinition;

replaceUnicodeCharacters[ settings_Association, messages_ ] :=
    If[ TrueQ @ settings[ "ReplaceUnicodeCharacters" ],
        replaceUnicodeCharacters @ messages,
        messages
    ];

replaceUnicodeCharacters[ data: _List|_Association ] :=
    data /. {
        string_String        :> RuleCondition @ replaceUnicodeCharacters @ string,
        tool_LLMTool         :> RuleCondition @ replaceUnicodeCharacters @ tool,
        req_LLMToolRequest   :> RuleCondition @ replaceUnicodeCharacters @ req,
        resp_LLMToolResponse :> RuleCondition @ replaceUnicodeCharacters @ resp
    };

replaceUnicodeCharacters[ content_String ] :=
    StringReplace[ content, "\[FreeformPrompt]" -> "\\"<>"[FreeformPrompt]" ];

(* Creating these objects takes a few milliseconds each, and this runs for every tool and every tool call of the chat
   before each request, so the ones that don't change are returned as they are: *)
replaceUnicodeCharacters[
    object: HoldPattern[ h: LLMTool|LLMToolRequest|LLMToolResponse ][ as0_Association, opts___ ]
] :=
    With[ { as = replaceUnicodeCharacters @ as0 }, If[ as === as0, object, h[ as, opts ] ] ];

replaceUnicodeCharacters // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*contentFlatten*)
contentFlatten // beginDefinition;
contentFlatten[ messages_List ] := contentFlatten /@ messages;
contentFlatten[ as: KeyValuePattern[ "Content" -> { s___String } ] ] := <| as, "Content" -> StringJoin @ s |>;
contentFlatten[ as_Association ] := as;
contentFlatten // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*rewriteServiceToolCalls*)
rewriteServiceToolCalls // beginDefinition;

(* customToolsQ is part of the cache key of every earlier tool call (toolStringSplit), so it's checked once here
   instead of for each call: *)
rewriteServiceToolCalls[ settings_, messages_List ] :=
    With[ { custom = customToolsQ @ settings },
        Flatten[ rewriteServiceToolCalls[ settings, custom, # ] & /@ messages ]
    ];

(* The message ends with the first call of the current batch. "ToolRequests" already has the entire batch.
   Earlier batches in the same turn have results, so they are split like any other assistant message: *)
rewriteServiceToolCalls[
    settings_,
    custom_,
    message: HoldPattern @ KeyValuePattern @ {
        "Content"      -> content_String,
        "ToolRequest"  -> True,
        "ToolRequests" -> { __LLMToolRequest }
    }
] := serviceToolMessageMerge @ Flatten @ {
    rewriteServiceToolCalls[
        settings,
        custom,
        <| KeyDrop[ message, { "ToolRequest", "ToolRequests" } ], "Content" -> removeLastToolCall @ content |>
    ],
    <| message, "Content" -> { } |>
};

(* Tool results end with "ENDRESULT(id)", where id is the request ID the tool call was sent with: *)
rewriteServiceToolCalls[
    settings_,
    custom_,
    message: KeyValuePattern @ { "Role" -> "Assistant", "Content" -> content_String }
] := restoreToolBatches[ settings, serviceToolMessageThread[
    message,
    Flatten @ StringSplit[
        content,
        StringExpression[
            Shortest[
                req: ("TOOLCALL: " ~~ __ ~~ "\nENDARGUMENTS") ~~ "\nENDTOOLCALL\nRESULT\n" ~~ result__ ~~ "\nENDRESULT"
            ],
            ("(" ~~ id: (LetterCharacter|DigitCharacter).. ~~ ")") | ""
        ] :> toolStringSplit[ settings, custom, req, result, id ]
    ]
] ];

rewriteServiceToolCalls[ settings_, custom_, message_Association ] :=
    message;

rewriteServiceToolCalls // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*restoreToolBatches*)
(* The notebook keeps each result next to its call. Remember which IDs came together so that subsequent requests
   have the same prefix as the first follow-up. After eviction, the calls still replay as individual pairs. *)
$toolCallBatches = <| |>;

restoreToolBatches // beginDefinition;

restoreToolBatches[ KeyValuePattern[ "RequestMethod" -> "Responses" ], messages_List ] /;
    Length @ messages >= 4 && $toolCallBatches =!= <| |> :=
        Flatten[ If[ toolBatchQ @ #, batchToolMessages @ #, # ] & /@ SplitBy[ messages, toolBatchID ] ];

restoreToolBatches[ _, messages_ ] := messages;

restoreToolBatches // endDefinition;

(* A call that stays text (its tool isn't available, see toolStringSplit) is merged into the message of the next call in
   its batch. batchToolMessages would drop that text, so a batch with text after its first message stays as pairs: *)
toolBatchQ // beginDefinition;
toolBatchQ[ run_List ] := StringQ @ toolBatchID @ First @ run && AllTrue[ Rest @ run, blankContentQ ];
toolBatchQ // endDefinition;

blankContentQ // beginDefinition;
blankContentQ[ KeyValuePattern[ "Content" -> content_ ] ] :=
    StringTrim @ StringJoin @ Cases[ Flatten @ { content }, _String ] === "";
blankContentQ[ _ ] := True;
blankContentQ // endDefinition;

toolBatchID // beginDefinition;
toolBatchID[ KeyValuePattern[ "ToolRequests" -> { req_ } ] ] :=
    Lookup[ $toolCallBatches, req[ "RequestID" ], None ];
toolBatchID[ KeyValuePattern[ "ToolResponses" -> { resp_ } ] ] :=
    Lookup[ $toolCallBatches, resp[ "Request" ][ "RequestID" ], None ];
toolBatchID[ _ ] := None;
toolBatchID // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*removeLastToolCall*)
removeLastToolCall // beginDefinition;

removeLastToolCall[ content_String ] := StringReplace[
    content,
    StringExpression[
        StartOfString,
        before: Longest[ ___ ],
        StartOfLine ~~ "TOOLCALL: " ~~ ___ ~~ "\nENDARGUMENTS\nENDTOOLCALL",
        EndOfString
    ] :> before
];

removeLastToolCall // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*serviceToolMessageThread*)
serviceToolMessageThread // beginDefinition;

serviceToolMessageThread[ message_Association, items_List ] :=
    serviceToolMessageMerge @ Flatten[ serviceToolMessageThread[ message, # ] & /@ items ];

serviceToolMessageThread[ message_Association, item_String ] :=
    <| message, "Content" -> { item } |>;

serviceToolMessageThread[ message_Association, req: HoldPattern[ _LLMToolRequest ] ] :=
    <| message, "Content" -> { }, "ToolRequests" -> { req } |>;

serviceToolMessageThread[ message_Association, resp: HoldPattern[ _LLMToolResponse ] ] :=
    <| message, "Role" -> "Tool", "Content" -> { }, "ToolResponses" -> { resp } |>;

serviceToolMessageThread // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*serviceToolMessageMerge*)
serviceToolMessageMerge // beginDefinition;

serviceToolMessageMerge[ {
    a___,
    b: KeyValuePattern @ { "Role" -> "Assistant", "Content" -> content1_ },
    c: KeyValuePattern @ { "Role" -> "Assistant", "Content" -> content2_ },
    d___
} ] := serviceToolMessageMerge @ { a, <| b, c, "Content" -> Flatten @ { content1, content2 } |>, d };

serviceToolMessageMerge[ messages: { ___Association } ] :=
    messages;

serviceToolMessageMerge // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*toolStringSplit*)
toolStringSplit // beginDefinition;

(* Creating the request and the response of a tool call takes several milliseconds, and every request needs the ones of
   all earlier tool calls in the chat again, so they are kept. Their text doesn't change, and the settings only matter
   for the conversions below. The response's tool is the one that was available when it was created; services only get
   its request and output.

   A call that can't be rebuilt, because its tool isn't available for this request or its arguments aren't valid JSON, is
   kept as text, as the text-based tool methods send it (GH#2075). The text isn't cached, so the call is rebuilt once its
   tool is available again. A call that was already rebuilt in this session stays rebuilt, since the key doesn't include
   which tools are available. *)
toolStringSplit[ settings_, custom_, req_String, result_String, id_String ] :=
    With[ { key = { custom, TrueQ @ settings[ "ReplaceUnicodeCharacters" ], req, result, id } },
        Lookup[
            $toolStringSplitCache,
            Key @ key,
            Replace[
                toolStringSplit[ settings, toolRequestParser @ req, result, id ],
                {
                    split_List :> cacheToolStringSplit[ key, split ],
                    None       :> req <> "\nENDTOOLCALL\nRESULT\n" <> result <> "\nENDRESULT"
                }
            ]
        ]
    ];

(* Arguments that aren't valid JSON: *)
toolStringSplit[ settings_, { _, _Failure }, result_String, id_String ] :=
    None;

(* Results written without an ID, or with a 5 character ID from before 3eee65a8 (MistralAI only accepts 9 characters),
   get one from the request.

   Calls of custom tools and special characters are converted here instead of afterwards (toCustomToolCalls and
   replaceUnicodeCharacters in prepareMessagesForLLM), where the objects would have to be created again for every
   request. That includes the response's tool, since the descriptions of some tools have special characters. *)
toolStringSplit[
    settings_,
    { _, req: HoldPattern @ LLMToolRequest[ as_Association, opts___ ] },
    result_String,
    id_String
] :=
    toolStringSplit[
        settings,
        LLMToolRequest @ replaceUnicodeCharacters[
            settings,
            toCustomToolCallData[
                settings,
                <| as, "RequestID" -> If[ StringLength @ id === 9, id, tinyHash[ req, 9 ] ] |>
            ]
        ],
        replaceUnicodeCharacters[ settings, result ]
    ];

toolStringSplit[ settings_, req: HoldPattern[ _LLMToolRequest ], result_String ] :=
    toolStringSplit[ settings, req, getToolByName @ req[ "Name" ], result ];

(* A tool that isn't available, such as a tool that only the persona of an earlier turn had: *)
toolStringSplit[ settings_, HoldPattern[ _LLMToolRequest ], _Missing, result_String ] :=
    None;

toolStringSplit[ settings_, req: HoldPattern[ _LLMToolRequest ], tool: HoldPattern[ _LLMTool ], result_String ] :=
    {
        req,
        LLMToolResponse @ <|
            "Request"                    -> req,
            "Tool"                       -> replaceUnicodeCharacters[ settings, tool ],
            (* The input of a custom tool is a string instead of parameter values: *)
            "InterpretedParameterValues" ->
                Replace[ req[ "ParameterValues" ], p: Except[ _String ] :> Association @ p ],
            "Output"                     -> result,
            "ResponseString"             -> result,
            (* Without a version, LLMToolResponse runs its legacy updater, which takes about 50 ms: *)
            "LLMPacletVersion"           -> req[ "Data" ][ "LLMPacletVersion" ]
        |>
    };

toolStringSplit // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*cacheToolStringSplit*)
cacheToolStringSplit // beginDefinition;

(* The cache is emptied when it's full. The next request of a chat then adds its tool calls again, so a single chat
   with more tool calls than this would get nothing from the cache. A turn can have 26 tool calls, so the size allows
   for about 38 such turns. Most entries share the same LLMTool, so their memory goes mostly to the results: about
   4 KB for an entry with a short result, and about 70 KB for one with a web page at the 2^16 character limit
   (GH#2089). *)
cacheToolStringSplit[ key_List, value_List ] := (
    If[ Length @ $toolStringSplitCache >= $toolStringSplitCacheSize, $toolStringSplitCache = <| |> ];
    $toolStringSplitCache[ key ] = value
);

cacheToolStringSplit // endDefinition;

$toolStringSplitCache     = <| |>;
$toolStringSplitCacheSize = 1000;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*rewriteMessageRoles*)
rewriteMessageRoles // beginDefinition;

rewriteMessageRoles[ settings_, messages_ ] /; TrueQ @ settings[ "ConvertSystemRoleToUser" ] :=
    convertSystemRoleToUser @ messages;

(* LLMConnections moves every system message of an Anthropic request into its system prompt. The system prompt has to
   be the same in every request of a conversation for prompt caching, so the turn messages (see PromptCache.wl) are sent
   as user messages instead. Their content is either a <system-hint> or addressed to the model, like prompt generator
   results with "PromptGeneratorMessageRole" -> "User". Other system messages, e.g. from system cells, are kept. The
   MistralAI service, which rejects requests that end with a system message, could do the same: *)
rewriteMessageRoles[ settings_Association? anthropicServiceQ, messages_List ] :=
    Replace[ messages, message_? promptCacheMessageQ :> convertSystemRoleToUser @ message, { 1 } ];

rewriteMessageRoles[ settings_, messages_ ] :=
    messages;

rewriteMessageRoles // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*convertSystemRoleToUser*)
convertSystemRoleToUser // beginDefinition;

convertSystemRoleToUser[ messages_List ] :=
    convertSystemRoleToUser /@ messages;

convertSystemRoleToUser[ as: KeyValuePattern @ { "Role" -> "System", "Content" -> content_ } ] :=
    <| as, "Role" -> "User" |>;

convertSystemRoleToUser[ message_Association ] :=
    message;

convertSystemRoleToUser // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeStopTokens*)
makeStopTokens // beginDefinition;
makeStopTokens[ settings_Association ] := makeStopTokens[ settings, settings[ "StopTokens" ] ];
makeStopTokens[ settings_, None | { } | _Missing ] := Missing[ ];
(* Explicitly given stop tokens are emulated instead if they aren't supported (see `emulatedStopTokens`): *)
makeStopTokens[ settings_, tokens: { __String } ] := If[ stopTokensSupportedQ @ settings, tokens, Missing[ ] ];
makeStopTokens // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*chatIndicatorSymbol*)
chatIndicatorSymbol // beginDefinition;
chatIndicatorSymbol[ settings_Association ] := chatIndicatorSymbol @ settings[ "ChatInputIndicator" ];
chatIndicatorSymbol[ $$unspecified ] := $chatIndicatorSymbol;
chatIndicatorSymbol[ None|"" ] := None;
chatIndicatorSymbol[ string_String? StringQ ] := string;
chatIndicatorSymbol // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*prepareMessagesForHTTPRequest*)
prepareMessagesForHTTPRequest // beginDefinition;

(* The times of work groups are removed before the keys are made lower case (see prepareMessagesForLLM): *)
prepareMessagesForHTTPRequest[ settings_, messages_List ] :=
    $lastHTTPMessages = prepareMessagesForLLM[ settings, prepareMessageForHTTPRequest /@ KeyDrop[ messages, "WorkDurations" ] ];

prepareMessagesForHTTPRequest // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*prepareMessageForHTTPRequest*)
prepareMessageForHTTPRequest // beginDefinition;
prepareMessageForHTTPRequest[ message_Association? AssociationQ ] := AssociationMap[ prepareMessageRule, message ];
prepareMessageForHTTPRequest // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*prepareMessageRule*)
prepareMessageRule // beginDefinition;
prepareMessageRule[ "Role"|"role"       -> role_String ] := "role"    -> ToLowerCase @ role;
prepareMessageRule[ "Content"|"content" -> content_    ] := "content" -> prepareMessageContent @ content;
prepareMessageRule[ key_String          -> value_      ] := ToLowerCase @ key -> value;
prepareMessageRule // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*prepareMessageContent*)
prepareMessageContent // beginDefinition;
prepareMessageContent[ content_String ] := content;
prepareMessageContent[ content_List   ] := prepareMessagePart /@ content;
prepareMessageContent // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*prepareMessagePart*)
prepareMessagePart // beginDefinition;
prepareMessagePart[ ""                  ] := Nothing;
prepareMessagePart[ text_String         ] := prepareMessagePart @ <| "Type" -> "Text" , "Data" -> text  |>;
prepareMessagePart[ image_? graphicsQ   ] := prepareMessagePart @ <| "Type" -> "Image", "Data" -> image |>;
prepareMessagePart[ file_File           ] := prepareMessagePart @ <| "Type" -> partType @ file, "Data" -> file |>;
prepareMessagePart[ url_URL             ] := prepareMessagePart @ <| "Type" -> partType @ url , "Data" -> url  |>;
prepareMessagePart[ part_? AssociationQ ] := prepareMessagePart0 @ KeyMap[ ToLowerCase, part ];
prepareMessagePart // endDefinition;

prepareMessagePart0 // beginDefinition;

prepareMessagePart0[ part_Association ] := <|
    KeyDrop[ part, "data" ],
    prepareMessagePart0[ part[ "type" ], part[ "data" ] ]
|>;

prepareMessagePart0[ "Text" , text_   ] := <| "type" -> "text"     , "text"      -> prepareTextPart @ text    |>;
prepareMessagePart0[ "Image", img_    ] := <| "type" -> "image_url", "image_url" -> prepareImageURLPart @ img |>;
prepareMessagePart0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*prepareImageURLPart*)
prepareImageURLPart // beginDefinition;
prepareImageURLPart[ URL[ url_String ] ] := <| "url" -> url |>;
prepareImageURLPart[ file_File ] := With[ { img = importImage @ file }, prepareImageURLPart @ img /; graphicsQ @ img ];
prepareImageURLPart[ image_ ] := prepareImageURLPart @ URL @ toImageURI @ image;
prepareImageURLPart // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*importImage*)
importImage // beginDefinition;
importImage[ file_File ] := importImage[ file, fastFileHash @ file ];
importImage[ file_, hash_Integer ] := With[ { img = $importImageCache[ file, hash ] }, img /; image2DQ @ img ];
importImage[ file_, hash_Integer ] := $importImageCache[ file ] = <| hash -> importImage0 @ file |>;
importImage // endDefinition;

$importImageCache = <| |>;

importImage0 // beginDefinition;
importImage0[ file_ ] := importImage0[ file, Import[ file, "Image" ] ];
importImage0[ file_, img_? graphicsQ ] := img;
importImage0 // endDefinition;

(* TODO: if an "ExternalFile" type of chat cell is defined, this should throw appropriate error text here *)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*prepareTextPart*)
prepareTextPart // beginDefinition;
prepareTextPart[ text_String? StringQ   ] := text;
prepareTextPart[ file_File? FileExistsQ ] := prepareTextPart @ readString @ file;
prepareTextPart[ url_URL                ] := prepareTextPart @ URLRead[ url, "Body" ];
prepareTextPart[ failure_Failure        ] := makeFailureString @ failure;
prepareTextPart // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*partType*)
partType // beginDefinition;
partType[ url_URL   ] := "Image"; (* this could determine type automatically, but it would likely be too slow *)
partType[ file_File ] := partType[ file, fastFileHash @ file ];
partType[ file_, hash_Integer ] := With[ { type = $partTypeCache[ file, hash ] }, type /; StringQ @ type ];
partType[ file_, hash_Integer ] := With[ { t = partType0 @ file }, $partTypeCache[ file ] = <| hash -> t |>; t ];
partType // endDefinition;

$partTypeCache = <| |>;

partType0 // beginDefinition;
partType0[ file_ ] := partType0[ file, FileFormat @ file ];
partType0[ file_, fmt_String ] := partType0[ file, fmt, FileFormatProperties[ fmt, "ImportElements" ] ];
partType0[ file_, fmt_, { ___, "Image", ___ } ] := "Image";
partType0[ file_, fmt_, _List ] := "Text";
partType0 // endDefinition;

(* TODO: if an "ExternalFile" type of chat cell is defined, this should throw appropriate error text here *)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*toImageURI*)
toImageURI // beginDefinition;

(* The cache is keyed by a hash, so that it doesn't keep the images it was given. Hashing reads all of an image's pixels
   the first time it sees that Image expression. This is only used for feedback and when LLMServices is disabled, so
   that's cheaper than encoding every image of the chat history again in every request: *)
toImageURI[ image_ ] :=
    With[ { h = Hash @ image },
        Lookup[ $imageURICache, h, addToCache[ $imageURICache, $maxImageURICacheSize, h, toImageURI0 @ image ] ]
    ];

toImageURI // endDefinition;

$imageURICache        = <| |>;
$maxImageURICacheSize = 50;


toImageURI0 // beginDefinition;

toImageURI0[ image_? image2DQ ] :=
    toImageURI0[ image, "JPEG" ];

toImageURI0[ image_ ] :=
    toImageURI0[ image, "PNG" ];

toImageURI0[ image_, fmt_ ] := Enclose[
    Module[ { resized },
        resized = ConfirmBy[ resizeMultimodalImage @ image, image2DQ, "Resized" ];
        ConfirmBy[ exportDataURI[ resized, fmt ], StringQ, "URI" ]
    ],
    throwInternalFailure[ toImageURI0 @ image, ## ] &
];

toImageURI0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*chatSubmit*)
chatSubmit // beginDefinition;
chatSubmit // Attributes = { HoldFirst };

chatSubmit[ args__ ] := Quiet[
    If[ ! MatchQ[ $debugLog, _Internal`Bag ], $debugLog = Internal`Bag[ ] ];
    $receivedToolCall      = False;
    $emulatedStopBuffer    = "";
    $emulatedStopTriggered = False;
    resetReasoningStream[ ];
    rasterizeBlock @ chatSubmit0 @ args,
    {
        ServiceConnections`SavedConnections::wname,
        ServiceConnections`ServiceConnections::wname,
        URLSubmit::invm,
        URLSubmit::invk,
        ServiceSubmit::invh,
        ServiceSubmit::invk
    }
];

chatSubmit // endDefinition;

(* TODO: chatHandlers could probably filter valid keys instead of quieting URLSubmit::invm, but the list of available
         events is defined via a private symbol that might not be safe to use:
         URLUtilities`Submit`PackagePrivate`$eventNames
*)

chatSubmit0 // beginDefinition;
chatSubmit0 // Attributes = { HoldFirst };

(* Currently used for o1 models since they don't support streaming: *)
chatSubmit0[
    container_,
    messages: { __Association },
    cellObject_,
    settings_
] /; settings[ "ForceSynchronous" ] := Enclose[
    Module[ { auth, stop, emulatedStop, chat, result, chunks, content },
        auth = settings[ "Authentication" ];
        If[ auth === "LLMKit", llmKitCheck[ ] ];
        stop = makeStopTokens @ settings;
        emulatedStop = emulatedStopTokens @ settings;
        chat = ConfirmMatch[ chatFunction @ settings, LLMServices`Chat | LLMServices`Response, "ChatFunction" ];

        setProgressDisplay[ "WaitingForResponse", 1.0 ];
        result = ConfirmMatch[
            Quiet[
                withCacheControl[
                    settings,
                    chat[
                        standardizeMessageKeys @ messages,
                        makeLLMConfiguration @ requestReasoningSummaries @ addCacheControl @ settings,
                        Authentication -> auth
                    ]
                ],
                { LLMServices`Chat::unsupported, LLMServices`Response::llmunsupported }
            ],
            _Association | _Failure,
            "ChatResult"
        ];

        If[ FailureQ @ result, throwTop @ writeErrorCell[ cellObject, result ] ];

        chunks = <|
            "ContentChunk"      -> convertReasoningContent[ settings, Lookup[ result, "Content", { } ] ],
            "ToolRequestsChunk" -> Lookup[ result, "ToolRequests", { } ]
        |>;

        content = Block[ { $queueToolCall = toolCallQueue[ container, settings ] }, extractBodyChunks @ chunks ];

        (* There's no streaming here, so the whole response is checked for an emulated stop token at once: *)
        If[ MatchQ[ emulatedStop, { __String } ] && MatchQ[ content, { __String } ],
            content = { emulatedStopTokenTrim[ container, StringJoin @ content, emulatedStop ] }
        ];

        writeChunk[ <| "ExtractedBodyChunks" -> content |>, Dynamic @ container, cellObject ];

        logUsage @ container;
        trimStopTokens[ container, stop ];
        checkResponse[ settings, Unevaluated @ container, cellObject, <| |> ];

        (* This cannot return a TaskObject: *)
        None
    ],
    throwInternalFailure
];

chatSubmit0[ container_, messages: { __Association }, cellObject_, settings_ ] := Quiet[
    Needs[ "LLMServices`" -> None ];
    If[ settings[ "Authentication" ] === "LLMKit", llmKitCheck[ ] ];
    With[ { submit = chatSubmitFunction @ settings },
        $lastChatSubmitResult = ReleaseHold[
            $lastChatSubmit = HoldForm @ withCacheControl[
                settings,
                applyProcessingFunction[
                    settings,
                    "ChatSubmit",
                    HoldComplete[
                        standardizeMessageKeys @ messages,
                        makeLLMConfiguration @ requestReasoningSummaries @ addCacheControl @ settings,
                        Authentication       -> settings[ "Authentication" ],
                        HandlerFunctions     -> chatHandlers[ container, cellObject, settings, messages ],
                        HandlerFunctionsKeys -> chatHandlerFunctionsKeys @ settings,
                        "TestConnection"     -> False
                    ],
                    <|
                        "Container"             :> container,
                        "Messages"              -> messages,
                        "CellObject"            -> cellObject,
                        "DefaultSubmitFunction" -> submit
                    |>,
                    submit
                ]
            ]
        ]
    ],
    { LLMServices`ChatSubmit::unsupported, LLMServices`ResponseSubmit::llmunsupported }
];

(* TODO: this definition is obsolete once LLMServices is widely available: *)
chatSubmit0[ container_, req: HoldPattern[ _HTTPRequest ], cellObject_, settings_ ] := (
    $buffer = "";
    applyProcessingFunction[
        settings,
        "ChatSubmit",
        HoldComplete[
            req,
            HandlerFunctions     -> chatHandlers[ container, cellObject, settings ],
            HandlerFunctionsKeys -> chatHandlerFunctionsKeys @ settings,
            CharacterEncoding    -> "UTF8"
        ],
        <|
            "Container"             :> container,
            "Request"               -> req,
            "CellObject"            -> cellObject,
            "DefaultSubmitFunction" -> URLSubmit
        |>,
        URLSubmit
    ]
);

chatSubmit0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*chatFunction*)
chatFunction // beginDefinition;
chatFunction[ settings_Association ] := chatFunction @ requestMethod @ settings;
chatFunction[ "ChatCompletions" ] := LLMServices`Chat;
chatFunction[ "Responses" ] := LLMServices`Response;
chatFunction // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*chatSubmitFunction*)
chatSubmitFunction // beginDefinition;
chatSubmitFunction[ settings_Association ] := chatSubmitFunction @ requestMethod @ settings;
chatSubmitFunction[ "ChatCompletions" ] := LLMServices`ChatSubmit;
chatSubmitFunction[ "Responses" ] := LLMServices`ResponseSubmit;
chatSubmitFunction // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*initializeChatSubmit*)
(* LLMServiceInformation[ f, service ] evaluates f::llmunkser on every call (LLMServices uses Rule, not RuleDelayed, for
   the message template), and the kernel's first lookup of that undefined message name takes about 0.04 s. Calling it
   here moves that one-time cost out of the first request. Only the submit function matters, not the service. Nothing
   is sent. This can be removed once LLMServices no longer evaluates the message name eagerly. *)
initializeChatSubmit // beginDefinition;

initializeChatSubmit[ settings: KeyValuePattern[ "Model" -> KeyValuePattern[ "Service" -> service_String ] ] ] := (
    Needs[ "LLMServices`" -> None ];
    LLMServices`LLMServiceInformation[ chatSubmitFunction @ settings, service ];
    Null
);

initializeChatSubmit[ _ ] := Null;

initializeChatSubmit // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeLLMConfiguration*)
makeLLMConfiguration // beginDefinition;
makeLLMConfiguration[ as_Association ] := (patchServices @ as; makeLLMConfiguration0 @ as);
makeLLMConfiguration // endDefinition;


makeLLMConfiguration0 // beginDefinition;

makeLLMConfiguration0[ as: KeyValuePattern[ "Model" -> model_String ] ] :=
    makeLLMConfiguration0 @ Append[ as, "Model" -> { "OpenAI", model } ];

makeLLMConfiguration0[ as_Association ] /; as[ "ToolMethod" ] === "Service" || as[ "HybridToolMethod" ] :=
    $lastLLMConfiguration = LLMConfiguration @ replaceUnicodeCharacters[
        as,
        DeleteMissing @ Association[
            KeyTake[ as, $llmConfigPassedKeys ],
            "Tools"      -> labelledTool /@ toCustomTools[ as, Cases[ Flatten @ { as[ "Tools" ] }, _LLMTool ] ],
            "StopTokens" -> makeStopTokens @ as,
            "ToolMethod" -> "Service"
        ] // dropModelUnsupportedParameters[ as ]
    ];

makeLLMConfiguration0[ as_Association ] :=
    $lastLLMConfiguration = LLMConfiguration @ replaceUnicodeCharacters[
        as,
        DeleteMissing @ Association[
            KeyTake[ as, $llmConfigPassedKeys ],
            "StopTokens" -> makeStopTokens @ as
        ] // dropModelUnsupportedParameters[ as ]
    ];

makeLLMConfiguration0 // endDefinition;


$llmConfigPassedKeys = {
    "MaxTokens",
    "Model",
    "PresencePenalty",
    "ProviderPreferences",
    "RawParameters",
    "Reasoning",
    "Temperature"
};

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*Anthropic Prompt Caching*)

(* Anthropic only caches prompts when the request asks for it. A top-level "cache_control" parameter puts the cache
   breakpoint on the last block of the request, so the next request of the conversation (e.g. after a tool call) can
   read everything before it from the cache. LLMConnections doesn't declare this parameter, so it's sent through
   "RawParameters", and ServiceFramework is told to put undeclared parameters in the request body.

   This is only done for chat requests: one-off requests (e.g. chat titles) would pay the cache write without reading
   it. A custom "ChatSubmit" processing function gets a configuration with "RawParameters", which it can only send to
   the Anthropic service from within the Block. LLMFunctions versions before 2.3.2 (e.g. the one in Wolfram 15.0) leave
   out "RawParameters", so requests are sent without "cache_control". *)
$cacheControlParameters = <| "cache_control" -> <| "type" -> "ephemeral" |> |>;

(* ServiceFramework makes these special symbols (Experimental`SetDelayedSpecialSymbol). If they were in the definitions
   that are saved in the MX file, they would have no value after ServiceFramework is loaded with it (see bug 425251 in
   BuildMX.wls), so they are only created when they are needed: *)
$cacheControlSymbols = "{ ServiceFramework`$AllowAnyParameter, ServiceFramework`$AdditionalParametersDestination }";

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*anthropicServiceQ*)
anthropicServiceQ // beginDefinition;
anthropicServiceQ[ settings_Association ] := settings[ "Model", "Service" ] === "Anthropic";
anthropicServiceQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*addCacheControl*)
addCacheControl // beginDefinition;
addCacheControl[ settings_Association? anthropicServiceQ ] := <| settings, "RawParameters" -> $cacheControlParameters |>;
addCacheControl[ settings_Association ] := settings;
addCacheControl // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*withCacheControl*)
withCacheControl // beginDefinition;
withCacheControl // Attributes = { HoldRest };

(* :!CodeAnalysis::Disable::VariableError::Block:: *)
withCacheControl[ settings_Association? anthropicServiceQ, eval_ ] := (
    Quiet @ Needs[ "ServiceFramework`" -> None ];
    Replace[
        ToExpression[ $cacheControlSymbols, InputForm, Hold ],
        Hold @ { allowAnyParameter_Symbol, destination_Symbol } :>
            Block[ { allowAnyParameter = True, destination = "Body" }, eval ]
    ]
);

withCacheControl[ settings_Association, eval_ ] := eval;

withCacheControl // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*requestReasoningSummaries*)

(* The responses endpoint only includes reasoning summaries when they're requested, so plain effort levels like "High"
   are expanded to <| "effort" -> "high", "summary" -> "auto" |>. Associations are passed through as-is. *)
requestReasoningSummaries // beginDefinition;

requestReasoningSummaries[ as: KeyValuePattern @ { "RequestMethod" -> "Responses", "Reasoning" -> effort_String } ] :=
    If[ ToLowerCase @ effort === "none",
        as,
        <| as, "Reasoning" -> <| "effort" -> ToLowerCase @ effort, "summary" -> "auto" |> |>
    ];

requestReasoningSummaries[ as_Association ] :=
    as;

requestReasoningSummaries // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*patchServices*)
patchServices // beginDefinition;
patchServices[ as_Association ] := patchServices[ as, as[ "Model", "Service" ] ];
patchServices[ as_Association, "OpenRouter" ] := patchOpenRouter @ as;
patchServices[ as_Association, _ ] := Null;
patchServices // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*patchOpenRouter*)
(* FIXME: Verify this works in 14.3 *)
patchOpenRouter // beginDefinition;
patchOpenRouter[ as_Association ] := patchOpenRouter[ as, as[ "ProviderPreferences" ] ];
patchOpenRouter[ as_, <| |> | None | $$unspecified ] := Null;
patchOpenRouter[ as_, prefs_Association ] := registerParameter[ "OpenRouter", "ProviderPreferences" ];
patchOpenRouter // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*registerParameter*)
registerParameter // beginDefinition;

registerParameter[ service_String, param_String ] := (
    registerParameter[ service, param, LLMServices`Chat       ];
    registerParameter[ service, param, LLMServices`ChatSubmit ];
);

(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::PrivateContextSymbol:: *)
registerParameter[ service_String, param_String, f_Symbol ] := Enclose[
    If[ FreeQ[ LLMServices`LLMServiceInformation[ f ][ service, "SupportedParameters" ], param ],
        LLMServices`Registration`Private`$LLMServices[[ 1, Key @ f, service, "SupportedParameters" ]] =
            DeleteDuplicates @ Append[
                ConfirmMatch[
                    LLMServices`Registration`Private`$LLMServices[[ 1, Key @ f, service, "SupportedParameters" ]],
                    { (_String|_Symbol)... },
                    "SupportedParameters"
                ],
                param
            ]
    ];
    registerParameter[ service, param, f ] = Null
    ,
    throwInternalFailure
];
(* :!CodeAnalysis::EndBlock:: *)

registerParameter // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*chatHandlerFunctionsKeys*)
chatHandlerFunctionsKeys // beginDefinition;
chatHandlerFunctionsKeys[ as_? AssociationQ ] := chatHandlerFunctionsKeys[ as, as[ "HandlerFunctionsKeys" ] ];
chatHandlerFunctionsKeys[ as_, $$unspecified ] := $defaultHandlerKeys;
chatHandlerFunctionsKeys[ as_, keys_List ] := Union[ Select[ Flatten @ keys, StringQ ], $defaultHandlerKeys ];
chatHandlerFunctionsKeys[ as_, key_String ] := chatHandlerFunctionsKeys[ as, { key } ];
chatHandlerFunctionsKeys[ as_, invalid_ ] := (messagePrint[ "InvalidHandlerKeys", invalid ]; $defaultHandlerKeys);
chatHandlerFunctionsKeys // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*chatHandlers*)
chatHandlers // beginDefinition;
chatHandlers // Attributes = { HoldFirst };

chatHandlers[ container_, cellObject_, settings_ ] :=
    chatHandlers[ container, cellObject, settings, None ];

chatHandlers[ container_, cellObject_, settings_, messages_ ] :=
    $lastHandlers = With[
        {
            (* The output so far and where this response starts in the log, for handling a refused response: *)
            snapshot      = KeyTake[ container, { "FullContent", "DynamicContent" } ],
            logStart      = Internal`BagLength @ $debugLog,
            autoOpen      = TrueQ @ $autoOpen,
            alwaysOpen    = TrueQ @ $alwaysOpen,
            autoAssist    = $AutomaticAssistance,
            (* An auto-assist chat's handlers write its final output cell, and they run outside its chat state, where
               $headlessChat would otherwise be True: *)
            headless      = TrueQ @ $headlessChat,
            (* Its tool responses are requested from there too, with tools that depend on the excluded base prompts
               (e.g. tool call labels, see toolCallLabelsQ): *)
            excluded      = $excludedBasePrompts,
            dynamicSplit  = dynamicSplitQ @ settings,
            handlers      = getHandlerFunctions @ settings,
            useTasks      = feTaskQ @ settings,
            toolFormatter = getToolFormatter @ settings,
            stop          = makeStopTokens @ settings,
            emulatedStop  = emulatedStopTokens @ settings,
            responses     = settings[ "RequestMethod" ] === "Responses",
            (* The start of the chat action, since catchTop resets $chatStartTime for handler calls made after it: *)
            startTime     = Replace[ $chatStartTime, Except[ _Real ] :> AbsoluteTime[ ] ],
            (* This chat's settings and messages for logging usage, since an auto-assist chat's handlers can run after
               another chat action has replaced $ChatHandlerData. An auto-assist chat submits the request for a tool
               response from inside its handlers, so those handlers pass theirs on: *)
            usageData     = Replace[
                $usageData,
                Except[ _Association ] :> KeyTake[ $ChatHandlerData, { "ChatNotebookSettings", "Messages" } ]
            ]
        },
        {
            bodyChunkHandler    = Lookup[ handlers, "BodyChunkReceived", None ],
            taskFinishedHandler = Lookup[ handlers, "TaskFinished"     , None ],
            stopEmulation       = MatchQ[ emulatedStop, { __String } ],
            recordFirstToken    = timeToFirstTokenHandler @ startTime,
            toolCallStart       = toolCallStartHandler @ settings,
            queueToolCall       = toolCallQueue[ container, settings ]
        },
        <|
            KeyDrop[ handlers, $chatSubmitDroppedHandlers ],
            "BodyChunkReceived" -> Function @ catchAlways[
                withFETasks[ useTasks ] @ Block[
                    {
                        $alwaysOpen          = alwaysOpen,
                        $AutomaticAssistance = autoAssist,
                        $autoAssistHandler   = autoAssist,
                        $autoOpen            = autoOpen,
                        $chatStartTime       = startTime,
                        $customToolFormatter = toolFormatter,
                        $dynamicSplit        = dynamicSplit,
                        $excludedBasePrompts = excluded,
                        $headlessChat        = headless,
                        $queueToolCall       = queueToolCall,
                        $settings            = settings,
                        $usageData           = usageData
                    },
                    (* If an emulated stop token was previously detected, discard any remaining buffered text: *)
                    If[ ! (stopEmulation && $emulatedStopTriggered),
                        With[
                            {
                                as = applyEmulatedStopTokens[
                                    container,
                                    emulatedStop,
                                    addExtractedBodyChunks @ If[
                                        responses,
                                        convertReasoningChunks[ settings, toolCallStart @ # ],
                                        #
                                    ]
                                ]
                            },
                            bodyChunkHandler[ as ];
                            Internal`StuffBag[ $debugLog, $lastStatus = as ];
                            checkFinishReason[ as ];
                            writeChunk[ as, Dynamic @ container, cellObject ];
                            recordFirstToken @ as;
                            If[ stopEmulation && $emulatedStopTriggered,
                                (* An emulated stop token was just detected, so end the streaming task now and
                                   process the response the same way the "TaskFinished" handler would have: *)
                                removeTask @ $lastTask;
                                taskFinishedHandler @ <|
                                    as,
                                    "TaskStatus"            -> "Finished",
                                    "EventName"             -> "TaskFinished",
                                    "EmulatedStopTriggered" -> True
                                |>;
                                logUsage[ container, usageData ];
                                checkResponse[ $settings, Unevaluated @ container, cellObject, as ]
                            ]
                        ]
                    ]
                ]
            ],
            "TaskFinished" -> Function @ catchAlways[
                withFETasks[ useTasks ] @ Block[
                    {
                        $alwaysOpen          = alwaysOpen,
                        $AutomaticAssistance = autoAssist,
                        $autoAssistHandler   = autoAssist,
                        $autoOpen            = autoOpen,
                        $chatStartTime       = startTime,
                        $customToolFormatter = toolFormatter,
                        $dynamicSplit        = dynamicSplit,
                        $excludedBasePrompts = excluded,
                        $headlessChat        = headless,
                        $settings            = settings,
                        $usageData           = usageData
                    },
                    If[ stopEmulation && $emulatedStopTriggered,
                        (* The response was already processed when the emulated stop token was detected: *)
                        Internal`StuffBag[ $debugLog, $lastStatus = #1 ]
                        ,
                        taskFinishedHandler[ #1 ];
                        Internal`StuffBag[ $debugLog, $lastStatus = #1 ];
                        checkFinishReason[ #1 ];
                        logUsage[ container, usageData ];
                        trimStopTokens[ container, stop ];
                        With[ { refusal = refusalDetails @ logStart },
                            If[ AssociationQ @ refusal,
                                handleRefusal[ $settings, Unevaluated @ container, cellObject, messages, snapshot, refusal, #1 ],
                                checkResponse[ $settings, Unevaluated @ container, cellObject, #1 ]
                            ]
                        ]
                    ]
                ]
            ]
        |>
    ];

chatHandlers // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*timeToFirstTokenHandler*)

(* Gives a function to call with each body chunk after it has been written. For the first chunk that wrote any content
   to the output, it records the time since `start` (the start of the chat action) as the "TimeToFirstToken" handler
   argument, and logs a "TimeToFirstToken" timing entry whose "ChatTime" is the same value. Since $ChatHandlerData is
   reset for each chat, this happens once per chat, so handlers created for tool call responses do not record it. *)
timeToFirstTokenHandler // beginDefinition;

timeToFirstTokenHandler[ start_Real ] :=
    Module[ { pending = ! MatchQ[ $ChatHandlerData, KeyValuePattern[ "TimeToFirstToken" -> _ ] ] },
        Function[
            If[ pending && MatchQ[ #[ "ExtractedBodyChunks" ], { __String } ],
                pending = False;
                (* Get the time before evaluating Quantity, which can take a while to load on first use: *)
                With[ { time = AbsoluteTime[ ] - start },
                    LogChatTiming[
                        addHandlerArguments[ "TimeToFirstToken" -> Quantity[ time, "Seconds" ] ],
                        "TimeToFirstToken"
                    ]
                ]
            ]
        ]
    ];

timeToFirstTokenHandler // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*addExtractedBodyChunks*)
addExtractedBodyChunks // beginDefinition;
addExtractedBodyChunks[ as_Association ] := <| as, "ExtractedBodyChunks" -> extractBodyChunks @ as |>;
addExtractedBodyChunks // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*toolCallQueue*)
toolCallQueue // beginDefinition;
toolCallQueue // Attributes = { HoldFirst };

toolCallQueue[ container_, KeyValuePattern[ "RequestMethod" -> "Responses" ] ] := (
    container[ "QueuedToolCalls" ] = { };
    Function[ text, AppendTo[ container[ "QueuedToolCalls" ], text ] ]
);

toolCallQueue[ _, _ ] := None;
toolCallQueue // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*toolCallStartHandler*)

(* Gives a function to call with each body chunk before its text is extracted, which shows a service tool call as soon
   as it starts. The complete tool request only arrives after the model has written all of its arguments, which can
   take half a minute (e.g. the content of a notebook), so the output would look stalled until then. When a
   "ToolRequestStartChunk" arrives, the start of the tool call's text is written, which is enough for the formatter to
   show the tool's name and icon (see parsePartialToolCallString). When the complete request arrives, only the rest of
   its text (from toolRequestToString) is written, so the response's text is the same as without this. Later calls
   in the same response are shown when they are evaluated. *)
toolCallStartHandler // beginDefinition;

toolCallStartHandler[ settings_Association ] /; toolCallStartQ @ settings :=
    (* `header` is the text that was written for a tool call whose request hasn't arrived yet, `started` is whether
       this response has a tool call, and `carry` is for scanToolCallStarts (a temporary workaround, see its TODO): *)
    Module[ { header = None, started = False, carry = "" },
        Function[ as,
            With[ { chunks = as[ "BodyChunkProcessed" ] },
                If[ ListQ @ chunks,
                    <|
                        as,
                        "BodyChunkProcessed" -> Map[
                            Function[ chunk, convertToolCallChunk[ header, started, chunk ] ],
                            Join[ chunks, If[ started, { }, scanToolCallStarts[ carry, as[ "BodyChunk" ] ] ] ]
                        ]
                    |>,
                    as
                ]
            ]
        ]
    ];

toolCallStartHandler[ _ ] := Identity;

toolCallStartHandler // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*toolCallStartQ*)

(* The simple tool method writes tool calls in a different form ("/command"), which doesn't start with the text
   written by convertToolCallChunk: *)
toolCallStartQ // beginDefinition;
toolCallStartQ[ settings_Association ] := TrueQ @ settings[ "ToolsEnabled" ] && settings[ "ToolMethod" ] =!= "Simple";
toolCallStartQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*convertToolCallChunk*)
convertToolCallChunk // beginDefinition;
convertToolCallChunk // Attributes = { HoldAll };

(* The first tool call of the response has started, so the start of its text is written: *)
convertToolCallChunk[
    header_,
    started_,
    chunk: KeyValuePattern[ "ToolRequestStartChunk" -> { KeyValuePattern[ "Name" -> name_String ], ___ } ]
] :=
    If[ started,
        KeyDrop[ chunk, "ToolRequestStartChunk" ],
        started = True;
        header  = "\nTOOLCALL: " <> name <> "\n{";
        <| KeyDrop[ chunk, "ToolRequestStartChunk" ], "ContentChunk" -> header |>
    ];

(* A complete request. If its start was written, only the rest of its text is written. Otherwise, it's written as usual
   (by extractBodyChunks), and the start of a later tool call is not written, which also covers a start that's in the
   same body chunk as its request (scanToolCallStarts appends starts after the other chunks): *)
convertToolCallChunk[ header_, started_, chunk: KeyValuePattern[ "ToolRequestsChunk" -> requests_ ] ] :=
    With[ { written = header },
        started = True;
        header  = None;
        If[ StringQ @ written,
            With[ { full = StringJoin @ toolRequestsToStrings @ requests },
                (* The request can't be for a different tool than the start, but if it was, the parser would still
                   use this complete tool call, since it's the last one in the text: *)
                <|
                    KeyDrop[ chunk, "ToolRequestsChunk" ],
                    "ContentChunk" -> If[ StringStartsQ[ full, written ], StringDrop[ full, StringLength @ written ], full ]
                |>
            ],
            chunk
        ]
    ];

convertToolCallChunk[ header_, started_, chunk_ ] :=
    chunk;

convertToolCallChunk // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*scanToolCallStarts*)

(* TODO: This is a temporary workaround, which can be removed once there's a release of LLMConnections whose decoder
         for the responses endpoint (Kernel/Responses.wl) gives a "ToolRequestStartChunk" when a tool call starts. Until
         then, the starts of tool calls are found in the raw text of the body chunks (server-sent events), and a chunk
         of the same form is made for each one. An event can be split across body chunks, so `carry` holds the text of
         the last incomplete event. Only the tool name (ASCII) is needed, so the raw text, which is undecoded UTF-8,
         isn't decoded. If LLMConnections also gives the chunk, the second start is ignored, since only the first tool
         call of a response is written. Events with "\r\n" line endings aren't found, so their tool calls are shown
         when they're complete, as before. *)
scanToolCallStarts // beginDefinition;
scanToolCallStarts // Attributes = { HoldFirst };

scanToolCallStarts[ carry_, chunk_String ] :=
    Module[ { events },
        events = StringSplit[ carry <> chunk, "\n\n", All ];
        (* A tool call's start event is a few hundred characters, so longer incomplete text is dropped. This keeps the
           work for each chunk proportional to its size, even for a stream that has no "\n\n" (e.g. "\r\n\r\n"): *)
        carry  = If[ StringLength @ Last @ events > $maxToolCallStartCarry, "", Last @ events ];
        Cases[
            Most @ events,
            event_ /; StringContainsQ[ event, "\"response.output_item.added\"" ] :> toolCallStartChunk @ event
        ]
    ];

scanToolCallStarts[ carry_, _ ] :=
    { };

scanToolCallStarts // endDefinition;

$maxToolCallStartCarry = 10000;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*toolCallStartChunk*)

(* TODO: This is part of the temporary workaround in scanToolCallStarts. *)
toolCallStartChunk // beginDefinition;

toolCallStartChunk[ event_String ] :=
    Replace[
        Quiet @ Developer`ReadRawJSONString @ StringDelete[ event, StartOfString ~~ Shortest[ ___ ] ~~ "data: " ],
        {
            KeyValuePattern[ "item" -> KeyValuePattern @ { "type" -> "function_call"|"custom_tool_call", "name" -> name_String } ] :>
                <| "ToolRequestStartChunk" -> { <| "Name" -> name |> } |>,
            _ :> Nothing
        }
    ];

toolCallStartChunk // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*trimStopTokens*)
trimStopTokens // beginDefinition;
trimStopTokens // Attributes = { HoldFirst };

trimStopTokens[ container_, stop: { ___String } ] :=
    With[ { full = container[ "FullContent" ], dynamic = container[ "DynamicContent" ] },
        (
            container[ "DynamicContent" ] = StringDelete[ dynamic, stop~~EndOfString ];
            container[ "FullContent"    ] = StringDelete[ full   , stop~~EndOfString ];
        ) /; StringQ @ full
    ];

trimStopTokens[ container_, { ___String } | _Missing ] :=
    Null;

trimStopTokens // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*emulatedStopTokens*)

(* Models and endpoints that do not support stop tokens (e.g. gpt-5 and later, or the responses endpoint) cannot be
   stopped server-side when they write a tool call end token (e.g. "\n/exec" or "ENDTOOLCALL"), so the stop tokens
   that would have been used need to be detected client-side as content arrives instead. Without this, a model that
   keeps writing after the end token would bury its tool call in extra text (typically hallucinating the tool result),
   and even a model that correctly ends its response after writing the end token would leave it trailing, which
   prevents the tool request parser from identifying the tool call. Gives `None` when there's nothing to emulate. *)

emulatedStopTokens // beginDefinition;

emulatedStopTokens[ settings_Association ] :=
    emulatedStopTokens[ settings, settings[ "StopTokens" ] ];

(* Automatic stop tokens resolve to `Missing[ "NotSupported" ]` when the model does not support them: *)
emulatedStopTokens[ settings_, _Missing ] :=
    Replace[ chooseStopTokens @ settings, Except[ { __String } ] -> None ];

(* Explicitly given stop tokens are kept in the settings even if they aren't supported: *)
emulatedStopTokens[ settings_, stop: { __String } ] :=
    If[ stopTokensSupportedQ @ settings, None, stop ];

(* Otherwise there are no stop tokens to use: *)
emulatedStopTokens[ settings_, _ ] :=
    None;

emulatedStopTokens // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*applyEmulatedStopTokens*)
applyEmulatedStopTokens // beginDefinition;
applyEmulatedStopTokens // Attributes = { HoldFirst };

applyEmulatedStopTokens[ container_, None, as_Association ] :=
    as;

applyEmulatedStopTokens[
    container_,
    stop: { __String },
    as: KeyValuePattern[ "ExtractedBodyChunks" -> strings: { __String } ]
] := <| as, "ExtractedBodyChunks" -> { emulatedStopTokenTrim[ container, StringJoin @ strings, stop ] } |>;

applyEmulatedStopTokens[ container_, { __String }, as_Association ] :=
    as;

applyEmulatedStopTokens // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*emulatedStopTokenTrim*)

(* Accumulates the raw streamed text for the current chat round in `$emulatedStopBuffer` and checks it for stop
   tokens. The buffer only contains text from the current round, so stop tokens belonging to completed tool calls
   from earlier rounds (already part of the container content) can never match. If a stop token is found, sets
   `$emulatedStopTriggered` and returns only the text that comes before it. Since a stop token can arrive split
   across several chunks, its initial characters may have already been written to the container by previous calls,
   in which case they are removed from the container content. *)

emulatedStopTokenTrim // beginDefinition;
emulatedStopTokenTrim // Attributes = { HoldFirst };

emulatedStopTokenTrim[ container_, text_String, stop: { __String } ] := Enclose[
    Module[ { previous, buffer, positions, start },

        previous  = ConfirmBy[ $emulatedStopBuffer, StringQ, "Buffer" ];
        buffer    = $emulatedStopBuffer = previous <> text;
        positions = dropReasoningPositions[ buffer, newStopTokenPositions[ buffer, StringLength @ text, stop ] ];

        If[ positions === { },
            (* No stop token appears in the response so far, so continue streaming normally: *)
            text
            ,
            (* Otherwise everything from the start of the first stop token onward gets discarded: *)
            $emulatedStopTriggered = True;
            start = ConfirmBy[ Min @ positions[[ All, 1 ]], IntegerQ, "Position" ];
            $lastEmulatedStopDiscarded = StringDrop[ buffer, start - 1 ];
            If[ start > StringLength @ previous
                ,
                (* The stop token begins within the newly received text: *)
                StringTake[ text, start - StringLength[ previous ] - 1 ]
                ,
                (* The stop token started in a previous chunk, so characters that have already been written to the
                   container need to be removed: *)
                trimPartialStopToken[ container, StringTake[ buffer, { start, StringLength @ previous } ] ];
                ""
            ]
        ]
    ],
    throwInternalFailure
];

emulatedStopTokenTrim // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*newStopTokenPositions*)

(* Gives the positions of stop tokens in the newly received text: the last `n` characters of `buffer`, plus the
   preceding `Max[ StringLength /@ stop ] - 1` characters, so that a token that starts before the new text and ends in
   it is found too. The rest of the buffer was already checked by previous calls without triggering a stop, so any stop
   tokens there are within reasoning text. Appending text never removes text from a reasoning span (an unclosed span can
   only grow, and completing a partial opening tag starts a span that extends past the old end), so they don't need to
   be found again. The result can still include such older tokens if they are shorter than the longest stop token and
   lie within the overlap (e.g. "/exec" with "ENDTOOLCALL"); `dropReasoningPositions` removes them like any other stop
   token in reasoning text.
   This keeps the cost per chunk independent of the length of the response. *)
newStopTokenPositions // beginDefinition;

(* If a stop was already triggered, the rest of the buffer may have stop tokens outside of reasoning text: *)
newStopTokenPositions[ buffer_String, n_Integer, stop_ ] /; TrueQ @ $emulatedStopTriggered :=
    StringPosition[ buffer, stop ];

newStopTokenPositions[ buffer_String, n_Integer, stop: { __String } ] :=
    With[ { k = Min[ StringLength @ buffer, n + Max[ 0, Max[ StringLength /@ stop ] - 1 ] ] },
        StringPosition[ StringTake[ buffer, -k ], stop ] + StringLength @ buffer - k
    ];

newStopTokenPositions // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*dropReasoningPositions*)

(* Removes stop token positions that fall within reasoning text, since server-side stop tokens wouldn't apply to it.
   This includes reasoning summaries from the responses endpoint, which are streamed as think tags (see
   `convertReasoningChunks`). A think tag that hasn't been closed yet extends to the end of the string. *)

dropReasoningPositions // beginDefinition;

dropReasoningPositions[ string_String, { } ] :=
    { };

dropReasoningPositions[ string_String, positions: { { _Integer, _Integer }.. } ] :=
    With[ { spans = StringPosition[ string, $$reasoningSpan, Overlaps -> False ] },
        Select[ positions, Function[ pos, NoneTrue[ spans, #[[ 1 ]] <= First @ pos <= #[[ 2 ]] & ] ] ]
    ];

dropReasoningPositions // endDefinition;


$$reasoningSpan = Shortest[
    StringExpression[
        Alternatives[ "<think" ~~ $$thinkTagAttributes ~~ ">", "<think>", "<thinking>" ],
        ___,
        Alternatives[ "</think>", "</thinking>", EndOfString ]
    ]
];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*trimPartialStopToken*)
trimPartialStopToken // beginDefinition;
trimPartialStopToken // Attributes = { HoldFirst };

trimPartialStopToken[ container_, partial_String ] := (
    If[ StringQ @ container[ "FullContent" ],
        container[ "FullContent" ] = dropPartialSuffix[ container[ "FullContent" ], partial ]
    ];
    If[ StringQ @ container[ "DynamicContent" ],
        container[ "DynamicContent" ] = dropPartialSuffix[ container[ "DynamicContent" ], partial ]
    ]
);

trimPartialStopToken // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*dropPartialSuffix*)

(* Removes the longest trailing portion of `partial` from the end of `string`. The dynamic content may have already
   had earlier text moved into static output, so it might only end with some of the partial text. *)

dropPartialSuffix // beginDefinition;

dropPartialSuffix[ string_String, partial_String ] :=
    dropPartialSuffix[ string, partial, StringLength @ partial ];

dropPartialSuffix[ string_String, partial_String, 0 ] :=
    string;

dropPartialSuffix[ string_String, partial_String, n_Integer ] :=
    If[ StringEndsQ[ string, StringTake[ partial, -n ] ],
        StringDrop[ string, -n ],
        dropPartialSuffix[ string, partial, n - 1 ]
    ];

dropPartialSuffix // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*checkFinishReason*)
checkFinishReason // beginDefinition;

checkFinishReason[ as_Association ] := checkFinishReason @ as[ "BodyChunk" ];
checkFinishReason[ _Missing ] := Null;

checkFinishReason[ chunk_String ] :=
    Module[ { reasons },
        reasons = StringCases[ chunk, "\"finish_reason\":\"" ~~ reason: Except[ "\"" ].. ~~ "\"" :> reason ];
        If[ MatchQ[ reasons, { ___, _String } ], $finishReason = Last @ reasons ]
    ];

checkFinishReason // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*refusalDetails*)

(* Gives the "stop_details" of a refused response (with "category" and "explanation" keys), <| |> if a refused response
   has none, or None if the response wasn't refused. `start` is the position of the response in the debug log.
   LLMConnections only gives the finish reason in processed chunks, so the details come from the raw chunks. These are
   joined before parsing, since a raw chunk can have more than one event or only part of one. *)
refusalDetails // beginDefinition;

refusalDetails[ start_Integer ] :=
    refusalDetails @ Internal`BagPart[ $debugLog, start + 1 ;; ];

refusalDetails[ log_List ] :=
    If[ MemberQ[ Flatten @ Lookup[ log, "BodyChunkProcessed", { } ], KeyValuePattern[ "FinishReason" -> "refusal" ] ],
        FirstCase[
            Quiet[
                Developer`ReadRawJSONString /@ StringCases[
                    StringJoin @ Cases[ log, KeyValuePattern[ "BodyChunk" -> s_String ] :> s ],
                    StartOfLine ~~ "data:" ~~ json: Except[ "\n" ].. :> json
                ]
            ],
            KeyValuePattern[ "delta" -> KeyValuePattern[ "stop_details" -> details_Association ] ] :> details,
            <| |>
        ],
        None
    ];

refusalDetails // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*handleRefusal*)

(* Claude's safety classifiers can decline a request with a normal response whose stop reason is "refusal", having
   empty or partial content. Any partial output is discarded, since it's incomplete. Cybersecurity refusals are retried
   on the model given by the "RefusalFallbackModel" setting, like Claude Code does. This has to be done here because
   LLMConnections doesn't support the server-side `fallbacks` parameter, and it fails on the content blocks it returns.
   Other refusals aren't retried, so a notice is written in order to avoid leaving the output empty.

   Note: If DynamicSplit has already written some partial output as static parts, it stays until the final rewrite. *)
handleRefusal // beginDefinition;

handleRefusal[ settings_, container_Symbol, cell_, messages_List, snapshot_, refusal_Association, as_Association ] /;
    refusalFallbackQ[ settings, refusal ] :=
        If[ TrueQ @ $AutomaticAssistance,
            submitRefusalFallback[ settings, Unevaluated @ container, cell, messages, snapshot ],
            $nextTaskEvaluation = Hold @ submitRefusalFallback[ settings, Unevaluated @ container, cell, messages, snapshot ]
        ];

handleRefusal[ settings_, container_Symbol, cell_, messages_, snapshot_, refusal_Association, as_Association ] := (
    container = KeyDrop[ <| container, snapshot, "RewriteOnFinish" -> True |>, $refusedWorkGroupKeys ];
    With[ { text = refusalNotice @ refusal }, writeChunk0[ Dynamic @ container, cell, text, text ] ];
    checkResponse[ settings, Unevaluated @ container, cell, as ]
);

handleRefusal // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*refusalFallbackQ*)
refusalFallbackQ // beginDefinition;
refusalFallbackQ[ settings_Association, refusal_Association ] := refusalFallbackQ[ settings[ "RefusalFallbackModel" ], refusal ];
refusalFallbackQ[ _String, KeyValuePattern[ "category" -> "cyber" ] ] := True;
refusalFallbackQ[ _, _ ] := False;
refusalFallbackQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*refusalNotice*)
refusalNotice // beginDefinition;

refusalNotice[ KeyValuePattern[ "explanation" -> explanation_String ] ] :=
    "The model declined to respond to this request: " <> explanation;

refusalNotice[ _ ] :=
    "The model declined to respond to this request.";

refusalNotice // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*submitRefusalFallback*)
submitRefusalFallback // beginDefinition;

submitRefusalFallback[ settings_, container_Symbol, cell_, messages_List, snapshot_ ] := Enclose[
    catchChatStopped @ Module[ { fallback, task },

        fallback = ConfirmBy[ refusalFallbackSettings @ settings, AssociationQ, "Settings" ];

        container = KeyDrop[ <| container, snapshot, "RewriteOnFinish" -> True |>, $refusedWorkGroupKeys ];
        updateDynamicDisplay @ container;

        (* Stopped before retrying: *)
        throwIfChatStopped[ ];

        task = $lastTask = chatSubmit[ container, messages, cell, fallback ];

        throwIfChatStopped @ task;

        addHandlerArguments[ "Task" -> task ];

        If[ MatchQ[ cell, _CellObject ],
            setCurrentValue[ cell, { TaggingRules, "ChatNotebookSettings", "Task" }, task ]
        ];

        If[ FailureQ @ task, throwFailureToChatOutput @ task ];

        If[ task === $Canceled, throwTop @ StopChat @ cell ];

        task
    ],
    throwInternalFailure
];

submitRefusalFallback // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*refusalFallbackSettings*)

(* The settings stay on the fallback model for the rest of this chat request (including any tool calls that follow),
   and the fallback model does not fall back again if it also refuses. *)
refusalFallbackSettings // beginDefinition;

refusalFallbackSettings[ settings_Association ] := Enclose[
    <|
        settings,
        "Model" -> ConfirmBy[
            resolveFullModelSpec @ { settings[ "Model", "Service" ], settings[ "RefusalFallbackModel" ] },
            AssociationQ,
            "Model"
        ],
        "RefusalFallbackModel" -> None
    |>,
    throwInternalFailure
];

refusalFallbackSettings // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*feTaskQ*)
feTaskQ // beginDefinition;
feTaskQ[ settings_ ] /; $headlessChat := False;
feTaskQ[ settings_ ] := feTaskQ[ settings, settings[ "NotebookWriteMethod" ] ];
feTaskQ[ settings_, "ServiceLink"    ] := False;
feTaskQ[ settings_, "PreemptiveLink" ] := True;
feTaskQ[ settings_, $$unspecified    ] := True;
feTaskQ[ settings_, invalid_         ] := (messagePrint[ "InvalidWriteMethod", invalid ]; True);
feTaskQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*withFETasks*)
withFETasks // beginDefinition;
withFETasks[ False ] := Function[ eval, Block[ { createFETask = #1 & }, eval ], HoldFirst ];
withFETasks[ True  ] := #1 &;
withFETasks // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*writeChunk*)
writeChunk // beginDefinition;

writeChunk[ as: KeyValuePattern[ "ExtractedBodyChunks" -> strings_ ], container_, cell_ ] :=
    Which[
        FailureQ @ strings,
            throwFailureToChatOutput @ strings,
        MatchQ[ strings, { __String } ],
            With[ { chunk = StringJoin @ strings }, writeChunk0[ container, cell, chunk, chunk ] ],
        True,
            updateWorkGroupLabel[ container, cell ]
    ];

(* TODO: this definition is obsolete once LLMServices is widely available: *)
writeChunk[ KeyValuePattern[ "BodyChunk" -> chunk_String ], container_, cell_ ] :=
    writeChunk[ $buffer <> chunk, container, cell ];

(* TODO: this definition is obsolete once LLMServices is widely available: *)
writeChunk[ chunk_String, container_, cell_ ] :=
    Module[ { ws, sep, parts, buffer },
        ws      = WhitespaceCharacter...;
        sep     = "\n\n" | "\r\n\r\n";
        parts   = StringTrim @ StringCases[ chunk, "data:" ~~ ws ~~ json: Except[ "\n" ].. ~~ sep :> json ];
        buffer  = StringDelete[ StringDelete[ chunk, "data:" ~~ ws ~~ parts ~~ sep ], StartOfString ~~ "\n".. ];
        $buffer = buffer;
        writeChunk0[ container, cell, #1 ] & /@ parts
    ];

writeChunk // endDefinition;


writeChunk0 // beginDefinition;

(* TODO: this definition is obsolete once LLMServices is widely available: *)
writeChunk0[ container_, cell_, "" | "[DONE]" | "[DONE]\n\n" ] :=
    Null;

(* TODO: this definition is obsolete once LLMServices is widely available: *)
writeChunk0[ container_, cell_, chunk_String ] :=
    writeChunk0[ container, cell, chunk, Quiet @ Developer`ReadRawJSONString @ chunk ];

(* TODO: this definition is obsolete once LLMServices is widely available: *)
writeChunk0[
    container_,
    cell_,
    chunk_String,
    KeyValuePattern[ "choices" -> { KeyValuePattern[ "delta" -> KeyValuePattern[ "content" -> text_String ] ], ___ } ]
] := writeChunk0[ container, cell, chunk, text ];

(* TODO: this definition is obsolete once LLMServices is widely available: *)
writeChunk0[
    container_,
    cell_,
    chunk_String,
    KeyValuePattern[ "choices" -> { KeyValuePattern @ { "delta" -> <| |>, "finish_reason" -> "stop" }, ___ } ]
] := Null;

(* TODO: this definition is obsolete once LLMServices is widely available: *)
writeChunk0[
    container_,
    cell_,
    chunk_String,
    KeyValuePattern[ "completion" -> text_String ]
] := writeChunk0[ container, cell, chunk, text ];

writeChunk0[ Dynamic[ container_ ], cell_, chunk_String, text_String ] := (

    (* FIXME: figure out what to do here when there's a custom formatter *)
    With[ { newContent = If[ TrueQ @ container[ "StaticWritten" ],
                             appendStringContent[ container[ "DynamicContent" ], text, "KeepWhitespace" ],
                             appendStringContent[ container[ "DynamicContent" ], text ]
                         ] },
        If[ Not @ Or[ Not @ TrueQ @ $dynamicSplit, $cloudNotebooks, workToolCallPendingQ @ container ],
            (* Convert as much of the dynamic content as possible to static boxes and write to cell: *)
            With[ { split = streamingSplit[ newContent, container[ "SplitState" ] ] },
                container[ "SplitState" ] = Last @ split;
                Which[
                    ! StringQ @ First @ split,
                        container[ "DynamicContent" ] = newContent,
                    TrueQ @ container[ "InPlace" ],
                        writeStaticChunkInPlace[ container, cell, First @ split, split[[ 2 ]] ],
                    workGroupsQ @ container && MatchQ[ cell, _CellObject ],
                        container[ "DynamicContent" ] = split[[ 2 ]];
                        writeWorkItems[ container, cell, formatWorkPart[ container, First @ split ] ];
                        container[ "DynamicUpdatePending" ] = True,
                    True,
                        writeDynamicChunkAsStatic[ First @ split, container[ "DynamicBoxObject" ] ];
                        container[ "DynamicContent" ] = split[[ 2 ]];
                        (* The display still includes the content that was just written as static, so it should refresh: *)
                        container[ "DynamicUpdatePending" ] = True
                ];
                (* Runs of tool calls and thoughts are folded into work groups as they stream: *)
                If[ workGroupsQ @ container && MatchQ[ cell, _CellObject ], updateWorkGroup[ container, cell ] ]
            ]
            ,
            container[ "DynamicContent" ] = newContent
        ]
    ];
    container[ "FullContent" ] = appendStringContent[ container[ "FullContent" ], text ];
    If[ TrueQ @ container[ "InPlace" ], checkOutputCell[ container, cell ] ];

    (* Handle auto-opening of assistant cells: *)
    Which[
        errorTaggedQ @ container, processErrorCell[ container, cell ],
        warningTaggedQ @ container, processWarningCell[ container, cell ],
        infoTaggedQ @ container, processInfoCell[ container, cell ],
        untaggedQ @ container, openChatCellOnce[ container, cell ],
        True, Null
    ];

    updateDynamicDisplay @ container
);

writeChunk0[ Dynamic[ container_ ], cell_, chunk_String, other_ ] := (
    (* Only keep the most recent unexpected chunks: *)
    If[ Internal`BagLength @ $chunkDebug >= $maxChunkDebugSize,
        $chunkDebug = Internal`Bag @ Internal`BagPart[ $chunkDebug, -Floor[ $maxChunkDebugSize / 2 ] ;; ]
    ];
    Internal`StuffBag[ $chunkDebug, <| "chunk" -> chunk, "other" -> other |> ]
);

writeChunk0 // endDefinition;

$chunkDebug        = Internal`Bag[ ];
$maxChunkDebugSize = 1000;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*updateDynamicDisplay*)
(* The streaming output display polls the container on a fixed interval (see activeAIAssistantDynamicModule).
   This refreshes it right away at a few key moments: when the first visible text arrives and after content was
   written as static (to avoid showing that part twice). Refreshes are triggered at most every
   `$dynamicTriggerInterval` seconds; a request made too soon stays pending until a later chunk. *)
$dynamicTriggerInterval = 0.1;

updateDynamicDisplay // beginDefinition;
updateDynamicDisplay // Attributes = { HoldFirst };

updateDynamicDisplay[ container_ ] :=
    updateDynamicDisplay[ container, container[ "DynamicTrigger" ] ];

updateDynamicDisplay[ container_, HoldComplete[ trigger_Symbol ] ] :=
    If[ TrueQ @ Or[
            (* Show the first visible text as soon as it arrives (the trigger has not fired yet): *)
            trigger === 0 && visibleTextQ @ container[ "DynamicContent" ],
            (* Otherwise only refresh for a pending request, at most once per interval: *)
            TrueQ @ container[ "DynamicUpdatePending" ] && AbsoluteTime[ ] - trigger >= $dynamicTriggerInterval
        ],
        container[ "DynamicUpdatePending" ] = False;
        trigger = AbsoluteTime[ ]
    ];

(* There's no trigger to update (e.g. cloud notebooks or headless chats): *)
updateDynamicDisplay[ container_, _ ] :=
    Null;

updateDynamicDisplay // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*visibleTextQ*)
visibleTextQ // beginDefinition;
visibleTextQ[ text_String ] := StringContainsQ[ text, Except[ WhitespaceCharacter ] ];
visibleTextQ[ _ ] := False;
visibleTextQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*appendStringContent*)
appendStringContent // beginDefinition;

appendStringContent[ container_, text_String ] := Quiet[
    If[ StringQ @ container,
        autoCorrect @ StringDelete[ container <> convertUTF8 @ text, StartOfString~~Whitespace ],
        autoCorrect @ convertUTF8 @ text
    ],
    $CharacterEncoding::utf8
];

(* The whitespace at the start of text that follows a part written in place is part of the response
   (see writeStaticChunkInPlace): *)
appendStringContent[ container_String, text_String, "KeepWhitespace" ] := Quiet[
    autoCorrect[ container <> convertUTF8 @ text ],
    $CharacterEncoding::utf8
];

appendStringContent[ container_, text_String, _ ] :=
    appendStringContent[ container, text ];

appendStringContent // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*autoCorrect*)
autoCorrect // beginDefinition;

(* The Moonshot tool call rule is tried at every whitespace position, which takes about a quarter to a third of the
   time of a call on typical markdown, so it's only included when the string contains the text that the rule requires: *)
autoCorrect[ string_String ] /; StringContainsQ[ string, "<|tool_calls_section_begin|>" ] :=
    StringReplace[ string, $llmAutoCorrectRules ];

autoCorrect[ string_String ] := StringReplace[ string, $llmAutoCorrectRulesNoMoonshot ];

autoCorrect // endDefinition;


$$specialBoxName = "AudioBox"|"MarkdownImageBox"|"VideoBox";

(* autoCorrect runs on the whole accumulated text for every chunk, so its rules must not start at every character of a
   long run and scan the rest of it each time, which took 1-6 s for a run of 20K spaces, newlines or backslashes
   (#1720). These only match a run from its first character: the lookbehind fails when the character before it is the
   same. It comes after the first character so that it's only tried there, which is cheaper on typical text. *)
$$spaces      = " "  ~~ RegularExpression[ "(?<! {2})" ] ~~ " "...;
$$backslashes = "\\" ~~ RegularExpression[ "(?<!\\\\{2})" ] ~~ "\\"...;

$llmAutoCorrectRulesNoMoonshot := $llmAutoCorrectRulesNoMoonshot = Flatten @ {
    (* No newlines in the whitespace, since StartOfLine matches at every line in a run of newlines: *)
    StartOfLine ~~ Except[ "\n", WhitespaceCharacter ]... ~~ "/command\ncode:" :> "/wl\ncode:",
    $$spaces ~~ "/" ~~ name: Repeated[ Except[ WhitespaceCharacter ], { 1, 80 } ] ~~ " "... ~~ "\n" /;
        toolShortNameQ @ name :>
            "\n/"<>name<>"\n",
    (* Triple backticks used for inline code. The JSON arguments of a service tool call have code blocks on a single
       line too (e.g. markdown for the notebook creation tool), but those have escaped newlines: *)
    "```" ~~ code: (Except[ "\n" | "\\" ] | ("\\" ~~ Except[ "n" | "\n" ])).. ~~ "```" :> "``"<>code<>"``",
    "wolfram_language_evaliator" -> "wolfram_language_evaluator",
    "\\!\\(\\*"~~$$specialBoxName~~"[\"" ~~ Shortest[ uri__ ] ~~ "\"]\\)" :> uri,
    "\\!\\("~~$$specialBoxName~~"[\"" ~~ Shortest[ uri__ ] ~~ "\"]\\)" :> uri,
    "\"\\\\!\\\\(\\\\*"~~$$specialBoxName~~"[\\\"" ~~ Shortest[ uri__ ] ~~ "\\\"]\\\\)\"" :> uri,
    "\"\\\\!\\\\("~~$$specialBoxName~~"[\\\"" ~~ Shortest[ uri__ ] ~~ "\\\"]\\\\)\"" :> uri,
    "<" ~~ uri: $$attachmentURI ~~ ">" :> "<!" <> uri <> "!>",
    "!<" ~~ uri: $$attachmentURI ~~ "!>" :> "<!" <> uri <> "!>",
    (* ============ Entity hallucinations or mojibake ============ *)
    (* Note: If a particular model is frequently using the wrong unicode character instead of \[FreeformPrompt],
       the proper fix is almost certainly to use the `"ReplaceUnicodeCharacters" -> True` setting rather than add
       extra rules here. This setting was recently updated to use a pure ASCII representation of the \[FreeformPrompt]
       character, which should reduce the likelihood of incorrect unicode characters being used instead. *)
    RegularExpression["\\\\u[Ff]351"] -> "\[FreeformPrompt]",
    RegularExpression["\\\\u[Ff][Ff]1[Dd]"] -> "\[FreeformPrompt]",
    (* One rule after the backslashes, so the lookbehind in $$backslashes is only tried once at each backslash. The bare
       "\:ff1d" is a separate rule, since a rule that can start with an optional run ("\\"... ~~ "\:ff1d") made calls
       on text over about 2K characters about 1.5 times as slow: *)
    $$backslashes ~~ Alternatives[
        "\:ff1d",
        "[FreeformInput]",
        "[FreeformEntity]",
        "[FreeformPrompt]",
        "[RawEscape][FreeformPrompt]"
    ] -> "\[FreeformPrompt]",
    "\:ff1d" -> "\[FreeformPrompt]",
    (* ============================================== *)
    "\n<|image_sentinel|>\n" :> "\n",
    "<|image_sentinel|>" :> "",
    "paclet:ref/ResourceFunction/" :> "https://resources.wolframcloud.com/FunctionRepository/resources/",
    "paclet:ref/resource-function/" :> "https://resources.wolframcloud.com/FunctionRepository/resources/",
    (* Short resource URIs from the documentation catalog, e.g. "resource:function/" (see $shortURIPrefixes): *)
    $shortURIExpansionRules,
    StartOfLine ~~ "/functions." -> "/",
    StartOfLine ~~ "[end]" ~~ EndOfLine -> "/end",
    $longNameCharacters
};

(* Add new rules to $llmAutoCorrectRulesNoMoonshot, not here: autoCorrect only uses these rules for strings that contain
   "<|tool_calls_section_begin|>". *)
$llmAutoCorrectRules := $llmAutoCorrectRules = Flatten @ {
    $llmAutoCorrectRulesNoMoonshot,
    toolCalls: StringExpression[
        WhitespaceCharacter...,
        "<|tool_calls_section_begin|>",
        __,
        "<|tool_calls_section_end|>",
        WhitespaceCharacter...
    ] :> rewriteMoonshotToolText @ toolCalls
};

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*rewriteMoonshotToolText*)
rewriteMoonshotToolText // beginDefinition;

rewriteMoonshotToolText[ string_String ] :=
    rewriteMoonshotToolText[ string, $ChatHandlerData[ "ChatNotebookSettings", "ToolMethod" ] ];

rewriteMoonshotToolText[ string_String, method_ ] := Enclose[
    Catch @ Module[ { calls, call, new },
        calls = ConfirmMatch[ StringCases[ string, $moonShotTools, 1 ], { { _String, _String }... }, "Calls" ];
        call = First[ calls, None ];
        new = ConfirmMatch[ rewriteMoonshotToolText[ call, method ], _String | $Failed, "New" ];
        rewriteMoonshotToolText[ string, method ] = If[ FailureQ @ new, string, new ]
    ],
    throwInternalFailure
];

rewriteMoonshotToolText[ { name0_String, params0_String }, method_ ] := Enclose[
    Catch @ Module[ { name, params, toolCall },

        name = ConfirmBy[ StringTrim @ name0, StringQ, "Name" ];
        params = Quiet @ Developer`ReadRawJSONString @ StringTrim @ params0;
        If[ ! AssociationQ @ params, Throw @ $Failed ];

        toolCall = ConfirmBy[ formatToolCallExample[ name, params, method ], StringQ, "Result" ];

        "\n" <> StringDelete[
            StringTrim @ toolCall,
            {
                "\n/exec"~~EndOfString,
                "\nENDTOOLCALL"~~EndOfString
            }
        ]
    ],
    throwInternalFailure
];

rewriteMoonshotToolText[ None, _ ] := $Failed;

rewriteMoonshotToolText // endDefinition;


$moonShotTools = Apply[
    StringExpression,
    Riffle[
        {
            "<|tool_call_begin|>",
            "functions." ~~ name__ ~~ ":" ~~ DigitCharacter..,
            "<|tool_call_argument_begin|>",
            params__,
            "<|tool_call_end|>"
        },
        WhitespaceCharacter...,
        { 1, -1, 2 }
    ]
] :> { name, params };

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*writeDynamicChunkAsStatic*)
writeDynamicChunkAsStatic // beginDefinition;

(* Without work groups (e.g. with a custom "FormatChatOutput"), the static part is written into the cell while the
   response streams (with them, the display shows it, see createStaticParts). It's written as an inline cell before the
   display (the grid of its DynamicModule, see activeAIAssistantDynamicModule), followed by a line break. Without it, a
   narrow part such as a tool call has whatever comes next on the same line, while the final cell has a line break
   after it. The line break is always written: a part without one would put the display in a RowBox with it, and the
   front end splits that RowBox at the next line break that's written. In the assistant window, that replaced a part
   with a copy of the display, and the front end crashed later. The text after a static part only continues on the same
   line in rare cases (e.g. after an inline image), which then look different until the response is finished: *)
writeDynamicChunkAsStatic[ static_String, dynamicBox_BoxObject ] := Enclose[
    Catch @ Module[ { boxObject, settings, reformatted, write },

        boxObject = If[ FailureQ @ NotebookRead @ dynamicBox, Missing[ "BoxRemoved", dynamicBox ], dynamicBox ];

        If[ MatchQ[ boxObject, Missing[ "BoxRemoved", ___ ] ],
            throwTop[ removeTask @ $lastTask; Null ]
        ];

        (* The chat's own settings, which its handlers give in $settings, since an auto-assist chat's handlers can run
           after another chat action has replaced $ChatHandlerData: *)
        settings = ConfirmBy[ $settings, AssociationQ, "Settings" ];

        reformatted = ConfirmMatch[
            If[ TrueQ @ settings[ "AutoFormat" ],
                activeCodeBlocks @ Block[ { $dynamicText = False, $useStaticCodeBlockCache = True }, reformatTextData @ static ],
                { static }
            ],
            $$textDataList,
            "ReformatTextData"
        ];

        write = staticChunkCell @ reformatted;

        NotebookWrite[
            NotebookLocationSpecifier[ ParentBox @ boxObject, "Before" ],
            RowBox @ { write, "\n" },
            None,
            AutoScroll -> False
        ];

    ],
    throwInternalFailure
];

writeDynamicChunkAsStatic // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*In-Place Chat Output*)

(* In main desktop notebooks, the chat output cell has its final form while the response streams:
   Cell[ TextData[ { static..., tail } ], "ChatOutput", ... ], where the tail is an inline cell with the dynamic display
   of the text that isn't static yet (the "DynamicContent"). A completed part of the response is written before the
   tail, and the tail is refreshed so it only shows the text after it (see replaceActiveTail). The parts are formatted
   as they would be in the whole response (see joinTextDataParts in Formatting/Pipeline.wl), so the cell isn't
   rewritten when the response is finished: the tail is replaced with the rest of the response, and the cell options
   are set.

   A tool call is written as soon as the request is received, with progress indicators in place of its result
   ("ActiveToolCall" in the container), and it's replaced with the finished tool call when the result is available.
   In a work group, it's only written when it's finished instead (see "Work Groups").

   Known limitations, to follow up on if they turn out to matter:
   - StopChat still rewrites the whole cell when finished.
   - Until the tail is refreshed, it can show the text of a part that was just written, after that part.
   - If the kernel is quit while a response streams, the tail stays in the cell (see inPlaceTailDynamicModule).
   - A refused response, or parts that don't give the whole response's formatting, rewrite the cell when finished. *)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*inPlaceOutputQ*)
inPlaceOutputQ // beginDefinition;

inPlaceOutputQ[ settings_Association ] := TrueQ @ And[
    ! $cloudNotebooks,
    ! $WorkspaceChat,
    ! $SidebarChat,
    ! $AutomaticAssistance,
    dynamicSplitQ @ settings,
    TrueQ @ settings[ "AutoFormat" ],
    dynamicAutoFormatQ @ settings,
    getProcessingFunction[ settings, "FormatChatOutput" ] === FormatChatOutput,
    getProcessingFunction[ settings, "WriteChatOutputCell" ] === WriteChatOutputCell
];

inPlaceOutputQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*formatStaticChunk*)

(* Formats a part of the response as it would be formatted in the whole response. `trim` gives the ends of the
   response that the part has (see joinTextDataParts): *)
formatStaticChunk // beginDefinition;

formatStaticChunk[ settings_, string_String, trim_ ] :=
    formatStaticChunk[ settings, string, trim, False ];

(* A static part has no work groups, since its blocks are written into the group in progress (see "Work Groups"). The
   whole response is formatted with them (`groups` is True) to compare it with the parts (see finishChatOutputInPlace): *)
formatStaticChunk[ settings_, string_String, trim_, groups_ ] := Enclose[
    ConfirmMatch[
        Block[
            {
                $dynamicText             = False,
                $useStaticCodeBlockCache = True,
                $trimTextDataEnds        = trim,
                $workGroups              = TrueQ @ groups && TrueQ @ $workGroups
            },
            reformatTextData @ string
        ],
        $$textDataList,
        "ReformatTextData"
    ],
    throwInternalFailure
];

formatStaticChunk // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*staticTrim*)

(* The first part that's written starts the response: *)
staticTrim // beginDefinition;
staticTrim[ container_Association ] := If[ TrueQ @ container[ "StaticWritten" ], False, Left ];
staticTrim // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*findOutputBox*)
findOutputBox // beginDefinition;

findOutputBox[ cell_CellObject, id_String ] := Quiet @ MathLink`CallFrontEnd @ FrontEnd`BoxReferenceBoxObject[
    FE`BoxReference[ parentNotebook @ cell, { id } ],
    FE`SearchStart -> cell,
    FE`SearchStop  -> cell
];

findOutputBox // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*replaceActiveTail*)

(* Writes `items` before the tail, or at the end of the response (when `tail` is None) replaces the tail with them. If the
   tail is gone, the output cell was deleted, so the chat is stopped.
   While the response streams, the tail is kept instead of replaced: the front end evaluates the tail's Dynamic
   asynchronously to the chunk handlers, and replacing the tail while the front end waits for that result made the front
   end crash (15.0.1 and 16.0, in about a third of first chats). The tail is refreshed after the write (see refreshTail),
   since it still shows the text that was just written: *)
replaceActiveTail // beginDefinition;

replaceActiveTail[ cell_CellObject, items_List, tail_ ] :=
    With[ { box = findOutputBox[ cell, "DynamicTextDisplay" ] },
        If[ ! MatchQ[ box, _BoxObject ], throwTop[ removeTask @ $lastTask; Null ] ];
        Which[
            tail === None,
                NotebookWrite[ ParentCell @ box, TextData @ items, None, AutoScroll -> False ],
            items =!= { },
                NotebookWrite[
                    NotebookLocationSpecifier[ ParentCell @ box, "Before" ],
                    TextData @ items,
                    None,
                    AutoScroll -> False
                ]
        ]
    ];

replaceActiveTail // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*refreshTail*)
refreshTail // beginDefinition;
refreshTail // Attributes = { HoldFirst };
refreshTail[ container_Symbol ] := refreshTail[ container, container[ "DynamicTrigger" ] ];
refreshTail[ container_Symbol, HoldComplete[ trigger_Symbol ] ] := (
    container[ "DynamicUpdatePending" ] = False;
    trigger = AbsoluteTime[ ]
);
refreshTail[ container_Symbol, _ ] := Null;
refreshTail // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*checkOutputCell*)

(* The tail can't stop the chat when the cell is deleted (a Deinitialization needs an Initialization, see
   inPlaceTailDynamicModule), and a response may have no part to write for a long time, so the chunk handler checks that
   the cell still exists, at most every $outputCellCheckInterval seconds (the check takes well under a millisecond): *)
checkOutputCell // beginDefinition;
checkOutputCell // Attributes = { HoldFirst };

checkOutputCell[ container_, cell_CellObject ] :=
    If[ AbsoluteTime[ ] - Lookup[ container, "CellCheckTime", 0 ] >= $outputCellCheckInterval,
        container[ "CellCheckTime" ] = AbsoluteTime[ ];
        If[ FailureQ @ Quiet @ CurrentValue[ cell, CellStyle ], throwTop[ removeTask @ $lastTask; Null ] ]
    ];

checkOutputCell[ container_, _ ] := Null;

checkOutputCell // endDefinition;

$outputCellCheckInterval = 1;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*writeStaticChunkInPlace*)
writeStaticChunkInPlace // beginDefinition;
writeStaticChunkInPlace // Attributes = { HoldFirst };

(* Runs of tool calls and thoughts go into work groups (see "Work Groups"): *)
writeStaticChunkInPlace[ container_Symbol, cell_CellObject, static_String, rest_String ] /; workGroupsQ @ container := (
    container[ "DynamicContent" ] = rest;
    writeWorkItems[ container, cell, formatStaticChunk[ $settings, static, staticTrim @ container ] ];
    refreshTail @ container
);

writeStaticChunkInPlace[ container_Symbol, cell_CellObject, static_String, rest_String ] :=
    Module[ { items },
        (* The chat's own settings, which its handlers give in $settings (see writeDynamicChunkAsStatic): *)
        items = formatStaticChunk[ $settings, static, staticTrim @ container ];
        container[ "DynamicContent" ] = rest;
        replaceActiveTail[ cell, items, container[ "TailCell" ] ];
        refreshTail @ container;
        addInPlaceItems[ container, items ];
        If[ items =!= { }, container[ "StaticWritten" ] = True ]
    ];

writeStaticChunkInPlace // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*writePendingToolCallInPlace*)

(* Writes the tool call at the end of the dynamic content, and the text before it, while the tool is evaluated. The
   tool call's template gets a BoxID, so it can be replaced when its result is available (see
   writeFinishedToolCallInPlace). A custom "FormatToolCall" gives other boxes, which are tagged with the BoxID instead. If
   the tool call can't be found (e.g. after a /retry was added), it stays in the tail: *)
writePendingToolCallInPlace // beginDefinition;
writePendingToolCallInPlace // Attributes = { HoldFirst };

writePendingToolCallInPlace[ container_Symbol, settings_, cell_CellObject, parser_, found_ ] := Catch[ Module[
    { prefix, call, id, blob, items },

    { prefix, call } = splitPendingToolCall[ container[ "DynamicContent" ], found, parser ];
    (* Without work groups (e.g. with "ForceSynchronous", where the response isn't split while it streams), the tool call
       is written now and replaced when it's finished: *)
    If[ workGroupsQ @ container, Throw[ writePendingToolCallInGroup[ container, settings, cell, prefix, call ], $noPendingToolCall ] ];
    id   = "ChatbookPendingToolCall-" <> createUUID[ ];
    blob = pendingToolCallItems[ settings, call, id, False, streamingToolCallOpenQ @ container ];

    (* Whitespace before the tool call only matters after other parts (e.g. a line break after the text): *)
    items = If[ visibleTextQ @ prefix || (TrueQ @ container[ "StaticWritten" ] && prefix =!= ""),
                formatStaticChunk[ settings, prefix, staticTrim @ container ],
                { }
            ];

    container[ "DynamicContent" ] = "";
    container[ "ActiveToolCall" ] = <| "BoxID" -> id, "String" -> call, "CellObject" -> cell |>;
    replaceActiveTail[ cell, Join[ items, blob ], container[ "TailCell" ] ];
    refreshTail @ container;
    (* The finished tool call takes the place of the BoxID (see writeFinishedToolCallInPlace): *)
    addInPlaceItems[ container, Append[ items, id ] ];
    container[ "StaticWritten" ] = True
], $noPendingToolCall ] // LogChatTiming[ "WritePendingToolCall" ];

writePendingToolCallInPlace // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*splitPendingToolCall*)

(* The text before the tool call in the dynamic content, and the tool call. Throws to $noPendingToolCall if there's no
   tool call. `call` is
   the tool call that toolEvaluation already found at the end of the response, which saves parsing it again (the
   parsers look up all available tools, which takes about 0.3 s). The parser is only used if the dynamic content doesn't
   end with it: *)
splitPendingToolCall // beginDefinition;

splitPendingToolCall[ dynamic_String, call_String, _ ] /; StringEndsQ[ dynamic, call ] :=
    { StringDrop[ dynamic, -StringLength @ call ], call };

splitPendingToolCall[ dynamic_String, _, parser_ ] :=
    With[
        {
            start = Replace[
                parser @ dynamic,
                { { { s_Integer, _Integer }, _ } :> s, _ :> Throw[ Null, $noPendingToolCall ] }
            ]
        },
        { StringTake[ dynamic, start - 1 ], StringDrop[ dynamic, start - 1 ] }
    ];

splitPendingToolCall[ _, _, _ ] := Throw[ Null, $noPendingToolCall ];

splitPendingToolCall // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*pendingToolCallItems*)

(* The formatted pending tool call, whose template (or the boxes of a custom "FormatToolCall") has the BoxID `id`, with
   whitespace at the ends trimmed as given by `trim` (see formatStaticChunk). It's opened if `open` is True. Throws to
   $noPendingToolCall if it has no tool call cell: *)
pendingToolCallItems // beginDefinition;

pendingToolCallItems[ settings_, call_String, id_String, trim_, open_ ] := Module[ { blob },
    blob = Replace[
        Block[ { $pendingToolCall = True }, formatStaticChunk[ settings, call, trim ] ],
        {
            Cell[ BoxData[ TemplateBox[ args_, "ChatToolCallPending", opts___ ] ], "InlineToolCall", rest___ ] :>
                Cell[
                    BoxData @ TemplateBox[ args, "ChatToolCallPending", opts, BoxID -> id ],
                    "InlineToolCall",
                    openToolCallCellOptions[ open, rest ]
                ],
            Cell[ BoxData[ b_ ], "InlineToolCall", rest___ ] :>
                Cell[ BoxData @ TagBox[ b, "ChatbookPendingToolCall", BoxID -> id ], "InlineToolCall", rest ]
        },
        { 1 }
    ];
    If[ FreeQ[ blob, BoxID -> id ], Throw[ Null, $noPendingToolCall ] ];
    blob
];

pendingToolCallItems // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*openToolCallCellOptions*)

(* The options of a pending tool call's cell, which is opened if it was opened while its arguments streamed (see
   withStreamingToolCallState): *)
openToolCallCellOptions // beginDefinition;

openToolCallCellOptions[ True, a___, TaggingRules -> rules_Association, b___ ] :=
    Sequence[ a, TaggingRules -> <| rules, "Open" -> True |>, b ];

openToolCallCellOptions[ _, rest___ ] :=
    Sequence @ rest;

openToolCallCellOptions // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*streamingToolCallOpenQ*)

(* Whether the tool call was opened while its arguments streamed. The display shows the next tool call closed: *)
streamingToolCallOpenQ // beginDefinition;
streamingToolCallOpenQ // Attributes = { HoldFirst };

streamingToolCallOpenQ[ container_Symbol ] :=
    With[ { open = TrueQ @ container[ "StreamingToolCallOpen" ] || TrueQ @ container[ "WorkGroupToolCallOpen" ] },
        container[ "StreamingToolCallOpen"  ] = False;
        container[ "WorkGroupToolCallOpen"  ] = False;
        container[ "ResetStreamingToolCall" ] = True;
        container[ "ResetWorkGroupToolCall" ] = True;
        open
    ];

streamingToolCallOpenQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*writePendingToolCallAsStatic*)

(* With work groups, the pending tool call goes into its group (see writePendingToolCallInGroup). Otherwise, chat outputs
   that aren't written in place (the sidebar, the assistant window, and other streaming outputs that are split into
   static parts, see writeDynamicChunkAsStatic) get the pending tool call as a static part before the dynamic display,
   so it can be opened while the tool is evaluated, as in main notebooks. The part is tagged with a
   BoxID, and it's replaced with the finished tool call when the result is available (see
   writeFinishedToolCallAsStatic). Writing into the tool call's own inline cell instead can crash the front end in the
   sidebar. The text before the tool call is in the same part, as it would be when the tool call is finished (the parts
   are inline cells, so line breaks in one part don't apply to the next). Like the other static parts, the part is
   trimmed, and since a tool call is always followed by a line break (see appendToolResult), one is written after it.
   The line break is outside the tagged part, so it stays when the finished tool call replaces the part. The whole cell
   is still rewritten when the response is finished. *)
writePendingToolCallAsStatic // beginDefinition;
writePendingToolCallAsStatic // Attributes = { HoldFirst };

writePendingToolCallAsStatic[ container_Symbol, settings_, cell_CellObject, parser_, found_ ] := Catch[ Module[
    { prefix, call, dynamicBox, id, chunkID, blob },

    { prefix, call } = splitPendingToolCall[ container[ "DynamicContent" ], found, parser ];
    If[ workGroupsQ @ container, Throw[ writePendingToolCallInGroup[ container, settings, cell, prefix, call ], $noPendingToolCall ] ];

    dynamicBox = container[ "DynamicBoxObject" ];
    If[ ! MatchQ[ dynamicBox, _BoxObject ] || FailureQ @ NotebookRead @ dynamicBox, Throw[ Null, $noPendingToolCall ] ];
    id      = "ChatbookPendingToolCall-" <> createUUID[ ];
    chunkID = id <> "-Chunk";
    blob    = pendingToolCallItems[ settings, prefix <> call, id, True, streamingToolCallOpenQ @ container ];

    NotebookWrite[
        NotebookLocationSpecifier[ ParentBox @ dynamicBox, "Before" ],
        RowBox @ { TagBox[ staticChunkCell @ blob, "ChatbookPendingToolCall", BoxID -> chunkID ], "\n" },
        None,
        AutoScroll -> False
    ];

    container[ "DynamicContent" ] = "";
    container[ "ActiveToolCall" ] = <|
        "BoxID"      -> id,
        "ChunkBoxID" -> chunkID,
        "String"     -> prefix <> call,
        "CellObject" -> cell
    |>;
    container[ "DynamicUpdatePending" ] = True;
    container[ "StaticToolCallWritten" ] = True;
    updateDynamicDisplay @ container
], $noPendingToolCall ] // LogChatTiming[ "WritePendingToolCall" ];

writePendingToolCallAsStatic // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*staticToolCallQ*)
(* Whether a pending tool call is written as a static part (see writePendingToolCallAsStatic). Like the other static
   parts, this needs the dynamic split (see writeChunk0). It's called after the response, outside the chunk handlers, so
   it checks the settings instead of $dynamicSplit: *)
staticToolCallQ // beginDefinition;

staticToolCallQ[ settings_Association ] := TrueQ @ And[
    $WorkspaceChat || $SidebarChat,
    ! $cloudNotebooks,
    ! $headlessChat,
    dynamicSplitQ @ settings,
    settings[ "AutoFormat" ]
];

staticToolCallQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*writeFinishedToolCallAsStatic*)
writeFinishedToolCallAsStatic // beginDefinition;
writeFinishedToolCallAsStatic // Attributes = { HoldFirst };

writeFinishedToolCallAsStatic[ container_Symbol, settings_, append_String ] := Catch[ Module[
    { active, chunk, box, items },
    active = container[ "ActiveToolCall" ];
    KeyDropFrom[ container, "ActiveToolCall" ];
    chunk = findOutputBox[ active[ "CellObject" ], active[ "ChunkBoxID" ] ];
    box   = findOutputBox[ active[ "CellObject" ], active[ "BoxID" ] ];
    If[ ! MatchQ[ chunk, _BoxObject ], Throw[ Null, $noPendingToolCall ] ];
    items = Block[
        { $openToolCallBoxes = TrueQ @ $openToolCallBoxes || MatchQ[ box, _BoxObject ] && pendingToolCallOpenQ @ box },
        formatStaticChunk[ settings, active[ "String" ] <> append, True ]
    ];
    NotebookWrite[ chunk, staticChunkCell @ items, None, AutoScroll -> False ]
], $noPendingToolCall ] // LogChatTiming[ "WriteFinishedToolCall" ];

writeFinishedToolCallAsStatic // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*writeFinishedToolCallInGroup*)

(* Writes a finished tool call into its work group (see writePendingToolCallInGroup), opened if it was opened while its
   arguments streamed. In place, its whitespace is kept as in the whole response (see writeWorkItems). The group is still
   in progress, since the chunks of the next response wait until the tool call is written (see workToolCallPendingQ): *)
writeFinishedToolCallInGroup // beginDefinition;
writeFinishedToolCallInGroup // Attributes = { HoldFirst };

writeFinishedToolCallInGroup[ container_Symbol, settings_, append_String ] :=
    With[ { active = container[ "ActiveToolCall" ] },
        writeWorkItems[
            container,
            active[ "CellObject" ],
            Block[ { $openToolCallBoxes = TrueQ @ $openToolCallBoxes || TrueQ @ active[ "Open" ] },
                formatStaticChunk[ settings, active[ "WorkGroupString" ] <> append, ! TrueQ @ container[ "InPlace" ] ]
            ]
        ];
        KeyDropFrom[ container, "ActiveToolCall" ];
    ] // LogChatTiming[ "WriteFinishedToolCall" ];

writeFinishedToolCallInGroup // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*writePendingToolCallInGroup*)

(* A tool call in a work group is only written when it's finished (see writeFinishedToolCallInGroup), and the group's
   header shows it while it's evaluated, since replacing the pending tool call with the finished one can crash the front
   end (see "Work Groups"). The text before the tool call is a static part: *)
writePendingToolCallInGroup // beginDefinition;
writePendingToolCallInGroup // Attributes = { HoldFirst };

writePendingToolCallInGroup[ container_Symbol, settings_, cell_CellObject, prefix_String, call_String ] :=
    With[ { open = streamingToolCallOpenQ @ container, label = pendingToolCallLabel @ call },
        container[ "DynamicContent" ] = "";
        writeWorkItems[ container, cell, formatWorkPart[ container, prefix ] ];
        ensureWorkGroup[ container, cell ];
        container[ "WorkLabel" ] = None;
        setWorkGroupLabel[ container, cell, label ];
        container[ "ActiveToolCall" ] = <| "WorkGroupString" -> call, "CellObject" -> cell, "Open" -> open |>;
        If[ TrueQ @ container[ "InPlace" ],
            refreshTail @ container,
            container[ "DynamicUpdatePending" ] = True;
            updateDynamicDisplay @ container
        ]
    ];

writePendingToolCallInGroup // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*staticChunkCell*)
(* A static part of a chat output that isn't written in place (see writeDynamicChunkAsStatic and createStaticParts): *)
staticChunkCell // beginDefinition;
staticChunkCell[ items_List ] := Cell[
    TextData @ items,
    If[ TrueQ @ $SidebarChat, "NotebookAssistant`Sidebar`ChatOutput", "ChatOutput" ],
    Background -> None,
    CellFrame  -> 0
];
staticChunkCell // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*activeCodeBlocks*)
(* Code blocks in static parts that are written while streaming show inactive buttons until the cell is rewritten: *)
activeCodeBlocks // beginDefinition;

activeCodeBlocks[ items_ ] := ReplaceAll[
    items,
    {
        TemplateBox[ c_, "NotebookAssistant`Sidebar`ChatCodeBlockTemplate", rest___ ] :>
            If[ TrueQ @ $highlightDynamicContent,
                FrameBox[ TemplateBox[ c, "NotebookAssistant`Sidebar`ChatCodeBlockTemplateActive", rest ], FrameStyle -> RGBColor[ 0.8, 0.3, 0.8 ] ],
                TemplateBox[ c, "NotebookAssistant`Sidebar`ChatCodeBlockTemplateActive", rest ]
            ],
        TemplateBox[ c_, "ChatCodeBlockTemplate", rest___ ] :>
            If[ TrueQ @ $highlightDynamicContent,
                FrameBox[ TemplateBox[ c, "ChatCodeBlockTemplateActive", rest ], FrameStyle -> RGBColor[ 0.8, 0.3, 0.8 ] ],
                TemplateBox[ c, "ChatCodeBlockTemplateActive", rest ]
            ]
    }
];

activeCodeBlocks // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*writeFinishedToolCallInPlace*)

(* Replaces the pending tool call with the finished one (the tool call string followed by `append`, which has the
   result), opened if the user has opened the pending one: *)
writeFinishedToolCallInPlace // beginDefinition;
writeFinishedToolCallInPlace // Attributes = { HoldFirst };

writeFinishedToolCallInPlace[ container_Symbol, settings_, append_String ] := Catch[ Module[ { active, box, items },
    active = container[ "ActiveToolCall" ];
    KeyDropFrom[ container, "ActiveToolCall" ];
    box = findOutputBox[ active[ "CellObject" ], active[ "BoxID" ] ];
    If[ ! MatchQ[ box, _BoxObject ], Throw[ Null, $noPendingToolCall ] ];
    items = Block[ { $openToolCallBoxes = TrueQ @ $openToolCallBoxes || pendingToolCallOpenQ @ box },
        formatStaticChunk[ settings, active[ "String" ] <> append, False ]
    ];
    NotebookWrite[ ParentCell @ box, TextData @ items, None, AutoScroll -> False ];
    container[ "InPlaceItems" ] = Flatten @ Replace[ container[ "InPlaceItems" ], active[ "BoxID" ] -> items, { 1 } ]
], $noPendingToolCall ] // LogChatTiming[ "WriteFinishedToolCall" ];

writeFinishedToolCallInPlace // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*pendingToolCallOpenQ*)

(* The open state of a pending tool call, which is in the tagging rules of its "InlineToolCall" cell (see the
   "ChatToolCallPending" style): *)
pendingToolCallOpenQ // beginDefinition;
pendingToolCallOpenQ[ box_BoxObject ] := TrueQ @ CurrentValue[ ParentCell @ box, { TaggingRules, "Open" } ];
pendingToolCallOpenQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*writeFinalCell*)
writeFinalCell // beginDefinition;

(* A refused response discards the output so far, which may already be in the cell, so the cell is rewritten then (see
   handleRefusal): *)
(* An empty response (the "FullContent" is still the progress indicator) is handled by writeReformattedCell: *)
writeFinalCell[
    settings_,
    container: KeyValuePattern @ { "InPlace" -> True, "FullContent" -> _String },
    cell_CellObject
] /;
    ! TrueQ @ container[ "RewriteOnFinish" ] :=
        finishChatOutputInPlace[ settings, container, cell ];

writeFinalCell[ settings_, container_, cell_ ] :=
    writeReformattedCell[ settings, container, cell ];

writeFinalCell // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*addInPlaceItems*)

(* The items that are written in place are kept, so they can be compared with the whole response when it's finished
   (see finishChatOutputInPlace): *)
addInPlaceItems // beginDefinition;
addInPlaceItems // Attributes = { HoldFirst };
addInPlaceItems[ container_Symbol, items_List ] :=
    container[ "InPlaceItems" ] = Join[ Replace[ container[ "InPlaceItems" ], Except[ _List ] -> { } ], items ];
addInPlaceItems // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*sameInPlaceItemsQ*)

(* Whether the items in the cell display the same as the whole response. Adjacent strings are joined, and the open state
   of tool calls is ignored, since the user can open them while the response streams: *)
sameInPlaceItemsQ // beginDefinition;
sameInPlaceItemsQ[ a_List, b_List ] := normalizeInPlaceItems @ a === normalizeInPlaceItems @ b;
sameInPlaceItemsQ // endDefinition;

normalizeInPlaceItems // beginDefinition;
normalizeInPlaceItems[ items_List ] := DeleteCases[
    Flatten @ Replace[
        Split[
            items /. Cell[ a___, "InlineToolCall", b___, TaggingRules -> r_Association, c___ ] :>
                Cell[ a, "InlineToolCall", b, TaggingRules -> KeyDrop[ r, "Open" ], c ],
            StringQ[ #1 ] && StringQ[ #2 ] &
        ],
        s: { __String } :> StringJoin @ s,
        { 1 }
    ],
    ""
];
normalizeInPlaceItems // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*finishChatOutputInPlace*)

(* Replaces the tail with the rest of the response, and gives the cell the options that reformatCell would give it. A
   paged output (a chat input that was evaluated again, see prepareChatOutputPage) gets the response as its new page,
   which is read back from the cell, so its contents (e.g. the open state of tool calls) aren't rewritten.
   If the parts that were written don't give the same result as the whole response (e.g. a part was split where the
   whole response doesn't split, or a tool call failed after it was written), the cell is rewritten instead: *)
finishChatOutputInPlace // beginDefinition;

finishChatOutputInPlace[ settings_, container_Association, cell_CellObject ] := Enclose[
    Catch @ Block[ { $workGroupDurations = containerWorkDurations @ container },
    Module[ { string, rest, restItems, items, tag, pageData, content, rules },
        string    = ConfirmBy[ StringTrim @ container[ "FullContent" ], StringQ, "String" ];
        rest      = Replace[ container[ "DynamicContent" ], Except[ _String ] -> "" ];
        restItems = formatStaticChunk[ settings, rest, If[ TrueQ @ container[ "StaticWritten" ], Right, True ] ];
        { items, restItems } = ConfirmMatch[ finishInPlaceWorkGroup[ container, cell, restItems ], { _List, _List }, "Items" ];

        (* An output that wasn't grouped while it streamed (e.g. with "ForceSynchronous") is rewritten with its groups: *)
        If[ ! sameInPlaceItemsQ[ Join[ items, restItems ], formatStaticChunk[ settings, string, True, True ] ],
            Throw @ Block[ { $keepOpenToolCalls = True }, writeReformattedCell[ settings, string, cell ] ]
        ];

        replaceActiveTail[ cell, restItems, None ];
        removeWorkGroupTails[ container, cell ];

        tag = ConfirmMatch[
            Replace[ CurrentValue[ cell, { TaggingRules, "MessageTag" } ], $Failed -> Inherited ],
            _String|Inherited,
            "Tag"
        ];

        pageData = CurrentValue[ cell, { TaggingRules, "PageData" } ];
        content  = If[ AssociationQ @ pageData,
                       ConfirmMatch[ First @ NotebookRead @ cell, _TextData, "Content" ],
                       TextData @ { }
                   ];

        rules = ConfirmBy[
            makeReformattedCellTaggingRules[ settings, string, tag, content, pageData ],
            AssociationQ,
            "TaggingRules"
        ];

        SetOptions[
            cell,
            CellAutoOverwrite  -> True,
            CellDingbat        -> Inherited,
            CellEditDuplicate  -> Inherited,
            Editable           -> Inherited,
            GeneratedCell      -> True,
            Initialization     -> Inherited,
            LanguageCategory   -> Inherited,
            LineIndent         -> Inherited,
            Selectable         -> Inherited,
            ShowAutoSpellCheck -> Inherited,
            ShowCursorTracker  -> Inherited,
            TaggingRules       -> rules
        ];

        (* Options with sub-options are only removed one sub-option at a time: *)
        CurrentValue[ cell, { PrivateCellOptions, "ContentsOpacity" } ] = Inherited;
        CurrentValue[ cell, { CodeAssistOptions, "AutoDetectHyperlinks" } ] = Inherited;
        CurrentValue[ cell, { CellTrayWidgets, "ChatFeedback", "Visible" } ] = True;

        $lastChatString = string;
        $lastWorkDurations = Lookup[ rules, "WorkDurations", None ];
        $reformattedCell = None;
        attachChatOutputMenu @ cell;
        returnFocusToChatbar[ ]
    ] ],
    throwInternalFailure
];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*finishInPlaceWorkGroup*)

(* The items that were written in place, and the items of the text that wasn't written yet. A work group that's still
   in progress ends with the response (see "Work Groups"). The blocks at the start of the text that wasn't written (e.g.
   a thought followed by a short answer, which isn't split from it) are written into the group. The whitespace after its
   last block comes before the text that follows, or is trimmed if nothing follows, as at the end of the whole
   response: *)
finishInPlaceWorkGroup // beginDefinition;

finishInPlaceWorkGroup[ container0_Association, cell_CellObject, rest0_List ] :=
    Module[ { container = container0, rest = rest0, lead, group, seconds },
        If[ ! workGroupActiveQ @ container,
            { Replace[ container[ "InPlaceItems" ], Except[ _List ] -> { } ], rest },
            { lead, rest } = splitLeadingWork[ rest, $$workCell ];
            Which[
                lead =!= { },
                    insertWorkItems[ container, cell, Join[ container[ "WorkGroup", "Whitespace" ], lead ] ],
                (* Text that arrived while a tool call waited to be finished (see workToolCallPendingQ): *)
                rest =!= { },
                    rest = Join[ container[ "WorkGroup", "Whitespace" ], rest ]
            ];
            group   = container[ "WorkGroup" ];
            seconds = workGroupSeconds @ $workGroupDurations[[ group[ "Index" ] ]];
            writeWorkGroupHeader[ cell, group, TemplateBox[ { seconds }, "ChatWorkGroupHeader" ] ];
            {
                Replace[
                    container[ "InPlaceItems" ],
                    group[ "ID" ] -> makeWorkGroupCell[ joinWorkGroupItems @ group[ "Items" ], seconds ],
                    { 1 }
                ],
                rest
            }
        ]
    ];

finishInPlaceWorkGroup // endDefinition;

finishChatOutputInPlace // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Work Groups*)

(* While a response streams, a run of tool calls, thoughts and discarded material is folded into a work group (see
   Formatting/WorkGroups.wl) from when it starts, in chat notebooks (in place) as well as in the sidebar and the
   assistant window (static parts):
   - The group is written as a static part once the lexer has read the line that starts the run (see startWorkGroup), or
     when a static part has a block and no group is in progress. In place, its content cell has an inner tail (see
     workGroupTailDynamicModule), and each finished block of the run (a static part, or a finished tool call) is written
     into the content before it, so it's a real cell that can be opened while the response streams. The sidebar and the
     assistant window differ (see below).
   - A tool call is only written into the group when it's finished: the header shows it while it's evaluated (see
     writePendingToolCallInGroup). Replacing a pending tool call with the finished one sometimes crashes the front end in
     chat notebooks when the tool takes a few seconds, also without groups (about one replayed response in three on
     16.0 for Windows), and more often in the content of a group. The chunks of the next response, which is requested
     before the finished tool call is written, wait for it (see workToolCallPendingQ).
   - The inner tail shows the block that's still streaming while the group is open. It reads the group's open state, so
     nothing in a closed group is formatted while it streams.
   - The main tail leaves out the blocks at the start of the text that hasn't been written ($workGroupMode
     "SkipLeading"), and gives the label of the current block, which the chunk handlers write into the header.
   - The header shows the time since the group started, which the front end's "System" kernel updates, so it keeps
     running while a tool is evaluated.
   - When visible text follows the run (see workRunEndedQ), or a static part has text after a block, the group is
     finished: its header says how long it took. The inner tails stay until the response is finished, showing nothing.
   The container has the group in progress ("WorkGroup"), and the start and end of each group of the response
   ("WorkGroupTimes"), which the final formatting uses (see containerWorkDurations).

   If the kernel quits while a group in a chat notebook is in progress, the group is left in the output like the tail,
   and its header keeps counting the time (also when the notebook is saved and opened again), since only the kernel
   replaces it.

   The sidebar and the assistant window crashed the front end when the kernel wrote into the content of a group while
   the response streamed: text inserted before an inline cell, a box replaced along with an inline cell in it, and
   (about one response in three) a box at the end of the content replaced with a block. There, the kernel doesn't write
   into the cell at all while the response streams: a group is a static part that the streaming display shows (see
   createStaticParts), and Dynamics show its header and blocks from symbols (see workGroupDynamicCell). An open group
   there only shows finished blocks: the header shows the block that's streaming or being evaluated. The whole cell is
   rewritten when the response is finished. *)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*workGroupsQ*)

(* Whether the response folds its work while it streams. This needs the static parts of the dynamic split (see
   writeChunk0), and the default formatter, which leaves out the blocks of the group from the tail. It's decided once
   for each response: *)
workGroupsQ // beginDefinition;
workGroupsQ // Attributes = { HoldFirst };

workGroupsQ[ container_Symbol ] := (
    If[ ! KeyExistsQ[ container, "WorkGroups" ],
        container[ "WorkGroups" ] = TrueQ @ And[ $dynamicSplit, AssociationQ @ $settings, workGroupSettingsQ @ $settings ]
    ];
    container[ "WorkGroups" ]
);

workGroupsQ // endDefinition;

(* The rest of what work groups need. The streaming display also checks it before the response starts (see
   activeAIAssistantDynamicModule): *)
workGroupSettingsQ // beginDefinition;

workGroupSettingsQ[ settings_Association ] := TrueQ @ And[
    $workGroups,
    ! $cloudNotebooks,
    settings[ "AutoFormat" ],
    getProcessingFunction[ settings, "FormatChatOutput" ] === FormatChatOutput
];

workGroupSettingsQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*workGroupActiveQ*)
workGroupActiveQ // beginDefinition;
workGroupActiveQ[ container_Association ] := AssociationQ @ Lookup[ container, "WorkGroup" ];
workGroupActiveQ[ _ ] := False;
workGroupActiveQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*workToolCallPendingQ*)

(* Whether a tool call waits to be finished. The next response is requested before the finished tool call is written
   (see toolEvaluation), and its first chunks could finish the work group before the tool call is written into it, so
   they're only collected until then (see writeChunk0): *)
workToolCallPendingQ // beginDefinition;
workToolCallPendingQ // Attributes = { HoldFirst };
workToolCallPendingQ[ container_Symbol ] := KeyExistsQ[ container, "ActiveToolCall" ] && workGroupsQ @ container;
workToolCallPendingQ // endDefinition;

(* The state of the work groups of a response that was refused, which the fallback response doesn't continue (see
   handleRefusal): *)
$refusedWorkGroupKeys = { "WorkGroup", "WorkGroupTimes", "WorkLabel" };

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*updateWorkGroup*)

(* After each chunk: a run that has started in the text that hasn't been written gets its group, a group whose run is
   followed by visible text is finished, and the header shows the current block: *)
updateWorkGroup // beginDefinition;
updateWorkGroup // Attributes = { HoldFirst };

updateWorkGroup[ container_Symbol, cell_CellObject ] := Which[
    workGroupActiveQ @ container && workRunEndedQ @ container[ "DynamicContent" ],
        finishWorkGroup[ container, cell, True ],
    workGroupActiveQ @ container,
        setWorkGroupLabel[ container, cell, container[ "WorkLabel" ] ],
    ! MatchQ[ container[ "SplitState" ], KeyValuePattern[ "Mode" -> "Think"|"Tool" ] ],
        If[ TrueQ @ container[ "WorkRunMissed" ], container[ "WorkRunMissed" ] = False ],
    (* The lexer also finds lines that don't start a run (e.g. inline code with a think tag), and stays in that mode, so
       the text is only searched once (see startWorkGroup): *)
    TrueQ @ container[ "WorkRunMissed" ],
        Null,
    True,
        startWorkGroup[ container, cell ]
];

updateWorkGroup // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*updateWorkGroupLabel*)

(* After a body chunk without text, the header shows the label that the tail found since the last chunk. The tail finds
   it after the chunk that changed the text, so without this, the header would wait for the next text: the start of a
   service tool call is followed by none until its complete request arrives (see toolCallStartHandler), while the body
   chunks with its arguments keep arriving. While a tool call waits to be finished, the header shows it (see
   workToolCallPendingQ): *)
updateWorkGroupLabel // beginDefinition;

updateWorkGroupLabel[ Dynamic[ container_ ], cell_CellObject ] /;
    workGroupActiveQ @ container && ! workToolCallPendingQ @ container :=
        setWorkGroupLabel[ container, cell, container[ "WorkLabel" ] ];

updateWorkGroupLabel[ _, _ ] :=
    Null;

updateWorkGroupLabel // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*startWorkGroup*)

(* Writes the text before the run that has started as a static part, and the group for the run. The lexer only enters
   the mode of a run once it has read the whole line, so a run that it found is always found here. If there's none, the
   lexer found a line that doesn't start a run, and it isn't searched again until the lexer leaves that mode (a block
   that follows still gets a group once it's written, see writeWorkItems): *)
startWorkGroup // beginDefinition;
startWorkGroup // Attributes = { HoldFirst };

startWorkGroup[ container_Symbol, cell_CellObject ] :=
    With[ { content = container[ "DynamicContent" ] },
        With[ { pos = If[ StringQ @ content, workRunStart @ content, None ] },
            If[ IntegerQ @ pos,
                container[ "DynamicContent" ] = StringDrop[ content, pos - 1 ];
                container[ "SplitState"     ] = None;
                writeWorkItems[ container, cell, formatWorkPart[ container, StringTake[ content, pos - 1 ] ] ];
                ensureWorkGroup[ container, cell ],
                container[ "WorkRunMissed" ] = True
            ]
        ]
    ];

startWorkGroup // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*formatWorkPart*)

(* Formats a static part as writeStaticChunkInPlace or writeDynamicChunkAsStatic would. Whitespace before the first
   block only matters after other parts: *)
formatWorkPart // beginDefinition;
formatWorkPart // Attributes = { HoldFirst };

formatWorkPart[ container_Symbol, text_String ] := Which[
    ! visibleTextQ @ text && ! (TrueQ @ container[ "StaticWritten" ] && text =!= ""),
        { },
    TrueQ @ container[ "InPlace" ],
        formatStaticChunk[ $settings, text, staticTrim @ container ],
    True,
        activeCodeBlocks @ formatStaticChunk[ $settings, text, True ]
];

formatWorkPart // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*writeWorkItems*)

(* Writes the formatted items of a static part: the blocks go into the group in progress (which is started if needed),
   and anything else is written after it as usual, which finishes the group. Whitespace after a block waits for the next
   item, since it's in the group if a block follows: *)
writeWorkItems // beginDefinition;
writeWorkItems // Attributes = { HoldFirst };

writeWorkItems[ container_Symbol, cell_CellObject, items_List ] :=
    Module[ { text = { }, work = { }, pending },
        pending = If[ workGroupActiveQ @ container, container[ "WorkGroup", "Whitespace" ], { } ];
        Scan[
            Function[
                item,
                Which[
                    MatchQ[ item, $$workCell ],
                        writeWorkText[ container, cell, text, text ];
                        text = { };
                        ensureWorkGroup[ container, cell ];
                        work = Join[ work, pending, { item } ];
                        pending = { },
                    workGroupActiveQ @ container && MatchQ[ item, $$whitespaceOnly ],
                        AppendTo[ pending, item ],
                    workGroupActiveQ @ container,
                        insertWorkItems[ container, cell, work ];
                        work = { };
                        finishWorkGroup[ container, cell, False ];
                        text = Join[ pending, { item } ];
                        pending = { },
                    True,
                        AppendTo[ text, item ]
                ]
            ],
            items
        ];
        insertWorkItems[ container, cell, work ];
        writeWorkText[ container, cell, text, text ];
        If[ workGroupActiveQ @ container, container[ "WorkGroup", "Whitespace" ] = pending ];
    ];

writeWorkItems // endDefinition;

$$whitespaceOnly = _String? (StringMatchQ[ WhitespaceCharacter... ]);

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*writeWorkText*)

(* Writes items outside of the groups: before the tail of an in-place output, where `record` is what's kept for the
   comparison with the whole response (see finishChatOutputInPlace), or as a static part that the streaming display
   shows (see createStaticParts). If that display was removed (e.g. its window was closed), the response stops here,
   since nothing would show it (tool calls that follow in the same group don't check this): *)
writeWorkText // beginDefinition;
writeWorkText // Attributes = { HoldFirst };

writeWorkText[ container_Symbol, cell_, { }, _ ] :=
    Null;

writeWorkText[ container_Symbol, cell_CellObject, items_List, record_List ] /; TrueQ @ container[ "InPlace" ] := (
    replaceActiveTail[ cell, items, container[ "TailCell" ] ];
    refreshTail @ container;
    addInPlaceItems[ container, record ];
    container[ "StaticWritten" ] = True
);

writeWorkText[ container_Symbol, cell_, items_List, _ ] := (
    If[ TrueQ @ container[ "OutputRemoved" ], throwTop[ removeTask @ $lastTask; Null ] ];
    appendStaticPart[ container, { staticChunkCell @ items, "\n" } ]
);

writeWorkText // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*createStaticParts*)

(* The static parts of a response with work groups in the sidebar and the assistant window (and other outputs that aren't
   written in place) are shown by its streaming display, and the kernel doesn't write them into the cell while the
   response streams. The front end formats the cell while it waits for the display's Dynamic, and it handles the
   kernel's front end calls in the middle of that. Parts that were written into the cell then were sometimes left with a
   parent that was freed when the cell was rewritten, so the front end crashed later (e.g. when a tooltip was shown), and
   sometimes the front end and the kernel waited for each other until the front end was killed.

   The parts are a linked list of symbols. A link is None until the next part arrives, and then it's the part's boxes
   and the next link. Each link is shown by a Dynamic of its own (see staticPartsView), so a new part only updates the
   Dynamic of the last link, and the part is sent to the front end once. Each link nests the rest one box deeper, and the
   front end crashes when that's a few hundred boxes deep, so the list is split into chunks: a chunk is a symbol that's
   None while it shows the links of its parts, and a full chunk shows all of its parts in one row (sending them again
   once), followed by the next chunk (see appendStaticPart). So the parts are at most N/M + M boxes deep, with M parts in
   a chunk ($staticPartsChunkSize).

   The container has the symbols, so that they can be cleared after the response (see clearStreamingSymbols), and the
   chunk and the link where the next part goes. Since the parts are in the kernel, quitting the kernel while the response
   streams loses what was shown. *)
createStaticParts // beginDefinition;
createStaticParts // Attributes = { HoldFirst };

createStaticParts[ container_ ] :=
    With[ { chunk = newStaticPartSymbol[ ], link = newStaticPartSymbol[ ] },
        If[ AssociationQ @ container,
            container[ "StaticParts" ] = <|
                "Symbols" -> { chunk, link },
                "Chunk"   -> chunk,
                "Link"    -> link,
                "Parts"   -> { }
            |>
        ];
        Join[ chunk, link ]
    ];

createStaticParts // endDefinition;


$staticPartsChunkSize = 20;


newStaticPartSymbol // beginDefinition;
newStaticPartSymbol[ ] := Module[ { symbol }, symbol = None; HoldComplete @ symbol ];
newStaticPartSymbol // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*appendStaticPart*)

(* The last link gets the part and the next link, unless that fills the chunk: then the chunk gets all its parts and the
   next chunk. The new symbols are in the container before they're shown, so that they're cleared with the others: *)
appendStaticPart // beginDefinition;
appendStaticPart // Attributes = { HoldFirst };

appendStaticPart[ container_Symbol, boxes_List ] :=
    With[ { state = container[ "StaticParts" ], parts = Append[ container[ "StaticParts", "Parts" ], boxes ] },
        If[ Length @ parts < $staticPartsChunkSize,
            With[ { link = newStaticPartSymbol[ ] },
                container[ "StaticParts" ] = <|
                    state,
                    "Symbols" -> Append[ state[ "Symbols" ], link ],
                    "Link"    -> link,
                    "Parts"   -> parts
                |>;
                setStaticPart[ state[ "Link" ], { boxes, link } ]
            ],
            With[ { chunk = newStaticPartSymbol[ ], link = newStaticPartSymbol[ ] },
                container[ "StaticParts" ] = <|
                    "Symbols" -> Join[ state[ "Symbols" ], { chunk, link } ],
                    "Chunk"   -> chunk,
                    "Link"    -> link,
                    "Parts"   -> { }
                |>;
                setStaticPart[ state[ "Chunk" ], { keepStreamingGroupsOpen[ Join @@ parts ], Join[ chunk, link ] } ]
            ]
        ]
    ];

appendStaticPart // endDefinition;


setStaticPart // beginDefinition;
setStaticPart[ HoldComplete[ symbol_Symbol ], value_ ] := (symbol = value; Null);
setStaticPart // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*keepStreamingGroupsOpen*)

(* When a full chunk shows its parts again, the front end makes their groups again, and they would be closed. The open
   state of a group in progress is in a symbol too (see workGroupDynamicCell), so the groups that are open stay open: *)
keepStreamingGroupsOpen // beginDefinition;

keepStreamingGroupsOpen[ boxes_List ] := ReplaceAll[
    boxes,
    group: Cell[ __, "ChatWorkGroup", ___ ] /; ! FreeQ[ group, HoldPattern[ open_Symbol = TrueQ[ _CurrentValue ] ] /; TrueQ @ open ] :>
        Append[ group, TaggingRules -> <| "WorkGroupOpen" -> True |> ]
];

keepStreamingGroupsOpen // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*staticPartsView*)

(* What the streaming display shows: the parts from `chunk` on, followed by `tail`, the Dynamic of the text that isn't
   static yet. A full chunk shows its parts, followed by the next chunk, and the chunk in progress shows its links. The
   Dynamic of a chunk or a link only reads its own symbol, so it's only evaluated when the chunk is full or the link gets
   its part. The front end then makes the Dynamics of what follows, so the tail's Dynamic is made again after each part
   (its state is in symbols, see createDisplayState): *)
staticPartsView // beginDefinition;
staticPartsView // Attributes = { HoldRest };

staticPartsView[ HoldComplete[ chunk_Symbol, link_Symbol ], tail_ ] :=
    Dynamic[
        Replace[
            chunk,
            {
                { boxes_List, next_HoldComplete } :> RawBoxes @ RowBox @ Append[ boxes, ToBoxes @ staticPartsView[ next, tail ] ],
                _ :> staticPartsView[ HoldComplete @ link, tail ]
            }
        ],
        TrackedSymbols :> { chunk }
    ];

staticPartsView[ HoldComplete[ link_Symbol ], tail_ ] :=
    Dynamic[
        Replace[
            link,
            {
                { boxes_List, next_HoldComplete } :> RawBoxes @ RowBox @ Append[ boxes, ToBoxes @ staticPartsView[ next, tail ] ],
                _ :> tail
            }
        ],
        TrackedSymbols :> { link }
    ];

staticPartsView // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*ensureWorkGroup*)

(* Writes a new group, unless one is in progress. In place, it's an "active" group (see workGroupCell) with an
   inner tail, and the output keeps its id in place of the group until it's finished. In the sidebar and the assistant
   window, it's drawn from a symbol (see workGroupDynamicCell): *)
ensureWorkGroup // beginDefinition;
ensureWorkGroup // Attributes = { HoldFirst };

ensureWorkGroup[ container_Symbol, cell_CellObject ] /; ! workGroupActiveQ @ container :=
    Module[ { times, k, id, ids, start, label, header, state },
        times  = Replace[ Lookup[ container, "WorkGroupTimes" ], Except[ _List ] -> { } ];
        k      = Length @ times + 1;
        id     = "ChatbookWorkGroup-" <> createUUID[ ];
        ids    = <| "Header" -> id <> "-Header", "Tail" -> id <> "-Tail" |>;
        start  = AbsoluteTime[ ];
        label  = workLabelBoxes @ Replace[ container[ "WorkLabel" ], Except[ { _, _ } ] -> None ];
        header = TemplateBox[ { start, label }, "ChatWorkGroupActiveHeader", BoxID -> ids[ "Header" ] ];
        state  = If[ TrueQ @ container[ "InPlace" ], None, createWorkGroupState @ header ];
        container[ "WorkGroupTimes" ] = Append[ times, { start, None } ];
        container[ "WorkGroup" ] = <|
            "Index"      -> k,
            "ID"         -> id,
            "IDs"        -> ids,
            "Start"      -> start,
            "Label"      -> label,
            "Items"      -> { },
            "Whitespace" -> { },
            "State"      -> state
        |>;
        If[ TrueQ @ container[ "InPlace" ],
            container[ "WorkGroupTails" ] = Append[ Replace[ Lookup[ container, "WorkGroupTails" ], Except[ _List ] -> { } ], ids[ "Tail" ] ];
            writeWorkText[
                container,
                cell,
                {
                    workGroupCell[
                        header,
                        Cell[ TextData @ { workGroupTailCell[ container, k, ids[ "Tail" ] ] }, "ChatWorkGroupContent", Background -> None ]
                    ]
                },
                { id }
            ],
            (* The groups' symbols are kept until the response is finished, since the groups show them until then (see
               clearStreamingSymbols): *)
            container[ "WorkGroupStates" ] = Append[ Replace[ Lookup[ container, "WorkGroupStates" ], Except[ _List ] -> { } ], state ];
            writeWorkText[ container, cell, { workGroupDynamicCell @ state }, { id } ]
        ]
    ];

ensureWorkGroup[ container_Symbol, _ ] :=
    Null;

ensureWorkGroup // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*insertWorkItems*)

(* Writes blocks into the group in progress, before its inner tail (in place) or at the end of its symbol's blocks, and
   keeps them for the in-place comparison. The whitespace before them (e.g. from earlier parts, see writeWorkItems)
   becomes one line break after the group's last block, as in the whole response (see spaceWorkBlocks). The static parts
   of the sidebar have no whitespace at their ends, and are shown on lines of their own (see workGroupContentBoxes): *)
insertWorkItems // beginDefinition;
insertWorkItems // Attributes = { HoldFirst };

insertWorkItems[ container_Symbol, cell_, { } ] :=
    Null;

insertWorkItems[ container_Symbol, cell_CellObject, items0_List ] :=
    Module[ { group, items },
        group = container[ "WorkGroup" ];
        items = If[ group[ "Items" ] === { }, items0, Rest @ spaceWorkBlocks @ Prepend[ items0, Last @ group[ "Items" ] ] ];
        If[ TrueQ @ container[ "InPlace" ],
            With[ { box = findOutputBox[ cell, group[ "IDs", "Tail" ] ] },
                If[ ! MatchQ[ box, _BoxObject ], throwTop[ removeTask @ $lastTask; Null ] ];
                NotebookWrite[ NotebookLocationSpecifier[ ParentCell @ box, "Before" ], TextData @ items, None, AutoScroll -> False ]
            ],
            appendWorkGroupBox[ group[ "State" ], staticChunkCell @ items0 ]
        ];
        container[ "WorkGroup", "Items" ] = Join[ group[ "Items" ], items ];
        (* A label that the tail found before these blocks were written isn't current: *)
        container[ "WorkLabel" ] = None;
        setWorkGroupLabel[ container, cell, Last[ DeleteCases[ workCellLabel /@ items, None ], None ] ]
    ];

insertWorkItems // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*setWorkGroupLabel*)

(* Shows the label of the current block in the header of the group in progress, if it changed: *)
setWorkGroupLabel // beginDefinition;
setWorkGroupLabel // Attributes = { HoldFirst };

setWorkGroupLabel[ container_Symbol, cell_CellObject, label: { _, _ } ] :=
    With[ { group = container[ "WorkGroup" ], boxes = workLabelBoxes @ label },
        If[ AssociationQ @ group && boxes =!= group[ "Label" ],
            container[ "WorkGroup", "Label" ] = boxes;
            writeWorkGroupHeader[
                cell,
                group,
                TemplateBox[ { group[ "Start" ], boxes }, "ChatWorkGroupActiveHeader", BoxID -> group[ "IDs", "Header" ] ]
            ]
        ]
    ];

setWorkGroupLabel[ container_Symbol, cell_, _ ] :=
    Null;

setWorkGroupLabel // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*writeWorkGroupHeader*)

(* Replaces the header of a group, which is in a symbol in the sidebar and the assistant window: *)
writeWorkGroupHeader // beginDefinition;

writeWorkGroupHeader[ cell_, KeyValuePattern[ "State" -> HoldComplete[ headerSymbol_Symbol, __ ] ], header_TemplateBox ] :=
    (headerSymbol = header; Null);

writeWorkGroupHeader[ cell_CellObject, group_Association, header_TemplateBox ] :=
    With[ { box = findOutputBox[ cell, group[ "IDs", "Header" ] ] },
        If[ MatchQ[ box, _BoxObject ], NotebookWrite[ box, header, None, AutoScroll -> False ] ]
    ];

writeWorkGroupHeader // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*workGroupDynamicCell*)

(* A group in progress in the sidebar or the assistant window. The kernel doesn't write into it: the front end crashed
   there when blocks were written into the content of a group while the response streamed, e.g. into a box at its end
   (see "Work Groups"). Instead, Dynamics show its header and its blocks, which are in symbols that the chunk handlers
   set (see createWorkGroupState). The blocks are only shown while the group is open, which the front end tracks along
   with the symbol, and the open state is kept in a symbol too, so that the group stays open when the cell is rewritten
   at the end of the response (see workGroupOpenStates): *)
workGroupDynamicCell // beginDefinition;

workGroupDynamicCell[ HoldComplete[ header_Symbol, boxes_Symbol, open_Symbol ] ] :=
    workGroupCell[
        DynamicBox[ workGroupHeaderBoxes @ header, TrackedSymbols :> { header } ],
        Cell[
            BoxData @ DynamicBox[
                open = TrueQ @ CurrentValue[ EvaluationCell[ ], { TaggingRules, "WorkGroupOpen" } ];
                If[ open, workGroupContentBoxes @ boxes, "" ],
                TrackedSymbols :> { boxes }
            ],
            "ChatWorkGroupContent",
            Background -> None
        ]
    ];

workGroupDynamicCell // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*createWorkGroupState*)

(* The symbols of a group in progress in the sidebar or the assistant window: its header, its blocks (static parts, see
   staticChunkCell), and whether it's open. The header and the blocks are separate, so that a new label doesn't send the
   blocks of an open group again: *)
createWorkGroupState // beginDefinition;

createWorkGroupState[ header0_TemplateBox ] := Module[ { header, boxes, open },
    header = header0;
    boxes  = { };
    open   = False;
    HoldComplete[ header, boxes, open ]
];

createWorkGroupState // endDefinition;


appendWorkGroupBox // beginDefinition;
appendWorkGroupBox[ HoldComplete[ _, boxes_Symbol, _ ], box_ ] := (AppendTo[ boxes, box ]; Null);
appendWorkGroupBox // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*clearStreamingSymbols*)

(* The container outlives the response (see sendChat), so the symbols of its groups, static parts and display are cleared
   once the cell that showed them is rewritten (see writeReformattedCell), which releases their boxes (the container
   still has the parts of the last chunk, as it has the finished cell): *)
clearStreamingSymbols // beginDefinition;

clearStreamingSymbols[ container_Association ] :=
    Scan[
        Replace[ HoldComplete[ symbols__Symbol ] :> Clear @ symbols ],
        Join[
            Replace[ Lookup[ container, "WorkGroupStates" ], Except[ _List ] -> { } ],
            Replace[ container[ "StaticParts", "Symbols" ], Except[ _List ] -> { } ],
            { Lookup[ container, "DisplayState", Nothing ] }
        ]
    ];

clearStreamingSymbols // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*workGroupsMaybeOpenQ*)

(* Whether a work group of an in-place output may have been opened while the response streamed, so the cell is read
   before it's rewritten (see keepOpenWorkGroups). A group can be opened at any time there. The sidebar and the
   assistant window keep the open states in symbols instead (see workGroupOpenStates): *)
workGroupsMaybeOpenQ // beginDefinition;

workGroupsMaybeOpenQ[ container_Association ] :=
    TrueQ @ container[ "InPlace" ] && ListQ @ Lookup[ container, "WorkGroupTimes" ];

workGroupsMaybeOpenQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*workGroupOpenStates*)

(* Whether each group of the sidebar or the assistant window was open when the response finished (see
   workGroupDynamicCell), or None if none was: *)
workGroupOpenStates // beginDefinition;

workGroupOpenStates[ container_Association ] :=
    With[
        {
            open = Replace[
                Replace[ Lookup[ container, "WorkGroupStates" ], Except[ _List ] -> { } ],
                { HoldComplete[ _, _, o_Symbol ] :> TrueQ @ o, _ -> False },
                { 1 }
            ]
        },
        If[ MemberQ[ open, True ], open, None ]
    ];

workGroupOpenStates // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*workGroupHeaderBoxes*)

(* What the Dynamics of a group in progress show (see workGroupDynamicCell): the header, and the blocks on lines of their
   own. They're empty when the symbols have no values (e.g. after the kernel quit): *)
workGroupHeaderBoxes // beginDefinition;
workGroupHeaderBoxes[ header_TemplateBox ] := header;
workGroupHeaderBoxes[ _ ] := "";
workGroupHeaderBoxes // endDefinition;


workGroupContentBoxes // beginDefinition;
workGroupContentBoxes[ boxes: { __ } ] := RowBox @ Riffle[ boxes, "\n" ];
workGroupContentBoxes[ _ ] := "";
workGroupContentBoxes // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*finishWorkGroup*)

(* The header of the group in progress says how long it took. The whitespace after its last block is written after it
   if `writeWhitespace` is True (whitespace at the end of the response is trimmed, and text that finishes the group is
   written with it). An in-place output keeps the finished group for the comparison with the whole response: *)
finishWorkGroup // beginDefinition;
finishWorkGroup // Attributes = { HoldFirst };

finishWorkGroup[ container_Symbol, cell_CellObject, writeWhitespace_ ] :=
    Module[ { group, end, seconds },
        group   = container[ "WorkGroup" ];
        end     = AbsoluteTime[ ];
        seconds = workGroupSeconds[ end - group[ "Start" ] ];
        container[ "WorkGroupTimes" ] = ReplacePart[ container[ "WorkGroupTimes" ], { group[ "Index" ], 2 } -> end ];
        writeWorkGroupHeader[ cell, group, TemplateBox[ { seconds }, "ChatWorkGroupHeader" ] ];
        If[ TrueQ @ container[ "InPlace" ],
            container[ "InPlaceItems" ] = Replace[
                container[ "InPlaceItems" ],
                group[ "ID" ] -> makeWorkGroupCell[ joinWorkGroupItems @ group[ "Items" ], seconds ],
                { 1 }
            ]
        ];
        KeyDropFrom[ container, { "WorkGroup", "WorkLabel" } ];
        If[ TrueQ @ writeWhitespace, writeWorkText[ container, cell, group[ "Whitespace" ], group[ "Whitespace" ] ] ]
    ];

finishWorkGroup // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*removeWorkGroupTails*)

(* The inner tails of the groups are removed when an in-place output is finished: *)
removeWorkGroupTails // beginDefinition;

removeWorkGroupTails[ container_Association, cell_CellObject ] :=
    Scan[
        Function[
            id,
            With[ { box = findOutputBox[ cell, id ] },
                If[ MatchQ[ box, _BoxObject ], NotebookWrite[ ParentCell @ box, TextData @ { }, None, AutoScroll -> False ] ]
            ]
        ],
        Replace[ Lookup[ container, "WorkGroupTails" ], Except[ _List ] -> { } ]
    ];

removeWorkGroupTails // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*containerWorkDurations*)

(* The seconds that each group of the response took (see $workGroupDurations), where a group that's still in progress
   ends now: *)
containerWorkDurations // beginDefinition;

containerWorkDurations[ container_Association ] :=
    Replace[
        Replace[ Lookup[ container, "WorkGroupTimes" ], Except[ _List ] -> { } ],
        { start_? NumberQ, end_ } :> If[ NumberQ @ end, end, AbsoluteTime[ ] ] - start,
        { 1 }
    ];

containerWorkDurations[ _ ] := { };

containerWorkDurations // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*workGroupTailCell*)

(* The inner tail of a group, like the tail of an in-place output (see activeAIAssistantCell). Work groups need the
   default formatter (see workGroupsQ), and $settings isn't set when a tool call starts the group (see toolEvaluation): *)
workGroupTailCell // beginDefinition;
workGroupTailCell // Attributes = { HoldFirst };

workGroupTailCell[ container_Symbol, k_Integer, id_String ] := Cell[
    BoxData @ FormBox[
        ToBoxes @ workGroupTailDynamicModule[ container, k, id, container[ "DynamicTrigger" ], getFormattingFunction[ None, FormatChatOutput ] ],
        TextForm
    ],
    ShowStringCharacters -> False
];

workGroupTailCell // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*workGroupTailDynamicModule*)

(* Shows the block at the start of the text that hasn't been written, while group `k` is in progress. Like the tail of
   an in-place output (see inPlaceTailDynamicModule), it's updated by the chunk handlers' trigger, and a tool call whose
   arguments are streaming can be opened in it (see withStreamingToolCallState): *)
workGroupTailDynamicModule // beginDefinition;
workGroupTailDynamicModule // Attributes = { HoldFirst };

workGroupTailDynamicModule[ container_, k_, id_, HoldComplete[ trigger_Symbol ], formatter_ ] :=
    DynamicModule[ { cachedDynamicOutput = "", displayedContentHash = None, toolCallOpen = False },
        Dynamic[
            trigger;
            (* The open state is the group cell's, which inline cells inherit. Nothing is formatted while it's closed: *)
            If[ Or[
                    ! AssociationQ @ container,
                    ! MatchQ[ container[ "WorkGroup" ], KeyValuePattern[ "Index" -> k ] ],
                    ! TrueQ @ CurrentValue[ EvaluationCell[ ], { TaggingRules, "WorkGroupOpen" } ]
                ],
                "",
                With[ { contentHash = Hash @ { container[ "DynamicContent" ], toolCallOpen } },
                    If[ contentHash =!= displayedContentHash,
                        cachedDynamicOutput = catchTop @ withStreamingToolCallState[
                            container,
                            toolCallOpen,
                            workGroupTailDisplay[ container, formatter ],
                            { "WorkGroupToolCallOpen", "ResetWorkGroupToolCall" }
                        ];
                        displayedContentHash = If[ FailureQ @ cachedDynamicOutput, None, contentHash ]
                    ];
                    cachedDynamicOutput
                ]
            ],
            TrackedSymbols :> { trigger, toolCallOpen },
            UpdateInterval -> 0.5
        ],
        BoxID -> id
    ];

(* There's no trigger (e.g. a headless chat), so there's nothing to show: *)
workGroupTailDynamicModule[ container_, k_, id_, _, formatter_ ] :=
    "";

workGroupTailDynamicModule // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*workGroupTailDisplay*)

(* The blocks at the start of the text that hasn't been written, on a line of their own after the blocks of the group: *)
workGroupTailDisplay // beginDefinition;
workGroupTailDisplay // Attributes = { HoldFirst };

workGroupTailDisplay[ container_, formatter_ ] :=
    With[ { content = container[ "DynamicContent" ] },
        If[ StringQ @ content,
            (* The line break at the start isn't trimmed: *)
            Block[ { $workGroupMode = "OnlyLeading", $trimTextDataEnds = Right },
                formatter[
                    If[ container[ "WorkGroup", "Items" ] === { },
                        content,
                        "\n" <> StringDelete[ content, StartOfString ~~ WhitespaceCharacter.. ]
                    ],
                    <| "Status" -> "Streaming", "Container" :> container, $ChatHandlerData |>
                ]
            ],
            ""
        ]
    ];

workGroupTailDisplay // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*checkResponse*)
checkResponse // beginDefinition;

checkResponse[ settings: KeyValuePattern[ "ToolsEnabled" -> False ], container_, cell_, as_Association ] :=
    If[ TrueQ @ $AutomaticAssistance,
        writeResult[ settings, Unevaluated @ container, cell, as ],
        $nextTaskEvaluation = Hold @ writeResult[ settings, Unevaluated @ container, cell, as ]
    ];

(* FIXME: Look for "finish_reason":"stop" and check if response ends in a WL code block.
          If it does, process it as a tool call, since it wrote /exec after the code block. *)
checkResponse[ settings_, container_, cell_, as_Association ] /; toolFreeQ[ settings, container ] :=
    If[ TrueQ @ $AutomaticAssistance,
        writeResult[ settings, Unevaluated @ container, cell, as ],
        $nextTaskEvaluation = Hold @ writeResult[ settings, Unevaluated @ container, cell, as ]
    ];

checkResponse[ settings_, container_Symbol, cell_, as_Association ] :=
    If[ TrueQ @ $AutomaticAssistance,
        toolEvaluation[ settings, Unevaluated @ container, cell, as ],
        $nextTaskEvaluation = Hold @ toolEvaluation[ settings, Unevaluated @ container, cell, as ]
    ];

checkResponse // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*writeResult*)
writeResult // beginDefinition;

writeResult[ settings_, container_, cell_, as_ ] /; $headlessChat := (
    appendCitations[ Unevaluated @ container, settings ];
    Null
);

writeResult[ settings_, container_, cell_CellObject, as_Association ] := Enclose[
    Catch @ Module[ { log, processed, body, data },

        appendCitations[ Unevaluated @ container, settings ];

        If[ TrueQ @ $AutomaticAssistance,
            NotebookDelete @ Cells[ PreviousCell @ cell, AttachedCell -> True, CellStyle -> "MinimizedChatIcon" ]
        ];

        If[ settings[ "BypassResponseChecking" ], Throw @ writeFinalCell[ settings, container, cell ] ];

        log = ConfirmMatch[ Internal`BagPart[ $debugLog, All ], { ___Association }, "DebugLog" ];
        processed = StringJoin @ ConfirmMatch[ extractBodyChunks @ log, { ___String } | _Failure, "Processed" ];
        If[ FailureQ @ processed, throwTop @ writeErrorCell[ cell, processed ] ];

        (* The body data is only needed to detect errors, and none of the error checks below can match a response that
           has content and an OK status, so extracting the body data can be skipped in that case: *)
        If[ processed =!= "" && ! MatchQ[ as[ "StatusCode" ], Except[ 100|200, _Integer ] ],
            setLastFullResponseData[ log, processed ];
            Throw @ writeFinalCell[ settings, container, cell ]
        ];

        { body, data } = ConfirmMatch[ extractBodyData @ log, { _, _ }, "ExtractBodyData" ];

        $lastFullResponseData = <| "Body" -> body, "Processed" -> processed, "Data" -> data |>;

        Which[ MatchQ[ as[ "StatusCode" ], Except[ 100|200, _Integer ] ] || (processed === "" && AssociationQ @ data),
               writeErrorCell[ cell, $badResponse = Association[ as, "Body" -> body, "BodyJSON" -> data ] ]
               ,
               processed === body === "",
               writeErrorCell[ cell, $badResponse = Association[ as, "Error" -> "ServerResponseEmpty" ] ]
               ,
               True,
               writeFinalCell[ settings, container, cell ]
        ]
    ],
    throwInternalFailure
];

writeResult // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*setLastFullResponseData*)
setLastFullResponseData // beginDefinition;

(* This is only used for debugging, so the body data is extracted when it's first inspected: *)
setLastFullResponseData[ log_List, processed_ ] := (
    $lastFullResponseData := $lastFullResponseData = Replace[
        extractBodyData @ log,
        { body_, data_ } :> <| "Body" -> body, "Processed" -> processed, "Data" -> data |>
    ];
);

setLastFullResponseData // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*extractBodyData*)
extractBodyData // beginDefinition;

extractBodyData[ { ___, KeyValuePattern[ "TaskStatus" -> "Finished" ], rest__ } ] :=
    extractBodyData @ { rest };

extractBodyData[ log_List ] := Enclose[
    Catch @ Module[ { chunks, folded, data, xml },

        FirstCase[
            Reverse @ log,
            KeyValuePattern[ "BodyChunk" -> body: Except[ "", _String ] ] :>
                With[ { json = Quiet @ Developer`ReadRawJSONString @ body },
                    Throw @ { body, json } /; AssociationQ @ json
                ]
        ];

        chunks = Cases[ log, KeyValuePattern[ "BodyChunk" -> s: Except[ "", _String ] ] :> s ];
        folded = StringJoin @ chunks;
        data   = Quiet @ Developer`ReadRawJSONString @ folded;

        If[ AssociationQ @ data, Throw @ { folded, data } ];

        xml = parseXMLResponse @ folded;
        If[ AssociationQ @ xml, Throw @ { folded, xml } ];

        FirstCase[
            Flatten @ StringCases[
                folded,
                (StartOfString|"\n") ~~ "data: " ~~ s: Except[ "\n" ].. ~~ "\n" :> s
            ],
            s_String :> With[ { json = Quiet @ Developer`ReadRawJSONString @ s },
                            { s, json } /; MatchQ[ json, KeyValuePattern[ "error" -> _ ] ]
                        ],
            { folded, Missing[ "NotAvailable" ] }
        ]
    ],
    throwInternalFailure
];

extractBodyData // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*parseXMLResponse*)
parseXMLResponse // beginDefinition;

parseXMLResponse[ response_String ] :=
    If[ StringFormatQ[ response, "XML" ],
        parseXMLResponse[ Quiet @ ImportString[ response, "XML" ] ],
        $Failed
    ];

parseXMLResponse[ XMLObject[ ___ ][ ___, elem_XMLElement, ___ ] ] :=
    With[ { p = parseXMLElement @ elem },
        If[ AssociationQ @ Association @ p,
            Association @ p,
            p
        ]
    ];

parseXMLResponse[ failure_? FailureQ ] := failure;

parseXMLResponse // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*parseXMLElement*)
parseXMLElement // beginDefinition;

parseXMLElement[ string_String ] := string;
parseXMLElement[ XMLElement[ "html", { ___ }, content_ ] ] := <| "message" -> parseHTMLMessage @ content |>;
parseXMLElement[ XMLElement[ _, _List, content_List ] ] := parseXMLElement /@ content;
parseXMLElement[ XMLElement[ key_String, { ___ }, value_String ] ] := key -> value;
parseXMLElement[ XMLElement[ key_String, { ___ }, { value_String } ] ] := key -> value;
parseXMLElement[ XMLElement[ key_String, { ___ }, { values__String } ] ] := key -> { values };

parseXMLElement[ xml: XMLElement[ key_String, { ___ }, data_List ] ] :=
    With[ { as = parseXMLElement /@ data },
       If[ AssociationQ @ Association @ as,
           key -> Association @ as,
           xml
       ]
    ];

parseXMLElement // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*parseHTMLMessage*)
parseHTMLMessage // beginDefinition;
parseHTMLMessage[ string_String ] := string;
parseHTMLMessage[ content_List ] := joinIfStrings[ parseHTMLMessage /@ content ];
parseHTMLMessage[ XMLElement[ "body", { ___ }, xml_ ] ] := parseHTMLMessage @ xml;
parseHTMLMessage[ XMLElement[ "h1", { ___ }, xml_ ] ] := joinIfStrings[ "\n### ", parseHTMLMessage @ xml, "\n" ];
parseHTMLMessage[ XMLElement[ "h2", { ___ }, xml_ ] ] := joinIfStrings[ "\n#### ", parseHTMLMessage @ xml, "\n" ];
parseHTMLMessage[ XMLElement[ "h3", { ___ }, xml_ ] ] := joinIfStrings[ "\n##### ", parseHTMLMessage @ xml, "\n" ];
parseHTMLMessage[ XMLElement[ "h4"|"h5"|"h6", { ___ }, xml_ ] ] := joinIfStrings[ "\n", parseHTMLMessage @ xml, "\n" ];
parseHTMLMessage[ XMLElement[ "div"|"p", { ___ }, xml_ ] ] := joinIfStrings[ "\n", parseHTMLMessage @ xml, "\n" ];
parseHTMLMessage[ XMLElement[ "br", { ___ }, _ ] ] := "\n";
parseHTMLMessage[ XMLElement[ "b"|"strong", { ___ }, xml_ ] ] := "*" <> parseHTMLMessage @ xml <> "*";
parseHTMLMessage[ XMLElement[ "i"|"em", { ___ }, xml_ ] ] := "**" <> parseHTMLMessage @ xml <> "**";
parseHTMLMessage[ XMLElement[ _, { ___ }, xml_ ] ] := parseHTMLMessage @ xml;
parseHTMLMessage // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*joinIfStrings*)
joinIfStrings // beginDefinition;
joinIfStrings[ { str___String } ] := StringJoin @ str;
joinIfStrings[ str_List ] := With[ { flat = Flatten @ str }, StringJoin @ flat /; MatchQ[ flat, { ___String } ] ];
joinIfStrings[ a_, b__ ] := joinIfStrings @ Flatten @ { a, b };
joinIfStrings // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Tool Requests*)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*toolFreeQ*)
toolFreeQ // beginDefinition;
toolFreeQ[ settings_, KeyValuePattern[ "FullContent" -> s_ ] ] := toolFreeQ[ settings[ "ToolMethod" ], s ];
toolFreeQ[ method_, $$progressIndicator ] := True;
toolFreeQ[ "Simple", s_String ] := simpleToolFreeQ @ s;
toolFreeQ[ _, s_String ] := toolFreeQ0 @ s;
toolFreeQ // endDefinition;

toolFreeQ0 // beginDefinition;
toolFreeQ0[ s_String ] := ! MatchQ[ toolRequestParser @ s, { _, _LLMToolRequest|_Failure } ];
toolFreeQ0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*simpleToolFreeQ*)
simpleToolFreeQ // beginDefinition;
simpleToolFreeQ[ s_String ] := ! MatchQ[ simpleToolRequestParser @ s, { _, _LLMToolRequest|_Failure } ];
simpleToolFreeQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*toolEvaluation*)
toolEvaluation // beginDefinition;

toolEvaluation[ settings_, container_Symbol, cell_, as_Association ] := Enclose[
    catchChatStopped @ Module[
        { messages, newMessages, queued, req, task, limit, ids },

        messages = ConfirmMatch[ toolLoopBaseMessages @ settings, { __Association }, "Messages" ];
        queued = Lookup[ container, "QueuedToolCalls", { } ];
        limit = settings[ "MaxToolResponses" ];

        (* The first call was streamed. Finish it before writing the next, so that each call and its result stay
           together in the notebook. Submit only once for the batch. *)
        newMessages = evaluateToolCall[ container, settings, cell, container[ "FullContent" ] ];
        Do[
            If[ IntegerQ @ limit && $toolCallCount >= limit, Break[ ] ];
            writeFinishedToolCall[ container, settings ];
            writeChunk0[ Dynamic @ container, cell, text, text ];
            newMessages = Join[ newMessages, evaluateToolCall[ container, settings, cell, text ] ],
            { text, queued }
        ];
        If[ queued =!= { } && settings[ "ToolMethod" ] === "Service",
            newMessages = batchToolMessages @ newMessages;
            ids = #[ "RequestID" ] & /@ First[ newMessages ][ "ToolRequests" ];
            If[ Length @ $toolCallBatches + Length @ ids > $toolStringSplitCacheSize, $toolCallBatches = <| |> ];
            AssociateTo[ $toolCallBatches, Thread[ ids -> First @ ids ] ]
        ];
        newMessages = Join[ messages, newMessages ];

        $finishReason = None;

        req = If[ TrueQ @ $useLLMServices,
                  ConfirmMatch[
                      prepareMessagesForLLM[ settings, constructToolResponseMessages[ settings, newMessages ] ],
                      { __Association },
                      "ConstructMessages"
                  ],
                  (* TODO: this path will be obsolete when LLMServices is widely available *)
                  ConfirmMatch[ makeHTTPRequest[ settings, newMessages ], _HTTPRequest, "HTTPRequest" ]
              ];

        (* Stopped while the messages were constructed: *)
        throwIfChatStopped[ ];

        task = $lastTask = chatSubmit[ container, req, cell, settings ];

        writeFinishedToolCall[ container, settings ];

        (* The notebook edits of the call are shown to the user now, so that they can review them while the chat goes on
           (see "Showing the Edits" in Tools/NotebookTools.wl). This is after the next request is sent, so that it takes
           place while the model answers. If the chat ends before (stopped, or no request), the end of the turn shows
           them. *)
        showToolCallEdits[ ];

        throwIfChatStopped @ task;

        addHandlerArguments[ "Task" -> task ];

        setCurrentValue[ cell, { TaggingRules, "ChatNotebookSettings", "CellObject" }, cell ];
        setCurrentValue[ cell, { TaggingRules, "ChatNotebookSettings", "Task"       }, task ];

        If[ FailureQ @ task, throwTop @ writeErrorCell[ cell, task ] ];

        If[ task === $Canceled, throwTop @ StopChat @ cell ];

        task
    ] // LogChatTiming[ "ToolEvaluation" ],
    throwInternalFailure
];

toolEvaluation // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*evaluateToolCall*)
evaluateToolCall // beginDefinition;
evaluateToolCall // Attributes = { HoldFirst };

evaluateToolCall[ container_Symbol, settings_, cell_, string_String ] := Enclose[
    Module[
        {
            simple, parser, callPos, toolCall, toolResponse, output, roles, response,
            newMessages, toolID, converted, found, labels
        },

        $toolCallCount = If[ IntegerQ @ $toolCallCount, $toolCallCount + 1, 1 ];

        simple = settings[ "ToolMethod" ] === "Simple";
        parser = If[ simple, simpleToolRequestParser, toolRequestParser ];

        converted = Quiet[ convertUTF8[ string, True ], $CharacterEncoding::utf8 ];

        (* TODO: implement a `getToolRequestParser` that gives the appropriate parser based on ToolMethod *)
        { callPos, toolCall } = ConfirmMatch[
            parser @ converted,
            { _, _LLMToolRequest|_Failure },
            "ToolRequestParser"
        ];

        toolCall = ConfirmMatch[ checkForBadRetry[ container, toolCall ], _LLMToolRequest|_Failure, "RetryFix" ];

        applyHandlerFunction[ settings, "ToolRequestReceived", <| "ToolRequest" -> toolCall |> ];

        (* Stopped before the tool is evaluated: *)
        throwIfChatStopped[ ];

        (* The labels of a tool with a label function are made once, from what's open before its tool is evaluated: the
           pending tool call shows them, and they're kept for the finished call (see runToolCallLabels): *)
        labels = runToolCallLabels @ toolCall;

        If[ ! FailureQ @ toolCall,
            (* The tool call as it was found, so that it isn't parsed again (see splitPendingToolCall): *)
            found = If[ MatchQ[ callPos, { _Integer, _Integer } ], StringDrop[ converted, First @ callPos - 1 ], None ];
            Block[ { $pendingToolCallLabels = labels },
                Which[
                    TrueQ @ container[ "InPlace" ],
                        writePendingToolCallInPlace[ container, settings, cell, parser, found ],
                    staticToolCallQ @ settings,
                        writePendingToolCallAsStatic[ container, settings, cell, parser, found ]
                ]
            ]
        ];

        toolResponse = ConfirmMatch[
            If[ FailureQ @ toolCall,
                toolCall,
                GenerateLLMToolResponse[ $toolConfiguration, toolCall ]
            ],
            _LLMToolResponse | _Failure,
            "GenerateLLMToolResponse"
        ];

        (* Stopped while the tool was evaluating. StopChat has already written the output cell: *)
        throwIfChatStopped[ ];

        (* A new ID for every call, since identical calls (the same arguments and result) must not share one, also across
           chats and sessions (GH#2072). The tool request has no ID of its own: every tool method parses it from text.
           MistralAI only accepts 9 characters: *)
        toolID = IntegerString[ Hash @ createUUID[ ], 36, 9 ];
        keepToolCallLabels[ toolID, labels ];
        toolCall = insertToolID[ toolCall, toolID ];
        toolResponse = insertToolID[ toolResponse, toolID, toolCall ];

        output = ConfirmBy[ toolResponseString @ toolResponse, StringQ, "ToolResponseString" ];
        (* If[ simple, output = output <> "\n\n" <> $noRepeatMessage ]; *)

        applyHandlerFunction[
            settings,
            "ToolResponseGenerated",
            <| "ToolResponse" -> toolResponse, "ToolResponseString" -> output |>
        ];

        roles = ConfirmMatch[ allowedMultimodalRoles @ settings, All | { __String }, "Roles" ];

        (* With the responses endpoint, the images in a tool's output are sent in a user message: the one from
           toolResponseImagesMessage, or the tool response itself, which is a user message there (chooseToolResponseRole).
           A result can link to many images (the cells of a notebook), so only the first ones are attached: *)
        response =
            If[ roles === All || MemberQ[ roles, If[ responsesRequestQ @ settings, "User", "System" ] ],
                expandMultimodalString[ ToString @ output, $maxToolResponseImages ],
                ToString @ output
            ];

        newMessages = Flatten @ {
            <|
                "Role"         -> "Assistant",
                "Content"      -> appendToolCallEndToken[ settings, StringTrim @ string ],
                "ToolRequest"  -> True,
                "ToolRequests" -> { toolCall }
            |>,
            makeToolResponseMessage[
                settings,
                checkToolMarkdownOutput[ toolCall, response ],
                toolMessageResponse[ settings, toolCall, toolResponse, output ]
            ]
        };

        $toolEvaluationResults[ toolID ] = toolResponse;

        appendToolResult[ container, settings, output, toolID ];

        throwIfChatStopped[ ];
        If[ ! sendToolResponseQ[ settings, toolResponse ], throwTop @ StopChat @ cell ];

        newMessages
    ],
    throwInternalFailure
];

evaluateToolCall // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*batchToolMessages*)
(* In a Responses request all calls of a batch precede all outputs. Alternating calls and outputs tells the model
   that it made several sequential calls, which can lead it to retry the whole batch. Images and hints go last. *)
batchToolMessages // beginDefinition;

batchToolMessages[ messages_List ] := {
    <| First @ messages, "ToolRequests" -> Flatten @ Lookup[ messages, "ToolRequests", { } ] |>,
    <|
        "Role"          -> "Tool",
        "Content"       -> "",
        "ToolResponse"  -> True,
        "ToolResponses" -> Flatten @ Lookup[ messages, "ToolResponses", { } ]
    |>,
    Splice @ DeleteCases[ messages, KeyValuePattern[ ("ToolRequests"|"ToolResponses") -> _ ] ]
};

batchToolMessages // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*toolLoopBaseMessages*)
(* The messages of the turn's first request, which the request after a tool call starts with. Without prompt cache
   optimization, the AutoAssistant instructions and the tool call frequency preference are removed from the system
   prompt. With it, the system prompt can't change, so these are disabled with a hint instead (see disabledPromptHints
   in PromptCache.wl): *)
toolLoopBaseMessages // beginDefinition;

toolLoopBaseMessages[ settings_? promptCacheOptimizationQ ] :=
    settings[ "Data", "Messages" ];

toolLoopBaseMessages[ settings_ ] :=
    removeToolPreferencePrompt @ removeBasePrompt[ settings[ "Data", "Messages" ], { "AutoAssistant" } ];

toolLoopBaseMessages // endDefinition;

(* $noRepeatMessage = "\
The user has already been provided with this result, so you do not need to repeat it.
Reply with /end if the tool call provides a satisfactory answer, otherwise respond normally."; *)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*checkForBadRetry*)
checkForBadRetry // beginDefinition;
checkForBadRetry // Attributes = { HoldFirst };

checkForBadRetry[ container_Symbol, toolCall: HoldPattern[ _LLMToolRequest ] ] := Enclose[
    Catch @ Module[ { params, bad, fixed, newParams },
        params = ConfirmBy[ Association @ toolCall[ "ParameterValues" ], AssociationQ, "ParameterValues" ];
        bad = Select[ params, badRetryQ ];
        If[ bad === <| |>, Throw @ toolCall ];
        fixed = StringDelete[ #, WhitespaceCharacter...~~"/retry"~~Whitespace ] & /@ bad;
        ConfirmAssert[ AllTrue[ fixed, StringQ ], "StringCheck" ];
        newParams = ConfirmMatch[ Normal[ <| params, fixed |>, Association ], KeyValuePattern @ { }, "New" ];

        container[ "FullContent"    ] = container[ "FullContent"    ] <> "\n/retry\n";
        container[ "DynamicContent" ] = container[ "DynamicContent" ] <> "\n/retry\n";

        Replace[
            toolCall,
            HoldPattern @ LLMToolRequest[ as_Association, opts___ ] :>
                LLMToolRequest[ <| as, "ParameterValues" -> newParams |>, opts ]
        ]
    ],
    throwInternalFailure
];

checkForBadRetry[ container_, failure_Failure ] :=
    failure;

checkForBadRetry // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*badRetryQ*)
badRetryQ // beginDefinition;
badRetryQ[ value_String ] := StringStartsQ[ value, WhitespaceCharacter...~~"/retry"~~Whitespace ];
badRetryQ[ _ ] := False;
badRetryQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*insertToolID*)
insertToolID // beginDefinition;

insertToolID[ HoldPattern @ LLMToolRequest[ as_Association, opts___ ], toolID_String ] :=
    LLMToolRequest[ <| as, "RequestID" -> toolID |>, opts ];

insertToolID[
    HoldPattern @ LLMToolResponse[ a: KeyValuePattern[ "Output" -> KeyValuePattern[ "String" -> s_String ] ], opts___ ],
    toolID_String,
    toolCall: HoldPattern[ _LLMToolRequest ]
] := LLMToolResponse[ <| a, "ResponseString" -> s, "RequestID" -> toolID, "Request" -> toolCall |>, opts ];

insertToolID[
    HoldPattern @ LLMToolResponse[ as_Association, opts___ ],
    toolID_String,
    toolCall: HoldPattern[ _LLMToolRequest ]
] := LLMToolResponse[ <| as, "RequestID" -> toolID, "Request" -> toolCall |>, opts ];

insertToolID[ fail_Failure, ___ ] :=
    fail;

insertToolID // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*toolMessageResponse*)
toolMessageResponse // beginDefinition;

(* On Wolfram 15.0, GenerateLLMToolResponse gives a bare Failure for a parameter that's missing or can't be interpreted.
   The service connection needs an LLMToolResponse for the request's ID, so the tool message gets the one that
   toolStringSplit makes from the Failure's message. Later requests in the reply rebuild the same response from the chat
   text, so the tool message doesn't change between requests. The Failure is kept everywhere else. A tool that
   getToolByName can't find has no LLMTool to make a response with, so it stays a Failure: *)
toolMessageResponse[ settings_, req: HoldPattern[ _LLMToolRequest ], _Failure, output_String ] :=
    With[ { tool = getToolByName @ req[ "Name" ] },
        Last @ toolStringSplit[ settings, req, tool, output ] /; MatchQ[ tool, HoldPattern[ _LLMTool ] ]
    ];

toolMessageResponse[ settings_, req_, response_, output_ ] :=
    response;

toolMessageResponse // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*sendToolResponseQ*)
sendToolResponseQ // beginDefinition;
(* TODO: allow one final response when reaching the limit and disable tools for the next chat submit *)
sendToolResponseQ[ KeyValuePattern[ "MaxToolResponses" -> n_Integer ], _ ] /; $toolCallCount > n := False;
sendToolResponseQ[ KeyValuePattern[ "SendToolResponse" -> False ], _ ] := False;
sendToolResponseQ[ _, response: HoldPattern[ _LLMToolResponse ] ] := ! TrueQ @ terminalToolResponseQ @ response;
sendToolResponseQ[ _, _ ] := True;
sendToolResponseQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*terminalToolResponseQ*)
terminalToolResponseQ // beginDefinition;

terminalToolResponseQ[ res: HoldPattern[ _LLMToolResponse ] ] :=
    TrueQ @ Or[ terminalQ @ res[ "Tool" ], terminalQ @ res[ "Data" ] ];

terminalToolResponseQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*terminalQ*)
terminalQ // beginDefinition;
terminalQ[ tool: HoldPattern[ _LLMTool ] ] := terminalQ @ tool[ "Data" ];
terminalQ[ KeyValuePattern[ "Output" -> KeyValuePattern[ "SendToolResponse" -> False ] ] ] := True;
terminalQ[ KeyValuePattern[ "SendToolResponse" -> False ] ] := True;
terminalQ[ _ ] := False;
terminalQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeToolResponseMessage*)
makeToolResponseMessage // beginDefinition;

makeToolResponseMessage[ settings_, response_, toolResponse_ ] :=
    makeToolResponseMessage[ settings, settings[ "Model" ], response, toolResponse ];

makeToolResponseMessage[ settings_, model_Association, response_, toolResponse_ ] :=
    With[ { images = toolResponseImagesMessage[ settings, response ] },
        {
            makeToolResponseMessage0[
                If[ settings[ "ToolMethod" ] === "Service", "Tool", settings[ "ToolResponseRole" ] ],
                settings[ "ToolResponseStyle" ],
                (* Images that go into their own message are left out here. The content of this message would not be
                   sent, but the service connection would still encode its images (about 25 ms each): *)
                If[ AssociationQ @ images, DeleteCases[ response, KeyValuePattern[ "Type" -> "Image" ] ], response ],
                toolResponse
            ],
            images,
            lastToolResponseMessage @ settings,
            (* With prompt cache optimization, this is a base prompt component instead (needsSettingsBasePrompts): *)
            If[ TrueQ @ settings[ "ToolCallRetryMessage" ] && ! promptCacheOptimizationQ @ settings,
                $toolCallRetryMessage,
                Nothing
            ]
        }
    ];

makeToolResponseMessage // endDefinition;


makeToolResponseMessage0 // beginDefinition;

makeToolResponseMessage0[ role_, "SystemTags", response_, toolResponse_ ] := <|
    "Role"          -> If[ StringQ @ role, role, "System" ],
    "Content"       -> wrapResponse[ "<system>", response, "</system>" ],
    "ToolResponse"  -> True,
    "ToolResponses" -> { toolResponse }
|>;

makeToolResponseMessage0[ "User", style_, response_, toolResponse_ ] := <|
    "Role"          -> "User",
    "Content"       -> wrapResponse[ "<tool_response>", response, "</tool_response>" ],
    "ToolResponse"  -> True,
    "ToolResponses" -> { toolResponse }
|>;

(* makeToolResponseMessage0[ service_, "Nemotron", response_ ] := <|
    "Role"          -> "User",
    "Content"       -> wrapResponse[ "<extra_id_1>Tool\n", response, "" ],
    "ToolResponse"  -> True,
    "ToolResponses" -> { toolResponse }
|>;

makeToolResponseMessage0[ service_, "Mistral", response_ ] := <|
    "Role"          -> "User",
    "Content"       -> wrapResponse[ "[TOOL_RESULTS] {\"content\": ", response, "} [/TOOL_RESULTS]" ],
    "ToolResponse"  -> True,
    "ToolResponses" -> { toolResponse }
|>; *)

makeToolResponseMessage0[ role_, style_, response_, toolResponse_ ] := <|
    "Role"          -> If[ StringQ @ role, role, "System" ],
    "Content"       -> response,
    "ToolResponse"  -> True,
    "ToolResponses" -> { toolResponse }
|>;

makeToolResponseMessage0 // endDefinition;


(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*toolResponseImagesMessage*)

(* The responses endpoint gets the output of a service tool call as text only (the content of the tool message is not
   sent), so a multimodal model would not see the images in it. They are given in a message that follows it instead.
   Like the tool response's own images, they are only sent in the request that follows the tool call: *)
toolResponseImagesMessage // beginDefinition;

toolResponseImagesMessage[ settings: KeyValuePattern[ "ToolMethod" -> "Service" ], response_List ] /;
    responsesRequestQ @ settings :=
        With[ { images = Cases[ response, KeyValuePattern[ "Type" -> "Image" ] ] },
            If[ images === { },
                Nothing,
                <|
                    "Role"          -> "User",
                    "Content"       -> wrapResponse[ "<tool_response_images>", images, "</tool_response_images>" ],
                    "ToolResponse"  -> True,
                    "HoldTemporary" -> True
                |>
            ]
        ];

toolResponseImagesMessage[ settings_, response_ ] := Nothing;

toolResponseImagesMessage // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*lastToolResponseMessage*)

(* The response to the last tool call that "MaxToolResponses" allows is sent, but the chat ends at the next tool call
   without sending its response (see sendToolResponseQ), which would leave the user without an answer. So the model is
   told to respond instead of calling another tool. Services differ in which messages they accept after a tool's
   output, so this is only done for the responses endpoint: *)
lastToolResponseMessage // beginDefinition;

lastToolResponseMessage[ settings: KeyValuePattern[ "MaxToolResponses" -> n_Integer ] ] /;
    $toolCallCount >= n && responsesRequestQ @ settings :=
        <| "Role" -> "User", "Content" -> $lastToolResponsePrompt, "ToolResponse" -> True, "HoldTemporary" -> True |>;

lastToolResponseMessage[ _ ] := Nothing;

lastToolResponseMessage // endDefinition;

$lastToolResponsePrompt = "\
<system-hint>
This was the last tool call available for this response, so do not make any more tool calls. \
Respond to the user now with the results you have. If the task is not finished, say what is left to do.
</system-hint>";


$toolCallRetryPrompt = "\
IMPORTANT: If a tool call does not give the expected output, \
ask the user before retrying unless you are ABSOLUTELY SURE you know how to fix the issue.";

$toolCallRetryMessage = <|
    "Role"          -> "System",
    "Content"       -> $toolCallRetryPrompt,
    "HoldTemporary" -> True
|>;


(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*wrapResponse*)
wrapResponse // beginDefinition;

wrapResponse[ left_, response_, right_ ] := Replace[
    Flatten @ { left, response, right },
    { s__String } :> StringJoin @ s
];

wrapResponse // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*appendToolCallEndToken*)
appendToolCallEndToken // beginDefinition;
appendToolCallEndToken[ settings_, string_String ] /; settings[ "ToolMethod" ] === "Simple" := string <> "\n/exec";
appendToolCallEndToken[ settings_, string_String ] := string <> "\nENDTOOLCALL";
appendToolCallEndToken // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*toolResponseString*)
toolResponseString // beginDefinition;
toolResponseString[ HoldPattern @ LLMToolResponse[ as_, ___ ] ] := toolResponseString @ as;
toolResponseString[ failed_Failure ] := ToString @ failed[ "Message" ];
(* When the tool can't be called (the tool doesn't exist, or a parameter is missing or can't be interpreted),
   LLMFunctions 2.4 (Wolfram 16.0) gives a response that holds the Failure. Earlier versions give the Failure itself: *)
toolResponseString[ KeyValuePattern @ { "InterpretedParameterValues" -> _Failure|_Missing, "Output" -> failed_Failure } ] :=
    toolResponseString @ failed;
toolResponseString[ as: KeyValuePattern[ "Output" -> output_ ] ] := toolResponseString[ as, output ];
toolResponseString[ as_, KeyValuePattern[ "String" -> output_ ] ] := toolResponseString[ as, output ];
toolResponseString[ as_, output_String ] := output;
toolResponseString[ as_, output_ ] := makeToolResponseString @ output;
toolResponseString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*checkToolMarkdownOutput*)
checkToolMarkdownOutput // beginDefinition;

(* NotebookReader results come from the user's own notebook, so the user already sees their images.
   Tool requests use the machine name of the tool (e.g. "notebook_reader"), so compare canonical names: *)
checkToolMarkdownOutput[ request_LLMToolRequest, output_ ] /;
    toolName[ request[ "Name" ], "Canonical" ] === "NotebookReader" :=
        output;

(* The same for a ReadCells call that reads the user's selection (cells "selection"), which is what a chat with the
   notebook tools has instead of NotebookReader. Other ReadCells calls can read any notebook, so they get the notice: *)
checkToolMarkdownOutput[ request_LLMToolRequest, output_ ] /;
    toolName[ request[ "Name" ], "Canonical" ] === "ReadCells" &&
    selectionReadQ @ Lookup[ Association @ request[ "ParameterValues" ], "cells", None ] :=
        output;

checkToolMarkdownOutput[ _, output_ ] :=
    checkMarkdownOutput @ output;

checkToolMarkdownOutput // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*checkMarkdownOutput*)
checkMarkdownOutput // beginDefinition;

checkMarkdownOutput[ output_ ] /; $openToolCallBoxes :=
    output;

checkMarkdownOutput[ output_? containsMarkdownImageQ ] := Replace[
    Flatten @ { output, $useMarkdownMessage },
    { s__String } :> StringJoin @ s
];

checkMarkdownOutput[ output_ ] :=
    output;

checkMarkdownOutput // endDefinition;

$useMarkdownMessage = "

(* IMPORTANT: The user does not see the output of this tool call. \
You must use this output in your response for them to see it. \
You can use any markdown links from the tool output in your response \
to show images or other formatted expressions to the user. *)";

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*containsMarkdownImageQ*)
containsMarkdownImageQ // beginDefinition;
containsMarkdownImageQ[ output_String ] := StringContainsQ[ output, "!["~~__~~"]("~~__~~")" ];
containsMarkdownImageQ[ output_List ] := AnyTrue[ output, containsMarkdownImageQ ];
containsMarkdownImageQ[ KeyValuePattern[ "Data" -> output_ ] ] := containsMarkdownImageQ @ output;
containsMarkdownImageQ[ _ ] := False;
containsMarkdownImageQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*appendToolResult*)
appendToolResult // beginDefinition;
appendToolResult // Attributes = { HoldFirst };

appendToolResult[ container_Symbol, settings: KeyValuePattern[ "ToolMethod" -> "Simple" ], output_String, id_String ] :=
    appendToolResult0[ container, settings, "\n/exec\nRESULT\n"<>escapeToolCallEnd[ output ]<>"\nENDRESULT(" <> id <> ")\n\n" ];

appendToolResult[ container_Symbol, settings_, output_String, id_String ] :=
    appendToolResult0[ container, settings, "\nENDTOOLCALL\nRESULT\n"<>escapeToolCallEnd[ output ]<>"\nENDRESULT(" <> id <> ")\n\n" ];

appendToolResult // endDefinition;

(* A tool call that was written while the tool was evaluated is replaced with the finished one, or written into its work
   group (see writeFinishedToolCall), so the result isn't added to the dynamic content (see writePendingToolCallInPlace): *)
appendToolResult0 // beginDefinition;
appendToolResult0 // Attributes = { HoldFirst };

appendToolResult0[ container_Symbol, settings_, append_String ] := (
    container[ "FullContent" ] = container[ "FullContent" ] <> append;
    If[ AssociationQ @ container[ "ActiveToolCall" ],
        container[ "ActiveToolCall", "Append" ] = append,
        container[ "DynamicContent" ] = container[ "DynamicContent" ] <> append
    ]
);

appendToolResult0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*writeFinishedToolCall*)

(* Replaces a pending tool call with the finished one, or writes it into its work group. toolEvaluation does this after
   the next request is sent, so formatting the tool call doesn't delay it: *)
writeFinishedToolCall // beginDefinition;
writeFinishedToolCall // Attributes = { HoldFirst };

writeFinishedToolCall[ container_Symbol, settings_ ] :=
    writeFinishedToolCall[ container, settings, container[ "ActiveToolCall" ] ];

writeFinishedToolCall[ container_Symbol, settings_, KeyValuePattern @ { "WorkGroupString" -> _, "Append" -> append_ } ] :=
    writeFinishedToolCallInGroup[ container, settings, append ];

writeFinishedToolCall[ container_Symbol, settings_, KeyValuePattern @ { "ChunkBoxID" -> _, "Append" -> append_ } ] :=
    writeFinishedToolCallAsStatic[ container, settings, append ];

writeFinishedToolCall[ container_Symbol, settings_, KeyValuePattern[ "Append" -> append_ ] ] :=
    writeFinishedToolCallInPlace[ container, settings, append ];

writeFinishedToolCall[ container_Symbol, settings_, _ ] :=
    Null;

writeFinishedToolCall // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*escapeToolCallEnd*)
(* A tool's output can contain the end marker (e.g. when reading a chat notebook), which would end the tool call there.
   This only changes the response text. The request right after the tool call and the Interpreted view of the tool call
   (while the result is available) use the original output. The Raw view and later requests show the backslash. *)
escapeToolCallEnd // beginDefinition;
escapeToolCallEnd[ output_String ] := StringReplace[ output, "ENDRESULT" -> "END\\RESULT" ];
escapeToolCallEnd // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Chat History*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*selectChatCells*)
selectChatCells // beginDefinition;

selectChatCells[ as_Association? AssociationQ, cell_CellObject, nbo_NotebookObject, appContainer_ ] :=
    Block[
        {
            $maxChatCells = Replace[
                Lookup[ as, "ChatHistoryLength" ],
                Except[ _Integer? Positive ] :> $maxChatCells
            ]
        },
        $selectedChatCells = If[ MatchQ[ appContainer, _CellObject ] && cellTaggedQ[ appContainer, "NotebookAssistantSidebarCell" ],
            (* 15.0: if in a new side bar chat, the scrolling cell may contain cells with UUID as their cell tag so use CellStyle to get them instead *)
            With[
                { scrollingCell = First[ Cells[ appContainer, CellTags -> "SidebarScrollingContentCell" ], Missing @ "NoSidebarScrollingContentCell" ] },
                { sidebarCells = If[ MissingQ @ scrollingCell, { }, Cells[ scrollingCell, CellStyle -> {"NotebookAssistant`Sidebar`ChatInput", "NotebookAssistant`Sidebar`ChatOutput" } ] ] },
                (* at minimum, the input cell should be present, so selectChatCells0 will have an internal error otherwise *)
                selectChatCells0[ cell, sidebarCells ]
            ],
            selectChatCells0[ cell, clearMinimizedChats @ nbo ]
        ]
    ] // LogChatTiming[ "SelectChatCells" ];

selectChatCells // endDefinition;


selectChatCells0 // beginDefinition;

(* If `$finalCell` is defined, it means we are evaluating through the cell tray widget button. This can be invoked from
   a cell that is in the middle of other generated outputs, e.g. a message cell that lies between an input and output.
   In these cases, we want to make sure we don't delete chat output cells that come after the generated cells,
   since the user is just looking for chat feedback for the selected cell. *)
selectChatCells0[ cell_CellObject, cells: { __CellObject } ] := selectChatCells0[ cell, cells, $finalCell ];

(* If `$finalCell` is defined, we can use it to filter out any cells that follow it via this pattern: *)
selectChatCells0[ cell_CellObject, { before___, final_, ___ }, final_ ] := selectChatCells0[ cell, { before, final }, None ];

(* Otherwise, proceed with cell selection: *)
selectChatCells0[ cell_CellObject, cells: { __CellObject }, final_ ] := Enclose[
    Module[ { cellData, cellPosition, before, groupPos, selectedRange, filtered, rest, selectedCells },

        cellData = ConfirmMatch[
            cellInformation @ cells,
            { KeyValuePattern[ "CellObject" -> _CellObject ].. },
            "CellInformation"
        ];

        (* Position of the current evaluation cell *)
        cellPosition = ConfirmBy[
            First @ FirstPosition[ cellData, KeyValuePattern[ "CellObject" -> cell ] ],
            IntegerQ,
            "EvaluationCellPosition"
        ];

        (* Select all cells up to and including the evaluation cell *)
        before = Reverse @ Take[ cellData, cellPosition ];
        groupPos = ConfirmBy[
            First @ FirstPosition[
                before,
                Alternatives[
                    KeyValuePattern[ "Style" -> $$chatDelimiterStyle ],
                    KeyValuePattern[ "ChatNotebookSettings" -> KeyValuePattern[ "ChatDelimiter" -> True ] ]
                ],
                { Length @ before }
            ],
            IntegerQ,
            "ChatDelimiterPosition"
        ];
        selectedRange = Reverse @ Take[ before, groupPos ];

        (* Filter out ignored cells *)
        filtered = ConfirmMatch[ filterChatCells @ selectedRange, { ___Association }, "FilteredCellInfo" ];

        (* If all cells are excluded, do nothing *)
        If[ filtered === { }, throwTop @ Null ];

        (* Delete output cells that come after the evaluation cell *)
        rest = keepValidGeneratedCells @ Drop[ cellData, cellPosition ];

        (* Get the selected cell objects from the filtered cell info *)
        selectedCells = ConfirmMatch[
            Lookup[ Flatten @ { filtered, rest }, "CellObject" ],
            { __CellObject },
            "FilteredCellObjects"
        ];

        (* Limit the number of cells specified by ChatHistoryLength, starting from current cell and looking backwards *)
        ConfirmMatch[
            Reverse @ Take[ Reverse @ selectedCells, UpTo @ $maxChatCells ],
            { __CellObject },
            "ChatHistoryLengthCellObjects"
        ]
    ],
    throwInternalFailure[ selectChatCells0[ cell, cells, final ], ## ] &
];

selectChatCells0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*keepValidGeneratedCells*)
keepValidGeneratedCells // beginDefinition;

(* When chat is triggered by an evaluation instead of a chat input, there can be generated cells between the
   evaluation cell and the previous chat output. For example:

       CellObject[ <Current evaluation cell> ]
       CellObject[ <Message/Print/Echo cells, etc.> ]
       CellObject[ <Output from the current evaluation cell> ]
       CellObject[ <Previous chat output> ] <--- We want to delete this cell, since it's from a previous evaluation

   At this point, the front end has already cleared previous output cells (messages, output, etc.), but the previous
   chat output cell is still there. We need to delete it so that the new chat output cell can be inserted in its place.
   `keepValidGeneratedCells` gathers up all the generated cells that come after the evaluation cell and if it finds
   a chat output cell, it deletes it.
*)
keepValidGeneratedCells[ cellData: { KeyValuePattern[ "CellObject" -> _CellObject ] ... } ] /; $AutomaticAssistance :=
    Module[ { delete, chatOutputs, cells },
        delete      = TakeWhile[ cellData, MatchQ @ KeyValuePattern[ "CellAutoOverwrite" -> True ] ];
        chatOutputs = Cases[ delete, KeyValuePattern[ "Style" -> $$chatOutputStyle ] ];
        cells       = Cases[ chatOutputs, KeyValuePattern[ "CellObject" -> cell_ ] :> cell ];
        NotebookDelete @ cells;
        DeleteCases[ delete, KeyValuePattern[ "CellObject" -> Alternatives @@ cells ] ]
    ];

(* When chat is triggered by a normal chat input evaluation, we only want to keep the next chat output if it exists: *)
keepValidGeneratedCells[ cellData_ ] :=
    TakeWhile[ cellData, MatchQ @ KeyValuePattern @ { "CellAutoOverwrite" -> True, "Style" -> $$chatOutputStyle } ];

keepValidGeneratedCells // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*chatHistoryCellsAndTarget*)
chatHistoryCellsAndTarget // beginDefinition;

chatHistoryCellsAndTarget[ { before___CellObject, after_CellObject } ] :=
    If[ MatchQ[ cellInformation @ after, KeyValuePattern[ "Style" -> $$chatOutputStyle ] ],
        { { before }, after },
        { { before, after }, None }
    ];

chatHistoryCellsAndTarget // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*AutoAssistant Processing*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Tags*)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*errorTaggedQ*)
errorTaggedQ // ClearAll;
errorTaggedQ[ s_  ] := taggedQ[ s, "ERROR" ];
errorTaggedQ[ ___ ] := False;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*warningTaggedQ*)
warningTaggedQ // ClearAll;
warningTaggedQ[ s_  ] := taggedQ[ s, "WARNING" ];
warningTaggedQ[ ___ ] := False;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*infoTaggedQ*)
infoTaggedQ // ClearAll;
infoTaggedQ[ s_  ] := taggedQ[ s, "INFO" ];
infoTaggedQ[ ___ ] := False;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*untaggedQ*)
untaggedQ // ClearAll;
untaggedQ[ as_Association? AssociationQ ] := untaggedQ @ as[ "FullContent" ];
untaggedQ[ s0_String? StringQ ] /; $alwaysOpen :=
    With[ { s = nonWhitespacePrefix[ $lastUntagged = s0 ] },
        Or[ StringStartsQ[ s, Except[ "[" ] ],
            StringLength @ s >= $maxTagLength && ! StringStartsQ[ s, $$tagPrefix, IgnoreCase -> True ]
        ]
    ];

untaggedQ[ ___ ] := False;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*taggedQ*)
taggedQ // ClearAll;
taggedQ[ s_ ] := taggedQ[ s, $$severityTag ];
taggedQ[ as_Association? AssociationQ, tag_ ] := taggedQ[ as[ "FullContent" ], tag ];
taggedQ[ s_String? StringQ, tag_ ] := StringStartsQ[ nonWhitespacePrefix @ s, "["~~tag~~"]", IgnoreCase -> True ];
taggedQ[ ___ ] := False;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*nonWhitespacePrefix*)
(* The tag checks above run on the full response for every chunk, but only need the start of
   StringDelete[ s, Whitespace ]. This gives a prefix of that string with at least 2 * $maxTagLength characters
   (or all of them if there are fewer), which is enough for the tag patterns and the length check in untaggedQ,
   without copying and scanning the whole response. *)
nonWhitespacePrefix // beginDefinition;

nonWhitespacePrefix[ s_String ] := nonWhitespacePrefix[ s, 4 * $maxTagLength ];

nonWhitespacePrefix[ s_String, n_Integer ] :=
    With[ { prefix = StringDelete[ StringTake[ s, UpTo[ n ] ], Whitespace ] },
        If[ StringLength @ prefix >= 2 * $maxTagLength || n >= StringLength @ s,
            prefix,
            nonWhitespacePrefix[ s, 2 * n ]
        ]
    ];

nonWhitespacePrefix // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*removeSeverityTag*)
removeSeverityTag // beginDefinition;
removeSeverityTag // Attributes = { HoldFirst };

removeSeverityTag[ s_Symbol? AssociationQ, cell_CellObject ] /; StringQ @ s[ "FullContent" ] :=
    Module[ { tag },
        tag = StringReplace[ s[ "FullContent" ], t:$$tagPrefix~~___~~EndOfString :> t ];
        s = untagString @ s;
        setCurrentValue[ cell, { TaggingRules, "MessageTag" }, ToUpperCase @ StringDelete[ tag, Whitespace ] ]
    ];

removeSeverityTag // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*untagString*)
untagString // beginDefinition;

untagString[ as: KeyValuePattern @ { "FullContent" -> full_, "DynamicContent" -> dynamic_ } ] :=
    Association[ as, "FullContent" -> untagString @ full, "DynamicContent" -> untagString @ dynamic ];

untagString[ str_String? StringQ ] := StringDelete[ str, $$tagPrefix, IgnoreCase -> True ];

untagString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Minimized Assistant Cells*)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*processErrorCell*)
processErrorCell // beginDefinition;
processErrorCell // Attributes = { HoldFirst };

processErrorCell[ container_, cell_CellObject ] := (
    removeSeverityTag[ container, cell ];
    SetOptions[ cell, "AssistantOutputError" ];
    openChatCell @ cell
);

processErrorCell // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*processWarningCell*)
processWarningCell // beginDefinition;
processWarningCell // Attributes = { HoldFirst };

processWarningCell[ container_, cell_CellObject ] := (
    removeSeverityTag[ container, cell ];
    SetOptions[ cell, "AssistantOutputWarning" ];
    openChatCell @ cell
);

processWarningCell // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*processInfoCell*)
processInfoCell // beginDefinition;
processInfoCell // Attributes = { HoldFirst };

processInfoCell[ container_, cell_CellObject ] := (
    removeSeverityTag[ container, cell ];
    SetOptions[ cell, "AssistantOutput" ];
    $lastAutoOpen = $autoOpen;
    If[ TrueQ @ $autoOpen, openChatCell @ cell ]
);

processInfoCell // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*openChatCell*)
openChatCell // beginDefinition;

openChatCell[ cell_CellObject ] :=
    Module[ { prev, attached },
        prev = PreviousCell @ cell;
        attached = Cells[ prev, AttachedCell -> True, CellStyle -> "MinimizedChatIcon" ];
        NotebookDelete @ attached;
        SetOptions[
            cell,
            CellMargins     -> Inherited,
            CellOpen        -> Inherited,
            CellFrame       -> Inherited,
            ShowCellBracket -> Inherited,
            Initialization  -> Inherited
        ]
    ];

openChatCell // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*openChatCellOnce*)
openChatCellOnce // beginDefinition;
openChatCellOnce // Attributes = { HoldFirst };

(* Opening is a no-op once the cell is open, so skip the synchronous front end calls on every subsequent chunk: *)
openChatCellOnce[ container_Symbol? AssociationQ, cell_ ] /; container[ "OpenedCell" ] === cell :=
    Null;

openChatCellOnce[ container_Symbol? AssociationQ, cell_ ] := (
    openChatCell @ cell;
    container[ "OpenedCell" ] = cell;
);

openChatCellOnce // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Cells*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*WriteChatOutputCell*)
(* $SidebarChat may be False by the time this function is called so we can't use it in a separate Conditioned definition *)
WriteChatOutputCell[
    cell_CellObject,
    new_Cell,
    info: KeyValuePattern[ "ExpressionUUID" -> uuid_String ]
] := Enclose[
    Module[ { output, input, sidebarQ },
        sidebarQ = cellTaggedQ[ cell, "SidebarTopCell" ];
        input = PreviousCell[ cell, CellStyle -> If[ sidebarQ, "NotebookAssistant`Sidebar`ChatInput", "ChatInput" ] ]; (* kind of a hack, but we know there should be a corresponding ChatInput cell *)
        NotebookWrite[ cell, new, None, AutoScroll -> False ];
        output = NextCell[ input, CellTags -> uuid ]; (* we set the uuid previously *)
        (* The cell expression was specifically constructed that the UUID appears first in the CellTags *)
        setCurrentValue[ output, CellTags , Replace[ new, Cell[ ___, CellTags -> { uuid, rest___ }, ___ ] :> { rest } ] ]; (* an empty list clears the CellTags option *)
        $lastChatOutput = output;
        attachChatOutputMenu @ output;

        (*
            At this point, the selection behavior mimics standard cell evaluations.
            But if the ChatInput/Output came from the chatbar, then move back to the chatbar.
        *)
        If[ ! sidebarQ, returnFocusToChatbar[ ] ];
    ],
    throwInternalFailure
];

WriteChatOutputCell[ args___ ] :=
    catchMine @ throwFailure[ "InvalidArguments", WriteChatOutputCell, HoldForm @ WriteChatOutputCell @ args ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*returnFocusToChatbar*)
returnFocusToChatbar // beginDefinition;

returnFocusToChatbar[ ] :=
    With[
        { nbo = EvaluationNotebook[ ] },
        { chatbarCell = First[ Cells[ nbo, AttachedCell -> True, CellTags -> "NotebookAssistantChatbarCell" ], None ] },
        If[
            And[
                chatbarCell =!= None,
                Not @ TrueQ @ AbsoluteCurrentValue[ chatbarCell, { TaggingRules, "MinimizedQ" } ],
                TrueQ @ AbsoluteCurrentValue[ chatbarCell, { TaggingRules, "ChatbarChatQ" } ]
            ]
            ,
            setCurrentValue[ chatbarCell, { TaggingRules, "ChatbarChatQ" }, Inherited ];
            FrontEnd`MoveCursorToInputField[ nbo, "AttachedChatInputField", chatbarCell, chatbarCell ]
        ]
    ];

returnFocusToChatbar // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*createNewChatOutput*)
createNewChatOutput // beginDefinition;
createNewChatOutput[ settings_, None, cell_Cell ] := cellPrint @ cell;
createNewChatOutput[ settings_, target_, cell_Cell ] /; settings[ "TabbedOutput" ] === False := cellPrint @ cell;
createNewChatOutput[ settings_, target_CellObject, cell_Cell ] := prepareChatOutputPage[ target, cell ];
createNewChatOutput // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*prepareChatOutputPage*)
prepareChatOutputPage // beginDefinition;

prepareChatOutputPage[ target_CellObject, cell_Cell ] := Enclose[
    Catch @ Module[ { prevCellExpr, prevPage, encoded, pageData, newCellObject },

        prevCellExpr = ConfirmMatch[ NotebookRead @ target, _Cell | $Failed, "NotebookRead" ];

        If[ FailureQ @ prevCellExpr,
            (* The target cell is gone, so just create a new one instead of trying to page outputs: *)
            Throw @ cellPrint @ cell
        ];

        If[ MatchQ[ prevCellExpr,
                Alternatives[
                    (* legacy patterns *)
                    Cell[ BoxData[ TagBox[ _, "DynamicTextDisplay", ___ ] ], ___ ],
                    Cell[ BoxData[ StyleBox[ TagBox[ _, "DynamicTextDisplay", ___ ], ___ ] ], ___ ],
                    (* modern patterns *)
                    Cell[ BoxData[ DynamicModuleBox[ ___, BoxID -> "DynamicTextDisplay", ___ ] ], ___ ],
                    Cell[ BoxData[ StyleBox[ DynamicModuleBox[ ___, BoxID -> "DynamicTextDisplay", ___ ], ___ ] ], ___ ],
                    (* see activeAIAssistantDynamicModule *)
                    Cell[ BoxData[ GridBox[ { { DynamicModuleBox[ ___, BoxID -> "DynamicTextDisplay", ___ ], _ } }, ___ ] ], ___ ],
                    (* in-place output, see inPlaceTailDynamicModule *)
                    Cell[
                        TextData @ {
                            ___,
                            Cell[ BoxData @ FormBox[ DynamicModuleBox[ ___, BoxID -> "DynamicTextDisplay", ___ ], ___ ], ___ ]
                        },
                        ___
                    ]
                ]
            ],
            (* The target cell is a left-over dynamic chat output that hasn't been cleaned up properly,
               so delete it and create a new chat output. *)
            NotebookDelete @ target;
            Throw @ cellPrint @ cell
        ];

        prevPage = ConfirmMatch[
            Replace[ First @ prevCellExpr, text_String :> TextData @ { text } ],
            _TextData,
            "PageContent"
        ];

        encoded = ConfirmBy[
            makeMinimalPageData[
                prevPage,
                (* Cloud: this formulation works on Cloud and Desktop,  Cell[ ___, TaggingRules -> KeyValuePattern[ { "ChatData" -> cd_ } ], ___ ] does not *)
                Lookup[
                    FirstCase[ prevCellExpr, Cell[ ___, TaggingRules -> tr_, ___ ] :> tr, <| |>, { 0, Infinity } ],
                    "ChatData",
                    <| |>,
                    BinaryDeserialize @ BaseDecode @ # &
                ]
            ],
            StringQ,
            "BaseEncode"
        ];

        pageData = ConfirmBy[
            Replace[
                prevCellExpr,
                {
                    Cell[ __, TaggingRules -> KeyValuePattern[ "PageData" -> data_ ], ___ ] :> Association @ data,
                    _ :> <| |>
                }
            ],
            AssociationQ,
            "PageData"
        ];

        If[ ! AssociationQ @ pageData[ "Pages" ], pageData[ "Pages" ] = <| 1 -> encoded |> ];
        If[ ! IntegerQ @ pageData[ "PageCount" ], pageData[ "PageCount" ] = 1 ];
        If[ ! IntegerQ @ pageData[ "CurrentPage" ], pageData[ "CurrentPage" ] = 1 ];
        pageData[ "PagedOutput" ] = True;

        newCellObject = cellPrint @ cell;
        setCurrentValue[ newCellObject, { TaggingRules, "PageData" }, pageData ];
        newCellObject
    ],
    throwInternalFailure
];

prepareChatOutputPage // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*activeAIAssistantCell*)
activeAIAssistantCell // beginDefinition;
activeAIAssistantCell // Attributes = { HoldFirst };

activeAIAssistantCell[ container_, settings_Association? AssociationQ, cellTags_ ] :=
    activeAIAssistantCell[ container, settings, cellTags, Lookup[ settings, "ShowMinimized", Automatic ] ];

activeAIAssistantCell[
    container_,
    settings: KeyValuePattern[ "CellObject" :> cellObject_ ], (* Cloud: cellObject is unused *)
    cellTags0_,
    minimized_
] /; $cloudNotebooks :=
    With[
        {
            label     = RawBoxes @ TemplateBox[ { }, "MinimizedChatActive" ],
            reformat  = dynamicAutoFormatQ @ settings,
            task      = Lookup[ settings, "Task" ],
            formatter = getFormattingFunction @ settings,
            (* Cloud: CurrentValue[_CellObject, CellTags] returns $Failed if none exist *)
            cellTags  = Replace[ cellTags0, Except[ _String | { ___String } ] :> Inherited ]
        },
        Cell[
            BoxData @ ToBoxes @
                DynamicModule[ { x = 0 },
                    Function[
                        disp,
                        If[ TrueQ @ reformat,
                            Dynamic[ Refresh[ disp, TrackedSymbols :> { x }, UpdateInterval -> 0.4 ], Deinitialization :> Quiet @ TaskRemove @ task ]
                            ,
                            Dynamic[ disp, Deinitialization :> Quiet @ TaskRemove @ task ]
                        ],
                        HoldAll
                    ][
                        x++;
                        If[ MatchQ[ $reformattedCell, _Cell ],
                            Pause[ 1 ];
                            NotebookWrite[ EvaluationCell[ ], $reformattedCell ]; (* rewriting itself in a dynamic is OK on Cloud, not OK on Desktop *)
                            ,
                            catchTop @ dynamicTextDisplay[ container, formatter, reformat ]
                        ]
                    ],
                    BoxID -> "DynamicTextDisplay"
                ],
            "Output",
            "ChatOutput",
            Sequence @@ Flatten[ { $closedChatCellOptions } ],
            Selectable      -> False,
            Editable        -> False,
            (* Cloud: bug? the send button does not turn into a stop button, so the dingbat is the only "stop" button *)
            If[ TrueQ @ settings[ "SetCellDingbat" ],
                CellDingbat -> Cell[ BoxData @ makeActiveOutputDingbat @ settings, Background -> None ],
                Sequence @@ { }
            ],
            (* Cloud: neither an empty list not Inherited auto-removes the CellTags option *)
            If[ MatchQ[ cellTags, { } | Inherited ], Sequence @@ { }, CellTags -> cellTags ],
            CellTrayWidgets    -> <| "ChatFeedback" -> <| "Visible" -> False |> |>,
            PrivateCellOptions -> { "ContentsOpacity" -> 1 },
            TaggingRules       -> <| "ChatNotebookSettings" -> toSmallSettings @ settings |>
        ]
    ];

activeAIAssistantCell[
    container_,
    settings: KeyValuePattern[ "CellObject" :> _ ],
    cellTags0_,
    _
] /; inPlaceOutputQ @ settings :=
    With[
        {
            (* An inline BoxData cell would get StandardForm styles (code font and spacing, and quotes on strings, such
               as the "" shown before the first text arrives), so the tail is in TextForm, which looks like the text
               it's replaced with: *)
            tail = Cell[
                BoxData @ FormBox[
                    ToBoxes @ inPlaceTailDynamicModule[ container, getFormattingFunction @ settings ],
                    TextForm
                ],
                ShowStringCharacters -> False
            ],
            cellTags = Replace[ cellTags0, Except[ _String | { ___String } ] :> Inherited ]
        },
        container[ "InPlace"  ] = True;
        container[ "TailCell" ] = tail;
        Cell[
            TextData @ { tail },
            "ChatOutput",
            Initialization     -> None,
            CellDingbat        -> ToBoxes @ chatbookIcon[ "ChatOutputCellDingbatActive", False ],
            CellEditDuplicate  -> False,
            CellTags           -> cellTags,
            CellTrayWidgets    -> <| "ChatFeedback" -> <| "Visible" -> False |> |>,
            CodeAssistOptions  -> { "AutoDetectHyperlinks" -> False },
            Editable           -> True,
            LanguageCategory   -> None,
            LineIndent         -> 0,
            PrivateCellOptions -> { "ContentsOpacity" -> 1 },
            Selectable         -> True,
            ShowAutoSpellCheck -> False,
            ShowCursorTracker  -> False,
            TaggingRules       -> <| "ChatNotebookSettings" -> toSmallSettings @ settings |>
        ]
    ];

activeAIAssistantCell[
    container_,
    settings: KeyValuePattern[ "CellObject" :> cellObject_ ],
    cellTags0_,
    minimized_
] :=
    With[
        {
            label     = RawBoxes @ TemplateBox[ { }, "MinimizedChatActive" ],
            reformat  = dynamicAutoFormatQ @ settings,
            task      = Lookup[ settings, "Task" ],
            uuid      = container[ "UUID" ],
            formatter = getFormattingFunction @ settings,
            cellTags  = Replace[ cellTags0, Except[ _String | { ___String } ] :> Inherited ],
            assistant = TrueQ @ $WorkspaceChat || TrueQ @ $SidebarChat,
            outer     = Which[
                TrueQ @ $WorkspaceChat, assistantMessageBoxActive[ #, "Workspace" ]&,
                TrueQ @ $SidebarChat,   assistantMessageBoxActive[ #, "Sidebar" ]&,
                True,                   # & ]
        },
        Cell[
            BoxData @ outer @ ToBoxes @ activeAIAssistantDynamicModule[ container, settings, task, formatter, reformat ],
            "Output",
            If[ $SidebarChat, "NotebookAssistant`Sidebar`ChatOutput", "ChatOutput" ],
            If[ TrueQ @ $AutomaticAssistance && MatchQ[ minimized, True|Automatic ],
                Sequence @@ Flatten[ {
                    $closedChatCellOptions,
                    Initialization :> catchTop @ attachMinimizedIcon[ EvaluationCell[ ], label ]
                } ],
                Initialization -> None
            ],
            (* The active dingbat is only for chat outputs in notebooks. In the assistant window and the sidebar, the
               ChatOutput styles have no dingbat, and an explicit one would override them (GH#2043): *)
            If[ assistant,
                Sequence @@ { },
                CellDingbat -> ToBoxes @ chatbookIcon[ "ChatOutputCellDingbatActive", False ]
            ],
            CellEditDuplicate  -> False,
            CellTags           -> cellTags,
            CellTrayWidgets    -> <| "ChatFeedback" -> <| "Visible" -> False |> |>,
            CodeAssistOptions  -> { "AutoDetectHyperlinks" -> False },
            Editable           -> ! assistant,
            LanguageCategory   -> None,
            LineIndent         -> 0,
            PrivateCellOptions -> { "ContentsOpacity" -> 1 },
            Selectable         -> ! assistant,
            ShowAutoSpellCheck -> False,
            ShowCursorTracker  -> False,
            TaggingRules       -> <| "ChatNotebookSettings" -> toSmallSettings @ settings |>
        ]
    ];

activeAIAssistantCell // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*inPlaceTailDynamicModule*)

(* The tail of an in-place chat output (see inPlaceOutputQ). It's kept while the response streams and replaced at the end
   (see replaceActiveTail), so it needs none of the cleanup that activeAIAssistantDynamicModule does, and it
   has no Initialization or DynamicWrapper:
   - An Initialization makes the front end start a new kernel after the kernel is quit, to run it again.
   - An asynchronous DynamicWrapper in a tail that's replaced during the evaluation that printed the cell leaves the
     cell marked as evaluating ("Evaluating" in CellInformation) after that evaluation is finished.
   If the kernel is quit while a response streams, the tail stays as it was, showing the last text it displayed.
   It has no Deinitialization either: the front end only runs one in a DynamicModule that has an Initialization. *)
inPlaceTailDynamicModule // beginDefinition;
inPlaceTailDynamicModule // Attributes = { HoldFirst };

inPlaceTailDynamicModule[ container_, formatter_ ] :=
    inPlaceTailDynamicModule[ container, formatter, createDynamicTrigger @ container ];

inPlaceTailDynamicModule[ container_, formatter_, HoldComplete[ trigger_Symbol ] ] :=
    DynamicModule[ { cachedDynamicOutput, displayedContentHash = None, toolCallOpen = False },
        Dynamic[
            (* The chunk handlers can request an immediate update via the trigger (see updateDynamicDisplay): *)
            trigger;
            (* After a kernel quit, the container is gone, so the last display stays: *)
            If[ ! AssociationQ @ container,
                cachedDynamicOutput,
                With[ { contentHash = Hash @ { container[ "DynamicContent" ], toolCallOpen } },
                    If[ contentHash =!= displayedContentHash,
                        cachedDynamicOutput = catchTop @ withStreamingToolCallState[
                            container,
                            toolCallOpen,
                            dynamicTextDisplay[ container, formatter, True ]
                        ];
                        displayedContentHash = If[ FailureQ @ cachedDynamicOutput, None, contentHash ]
                    ];
                    cachedDynamicOutput
                ]
            ],
            TrackedSymbols :> { trigger, toolCallOpen },
            UpdateInterval -> 0.5
        ],
        BoxID -> "DynamicTextDisplay"
    ];

inPlaceTailDynamicModule // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*withStreamingToolCallState*)

(* Evaluates the streaming display `eval` with the open state of a tool call whose arguments are still streaming (see
   streamingToolCallView in Formatting/ToolCalls.wl). The state is the variable `open` of a DynamicModule around the
   display (see activeTailDynamic), which the front end toggles, and which it sends to the kernel when the display is
   refreshed. The display gives it to the chunk handlers in the container, so that the pending tool call can be opened
   if it was (see pendingToolCallItems), and the chunk handlers request a reset to closed once the tool call has been
   written, since the next tool call is shown in the same display (in the sidebar and assistant window). *)
withStreamingToolCallState // beginDefinition;
withStreamingToolCallState // Attributes = { HoldAll };

(* Without a variable for the open state, a tool call whose arguments are streaming can't be opened (see
   activeTailDynamic): *)
withStreamingToolCallState[ container_, None, eval_ ] :=
    eval;

withStreamingToolCallState[ container_, open_Symbol, eval_ ] :=
    withStreamingToolCallState[ container, open, eval, { "StreamingToolCallOpen", "ResetStreamingToolCall" } ];

(* The inner tail of a work group has keys of its own (see workGroupTailDynamicModule): *)
withStreamingToolCallState[ container_, open_Symbol, eval_, { openKey_String, resetKey_String } ] :=
    If[ AssociationQ @ container,
        If[ TrueQ @ container[ resetKey ],
            open = False;
            KeyDropFrom[ container, resetKey ]
        ];
        Block[ { $streamingToolCallOpen = Hold @ open, $streamingToolCallShown = False },
            With[ { result = eval },
                container[ openKey ] = TrueQ @ $streamingToolCallShown && TrueQ @ open;
                result
            ]
        ],
        eval
    ];

withStreamingToolCallState // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*activeAIAssistantDynamicModule*)
activeAIAssistantDynamicModule // beginDefinition;

activeAIAssistantDynamicModule // Attributes = { HoldFirst };

activeAIAssistantDynamicModule[ container_, settings_, task_, formatter_, reformat_ ] :=
    activeAIAssistantDynamicModule[
        container,
        (* Only the sidebar follows the response as it streams (see scrollOutputQ): *)
        TrueQ @ $SidebarChat && scrollOutputQ @ settings,
        task,
        formatter,
        reformat,
        createDynamicTrigger @ container,
        createStaticParts @ container,
        createDisplayState @ container,
        (* Work groups show tool calls in their headers, so only a response without them opens one in the tail (see
           activeTailDynamic): *)
        ! TrueQ[ dynamicSplitQ @ settings && workGroupSettingsQ @ settings ]
    ];

(* Let the writeResult function do the final rewrite of the cell; it also ensures the cell is editable before rewrite.
   The display shows the static parts of the response (see createStaticParts), followed by the text that isn't static
   yet (see activeTailDynamic). Before them, in a grid that looks the same as the parts alone, is a DynamicModule that
   shows nothing: its Initialization and Deinitialization keep track of the display. If the display is removed while
   the response streams (e.g. the assistant window was closed), the response stops at its next static part (see
   writeWorkText).

   The DynamicModule doesn't contain the rest of the display. Some boxes in the static parts have Dynamics that the
   front end's "System" kernel evaluates (e.g. the header of a work group), and the front end initializes each
   DynamicModule around such a Dynamic in that kernel, and then again in the main kernel for the next Dynamic there. In
   the sidebar, that took about 0.2 s before each tool call.

   The front end also makes the DynamicModule again sometimes while the response streams (e.g. when the stylesheet
   changes), which runs the Deinitialization of the old one and the Initialization of the new one, in either order. So
   the Deinitialization only counts as a removal for the DynamicModule that the container has, and the Initialization
   undoes it: *)
activeAIAssistantDynamicModule[
    container_,
    scroll_,
    task_,
    formatter_,
    reformat_,
    trigger_HoldComplete,
    parts_HoldComplete,
    state: HoldComplete[ _, _, _, scrollToEnd_Symbol ],
    toolCallOpenerQ_
] :=
    With[ { tail = activeTailDynamic[ container, formatter, reformat, trigger, state, toolCallOpenerQ ] },
        RawBoxes @ GridBox[
            {
                {
                    ToBoxes @ DynamicModule[ { dmBox },
                        "",
                        BoxID            -> "DynamicTextDisplay",
                        Deinitialization :> (
                            Quiet @ TaskRemove @ task;
                            If[ AssociationQ @ container && container[ "DynamicBoxObject" ] === dmBox,
                                container[ "OutputRemoved" ] = True
                            ]
                        ),
                        Initialization :> (
                            dmBox = EvaluationBox[ ];
                            (* The sidebar's scrolling cell has the symbol of its scroll position: *)
                            If[ scroll,
                                scrollToEnd = Lookup[
                                    CurrentValue[ ParentCell @ ParentCell @ EvaluationCell[ ], TaggingRules ],
                                    "ScrollPositionSymbol",
                                    Function[ Null ],
                                    Function[ x, Function[ x = { 0, Scaled[ 1. ] } ], HoldFirst ]
                                ]
                            ];
                            If[ AssociationQ @ container,
                                container[ "DynamicBoxObject" ] = dmBox;
                                container[ "OutputRemoved"    ] = False
                            ]
                        )
                    ],
                    ToBoxes @ staticPartsView[ parts, tail ]
                }
            },
            BaselinePosition -> { 1, 2 },
            GridBoxAlignment -> { "Columns" -> { { Left } }, "Rows" -> { { Baseline } } },
            GridBoxSpacings  -> { "Columns" -> { { 0 } }, "Rows" -> { { 0 } } },
            RowMinHeight     -> 0
        ]
    ];

activeAIAssistantDynamicModule // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*activeTailDynamic*)

(* The Dynamic of the text that isn't static yet, which polls the container. Once the response is finished, it shows the
   last text it formatted until the cell is rewritten. Its state is in symbols (see createDisplayState), since the
   front end makes this Dynamic again after each static part (see staticPartsView).

   The open state of a tool call whose arguments are streaming is the exception: the front end toggles it, so it's a
   variable of a DynamicModule around the Dynamic (see withStreamingToolCallState), which closes the tool call again
   when a static part is added. The front end makes that DynamicModule again after each static part too, which made the
   sidebar about 50 ms slower to start each tool. So it's only there for a response without work groups (the tail of a
   response with them doesn't show its tool calls), and otherwise the open state is None.

   Quitting the kernel while the response streams loses the static parts and the state, so the display's cell is then
   deleted. The cell is deleted after this evaluation, since deleting the cell of the Dynamic that the front end is
   waiting for could crash it: *)
activeTailDynamic // beginDefinition;
activeTailDynamic // Attributes = { HoldAll };

activeTailDynamic[ container_, formatter_, reformat_, trigger_, state_, True ] :=
    DynamicModule[ { toolCallOpen = False },
        Evaluate @ activeTailDynamic0[ container, formatter, reformat, trigger, state, toolCallOpen ]
    ];

activeTailDynamic[ container_, formatter_, reformat_, trigger_, state_, False ] :=
    activeTailDynamic0[ container, formatter, reformat, trigger, state, None ];

activeTailDynamic // endDefinition;


activeTailDynamic0 // beginDefinition;
activeTailDynamic0 // Attributes = { HoldAll };

activeTailDynamic0[
    container_,
    formatter_,
    reformat_,
    HoldComplete[ trigger_Symbol ],
    HoldComplete[
        cachedDynamicOutput_Symbol,
        displayedContentHash_Symbol,
        scrollPending_Symbol,
        scrollToEnd_Symbol
    ],
    toolCallOpen_Symbol
] :=
    With[ { sessionID = $SessionID },
        Dynamic[
            (* The chunk handlers can request an immediate update via the trigger (see updateDynamicDisplay): *)
            trigger;
            If[ $SessionID =!= sessionID,
                With[ { c = EvaluationCell[ ] },
                    With[ { cell = Replace[ ParentCell @ c, Except[ _CellObject ] :> c ] },
                        SessionSubmit @ NotebookDelete @ cell
                    ]
                ];
                "",
                With[ { contentHash = Hash @ { container[ "DynamicContent" ], toolCallOpen } },
                    Which[
                        KeyExistsQ[ container, "FinishedCell" ],
                            cachedDynamicOutput,
                        (* Nothing changed since the last update, so there's nothing to reformat: *)
                        contentHash === displayedContentHash,
                            (* Scrolling happens before new output is displayed, so scroll once more after it: *)
                            If[ TrueQ @ scrollPending, scrollPending = False; scrollToEnd[ ] ];
                            cachedDynamicOutput,
                        True,
                            scrollToEnd[ ];
                            cachedDynamicOutput = catchTop @ withStreamingToolCallState[
                                container,
                                toolCallOpen,
                                dynamicTextDisplay[ container, formatter, reformat ]
                            ];
                            displayedContentHash = If[ FailureQ @ cachedDynamicOutput, None, contentHash ];
                            scrollPending = True;
                            cachedDynamicOutput
                    ]
                ]
            ],
            TrackedSymbols :> { trigger, toolCallOpen },
            UpdateInterval -> 0.5
        ]
    ];

activeTailDynamic0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*createDisplayState*)

(* The state of the tail of a streaming display (see activeTailDynamic): the last text it formatted, the hash of what
   that was formatted from, whether to scroll once more, and the function that scrolls (see
   activeAIAssistantDynamicModule). The container has the symbols, so that they're cleared after the response (see
   clearStreamingSymbols): *)
createDisplayState // beginDefinition;
createDisplayState // Attributes = { HoldFirst };

createDisplayState[ container_ ] :=
    Module[ { cachedDynamicOutput, displayedContentHash, scrollPending, scrollToEnd },
        displayedContentHash = None;
        scrollPending        = False;
        scrollToEnd          = Function[ Null ];
        With[ { state = HoldComplete[ cachedDynamicOutput, displayedContentHash, scrollPending, scrollToEnd ] },
            If[ AssociationQ @ container, container[ "DisplayState" ] = state ];
            state
        ]
    ];

createDisplayState // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*createDynamicTrigger*)
(* Creates a symbol for this chat's output display to track, which `updateDynamicDisplay` sets to request an update. *)
createDynamicTrigger // beginDefinition;
createDynamicTrigger // Attributes = { HoldFirst };

createDynamicTrigger[ container_ ] := Module[ { trigger },
    trigger = 0;
    If[ AssociationQ @ container, container[ "DynamicTrigger" ] = HoldComplete @ trigger ];
    HoldComplete @ trigger
];

createDynamicTrigger // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*getFormattingFunction*)
getFormattingFunction // beginDefinition;

getFormattingFunction[ as_? AssociationQ ] :=
    getFormattingFunction[ as, getProcessingFunction[ as, "FormatChatOutput" ] ];

getFormattingFunction[ as_, func_ ] := (
    $ChatHandlerData[ "EventName" ] = "FormatChatOutput";
    func @ ##
) &;

getFormattingFunction // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*getToolFormatter*)
getToolFormatter // beginDefinition;

getToolFormatter[ as_? AssociationQ ] :=
    getToolFormatter[ as, getProcessingFunction[ as, "FormatToolCall" ] ];

getToolFormatter[ as_, func_ ] := Function[
    $ChatHandlerData[ "EventName" ] = "FormatToolCall";
    func @ ##
];

getToolFormatter // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*dynamicAutoFormatQ*)
dynamicAutoFormatQ // beginDefinition;
dynamicAutoFormatQ[ KeyValuePattern[ "DynamicAutoFormat" -> format: (True|False) ] ] := format;
dynamicAutoFormatQ[ KeyValuePattern[ "AutoFormat" -> format_ ] ] := TrueQ @ format;
dynamicAutoFormatQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*dynamicTextDisplay*)
dynamicTextDisplay // beginDefinition;
dynamicTextDisplay // Attributes = { HoldFirst };

dynamicTextDisplay[ container_, formatter_, reformat_ ] /; $highlightDynamicContent :=
    Block[ { $highlightDynamicContent = False },
        Framed[ dynamicTextDisplay[ container, formatter, reformat ], FrameStyle -> Purple ]
    ];

dynamicTextDisplay[ container_, _, _ ] /; AssociationQ @ container && container[ "DynamicContent" ] === None := "";

dynamicTextDisplay[ container_, formatter_, True ] := Module[ { content, data, mode, formatted },
    content = container[ "DynamicContent" ];
    data = <|
        "Status"    -> If[ StringQ @ content, "Streaming", "Waiting" ],
        "Container" :> container,
        $ChatHandlerData
    |>;
    (* The blocks at the start belong to the work group in progress, whose header shows the current one (see
       "Work Groups"): *)
    mode = If[ $workGroupMode === Automatic && workGroupActiveQ @ container, "SkipLeading", $workGroupMode ];
    formatted = ReplaceAll[
        Block[ { $workGroupMode = mode, $workGroupLabel = None },
            With[ { f = formatter[ content, data ] },
                If[ mode === "SkipLeading" && $workGroupLabel =!= None, container[ "WorkLabel" ] = $workGroupLabel ];
                f
            ]
        ],
        {
            TemplateBox[ c_, "NotebookAssistant`Sidebar`ChatCodeBlockTemplate", rest___ ] :>
                If[ TrueQ @ $highlightDynamicContent,
                    FrameBox[ TemplateBox[ c, "NotebookAssistant`Sidebar`ChatCodeBlockTemplateActive", rest ], FrameStyle -> RGBColor[ 0.8, 0.3, 0.8 ] ],
                    TemplateBox[ c, "NotebookAssistant`Sidebar`ChatCodeBlockTemplateActive", rest ]
                ],
            TemplateBox[ c_, "ChatCodeBlockTemplate", rest___ ] :>
                If[ TrueQ @ $highlightDynamicContent,
                    FrameBox[ TemplateBox[ c, "ChatCodeBlockTemplateActive", rest ], FrameStyle -> RGBColor[ 0.8, 0.3, 0.8 ] ],
                    TemplateBox[ c, "ChatCodeBlockTemplateActive", rest ]
                ]
        }
    ];
    conformToExpression @ If[
        dynamicProgressIndicatorQ[ content, formatted ] && ! (mode === "SkipLeading" && emptyDisplayQ @ formatted),
        { formatted, " \n ", Pane[ chatbookIcon[ "PercolateProgressAnimation", False ], Alignment -> Left, ImageSize -> Scaled[ 1 ] ] }
        ,
        formatted
    ]
];

dynamicTextDisplay[ container_, formatter_, False ] /; AssociationQ @ container :=
    RawBoxes @ Cell @ If[ StringQ @ container[ "DynamicContent" ], TextData, BoxData ] @ container[ "DynamicContent" ];

dynamicTextDisplay[ _Symbol, _, _ ] := ProgressIndicator[ Appearance -> "Percolate" ];

dynamicTextDisplay[ other_, _, _ ] := other;

dynamicTextDisplay // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*emptyDisplayQ*)

(* Whether formatted output shows nothing (e.g. only the blocks of a work group were left out): *)
emptyDisplayQ // beginDefinition;
emptyDisplayQ[ RawBoxes[ Cell[ TextData[ items_List ], ___ ] ] ] := MatchQ[ items, { $$whitespaceOnly... } ];
emptyDisplayQ[ RawBoxes[ Cell[ TextData[ item_String ], ___ ] ] ] := MatchQ[ item, $$whitespaceOnly ];
emptyDisplayQ[ _ ] := False;
emptyDisplayQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*dynamicProgressIndicatorQ*)
dynamicProgressIndicatorQ // beginDefinition;

(* Pending tool calls and streaming thoughts already show progress: the "ChatToolCallPending" and "StreamingThoughts"
   templates, or the cloud's opener with an active tool progress indicator: *)
dynamicProgressIndicatorQ[ content_String, formatted_ ] := TrueQ @ And[
    content =!= "",
    toolFreeQ[ $ChatHandlerData[ "ChatNotebookSettings", "ToolMethod" ], content ],
    FreeQ[ formatted, TagBox[ _, "ChatbookActiveToolProgress", ___ ] | TemplateBox[ _, "ChatToolCallPending"|"StreamingThoughts", ___ ] ]
];

dynamicProgressIndicatorQ[ _, _ ] := False;

dynamicProgressIndicatorQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeActiveOutputDingbat*)
makeActiveOutputDingbat // beginDefinition;

makeActiveOutputDingbat[ as: KeyValuePattern[ "LLMEvaluator" -> config_ ] ] := makeActiveOutputDingbat[ as, config ];
makeActiveOutputDingbat[ as_, KeyValuePattern[ "PersonaIcon" -> icon_ ] ] := makeActiveOutputDingbat[ as, icon ];
makeActiveOutputDingbat[ as_, KeyValuePattern[ "Icon" -> icon_ ] ] := makeActiveOutputDingbat[ as, icon ];

makeActiveOutputDingbat[ as_, KeyValuePattern[ "Active" -> icon_ ] ] :=
    Block[ { $noActiveProgress = True }, makeActiveOutputDingbat[ as, icon ] ];

makeActiveOutputDingbat[ as_, KeyValuePattern[ "Default" -> icon_ ] ] :=
    makeActiveOutputDingbat[ as, icon ];

makeActiveOutputDingbat[ as_, _Association|_Missing|_Failure|None ] :=
    makeActiveOutputDingbat[ as, chatbookIcon[ "AssistantIconActive", False ] ];

makeActiveOutputDingbat[ as_, icon_ ] :=
    If[ TrueQ @ $noActiveProgress,
        TemplateBox[ { toDingbatBoxes @ resizeDingbat @ icon }, "ChatOutputStopButtonWrapper" ],
        TemplateBox[ { toDingbatBoxes @ resizeDingbat @ icon }, "ChatOutputStopButtonProgressWrapper" ]
    ];

makeActiveOutputDingbat // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeOutputDingbat*)
makeOutputDingbat // beginDefinition;
makeOutputDingbat[ as: KeyValuePattern[ "LLMEvaluator" -> name_String ] ] := makeOutputDingbat[ as, name ];
makeOutputDingbat[ as: KeyValuePattern[ "LLMEvaluator" -> config_Association ] ] := makeOutputDingbat[ as, config ];
makeOutputDingbat[ as_Association ] := makeOutputDingbat[ as, as ];
makeOutputDingbat[ as_, name_String ] := makeOutputDingbat[ as, GetCachedPersonaData @ name ];
makeOutputDingbat[ as_, KeyValuePattern[ "PersonaIcon" -> icon_ ] ] := makeOutputDingbat[ as, icon ];
makeOutputDingbat[ as_, KeyValuePattern[ "Icon" -> icon_ ] ] := makeOutputDingbat[ as, icon ];
makeOutputDingbat[ as_, KeyValuePattern[ "Default" -> icon_ ] ] := makeOutputDingbat[ as, icon ];
makeOutputDingbat[ as_, _Association|_Missing|_Failure|None ] := chatbookIcon[ "AssistantIcon", False ];
makeOutputDingbat[ as_, icon_ ] := toDingbatBoxes @ resizeDingbat @ icon;
makeOutputDingbat // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*resizeDingbat*)
resizeDingbat // beginDefinition;

resizeDingbat[ icon_ ] /; $resizeDingbats := If[ $cloudNotebooks,
    cloudShrinkToFit[ icon, { Automatic, 19 } ]
    ,
    Pane[
        icon,
        ContentPadding  -> False,
        FrameMargins    -> 0,
        ImageSize       -> { Automatic, 19 },
        ImageSizeAction -> "ShrinkToFit",
        Alignment       -> { Center, Center }
    ]
];

resizeDingbat[ icon_ ] := icon;

resizeDingbat // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*toDingbatBoxes*)
toDingbatBoxes // beginDefinition;
toDingbatBoxes[ icon_ ] := toDingbatBoxes[ icon ] = toCompressedBoxes @ icon;
toDingbatBoxes // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*writeReformattedCell*)
writeReformattedCell // beginDefinition;

(* The groups get the times they took (see "Work Groups"), and tool calls and groups that were opened while the response
   streamed stay open: *)
writeReformattedCell[ settings_, container: KeyValuePattern[ "FullContent" -> string_ ], cell_CellObject ] :=
    Block[
        {
            $keepOpenToolCalls   = TrueQ @ Lookup[ container, "StaticToolCallWritten" ] || workGroupsMaybeOpenQ @ container,
            $workGroupOpenStates = workGroupOpenStates @ container,
            $workGroupDurations  = containerWorkDurations @ container
        },
        With[ { result = writeReformattedCell[ settings, string, cell ] },
            clearStreamingSymbols @ container;
            result
        ]
    ];

writeReformattedCell[ settings_, $$progressIndicator, cell_CellObject ] :=
    writeReformattedCell[ settings, None, cell ];

writeReformattedCell[ settings_, None, cell_CellObject ] :=
    With[ { taggingRules = Association @ CurrentValue[ cell, TaggingRules ] },
        $lastChatString    = None;
        $lastWorkDurations = None;
        If[ AssociationQ @ taggingRules[ "PageData" ],
            restoreLastPage[ settings, taggingRules, cell ],
            NotebookDelete @ cell
        ]
    ];

writeReformattedCell[ settings_, string0_String, cell_CellObject ] := Enclose[
    Block[ { $dynamicText = False },
        Module[ { string, tag, open, label, pageData, cellTags, uuid, new, info },

            string = ConfirmBy[ StringTrim @ string0, StringQ, "String" ];

            tag = ConfirmMatch[
                Replace[ CurrentValue[ cell, { TaggingRules, "MessageTag" } ], $Failed -> Inherited ],
                _String|Inherited,
                "Tag"
            ];

            open     = $lastOpen = cellOpenQ @ cell;
            label    = RawBoxes @ TemplateBox[ { }, "MinimizedChat" ];
            pageData = CurrentValue[ cell, { TaggingRules, "PageData" } ];
            cellTags = CurrentValue[ cell, CellTags ];
            uuid     = createUUID[ ];
            new      = reformatCell[ settings, string, tag, open, label, pageData, cellTags, uuid ];
            If[ TrueQ @ $keepOpenToolCalls, new = keepOpenToolCalls[ cell, new ] ];
            If[ ListQ @ $workGroupOpenStates, new = openWorkGroups[ new, $workGroupOpenStates ] ];

            $lastChatString    = string;
            $lastWorkDurations = Replace[ outputWorkDurations @ new, Inherited -> None ];
            $reformattedCell   = new;
            $lastChatOutput    = None;

            If[ $cloudNotebooks, Return[ ] ]; (* Cloud: $reformattedCell becoming a CellObject causes the output to rewrite; does not work on desktop *)

            info = addProcessingArguments[
                "WriteChatOutputCell",
                <|
                    "Result"         -> string,
                    "CellOpen"       -> open,
                    "ExpressionUUID" -> uuid
                |>
            ];

            If[ Lookup[ info, "Container", False, Function[ Null, MatchQ[ Unevaluated @ #, _Symbol ] && AssociationQ @ #, HoldFirst ] ],
                (* add a key to container, which signals the stream-of-thought dynamic cell that the chat is complete so the cell can rewrite itself *)
                Lookup[ info, "Container", Null,
                    Function[ Null, AssociateTo[ #, "FinishedCell" -> $reformattedCell ], HoldFirst ] ]
            ];

            setCurrentValue[ cell, Editable, True ];
            With[ { new = new, info = info },
                applyProcessingFunction[ settings, "WriteChatOutputCell", HoldComplete[ cell, new, info ] ]
            ];

            waitForLastChatOutput @ settings
        ]
    ],
    throwInternalFailure
];

writeReformattedCell[ settings_, other_, cell_CellObject ] :=
    NotebookWrite[
        cell,
        Cell[
            TextData @ {
                "An unexpected error occurred.\n\n",
                Cell @ BoxData @ ToBoxes @ catchAlways @ throwInternalFailure @
                    writeReformattedCell[ settings, other, cell ]
            },
            If[ TrueQ @ $SidebarChat, "NotebookAssistant`Sidebar`ChatOutput", "ChatOutput" ],
            GeneratedCell     -> True,
            CellAutoOverwrite -> True
        ],
        None,
        AutoScroll -> False
    ];

writeReformattedCell // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*keepOpenToolCalls*)

(* Tool calls that were opened while the response streamed (see writePendingToolCallAsStatic) stay open when the cell
   is rewritten. They're found by their "ID" tagging rule. This is only done if writePendingToolCallAsStatic wrote a
   tool call or a work group of an in-place output may have been opened ($keepOpenToolCalls, see
   workGroupsMaybeOpenQ), since the cell is read for it: *)
keepOpenToolCalls // beginDefinition;

keepOpenToolCalls[ cell_CellObject, new_Cell ] :=
    With[ { old = NotebookRead @ cell },
        keepOpenWorkGroups[ keepOpenToolCalls[ new, openToolCallIDs @ old ], old ]
    ];

keepOpenToolCalls[ new_Cell, { } ] :=
    new;

keepOpenToolCalls[ new_Cell, ids: { __String } ] :=
    ReplaceAll[
        new,
        Cell[ a___, "InlineToolCall", b___, TaggingRules -> rules: KeyValuePattern[ "ID" -> id_String ], c___ ] /;
            MemberQ[ ids, id ] :>
                Cell[ a, "InlineToolCall", b, TaggingRules -> <| rules, "Open" -> True |>, c ]
    ];

keepOpenToolCalls // endDefinition;


openToolCallIDs // beginDefinition;

(* The tool calls are in the inline cells of static parts, which Cells doesn't give, so the cell is read: *)
openToolCallIDs[ cell_ ] := Cases[
    cell,
    Cell[ ___, "InlineToolCall", ___, TaggingRules -> KeyValuePattern @ { "ID" -> id_String, "Open" -> True }, ___ ] :> id,
    Infinity
];

openToolCallIDs // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*keepOpenWorkGroups*)

(* Work groups of the `old` cell that were opened while the response streamed (see "Work Groups") stay open: *)
keepOpenWorkGroups // beginDefinition;

keepOpenWorkGroups[ new_Cell, old_ ] :=
    openWorkGroups[
        new,
        MatchQ[ Cell[ ___, TaggingRules -> KeyValuePattern[ "WorkGroupOpen" -> True ], ___ ] ] /@
            Cases[ old, Cell[ _, "ChatWorkGroup", ___ ], Infinity ]
    ];

keepOpenWorkGroups // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*openWorkGroups*)

(* Opens the work groups of `new` whose `open` state is True. The groups have no ids, so they're matched by their order,
   which is only known to be the same if the number of groups is (e.g. a retried tool call merges two runs into one
   group, see groupWorkTokens). Otherwise, the groups are left closed: *)
openWorkGroups // beginDefinition;

openWorkGroups[ new_Cell, open: { (True|False)... } ] :=
    With[ { positions = Position[ new, Cell[ _, "ChatWorkGroup", ___ ] ] },
        If[ Length @ positions === Length @ open,
            MapAt[ Append[ #, TaggingRules -> <| "WorkGroupOpen" -> True |> ] &, new, Pick[ positions, open ] ],
            new
        ]
    ];

openWorkGroups // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*waitForLastChatOutput*)
waitForLastChatOutput // beginDefinition;

waitForLastChatOutput[ settings_, timeout_: 1 ] :=
    If[ settings[ "HandlerFunctions", "ChatPost" ] =!= None,
        TimeConstrained[ While[ $lastChatOutput === None, Pause[ 0.05 ] ], timeout ];
        $lastChatOutput
    ];

waitForLastChatOutput // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*scrollOutputQ*)

(* Chat notebooks and the assistant window never follow the response as it streams, since it's written faster than
   it can be read. The sidebar still does, unless "TrackScrollingWhenPlaced" is False: *)
scrollOutputQ // beginDefinition;

scrollOutputQ[ settings_Association ] :=
    TrueQ @ Replace[ settings[ "TrackScrollingWhenPlaced" ],
                     $$unspecified :> True
            ];

scrollOutputQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*reformatCell*)
reformatCell // beginDefinition;

(* FIXME: why does this actually need UsingFrontEnd here? *)
reformatCell[ settings_, string_, tag_, open_, label_, pageData_, cellTags_, uuid_ ] := usingFrontEnd @ Enclose[
    Module[ { formatter, toolFormatter, content, rules, outer },

        formatter = Confirm[ getFormattingFunction @ settings, "GetFormattingFunction" ];
        toolFormatter = Confirm[ getToolFormatter @ settings, "GetToolFormatter" ];

        content = Block[ { $customToolFormatter = toolFormatter, $useStaticCodeBlockCache = True },
            ConfirmMatch[
                If[ TrueQ @ settings[ "AutoFormat" ],
                    conformToTextData @ formatter[ string, settings ],
                    TextData @ string
                ],
                TextData[ _String | _List ],
                "Content"
            ]
        ];

        rules = ConfirmBy[
            makeReformattedCellTaggingRules[ settings, string, tag, content, pageData ],
            AssociationQ,
            "TaggingRules"
        ];

        outer = Which[
            TrueQ @ $WorkspaceChat,
                BoxData @ TemplateBox[
                    { Cell[ #, Background -> None, Editable -> True, Selectable -> True ] },
                    "AssistantMessageBox"
                ] &,
            TrueQ @ $SidebarChat,
                BoxData @ TemplateBox[
                    { Cell[ #, Background -> None, Editable -> True, Selectable -> True ] },
                    "NotebookAssistant`Sidebar`AssistantMessageBox"
                ] &,
            True,
                # &
        ];

        Cell[
            outer @ content,
            If[ TrueQ @ $AutomaticAssistance,
                Switch[ tag,
                        "[ERROR]"  , "AssistantOutputError",
                        "[WARNING]", "AssistantOutputWarning",
                        _          , "AssistantOutput"
                ],
                If[ TrueQ @ $SidebarChat, "NotebookAssistant`Sidebar`ChatOutput", "ChatOutput" ]
            ],
            GeneratedCell     -> True,
            CellAutoOverwrite -> True,
            If[ $cloudNotebooks, Sequence @@ { }, CellTags -> Flatten @ { uuid, cellTags } ],
            TaggingRules      -> rules,
            If[ TrueQ @ open,
                Sequence @@ { },
                Sequence @@ Flatten @ {
                    $closedChatCellOptions,
                    Initialization :> attachMinimizedIcon[ EvaluationCell[ ], label ]
                }
            ]
        ]
    ],
    throwInternalFailure
];

reformatCell // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*conformToTextData*)
conformToTextData // beginDefinition;
conformToTextData[ text_TextData ] := text;
conformToTextData[ text_List ] := TextData @ Flatten @ Map[ conformToTextData0, Flatten @ { text } ];
conformToTextData[ expr_ ] := conformToTextData @ { expr };
conformToTextData // endDefinition;


conformToTextData0 // beginDefinition;
conformToTextData0[ text_String ] := text;
conformToTextData0[ (Cell|TextData)[ text_ ] ] := conformToTextData0 @ text;
conformToTextData0[ Cell[ text_, "ChatOutput" | "NotebookAssistant`Sidebar`ChatOutput" ] ] := conformToTextData0 @ text;
conformToTextData0[ text: $$textData ] := text;
conformToTextData0[ boxes_BoxData ] := Cell @ boxes;
conformToTextData0[ expr_ ] := With[ { b = ToBoxes @ expr }, conformToTextData0 @ b /; MatchQ[ b, $$textData ] ];
conformToTextData0[ expr_ ] := Cell @ BoxData @ ToBoxes @ expr;
conformToTextData0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*conformToExpression*)
conformToExpression // beginDefinition;
conformToExpression[ expr_ ] := RawBoxes @ Cell @ conformToTextData @ expr;
conformToExpression // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*attachMinimizedIcon*)
attachMinimizedIcon // beginDefinition;

attachMinimizedIcon[ chatCell_CellObject, label_ ] :=
    Module[ { prev, cell },
        prev = PreviousCell @ chatCell;
        setCurrentValue[ chatCell, Initialization, Inherited ];
        cell = makeMinimizedIconCell[ label, chatCell ];
        NotebookDelete @ Cells[ prev, AttachedCell -> True, CellStyle -> "MinimizedChatIcon" ];
        With[ { prev = prev, cell = cell },
            FE`Evaluate @ FEPrivate`AddCellTrayWidget[ prev, "MinimizedChatIcon" -> <| "Content" -> cell |> ]
        ]
    ];

attachMinimizedIcon // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeMinimizedIconCell*)
makeMinimizedIconCell // beginDefinition;

makeMinimizedIconCell[ label_, chatCell_CellObject ] := Cell[
    BoxData @ MakeBoxes @ Button[
        MouseAppearance[ label, "LinkHand" ],
        With[ { attached = EvaluationCell[ ] }, NotebookDelete @ attached; openChatCell @ chatCell ],
        Appearance -> None
    ],
    "MinimizedChatIcon"
];

makeMinimizedIconCell // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeReformattedCellTaggingRules*)
makeReformattedCellTaggingRules // beginDefinition;

makeReformattedCellTaggingRules[
    settings_,
    string_,
    tag: _String|Inherited,
    content_,
    KeyValuePattern @ { "Pages" -> pages_Association, "PageCount" -> count_Integer, "CurrentPage" -> page_Integer }
] :=
    With[ { p = count + 1, chatData = makeCompactChatData[ string, tag, settings ] },
    DeleteCases[ <|
            "CellToStringData" -> string,
            "MessageTag"       -> tag,
            "ChatData"         -> chatData,
            "HasChatData"      -> hasChatData @ chatData,
            "PromptCacheID"    -> promptCacheID @ settings,
            "WorkDurations"    -> outputWorkDurations @ content,
            "PageData"         -> If[ $cloudNotebooks, Inherited, <|
                "Pages"      -> Append[ pages, p -> makeMinimalPageData[ content, settings ] ],
                "PageCount"  -> p,
                "CurrentPage"-> p
            |> ]
        |>,
        Inherited
    ]
];

makeReformattedCellTaggingRules[ settings_, string_, tag: _String|Inherited, content_, pageData_ ] :=
    With[ { chatData = makeCompactChatData[ string, tag, settings ] },
        DeleteCases[
            <|
                "CellToStringData" -> string,
                "MessageTag"       -> tag,
                "ChatData"         -> chatData,
                "HasChatData"      -> hasChatData @ chatData,
                "PromptCacheID"    -> promptCacheID @ settings,
                "WorkDurations"    -> outputWorkDurations @ content
            |>,
            Inherited
        ]
    ];

makeReformattedCellTaggingRules // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*outputWorkDurations*)

(* The time that each work group in the output took (see Formatting/WorkGroups.wl), which a saved chat keeps (see
   addWorkDurations in ChatMessages.wl). An output that's finished in place has its groups in the cell (`content` is
   empty), and they took $workGroupDurations. Nothing is kept when no time is known: *)
outputWorkDurations // beginDefinition;

outputWorkDurations[ content_ ] :=
    Replace[
        Replace[ workGroupDurations @ content, { } :> $workGroupDurations ],
        Except[ { ___, _? NumberQ, ___ } ] -> Inherited
    ];

outputWorkDurations // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*hasChatData*)
hasChatData // beginDefinition;
(* A small flag that lets UI code check for "ChatData" without transferring it from the front end. chatDataQ trusts
   it, so code that removes "ChatData" from a cell must also remove this flag: *)
hasChatData[ _String ] := True;
hasChatData[ _ ] := Inherited;
hasChatData // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeCompactChatData*)
makeCompactChatData // beginDefinition;

makeCompactChatData[ message_, tag_, as_ ] /; $cloudNotebooks := Inherited;

makeCompactChatData[
    message_,
    tag_,
    as: KeyValuePattern[ "Data" -> data: KeyValuePattern[ "Messages" -> messages_List ] ]
] :=
    BaseEncode @ BinarySerialize[
        DeleteCases[
            Association[
                toSmallSettings @ as,
                "MessageTag" -> tag,
                "Data" -> Association[
                    data,
                    "Messages" -> revertMultimodalContent @ Append[
                        dropReplayedTurnMessages @ messages,
                        <| "Role" -> "Assistant", "Content" -> message |>
                    ]
                ]
            ],
            Inherited
        ],
        PerformanceGoal -> "Size"
    ];

(* For asynchronous requests, sendChat writes "Data" to the output cell after submitting the request, so a chat that is
   stopped in between has no data yet, and the final cell is written without it (#1709): *)
makeCompactChatData[ message_, tag_, as_Association ] /; ! KeyExistsQ[ as, "Data" ] :=
    Inherited;

makeCompactChatData // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeMinimalPageData*)
makeMinimalPageData // beginDefinition;

makeMinimalPageData[ content_, settings_Association ] /; $cloudNotebooks := Inherited;

makeMinimalPageData[ content_, settings_Association ] :=
BaseEncode @ BinarySerialize[
    <|
        "Response"     -> content,
        "LLMEvaluator" -> Lookup[ settings, "LLMEvaluator" ],
        "Messages"     -> Lookup[
            settings, "Data", Missing[ "NoData" ],
            If[ ! AssociationQ[ # ],
                Missing[ "UnexpectedData" ]
                ,
                Lookup[
                    #, "Messages", Missing[ "NoMessages" ],
                    If[ ! MatchQ[ #, { ___Association } ],
                        Missing[ "UnexpectedMessages" ]
                        , (* remove any surrounding non-user prompts and response messages, and the images *)
                        revertMultimodalContent @
                        If[ MatchQ[ Last @ #, KeyValuePattern[ { "Role" -> Except[ "User" ] } ] ], Most, Identity ] @
                            If[ MatchQ[ First @ #, KeyValuePattern[ { "Role" -> Except[ "User" ] } ] ], Rest, Identity ] @
                                #
                    ]&
                ]
            ]&
        ]
    |>,
    PerformanceGoal -> "Size"
];

makeMinimalPageData // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*toSmallSettings*)
toSmallSettings // beginDefinition;
toSmallSettings[ as_Association ] := toSmallSettings0 @ KeyDrop[ as, { "OpenAIKey", "Tokenizer" } ] /. $exprToNameRules;
toSmallSettings // endDefinition;

toSmallSettings0 // beginDefinition;

toSmallSettings0[ as: KeyValuePattern[ "Model" -> model: KeyValuePattern[ "Icon" -> _ ] ] ] :=
    toSmallSettings0 @ <| as, "Model" -> KeyTake[ model, { "Service", "Name" } ] |>;

toSmallSettings0[ as_Association ] :=
    toSmallSettings0[ as, as[ "LLMEvaluator" ] ];

toSmallSettings0[ as_, KeyValuePattern[ "LLMEvaluatorName" -> name_String ] ] :=
    If[ AssociationQ @ GetCachedPersonaData @ name,
        Append[ as, "LLMEvaluator" -> name ],
        as
    ];

toSmallSettings0[ as_, _ ] :=
    as;

toSmallSettings0 // endDefinition;


$exprToNameRules := AssociationMap[ Reverse, $AvailableTools ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*restoreLastPage*)
restoreLastPage // beginDefinition;

restoreLastPage[ settings_, rules_Association, cellObject_CellObject ] := Enclose[
    Module[ { pageData, b64, bytes, content, uuid, cell },

        pageData = ConfirmBy[ rules[ "PageData" ], AssociationQ, "PageData" ];
        b64      = ConfirmBy[ pageData[ "Pages", pageData[ "CurrentPage" ] ], StringQ, "Base64" ];
        bytes    = ConfirmBy[ ByteArray @ b64, ByteArrayQ, "ByteArray" ];
        content  = ConfirmMatch[ BinaryDeserialize @ bytes, _TextData | _Association, "TextData" ];
        uuid     = createUUID[ ];

        cell = Cell[
            If[ AssociationQ @ content, Lookup[ content, "Response" ], content ],
            If[ $SidebarChat, "NotebookAssistant`Sidebar`ChatOutput", "ChatOutput" ],
            GeneratedCell     -> True,
            CellAutoOverwrite -> True,
            TaggingRules      -> rules,
            ExpressionUUID    -> uuid  (* FIXME: this doesn't guarantee a CellObject with the intended UUID!!! *)
        ];

        WithCleanup[
            NotebookWrite[
                cellObject,
                $reformattedCell = cell,
                None,
                AutoScroll -> False
            ],
            attachChatOutputMenu[ $lastChatOutput = CellObject @ uuid ]
        ]
    ],
    throwInternalFailure[ restoreLastPage[ settings, rules, cellObject ], ## ] &
];

restoreLastPage // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*attachChatOutputMenu*)
attachChatOutputMenu // beginDefinition;

attachChatOutputMenu[ cell_CellObject ] /; $cloudNotebooks || $WorkspaceChat || $SidebarChat := Null;

attachChatOutputMenu[ cell_CellObject ] := (
    $lastChatOutput = cell;
    Quiet[
        Lookup[ Options[ cell, Initialization ] /. HoldPattern @ EvaluationCell[ ] -> cell, Initialization ],
        Lookup::invrl
    ]
);

attachChatOutputMenu[ _ ] := Null

attachChatOutputMenu // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*throwFailureToChatOutput*)
throwFailureToChatOutput // beginDefinition;

throwFailureToChatOutput[ failure_ ] :=
    throwFailureToChatOutput[ $lastTask, $lastCellObject, failure ];

throwFailureToChatOutput[ task_, cell_CellObject, failure_ ] := (
    Quiet @ TaskRemove @ task;
    If[ StringQ @ CurrentValue[ cell, ExpressionUUID ],
        throwTop @ writeErrorCell[ cell, failure ],
        throwTop @ failure
    ]
);

throwFailureToChatOutput[ task_, _, failure_Failure ] := (
    Quiet @ TaskRemove @ task;
    throwTop @ failure
);

throwFailureToChatOutput // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*writeErrorCell*)
writeErrorCell // beginDefinition;
writeErrorCell[ cell_CellObject, as_ ] := NotebookWrite[ cell, errorCell @ as ];
writeErrorCell // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*errorCell*)
errorCell // beginDefinition;

errorCell[ as_ ] /; ! FreeQ[ as, $$usageLimitCode ] :=
    Cell[
        BoxData @ ToBoxes @
            If[ ! FreeQ[ as, "credits-per-month-limit-exceeded" ],
                errorMessageBox[ "UsageAt100" ],
                errorMessageBox[ "UsageBlocked" ]
            ],
        "Text",
        CellAutoOverwrite -> True,
        CellTrayWidgets   -> <| "ChatFeedback" -> <| "Visible" -> False |> |>,
        CodeAssistOptions -> { "AutoDetectHyperlinks" -> True },
        GeneratedCell     -> True,
        Initialization    -> None
    ];

errorCell[ as_ ] := Enclose[
    Module[ { text },
        text = ConfirmMatch[ errorText @ as, _String|$$textDataList, "ErrorText" ];
        Cell[
            BoxData @ toErrorBoxes[ text, errorAction @ as ],
            "Text",
            CellAutoOverwrite -> True,
            CellTrayWidgets   -> <| "ChatFeedback" -> <| "Visible" -> False |> |>,
            CodeAssistOptions -> { "AutoDetectHyperlinks" -> True },
            GeneratedCell     -> True,
            Initialization    -> None
        ]
    ],
    throwInternalFailure
];

errorCell // endDefinition;


$$usageLimitCode = Alternatives[
    "request-per-minute-limit-exceeded",
    "credits-per-minute-limit-exceeded",
    "request-per-hour-limit-exceeded",
    "credits-per-hour-limit-exceeded",
    "request-per-month-limit-exceeded",
    "credits-per-month-limit-exceeded"
];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*toErrorBoxes*)
toErrorBoxes // beginDefinition;

toErrorBoxes[ text_, None ] := toErrorBoxes @ text;

(* The message text is a button that opens the preferences page with the setting that caused the error: *)
toErrorBoxes[ text_String, action_String ] := Enclose[
    Module[ { label, box },
        label = Row @ { RawBoxes @ $errorIconBox, errorActionButton[ text, action ] };
        box = ConfirmMatch[
            errorMessageBox[ label, Appearance -> "Fatal", ImageSize -> { Scaled[ 1 ], Automatic } ],
            _Framed,
            "Box"
        ];
        ToBoxes @ box
    ],
    throwInternalFailure
];

toErrorBoxes[ text_String ] := Enclose[
    Module[ { label, box },
        label = Row @ { RawBoxes @ $errorIconBox, text };
        box = ConfirmMatch[
            errorMessageBox[ label, Appearance -> "Fatal", ImageSize -> { Scaled[ 1 ], Automatic } ],
            _Framed,
            "Box"
        ];
        ToBoxes @ box
    ],
    throwInternalFailure
];

toErrorBoxes[ text: $$textDataList ] := Enclose[
    Module[ { label, box },
        label = RawBoxes @ Cell[
            TextData @ Flatten @ { $errorIconBox, text },
            Background           -> None,
            ShowStringCharacters -> False
        ];
        box = ConfirmMatch[
            errorMessageBox[ label, Appearance -> "Fatal", ImageSize -> { Scaled[ 1 ], Automatic } ],
            _Framed,
            "Box"
        ];
        ToBoxes @ box
    ],
    throwInternalFailure
];

toErrorBoxes // endDefinition;


$errorIconBox = StyleBox[ "\[WarningSign] ", FontColor -> Darker @ Red, FontSize -> 1.5 * Inherited ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*errorAction*)
(* The action of an error cell, if the failure has one (see llmRequestsBlockedFailure): *)
errorAction // beginDefinition;
errorAction[ Failure[ _, KeyValuePattern[ "Action" -> action_String ] ] ] := action;
errorAction[ _ ] := None;
errorAction // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*errorActionButton*)
(* The error cell can be saved and opened in a later session, so the button function loads Chatbook if it needs it: *)
errorActionButton // beginDefinition;

errorActionButton[ text_String, "ExternalLLMConnectivityDisabled" ] := errorActionButton0[
    text,
    Needs[ "Wolfram`Chatbook`" -> None ];
    Symbol[ "Wolfram`Chatbook`ChatbookAction" ][ "OpenPreferences", "Services", "AllowAI" ]
];

errorActionButton[ text_String, "InternetDisabled" ] := errorActionButton0[
    text,
    NotebookTools`OpenPreferencesDialog[ "InternetConnectivity", "AllowDownloads" ]
];

errorActionButton[ text_String, _String ] := text;

errorActionButton // endDefinition;


errorActionButton0 // beginDefinition;
errorActionButton0 // Attributes = { HoldRest };

errorActionButton0[ text_String, action_ ] := Button[
    Mouseover[ text, Style[ text, Underlined ] ],
    action,
    Appearance -> "Suppressed",
    ImageSize  -> Automatic,
    Method     -> "Queued"
];

errorActionButton0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*errorText*)
errorText // ClearAll;

errorText[ KeyValuePattern[ "Error" -> "ServerResponseEmpty" ] ] :=
    Chatbook::ServerResponseEmpty;

errorText[ KeyValuePattern[ "BodyJSON" -> json_ ] ] :=
    With[ { text = errorText0 @ json },
        text /; StringQ @ text || MatchQ[ text, $$textDataList ]
    ];

errorText[ KeyValuePattern[
    "BodyJSON" -> KeyValuePattern[ "Error"|"error" -> KeyValuePattern[ "Message"|"message" -> text_String ] ]
] ] := serverMessageTextData @ text;

errorText[ str_String ] := str;
errorText[ failure_Failure ] := ToString @ failure[ "Message" ];
errorText[ ___ ] := "An unexpected error occurred.";


(* Overrides for server messages can be defined here: *)
errorText0 // ClearAll;

errorText0[ KeyValuePattern[ "Error"|"error"|"GeneralResponseEntity" -> error_Association ] ] :=
    errorText0 @ error;

errorText0[ as: KeyValuePattern @ { "Code"|"code" -> code_, "Message"|"message" -> message_ } ] :=
    errorText0[ as, code, message ];

errorText0[ as: KeyValuePattern @ { "Message"|"message" -> message_ } ] :=
    errorText0[ as, None, message ];

errorText0[ as_, "model_not_found", message_String ] :=
    Module[ { link, help },
        If[ StringContainsQ[ message, "https://"|"http://" ],
            serverMessageTextData @ message,
            link = textLink[ "here", "https://platform.openai.com/docs/models/overview" ];
            help = { " Click ", link, " for information about available models." };
            Flatten @ {
                StringReplace[
                    StringTrim[ message, "." ] <> ".",
                    "`" ~~ model: Except[ "`" ].. ~~ "`" :> "\""<>model<>"\""
                ],
                help
            }
        ]
    ];

errorText0[ as_, "context_length_exceeded", message_String ] :=
    StringReplace[
        message,
        "Please reduce the length of the messages." ->
            "Try using chat delimiters in order to reduce the total size of conversations."
    ];

errorText0[ as_, code_, message_String ] :=
    serverMessageTextData @ message;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*serverMessageTextData*)
serverMessageTextData // beginDefinition;

serverMessageTextData[ text_String ] := Flatten @ {
    Chatbook::ServerMessageHeader,
    StyleBox[ #, FontOpacity -> 0.75, FontSlant -> Italic ] & /@ Flatten[ { reformatTextData @ StringTrim @ text } ]
};

serverMessageTextData[ textData: _String | $$textDataList ] := Flatten @ {
    Chatbook::ServerMessageHeader,
    StyleBox[ #, FontOpacity -> 0.75, FontSlant -> Italic ] & /@ Flatten @ { textData }
};

serverMessageTextData // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*textLink*)
textLink // beginDefinition;

textLink[ url_String ] := textLink[ url, url ];

textLink[ label_, url_String ] := ButtonBox[
    label,
    BaseStyle  -> "Hyperlink",
    ButtonData -> { URL @ url, None },
    ButtonNote -> url
];

textLink // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Footer*)
addToMXInitialization[
    $autoSettingKeyPriority;
    $llmAutoCorrectRules;
    $llmAutoCorrectRulesNoMoonshot;
];

(* :!CodeAnalysis::EndBlock:: *)

End[ ];
EndPackage[ ];
