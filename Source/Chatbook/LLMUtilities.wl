(* ::Section::Closed:: *)
(*Package Header*)
BeginPackage[ "Wolfram`Chatbook`LLMUtilities`" ];
Begin[ "`Private`" ];

Needs[ "Wolfram`Chatbook`"          ];
Needs[ "Wolfram`Chatbook`Common`"   ];
Needs[ "Wolfram`Chatbook`Personas`" ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Configuration*)
$llmSynthesizeAuthentication := If[ TrueQ @ $llmKit && StringQ @ $llmKitService, "LLMKit", Automatic ];

$defaultLLMSynthesizeEvaluator :=
    If[ TrueQ @ $llmKit && StringQ @ $llmKitService,
        <| "Model" -> <| "Service" -> $llmKitService, "Name" -> "gpt-5.4-nano" |> |>,
        <| "Model" -> <| "Service" -> "OpenAI", "Name" -> "gpt-5.4-nano" |> |>
    ];

$defaultConfigPersona = "WolframAIAssistant";

(* True while submitting requests whose handlers can run in the middle of other evaluations (see
   generateChatTitleInBackground), so that errors in handling their responses don't affect the current chat: *)
$backgroundHandlers = False;

$defaultConfigSettings = <|
    "LLMEvaluator"        -> $defaultConfigPersona,
    "ExcludedBasePrompts" -> {
        "Notebooks",
        "NotebooksPreamble",
        "CodeFolding",
        "ToolCallLabels",
        "WolframLanguageEvaluatorToolCode"
    },
    "ToolPrePrompt"       -> "",
    "ToolListingPrompt"   -> "",
    "ToolPostPrompt"      -> ""
|>;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*LLM Utilities*)
$$llmPromptString   = $$string   | KeyValuePattern @ { "Type" -> "Text" , "Data" -> $$string   };
$$llmPromptGraphics = $$graphics | KeyValuePattern @ { "Type" -> "Image", "Data" -> $$graphics };
$$llmPromptItem     = $$llmPromptString | $$llmPromptGraphics;
$$llmPrompt         = $$llmPromptItem | { $$llmPromptItem.. };

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*llmChat*)
llmChat // beginDefinition;

llmChat[ messages: $$chatMessages ] :=
    llmChat[ messages, <| |> ];

