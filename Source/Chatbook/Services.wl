(* ::Section::Closed:: *)
(*Package Header*)
BeginPackage[ "Wolfram`Chatbook`Services`" ];
Begin[ "`Private`" ];

(* :!CodeAnalysis::BeginBlock:: *)

Needs[ "Wolfram`Chatbook`"        ];
Needs[ "Wolfram`Chatbook`Common`" ];
Needs[ "Wolfram`Chatbook`UI`"     ];

$ContextAliases[ "llm`" ] = "LLMServices`";
$ContextAliases[ "sf`"  ] = "ServiceFramework`";

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Configuration*)
$llmKit                 = True;
$llmKitService         := LogChatTiming @ getLLMKitService[ ];
$fallbackLLMKitService := "LLMKit";
$llmKitPrefix          := "LLMKit";
$allowConnectionDialog  = True;
$enableLLMServices      = Automatic;
$noModelListCache       = <| |>;
$noModelListCacheTime   = 60;
$modelSortOrder         = { "Preview", "Snapshot", "FineTuned", "Date", "DisplayName" };
$servicesLoaded         = False;
$useLLMServices        := MatchQ[ $enableLLMServices, Automatic|True ] && TrueQ @ $llmServicesAvailable;
$serviceCache           = None;
$buildingServiceTable   = False;

$llmServicesAvailable := $llmServicesAvailable = (
    Quiet @ PacletInstall[ "Wolfram/LLMFunctions" ];
    PacletNewerQ[ PacletObject[ "Wolfram/LLMFunctions" ], "1.2.2" ]
);

$$llmServicesFailure = HoldPattern @ Failure[
    LLMServices`LLMServiceInformation,
    KeyValuePattern[ "MessageTemplate" :> LLMServices`LLMServiceInformation::corrupt ]
];

(* Used to filter out models that are known not to work with chat notebooks: *)
$invalidModelNameParts = <|
    "OpenAI" -> WordBoundary~~("instruct"|"realtime")~~WordBoundary
