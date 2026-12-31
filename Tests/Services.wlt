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
(*Test Definitions*)
VerificationTest[
    (* Evaluates `eval` as if the service table had not been built yet in this session: *)
    withoutServiceCache // Attributes = { HoldFirst };
    withoutServiceCache[ eval_ ] := Block[
        {
            Wolfram`Chatbook`Common`$serviceCache   = None,
            Wolfram`Chatbook`Common`$servicesLoaded = False
        },
        eval
    ];

    (* Builds the full service table from the given service information, the same way that $availableServices does: *)
    fullServiceTable[ info_ ] := Block[
        {
            Wolfram`Chatbook`Common`$availableServices              = <| |>,
            Wolfram`Chatbook`Services`Private`$buildingServiceTable = True
        },
        Wolfram`Chatbook`Services`Private`getAvailableServices0 @ info
    ];

    (* The previous definition of serviceIcon for service names, which always used the full service table: *)
    fullTableServiceIcon[ service_String ] := Replace[
        Wolfram`Chatbook`Common`$availableServices[ service, "Icon" ],
        Wolfram`Chatbook`Common`$$unspecified -> ""
    ];

    $usingLLMServices = TrueQ @ Wolfram`Chatbook`Common`$useLLMServices;
    $builtInIconNames = { "Wolfram", "OpenAI", "Anthropic", "PaLM" };

    $registeredServiceNames =
        If[ $usingLLMServices,
            Needs[ "LLMServices`" -> None ]; Keys @ LLMServices`LLMServiceInformation @ LLMServices`ChatSubmit,
            { "OpenAI" }
        ];

    $serviceNames = DeleteDuplicates @ Join[ $registeredServiceNames, $builtInIconNames, { "NotAService" } ];

    $iconEvaluations = 0;

    $customServices = <|
        "Plain"   -> <| "Icon" -> "P" |>,
        "Delayed" -> <| "Icon" :> ($iconEvaluations++; StringJoin[ "D", "!" ]) |>,
        "Self"    -> <| "Icon" :> Wolfram`Chatbook`Common`serviceIcon[ "Self" ] |>,
        "Nested"  -> <| "Icon" :> Wolfram`Chatbook`Common`serviceIcon[ "Plain" ] |>,
        "NoIcon"  -> <| |>,
        "Empty"   -> <| "Icon" -> "" |>,
        "Missing" -> <| "Icon" -> Missing[ ] |>,
        "Ollama"  -> <| "Icon" -> "O" |>
    |>;

    $customServiceNames = Append[ Keys @ $customServices, "Absent" ];
    ,
    Null,
    SameTest -> MatchQ,
    TestID   -> "Definitions"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*serviceIcon*)
VerificationTest[
    withoutServiceCache[
        $singleServiceIcons = AssociationMap[ Wolfram`Chatbook`Common`serviceIcon, $serviceNames ];
        Wolfram`Chatbook`Common`$serviceCache
    ],
    If[ $usingLLMServices, None, _Association ],
    SameTest -> MatchQ,
    TestID   -> "ServiceIcon-DoesNotBuildServiceTable"
]

VerificationTest[
    withoutServiceCache[
        Wolfram`Chatbook`Common`$availableServices;
        Select[ $serviceNames, Wolfram`Chatbook`Common`serviceIcon[ # ] =!= $singleServiceIcons[ # ] & ]
    ],
    { },
    SameTest -> SameQ,
    TestID   -> "ServiceIcon-SameAsCachedServiceTable"
]

VerificationTest[
    withoutServiceCache @ Select[
        Complement[ $serviceNames, $builtInIconNames ],
        fullTableServiceIcon[ # ] =!= $singleServiceIcons[ # ] &
    ],
    { },
    SameTest -> SameQ,
    TestID   -> "ServiceIcon-SameAsFullTableLookup"
]

VerificationTest[
    withoutServiceCache[
        Wolfram`Chatbook`Common`$availableServices;
        { Wolfram`Chatbook`Common`serviceIcon[ "NotAService" ], AssociationQ @ Wolfram`Chatbook`Common`$serviceCache }
    ],
    { "", True },
    SameTest -> MatchQ,
    TestID   -> "ServiceIcon-CachedServiceTable-Unknown"
]

(* Calls made while $availableServices is building the table see the temporarily empty table: *)
VerificationTest[
    withoutServiceCache @ Block[ { Wolfram`Chatbook`Services`Private`getAvailableServices },
        Wolfram`Chatbook`Services`Private`getAvailableServices[ ] := {
            Wolfram`Chatbook`Services`Private`$buildingServiceTable,
            Wolfram`Chatbook`Common`$availableServices,
            Wolfram`Chatbook`Common`serviceIcon /@ Complement[ $serviceNames, $builtInIconNames ]
        };
        Wolfram`Chatbook`Common`$availableServices
    ],
    { True, <| |>, { "".. } },
    SameTest -> MatchQ,
    TestID   -> "ServiceIcon-DuringServiceTableBuild"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*getServiceIcon*)
VerificationTest[
    $iconEvaluations = 0;
    withoutServiceCache[
        {
            Wolfram`Chatbook`Common`getServiceIcon[ "Plain", $customServices ],
            $iconEvaluations,
            Wolfram`Chatbook`Common`getServiceIcon[ "Delayed", $customServices ],
            $iconEvaluations,
            Wolfram`Chatbook`Common`$serviceCache
        }
    ],
    { "P", 0, "D!", 1, None },
    SameTest -> MatchQ,
    TestID   -> "GetServiceIcon-OnlyEvaluatesRequestedIcon"
]

VerificationTest[
    $iconEvaluations = 0;
    $customServiceIcons = withoutServiceCache[
        Wolfram`Chatbook`Common`getServiceIcon[ #, $customServices ] & /@ $customServiceNames
    ];
    { $customServiceIcons, $iconEvaluations },
    {
        { "P", "D!", "", "", "", "", "", "O", Missing[ "KeyAbsent", "Absent" ] },
        1
    },
    SameTest -> MatchQ,
    TestID   -> "GetServiceIcon-CustomServices"
]

VerificationTest[
    withoutServiceCache @ With[ { table = fullServiceTable @ $customServices },
        table[ #, "Icon" ] & /@ $customServiceNames
    ],
    $customServiceIcons,
    SameTest -> SameQ,
    TestID   -> "GetServiceIcon-CustomServices-SameAsFullTable"
]

VerificationTest[
    Block[ { $CloudEvaluation = True },
        withoutServiceCache @ With[ { table = fullServiceTable @ $customServices },
            {
                Wolfram`Chatbook`Common`getServiceIcon[ #, $customServices ] & /@ { "Ollama", "Plain" },
                table[ #, "Icon" ] & /@ { "Ollama", "Plain" }
            }
        ]
    ],
    { { Missing[ "KeyAbsent", "Ollama" ], "P" }, { Missing[ "KeyAbsent", "Ollama" ], "P" } },
    SameTest -> MatchQ,
    TestID   -> "GetServiceIcon-CloudExclusions"
]

VerificationTest[
    withoutServiceCache @ With[ { table = fullServiceTable @ <| |> },
        {
            Wolfram`Chatbook`Common`getServiceIcon[ #, <| |> ] & /@ { "OpenAI", "Plain" },
            table[ #, "Icon" ] & /@ { "OpenAI", "Plain" }
        }
    ],
    { { icon: Except[ _Missing ], Missing[ "KeyAbsent", "Plain" ] }, { icon_, Missing[ "KeyAbsent", "Plain" ] } },
    SameTest -> MatchQ,
    TestID   -> "GetServiceIcon-FallbackServices"
]

VerificationTest[
    With[ { model = <| "Name" -> "b" |> },
        Wolfram`Chatbook`Services`Private`literalModelListQ /@ {
            <| "ModelList" -> { "a", model } |>,
            <| "ModelList" :> { "a", model } |>,
            <| "ModelList" -> { } |>,
            <| "ModelList" :> { } |>,
            <| "ModelList" :> getModels[ ] |>,
            <| |>
        }
    ],
    { True, True, False, False, False, False },
    SameTest -> SameQ,
    TestID   -> "LiteralModelListQ"
]

(* Building the table memoizes standardized models from literal model lists, so the full table is built as usual: *)
VerificationTest[
    withoutServiceCache[
        {
            Wolfram`Chatbook`Common`getServiceIcon[
                "Plain",
                <| "Plain" -> <| "Icon" -> "P" |>, "Literal" -> <| "ModelList" -> { "a" } |> |>
            ],
            AssociationQ @ Wolfram`Chatbook`Common`$serviceCache
        }
    ],
    { Missing[ "KeyAbsent", "Plain" ], True },
    SameTest -> MatchQ,
    TestID   -> "GetServiceIcon-LiteralModelLists-FullTable"
]

(* Unexpected service information (e.g. a failure from LLMServiceInformation) also uses the full table as usual: *)
VerificationTest[
    withoutServiceCache[
        {
            Wolfram`Chatbook`Common`getServiceIcon[ "Plain", $Failed ],
            AssociationQ @ Wolfram`Chatbook`Common`$serviceCache
        }
    ],
    { Missing[ "KeyAbsent", "Plain" ], True },
    SameTest -> MatchQ,
    TestID   -> "GetServiceIcon-InvalidInfo-FullTable-1"
]

VerificationTest[
    withoutServiceCache[
        {
            Wolfram`Chatbook`Common`getServiceIcon[ "Plain", <| "Plain" -> "P" |> ],
            AssociationQ @ Wolfram`Chatbook`Common`$serviceCache
        }
    ],
    { Missing[ "KeyAbsent", "Plain" ], True },
    SameTest -> MatchQ,
    TestID   -> "GetServiceIcon-InvalidInfo-FullTable-2"
]

(* No messages are shown if an LLMFunctions update can't be downloaded: *)
VerificationTest[
    withoutServiceCache @ Block[
        {
            PacletInstall                     = (Message[ PacletInstall::offline, #1 ]; $Failed) &,
            LLMServices`LLMServiceInformation = $customServices &
        },
        {
            Wolfram`Chatbook`Common`getServiceIcon[ "Plain" ],
            Wolfram`Chatbook`Services`Private`getAvailableServices[ True ][ "Plain", "Icon" ]
        }
    ],
    { "P", "P" },
    SameTest -> MatchQ,
    TestID   -> "PacletInstallMessages-GH#1662"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*chooseFirstAvailableModel*)

(* The default LLMKit model is the first preferred model that LLMKit lists. gpt-6.1-sol needs the responses endpoint,
   so it's skipped when the installed paclets don't support it. It isn't a preferred model yet, so it's added here: *)
VerificationTest[
    Block[
        {
            Wolfram`Chatbook`Models`Private`$llmKitPreferredModels = <|
                "Pro"   -> { "gpt-6.1-sol", "gpt-5.4" },
                "Basic" -> { "gpt-6.1-sol", "gpt-5.4" }
            |>
        },
        With[
            {
                old = { <| "model" -> "gpt-5.4", "type" -> "ChatCompletion" |>, <| "model" -> "gpt-5.4-mini", "type" -> "ChatCompletion" |> },
                new = { <| "model" -> "gpt-5.4", "type" -> "ChatCompletion" |>, <| "model" -> "gpt-6.1-sol", "type" -> "ChatCompletion" |> }
            },
            {
                Block[ { Wolfram`Chatbook`Common`$responsesAPIAvailable = True },
                    {
                        Wolfram`Chatbook`Models`Private`chooseFirstAvailableModel[ "Pro", new ],
                        Wolfram`Chatbook`Models`Private`chooseFirstAvailableModel[ "Pro", old ],
                        (* Nothing is listed: *)
                        Wolfram`Chatbook`Models`Private`chooseFirstAvailableModel[ "Basic", { } ]
                    }
                ],
                Block[ { Wolfram`Chatbook`Common`$responsesAPIAvailable = False },
                    Wolfram`Chatbook`Models`Private`chooseFirstAvailableModel[ "Pro", new ]
                ]
            }
        ]
    ],
    { { "gpt-6.1-sol", "gpt-5.4", "gpt-5.4" }, "gpt-5.4" },
    SameTest -> MatchQ,
    TestID   -> "ChooseFirstAvailableModel"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*resolveFullModelSpec*)
VerificationTest[
    withoutServiceCache[
        $defaultLLMKitModel = Wolfram`Chatbook`Common`resolveFullModelSpec @ <| "Service" -> "LLMKit", "Name" -> Automatic |>;
        $testLLMKitModel = Wolfram`Chatbook`Common`resolveFullModelSpec @ <|
            "Service" -> "LLMKit",
            "Name"    -> "chatbook-test-model-" <> CreateUUID[ ]
        |>;
        Wolfram`Chatbook`Common`$serviceCache
    ],
    If[ $usingLLMServices, None, _Association ],
    SameTest -> MatchQ,
    TestID   -> "ResolveFullModelSpec-LLMKit-DoesNotBuildServiceTable"
]

VerificationTest[
    { $defaultLLMKitModel, $testLLMKitModel },
    {
        KeyValuePattern @ { "Authentication" -> "LLMKit", "Icon" -> _, "ResolvedModel" -> True },
        KeyValuePattern @ { "Authentication" -> "LLMKit", "Icon" -> _, "ResolvedModel" -> True }
    },
    SameTest -> MatchQ,
    TestID   -> "ResolveFullModelSpec-LLMKit-Resolved"
]

VerificationTest[
    withoutServiceCache[
        Wolfram`Chatbook`Common`$availableServices;
        Wolfram`Chatbook`Common`serviceIcon @ $testLLMKitModel[ "Service" ]
    ],
    $testLLMKitModel[ "Icon" ],
    SameTest -> SameQ,
    TestID   -> "ResolveFullModelSpec-LLMKit-Icon"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*LLM Kit Info Request*)

(* Evaluates with a signed-in test user, no LLM Kit info, and without sending any requests. `sent` counts the requests
   of startLLMKitInfoRequest, and `updates` the requests that getLLMKitInfo0 sends itself. *)
withLLMKitInfoTest // Attributes = { HoldFirst };

withLLMKitInfoTest[ eval_ ] := (
    LLMSynthesize;
    Block[
        {
            $CloudConnected = True,
            $CloudUserID    = "chatbook-test@example.com",
            $CloudBase      = "https://www.wolframcloud.com/",
            Wolfram`LLMFunctions`Common`$LLMKitInfo = None,
            Wolfram`Chatbook`Services`Private`$llmKitInfoRequest = None,
            ServiceSubmit = Function[ sent++; submitted = Association @ Cases[ { ## }, _Rule ]; None ],
            submitted = <| |>,
            sent = 0,
            updates = 0
        },
        Internal`InheritedBlock[ { Wolfram`LLMFunctions`Common`UpdateLLMKitInfo },
            Wolfram`LLMFunctions`Common`UpdateLLMKitInfo[ ] := (updates++; Null);
            eval
        ]
    ]
);

(* Gives a response with this body to the handler that startLLMKitInfoRequest passed to ServiceSubmit, with only the
   keys that it asked for, as URLSubmit does: *)
sendLLMKitInfoResponse[ body_String ] := submitted[ HandlerFunctions ][ "BodyReceived" ][
    KeyTake[ <| "BodyByteArray" -> StringToByteArray[ body, "UTF-8" ] |>, submitted[ HandlerFunctionsKeys ] ]
];

$testLLMKitInfoBody = "{\"success\": true, \"data\": {\"userHasSubscription\": true}}";

(* The response of the request that was sent ahead of time is used, and no other request is sent: *)
VerificationTest[
    withLLMKitInfoTest @ Module[ { started, info },
        Wolfram`Chatbook`Common`startLLMKitInfoRequest[ ];
        Wolfram`Chatbook`Common`startLLMKitInfoRequest[ ];
        started = Wolfram`Chatbook`Services`Private`$llmKitInfoRequest;
        sendLLMKitInfoResponse @ $testLLMKitInfoBody;
        info = Wolfram`Chatbook`Services`Private`getLLMKitInfo0[ ];
        { KeyDrop[ started, "Task" ], info, sent, updates, Wolfram`Chatbook`Services`Private`$llmKitInfoRequest }
    ],
    {
        <| "User" -> "chatbook-test@example.com", "Cloud" -> "https://www.wolframcloud.com/", "Body" -> None |>,
        <| "userHasSubscription" -> True |>,
        1,
        0,
        None
    },
    TestID -> "LLMKitInfoRequest-ResponseUsed"
]

(* Without a usable response, getLLMKitInfo0 sends its own request as before: *)
VerificationTest[
    withLLMKitInfoTest @ {
        (* No response: *)
        Wolfram`Chatbook`Common`startLLMKitInfoRequest[ ];
        Wolfram`Chatbook`Services`Private`getLLMKitInfo0[ ];
        updates,
        (* A response that is not the LLM Kit info: *)
        Wolfram`Chatbook`Common`startLLMKitInfoRequest[ ];
        sendLLMKitInfoResponse[ "{\"success\": false}" ];
        Wolfram`Chatbook`Services`Private`getLLMKitInfo0[ ];
        updates,
        (* A response for another user: *)
        Wolfram`Chatbook`Common`startLLMKitInfoRequest[ ];
        sendLLMKitInfoResponse @ $testLLMKitInfoBody;
        Block[ { $CloudUserID = "other-user@example.com" }, Wolfram`Chatbook`Services`Private`getLLMKitInfo0[ ] ];
        updates,
        (* No request was sent ahead of time: *)
        Wolfram`Chatbook`Services`Private`getLLMKitInfo0[ ];
        updates,
        sent
    },
    { 1, 2, 3, 4, 3 },
    TestID -> "LLMKitInfoRequest-Fallback"
]

(* The response is decoded as UTF-8: *)
VerificationTest[
    withLLMKitInfoTest[
        Wolfram`Chatbook`Common`startLLMKitInfoRequest[ ];
        sendLLMKitInfoResponse[ "{\"success\": true, \"data\": {\"plan\": \"caf\[EAcute] \:2713\"}}" ];
        { Wolfram`Chatbook`Services`Private`getLLMKitInfo0[ ], updates }
    ],
    { <| "plan" -> "caf\[EAcute] \:2713" |>, 0 },
    TestID -> "LLMKitInfoRequest-UTF8"
]

(* Nothing is sent when the user is not signed in, since the request would try to sign in: *)
VerificationTest[
    withLLMKitInfoTest @ Block[ { $CloudConnected = False, $CloudUserID = None },
        {
            Wolfram`Chatbook`Common`startLLMKitInfoRequest[ ],
            Wolfram`Chatbook`Services`Private`getLLMKitInfo0[ ],
            sent,
            updates,
            Wolfram`Chatbook`Services`Private`$llmKitInfoRequest
        }
    ],
    { Null, None, 0, 0, None },
    TestID -> "LLMKitInfoRequest-NotSignedIn"
]

(* So resolving the default LLMKit model when not signed in sends no request (it sent three, each trying to sign in): *)
VerificationTest[
    withLLMKitInfoTest @ Block[ { $CloudConnected = False, $CloudUserID = None },
        { Wolfram`Chatbook`Common`resolveFullModelSpec @ <| "Service" -> "LLMKit", "Name" -> Automatic |>, updates }
    ],
    { KeyValuePattern @ { "Name" -> _String, "Authentication" -> "LLMKit", "ResolvedModel" -> True }, 0 },
    SameTest -> MatchQ,
    TestID   -> "ResolveFullModelSpec-LLMKit-NotSignedIn-GH#1971"
]

(* Nothing is sent when external LLM connectivity is disabled, since the request would only issue a message: *)
VerificationTest[
    withLLMKitInfoTest @ Block[ { Wolfram`Chatbook`Common`allowExternalLLMConnectivityQ = False & },
        {
            Wolfram`Chatbook`Common`startLLMKitInfoRequest[ ],
            Wolfram`Chatbook`Services`Private`getLLMKitInfo0[ ],
            sent,
            updates,
            Wolfram`Chatbook`Services`Private`$llmKitInfoRequest
        }
    ],
    { Null, None, 0, 0, None },
    TestID -> "LLMKitInfoRequest-ExternalLLMConnectivityDisabled"
]

(* The same goes for when internet access is not allowed, where the request would only give ServiceSubmit::isrv: *)
VerificationTest[
    withLLMKitInfoTest @ Block[ { $AllowInternet = False },
        {
            Wolfram`Chatbook`Common`startLLMKitInfoRequest[ ],
            Wolfram`Chatbook`Services`Private`getLLMKitInfo0[ ],
            sent,
            updates,
            Wolfram`Chatbook`Services`Private`$llmKitInfoRequest
        }
    ],
    { Null, None, 0, 0, None },
    TestID -> "LLMKitInfoRequest-InternetDisabled"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Unavailable Assistant*)

(* Evaluates as a signed-in user while the cloud is down, when a request can't be signed: it issues messages and is
   returned unevaluated. `updates` counts the requests for the LLM Kit info: *)
withCloudOutage // Attributes = { HoldFirst };

withCloudOutage[ eval_ ] := withLLMKitInfoTest[
    Wolfram`LLMFunctions`Common`UpdateLLMKitInfo[ ] := (updates++; unsignedRequest[ ]);
    Block[
        {
            Wolfram`LLMFunctions`Common`CloudCredentialsQ = True &,
            Wolfram`LLMFunctions`Common`LLMKitDialog      = Function[ dialogs++; $Failed ],
            Wolfram`Chatbook`Common`trRaw                 = $Failed &,
            dialogs = 0
        },
        eval
    ]
];

(* The messages depend on how the cloud fails: *)
unsignedRequest[ ] := (
    Message[ CloudConnect::unav ];
    Message[ CloudConnect::fbdn ];
    Message[ CloudObject::cloudnf ];
    Message[ URLRead::invhttp, "Couldn't connect to server" ];
    unsigned[ "Request" ]
);

(* Looking up the LLM Kit info doesn't show any messages: *)
VerificationTest[
    withCloudOutage @ { Wolfram`Chatbook`Services`Private`getLLMKitInfo0[ ], updates },
    { None, 1 },
    TestID -> "CloudOutage-LLMKitInfo-482626"
]

(* The same goes for the sidebar and the preferences: *)
VerificationTest[
    Block[ { ServiceExecute = unsignedRequest[ ] & }, Wolfram`Chatbook`Common`getServiceData[ ] ],
    $Failed,
    TestID -> "CloudOutage-ServiceData-482626"
]

(* A chat gives one failure about the assistant, instead of messages or the dialog that asks the user to subscribe: *)
VerificationTest[
    withCloudOutage @ {
        Wolfram`Chatbook`Common`catchAlways @ Wolfram`Chatbook`Common`llmKitCheck[ ],
        dialogs
    },
    {
        Failure[
            "AssistantUnavailable",
            KeyValuePattern[ "MessageTemplate" -> "Wolfram AI Assistant is temporarily unavailable. Please try again later." ]
        ],
        0
    },
    SameTest -> MatchQ,
    TestID   -> "CloudOutage-LLMKitCheck-482626"
]

(* If the LLM Kit info is already known, the check passes: *)
VerificationTest[
    withCloudOutage[
        Wolfram`LLMFunctions`Common`$LLMKitInfo = <| "userHasSubscription" -> True |>;
        { Wolfram`Chatbook`Common`llmKitCheck[ ], dialogs }
    ],
    { _Success, 0 },
    SameTest -> MatchQ,
    TestID   -> "CloudOutage-LLMKitCheck-KnownInfo-482626"
]

(* If the server answers without any info (e.g. the session expired), waiting doesn't help, so the user gets the dialog: *)
VerificationTest[
    withCloudOutage[
        Wolfram`LLMFunctions`Common`UpdateLLMKitInfo[ ] := Null;
        Wolfram`Chatbook`Common`catchAlways @ Wolfram`Chatbook`Common`llmKitCheck[ ];
        dialogs
    ],
    1,
    TestID -> "CloudOutage-LLMKitCheck-NoInfo-482626"
]

(* If the info is known, but the check fails when it updates that, the user doesn't see the failure of the check: *)
VerificationTest[
    withCloudOutage[
        Wolfram`LLMFunctions`Common`$LLMKitInfo = <| "userHasSubscription" -> False |>;
        Block[ { Wolfram`LLMFunctions`Common`LLMKitCheck = Failure[ "ConfirmationFailed", <| |> ] & },
            Wolfram`Chatbook`Common`catchAlways @ Wolfram`Chatbook`Common`llmKitCheck[ ]
        ]
    ],
    Failure[ "AssistantUnavailable", _ ],
    SameTest -> MatchQ,
    TestID   -> "CloudOutage-LLMKitCheck-FailedCheck-482626"
]

(* A request that can't be sent gives the same failure, in every form that it can have: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`trRaw = $Failed & },
        {
            Wolfram`Chatbook`Common`sendLLMRequest[ "LLMKit", unsignedRequest[ ] ],
            Wolfram`Chatbook`Common`sendLLMRequest[ "LLMKit", unsignedRequest[ ]; $Failed ],
            Wolfram`Chatbook`Common`sendLLMRequest[
                "LLMKit",
                Failure[ "Test", <| "MessageTemplate" :> LLMServices`ChatSubmit::llmwrganswer, "MessageParameters" :> { } |> ]
            ]
        }
    ],
    { Repeated[ Failure[ "AssistantUnavailable", _ ], { 3 } ] },
    SameTest -> MatchQ,
    TestID   -> "CloudOutage-SendLLMRequest-482626"
]

(* The result of a request that was sent is used, also if it's a failure or comes from a custom "ChatSubmit" function: *)
VerificationTest[
    Function[ result, Wolfram`Chatbook`Common`sendLLMRequest[ "LLMKit", unsignedRequest[ ]; result ] ] /@
        { TaskObject[ "Sent" ], <| "Content" -> "Hi" |>, Failure[ "APIError", <| |> ], Null, "TestTask" },
    { TaskObject[ "Sent" ], <| "Content" -> "Hi" |>, Failure[ "APIError", <| |> ], Null, "TestTask" },
    TestID -> "CloudOutage-SendLLMRequest-Sent-482626"
]

(* The messages of other services are still shown: *)
VerificationTest[
    Wolfram`Chatbook`Common`sendLLMRequest[ "OpenAI", Message[ ServiceExecute::apierr, "Test" ]; $Failed ],
    $Failed,
    { ServiceExecute::apierr },
    TestID -> "CloudOutage-OtherServices-482626"
]

(* So are Chatbook's own internal failures, since they can be reported: *)
VerificationTest[
    Wolfram`Chatbook`Common`withHiddenMessages @ Wolfram`Chatbook`Common`catchAlways @
        Wolfram`Chatbook`Common`throwInternalFailure @ test[ ],
    _Failure,
    { General::ChatbookInternal },
    SameTest -> MatchQ,
    TestID   -> "CloudOutage-InternalFailure-482626"
]

(* The hidden messages are kept for debugging, but only the last ones: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Services`Private`$hiddenMessages = { } },
        Wolfram`Chatbook`Common`withHiddenMessages @ Do[
            unsignedRequest[ ];
            With[ { i = i }, Message[ URLRead::invhttp, i ] ],
            { i, 30 }
        ];
        { Length @ #, Last @ # } & @ Wolfram`Chatbook`Services`Private`$hiddenMessages
    ],
    { 20, HoldForm @ Message[ URLRead::invhttp, 30 ] },
    TestID -> "CloudOutage-HiddenMessages-482626"
]

(* The message is defined for every language: *)
VerificationTest[
    Select[
        FileNames[ "ChatbookStrings.tr", FileNameJoin @ { ParentDirectory @ DirectoryName @ $TestFileName, "FrontEnd", "TextResources" }, 2 ],
        StringFreeQ[ ReadString @ #, "\"ChatAssistantUnavailable\" ->" ] &
    ],
    { },
    TestID -> "CloudOutage-TextResources-482626"
]

(* :!CodeAnalysis::EndBlock:: *)