llmChat[ messages: $$chatMessages, evaluator0_Association ] :=
    Enclose @ Module[ { evaluator, stop, config, auth, response },

        evaluator = ConfirmBy[ resolveLLMConfiguration @ evaluator0, AssociationQ, "Evaluator" ];
        stop = Select[ Flatten @ { evaluator[ "StopTokens" ] }, StringQ ];

        config = ConfirmMatch[
            LLMConfiguration @ dropModelUnsupportedParameters[ Automatic, evaluator ],
            HoldPattern @ LLMConfiguration[ _Association? AssociationQ, ___ ],
            "Config"
        ];

        auth = Lookup[ evaluator, "Authentication", $llmSynthesizeAuthentication ];

        If[ auth === "LLMKit", llmKitCheck[ ] ];

        response = sendLLMRequest[ auth, LLMServices`Chat[ messages, config, Authentication -> auth ] ];

        If[ FailureQ @ response, throwFailureToChatOutput @ response ];

        stopTokenTrim[ response, stop ]
    ];

llmChat // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*llmSynthesize*)
llmSynthesize // beginDefinition;

(* By default, llmSynthesize waits indefinitely, retries invalid responses up to three times, and writes failures to the
   chat output. Callers can instead limit the total time spent waiting for a response (measured from when the first
   request is submitted) and the number of attempts, and use "ReturnFailures" -> True to handle failures themselves. *)
llmSynthesize // Options = {
    TimeConstraint   -> Infinity,
    "MaxAttempts"    -> 4,
    "ReturnFailures" -> False
};

llmSynthesize[ prompt: $$llmPrompt ] :=
    llmSynthesize[ prompt, <| |> ];

llmSynthesize[ prompt: $$llmPrompt, evaluator_Association, opts: OptionsPattern[ ] ] := Enclose[
    Module[ { policy, expected },

        policy = <|
            "TimeConstraint" -> ConfirmMatch[ OptionValue[ TimeConstraint ], $$size, "TimeConstraint" ],
            "MaxAttempts"    -> ConfirmMatch[ OptionValue[ "MaxAttempts" ], _Integer? Positive, "MaxAttempts" ],
            "ReturnFailures" -> TrueQ @ OptionValue[ "ReturnFailures" ],
            "Deadline"       -> None
        |>;

        expected = If[ MatchQ[ Flatten @ { evaluator[ "StopTokens" ] }, { __String } ],
                       _String,
                       Except[ "", _String ]
                   ];

        ConfirmMatch[
            Catch[ llmSynthesize0[ prompt, evaluator, 1, policy ], $llmSynthesizeFailureTag ],
            If[ policy[ "ReturnFailures" ], expected | _Failure, expected ],
            "Result"
        ]
    ],
    throwInternalFailure
];

llmSynthesize // endDefinition;


llmSynthesize0 // beginDefinition;

llmSynthesize0[ prompt: $$llmPrompt, evaluator_Association, attempt_, policy_Association ] := Enclose[
    Module[ { result, callback, task, deadline, pause },
        result = $Failed;
        callback = Function[ result = # ];

        (* A wait with a time limit ends as soon as the chat is stopped (see taskWaitYield), so don't submit a request
           that would only be removed again (e.g. the documentation search filter, or a retry): *)
        If[ policy[ "TimeConstraint" ] < Infinity && chatStopRequestedQ[ ],
            llmSynthesizeFailure[ policy, makeTimedOutFailure @ policy[ "TimeConstraint" ] ]
        ];

        task = llmSynthesizeSubmit[ prompt, evaluator, callback ];
        If[ FailureQ @ task, llmSynthesizeFailure[ policy, task ] ];

        (* The deadline is set when the first request is submitted and applies to all attempts: *)
        deadline = Replace[ policy[ "Deadline" ], None :> AbsoluteTime[ ] + policy[ "TimeConstraint" ] ];
        taskWaitYield[
            ConfirmMatch[ task, _TaskObject, "Task" ],
            TimeConstraint -> Max[ deadline - AbsoluteTime[ ], 0 ]
        ];

        (* If the deadline passed (or the chat was stopped) before the callback was called, taskWaitYield has already
           removed the task. Don't compare AbsoluteTime[ ] to the deadline here, since the system clock can be set back
           while waiting: *)
        If[ result === $Failed && deadline < Infinity,
            llmSynthesizeFailure[ policy, makeTimedOutFailure @ policy[ "TimeConstraint" ] ]
        ];

        If[ MatchQ[ result, Failure[ "InvalidResponse", _ ] ]
            ,
            pause = Exp @ attempt / E;
            If[ attempt >= policy[ "MaxAttempts" ] || AbsoluteTime[ ] + pause >= deadline,
                llmSynthesizeFailure[ policy, result ]
            ];
            Pause @ pause;
            llmSynthesize0[ prompt, evaluator, attempt + 1, <| policy, "Deadline" -> deadline |> ]
            ,
            result
        ]
    ],
    throwInternalFailure
];

llmSynthesize0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*llmSynthesizeFailure*)
llmSynthesizeFailure // beginDefinition;

llmSynthesizeFailure[ KeyValuePattern[ "ReturnFailures" -> True ], failure_Failure ] :=
    Throw[ failure, $llmSynthesizeFailureTag ];

llmSynthesizeFailure[ _Association, failure_ ] :=
    throwFailureToChatOutput @ failure;

llmSynthesizeFailure // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*llmSynthesizeCacheKey*)
(* Identifies the request that llmSynthesize[ prompt, evaluator ] would send, so callers can reuse responses: *)
llmSynthesizeCacheKey // beginDefinition;

llmSynthesizeCacheKey[ prompt: $$llmPrompt, evaluator0_Association ] := Enclose[
    Module[ { evaluator, auth },
        evaluator = ConfirmBy[ resolveLLMConfiguration @ evaluator0, AssociationQ, "Evaluator" ];
        auth      = Lookup[ evaluator, "Authentication", $llmSynthesizeAuthentication ];
        Hash @ { prompt, evaluator, auth, If[ auth === "LLMKit", $CloudUserID, None ] }
    ],
    throwInternalFailure
];

llmSynthesizeCacheKey // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*llmSynthesizeSubmit*)
llmSynthesizeSubmit // beginDefinition;

llmSynthesizeSubmit[ prompt: $$llmPrompt, callback_ ] :=
    llmSynthesizeSubmit[ prompt, <| |>, callback ];

llmSynthesizeSubmit[ prompt0: $$llmPrompt, evaluator0_Association, callback_ ] := Enclose[
    Module[ { evaluator, prompt, messages, config, chunks, stop, allowEmpty, extract, handlers, keys, auth },

        evaluator  = ConfirmBy[ resolveLLMConfiguration @ evaluator0, AssociationQ, "Evaluator" ];
        prompt     = ConfirmMatch[ truncatePrompt[ prompt0, evaluator ], $$llmPrompt, "Prompt" ];
        messages   = { <| "Role" -> "User", "Content" -> prompt |> };
        config     = LLMConfiguration @ dropModelUnsupportedParameters[ Automatic, evaluator ];
        chunks     = Internal`Bag[ ];
        stop       = Select[ Flatten @ { evaluator[ "StopTokens" ] }, StringQ ];
        allowEmpty = Length @ stop > 0;
        extract    = If[ TrueQ @ $backgroundHandlers, extractBodyChunksInBackground, extractBodyChunks ];

        handlers = <|
            "BodyChunkReceived" -> Function[
                Internal`StuffBag[ chunks, # ]
            ],
            "TaskFinished" -> Function[
                Module[ { data, strings },
                    data = Internal`BagPart[ chunks, All ];
                    $lastSynthesizeSubmitLog = data;
                    strings = extract @ data;
                    Which[
                        MatchQ[ strings, { __String } ] || (allowEmpty && strings === { }),
                            With[ { s = stopTokenTrim[ strings, stop ] }, callback[ s, #1 ] ],
                        FailureQ @ strings,
                            callback[ strings, #1 ],
                        True,
                            callback[ makeInvalidResponseFailure @ data, #1 ]
                    ]
                ]
            ]
        |>;

        keys = { "BodyChunk", "BodyChunkProcessed", "StatusCode", "EventName" };

        auth = Lookup[ evaluator, "Authentication", $llmSynthesizeAuthentication ];

        If[ auth === "LLMKit", llmKitCheck[ ] ];

        sendLLMRequest[
            auth,
            setServiceCaller @ LLMServices`ChatSubmit[
                messages,
                config,
                Authentication       -> auth,
                HandlerFunctions     -> handlers,
                HandlerFunctionsKeys -> keys,
                "TestConnection"     -> False
            ]
        ]
    ],
    throwInternalFailure
];

llmSynthesizeSubmit // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*stopTokenTrim*)
(* For models that do not support stop tokens, we manually trim the content to emulate stop token behavior *)
stopTokenTrim // beginDefinition;

stopTokenTrim[ content_String, { } ] := content;

stopTokenTrim[ content_String, stop: { __String } ] :=
    StringDelete[ content, stop ~~ ___ ~~ EndOfString ];

stopTokenTrim[ content: { ___String }, stop_ ] :=
    stopTokenTrim[ StringJoin @ content, stop ];

stopTokenTrim[ as: KeyValuePattern[ "Content" -> content_ ], stop_ ] :=
    <| as, "Content" -> stopTokenTrim[ content, stop ] |>;

stopTokenTrim // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*resolveLLMConfiguration*)
resolveLLMConfiguration // beginDefinition;

resolveLLMConfiguration[ evaluator_Association ] := Enclose[
    Module[ { config },
        config = KeyMap[ ToString, evaluator /. { Verbatim[ Verbatim ][ value_ ] :> value, Automatic -> Inherited } ];
        If[ $chatState && Lookup[ config, "Authentication", "LLMKit" ] =!= "LLMKit", $llmKit = False ];
        ConfirmBy[
            mergeChatSettings @ { $defaultLLMSynthesizeEvaluator, config },
            AssociationQ,
            "Result"
        ]
    ],
    throwInternalFailure
];

resolveLLMConfiguration // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeInvalidResponseFailure*)
makeInvalidResponseFailure // beginDefinition;

makeInvalidResponseFailure[ data_List ] /; MemberQ[ data, KeyValuePattern[ "StatusCode" -> 504 ] ] := Failure[
    "InvalidResponse",
    <|
        "MessageTemplate"   -> "The server is currently unavailable (504 Gateway Time-out). Please try again later.",
        "MessageParameters" -> { },
        "Data"              -> data
    |>
];

makeInvalidResponseFailure[ data_List ] := Failure[
    "InvalidResponse",
    <|
        "MessageTemplate"   -> "The server returned an invalid response. Please try again later.",
        "MessageParameters" -> { },
        "Data"              -> data
    |>
];

makeInvalidResponseFailure // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeTimedOutFailure*)
makeTimedOutFailure // beginDefinition;

makeTimedOutFailure[ timeConstraint_ ] := Failure[
    "TimedOut",
    <|
        "MessageTemplate"   -> "The server did not respond within `1` seconds. Please try again later.",
        "MessageParameters" -> { timeConstraint }
    |>
];

makeTimedOutFailure // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*truncatePrompt*)
truncatePrompt // beginDefinition;

truncatePrompt[ string_String, evaluator_ ] :=
    stringTrimMiddle[ string, modelContextStringLimit @ evaluator ];

truncatePrompt[ { strings___String }, evaluator_ ] :=
    truncatePrompt[ StringJoin @ strings, evaluator ];

truncatePrompt[ prompts: { ($$string|$$graphics).. }, evaluator_ ] := Enclose[
    Module[ { stringCount, images, imageCount, budget, imageBudget, resized, imageTokens, stringBudget },

        stringCount = Count[ prompts, _String ];
        images = Cases[ prompts, $$graphics ];
        imageCount = Length @ images;
        budget = ConfirmBy[ modelContextStringLimit @ evaluator, IntegerQ, "Budget" ];
        imageBudget = Max[ 512, 2^(13 - imageCount) ];
        resized = Replace[ prompts, i: $$graphics :> resizePromptImage[ i, imageBudget ], { 1 } ];
        imageTokens = Total @ Cases[ resized, i: $$graphics :> imageTokenCount @ i ];

        stringBudget = ConfirmMatch[
            Floor[ (budget - imageTokens) / stringCount ],
            _Integer? Positive,
            "StringBudget"
        ];

        ConfirmMatch[
            Replace[ resized, s_String :> stringTrimMiddle[ s, stringBudget ], { 1 } ],
            { (_String|_Image).. },
            "Result"
        ]
    ],
    throwInternalFailure
];

truncatePrompt[ prompts: { ___, _Association, ___ }, evaluator_ ] :=
    truncatePrompt[ Replace[ prompts, as_Association :> as[ "Data" ], { 1 } ], evaluator ];

truncatePrompt // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*resizePromptImage*)
resizePromptImage // beginDefinition;

resizePromptImage[ image_ ] := resizePromptImage[ image, 4096 ];

resizePromptImage[ image: $$image, max_Integer ] := Enclose[
    Module[ { dims, size },
        dims = ConfirmMatch[ ImageDimensions @ image, { _Integer, _Integer }, "Dimensions" ];
        size = ConfirmBy[ Max[ dims, max ], IntegerQ, "Max" ];
        If[ size > max, ImageResize[ image, { UpTo[ max ], UpTo[ max ] } ], image ]
    ],
    throwInternalFailure
];

resizePromptImage[ gfx: $$graphics, max_Integer ] :=
    resizePromptImage[ resizeMultimodalImage @ gfx, max ];

resizePromptImage // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*modelContextStringLimit*)
modelContextStringLimit // beginDefinition;

modelContextStringLimit[ model_ ] :=
    With[ { tokens = autoModelSetting[ model, "MaxContextTokens" ] },
        If[ NumberQ @ tokens, tokens * 2, 8000 ]
    ];

modelContextStringLimit // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*imageTokenCount*)
imageTokenCount // beginDefinition;
imageTokenCount[ img: $$image ] := imageTokenCount @ ImageDimensions @ img;
imageTokenCount[ { w_Integer, h_Integer } ] := 85 + 170 * Ceiling[ h / 512 ] * Ceiling[ w / 512 ];
imageTokenCount // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*extractBodyChunks*)
extractBodyChunks // beginDefinition;

extractBodyChunks[ data_ ] := Enclose[
    Catch[
        ConfirmMatch[
            DeleteCases[ Flatten @ { extractBodyChunks0 @ data }, "" ],
            { (_String|_LLMToolRequest)... },
            "Result"
        ],
        $bodyChunksTag
    ],
    throwInternalFailure
];

extractBodyChunks // endDefinition;


extractBodyChunks0 // beginDefinition;

extractBodyChunks0[ content_String ] :=
    content;

extractBodyChunks0[ content_List ] :=
    extractBodyChunks0 /@ content;

extractBodyChunks0[ as: KeyValuePattern[ "ToolRequestsChunk" -> t_ ] ] :=
    { extractBodyChunks0 @ KeyDrop[ as, "ToolRequestsChunk" ], toolRequestsToStrings @ t };

extractBodyChunks0[ KeyValuePattern[ "BodyChunkProcessed" -> content_ ] ] :=
    extractBodyChunks0 @ content;

extractBodyChunks0[ KeyValuePattern[ "ContentChunk"|"ContentDelta" -> content_ ] ] :=
    extractBodyChunks0 @ content;

extractBodyChunks0[ KeyValuePattern @ { "Type" -> "Text", "Data" -> content_ } ] :=
    extractBodyChunks0 @ content;

extractBodyChunks0[ KeyValuePattern @ { } ] :=
    { };

extractBodyChunks0[ bag_Internal`Bag ] :=
    extractBodyChunks0 @ Internal`BagPart[ bag, All ];

extractBodyChunks0[ Null ] := { };

extractBodyChunks0[ Failure[
    "BodyChunkProcessingFailure",
    KeyValuePattern[ "MessageParameters" :> { ___, failure_Failure? apiFailureQ, ___ } ]
] ] := extractBodyChunks0 @ failure;

extractBodyChunks0[ fail_Failure? apiFailureQ ] :=
    throwFailureToChatOutput @ fail;

(* The first chunk of a response doesn't have the status code yet. If it's an error response with line breaks (e.g. from
   OpenAI), its lines can't be processed, which gives failures without the service's message. The next chunk has the
   status code and the message (see above): *)
extractBodyChunks0[ Failure[ "APIError", KeyValuePattern[ "Failure" -> Failure[ "BodyChunkProcessingFailure", _ ] ] ] ] :=
    { };

(* Errors reported by an event in a stream (e.g. "response.failed") or in the first chunk of a response (e.g. from
   Anthropic) don't include a status code: *)
extractBodyChunks0[ fail: Failure[ "APIError", as_Association ] ] /; ! KeyExistsQ[ as, "StatusCode" ] :=
    throwFailureToChatOutput @ fail;

extractBodyChunks0[ fail: Failure[ "BodyChunkProcessingFailure", _ ] ] /;
    ! FreeQ[
        fail,
        Alternatives[
            KeyValuePattern @ {
                "MessageTemplate" :> "Unexpected value modification `1` changed for `2`.",
                "MessageParameters" -> { _, "stop" }
            },
            KeyValuePattern[ "Message" -> "Unexpected delta type" ]
        ]
    ] := { };

extractBodyChunks0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*extractBodyChunksInBackground*)
(* The handler might have interrupted another chat, so errors (e.g. API errors) are not written to its output or thrown
   into it and issue no messages, but are returned as failures and passed to the callback instead: *)
extractBodyChunksInBackground // beginDefinition;

extractBodyChunksInBackground[ data_ ] :=
    Quiet @ catchAlways @ Block[ { $lastTask = None, $lastCellObject = None }, extractBodyChunks @ data ];

extractBodyChunksInBackground // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*toolRequestsToStrings*)
toolRequestsToStrings // beginDefinition;
toolRequestsToStrings[ requests_List ] := toolRequestsToStrings /@ requests;

(* Only one pending call fits at the end of the output. For the responses endpoint the others are written as
   each preceding call gets its result (see toolEvaluation). *)
toolRequestsToStrings[ req: HoldPattern[ _LLMToolRequest ] ] :=
    If[ TrueQ @ $receivedToolCall,
        If[ Head @ $queueToolCall === Function, $queueToolCall @ toolRequestToString @ fromCustomToolRequest @ req ];
        "",
        $receivedToolCall = True;
        toolRequestToString @ fromCustomToolRequest @ req
    ];

toolRequestsToStrings // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*toolRequestToString*)
toolRequestToString // beginDefinition;

toolRequestToString[ req: HoldPattern[ _LLMToolRequest ] ] /; $simpleToolMethod := Enclose[
    Module[ { name, tool, command, declared, label, params, argString },
        name = ConfirmBy[ req[ "Name" ], StringQ, "Name" ];
        tool = ConfirmMatch[ getToolByName @ name, _LLMTool, "Tool" ];
        command = ConfirmBy[ toolShortName @ tool, StringQ, "Command" ];
        declared = Keys @ ConfirmMatch[ tool[ "Parameters" ], KeyValuePattern @ { }, "Parameters" ];
        (* The tool call label, which the tool doesn't declare, is written first (see parseSimpleToolCallParameterStrings): *)
        label = First @ takeToolCallLabel[ tool, Association @ req[ "ParameterValues" ] ];
        (* A parameter that the tool does not have is left out: simpleToolRequestParser only knows the tool's own
           names, so it would read "name: value" as more text of the value before it. A blank value is left out too
           (the parser gives "" to a parameter without a value): a last line "name:" with nothing after it would make
           the parser read each line as a value without a name: *)
        params = DeleteCases[
            simpleParameterValue /@ KeyTake[
                ConfirmBy[ Association @ req[ "ParameterValues" ], AssociationQ, "ParameterValues" ],
                declared
            ],
            _String? (StringMatchQ[ WhitespaceCharacter... ])
        ];
        argString = ConfirmBy[ simpleParameterString[ params, Length @ declared ], StringQ, "ArgumentString" ];
        If[ StringQ @ label && StringFreeQ[ label, "\n" ], argString = "label: " <> label <> "\n" <> argString ];
        StringJoin[ "\n/", command, "\n", argString ]
    ],
    throwInternalFailure
];

toolRequestToString[ req: HoldPattern[ _LLMToolRequest ] ] := Enclose[
    Module[ { name, params, json },
        name = ConfirmBy[ req[ "Name" ], StringQ, "Name" ];
        params = ConfirmMatch[ req[ "ParameterValues" ], KeyValuePattern @ { }, "ParameterValues" ];
        json = ConfirmBy[ Developer`ToJSON @ Association @ params, StringQ, "JSON" ];
        StringJoin[ "\nTOOLCALL: ", name, "\n", json, "\n", "ENDARGUMENTS" ]
    ],
    throwInternalFailure
];

toolRequestToString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*simpleParameterString*)
simpleParameterString // beginDefinition;

(* The value of a tool's only parameter is written as is: *)
simpleParameterString[ params_Association, 1 ] /; Length @ params === 1 :=
    ToString @ First @ params;

(* Otherwise each value is written with its name: a native call can leave out optional parameters or give them in any
   order, and simpleToolRequestParser gives values without names to the parameters in the tool's order: *)
simpleParameterString[ params_Association, _Integer ] :=
    StringRiffle[ KeyValueMap[ simpleParameterString, params ], "\n" ];

simpleParameterString[ name_String, value_ ] :=
    StringJoin[ name, ": ", ToString @ value ];

simpleParameterString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*simpleParameterValue*)
(* Lists and associations (e.g. a parameter that takes a list of objects) are written as JSON, which
   simpleToolRequestParser reads back. Compact JSON has no line breaks, so the value stays on one line: *)
simpleParameterValue // beginDefinition;
simpleParameterValue[ value: _List | _Association ] := Developer`WriteRawJSONString[ value, "Compact" -> True ];
simpleParameterValue[ value_ ] := ToString @ value;
simpleParameterValue // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*apiFailureQ*)
apiFailureQ // beginDefinition;
apiFailureQ[ Failure[ "APIError", KeyValuePattern[ "StatusCode" -> Except[ 100|200, _Integer ] ] ] ] := True;
apiFailureQ[ _ ] := False;
apiFailureQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*GenerateLLMConfiguration*)
GenerateLLMConfiguration // beginDefinition;

GenerateLLMConfiguration[ ] :=
    catchMine @ GenerateLLMConfiguration @ Automatic;

GenerateLLMConfiguration[ name: _String|Automatic ] :=
    catchMine @ GenerateLLMConfiguration[ name, <| |> ];

GenerateLLMConfiguration[ name: _String|Automatic, opts_? AssociationQ ] :=
    catchMine @ generateLLMConfiguration[ getConfigName @ name, opts ];

GenerateLLMConfiguration[ settings_? AssociationQ ] :=
    catchMine @ GenerateLLMConfiguration[ getConfigName @ settings, settings ];

GenerateLLMConfiguration // endExportedDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*getConfigName*)
getConfigName // beginDefinition;
getConfigName[ KeyValuePattern[ "LLMEvaluator"|"LLMEvaluatorName" -> name_ ] ] := getConfigName @ name;
getConfigName[ KeyValuePattern[ "LLMEvaluator" -> as_Association? AssociationQ ] ] := getConfigName @ as;
getConfigName[ name_String ] := name;
getConfigName[ Automatic|_Association ] := $defaultConfigPersona;
getConfigName // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*generateLLMConfiguration*)
generateLLMConfiguration // beginDefinition;

generateLLMConfiguration[ name_String, as_Association? AssociationQ ] := Enclose[
    Module[ { persona, evaluator, settings },
        persona = ConfirmMatch[ GetCachedPersonaData @ name, _Missing|_Association, "Persona" ];
        If[ MissingQ @ persona, throwFailure[ "PersonaNotFound", name ] ];
        evaluator = ConfirmBy[ mergeChatSettings @ { persona, as }, AssociationQ, "Evaluator" ];
        settings = ConfirmBy[ <| $defaultConfigSettings, "LLMEvaluator" -> evaluator |>, AssociationQ, "Settings" ];
        ConfirmMatch[
            (* The configuration is used for chat completions requests (e.g. by LLMSynthesize), so the default model
               can't be one that needs the responses endpoint for its tools, and tools keep their parameter schema: *)
            Block[ { $responsesAPIAvailable = False },
                ChatEvaluationBlock[ constructLLMConfiguration[ ], settings ]
            ],
            HoldPattern @ LLMConfiguration[ _Association? AssociationQ, ___ ],
            "Result"
        ]
    ],
    throwInternalFailure
];

generateLLMConfiguration // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*constructLLMConfiguration*)
constructLLMConfiguration // beginDefinition;

constructLLMConfiguration[ ] := Enclose[
    Module[ { settings, promptGenerators, messages0, messages, prompts, tools, config },

        settings = ConfirmBy[ $CurrentChatSettings, AssociationQ, "Settings" ];
        $ChatHandlerData[ "ChatNotebookSettings", "ToolMethod" ] = "Service";
        promptGenerators = ConfirmMatch[ settings[ "PromptGenerators" ], { ___LLMPromptGenerator }, "Generators" ];
        messages0 = ConfirmMatch[ Flatten @ { makeCurrentRole @ settings }, $$chatMessages, "Messages0" ];

        messages = ConfirmMatch[
            constructMessages[ <| settings, "PromptGenerators" -> { } |>, messages0 ],
            $$chatMessages,
            "Messages"
        ] /. s_String :> RuleCondition @ StringReplace[ s, "\n/end" -> "" ];

        prompts = ConfirmMatch[
            Flatten @ { messages[[ All, "Content" ]], promptGenerators },
            { (_String|_LLMPromptGenerator)... },
            "Prompts"
        ];

        tools = ConfirmMatch[ addToolPostProcessing /@ settings[ "Tools" ], { ___LLMTool }, "Tools" ];
        config = ConfirmMatch[ makeLLMConfiguration @ settings, _LLMConfiguration, "Config" ];

        LLMConfiguration @ <|
            config[ "Data" ],
            "StopTokens" -> Automatic,
            "Prompts"    -> prompts,
            "Tools"      -> tools
        |>
    ],
    throwInternalFailure
];

constructLLMConfiguration // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*addToolPostProcessing*)
addToolPostProcessing // beginDefinition;

addToolPostProcessing[ tool: HoldPattern[ _LLMTool ] ] :=
    addToolPostProcessing @ tool[ "Data" ];

addToolPostProcessing[ as: KeyValuePattern[ "Function" -> f_ ] ] :=
    LLMTool @ <|
        as,
        "Function" -> Composition[ Replace[ KeyValuePattern[ "String" -> s_String ] :> s ], f ]
    |>;

(* Names are not resolved to LLMTools when tools are disabled: *)
addToolPostProcessing[ _String|ParentList ] :=
    Nothing;

addToolPostProcessing // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Footer*)
addToMXInitialization[
    Null
];

End[ ];
EndPackage[ ];