|>;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*InvalidateServiceCache*)
InvalidateServiceCache // beginDefinition;
InvalidateServiceCache[ ] := catchAlways[
    $serviceCache = None;
    $noModelListCache = <| |>;
    updateDynamics[ { "Models", "Services" } ];
];
InvalidateServiceCache // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Unavailable Assistant*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*withHiddenMessages*)
(* Using the LLM Kit and loading the LLM service providers contacts the Wolfram Cloud, which the user didn't ask for, so
   none of the messages about that are shown, whatever the cause. The last ones are kept in $hiddenMessages for
   debugging. Chatbook's own internal failures are still shown, since they can be reported: *)
withHiddenMessages // beginDefinition;
withHiddenMessages // Attributes = { HoldFirst };

withHiddenMessages[ eval_ ] := Internal`HandlerBlock[
    { "Message", addHiddenMessage },
    Quiet[ eval, All, { Chatbook::Internal, General::ChatbookInternal } ]
];

withHiddenMessages // endDefinition;


addHiddenMessage // beginDefinition;
addHiddenMessage[ Hold[ message_, _ ] ] :=
    With[ { messages = DeleteDuplicates @ Append[ $hiddenMessages, HoldForm @ message ] },
        $hiddenMessages = Take[ messages, -Min[ 20, Length @ messages ] ]
    ];
addHiddenMessage // endDefinition;

$hiddenMessages = { };

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*sendLLMRequest*)
(* Evaluates something that sends an LLM request. If an LLM Kit request can't be sent (e.g. it can't be signed, because
   the cloud is down), gives one failure about the assistant that doesn't say why. Failures of requests that were sent
   are returned as usual. Requests to other services don't need the cloud, so only messages about it are hidden: *)
sendLLMRequest // beginDefinition;
sendLLMRequest // Attributes = { HoldRest };

sendLLMRequest[ "LLMKit", eval_ ] :=
    withHiddenMessages @ Replace[ eval, _? requestNotSentQ :> assistantUnavailableFailure[ ] ];

sendLLMRequest[ _, eval_ ] := Quiet[
    eval,
    {
        CloudConnect::gwto, CloudConnect::iserr, CloudConnect::serr, CloudConnect::tout, CloudConnect::unav,
        CloudObject::cloudnf, CloudObject::srverr, CloudObject::unavailable
    }
];

sendLLMRequest // endDefinition;


(* A request that can't be sent is returned unevaluated, or LLMServices makes an llmwrganswer failure of that. A custom
   "ChatSubmit" function can return something else, such as Null: *)
requestNotSentQ // beginDefinition;
requestNotSentQ[ $Failed ] := True;
requestNotSentQ[ Failure[ _, KeyValuePattern[ "MessageTemplate" :> MessageName[ _, "llmwrganswer" ] ] ] ] := True;
requestNotSentQ[ _TaskObject | _Association | _Failure ] := False;
requestNotSentQ[ result_ ] := ! AtomQ @ Unevaluated @ result;
requestNotSentQ // endDefinition;


assistantUnavailableFailure // beginDefinition;
assistantUnavailableFailure[ ] := llmRequestsBlockedFailure[ "AssistantUnavailable", "ChatAssistantUnavailable" ];
assistantUnavailableFailure // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*LLM Kit*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*getLLMKitInfo*)
getLLMKitInfo // beginDefinition;

getLLMKitInfo[ ] := LogChatTiming @ getLLMKitInfo[ $CloudUserID, $CloudBase ];

getLLMKitInfo[ _, cloud_String ] := Enclose[
    Catch @ Module[ { info, user },
        info = ConfirmMatch[ getLLMKitInfo0[ ], _Association|_Failure|None, "Info" ];
        If[ FailureQ @ info, throwFailureToChatOutput @ info ];
        If[ info === None, Throw @ None ];
        user = ConfirmBy[ $CloudUserID, StringQ, "CloudUserID" ];
        getLLMKitInfo[ user, cloud ] = info
    ],
    throwInternalFailure
];

getLLMKitInfo // endDefinition;


getLLMKitInfo0 // beginDefinition;

(* If LLM requests are blocked (by $AllowExternalLLMConnectivity or $AllowInternet), the request would only issue a
   message (e.g. ServiceExecute::extllm or ServiceExecute::isrv), so there's no info. There's also no info unless the
   user is signed in: the request would try to sign in (a sign-in dialog each time the settings are resolved). When a
   chat is sent, llmKitCheck asks the user to sign in instead (with the LLM Kit dialog in a front end): *)
getLLMKitInfo0[ ] := withHiddenMessages @ If[ ! llmRequestsAllowedQ[ ] || ! TrueQ @ $CloudConnected,
    None,
    LLMSynthesize;
    (* The response of a request that was sent ahead of time is used instead of sending another one: *)
    If[ ! TrueQ @ finishLLMKitInfoRequest[ ], Wolfram`LLMFunctions`Common`UpdateLLMKitInfo[ ] ];
    Wolfram`LLMFunctions`Common`$LLMKitInfo
];

getLLMKitInfo0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*startLLMKitInfoRequest*)
(* Requests the LLM Kit info without waiting for the response (0.3-0.4 s), so that it can arrive while other things are
   being loaded. The next getLLMKitInfo0 uses this response instead of sending its own request. Nothing is sent
   unless the user is signed in, so this never opens a sign-in dialog. *)
startLLMKitInfoRequest // beginDefinition;

(* $CloudUserID is None until the cloud connection has been checked, which $CloudConnected does. Nothing is sent if LLM
   requests are blocked, since the request would only issue a message: *)
startLLMKitInfoRequest[ ] := withHiddenMessages @ If[
    llmRequestsAllowedQ[ ] && TrueQ @ $CloudConnected,
    startLLMKitInfoRequest[ $CloudUserID, $CloudBase ]
];

startLLMKitInfoRequest[ user_String, cloud_String ] /; ! AssociationQ @ $llmKitInfoRequest := (
    LLMSynthesize;
    $llmKitInfoRequest = <| "User" -> user, "Cloud" -> cloud, "Body" -> None |>;
    $llmKitInfoRequest[ "Task" ] = ServiceSubmit[
        "LLMKit",
        "RawAccess",
        (* Raw requests pass their handlers to URLSubmit, so the response arrives with "BodyReceived" (never with
           "ResultReceived"). It is kept as bytes, since "Body" would decode it as ISO8859-1 instead of UTF-8: *)
        HandlerFunctions     -> <| "BodyReceived" -> llmKitInfoReceived |>,
        HandlerFunctionsKeys -> { "BodyByteArray" }
    ];
);

startLLMKitInfoRequest[ _, _ ] := Null;

startLLMKitInfoRequest // endDefinition;

$llmKitInfoRequest = None;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*llmKitInfoReceived*)
llmKitInfoReceived // beginDefinition;

llmKitInfoReceived[ KeyValuePattern[ "BodyByteArray" -> body_ ] ] :=
    If[ AssociationQ @ $llmKitInfoRequest, $llmKitInfoRequest[ "Body" ] = body ];

llmKitInfoReceived // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*finishLLMKitInfoRequest*)
(* Waits for the request of startLLMKitInfoRequest (if there is one), and gives True if its response was used to update
   the LLM Kit info. Otherwise the caller sends its own request, so a failed request behaves as it did before. *)
finishLLMKitInfoRequest // beginDefinition;

finishLLMKitInfoRequest[ ] :=
    With[ { request = $llmKitInfoRequest },
        finishLLMKitInfoRequest @ request /; AssociationQ @ request
    ];

finishLLMKitInfoRequest[ ] := False;

finishLLMKitInfoRequest[ request_Association ] :=
    Module[ { body },
        LogChatTiming[
            Quiet @ TimeConstrained[ TaskWait @ request[ "Task" ], $llmKitInfoRequestTimeout ],
            "WaitForLLMKitInfoRequest"
        ];
        body = $llmKitInfoRequest[ "Body" ];
        $llmKitInfoRequest = None;
        TrueQ @ And[
            { request[ "User" ], request[ "Cloud" ] } === { $CloudUserID, $CloudBase },
            ByteArrayQ @ body,
            Wolfram`LLMFunctions`Common`UpdateLLMKitInfo @ Quiet @ ByteArrayToString[ body, "UTF-8" ];
            AssociationQ @ Wolfram`LLMFunctions`Common`$LLMKitInfo
        ]
    ];

finishLLMKitInfoRequest // endDefinition;

$llmKitInfoRequestTimeout = 10;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*llmKitCheck*)
llmKitCheck // beginDefinition;

(* If LLM requests are blocked, checking would only issue messages (and might open the LLM Kit dialog), and the request
   that follows would fail anyway: *)
llmKitCheck[ ] := LogChatTiming[
    If[ ! llmRequestsAllowedQ[ ], throwFailureToChatOutput @ llmRequestsBlockedFailure[ ] ];
    getLLMKitInfo[ ];
    (* Otherwise LLMKitCheck would ask the user to subscribe: *)
    If[ llmKitUnavailableQ[ ], throwFailureToChatOutput @ assistantUnavailableFailure[ ] ];
    withHiddenMessages @ Replace[
        Replace[
            Wolfram`LLMFunctions`Common`LLMKitCheck[ ],
            Null :> Wolfram`LLMFunctions`Common`LLMKitCheck[ ]
        ],
        {
            (* The user didn't subscribe: *)
            fail: Failure[ "LLMKitCheck", _ ] :> throwFailureToChatOutput @ fail,
            (* The check itself failed: *)
            _Failure :> throwFailureToChatOutput @ assistantUnavailableFailure[ ]
        }
    ],
    "LLMKitCheck"
];

llmKitCheck // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*llmKitUnavailableQ*)
(* True if the user is signed in, but the LLM Kit info can't be requested. If the server answers, UpdateLLMKitInfo gives
   the info, or Null if the answer has none (e.g. the session expired), which LLMKitCheck handles: *)
llmKitUnavailableQ // beginDefinition;

llmKitUnavailableQ[ ] := withHiddenMessages @ TrueQ @ If[
    ! AssociationQ @ Wolfram`LLMFunctions`Common`$LLMKitInfo && TrueQ @ Wolfram`LLMFunctions`Common`CloudCredentialsQ[ ],
    ! MatchQ[ Wolfram`LLMFunctions`Common`UpdateLLMKitInfo[ ], _Association | Null ]
];

llmKitUnavailableQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*getLLMKitService*)
getLLMKitService // beginDefinition;
getLLMKitService[ ] := getLLMKitService @ getLLMKitInfo[ ];
getLLMKitService[ KeyValuePattern[ "currentProvider" -> service_String ] ] := $llmKitPrefix <> service;
getLLMKitService[ None ] := getUpdatedLLMKitService[ ];
getLLMKitService[ _ ] := $fallbackLLMKitService;
getLLMKitService // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*getUpdatedLLMKitService*)
getUpdatedLLMKitService // beginDefinition;

getUpdatedLLMKitService[ ] := Enclose[
    Catch @ Module[ { provider, info, service },
        info = ConfirmMatch[ getLLMKitInfo[ ], _Association|None, "Info" ];
        If[ info === None, Throw @ $fallbackLLMKitService ];
        If[ ! KeyExistsQ[ info, "currentProvider" ] && info[ "service" ] === "llmkit", Throw @ $fallbackLLMKitService ];
        provider = ConfirmBy[ info[ "currentProvider" ], StringQ, "Provider" ];
        service = ConfirmBy[ $llmKitPrefix <> provider, StringQ, "Service" ];
        If[ TrueQ @ $mxFlag,
            service, (* Never cache result if building MX file *)
            getUpdatedLLMKitService[ ] = service
        ]
    ],
    throwInternalFailure
];

getUpdatedLLMKitService // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Available Services*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*modelListCachedQ*)
modelListCachedQ // beginDefinition;
modelListCachedQ[ service_String ] := ListQ @ $serviceCache[ service, "CachedModels" ];
modelListCachedQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*getAvailableServiceNames*)
getAvailableServiceNames // beginDefinition;
getAvailableServiceNames // Options = { "IncludeHidden" -> True };

getAvailableServiceNames[ opts: OptionsPattern[ ] ] :=
    getAvailableServiceNames[ $availableServices, opts ];

getAvailableServiceNames[ services_Association, opts: OptionsPattern[ ] ] :=
    If[ TrueQ @ OptionValue[ "IncludeHidden" ],
        Keys @ services,
        Keys @ DeleteCases[ services, KeyValuePattern[ "Hidden" -> True ] ]
    ];

getAvailableServiceNames // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*getServiceModels*)
getServiceModelList // beginDefinition;

getServiceModelList[ KeyValuePattern[ "Service" -> service_String ] ] :=
    getServiceModelList @ service;

getServiceModelList[ service_String ] :=
    With[ { models = $availableServices[ service, "CachedModels" ] },
        Replace[
            models,
            {
                {  } | None :> Missing[ "NoModelList" ],
                list_List :> list,
                _ :> If[ noModelListCachedQ @ service,
                         Missing[ "NoModelList" ],
                         getServiceModelList[ service, $availableServices[ service ] ]
                     ]
            }
        ]
    ];

getServiceModelList[ service_String, info_Association ] :=
    getServiceModelList[ service, info, getModelListQuietly @ info ];

getServiceModelList[ service_, info_, Missing[ "NotConnected" ] ] :=
    Missing[ "NotConnected" ];

getServiceModelList[ "OpenAI", info_, models: { "gpt-4", "gpt-3.5-turbo-0613" } ] :=
    With[ { full = getOpenAIChatModels[ ] },
        getServiceModelList[ "OpenAI", info, full ] /; MatchQ[ full, Except[ models, { __String } ] ]
    ];

getServiceModelList[ service_String, info_, models0_List ] := Enclose[
    Module[ { models },
        models = ConfirmMatch[ preprocessModelList[ service, models0 ], { ___Association }, "Models" ];
        ConfirmAssert[ AssociationQ @ $serviceCache[ service ], "ServiceCache" ];
        (* Do not cache if model list is empty, since this usually indicates a retrieval error *)
        If[ models =!= { }, $serviceCache[ service, "CachedModels" ] = models ];
        updateDynamics[ "Services" ];
        models
    ],
    throwInternalFailure
];

getServiceModelList[ service_String, info_, Missing[ "NoModelList" ] ] := (
    (* Remember the failure briefly, so that retrying an unreachable service (e.g. a local Ollama server that isn't
       running) does not repeat the connection timeout: *)
    $noModelListCache[ service ] = AbsoluteTime[ ];
    Missing[ "NoModelList" ]
);

getServiceModelList // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*noModelListCachedQ*)
noModelListCachedQ // beginDefinition;

noModelListCachedQ[ service_String ] :=
    With[ { time = Lookup[ $noModelListCache, service ] },
        If[ NumberQ @ time && AbsoluteTime[ ] - time < $noModelListCacheTime,
            True,
            KeyDropFrom[ $noModelListCache, service ];
            False
        ]
    ];

noModelListCachedQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*clearNoModelListCache*)
(* Used before a retry the user asked for (e.g. after connecting a service), which should always fetch again: *)
clearNoModelListCache // beginDefinition;
clearNoModelListCache[ service_String ] := (KeyDropFrom[ $noModelListCache, service ]; Null);
clearNoModelListCache // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*preprocessModelList*)
preprocessModelList // beginDefinition;

preprocessModelList[ service_, models0_List ] := Enclose[
    Module[ { models, ordering, sorted  },
        models   = ConfirmMatch[ standardizeModelData[ service, models0 ], { ___Association }, "Models" ];
        ordering = Lookup /@ ConfirmMatch[ $modelSortOrder, { __String }, "ModelSortOrder" ];
        sorted   = SortBy[ models, ordering ];
        sorted
    ],
    throwInternalFailure
];

preprocessModelList // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*getModelListQuietly*)
getModelListQuietly // beginDefinition;

getModelListQuietly[ info_Association ] /; ! $allowConnectionDialog :=
    Block[ { $allowConnectionDialog = True, DialogInput = $Failed & },
        getModelListQuietly @ info
    ];

(* The "ModelList" code belongs to the service provider and can emit arbitrary messages when it fails (e.g. the Ollama
   model list when the local server isn't running), so all of them are quieted. Check still sees quieted messages, and
   checkModelList turns any result that isn't a list into a Missing. *)
getModelListQuietly[ info_Association ] := checkModelList[
    info,
    Quiet @ Check[ info[ "ModelList" ], Missing[ "NotConnected" ], DialogInput::nprmtv ]
];

getModelListQuietly // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*checkModelList*)
checkModelList // beginDefinition;

checkModelList[ info_, models_List ] :=
    Select[ models, usableChatModelQ @ info ];

checkModelList[ info_, $Canceled | $Failed | Missing[ "NotConnected" ] ] :=
    Missing[ "NotConnected" ];

checkModelList[ info_, Failure[ "ConfirmationFailed", KeyValuePattern[ "Expression" :> expr_ ] ] ] :=
    checkModelList[ info, expr ];

checkModelList[ info_, Failure[ "AuthenticationError", KeyValuePattern[ {} ] ] ] :=
    Missing[ "NotConnected" ];

checkModelList[ info_, HoldPattern[ _ServiceExecute ] ] := (
    If[ AssociationQ @ Wolfram`LLMFunctions`APIs`Common`$ConnectionCache,
        KeyDropFrom[ Wolfram`LLMFunctions`APIs`Common`$ConnectionCache, info[ "Service" ] ]
    ];
    Missing[ "NotConnected" ]
);

checkModelList[ info_, other_ ] :=
    Missing[ "NoModelList" ];

checkModelList // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*usableChatModelQ*)
usableChatModelQ // beginDefinition;

usableChatModelQ[ KeyValuePattern[ "Service" -> service_ ] ] :=
    usableChatModelQ @ service;

usableChatModelQ[ service_String ] :=
    With[ { patt = $invalidModelNameParts @ service },
        If[ MissingQ @ patt,
            True &,
            usableChatModelQ[ patt, # ] &
        ]
    ];

usableChatModelQ[ patt_, model_ ] := Enclose[
    Module[ { name },
        name = ConfirmBy[ toModelName @ model, StringQ, "Name" ];
        ConfirmMatch[ StringFreeQ[ name, patt, IgnoreCase -> True ], True|False, "Result" ]
    ],
    throwInternalFailure
];

usableChatModelQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*$availableServices*)
$availableServices := withHiddenMessages @ Block[
    { $availableServices = <| |>, $buildingServiceTable = True },
    getAvailableServices[ ]
];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*getAvailableServices*)
getAvailableServices // beginDefinition;
getAvailableServices[ ] := getAvailableServices @ $useLLMServices;
getAvailableServices[ False ] := getAvailableServices0 @ $fallBackServices;
getAvailableServices[ True ] := getAvailableServices0[ ];
getAvailableServices // endDefinition;

getAvailableServices0 // beginDefinition;

getAvailableServices0[ ] :=
    With[ { services = $serviceCache }, services /; AssociationQ @ services ];

getAvailableServices0[ ] := (
    Quiet @ PacletInstall[ "Wolfram/LLMFunctions" ];
    Needs[ "LLMServices`" -> None ];
    getAvailableServices0 @ llm`LLMServiceInformation @ llm`ChatSubmit
);

getAvailableServices0[ services0_Association? AssociationQ ] := Enclose[
    Catch @ Module[ { services, withServiceName, withIcon, preCached },

        services = ConfirmMatch[
            Replace[ services0, <| |> :> $fallBackServices ],
            _Association? (AllTrue[ AssociationQ ]),
            "Services"
        ];
        If[ TrueQ @ $CloudEvaluation,
            services = KeyDrop[services, "Ollama"]
        ];

        withServiceName = Association @ KeyValueMap[ #1 -> <| "Service" -> #1, #2 |> &, services ];
        withIcon = Association[ #, "Icon" -> serviceIcon @ # ] & /@ withServiceName;

        preCached = ConfirmMatch[
            checkLiteralModelLists /@ withIcon,
            _Association? (AllTrue[ AssociationQ ]),
            "CacheCheck"
        ];

        $servicesLoaded = True;
        $serviceCache   = preCached
    ],
    throwInternalFailure
];

(* If stored service information is corrupt, attempt to reset it and try again: *)
getAvailableServices0[ $$llmServicesFailure ] := Enclose[
    Catch @ Module[ { services },
        ConfirmMatch[ llm`ResetServices[ ], { __Success }, "Reset" ];
        services = llm`LLMServiceInformation @ llm`ChatSubmit;
        (* If it's still failing, return the failure: *)
        If[ MatchQ[ services, $$llmServicesFailure ], Throw @ services ];
        (* Otherwise we can proceed normally: *)
        getAvailableServices0 @ ConfirmBy[ services, AssociationQ, "Services" ]
    ],
    throwInternalFailure
];

getAvailableServices0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*checkLiteralModelLists*)
checkLiteralModelLists // beginDefinition;

checkLiteralModelLists[ service: KeyValuePattern[ "ModelList" -> models_List ] ] :=
    Association[ service, "CachedModels" -> preprocessModelList[ service, models ] ];

checkLiteralModelLists[ service: KeyValuePattern[ "ModelList" :> models: { (_String | KeyValuePattern @ { })... } ] ] :=
    Association[ service, "CachedModels" -> preprocessModelList[ service, models ] ];

checkLiteralModelLists[ service_Association ] :=
    service;

checkLiteralModelLists // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*getServiceIcon*)
getServiceIcon // beginDefinition;

(* Use the full service table if it's already cached (or cheap to get), or if it's currently being built (in which case
   $availableServices is temporarily empty): *)
getServiceIcon[ service_String ] /; $buildingServiceTable || AssociationQ @ $serviceCache || ! $useLLMServices :=
    $availableServices[ service, "Icon" ];

(* Otherwise, avoid building the full service table (which evaluates icons for every service) just for one icon: *)
getServiceIcon[ service_String ] := (
    Quiet @ PacletInstall[ "Wolfram/LLMFunctions" ];
    Needs[ "LLMServices`" -> None ];
    withHiddenMessages @ getServiceIcon[ service, llm`LLMServiceInformation @ llm`ChatSubmit ]
);

(* Evaluate the icon for this service the same way that getAvailableServices0 does. Building the table also memoizes
   standardized models from literal model lists (with empty icons), so in that case it's built as usual instead: *)
getServiceIcon[ service_String, info_Association? (AllTrue[ AssociationQ ]) ] /; NoneTrue[ info, literalModelListQ ] :=
    Module[ { services },
        services = Replace[ info, <| |> :> $fallBackServices ];
        If[ TrueQ @ $CloudEvaluation, services = KeyDrop[ services, "Ollama" ] ];
        If[ KeyExistsQ[ services, service ],
            Block[ { $availableServices = <| |>, $buildingServiceTable = True },
                serviceIcon @ <| "Service" -> service, services[ service ] |>
            ],
            Missing[ "KeyAbsent", service ]
        ]
    ];

(* Otherwise build the full service table as usual (e.g. if the service information is corrupt): *)
getServiceIcon[ service_String, _ ] :=
    $availableServices[ service, "Icon" ];

getServiceIcon // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*literalModelListQ*)
(* Whether checkLiteralModelLists would standardize any models for this service: *)
literalModelListQ // beginDefinition;
literalModelListQ[ KeyValuePattern[ "ModelList" -> { __ } ] ] := True;
literalModelListQ[ KeyValuePattern[ "ModelList" :> { (_String | KeyValuePattern @ { }).. } ] ] := True;
literalModelListQ[ _Association ] := False;
literalModelListQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*$fallBackServices*)
$fallBackServices = <|
    "OpenAI" -> <|
        "Icon"      -> chatbookIcon[ "ServiceIconOpenAI", False ],
        "ModelList" :> getOpenAIChatModels[ ]
    |>
|>;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*getOpenAIChatModels*)
getOpenAIChatModels // beginDefinition;
getOpenAIChatModels[ ] := Select[ getModelList[ ], chatModelQ ];
getOpenAIChatModels // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Footer*)
addToMXInitialization[
    Null
];

(* :!CodeAnalysis::EndBlock:: *)

End[ ];
EndPackage[ ];
