(* ::Section::Closed:: *)
(*Package Header*)
BeginPackage[ "Wolfram`Chatbook`Sandbox`" ];
Begin[ "`Private`" ];

(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::SuspiciousSessionSymbol:: *)

Needs[ "Wolfram`Chatbook`"           ];
Needs[ "Wolfram`Chatbook`CodeCheck`" ];
Needs[ "Wolfram`Chatbook`Common`"    ];

$ContextAliases[ "sp`" ] = "Wolfram`Chatbook`SandboxParsing`";
(* :!CodeAnalysis::Disable::UnexpectedLetterlikeCharacter:: *)
sp`\[FreeformPrompt];
sp`InlinedExpression;

(* TODO: This file is too large. We should split it up into multiple files, e.g.
    - Sandbox/Sandbox.wl
    - Sandbox/Configuration.wl
    - Sandbox/Evaluation.wl
    - Sandbox/Hints.wl
    - Sandbox/Kernels.wl
    - Sandbox/NaturalLanguageInput.wl
    - Sandbox/OutputFormatting.wl
    - Sandbox/Preprocessing.wl
    - Sandbox/Verification.wl
    - Sandbox/WolframLanguageToolEvaluate.wl
*)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Configuration*)
$CloudSessionMX            = None;
$SandboxKernel             = None;
$appendURIPrompt          := toolOptionValue[ "WolframLanguageEvaluator", "AppendURIPrompt"          ];
$includeDefinitions       := toolOptionValue[ "WolframLanguageEvaluator", "IncludeDefinitions"       ];
$sandboxEvaluationTimeout := toolOptionValue[ "WolframLanguageEvaluator", "EvaluationTimeConstraint" ];
$sandboxPingTimeout       := toolOptionValue[ "WolframLanguageEvaluator", "PingTimeConstraint"       ];
$evaluatorMethod          := toolOptionValue[ "WolframLanguageEvaluator", "Method"                   ];
$readPaths                := toolOptionValue[ "WolframLanguageEvaluator", "AllowedReadPaths"         ];
$writePaths               := toolOptionValue[ "WolframLanguageEvaluator", "AllowedWritePaths"        ];
$executePaths             := toolOptionValue[ "WolframLanguageEvaluator", "AllowedExecutePaths"      ];
$hintMethod               := toolOptionValue[ "WolframLanguageEvaluator", "HintMethod"               ];
$disabledHints            := toolOptionValue[ "WolframLanguageEvaluator", "DisabledHints"            ];
$appendRetryNotice        := ! promptCacheOptimizationQ @ $ChatHandlerData[ "ChatNotebookSettings" ];
$cloudEvaluatorLocation    = "/Chatbook/Tools/WolframLanguageEvaluator/Evaluate";
$cloudLineNumber           = 1;
$sandboxMemoryConstraint   = Automatic;
$maxSandboxMessages        = 10;
$maxMessageParameterLength = 100;
$toolOutputPageWidth       = 100;
$kernelQuit                = False;
$verifiedResult            = True;
$segmentLine               = Missing[ "NotAvailable" ];
$requestedLine             = Automatic;
$evaluationCells           = False; (* whether the "Cells" property is requested (see the Cells section) *)
$segmentCells              = None;  (* the bag of the cells of the segment that is being evaluated *)
$plainEvaluationCells      = False; (* whether Message and Print cells are made as plain data (see the Cells section) *)

(* Code that the AI folded with IconizedObject (see "CodeFolding" in Prompting.wl) is unwrapped before it's evaluated.
   This applies to the evaluator tool, but not to `WolframLanguageToolEvaluate`: its callers (e.g. the MCP server)
   haven't been told to fold code, so their code is evaluated as it was written. *)
$unwrapFoldedCode = True;

(* Tests for expressions that lose their initialized status when sending over a link: *)
$initializationTests = Join[

    (* Pattern matching: *)
    HoldComplete @@ Cases[
        HoldComplete[
            _AstroPosition? Astronomy`AstroPositionQ,
            _ChatObject? System`Private`HoldNoEntryQ,
            _Dataset? System`Private`HoldNoEntryQ,
            _Rational? AtomQ
        ],
        p_ :> Function[ Null, MatchQ[ Unevaluated @ #, p ], HoldAllComplete ]
    ],

    (* Test functions that need to hold their argument: *)
    HoldComplete @@ Cases[
        HoldComplete[
            AudioQ,
            BoundaryMeshRegionQ,
            DateObjectQ,
            GraphQ,
            MeshRegionQ,
            SparseArrayQ,
            TimeObjectQ,
            TreeQ,
            VideoQ
        ],
        q_ :> Function[ Null, q @ Unevaluated @ #, HoldAllComplete ]
    ],

    (* Test functions that already hold: *)
    HoldComplete[
        StructuredArray`HeldStructuredArrayQ
    ]
];

$sandboxKernelCommandLine := StringRiffle @ {
    ToString[
        If[ $OperatingSystem === "Windows",
            FileNameJoin @ { $InstallationDirectory, "WolframKernel" },
            First @ $CommandLine
        ],
        InputForm
    ],
    "-wstp",
    "-noicon",
    "-noinit",
    "-pacletreadonly",
    "-run",
    "ChatbookSandbox" <> ToString @ $ProcessID
};

$$outputForm := $$outputForm = Alternatives @@ $OutputForms;

$nlpData = <| |>;

$$simpleTemplateBoxName = Alternatives[
    "DateObject",
    "Entity",
    "EntityClass",
    "EntityProperty",
    "Quantity",
    "QuantityMixedUnit1",
    "QuantityMixedUnit2",
    "QuantityMixedUnit3",
    "QuantityMixedUnit4",
    "QuantityMixedUnit5",
    "QuantityMixedUnit6",
    "QuantityPostfix",
    "QuantityPrefix"
];

$$holdFormH = (HoldForm|HoldCompleteForm);

$$probableFailure = Alternatives[
    $Aborted,
    $Canceled,
    $Failed,
    _Failure,
    _Missing
];

$$pathItem = _String | $$unspecified | ParentList | All | None | _Hold | _HoldComplete | _HoldCompleteForm;
$$pathSpec = $$pathItem | { $$pathItem... };

$collectedEvaluatorHints = None;

(* The hint for expression URIs isn't applicable to all environments (e.g. MCP server).
   To avoid breaking other code that relies on `WolframLanguageToolEvaluate`, we disable it by default.
   Note that this only applies when using `WolframLanguageToolEvaluate` as the entry point for evaluator calls.
   Built-in Chatbook tools rely on $DefaultToolOptions for defaults, so this won't apply to them. *)
$defaultDisabledHints = { "ExpressionURI" };

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Messages*)
Chatbook::InvalidEvaluatorCode     = "Invalid evaluator code: `1`.";
Chatbook::InvalidEvaluatorProperty = "Invalid evaluator property: `1`.";

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*WolframLanguageToolEvaluate*)
WolframLanguageToolEvaluate // beginDefinition;

WolframLanguageToolEvaluate // Options = {
    "AllowedExecutePaths"   -> Automatic,
    "AllowedReadPaths"      -> Automatic,
    "AllowedWritePaths"     -> Automatic,
    "AppendRetryNotice"     -> False,
    "AppendURIInstructions" -> True,
    "DisabledHints"         -> Automatic,
    "HintMethod"            -> Automatic,
    "IncludeDefinitions"    -> Automatic,
    "Line"                  -> Automatic,
    "MaxCharacterCount"     -> 10000,
    "MemoryConstraint"      -> Automatic,
    "Method"                -> Automatic,
    "PageWidth"             -> Infinity,
    "TimeConstraint"        -> 60
};

WolframLanguageToolEvaluate[ code_, opts: OptionsPattern[ ] ] :=
    catchMine @ WolframLanguageToolEvaluate[ Unevaluated @ code, "String", opts ];

WolframLanguageToolEvaluate[ code_? validCodeQ, property_? validPropertyQ, opts: OptionsPattern[ ] ] :=
    catchMine @ wolframLanguageToolEvaluate[
        code,
        property,
        optionsAssociation[ WolframLanguageToolEvaluate, opts ]
    ];

WolframLanguageToolEvaluate[ code_ /; ! validCodeQ @ code, property_, opts: OptionsPattern[ ] ] :=
    catchMine @ throwFailure[ "InvalidEvaluatorCode", HoldForm @ code ];

WolframLanguageToolEvaluate[ code_, property_ /; ! validPropertyQ @ property, opts: OptionsPattern[ ] ] :=
    catchMine @ throwFailure[ "InvalidEvaluatorProperty", HoldForm @ property ];

WolframLanguageToolEvaluate // endExportedDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*validCodeQ*)
validCodeQ // beginDefinition;
validCodeQ // Attributes = { HoldAllComplete };
validCodeQ[ code_String ] := StringQ @ code && ! StringMatchQ[ code, WhitespaceCharacter... ];
validCodeQ[ { __ } ] := True;
validCodeQ[ HoldComplete[ __ ] ] := True;
validCodeQ[ ___ ] := False;
validCodeQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*validPropertyQ*)
(* "Line" is the line number for the next input, which can be given as the "Line" option for the next evaluation.
   The "Line" option can also be None to evaluate without using a line number or recording In/Out history.
   "Cells" is HoldCompleteForm[{cell, ...}], the cells that a notebook gets when the code is evaluated in an input cell
   (see the Cells section). They are only made if the property is named, also not for All. *)
$$propertyName = "Packets"|"Result"|"SessionMX"|"String"|"Hints"|"Line"|"Cells";

validPropertyQ // beginDefinition;
validPropertyQ[ $$propertyName ] := True;
validPropertyQ[ All|Automatic ] := True;
validPropertyQ[ { $$propertyName... } ] := True;
validPropertyQ[ ___ ] := False;
validPropertyQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*wolframLanguageToolEvaluate*)
wolframLanguageToolEvaluate // beginDefinition;
wolframLanguageToolEvaluate // Attributes = { HoldFirst };

wolframLanguageToolEvaluate[ code_, property_, opts_Association ] := Enclose[
    Block[
        {
            $returnFullResult         = True,
            $unwrapFoldedCode         = False,
            $appendRetryNotice        = getOption[ "AppendRetryNotice"    , opts ],
            $appendURIInstructions    = getOption[ "AppendURIInstructions", opts ],
            $evaluatorMethod          = getOption[ "Method"               , opts ],
            $executePaths             = getOption[ "AllowedExecutePaths"  , opts ],
            $disabledHints            = getOption[ "DisabledHints"        , opts ],
            $hintMethod               = getOption[ "HintMethod"           , opts ],
            $includeDefinitions       = getOption[ "IncludeDefinitions"   , opts ],
            $readPaths                = getOption[ "AllowedReadPaths"     , opts ],
            $sandboxEvaluationTimeout = getOption[ "TimeConstraint"       , opts ],
            $sandboxMemoryConstraint  = getOption[ "MemoryConstraint"     , opts ],
            $toolOutputPageWidth      = getOption[ "PageWidth"            , opts ],
            $toolResultStringLength   = getOption[ "MaxCharacterCount"    , opts ],
            $writePaths               = getOption[ "AllowedWritePaths"    , opts ],
            $Line                     = getOption[ "Line"                 , opts ],
            (* An explicitly given line number (or None) is also applied to the evaluator kernel: *)
            $requestedLine            = Replace[ Lookup[ opts, "Line" ], Except[ _Integer|None ] :> Automatic ],
            $evaluationCells          = MemberQ[ Flatten @ { property }, "Cells" ]
        },
        getProperty[ sandboxEvaluate @ preprocessCodeForTool @ code, property ]
    ],
    throwInternalFailure
];

wolframLanguageToolEvaluate // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*getOption*)
getOption // beginDefinition;

getOption[ name_String, opts_Association ] := getOption[ name, Lookup[ opts, name ] ];

getOption[ "AppendRetryNotice", $$unspecified ] := False;
getOption[ "AppendRetryNotice", append: True|False ] := append;
getOption[ "AppendRetryNotice", append_ ] := throwFailure[ "InvalidOptionValue", "AppendRetryNotice", append ];

getOption[ "AppendURIInstructions", $$unspecified ] := True;
getOption[ "AppendURIInstructions", append: True|False ] := append;
getOption[ "AppendURIInstructions", append_ ] := throwFailure[ "InvalidOptionValue", "AppendURIInstructions", append ];

getOption[ "Method", $$unspecified ] := Automatic;
getOption[ "Method", method: "Cloud"|"Local"|"Session"|None ] := method;
getOption[ "Method", method_ ] := throwFailure[ "InvalidOptionValue", "Method", method ];

getOption[ "DisabledHints", $$unspecified ] := $defaultDisabledHints;
getOption[ "DisabledHints", hints: _String | { ___String } ] := Flatten @ { hints };
getOption[ "DisabledHints", None ] := { };
getOption[ "DisabledHints", All ] := All;
getOption[ "DisabledHints", hints_ ] := throwFailure[ "InvalidOptionValue", "DisabledHints", hints ];

getOption[ "HintMethod", $$unspecified ] := Automatic;
getOption[ "HintMethod", method: "Comment"|"Data"|"XML"|None ] := method;
getOption[ "HintMethod", method_ ] := throwFailure[ "InvalidOptionValue", "HintMethod", method ];

getOption[ "PageWidth", $$unspecified ] := $toolOutputPageWidth;
getOption[ "PageWidth", width: $$size ] := Floor @ width;
getOption[ "PageWidth", width_ ] := throwFailure[ "InvalidOptionValue", "PageWidth", width ];

getOption[ "MaxCharacterCount", $$unspecified ] := Infinity;
getOption[ "MaxCharacterCount", count_Integer? Positive ] := count;
getOption[ "MaxCharacterCount", All|Infinity ] := Infinity;
getOption[ "MaxCharacterCount", count_ ] := throwFailure[ "InvalidOptionValue", "MaxCharacterCount", count ];

getOption[ "TimeConstraint", $$unspecified ] := Infinity;
getOption[ "TimeConstraint", time: _Integer|_Real|_Rational ] /; time > 0 := time;
getOption[ "TimeConstraint", time: HoldPattern[ _Quantity ] ] /;
    Quiet @ TrueQ[ CompatibleUnitQ[ time, "Seconds" ] && timeConstraintSeconds @ time > 0 ] := timeConstraintSeconds @ time;
getOption[ "TimeConstraint", Infinity ] := Infinity;
getOption[ "TimeConstraint", time_ ] := throwFailure[ "InvalidOptionValue", "TimeConstraint", time ];

(* Automatic is resolved in the evaluator kernel, since that's where the memory is used: *)
getOption[ "MemoryConstraint", $$unspecified ] := Automatic;
getOption[ "MemoryConstraint", bytes_Integer? Positive ] := Min[ bytes, Developer`$MaxMachineInteger ];
getOption[ "MemoryConstraint", Infinity ] := Infinity;
getOption[ "MemoryConstraint", bytes_ ] := throwFailure[ "InvalidOptionValue", "MemoryConstraint", bytes ];

getOption[ "Line", $$unspecified ] := $Line;
getOption[ "Line", line_Integer? Positive ] := line;
getOption[ "Line", None ] := $Line;
getOption[ "Line", line_ ] := throwFailure[ "InvalidOptionValue", "Line", line ];

getOption[ "IncludeDefinitions", $$unspecified ] := $includeDefinitions;
getOption[ "IncludeDefinitions", include: True|False ] := include;
getOption[ "IncludeDefinitions", include_ ] := throwFailure[ "InvalidOptionValue", "IncludeDefinitions", include ];

getOption[ "AllowedReadPaths"   , paths_ ] := getAllowedPaths[ "AllowedReadPaths"   , paths ];
getOption[ "AllowedWritePaths"  , paths_ ] := getAllowedPaths[ "AllowedWritePaths"  , paths ];
getOption[ "AllowedExecutePaths", paths_ ] := getAllowedPaths[ "AllowedExecutePaths", paths ];

getOption // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*getAllowedPaths*)
getAllowedPaths // beginDefinition;
getAllowedPaths[ name_, $$unspecified ] := $DefaultToolOptions[ "WolframLanguageEvaluator", name ];
getAllowedPaths[ name_, paths: $$pathSpec ] := paths;
getAllowedPaths[ name_String, paths_ ] := throwFailure[ "InvalidOptionValue", name, paths ];
getAllowedPaths // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*getProperty*)
getProperty // beginDefinition;
getProperty[ as_Association, property_String ] := Lookup[ as, property ];
getProperty[ as_Association, All|Automatic ] := as;
getProperty[ as_Association, properties_List ] := AssociationMap[ getProperty[ as, # ] &, properties ];
getProperty // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*preprocessCodeForTool*)
preprocessCodeForTool // beginDefinition;
preprocessCodeForTool // Attributes = { HoldAllComplete };

preprocessCodeForTool[ code: _String | _HoldComplete ] :=
    code;

preprocessCodeForTool[ code_List ] := Enclose[
    StringJoin @ ConfirmMatch[ makeInlineExpressionString /@ Unevaluated @ code, { __String }, "Inlined" ],
    throwInternalFailure
];

preprocessCodeForTool // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeInlineExpressionString*)
makeInlineExpressionString // beginDefinition;
makeInlineExpressionString // Attributes = { HoldAllComplete };

makeInlineExpressionString[ fragment_String ] :=
    fragment;

makeInlineExpressionString[ expr_ ] := Enclose[
    Module[ { link, key },
        link = ConfirmBy[ MakeExpressionURI @ Unevaluated @ expr, StringQ, "Link" ];
        key = ConfirmBy[ expressionURIKey @ link, StringQ, "Key" ];
        "InlinedExpression[\"attachment://" <> key <> "\"]"
    ],
    throwInternalFailure
];

makeInlineExpressionString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*SandboxLinguisticAssistantData*)
SandboxLinguisticAssistantData // beginDefinition;
SandboxLinguisticAssistantData[ query_String ] := catchMine @ SandboxLinguisticAssistantData[ query, _ ];
SandboxLinguisticAssistantData[ query_String, patt_ ] := catchMine @ sandboxLinguisticAssistantData[ query, patt ];
SandboxLinguisticAssistantData // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*sandboxLinguisticAssistantData*)
sandboxLinguisticAssistantData // beginDefinition;

sandboxLinguisticAssistantData[ query_String, patt_ ] :=
    sandboxLinguisticAssistantData[ query, patt, $nlpData[ query ] ];

sandboxLinguisticAssistantData[ query_String, patt_, _Missing ] := (
    parseControlEquals[ query, patt ];
    $nlpData[ query, HoldPattern @ patt ]
);

sandboxLinguisticAssistantData[ query_String, patt_, data_Association ] :=
    sandboxLinguisticAssistantData[ query, patt, data, data[ HoldPattern[ patt ] ] ];

sandboxLinguisticAssistantData[ query_String, patt_, _Association, _Missing ] := (
    parseControlEquals[ query, patt ];
    $nlpData[ query, HoldPattern @ patt ]
);

sandboxLinguisticAssistantData[ query_String, patt_, _Association, data_Association ] :=
    data;

sandboxLinguisticAssistantData // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Kernel Management*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Get Kernel*)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*getSandboxKernel*)
getSandboxKernel // beginDefinition;
getSandboxKernel[ ] := Quiet[ getSandboxKernel @ Select[ Links[ ], sandboxKernelQ ], { LinkObject::linkd, LinkObject::linkn } ];
getSandboxKernel[ { other__LinkObject, kernel_ } ] := (Scan[ LinkClose, { other } ]; getSandboxKernel @ { kernel });
getSandboxKernel[ { kernel_LinkObject } ] := checkSandboxKernel @ kernel;
getSandboxKernel[ { } ] := startSandboxKernel[ ];
getSandboxKernel // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Kernel Status*)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*sandboxKernelQ*)
sandboxKernelQ[ LinkObject[ cmd_String, ___ ] ] := StringContainsQ[ cmd, "ChatbookSandbox" <> ToString @ $ProcessID ];
sandboxKernelQ[ ___ ] := False;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*checkSandboxKernel*)
checkSandboxKernel // beginDefinition;
(* Only reuse the kernel that startSandboxKernel finished setting up. A link to a kernel that was never set up can be
   left open if startup was interrupted, e.g. by an abort: *)
checkSandboxKernel[ kernel_LinkObject ] /; kernel === $SandboxKernel && IntegerQ @ pingSandboxKernel @ kernel := kernel;
checkSandboxKernel[ kernel_LinkObject ] := startSandboxKernel[ ];
checkSandboxKernel // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*pingSandboxKernel*)
pingSandboxKernel // beginDefinition;

pingSandboxKernel[ kernel_LinkObject ] := Enclose[
    Module[ { uuid, return },

        uuid   = createUUID[ ];
        return = $Failed;

        ConfirmMatch[
            TimeConstrained[
                While[ LinkReadyQ @ kernel, LinkRead @ kernel ],
                $sandboxPingTimeout,
                $TimedOut
            ],
            Except[ $TimedOut ],
            "InitialLinkRead"
        ];

        With[ { id = uuid }, LinkWrite[ kernel, Unevaluated @ EvaluatePacket @ { id, $ProcessID } ] ];

        ConfirmMatch[
            TimeConstrained[
                (* LinkRead gives $Failed and then stays unevaluated once the link has closed, so there's no reply to wait for: *)
                While[ ! MatchQ[ return = LinkRead @ kernel, ReturnPacket @ { uuid, _ } | $Failed | _LinkRead ] ],
                $sandboxPingTimeout,
                $TimedOut
            ],
            Except[ $TimedOut ],
            "LinkReadReturn"
        ];

        ConfirmBy[
            Replace[ return, ReturnPacket @ { _, pid_ } :> pid ],
            IntegerQ,
            "ProcessID"
        ]
    ] // LogChatTiming[ "PingSandboxKernel" ]
];

pingSandboxKernel // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*$currentLineNumber*)
$currentLineNumber := If[ $CloudEvaluation, $cloudLineNumber, getCurrentLineNumber[ ] ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*getCurrentLineNumber*)
getCurrentLineNumber // beginDefinition;

getCurrentLineNumber[ ] := getCurrentLineNumber @ getSandboxKernel[ ];

getCurrentLineNumber[ kernel_LinkObject ] := Enclose[
    Module[ { return },

        return = $Failed;

        LinkWrite[ kernel, Unevaluated @ EvaluatePacket @ $Line ];

        ConfirmMatch[
            TimeConstrained[
                While[ ! MatchQ[ return = LinkRead @ kernel, ReturnPacket[ _Integer ] ] ],
                $sandboxPingTimeout,
                $TimedOut
            ],
            Except[ $TimedOut ],
            "LinkReadReturn"
        ];

        ConfirmBy[
            Replace[ return, ReturnPacket[ n_Integer ] :> n ],
            IntegerQ,
            "LineNumber"
        ]
    ],
    throwInternalFailure
];

getCurrentLineNumber // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Start Kernel*)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*startSandboxKernel*)
startSandboxKernel // beginDefinition;

startSandboxKernel[ ] := Enclose[
    Module[ { kernel, readPaths, writePaths, executePaths, ready },

        Scan[ LinkClose, Select[ Links[ ], sandboxKernelQ ] ];

        kernel = LinkLaunch @ $sandboxKernelCommandLine;

        readPaths = makeReadPaths @ $readPaths;
        writePaths = makeWritePaths @ $writePaths;
        executePaths = makeExecutePaths @ $executePaths;

        (* This needs to cover all of the initialization, since LinkWrite blocks indefinitely if the process exits
           before connecting to the link. Allows for the two reads in initializeSandboxKernel to each take the limit. *)
        ready = TimeConstrained[
            initializeSandboxKernel[ kernel, readPaths, writePaths, executePaths ],
            2 * $sandboxPingTimeout,
            False
        ];

        If[ TrueQ @ ready,
            $SandboxKernel = kernel,
            Quiet @ LinkClose @ kernel;
            noSandboxKernelFailure[ ]
        ]
    ] // LogChatTiming[ "StartSandboxKernel" ],
    throwInternalFailure
];

startSandboxKernel // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*initializeSandboxKernel*)
initializeSandboxKernel // beginDefinition;

(* Gives True if the kernel is ready for evaluations. *)
initializeSandboxKernel[ kernel_LinkObject, read_, write_, execute_ ] := (
    (* Use StartProtectedMode instead of passing the -sandbox argument, since we need to initialize the FE first *)
    LinkWrite[
        kernel,
        Unevaluated @ EvaluatePacket[
            UsingFrontEnd @ Null;
            SetOptions[ First @ Streams[ "stdout" ], PageWidth -> Infinity ];
            Developer`StartProtectedMode[
                "Read"                -> read,
                "Write"               -> write,
                "Execute"             -> execute,
                "ResolveAllowedPaths" -> False (* Skip checking for existence of files for faster startup *)
            ]
        ]
    ];

    IntegerQ @ pingSandboxKernel @ kernel && resetSandboxKernelLine @ kernel
);

(* LinkLaunch failed: *)
initializeSandboxKernel[ $Failed, ___ ] := False;

initializeSandboxKernel // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*resetSandboxKernelLine*)
resetSandboxKernelLine // beginDefinition;

resetSandboxKernelLine[ kernel_LinkObject ] := (
    (* Reset line number and leave `In[1]:=` in the buffer *)
    LinkWrite[ kernel, Unevaluated @ EnterExpressionPacket[ $Line = 0 ] ];

    TimeConstrained[
        While[ ! MatchQ[ LinkRead @ kernel, _ReturnExpressionPacket ] ]; True,
        $sandboxPingTimeout,
        False
    ]
);

resetSandboxKernelLine // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeReadPaths*)
makeReadPaths // beginDefinition;
makeReadPaths[ spec_ ] := replaceAutoPath[ makePaths @ spec, $defaultReadPaths, "AllowedReadPaths" ];
makeReadPaths // endDefinition;

$defaultReadPaths := $defaultReadPaths = Select[
    {
        $InstallationDirectory,
        $TemporaryDirectory,
        FileNameJoin @ { $BaseDirectory, "Paclets" },
        FileNameJoin @ { $BaseDirectory, "Autoload", "PacletManager" },
        FileNameJoin @ { $UserBaseDirectory, "Paclets" },
        FileNameJoin @ { $UserBaseDirectory, "Autoload", "PacletManager" },
        FileNameJoin @ { $UserBaseDirectory, "ApplicationData" },
        FileNameJoin @ { $UserBaseDirectory, "Knowledgebase" },
        FileNameJoin @ { $UserBaseDirectory, "Logs" },
        SystemInformation[ "FrontEnd", "DocumentationInformation" ][ "Directory" ],
        ExpandFileName @ URL @ $LocalBase
    },
    StringQ
];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeWritePaths*)
makeWritePaths // beginDefinition;
makeWritePaths[ spec_ ] := replaceAutoPath[ makePaths @ spec, $defaultWritePaths, "AllowedWritePaths" ];
makeWritePaths // endDefinition;

$defaultWritePaths := $defaultWritePaths = Select[
    {
        $TemporaryDirectory,
        FileNameJoin @ { $BaseDirectory, "Paclets" },
        FileNameJoin @ { $BaseDirectory, "Autoload", "PacletManager" },
        FileNameJoin @ { $UserBaseDirectory, "Paclets" },
        FileNameJoin @ { $UserBaseDirectory, "Autoload", "PacletManager" },
        FileNameJoin @ { $UserBaseDirectory, "ApplicationData", "CloudObject", "Authentication" },
        FileNameJoin @ { $UserBaseDirectory, "ApplicationData", "Parallel", "Preferences" },
        FileNameJoin @ { $UserBaseDirectory, "ApplicationData", "Credentials" },
        FileNameJoin @ { $UserBaseDirectory, "ApplicationData", "Astro" },
        FileNameJoin @ { $UserBaseDirectory, "ApplicationData", "Wolfram", "AgentTools" },
        FileNameJoin @ { $UserBaseDirectory, "Knowledgebase" },
        FileNameJoin @ { $UserBaseDirectory, "Logs" },
        FileNameJoin @ { ExpandFileName @ URL @ $LocalBase, "Resources" }
    },
    StringQ
];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeExecutePaths*)
makeExecutePaths // beginDefinition;
makeExecutePaths[ spec_ ] := replaceAutoPath[ makePaths @ spec, $defaultExecutePaths, "AllowedExecutePaths" ];
makeExecutePaths // endDefinition;

$defaultExecutePaths := $defaultExecutePaths = Select[
    {
        FileNameJoin @ { $InstallationDirectory, "SystemFiles", "Links" },
        FileNameJoin @ { $InstallationDirectory, "SystemFiles", "Libraries" },
        FileNameJoin @ { $InstallationDirectory, "SystemFiles", "Components" },
        FileNameJoin @ { $InstallationDirectory, "SystemFiles", "Java", $SystemID },
        FileNameJoin @ { $InstallationDirectory, "SystemFiles", "Converters", "Binaries", $SystemID },
        FileNameJoin @ { $InstallationDirectory, "SystemFiles", "Autoload", "PacletManager", "LibraryResources" },
        Switch[ $OperatingSystem,
                "Windows", FileNameJoin @ { $InstallationDirectory, "WolframKernel.exe" },
                "MacOSX" , FileNameJoin @ { $InstallationDirectory, "MacOS", "WolframKernel" },
                "Unix"   , FileNameJoin @ { $InstallationDirectory, "Executables", "wolfram" }
        ],
        FileNameJoin @ { $BaseDirectory, "Paclets" },
        FileNameJoin @ { $UserBaseDirectory, "Paclets" }
    },
    StringQ
];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*replaceAutoPath*)
replaceAutoPath // beginDefinition;
replaceAutoPath // Attributes = { HoldRest };

replaceAutoPath[ paths_, default_, inherit_String ] :=
    DeleteDuplicates @ Flatten @ Replace[
        DeleteDuplicates @ Flatten @ { paths },
        {
            Automatic :> default,
            Inherited|ParentList :> Replace[
                makePaths @ $DefaultToolOptions[ "WolframLanguageEvaluator", inherit ],
                Automatic :> default
            ]
        },
        { 1 }
    ];

replaceAutoPath // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makePaths*)
makePaths // beginDefinition;
makePaths[ All ] := If[ $OperatingSystem === "Windows", # <> ":\\" & /@ CharacterRange[ "A", "Z" ], "/" ];
makePaths[ None ] := { };
makePaths[ paths_List ] := DeleteDuplicates @ Flatten[ makePaths /@ Flatten @ paths ];
makePaths[ path_String ] := path;
makePaths[ h: _Hold|_HoldComplete|_HoldCompleteForm ] := makePaths @ ReleaseHold @ h;
makePaths[ ParentList|Inherited ] := ParentList;
makePaths[ $$unspecified ] := Automatic;
makePaths // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Hints*)
$hintData = <| |>;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Retry*)
$hintData[ "Retry" ] = <|
    "Grouped" -> False
|>;

$hintData[ "Retry", "Template" ] = "\
IMPORTANT! If this tool call failed to provide the desired result for any reason, \
you MUST write /retry before making the next tool call.";

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*UndefinedSymbols*)
$hintData[ "UndefinedSymbols" ] = <|
    "Grouped" -> False
|>;

$hintData[ "UndefinedSymbols", "Template" ] = StringTemplate[ "Warning: Global `Symbols` undefined.`Search`" ];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*NaturalLanguage*)
$hintData[ "NaturalLanguage" ] = <|
    "Grouped" -> False
|>;

$hintData[ "NaturalLanguage", "Template" ] = StringTemplate[ "\
Messages involving `1` were generated. \
Try using natural language input (\[FreeformPrompt][\"query\"]) to get the correct expression instead." ];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Messages*)
$hintData[ "Messages" ] = <|
    "Grouped" -> False
|>;

$hintData[ "Messages", "Template" ] = "\
Messages were generated which may indicate errors. Use the documentation searcher tool to find solutions.";

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*ExpressionURI*)
(* How to use the expression URIs of a result (the "ExpressionURIs" base prompt component, which comes with the URIs,
   says what URIs are). The hint gets the URIs one per line (see expressionURIHint): *)
$hintData[ "ExpressionURI" ] = <|
    "Grouped"       -> True,
    "ItemTemplate"  -> "`1`",
    "ItemSeparator" -> "\n"
|>;

$hintData[ "ExpressionURI", "Template" ] = TemplateObject @ TemplateExpression @ expressionURIHint @ TemplateSlot[ 1 ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*expressionURIHint*)
(* A URI can stand for a part of the output, so the hint speaks of "the corresponding expression". Up to three URIs are
   named in sentences, and more are listed: *)
expressionURIHint // beginDefinition;

expressionURIHint[ uris_String ] := expressionURIHint @ StringSplit[ uris, "\n" ];

expressionURIHint[ { uri_String } ] := "\
Write ![label](" <> uri <> ") in your response to show the corresponding expression to the user, \
and <!" <> uri <> "!> in evaluator inputs or WL code blocks to use it as an expression.";

expressionURIHint[ uris: { _String, _String } | { _String, _String, _String } ] := StringJoin[
    "Write ", orList[ "![label](" <> # <> ")" & /@ uris ],
    " in your response to show the corresponding expression to the user.\n",
    "Write ", orList[ "<!" <> # <> "!>" & /@ uris ],
    " in evaluator inputs or WL code blocks to use it as an expression."
];

expressionURIHint[ uris: { __String } ] := StringJoin[
    "Write any of the following in your response to show the corresponding expression to the user:\n\n",
    StringRiffle[ "![label](" <> # <> ")" & /@ uris, "\n" ],
    "\n\nWrite any of the following in evaluator inputs or WL code blocks to use it as an expression:\n\n",
    StringRiffle[ "<!" <> # <> "!>" & /@ uris, "\n" ]
];

expressionURIHint // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*orList*)
orList // beginDefinition;
orList[ { a_String, b_String } ] := a <> " or " <> b;
orList[ { a_String, b_String, c_String } ] := a <> ", " <> b <> ", or " <> c;
orList // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*addEvaluatorHint*)
addEvaluatorHint // beginDefinition;

(* Do nothing when hints are globally disabled: *)
addEvaluatorHint[ ___ ] /; $hintMethod === None || $disabledHints === All := Null;

(* Do nothing when the specified hint is disabled: *)
addEvaluatorHint[ name_String, ___ ] /; MemberQ[ $disabledHints, name ] := Null;

(* Add hint with no arguments: *)
addEvaluatorHint[ name_String ] :=
    Internal`StuffBag[
        $collectedEvaluatorHints,
        <|
            "Name"      -> name,
            "Arguments" -> { }
        |>
    ];

(* Add hint with arguments: *)
addEvaluatorHint[ name_String, args: _List|_Association ] :=
    Internal`StuffBag[
        $collectedEvaluatorHints,
        <|
            "Name"      -> name,
            "Arguments" -> args
        |>
    ];

(* Conform hint arguments to a list: *)
addEvaluatorHint[ name_String, other__ ] :=
    addEvaluatorHint[ name, { other } ];

addEvaluatorHint // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*includeEvaluatorHints*)
includeEvaluatorHints // beginDefinition;

includeEvaluatorHints[ result_ ] :=
    includeEvaluatorHints[ result, $hintMethod, getCollectedHints[ ] ];

includeEvaluatorHints[ result_String, Automatic, hints_ ] :=
    includeEvaluatorHints[ result, "XML", hints ];

includeEvaluatorHints[ result_String, "XML"    , hints_ ] := appendXMLHints[ result, hints ];
includeEvaluatorHints[ result_String, "Comment", hints_ ] := appendCommentHints[ result, hints ];
includeEvaluatorHints[ result_String, "Data"   , hints_ ] := result;

includeEvaluatorHints[ None, method_, hints_ ] := Missing[ "NotAvailable" ];

includeEvaluatorHints[ result_, None, hints_ ] := result;

includeEvaluatorHints[ as_Association, method_, hints: _List|None ] := DeleteMissing @ <|
    as,
    "Hints"  -> hints,
    "String" -> includeEvaluatorHints[ Lookup[ as, "String", None ], method, hints ]
|>;

includeEvaluatorHints // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*getCollectedHints*)
getCollectedHints // beginDefinition;

getCollectedHints[ ] := getCollectedHints @ $hintMethod;
getCollectedHints[ None ] := None;

getCollectedHints[ method_ ] := Enclose[
    Catch @ Module[ { hints, grouped, flat },
        hints = ConfirmMatch[
            DeleteDuplicates @ Internal`BagPart[ $collectedEvaluatorHints, All ],
            { ___Association },
            "Hints"
        ];
        If[ hints === { }, Throw @ { } ];

        grouped = GroupBy[ hints, Lookup[ "Name" ] ];

        flat = ConfirmMatch[
            Flatten @ KeyValueMap[ addHintContent, grouped ],
            { KeyValuePattern[ "Content" -> _String ].. },
            "Flat"
        ];

        DeleteDuplicatesBy[ flat, Lookup[ "Content" ] ]
    ],
    throwInternalFailure
];

getCollectedHints // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*addHintContent*)
addHintContent // beginDefinition;

addHintContent[ name_String, hints_List ] :=
    addHintContent[ name, hints, $hintData[ name ] ];

addHintContent[ name_String, hints_List, hintData_Association ] :=
    addHintContent[ name, hints, hintData, TrueQ @ hintData[ "Grouped" ] ];

(* Grouped hints have a main template and a per-item template.
   These hints are combined into a single hint with per-item templating being used to generate the
   argument for the main template. *)
addHintContent[ name_String, hints: { __Association }, hintData_Association, True ] := Enclose[
    Module[ { mainTemplate, itemTemplate, itemArguments, items, separator, itemContent, content },
        mainTemplate = ConfirmMatch[ hintData[ "Template" ], _String|_TemplateObject, "Template" ];
        itemTemplate = ConfirmMatch[ hintData[ "ItemTemplate" ], _String|_TemplateObject, "ItemTemplate" ];
        itemArguments = ConfirmMatch[ Lookup[ hints, "Arguments" ], { (_List|_Association).. }, "ItemArguments" ];
        items = ConfirmMatch[ TemplateApply[ itemTemplate, # ] & /@ itemArguments, { __String }, "Items" ];
        separator = ConfirmMatch[ hintData[ "ItemSeparator" ], _String, "ItemSeparator" ];
        itemContent = ConfirmBy[ StringRiffle[ items, separator ], StringQ, "ItemContent" ];
        content = ConfirmBy[ TemplateApply[ mainTemplate, itemContent ], StringQ, "Content" ];
        <| "Name" -> name, "Content" -> content, "Arguments" -> itemArguments |>
    ],
    throwInternalFailure
];

(* Non-grouped hints have a single template that is applied to each hint. *)
addHintContent[ name_String, hints: { __Association }, hintData_Association, False ] := Enclose[
    Module[ { template },
        template = ConfirmMatch[ hintData[ "Template" ], _String|_TemplateObject, "Template" ];
        ConfirmAssert[ AllTrue[ hints, KeyExistsQ[ "Arguments" ] ], "ArgumentsCheck" ];
        <|
            #,
            "Content" -> ConfirmBy[ TemplateApply[ template, #Arguments ], StringQ, "Content" ]
        |> & /@ hints
    ],
    throwInternalFailure
];

addHintContent // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*appendXMLHints*)
appendXMLHints // beginDefinition;

appendXMLHints[ result_String, { } ] := result;

appendXMLHints[ result_String, hints: { __Association } ] := Enclose[
    Module[ { content, parts },
        content = DeleteDuplicates @ ConfirmMatch[
            Cases[ hints, KeyValuePattern[ "Content" -> s_ ] :> s ],
            { __String },
            "Content"
        ];

        parts = ConfirmMatch[ TemplateApply[ $xmlHintTemplate, # ] & /@ content, { __String }, "Parts" ];

        ConfirmBy[
            TemplateApply[ $xmlHintsTemplate, { result, StringRiffle[ parts, "\n" ] } ],
            StringQ,
            "Result"
        ]
    ],
    throwInternalFailure
];

appendXMLHints // endDefinition;


$xmlHintsTemplate = "`1`\n\n<system-hints>\n`2`\n</system-hints>";
$xmlHintTemplate  = "<hint>\n`1`\n</hint>";

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*appendCommentHints*)
appendCommentHints // beginDefinition;

appendCommentHints[ result_String, { } ] := result;

appendCommentHints[ result_String, hints: { __Association } ] := Enclose[
    Module[ { content },
        content = DeleteDuplicates @ ConfirmMatch[
            Cases[ hints, KeyValuePattern[ "Content" -> s_ ] :> s ],
            { __String },
            "Content"
        ];

        ConfirmBy[
            TemplateApply[ $commentHintsTemplate, { result, StringRiffle[ content, "\n\n" ] } ],
            StringQ,
            "Result"
        ]
    ],
    throwInternalFailure
];

appendCommentHints // endDefinition;


$commentHintsTemplate = "`1`\n\n(* `2` *)";

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Evaluate*)

(* Code is evaluated the way an interactive kernel session would evaluate it: each top-level expression is a separate
   input that is parsed in the evaluator kernel right before it's evaluated, so earlier inputs can affect how later
   ones are parsed (e.g. by loading packages or changing $Context). Each input gets its own line number and output. *)
$$sandboxInput = KeyValuePattern @ { "Segments" -> { __Association }, "Definitions" -> _ };

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*sandboxEvaluate*)
sandboxEvaluate // beginDefinition;

sandboxEvaluate[ eval_ ] :=
    Block[
        {
            $kernelQuit              = False,
            $verifiedResult          = True,
            $collectedEvaluatorHints = Internal`Bag[ ]
        },
        includeEvaluatorHints @ sandboxEvaluate0 @ eval
    ];

sandboxEvaluate // endDefinition;


sandboxEvaluate0 // beginDefinition;

sandboxEvaluate0[ KeyValuePattern[ "code" -> code_ ] ] := sandboxEvaluate0 @ code;
sandboxEvaluate0[ code_String ] := sandboxEvaluate0 @ toSandboxSegments @ code // LogChatTiming[ "SandboxEvaluate" ];
sandboxEvaluate0[ held_HoldComplete ] := sandboxEvaluate0 @ heldSandboxSegments @ held;
sandboxEvaluate0[ input: $$sandboxInput ] /; useCloudSandboxQ[ ] := cloudSandboxEvaluate @ input;
sandboxEvaluate0[ input: $$sandboxInput ] /; useSessionQ[ ] := sessionEvaluate @ input;
sandboxEvaluate0[ input: $$sandboxInput ] := localSandboxEvaluate @ input;

sandboxEvaluate0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*useCloudSandboxQ*)
useCloudSandboxQ // beginDefinition;
useCloudSandboxQ[ ] := useCloudSandboxQ @ $evaluatorMethod;
useCloudSandboxQ[ "Cloud" ] := True;
useCloudSandboxQ[ $$unspecified ] := TrueQ @ $CloudEvaluation;
useCloudSandboxQ[ _ ] := False;
useCloudSandboxQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*useSessionQ*)
useSessionQ // beginDefinition;
useSessionQ[ ] := useSessionQ @ $evaluatorMethod;
useSessionQ[ "Session"|None ] := True;
useSessionQ[ $$unspecified ] := False;
useSessionQ[ _ ] := False;
useSessionQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*evaluateSegments*)
evaluateSegments // beginDefinition;

(* Evaluates each segment in order using `evaluator`, which takes a segment program and returns a record association.
   Evaluation stops early if a segment times out, is aborted, or quits the kernel. *)
evaluateSegments[ segments: { __Association }, opts_Association, evaluator_ ] := Enclose[
    Module[ { deadline, initialization, line, records },

        deadline       = evaluationDeadline[ ];
        initialization = Lookup[ opts, "Initialization", HoldComplete @ Null ];
        line           = Lookup[ opts, "Line", Automatic ];
        records        = Internal`Bag[ ];

        Catch[
            Scan[
                Function[
                    segment,
                    Module[ { program, record },
                        program = ConfirmMatch[
                            makeSegmentProgram[
                                segment,
                                <|
                                    opts,
                                    "Initialization" -> initialization,
                                    "Line"           -> line,
                                    "TimeConstraint" -> remainingTime @ deadline
                                |>
                            ],
                            HoldComplete[ _ ],
                            "Program"
                        ];
                        (* Only the first segment needs to include initializations and set the line number: *)
                        initialization = HoldComplete @ Null;
                        If[ IntegerQ @ line, line = Automatic ];
                        record = ConfirmBy[ evaluator @ program, AssociationQ, "Record" ];
                        Internal`StuffBag[ records, record ];
                        If[ stopSegmentsQ @ record, Throw[ Null, $stopSegments ] ]
                    ]
                ],
                segments
            ],
            $stopSegments
        ];

        Internal`BagPart[ records, All ]
    ],
    throwInternalFailure
];

evaluateSegments // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*stopSegmentsQ*)
stopSegmentsQ // beginDefinition;
stopSegmentsQ[ _ ] /; TrueQ @ $kernelQuit := True;
stopSegmentsQ[ KeyValuePattern[ "Result" -> HoldComplete[ KeyValuePattern[ "Stop" -> stop_ ] ] ] ] := StringQ @ stop;
stopSegmentsQ[ _ ] := False;
stopSegmentsQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*evaluationDeadline*)
evaluationDeadline // beginDefinition;
evaluationDeadline[ ] := evaluationDeadline @ timeConstraintSeconds @ $sandboxEvaluationTimeout;
evaluationDeadline[ Infinity ] := Infinity;
evaluationDeadline[ seconds_? Positive ] := AbsoluteTime[ ] + seconds;
evaluationDeadline // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*remainingTime*)
remainingTime // beginDefinition;
remainingTime[ Infinity ] := Infinity;
remainingTime[ deadline_? NumberQ ] := Max[ 0.01, deadline - AbsoluteTime[ ] ];
remainingTime // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*timeConstraintSeconds*)
timeConstraintSeconds // beginDefinition;
timeConstraintSeconds[ t_? NumberQ ] := t;
timeConstraintSeconds[ q: HoldPattern[ _Quantity ] ] := QuantityMagnitude @ UnitConvert[ q, "Seconds" ];
timeConstraintSeconds[ _ ] := Infinity;
timeConstraintSeconds // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Local*)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*localSandboxEvaluate*)
localSandboxEvaluate // beginDefinition;

localSandboxEvaluate[ input: $$sandboxInput ] := Enclose[
    Module[ { kernel, init, records, final },

        $lastSandboxMethod     = "Local";
        $lastSandboxEvaluation = input;

        kernel = ConfirmMatch[ getSandboxKernel[ ], _LinkObject|_Failure, "GetKernel" ];
        init   = ConfirmMatch[ includeDefinitions @ input[ "Definitions" ], HoldComplete[ _ ], "Definitions" ];

        records = ConfirmMatch[
            evaluateSegments[
                input[ "Segments" ],
                <|
                    "History"         -> "Full",
                    "Initialization"  -> init,
                    "Line"            -> $requestedLine,
                    "MessagePrePrint" -> True
                |>,
                localSegmentEvaluate @ kernel
            ],
            { __Association },
            "Records"
        ];

        (* TODO: include prompting that explains how to use Out[n] to get previous results *)

        final = $lastSandboxResult = ConfirmBy[
            <| sandboxResultData @ records, "Line" -> nextLineNumber @ records |>,
            AssociationQ,
            "Result"
        ];

        If[ TrueQ @ $ChatNotebookEvaluation || TrueQ @ $returnFullResult,
            final,
            final[ "String" ]
        ]
    ],
    throwInternalFailure
];

localSandboxEvaluate // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*localSegmentEvaluate*)
localSegmentEvaluate // beginDefinition;

localSegmentEvaluate[ kernel_LinkObject ] := localSegmentEvaluate[ kernel, # ] &;

(* The evaluator kernel could not be started. As with a kernel quit, there's no output, only the failure message: *)
localSegmentEvaluate[ failure_Failure ] := Function[
    <|
        "Result"    -> stoppedSegmentResult[ failure, "KernelQuit" ],
        "OutputLog" -> { failure[ "Message" ] },
        "Packets"   -> { }
    |>
];

localSegmentEvaluate[ kernel_LinkObject, program_HoldComplete ] := Enclose[
    Module[ { null, packets, $sandboxTag, $timedOut, $linkClosed, result, initialized },

        ConfirmMatch[ linkWriteEvaluation[ kernel, program ], Null, "LinkWriteEvaluation" ];

        { null, { packets } } = ConfirmMatch[
            Reap[
                Sow[ Nothing, $sandboxTag ];
                TimeConstrained[
                    Quiet[
                        Check[
                            While[ ! MatchQ[ Sow[ readSandboxPacket @ kernel, $sandboxTag ], _ReturnPacket|$Failed ] ],
                            $linkClosed,
                            { LinkObject::linkd, LinkObject::linkn }
                        ],
                        { LinkObject::linkd, LinkObject::linkn }
                    ],
                    2 * $sandboxEvaluationTimeout,
                    $timedOut
                ],
                $sandboxTag
            ],
            { _, { _List } },
            "LinkRead"
        ];

        result = Which[
            null === $timedOut,
                stoppedSegmentResult[ timeConstraintFailure @ $sandboxEvaluationTimeout, "TimedOut" ],
            null === $linkClosed || MemberQ[ packets, $Failed ],
                $kernelQuit = True;
                stoppedSegmentResult[ kernelQuitFailure[ ], "KernelQuit" ],
            True,
                ConfirmMatch[ FirstCase[ packets, ReturnPacket[ h_HoldComplete ] :> h ], _HoldComplete, "Result" ]
        ];

        initialized = ConfirmMatch[ initializeExpressions @ result, HoldComplete[ _Association ], "Initialized" ];

        <|
            "Result"    -> initialized,
            "OutputLog" -> ConfirmMatch[ localOutputLog[ packets, initialized ], { ___String }, "OutputLog" ],
            "Packets"   -> DeleteCases[ packets, $Failed ]
        |>
    ],
    throwInternalFailure
];

localSegmentEvaluate // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*nextLineNumber*)
nextLineNumber // beginDefinition;

(* The evaluator kernel's line number after the last input, unless the kernel quit or stopped responding: *)
nextLineNumber[ { ___, KeyValuePattern[ "Result" -> HoldComplete @ KeyValuePattern[ "NextLine" -> n_Integer ] ] } ] :=
    n;

nextLineNumber[ _List ] :=
    Missing[ "NotAvailable" ];

nextLineNumber // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*readSandboxPacket*)
readSandboxPacket // beginDefinition;

(* Packets are read in a held form so that returned expressions are not evaluated in this kernel: *)
readSandboxPacket[ kernel_LinkObject ] :=
    readSandboxPacket @ LinkRead[ kernel, HoldComplete ];

readSandboxPacket[ HoldComplete[ ReturnPacket[ bytes_ByteArray ] ] ] :=
    ReturnPacket @ BinaryDeserialize[ bytes, HoldComplete ];

readSandboxPacket[ HoldComplete[ ReturnPacket[ result_ ] ] ] :=
    ReturnPacket @ HoldComplete @ result;

readSandboxPacket[ HoldComplete[ packet_ ] ] :=
    packet;

(* The link is no longer readable: *)
readSandboxPacket[ _ ] :=
    $Failed;

readSandboxPacket // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*stoppedSegmentResult*)
stoppedSegmentResult // beginDefinition;

stoppedSegmentResult[ failure_, stop_String ] :=
    With[
        {
            as = <|
                "Line"        -> None,
                "NextLine"    -> None,
                "Result"      -> HoldComplete @ failure,
                "Initialized" -> { },
                "Suppressed"  -> False,
                "Stop"        -> stop
            |>
        },
        HoldComplete @ as
    ];

stoppedSegmentResult // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*localOutputLog*)
localOutputLog // beginDefinition;

(* Converts the text packets written by the evaluator kernel into the same form as the session output log: *)
localOutputLog[ packets_List, HoldComplete[ KeyValuePattern @ { "Line" -> line_, "Stop" -> stop_ } ] ] :=
    Join[
        Replace[
            SequenceReplace[ packets, { _MessagePacket, TextPacket[ text_String ] } :> sandboxMessageText @ text ],
            {
                sandboxMessageText[ text_ ] :> StringTrim @ text,
                TextPacket[ text_String ] :> sandboxPrintText[ line, StringTrim[ text, "\n".. ] ],
                _ :> Nothing
            },
            { 1 }
        ],
        If[ stop === "KernelQuit", { "General::quit: " <> kernelQuitFailure[ ][ "Message" ] }, { } ]
    ];

localOutputLog // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*sandboxPrintText*)
sandboxPrintText // beginDefinition;
sandboxPrintText[ line_Integer, text_String ] := "During evaluation of In[" <> ToString @ line <> "]:= " <> text;
sandboxPrintText[ _, text_String ] := text;
sandboxPrintText // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Cloud*)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*cloudSandboxEvaluate*)
cloudSandboxEvaluate // beginDefinition;

cloudSandboxEvaluate[ input: $$sandboxInput ] := Enclose[
    Catch @ Module[ { api, programs, line, held, wxf, definitions, response, records, result },

        $lastSandboxMethod     = "Cloud";
        $lastSandboxEvaluation = input;

        api = ConfirmMatch[ getCloudEvaluatorAPI[ ], _CloudObject|_Failure, "CloudEvaluator" ];
        If[ FailureQ @ api, Throw @ cloudFailureResult @ api ];

        (* The cloud evaluator runs all segments in a single request, since the kernel state does not persist between
           requests. The cloud API applies the overall time constraint. *)
        programs = ConfirmMatch[
            makeSegmentProgram[
                #,
                <|
                    "History"         -> "Output",
                    "Line"            -> Replace[ $requestedLine, _Integer :> Automatic ],
                    "MessagePrePrint" -> True,
                    "TimeConstraint"  -> timeConstraintSeconds @ $sandboxEvaluationTimeout
                |>
            ] & /@ input[ "Segments" ],
            { HoldComplete[ _ ].. },
            "Programs"
        ];

        line = Replace[ $requestedLine, Except[ _Integer ] :> $cloudLineNumber ];
        held = ConfirmMatch[ makeCloudEvaluation[ programs, line ], HoldComplete[ _ ], "Evaluation" ];
        wxf = ConfirmBy[ BinarySerialize[ held, PerformanceGoal -> "Size" ], ByteArrayQ, "WXF" ];
        definitions = makeCloudDefinitionsWXF @ input[ "Definitions" ];

        (* TODO: figure out a way to handle kernel quitting like the desktop evaluator *)
        response = ConfirmMatch[
            URLExecute[
                HTTPRequest[
                    api,
                    <|
                        "Method" -> "POST",
                        "Body" -> {
                            "Evaluation" -> BaseEncode @ wxf,
                            "TimeConstraint" -> $sandboxEvaluationTimeout,
                            If[ ByteArrayQ @ definitions    , "Definitions" -> BaseEncode @ definitions    , Nothing ],
                            If[ ByteArrayQ @ $CloudSessionMX, "SessionMX"   -> BaseEncode @ $CloudSessionMX, Nothing ]
                        }
                    |>
                ],
                "WXF",
                TimeConstraint -> 2*$sandboxEvaluationTimeout
            ],
            KeyValuePattern[ (Rule|RuleDelayed)[ "Result", _HoldComplete|_Hold ] ] | _Failure,
            "Response"
        ];

        (* The raw failure includes the request, so it's replaced with a failure that only describes the problem: *)
        If[ FailureQ @ response, Throw @ cloudFailureResult @ cloudEvaluatorRequestFailure[ ] ];

        records = ConfirmMatch[ cloudSegmentRecords @ response, { __Association }, "Records" ];
        If[ $requestedLine =!= None, $cloudLineNumber = line + Length @ records ];

        result = ConfirmBy[ sandboxResultData @ records, AssociationQ, "Result" ];

        $lastSandboxResult = ConfirmBy[
            <| result, "Line" -> $cloudLineNumber, "SessionMX" -> setCloudSessionString @ response |>,
            AssociationQ,
            "Verified"
        ]
    ],
    throwInternalFailure
];

cloudSandboxEvaluate // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*cloudFailureResult*)
cloudFailureResult // beginDefinition;

(* The cloud evaluator could not be reached. As with a local kernel that could not be started, the failure is reported
   to the model as the result, instead of ending the chat with an internal failure. As with a kernel quit, there's no
   output, only the failure message: *)
cloudFailureResult[ failure_Failure ] := Enclose[
    $lastSandboxResult = ConfirmBy[
        <|
            sandboxResultData @ {
                <|
                    "Result"    -> stoppedSegmentResult[ failure, "KernelQuit" ],
                    "OutputLog" -> { failure[ "Message" ] },
                    "Packets"   -> { }
                |>
            },
            "Line" -> $cloudLineNumber
        |>,
        AssociationQ,
        "Result"
    ],
    throwInternalFailure
];

cloudFailureResult // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*cloudSegmentRecords*)
cloudSegmentRecords // beginDefinition;

cloudSegmentRecords[ response_Association ] :=
    cloudSegmentRecords[ response, Lookup[ response, "Result" ] ];

cloudSegmentRecords[ response_, (HoldComplete|Hold)[ results: { __Association } ] ] :=
    cloudSegmentRecord /@ results;

(* The evaluation failed as a whole (e.g. the cloud time constraint was exceeded): *)
cloudSegmentRecords[ response_, (HoldComplete|Hold)[ failure_ ] ] :=
    With[ { log = Flatten @ { response[ "OutputLog" ], response[ "MessagesText" ] } },
        {
            <|
                "Result"    -> stoppedSegmentResult[ failure, "Failed" ],
                "OutputLog" -> Select[ log, StringQ ],
                "Packets"   -> TextPacket /@ Select[ log, StringQ ]
            |>
        }
    ];

cloudSegmentRecords // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*cloudSegmentRecord*)
cloudSegmentRecord // beginDefinition;

cloudSegmentRecord[ KeyValuePattern @ { "Result" -> result_, "Prints" -> prints_, "Messages" -> messages_ } ] :=
    Module[ { initialized, line, log },
        initialized = initializeExpressions @ HoldComplete @ result;
        line = Replace[ initialized, HoldComplete[ KeyValuePattern[ "Line" -> n_ ] ] :> n ];
        log = Join[
            sandboxPrintText[ line, # ] & /@ Select[ Flatten @ { prints }, StringQ ],
            Select[ Flatten @ { messages }, StringQ ]
        ];
        <| "Result" -> initialized, "OutputLog" -> log, "Packets" -> TextPacket /@ log |>
    ];

cloudSegmentRecord // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*setCloudSessionString*)
setCloudSessionString // beginDefinition;
setCloudSessionString[ KeyValuePattern[ "SessionMX" -> mx_ ] ] := setCloudSessionString @ mx;
setCloudSessionString[ mx_ByteArray ] := $CloudSessionMX = mx;
setCloudSessionString[ s_String ] := setCloudSessionString @ ByteArray @ s;
setCloudSessionString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeCloudEvaluation*)
makeCloudEvaluation // beginDefinition;

(* A cloud kernel has $Notebooks True, so Echo would write its cells with CellPrint, and EvaluationData would not
   collect its text (GH#1942). When cells are requested, the hook of cellCapture prints the text instead. *)
makeCloudEvaluation[ programs: { HoldComplete[ _ ].. }, line_Integer ] :=
    makeCloudEvaluation[ programs, line, If[ TrueQ @ $evaluationCells, Identity, $withEchoPrint ] ];

makeCloudEvaluation[ programs: { HoldComplete[ _ ].. }, line_Integer, withEcho_ ] :=
    HoldComplete[
        $Line = line;
        withEcho @ Module[ { cloudResults = { } },
            Catch[
                Scan[
                    Function[
                        cloudProgram,
                        With[ { data = EvaluationData @ ReleaseHold @ cloudProgram },
                            AppendTo[
                                cloudResults,
                                <|
                                    "Result"   -> data[ "Result" ],
                                    "Prints"   -> data[ "OutputLog" ],
                                    "Messages" -> data[ "MessagesText" ]
                                |>
                            ];
                            If[ StringQ @ Quiet @ data[ "Result" ][ "Stop" ], Throw[ Null, "StopSegments" ] ]
                        ]
                    ],
                    programs
                ],
                "StopSegments"
            ];
            cloudResults
        ]
    ];

makeCloudEvaluation // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*getCloudEvaluatorAPI*)
getCloudEvaluatorAPI // beginDefinition;

getCloudEvaluatorAPI[ ] :=
    getCloudEvaluatorAPI @ CloudObject @ $cloudEvaluatorLocation;

getCloudEvaluatorAPI[ target: $$cloudObject ] :=
    Module[ { deployed },
        deployed = deployCloudEvaluator @ target;
        If[ validCloudEvaluatorQ @ deployed,
            getCloudEvaluatorAPI[ ] = deployed,
            getCloudEvaluatorAPI[ ] = Failure[
                "CloudEvaluatorUnavailable",
                <|
                    "MessageTemplate"   -> "No cloud evaluator available.",
                    "MessageParameters" -> { }
                |>
            ]
        ]
    ];

getCloudEvaluatorAPI // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*validCloudEvaluatorQ*)
validCloudEvaluatorQ // beginDefinition;

validCloudEvaluatorQ[ obj: $$cloudObject ] := MatchQ[
    URLExecute[ obj, { "Evaluation" -> BaseEncode @ BinarySerialize @ HoldComplete[ 1 + 1 ] }, "WXF" ],
    KeyValuePattern[ (Rule|RuleDelayed)[ "Result", HoldComplete[ 2 ] ] ]
];

validCloudEvaluatorQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*deployCloudEvaluator*)
deployCloudEvaluator // beginDefinition;

deployCloudEvaluator[ target: $$cloudObject ] :=
    CloudDeploy[
        APIFunction[
            {
                "Evaluation"     -> "String",
                "Definitions"    -> "String" -> None,
                "SessionMX"      -> "String" -> None,
                "TimeConstraint" -> "Number" -> $sandboxEvaluationTimeout
            },
            Function @ Module[ { file },

                (* Clear existing global symbols *)
                Remove[ "Global`*" ];

                (* Forward user definitions *)
                If[ StringQ @ #Definitions,
                    Language`ExtendedFullDefinition[ ] = BinaryDeserialize @ BaseDecode[ #Definitions ]
                ];

                (* Restore definitions from previous session *)
                file = FileNameJoin @ { $TemporaryDirectory, "Session.mx" };
                If[ StringQ @ #SessionMX,
                    BinaryWrite[ file, ByteArray[ #SessionMX ] ];
                    Close @ file;
                    Get @ file;
                ];

                (* Evaluate the input *)
                BinarySerialize[
                    Append[
                        EvaluationData[
                            HoldComplete @@ {
                                TimeConstrained[
                                    BinaryDeserialize[ BaseDecode[ #Evaluation ], ReleaseHold ],
                                    #TimeConstraint,
                                    Failure[
                                        "EvaluationTimeExceeded",
                                        <|
                                            "MessageTemplate"   -> "Evaluation exceeded the `1` second time limit.",
                                            "MessageParameters" -> { #TimeConstraint }
                                        |>
                                    ]
                                ]
                            }
                        ],
                        (* Save any new definitions as a session byte array *)
                        "SessionMX" -> (
                            DumpSave[ file, "Global`", "SymbolAttributes" -> False ];
                            ReadByteArray @ file
                        )
                    ],
                    PerformanceGoal -> "Size"
                ]
            ],
            "Binary"
        ],
        target,
        EvaluationPrivileges -> None,
        Permissions          -> "Private"
    ];

deployCloudEvaluator // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Session*)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*sessionEvaluate*)
sessionEvaluate // beginDefinition;

sessionEvaluate[ input: $$sandboxInput ] := Enclose[
    Module[ { records },

        $lastSandboxMethod     = "Session";
        $lastSandboxEvaluation = input;

        records = ConfirmMatch[
            evaluateSegments[
                input[ "Segments" ],
                (* The message handler of evaluationData makes the message cells (see the Cells section): *)
                <| "History" -> "Output", "Line" -> $requestedLine, "MessageCells" -> False |>,
                sessionSegmentEvaluate
            ],
            { __Association },
            "Records"
        ];

        If[ $WorkspaceChat, NotebookDelete @ Cells[ $evaluationNotebook, CellStyle -> "PrintTemporary" ] ];

        $lastSandboxResult = ConfirmBy[
            <|
                sandboxResultData @ records,
                "Line" -> Replace[ $Line, Except[ _Integer ] :> Missing[ "NotAvailable" ] ]
            |>,
            AssociationQ,
            "Result"
        ]
    ],
    throwInternalFailure
];

sessionEvaluate // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*sessionSegmentEvaluate*)
sessionSegmentEvaluate // beginDefinition;

sessionSegmentEvaluate[ program_HoldComplete ] := Enclose[
    Module[ { response, result, log },
        response = ConfirmBy[
            Block[ { $segmentLine = Missing[ "NotAvailable" ] },
                With[ { held = program }, evaluationData[ HoldComplete @@ { ReleaseHold @ held } ] ]
            ],
            AssociationQ,
            "Response"
        ];
        result = HoldComplete @@ ConfirmMatch[ Lookup[ response, "Result" ], _HoldComplete|_Hold, "Result" ];
        log    = ConfirmMatch[ Append[ response[ "OutputLog" ], kernelQuitText @ result ], { ___String }, "OutputLog" ];
        <|
            "Result"    -> ConfirmMatch[ result, HoldComplete[ _Association ], "Initialized" ],
            "OutputLog" -> log,
            "Packets"   -> TextPacket /@ log
        |>
    ],
    throwInternalFailure
];

sessionSegmentEvaluate // endDefinition;


(* What the output log says when the code quits the kernel (Exit or Quit), which is intercepted in Session
   evaluations (see catchEverything) *)
kernelQuitText // beginDefinition;

kernelQuitText[ HoldComplete[ KeyValuePattern[ "Result" -> HoldComplete[ kernelExit[ code_Integer ] ] ] ] ] :=
    "General::quit: The kernel quit unexpectedly during evaluation with exit code " <> ToString @ code <> ".";

kernelQuitText[ _ ] := Nothing;

kernelQuitText // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*initializeExpressions*)
initializeExpressions // beginDefinition;

initializeExpressions[ flat: HoldComplete @ Association @ OrderlessPatternSequence[ "Initialized" -> pos0_, ___ ] ] :=
    With[ { pos = { 1, Key[ "Result" ], ## } & @@@ pos0 },
        ReplacePart[ flat, Thread[ pos -> Extract[ flat, pos ] ] ]
    ];

(* The evaluation did not return a result association, e.g. due to an uncaught Throw: *)
initializeExpressions[ HoldComplete[ result_ ] ] :=
    With[ { line = $currentLineNumber },
        With[
            {
                as = <|
                    "Line"        -> line - 1,
                    "NextLine"    -> line,
                    "Result"      -> HoldComplete @ result,
                    "Initialized" -> { },
                    "Suppressed"  -> False,
                    "Stop"        -> None
                |>
            },
            HoldComplete @ as
        ]
    ];

initializeExpressions // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Input Segments*)

(* Code strings are split into top-level inputs (segments) using CodeParser, without creating any symbols in this
   kernel. Each segment's text is parsed later in the evaluator kernel. *)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*toSandboxSegments*)
toSandboxSegments // beginDefinition;

toSandboxSegments[ code_String ] := Enclose[
    Module[ { string, tree, segments },
        $lastSandboxString = code;
        { string, tree } = ConfirmMatch[ repairSandboxCode @ preprocessSandboxString @ code, { _String, _ }, "Repair" ];
        addToCache[ $normalizedSandboxStringCache, $maxNormalizedSandboxStringCacheSize, code, string ];
        segments = ConfirmMatch[ makeSandboxSegments[ string, tree ], { __Association }, "Segments" ];
        $lastSandboxExpression = <| "Segments" -> segments, "Definitions" -> codeSymbolNames @ tree |>
    ],
    throwInternalFailure
];

toSandboxSegments // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*heldSandboxSegments*)
heldSandboxSegments // beginDefinition;

heldSandboxSegments[ HoldComplete[ ] ] :=
    heldSandboxSegments @ HoldComplete @ Null;

heldSandboxSegments[ HoldComplete[ xs__, x_ ] ] :=
    heldSandboxSegments @ HoldComplete @ CompoundExpression[ xs, x ];

heldSandboxSegments[ held: HoldComplete[ _ ] ] := $lastSandboxExpression = <|
    "Segments"    -> { <| "Input" -> held |> },
    "Definitions" -> held
|>;

heldSandboxSegments // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Parsing*)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*parseSandboxCode*)
parseSandboxCode // beginDefinition;

parseSandboxCode[ code_String ] := (
    (* CodeParser is not included in the MX build, so it needs to be loaded at runtime: *)
    Needs[ "CodeParser`" -> None ];
    CodeParser`Abstract`Aggregate @ CodeParser`CodeConcreteParse[ code, "SourceConvention" -> "SourceCharacterIndex" ]
);

parseSandboxCode // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*syntaxErrorQ*)
syntaxErrorQ // beginDefinition;

(* Implicit Nulls (e.g. `f[x,]`) are represented by error nodes, but they are valid syntax: *)
$$syntaxErrorNode = Alternatives[
    CodeParser`ErrorNode[ Except[ Token`Error`InfixImplicitNull | Token`Error`PrefixImplicitNull ], _, _ ],
    _CodeParser`AbstractSyntaxErrorNode,
    _CodeParser`CallMissingCloserNode,
    _CodeParser`GroupMissingCloserNode,
    _CodeParser`GroupMissingOpenerNode,
    _CodeParser`SyntaxErrorNode,
    _CodeParser`UnterminatedGroupNeedsReparseNode,
    _CodeParser`UnterminatedTokenErrorNeedsReparseNode
];

syntaxErrorQ[ tree_ ] := ! FreeQ[ tree, $$syntaxErrorNode ];

syntaxErrorQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Repairs*)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*repairSandboxCode*)
repairSandboxCode // beginDefinition;

repairSandboxCode[ code_String ] :=
    repairSandboxCode[ code, parseSandboxCode @ code ];

repairSandboxCode[ code_String, tree_ ] /; ! syntaxErrorQ @ tree :=
    { code, tree };

repairSandboxCode[ code_String, tree_ ] := Catch[
    Scan[
        Function[
            repair,
            With[ { fixed = repair @ code },
                If[ StringQ @ fixed && fixed =!= code,
                    With[ { fixedTree = parseSandboxCode @ fixed },
                        If[ ! syntaxErrorQ @ fixedTree, Throw @ { fixed, fixedTree } ]
                    ]
                ]
            ]
        ],
        $sandboxCodeRepairs
    ];
    (* The syntax error could not be fixed, so the evaluator will report it: *)
    { code, tree }
];

repairSandboxCode // endDefinition;


(* Repairs are tried in order, and the first one that results in valid syntax is used: *)
$sandboxCodeRepairs = {
    fixSingleQuotes,
    fixLineComments,
    fixMissingClosers,
    fixMissingClosers @* fixSingleQuotes,
    fixMissingClosers @* fixLineComments,
    fixLineComments @* fixSingleQuotes,
    fixMissingClosers @* fixLineComments @* fixSingleQuotes,
    codeCheckFix
};

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*fixSingleQuotes*)
(* Some models write string arguments with single quotes, e.g. when they're used to writing JSON: *)
fixSingleQuotes // beginDefinition;
fixSingleQuotes[ code_String ] := StringReplace[ code, "'" -> "\"" ];
fixSingleQuotes // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*fixLineComments*)
fixLineComments // beginDefinition;
fixLineComments[ code_String ] :=
    StringReplace[ code, StartOfLine ~~ "// " ~~ c: Except[ "\n" ].. :> "(*" <> c <> "*)" ];
fixLineComments // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*fixMissingClosers*)
(* Smaller models often lose track of closing brackets, so this adds any closers that are missing at the end: *)
fixMissingClosers // beginDefinition;

fixMissingClosers[ code_String ] := Catch @ Module[ { stack, closers, appended, tree, breaks },

    (* Stack of { closer, opener position } for groups that are still open: *)
    stack = { };
    Scan[
        Replace[
            {
                CodeParser`LeafNode[ token_? closerTokenQ, _, _ ] :>
                    If[ stack =!= { } && stack[[ -1, 1 ]] === $closerTokens @ token,
                        stack = Most @ stack,
                        (* Mismatched closers can't be fixed by adding more: *)
                        Throw @ code
                    ],
                CodeParser`LeafNode[ token_? openerTokenQ, _, KeyValuePattern[ CodeParser`Source -> { pos_, _ } ] ] :>
                    AppendTo[ stack, { $groupCloser @ token, pos } ]
            }
        ],
        CodeParser`CodeTokenize[ code, "SourceConvention" -> "SourceCharacterIndex" ]
    ];

    If[ stack === { }, Throw @ code ];

    closers  = StringJoin @ Reverse @ stack[[ All, 1 ]];
    appended = code <> closers;
    tree     = parseSandboxCode @ appended;

    If[ syntaxErrorQ @ tree, Throw @ appended ];

    (* If closing the groups at the end would join separate lines with implicit multiplication, the closers most
       likely belong at the end of the line instead, e.g. "x = {1, 2, 3\nTotal[x]" -> "x = {1, 2, 3}\nTotal[x]": *)
    breaks = Select[ implicitTimesLineBreaks[ appended, tree ], # > stack[[ 1, 2 ]] & ];

    If[ breaks === { }, appended, StringInsert[ code, closers, Min @ breaks ] ]
];

fixMissingClosers // endDefinition;


$groupCloser = <|
    Token`ColonColonOpenSquare        -> "]",
    Token`LessBar                     -> "|>",
    Token`LongName`LeftAssociation    -> "\[RightAssociation]",
    Token`LongName`LeftDoubleBracket  -> "\[RightDoubleBracket]",
    Token`OpenCurly                   -> "}",
    Token`OpenParen                   -> ")",
    Token`OpenSquare                  -> "]"
|>;

$closerTokens = <|
    Token`BarGreater                  -> "|>",
    Token`CloseCurly                  -> "}",
    Token`CloseParen                  -> ")",
    Token`CloseSquare                 -> "]",
    Token`LongName`RightAssociation   -> "\[RightAssociation]",
    Token`LongName`RightDoubleBracket -> "\[RightDoubleBracket]"
|>;

openerTokenQ[ token_ ] := KeyExistsQ[ $groupCloser, token ];
closerTokenQ[ token_ ] := KeyExistsQ[ $closerTokens, token ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*implicitTimesLineBreaks*)
implicitTimesLineBreaks // beginDefinition;

(* Positions of line breaks between the operands of implicit multiplications: *)
implicitTimesLineBreaks[ code_String, tree_ ] := Flatten @ Cases[
    tree,
    CodeParser`InfixNode[ Times, children_List, _ ] :> implicitTimesLineBreaks[ code, children ],
    { 0, Infinity }
];

implicitTimesLineBreaks[ code_String, children_List ] := Table[
    If[ 1 < i < Length @ children && MatchQ[ children[[ i ]], CodeParser`LeafNode[ Token`Fake`ImplicitTimes, _, _ ] ],
        lineBreakBetween[ code, children[[ i - 1 ]], children[[ i + 1 ]] ],
        Nothing
    ],
    { i, Length @ children }
];

implicitTimesLineBreaks // endDefinition;


lineBreakBetween // beginDefinition;

lineBreakBetween[
    code_String,
    _[ _, _, KeyValuePattern[ CodeParser`Source -> { _, end_Integer } ] ],
    _[ _, _, KeyValuePattern[ CodeParser`Source -> { start_Integer, _ } ] ]
] := Replace[
    StringPosition[ StringTake[ code, { end + 1, start - 1 } ], "\n", 1 ],
    { { { pos_, _ } } :> end + pos, _ :> Nothing }
];

lineBreakBetween // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*codeCheckFix*)
(* A more thorough (but slower) fix for problems like mismatched brackets: *)
codeCheckFix // beginDefinition;

codeCheckFix[ code_String ] := Replace[
    Quiet @ catchAlways @ CodeCheckFix[ code, "Target" -> "Evaluator" ],
    {
        KeyValuePattern @ { "Success" -> True, "SafeToEvaluate" -> True, "FixedCode" -> fixed_String } :> fixed,
        _ :> code
    }
];

codeCheckFix // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Segments*)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeSandboxSegments*)
makeSandboxSegments // beginDefinition;

(* The syntax error could not be repaired, so the entire input is passed to the evaluator kernel to report it: *)
makeSandboxSegments[ code_String, tree_ ] /; syntaxErrorQ @ tree :=
    { makeSandboxSegment[ code, tree, { 1, StringLength @ code } ] };

(* Input only contains comments and whitespace: *)
makeSandboxSegments[ code_String, CodeParser`ContainerNode[ _, { }, _ ] ] :=
    { <| "Input" -> HoldComplete @ Null |> };

makeSandboxSegments[ code_String, CodeParser`ContainerNode[ _, nodes_List, _ ] ] :=
    makeSandboxSegment[ code, # ] & /@ nodes;

makeSandboxSegments // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeSandboxSegment*)
makeSandboxSegment // beginDefinition;

makeSandboxSegment[ code_String, node: _[ _, _, KeyValuePattern[ CodeParser`Source -> span: { _, _ } ] ] ] :=
    makeSandboxSegment[ code, node, span ];

makeSandboxSegment[ code_String, node_, span: { start_Integer, _Integer } ] := Enclose[
    Module[ { string, messages, macros, keys, spans },
        string   = StringTake[ code, span ];
        messages = Internal`Bag[ ];
        macros   = ConfirmMatch[ expandMacroNodes[ messages, code, node ], { ___Association }, "Macros" ];

        If[ macros === { },
            <| "Input" -> string, "InputString" -> string |>,
            (* Each macro is replaced by a unique placeholder string, which the evaluator kernel replaces with the
               expanded expression after parsing the input: *)
            keys  = Table[ "Wolfram`Chatbook`Sandbox`Macro`" <> createUUID[ ], Length @ macros ];
            spans = Lookup[ macros, "Span" ] - start + 1;
            <|
                "Input"         -> StringReplacePart[ string, "\"" <> # <> "\"" & /@ keys, spans ],
                "InputString"   -> string,
                "MacroKeys"     -> keys,
                "MacroValues"   -> Flatten[ HoldComplete @@ Lookup[ macros, "Expression" ], 1 ],
                "MacroMessages" -> ConfirmMatch[ Internal`BagPart[ messages, All ], { ___String }, "Messages" ]
            |>
        ]
    ],
    throwInternalFailure
];

makeSandboxSegment // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*expandMacroNodes*)
expandMacroNodes // beginDefinition;

expandMacroNodes[ messages_Internal`Bag, code_String, node_ ] :=
    DeleteMissing[ expandMacroNode[ messages, code, # ] & /@ macroSpans @ node ];

expandMacroNodes // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*macroSpans*)
macroSpans // beginDefinition;

$$freeformPromptHead = CodeParser`LeafNode[ Symbol, "\[FreeformPrompt]" | "\\[FreeformPrompt]", _ ];
$$inlinedExpressionHead = CodeParser`LeafNode[ Symbol, "InlinedExpression", _ ];

(* Source spans of macro calls in the syntax tree, excluding any that are nested in other macro calls: *)
macroSpans[ node_ ] :=
    Module[ { spans },
        spans = Cases[
            node,
            Alternatives[
                CodeParser`CallNode[
                    $$freeformPromptHead | { $$freeformPromptHead },
                    _,
                    KeyValuePattern[ CodeParser`Source -> span_ ]
                ],
                CodeParser`CallNode[
                    $$inlinedExpressionHead | { $$inlinedExpressionHead },
                    CodeParser`GroupNode[ CodeParser`GroupSquare, { _, CodeParser`LeafNode[ String, _, _ ], _ }, _ ],
                    KeyValuePattern[ CodeParser`Source -> span_ ]
                ]
            ] :> span,
            { 0, Infinity }
        ];
        Select[
            spans,
            Function[ span, NoneTrue[ spans, # =!= span && #[[ 1 ]] <= span[[ 1 ]] && span[[ 2 ]] <= #[[ 2 ]] & ] ]
        ]
    ];

macroSpans // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*expandMacroNode*)
expandMacroNode // beginDefinition;

expandMacroNode[ messages_Internal`Bag, code_String, span: { _Integer, _Integer } ] :=
    expandMacroNode[ messages, span, parseMacroString @ StringTake[ code, span ] ];

expandMacroNode[ messages_Internal`Bag, span_, held: HoldComplete[ _ ] ] := <|
    "Span"       -> span,
    "Expression" -> expandSandboxMacros[ messages, held ]
|>;

expandMacroNode[ messages_, span_, _ ] := Missing[ "NotParsed" ];

expandMacroNode // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*parseMacroString*)
parseMacroString // beginDefinition;

(* Macro calls only contain strings and type specifications, so these are parsed in a private context to avoid
   creating symbols in any contexts used by the evaluator: *)
parseMacroString[ string_String ] :=
    Block[
        {
            $Context     = "Wolfram`Chatbook`SandboxParsing`",
            $ContextPath = { "Wolfram`Chatbook`SandboxParsing`", "System`" }
        },
        Quiet @ ToExpression[ string, InputForm, HoldComplete ]
    ];

parseMacroString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Definitions*)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*codeSymbolNames*)
codeSymbolNames // beginDefinition;
codeSymbolNames[ tree_ ] :=
    DeleteDuplicates @ Cases[ tree, CodeParser`LeafNode[ Symbol, name_String, _ ] :> name, Infinity ];
codeSymbolNames // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*existingSymbols*)
existingSymbols // beginDefinition;

(* Finds the symbols in this kernel that the given names refer to, without creating new ones: *)
existingSymbols[ names: { ___String } ] :=
    Flatten[ HoldComplete @@ (existingSymbol /@ names), 1 ];

existingSymbols // endDefinition;


existingSymbol // beginDefinition;

existingSymbol[ name_String ] :=
    existingSymbol[ name, fullSymbolName @ name ];

existingSymbol[ name_, full_String ] :=
    Block[ { $ContextAliases = <| |> }, ToExpression[ full, InputForm, HoldComplete ] ];

existingSymbol[ name_, None ] :=
    Nothing;

existingSymbol // endDefinition;


fullSymbolName // beginDefinition;

fullSymbolName[ name_String ] /; StringStartsQ[ name, "`" ] :=
    fullSymbolName[ $Context <> StringDrop[ name, 1 ] ];

fullSymbolName[ name_String ] /; StringContainsQ[ name, "`" ] :=
    If[ StringFreeQ[ name, "*"|"@" ] && NameQ @ name, name, None ];

fullSymbolName[ name_String ] /; StringFreeQ[ name, "*"|"@"|"\\" ] :=
    SelectFirst[ # <> name & /@ DeleteDuplicates @ Prepend[ $ContextPath, $Context ], NameQ, None ];

fullSymbolName[ _String ] :=
    None;

fullSymbolName // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Macros*)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*preprocessSandboxString*)

(* An empty list is already a valid \[FreeformPrompt] argument, so it must not be quoted as an unparsed query: *)
$$emptyListString = WhitespaceCharacter... ~~ "{" ~~ WhitespaceCharacter... ~~ "}" ~~ WhitespaceCharacter...;

preprocessSandboxString // beginDefinition;

preprocessSandboxString[ s_String ] := StringReplace[
    autoCorrect @ s,
    {
        "\[FreeformPrompt]\"" ~~ query: Except[ "\"" ].. ~~ "\"" :>
            "\[FreeformPrompt][\"" <> query <> "\"]",
        "\[FreeformPrompt](\"" ~~ query: Except[ "\"" ].. ~~ "\")" :>
            "\[FreeformPrompt][\"" <> query <> "\"]",
        "\[FreeformPrompt](" ~~ query: Except[ ")" ].. ~~ ")" :>
            "\[FreeformPrompt][" <> query <> "]",
        "\[FreeformPrompt][" ~~ query: Except[ "\"" ].. ~~ "]" /;
            StringFreeQ[ query, "[" | "]" ] && ! StringMatchQ[ query, $$emptyListString ] :>
                "\[FreeformPrompt][\"" <> query <> "\"]",
        "\[FreeformPrompt]\"" ~~ query: Except[ "\"" ].. ~~ "\"" /; StringFreeQ[ query, "[" | "]" ] :>
            "\[FreeformPrompt][\"" <> query <> "\"]",
        Sequence @@ $expressionURIStringRules,
        "\n/"~~EndOfString :> ""
    }
];

preprocessSandboxString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*inlineExpressionURIStrings*)

(* Only the expression URIs of preprocessSandboxString: code that shows the expressions of the expression URIs that it
   holds (inlineExpressionURIs) and is otherwise left as it is written (the ACP window's code, see ACP/Rendering.wl).
   Without autoCorrect, the forms that it turns into <!...!> first (<attachment://...>, !<attachment://...!>) are shown
   as written, though the evaluator inlines them. *)
inlineExpressionURIStrings // beginDefinition;
inlineExpressionURIStrings[ s_String ] := StringReplace[ s, $expressionURIStringRules ];
inlineExpressionURIStrings // endDefinition;

(* Expression URIs in code (as the evaluator's hints ask the model to write them, and the forms models also use) as
   InlinedExpression calls, which evaluate to the expression and show it (inlineExpressionURIs) *)
$expressionURIStringRules = {
    (* The final ">" of the reference may be missing, and the reference has no quote, so that it can't end in a later
       string: *)
    ("Import"|"Get") ~~ "[\"<!" ~~ uri: Except[ "!" | "\"" ].. ~~ "!" ~~ Repeated[ ">", { 0, 1 } ] ~~ "\"]" :>
        "InlinedExpression[\"" <> uri <> "\"]",
    (* Code can hold several image links, and each one is its own: the label of a link is the shortest that gives a link
       and has no "![" ($$linkLabel), and its address has no ")": *)
    ("Import"|"Get") ~~ "[\"![" ~~ $$linkLabel ~~ "](" ~~ uri: (Except[ ")" ].. ~~ "://" ~~ key: Except[ ")" ]..) ~~ ")\"]" /;
        expressionURIKeyQ @ key :>
            "InlinedExpression[\"" <> uri <> "\"]",
    (* A plain URI. Not read: Import[uri, "PNG"] (with a format): *)
    ("Import"|"Get") ~~ "[\"" ~~ uri: $$attachmentURI ~~ "\"]" :>
        "InlinedExpression[\"" <> uri <> "\"]",
    (* a key has no quote, and with key__ the condition would be tried for every later "] *)
    ("Import"|"Get") ~~ "[\"" ~~ key: Except[ "\"" ].. ~~ "\"]" /; expressionURIKeyQ @ key :>
        "InlinedExpression[\"attachment://" <> key <> "\"]",
    "\"![" ~~ $$linkLabel ~~ "](" ~~ uri: (Except[ ")" ].. ~~ "://" ~~ key: Except[ ")" ]..) ~~ ")\"" /;
        expressionURIKeyQ @ key :>
            "InlinedExpression[\"" <> uri <> "\"]",
    "![" ~~ $$linkLabel ~~ "](" ~~ uri: (Except[ ")" ].. ~~ "://" ~~ key: Except[ ")" ]..) ~~ ")" /;
        expressionURIKeyQ @ key :>
            "InlinedExpression[\"" <> uri <> "\"]",
    "<!" ~~ uri: Except[ "!" ].. ~~ "!>" :>
        "InlinedExpression[\"" <> uri <> "\"]",
    (* The same without the final ">". The complete form above is tried first at the same position: *)
    "<!" ~~ uri: $$attachmentURI ~~ "!" :>
        "InlinedExpression[\"" <> uri <> "\"]"
};

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*expandSandboxMacros*)
expandSandboxMacros // beginDefinition;

(* Messages about how the macros were expanded are collected in msgBag to be printed during evaluation: *)
expandSandboxMacros[ msgBag_Internal`Bag, expr_HoldComplete ] := Enclose[
    expr /. {
        sp`\[FreeformPrompt][ a___ ] :>
            With[ { e = ConfirmMatch[ parseControlEquals[ msgBag, HoldComplete @ a ], _$ConditionHold, "Parse" ] },
                RuleCondition[ e, True ]
            ]
        ,
        sp`InlinedExpression[ uri_String ] :>
            With[ { e = ConfirmMatch[ parseExpressionURI[ msgBag, uri ], _$ConditionHold, "ExpressionURI" ] },
                RuleCondition[ e, True ]
            ]
    },
    throwInternalFailure
];

expandSandboxMacros // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*parseExpressionURI*)
parseExpressionURI // beginDefinition;

parseExpressionURI[ messages_, uri_String ] := Enclose[
    Module[ { expression, message },
        expression = ConfirmMatch[
            catchAlways @ Quiet @ GetExpressionURI[ uri, $ConditionHold ],
            _Failure|_$ConditionHold,
            "GetExpressionURI"
        ];

        If[ FailureQ @ expression
            ,
            message = ConfirmBy[ expression[ "Message" ], StringQ, "Message" ];
            Internal`StuffBag[ messages, "[ERROR] " <> message ];
            $ConditionHold @@ { expression }
            ,
            expression
        ]
    ],
    throwInternalFailure
];

parseExpressionURI // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*parseControlEquals*)
parseControlEquals // beginDefinition;

parseControlEquals[ q: _String | { ___String } ] := parseControlEquals[ q, _ ];

parseControlEquals[ q: { ___String }, patt_ ] := parseControlEquals[ #, patt ] & /@ q;

parseControlEquals[ q_String, patt_ ] :=
    Module[ { bag },
        bag = Internal`Bag[ ];
        Replace[
            parseControlEquals[ bag, HoldComplete[ q, patt ] ],
            $ConditionHold[ expr_ ] :> HoldComplete[ expr ]
        ]
    ];

parseControlEquals[ messages_, HoldComplete[ q: _String | { ___String } ] ] :=
    parseControlEquals[ messages, HoldComplete[ q, _ ] ];

parseControlEquals[ messages_, HoldComplete[ q: { ___String }, patt_ ] ] :=
    Replace[
        $ConditionHold @@ { parseControlEquals[ messages, HoldComplete[ #, patt ] ] & /@ q },
        $ConditionHold[ e___ ] :> e,
        { 2 }
    ];

parseControlEquals[ messages_, HoldComplete[ q_String, patt_ ] ] :=
    parseControlEquals0[
        messages,
        q,
        makeInterpretationPattern @ patt,
        semanticInterpretation[ q, _, HoldComplete, AmbiguityFunction -> All ]
    ];

parseControlEquals[ messages_Internal`Bag, HoldComplete[ a___ ] ] := (
    Internal`StuffBag[ messages, "[ERROR] invalid arguments in " <> smallExpressionString @ sp`\[FreeformPrompt] @ a ];
    $ConditionHold @ $Failed
);

parseControlEquals // endDefinition;


parseControlEquals0 // beginDefinition;

(* ambiguity: *)
parseControlEquals0[ messages_Internal`Bag, q_String, patt_, HoldComplete[ a_AmbiguityList ] ] := Enclose[
    Catch @ Module[ { expanded, matching, selected, alternates, parsed },
        expanded = ConfirmMatch[ expandAmbiguityLists @ a, { HoldComplete[ _ ].. }, "ExpandAmbiguityLists" ];
        matching = Cases[ expanded, HoldComplete[ patt ] ];
        If[ matching === { }, Throw @ parseControlEquals0[ messages, q, patt, $Failed ] ];
        selected = ConfirmMatch[ First @ matching, HoldComplete[ _ ], "Selected" ];
        alternates = ConfirmMatch[ Rest @ matching, { HoldComplete[ _ ]... }, "Alternates" ];
        If[ alternates === { }, Throw @ parseControlEquals0[ messages, q, patt, selected ] ];
        Internal`StuffBag[
            messages,
            StringJoin[
                "[WARNING] Interpreted \"", q, "\" as ",
                smallExpressionString @@ selected,
                " with other possible interpretations: ",
                Cases[ alternates, HoldComplete[ e_ ] :> "\n\t" <> smallExpressionString @ e ]
            ]
        ];
        parsed = selected //. HoldPattern @ AmbiguityList[ { x_, ___ }, ___ ] :> x;
        If[ ! AssociationQ @ $nlpData[ q ], $nlpData[ q ] = <| |> ];
        $nlpData[ q, patt ] = <| "Alternates" -> alternates, "Parse" -> parsed, "Pattern" -> patt, "Query" -> q |>;
        $ConditionHold @@ parsed
    ],
    throwInternalFailure
];

(* no ambiguity: *)
parseControlEquals0[ messages_Internal`Bag, q_String, patt_, HoldComplete[ expr_ ] ] :=
    Module[ { parsed },
        If[ MatchQ[ HoldComplete @ expr, HoldComplete @ patt ],
            Internal`StuffBag[ messages, "[INFO] Interpreted \"" <> q <> "\" as: " <> smallExpressionString @ expr ];
            parsed = HoldComplete[ expr ] //. HoldPattern @ AmbiguityList[ { x_, ___ }, ___ ] :> x;
            If[ ! AssociationQ @ $nlpData[ q ], $nlpData[ q ] = <| |> ];
            $nlpData[ q, patt ] = <| "Parse" -> parsed, "Pattern" -> patt, "Query" -> q |>;
            $ConditionHold @@ parsed,
            parseControlEquals0[ messages, q, patt, $Failed ]
        ]
    ];

(* parsing failed: *)
parseControlEquals0[ messages_Internal`Bag, q_String, patt_, _? FailureQ ] := (
    Internal`StuffBag[ messages, "[ERROR] Failed to interpret \"" <> q <> "\" as valid WL input." ];
    If[ ! AssociationQ @ $nlpData[ q ], $nlpData[ q ] = <| |> ];
    $nlpData[ q, patt ] = <| "Parse" -> $Failed, "Pattern" -> patt, "Query" -> q |>;
    $ConditionHold @ $Failed
);

parseControlEquals0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeInterpretationPattern*)
makeInterpretationPattern // beginDefinition;
makeInterpretationPattern // Attributes = { HoldAllComplete };

makeInterpretationPattern[ h_Symbol ] := HoldPattern @ Blank @ h;
makeInterpretationPattern[ "Date"|"date" ] := _DateObject;
makeInterpretationPattern[ "Unit"|"unit" ] := _Quantity;
makeInterpretationPattern[ type_String ] := HoldPattern @ Quantity[ _, type ] | (Entity|EntityClass)[ type, ___ ];

makeInterpretationPattern[ patt_ ] :=
    HoldPattern @ patt /. {
        (* quasi-safe pattern tests: *)
        Verbatim[ PatternTest ][ p_, DateObjectQ ] :> PatternTest[ p, strictPatternTest[ _DateObject, DateObjectQ ] ],
        Verbatim[ PatternTest ][ p_, QuantityQ   ] :> PatternTest[ p, strictPatternTest[ _Quantity  , QuantityQ   ] ],

        (* prevent potentially dangerous evaluation leaks: *)
        Verbatim[ PatternTest ][ p_, _ ] :> p,
        Verbatim[ Condition   ][ p_, _ ] :> p
    };

makeInterpretationPattern // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*strictPatternTest*)
strictPatternTest // beginDefinition;
strictPatternTest[ p_, q_ ] := Function[ Null, MatchQ[ Unevaluated @ #, p ] && q @ Unevaluated @ #, HoldAllComplete ];
strictPatternTest // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*expandAmbiguityLists*)
expandAmbiguityLists // beginDefinition;
expandAmbiguityLists // Attributes = { HoldAllComplete };

expandAmbiguityLists[ expr_ ] :=
    Module[ { lists, held, marked, expanded },

        lists = <| |>;
        held = HoldComplete @ expr;

        marked = ReplaceRepeated[
            held,
            HoldPattern @ AmbiguityList[ { items__ }, ___ ] /; FreeQ[ HoldComplete @ items, AmbiguityList ] :>
                With[ { id = Hash @ HoldComplete @ items },
                    lists[ id ] = HoldComplete @ items;
                    ambiguityList @ id /; True
                ]
        ];

        expanded = FixedPoint[ expandOnceMarked @ lists, marked, 50 ];

        Select[ Cases[ expanded, e_ :> HoldComplete @ e ], FreeQ @ ambiguityList ]
    ];

expandAmbiguityLists // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*expandOnceMarked*)
expandOnceMarked // beginDefinition;

expandOnceMarked[ lists_ ] :=
    expandOnceMarked[ lists, # ] &;

expandOnceMarked[ lists_, marked_HoldComplete ] :=
    Catch @ Module[ { rules },
        rules = DeleteDuplicates @ Flatten @ Cases[
            marked,
            ambiguityList[ id_ ] :> Cases[ lists[ id ], e_ :> ambiguityList @ id :> e ],
            Infinity,
            Heads -> True
        ];
        If[ rules === { }, Throw @ marked ];
        DeleteDuplicates @ Flatten[ HoldComplete @@ ((marked /. # &) /@ rules) ]
    ];

expandOnceMarked // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*smallExpressionString*)
smallExpressionString // beginDefinition;
smallExpressionString // Attributes = { HoldAllComplete };
smallExpressionString[ expr_ ] := smallExpressionString[ expr, $toolOutputPageWidth ];
smallExpressionString[ expr_, n_ ] := stringTrimMiddle[ ToString[ Unevaluated @ expr, InputForm ], n ];
smallExpressionString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*semanticInterpretation*)
semanticInterpretation // beginDefinition;

semanticInterpretation[ args___ ] :=
    With[ { key = HoldComplete @ args },
        Lookup[
            $semanticInterpretationCache,
            key,
            addToCache[
                $semanticInterpretationCache,
                $maxSemanticInterpretationCacheSize,
                key,
                semanticInterpretation0 @ args
            ]
        ]
    ];

semanticInterpretation // endDefinition;

$semanticInterpretationCache        = <| |>;
$maxSemanticInterpretationCacheSize = 100;


semanticInterpretation0 // beginDefinition;

semanticInterpretation0[ in_, patt: Verbatim[ _ ], args___ ] :=
    SemanticInterpretation[ in, patt, args ];

semanticInterpretation0[ in_, patt_, args___ ] :=
    SemanticInterpretation[ in, _? (Function[ Null, MatchQ[ Unevaluated @ #, patt ], HoldAllComplete ]), args ];

semanticInterpretation0[ args___ ] :=
    SemanticInterpretation @ args;

semanticInterpretation0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*sandboxStringNormalize*)
(* The tool call shows the code that toSandboxSegments evaluated (preprocessed and repaired) for the code given: *)
sandboxStringNormalize // beginDefinition;
sandboxStringNormalize[ s_String ] := Lookup[ $normalizedSandboxStringCache, s, s ];
sandboxStringNormalize // endDefinition;

$normalizedSandboxStringCache        = <| |>;
$maxNormalizedSandboxStringCacheSize = 500;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*evaluationData*)
evaluationData // beginDefinition;
evaluationData // Attributes = { HoldAllComplete };

(* The code is not evaluated inside a Quiet that quiets its messages: then every message would reach the message handler
   as not printed, and only that flag shows the messages that kernel code like NIntegrate keeps from being printed
   without Quiet (GH#1925). Instead, messages are printed nowhere, as in VerificationTest. $MessageList is blocked too,
   since General::stop counts the messages in it. Quiet[..., None, All] evaluates the code as if no Quiet was used
   outside of it.
   Known gaps: since the messages are not quiet, an enclosing Check or ConfirmQuiet sees them, and so does an enclosing
   message handler (e.g. that of VerificationTest or of another evaluation), even with a Quiet around the evaluation.
   The code sees $Messages as {}. *)
evaluationData[ eval_ ] := Enclose[
    Module[ { outputs, result, stopped, messageCount, $fail },
        $suppressMessageCollection = False;
        outputs = Internal`Bag[ ];
        result = $fail;
        stopped = <| |>;
        messageCount = 0;
        Internal`HandlerBlock[
            { "Message", evaluationMessageHandler[ stopped, messageCount, outputs ] },
            Internal`HandlerBlock[
                { "Wolfram.System.Print.Veto", evaluationPrintHandler @ outputs },
                result = Block[ { $Messages = { }, $MessageList = { } },
                    Quiet[ catchEverything @ captureEcho @ eval, None, All ]
                ]
            ]
        ];
        ConfirmAssert[ result =!= $fail, "EvaluationFailure" ];
        ConfirmBy[ makeEvaluationResultData[ result, outputs ], AssociationQ, "ResultData" ]
    ],
    throwInternalFailure
];

evaluationData // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*evaluationPrintHandler*)
evaluationPrintHandler // beginDefinition;
evaluationPrintHandler[ out_Internal`Bag ] := evaluationPrintHandler[ out, # ] &;
evaluationPrintHandler[ out_Internal`Bag, output_ ] := (Internal`StuffBag[ out, makePrintText @ output ]; False);
evaluationPrintHandler // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makePrintText*)
makePrintText // beginDefinition;
makePrintText[ out_ ] :=
    makePrintText[ Replace[ $segmentLine, _Missing :> Replace[ $Line, Except[ _Integer ] :> 1 ] ], out ];

makePrintText[ None, out_ ] := makePrintText[ "", out ];
makePrintText[ n_Integer, out_ ] := makePrintText[ "During evaluation of In[" <> ToString @ n <> "]:= ", out ];
makePrintText[ lbl_String, HoldComplete[ out__ ] ] := StringJoin[ lbl, ToString @ Unevaluated @ SequenceForm @ out ];
makePrintText[ lbl_, HoldComplete[ ] ] := "";
makePrintText // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*evaluationMessageHandler*)
evaluationMessageHandler // beginDefinition;
evaluationMessageHandler // Attributes = { HoldAll };
(* `stopped` is a held association that's used to mark messages that have triggered a `General::stop`, `count` is the
   number of messages collected so far, and `outputs` contains the message and print text to be inserted into to the
   tool output for the LLM. Printed lines don't count toward the limit on messages (GH#1943). *)
evaluationMessageHandler[ stopped_, count_, outputs_ ] := evaluationMessageHandler0[ stopped, count, outputs, # ] &;
evaluationMessageHandler // endDefinition;


evaluationMessageHandler0 // beginDefinition;
evaluationMessageHandler0 // Attributes = { HoldAll };

(* Message is not from LLM code or we've collected too many, so we don't want to insert it into the tool response: *)
evaluationMessageHandler0[ _, _, _, _ ] /; $suppressMessageCollection := Null;

(* Message is not printed (it's quiet or off), so do nothing: *)
evaluationMessageHandler0[ _, _, _, Hold[ _, False ] ] := Null;

(* Messages that are so frequent we don't want to collect them: *)
evaluationMessageHandler0[ _, _, _, Hold[ Message[ $CharacterEncoding::utf8 | General::newsym, ___ ], _ ] ] := Null;

(* Message already triggered a General::stop, so do nothing (the kernel still says that it's printed): *)
evaluationMessageHandler0[ stopped_, _, _, Hold[ Message[ mn_, ___ ], _ ] ] /; stopped @ HoldComplete @ mn := Null;

(* Already collected the max number of messages, and no cells are made, so do nothing: *)
evaluationMessageHandler0[ _, count_, _, _ ] /;
    count >= $maxSandboxMessages && ! MatchQ[ $segmentCells, _Internal`Bag ] := (
        $suppressMessageCollection = True;
        Null
    );

(* Otherwise, collect message text, unless the max number of messages has been collected, and make its cell if cells
   are requested (see the Cells section): *)
evaluationMessageHandler0[ stopped_, count_, outputs_, msg: Hold[ message_, _ ] ] :=
    Block[ { $suppressMessageCollection = True }, (* Any messages occurring in here are not from LLM code *)
        (* If message is General::stop, tag the message in its argument as stopped so it won't be collected again: *)
        checkMessageStop[ stopped, message ];
        If[ MatchQ[ $segmentCells, _Internal`Bag ], $addSegmentCell[ $messageCell, msg, TrueQ @ $plainEvaluationCells ] ];
        (* Create message text and save it: *)
        If[ count < $maxSandboxMessages,
            count++;
            Internal`StuffBag[ outputs, makeMessageText @ message ]
        ]
    ];

evaluationMessageHandler0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*checkMessageStop*)
checkMessageStop // beginDefinition;
checkMessageStop // Attributes = { HoldAllComplete };

checkMessageStop[ stopped_, Message[ General::stop, (HoldForm|HoldCompleteForm)[ stop_ ] ] ] :=
    stopped[ HoldComplete @ stop ] = True;

checkMessageStop[ stopped_, _Message ] := Null;

checkMessageStop // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeMessageText*)
makeMessageText // beginDefinition;
makeMessageText // Attributes = { HoldAllComplete };

makeMessageText[ Message[ mn: MessageName[ sym_Symbol, tag__String ], args0___ ] ] :=
    Module[ { template, label, args },
        template = SelectFirst[ { mn, MessageName[ General, tag ] }, StringQ ];
        label    = ToString @ Unevaluated @ mn;
        args     = HoldCompleteForm /@ Unevaluated @ { args0 };
        If[ StringQ @ template,
            applyMessageTemplate[ label, template, args ],
            undefinedMessageText[ label, args ]
        ]
    ];

makeMessageText // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*applyMessageTemplate*)
applyMessageTemplate // beginDefinition;

applyMessageTemplate[ label_String, template_String, args_List ] := Enclose[
    Module[ { short },
        short = ConfirmMatch[ shortenMessageParameters @ args, { ___String }, "ShortenMessageParameters" ];
        label <> ": " <> ToString @ StringForm[ template, Sequence @@ short ]
    ],
    throwInternalFailure
];

applyMessageTemplate // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*shortenMessageParameters*)
shortenMessageParameters // beginDefinition;
shortenMessageParameters // Attributes = { HoldAllComplete };
shortenMessageParameters[ { } ] := { };
shortenMessageParameters[ args_List ] := shortenMessageParameter[ countLargeParameters @ args ] /@ Unevaluated @ args;
shortenMessageParameters // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*countLargeParameters*)
countLargeParameters // beginDefinition;
countLargeParameters // Attributes = { HoldFirst };
countLargeParameters[ { } ] := 0;
countLargeParameters[ { args__ } ] := Length @ Select[ HoldComplete @ args, largeParameterQ ];
countLargeParameters // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*largeParameterQ*)
largeParameterQ // beginDefinition;
largeParameterQ[ _String ] := True;
largeParameterQ[ $$atomic ] := False;
largeParameterQ[ (HoldForm|HoldCompleteForm)[ expr_ ] ] := largeParameterQ @ expr;
largeParameterQ[ _ ] := True;
largeParameterQ // Attributes = { HoldAllComplete };
largeParameterQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*shortenMessageParameter*)
shortenMessageParameter // beginDefinition;

shortenMessageParameter[ count_Integer? NonNegative ] :=
    With[ { len = Max[ 50, Ceiling[ $maxMessageParameterLength / Max[ 1, count ] ] ] },
        Function[ Null, shortenMessageParameter[ len, Unevaluated @ # ], HoldAllComplete ]
    ];

shortenMessageParameter[ len_Integer? NonNegative, expr_ ] :=
    stringTrimMiddle[ messageParameterToString @ expr, len ];

shortenMessageParameter // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*messageParameterToString*)
messageParameterToString // beginDefinition;
messageParameterToString // Attributes = { HoldAllComplete };
messageParameterToString[ (HoldCompleteForm|HoldForm)[ expr_ ] ] := messageParameterToString @ expr;
messageParameterToString[ Power[ expr_, -1 ] ] := messageParameterToString[ 1 / expr ];
messageParameterToString[ expr_ ] := fixLineEndings @ ToString[ Unevaluated @ expr, InputForm ];
messageParameterToString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*undefinedMessageText*)
undefinedMessageText // beginDefinition;

undefinedMessageText[ label_String, args_List ] := Enclose[
    Module[ { short },
        short = ConfirmMatch[ shortenMessageParameters @ args, { ___String }, "ShortenMessageParameters" ];
        StringJoin[
            label,
            ": ",
            "-- Message text not found -- ",
            "(" <> # <> ")" & /@ short
        ]
    ],
    throwInternalFailure
];

undefinedMessageText // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*catchEverything*)
catchEverything // beginDefinition;
catchEverything // Attributes = { HoldAllComplete };

catchEverything[ e_ ] :=
    Internal`InheritedBlock[ { Catch, Throw },
        Catch[
            Unprotect[ Catch, Throw ];
            PrependTo[ DownValues @ Catch, HoldPattern[ Catch[ expr_ ] /; $forceTagged ] :> Catch[ expr, $untagged ] ];
            PrependTo[ DownValues @ Throw, HoldPattern[ Throw[ expr_ ] /; $forceTagged ] :> Throw[ expr, $untagged ] ];
            Protect[ Catch, Throw ]
        ];
        catchEverything0 @ CheckAbort[
            overrideTagForcing @ Catch[ catchLoopControl @ handleKernelQuit @ contained @ e, _, uncaughtThrow ],
            $Aborted,
            PropagateAborts -> False
        ]
    ];

catchEverything // endDefinition;


catchEverything0 // beginDefinition;
catchEverything0 // Attributes = { SequenceHold };

catchEverything0[ contained[ result___ ] ] :=
    result;

catchEverything0[ $Aborted ] :=
    makeHeldResultAssociation[ $Aborted, "Aborted" ];

catchEverything0[ uncaughtThrow[ uncaught_, $untagged ] ] := (
    Message[ Throw::nocatch, HoldCompleteForm @ Throw @ uncaught ];
    makeHeldResultAssociation @ Hold @ Throw @ uncaught
);

catchEverything0[ uncaughtThrow[ code_Integer, $kernelExitTag ] ] := (
    $kernelQuit = True;
    makeHeldResultAssociation[ kernelExit @ code, "KernelQuit" ]
);

catchEverything0[ uncaughtThrow[ uncaught__ ] ] := (
    Message[ Throw::nocatch, HoldCompleteForm @ Throw @ uncaught ];
    makeHeldResultAssociation @ Hold @ Throw @ uncaught
);

catchEverything0[ uncaughtLoopControl[ head_Symbol ] ] := (
    Message[ MessageName[ head, "nofwd" ], HoldForm @ head[ ] ];
    makeHeldResultAssociation @ Hold @ head[ ]
);

catchEverything0[ uncaught_ ] :=
    catchEverything0 @ uncaughtThrow @ uncaught;

catchEverything0[ uncaught___ ] :=
    catchEverything0 @ uncaughtThrow @ Sequence @ uncaught;

catchEverything0 // endDefinition;

(* TODO: Figure out a reliable way to intercept Exit and Quit.
   Note: Quit is locked in cloud, so we can't use a Block to redefine it. *)

contained // Attributes = { SequenceHold };
uncaughtThrow // Attributes = { HoldAllComplete };

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*catchLoopControl*)
(* Evaluates eval in a loop, so that a Break or Continue in it that no loop of its own catches ends here instead of in
   a loop of the caller, e.g. one of the chat that runs the tool (GH#2001). Continue starts the second iteration, and
   Break leaves result as it was.
   Known gaps: a Return[ value, Do ] with no Do of its own also ends this loop, and is reported as a Break. Goto with
   no Label and Return[ value, head ] for other heads still escape. *)
catchLoopControl // beginDefinition;
catchLoopControl // Attributes = { HoldAllComplete };

(* :!CodeAnalysis::Disable::Control:: *)
catchLoopControl[ eval_ ] := Module[ { result = uncaughtLoopControl @ Break, started = False },
    Do[
        If[ started, result = uncaughtLoopControl @ Continue; Break[ ] ];
        started = True;
        result = eval;
        Break[ ],
        2
    ];
    result
];

catchLoopControl // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*captureEcho*)
(* With a front end, Echo and EchoEvaluation write their cells with CellPrint instead of Print, so the print handler of
   evaluationData doesn't see them (GH#1899). In eval, they print as they do without a front end, which the handler
   collects (and keeps out of the notebook). When cells are requested, the hook of cellCapture does this too, so this
   one is not added. *)
captureEcho // beginDefinition;
captureEcho // Attributes = { HoldAllComplete };

captureEcho[ eval_ ] /; $Notebooks && ! TrueQ @ $evaluationCells := $withEchoPrint @ eval;

captureEcho[ eval_ ] := eval;

captureEcho // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*$withEchoPrint*)
(* Evaluates its argument with Echo and EchoEvaluation printing their text when $Notebooks is True, as they do when it
   is False, instead of writing their cells with CellPrint. It only uses system symbols and its own variables, since the
   cloud evaluator gets it too (see makeCloudEvaluation): a cloud kernel has $Notebooks True (GH#1942).
   EchoEvaluation's input is printed in HoldForm: in Wolfram 15.0, EvaluationData (which collects the text in the cloud
   evaluator) evaluates the Unevaluated expressions that are printed again.

   This hooks the two internal symbols that QuietEcho blocks. Echo loads their definitions on first use, and a first
   use inside the InheritedBlock would delete them for the rest of the session when the block ends, so they are loaded
   first, and the hook is skipped if they still have none. If a later version renames the symbols, Echo writes its
   cells again as it does without this hook. Known gaps: if the symbols become Locked, the InheritedBlock fails and so
   does every evaluation that uses this (if Protected, each result gets a Set::write message). Output of parallel
   subkernels reaches the main kernel as cells and isn't captured. *)
$withEchoPrint = Function[
    eval,
    QuietEcho @ Null;
    If[ DownValues @ Language`EchoDump`echoPrint =!= { } && DownValues @ Language`EchoDump`echoEvaluationPrint =!= { },
        Internal`InheritedBlock[ { Language`EchoDump`echoPrint, Language`EchoDump`echoEvaluationPrint },
            PrependTo[
                DownValues @ Language`EchoDump`echoPrint,
                HoldPattern[ Language`EchoDump`echoPrint[ echoArgs___ ] /; $Notebooks ] :>
                    Block[ { $Notebooks = False }, Language`EchoDump`echoPrint @ echoArgs ]
            ];
            PrependTo[
                DownValues @ Language`EchoDump`echoEvaluationPrint,
                HoldPattern[ Language`EchoDump`echoEvaluationPrint[ echoExpr_, echoArgs___ ] /; $Notebooks ] :>
                    Block[ { $Notebooks = False }, Language`EchoDump`echoEvaluationPrint[ HoldForm @ echoExpr, echoArgs ] ]
            ];
            eval
        ],
        eval
    ],
    HoldAllComplete
];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*overrideTagForcing*)
(* Some system symbols will have a mix of top-level and kernel evaluation.
   This lets us disable tag forcing for these symbols in cases where an untagged Throw is issued by top-level code,
   but handled by the kernel (where overriding DownValues has no effect). Without this override, we would get:
   ```wl
   In[1]:= WolframLanguageToolEvaluate["ContinuedFraction[Pi, 5]", Method -> "Session"]

   Out[1]= "Throw::nocatch: Uncaught Throw[{3, 7, 15, 1, 292}] returned to top level.

   Out[1]= Hold[Throw[{3, 7, 15, 1, 292}]]"
   ```
*)
$tagOverrideSymbols = HoldComplete[
    ContinuedFraction
];

overrideTagForcing // beginDefinition;
overrideTagForcing // Attributes = { HoldAllComplete };

overrideTagForcing[ eval_ ] :=
    With[ { overrides = $tagOverrideSymbols },
        overrideTagForcing[ overrides, eval ]
    ];

overrideTagForcing[ HoldComplete[ ], eval_ ] := eval;

(* :!CodeAnalysis::Disable::VariableError::Block:: *)
overrideTagForcing[ HoldComplete[ symbols__Symbol ], eval_ ] :=
    Module[ { protected },
        Internal`InheritedBlock[ { symbols },
            protected = Unprotect @ symbols;
            overrideTagForcing0 /@ Unevaluated @ { symbols };
            Protect @ Evaluate @ protected;
            Block[ { $forceTagged = True }, eval ]
        ]
    ];

overrideTagForcing // endDefinition;


overrideTagForcing0 // beginDefinition;
overrideTagForcing0 // Attributes = { HoldAllComplete };

overrideTagForcing0[ symbol_Symbol ] := PrependTo[
    DownValues @ symbol,
    HoldPattern[ symbol[ args___ ] /; $forceTagged ] :>
        Block[ { $forceTagged = False }, symbol @ args ]
];

overrideTagForcing0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*handleKernelQuit*)
handleKernelQuit // beginDefinition;
handleKernelQuit // Attributes = { HoldAllComplete };
handleKernelQuit[ eval_ ] := handleQuit @ handleExit @ eval;
handleKernelQuit // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*handleExit*)
handleExit // beginDefinition;
handleExit // Attributes = { HoldAllComplete };

handleExit[ eval_ ] := Internal`InheritedBlock[ { Exit },
    Unprotect @ Exit;
    PrependTo[ DownValues @ Exit, HoldPattern @ Exit[ code_Integer ] :> Throw[ code, $kernelExitTag ] ];
    PrependTo[ DownValues @ Exit, HoldPattern @ Exit[ ] :> Throw[ 0, $kernelExitTag ] ];
    Protect @ Exit;
    eval
];

handleExit // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*handleQuit*)
handleQuit // beginDefinition;
handleQuit // Attributes = { HoldAllComplete };

(* Quit is locked in cloud, so we can't use a Block to redefine it.
   Instead, we'll replace literal occurrences of Quit with our own override. *)
handleQuit[ eval_ ] /; $CloudEvaluation :=
    Module[ { held, released },

        held = ReplaceAll[
            HoldComplete @ eval,
            {
                HoldPattern @ Quit[ ] :> quitOverride[ ],
                HoldPattern @ Quit[ code_Integer ] :> quitOverride @ code
            }
        ];

        released = ReleaseHold @ held;

        released /. quitOverride -> Quit
    ];

handleQuit[ eval_ ] := Internal`InheritedBlock[ { Quit },
    Unprotect @ Quit;
    PrependTo[ DownValues @ Quit, HoldPattern @ Quit[ ] :> Throw[ 0, $kernelExitTag ] ];
    PrependTo[ DownValues @ Quit, HoldPattern @ Quit[ code_Integer ] :> Throw[ code, $kernelExitTag ] ];
    Protect @ Quit;
    eval
];

handleQuit // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*quitOverride*)
quitOverride // beginDefinition;
quitOverride[ ] := Throw[ 0, $kernelExitTag ];
quitOverride[ code_Integer ] := Throw[ code, $kernelExitTag ];
quitOverride // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeHeldResultAssociation*)
makeHeldResultAssociation // beginDefinition;
makeHeldResultAssociation // Attributes = { HoldAllComplete };

makeHeldResultAssociation[ e_ ] :=
    makeHeldResultAssociation[ e, None ];

makeHeldResultAssociation[ e_, stop_ ] :=
    HoldComplete @@ {
        <|
            "Line"        -> Replace[ $segmentLine, _Missing :> $Line ],
            "Result"      -> HoldComplete @ e,
            "Initialized" -> { },
            "Suppressed"  -> False,
            "Stop"        -> stop
        |>
    };

makeHeldResultAssociation // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeEvaluationResultData*)
makeEvaluationResultData // beginDefinition;
makeEvaluationResultData // Attributes = { SequenceHold };

makeEvaluationResultData[ result_, outputs_Internal`Bag ] :=
    makeEvaluationResultData[ result, Internal`BagPart[ outputs, All ] ];

makeEvaluationResultData[ result_, outputs: { ___String } ] :=
    <|
        "Result"    :> result,
        "OutputLog" -> outputs
    |>;

makeEvaluationResultData // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*linkWriteEvaluation*)
linkWriteEvaluation // beginDefinition;

linkWriteEvaluation[ kernel_LinkObject, program_HoldComplete ] :=
    With[ { eval = toWXFEvaluation @ program },
        LinkWrite[ kernel, Unevaluated @ EvaluatePacket @ BinaryDeserialize[ eval, BinarySerialize ] ]
    ];

linkWriteEvaluation // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*toWXFEvaluation*)
toWXFEvaluation // beginDefinition;
toWXFEvaluation[ HoldComplete[ eval_ ] ] := BinarySerialize @ Unevaluated @ eval;
toWXFEvaluation // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*includeDefinitions*)
includeDefinitions // beginDefinition;

includeDefinitions[ spec_ ] :=
    includeDefinitions[ spec, $includeDefinitions ];

includeDefinitions[ spec_, True|$$unspecified ] :=
    With[ { def = sandboxDefinitions @ spec },
        If[ MatchQ[ def, _Language`DefinitionList ] && Length @ def > 0,
            HoldComplete[ Language`ExtendedFullDefinition[ ] = def ],
            HoldComplete @ Null
        ]
    ];

includeDefinitions[ spec_, _ ] :=
    HoldComplete @ Null;

includeDefinitions // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeCloudDefinitionsWXF*)
makeCloudDefinitionsWXF // beginDefinition;

makeCloudDefinitionsWXF[ spec_ ] :=
    makeCloudDefinitionsWXF[ spec, $includeDefinitions ];

makeCloudDefinitionsWXF[ spec_, True|$$unspecified ] :=
    With[ { def = sandboxDefinitions @ spec },
        If[ MatchQ[ def, _Language`DefinitionList ] && Length @ def > 0,
            BinarySerialize[ def, PerformanceGoal -> "Size" ],
            None
        ]
    ];

makeCloudDefinitionsWXF[ spec_, _ ] :=
    None;

makeCloudDefinitionsWXF // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*sandboxDefinitions*)
sandboxDefinitions // beginDefinition;

(* Definitions from this kernel for the symbols that appear in the input, so they're available to the evaluator: *)
sandboxDefinitions[ names: { ___String } ] := sandboxDefinitions @ existingSymbols @ names;
sandboxDefinitions[ HoldComplete[ ] ] := None;
sandboxDefinitions[ held_HoldComplete ] := Language`ExtendedFullDefinition @ held;

sandboxDefinitions // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*$initializationTest*)
$initializationTest := $initializationTest = Module[ { tests, slot, func },
    tests = Flatten[ HoldComplete @@ Cases[ $initializationTests, f_ :> HoldComplete @ f @ slot[ 1 ] ] ];
    func = Replace[ tests, HoldComplete[ t___ ] :> Function[ Null, Quiet @ TrueQ @ Or @ t, HoldAllComplete ] ];
    func /. slot -> Slot
];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*timeConstraintFailure*)
timeConstraintFailure // beginDefinition;

timeConstraintFailure[ t_? Positive ] := Failure[
    "EvaluationTimeExceeded",
    <|
        "MessageTemplate"   -> "Evaluation exceeded the `1` second time limit.",
        "MessageParameters" -> { t }
    |>
];

timeConstraintFailure[ q: HoldPattern[ _Quantity ] ] :=
    With[ { s = UnitConvert[ q, "Seconds" ] },
        timeConstraintFailure @ QuantityMagnitude @ s /; QuantityUnit @ s === "Seconds"
    ];

timeConstraintFailure // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*memoryConstraintFailure*)
memoryConstraintFailure // beginDefinition;

(* An Automatic memory constraint is only resolved in the evaluator kernel, so this gives a function that creates the
   failure from the number of bytes: *)
memoryConstraintFailure[ ] := Function[
    Failure[
        "MemoryConstraintExceeded",
        <|
            "MessageTemplate"   -> "Evaluation exceeded the `1` byte memory limit.",
            "MessageParameters" -> { #1 }
        |>
    ]
];

memoryConstraintFailure // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*kernelQuitFailure*)
kernelQuitFailure // beginDefinition;

kernelQuitFailure[ ] := Failure[
    "KernelQuit",
    <|
        "MessageTemplate"   -> "The kernel quit unexpectedly during an evaluation.",
        "MessageParameters" -> { }
    |>
];

kernelQuitFailure // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*noSandboxKernelFailure*)
noSandboxKernelFailure // beginDefinition;

noSandboxKernelFailure[ ] := Failure[
    "NoSandboxKernel",
    <|
        "MessageTemplate"   -> "\
Unable to start a sandbox kernel: it failed to launch or did not respond in time. \
This may mean that the number of currently running kernels exceeds the limit defined by $LicenseProcesses.",
        "MessageParameters" -> { }
    |>
];

noSandboxKernelFailure // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*cloudEvaluatorRequestFailure*)
cloudEvaluatorRequestFailure // beginDefinition;

cloudEvaluatorRequestFailure[ ] := Failure[
    "CloudEvaluatorRequestFailed",
    <|
        "MessageTemplate"   -> "Unable to get a result from the cloud evaluator: the request failed or did not finish in time.",
        "MessageParameters" -> { }
    |>
];

cloudEvaluatorRequestFailure // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Cells*)

(* The "Cells" property is HoldCompleteForm[{cell, ...}]: the cells that a notebook gets when the code is evaluated in
   an input cell, in the order they are made. They are only made when the property is requested ($evaluationCells).
   They are made in the evaluator kernel, by the functions of this section, which are inlined into the segment programs
   (see makeSegmentProgram). So they only use system symbols, and the symbols that are their variables, such as
   $segmentCells, the bag of the cells of the segment that is being evaluated (None while our own code runs).

   The cells are held: the evaluator kernel can be a sandbox that runs code that the caller doesn't trust, and anything
   in a cell (e.g. what a MakeBoxes rule of the code gives) would be evaluated here if they were released.

   As in the front end:
   - Print makes a Print cell with the boxes of its argument, SequenceForm of several or "" of none. PrintTemporary
     makes no cell (see segmentEvaluation): the front end deletes those after the evaluation.
   - Echo, EchoLabel, EchoFunction, EchoTiming and EchoEvaluation make the cells that they CellPrint with a front end.
   - A message that is printed makes a Message cell, with the box of Internal`MessageTemplate (what
     Internal`MessageMenuFormatter gives in a notebook) and the arguments formatted as by default. Session evaluations
     print messages nowhere, so there the message handler of evaluationData makes them, for the messages that it keeps
     for the text. Otherwise the kernel says which messages are printed, but it also says that for the messages after a
     General::stop, so those are dropped here.
   - A result that is not Null, and not suppressed with a semicolon, makes an Output cell, whose size is limited by
     OutputSizeLimit`PrePrint. A result in a text form (InputForm, TeXForm, ...) makes a text cell. What formatting the
     output prints or the messages that it gives make cells too, and it has the time and memory limits of the input.
   - The labels are "Out[n]=" ("Out[n]//MatrixForm=" for a form) and "During evaluation of In[n]:=" for Print and
     Message cells, where n is the line of the first input, which is the label of the input cell (see sandboxCells).
     With "Line" -> None, no cell has a label.
   Boxes are made with stdout in StandardForm and with a page width that is not Infinity, which the evaluator kernels
   have ($withBoxFormat): OutputSizeLimit`PrePrint only limits the size in a box format, and Short only shortens with
   a page width, also in the arguments of a message.
   With $plainEvaluationCells, a Message cell is plain boxes of its text and a Print cell has no InterpretationBox, so
   that the cells of a sandboxed evaluator can be written into a notebook (see evaluateToCells).

   Not made: a cell that the code writes with CellPrint or WriteString, the cells of an input that quits the kernel or
   throws past its end (Throw, Break), and the cells of parallel subkernels. Messages from parsing are those of
   ToExpression (ToExpression::sntxi, where the front end gives Syntax::sntxi), and $PrePrint is not applied to
   outputs. *)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*cellCapture*)
cellCapture // beginDefinition;

(* A function that evaluates its second argument, and puts the cells that it makes into the bag that is its first
   argument. The cells of messages are only made here if messages is True. *)
cellCapture[ False, _ ] :=
    Function[ Null, #2, HoldRest ];

cellCapture[ True, messages: True|False ] :=
    With[
        {
            add     = $addSegmentCell,
            print   = $printCell,
            message = $messageCell,
            plain   = TrueQ @ $plainEvaluationCells,
            fixBox  = Cell[ BoxData[ FormBox[ echoBox_, StandardForm ] ], echoRest___ ] :> Cell[ BoxData @ echoBox, echoRest ]
        },
        Function[
            { bag, eval },
            Block[ { $segmentCells = bag, $segmentStoppedMessages = <| |> },
                Internal`HandlerBlock[
                    (* What is printed while $Output is {} goes nowhere, and makes no cell: *)
                    { "Wolfram.System.Print.Veto", Function[ If[ $Output =!= { }, add[ print, #, plain ] ]; True ] },
                    Internal`HandlerBlock[
                        {
                            "Message",
                            Function[
                                If[ messages && #[[ 2 ]] && $Messages =!= { },
                                    Replace[
                                        #,
                                        {
                                            HoldPattern @ Hold[ Message[ messageName_, ___ ], _ ] /;
                                                TrueQ @ $segmentStoppedMessages @ HoldComplete @ messageName :>
                                                    Null,
                                            HoldPattern @ Hold[ Message[ General::stop, (HoldForm|HoldCompleteForm)[ stoppedName_ ] ], _ ] :> (
                                                $segmentStoppedMessages[ HoldComplete @ stoppedName ] = True;
                                                add[ message, #, plain ]
                                            ),
                                            _ :> add[ message, #, plain ]
                                        }
                                    ]
                                ]
                            ]
                        },
                        (* The cells of Echo and its relatives are what they CellPrint when $Notebooks is True. Their
                           text is what they Print when it is False, which doesn't make a cell. As with $withEchoPrint,
                           their definitions are loaded before the InheritedBlock, and they are not hooked if they
                           have none. The Block that gets their cells also sets BoxForm`oldfe to False, as for a
                           current front end. The kernel computes it from $Notebooks and a front end call the first
                           time it typesets a graphic or control, and then keeps it. If that first time were inside
                           this Block in a kernel without a front end, it would keep True and typeset every later
                           graphic or control as code text (GH#1969). *)
                        QuietEcho @ Null;
                        If[ DownValues @ Language`EchoDump`echoPrint =!= { } &&
                            DownValues @ Language`EchoDump`echoEvaluationPrint =!= { },
                            Internal`InheritedBlock[ { Language`EchoDump`echoPrint, Language`EchoDump`echoEvaluationPrint },
                                PrependTo[
                                    DownValues @ Language`EchoDump`echoPrint,
                                    HoldPattern[ Language`EchoDump`echoPrint[ echoArgs___ ] /; MatchQ[ $segmentCells, _Internal`Bag ] ] :>
                                        With[ { echoCells = $segmentCells },
                                            Block[ { $segmentCells = None },
                                                Replace[
                                                    Quiet @ Block[
                                                        { $Notebooks = True, CellPrint = Identity, BoxForm`oldfe = False },
                                                        Language`EchoDump`echoPrint @ echoArgs
                                                    ],
                                                    echoCell_Cell :> Internal`StuffBag[ echoCells, Replace[ echoCell, fixBox ] ]
                                                ];
                                                Block[ { $Notebooks = False }, Language`EchoDump`echoPrint @ echoArgs ]
                                            ]
                                        ]
                                ];
                                PrependTo[
                                    DownValues @ Language`EchoDump`echoEvaluationPrint,
                                    HoldPattern[ Language`EchoDump`echoEvaluationPrint[ echoExpr_, echoArgs___ ] /; MatchQ[ $segmentCells, _Internal`Bag ] ] :>
                                        With[ { echoCells = $segmentCells },
                                            Block[ { $segmentCells = None },
                                                Replace[
                                                    Quiet @ Block[
                                                        { $Notebooks = True, CellPrint = Identity, BoxForm`oldfe = False },
                                                        Language`EchoDump`echoEvaluationPrint[ echoExpr, echoArgs ]
                                                    ],
                                                    echoCell_Cell :> Internal`StuffBag[ echoCells, Replace[ echoCell, fixBox ] ]
                                                ];
                                                (* In HoldForm, as in $withEchoPrint: *)
                                                Block[ { $Notebooks = False }, Language`EchoDump`echoEvaluationPrint[ HoldForm @ echoExpr, echoArgs ] ]
                                            ]
                                        ]
                                ];
                                eval
                            ],
                            eval
                        ]
                    ]
                ]
            ],
            HoldRest
        ]
    ];

cellCapture // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*$withBoxFormat*)

(* Evaluates its argument with stdout as $Output, in StandardForm and with a page width that is not Infinity (see the
   Cells section) *)
$withBoxFormat = Function[
    eval,
    With[ { stdout = First @ Streams[ "stdout" ] },
        With[ { options = Options[ stdout, { FormatType, PageWidth } ] },
            WithCleanup[
                SetOptions[
                    stdout,
                    FormatType -> StandardForm,
                    PageWidth  -> Replace[ PageWidth /. options, Except[ _Integer? Positive ] -> 78 ]
                ],
                Block[ { $Output = { stdout } }, eval ],
                SetOptions[ stdout, options ]
            ]
        ]
    ],
    HoldAllComplete
];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*$addSegmentCell*)

(* Makes a cell with make (one of the functions below) and puts it into the bag of the segment, unless there is none.
   What the function prints or the messages that it gives are not part of the evaluation. *)
$addSegmentCell = Function[
    { make, data, plain },
    With[ { bag = $segmentCells },
        If[ MatchQ[ bag, _Internal`Bag ],
            Block[ { $segmentCells = None },
                Replace[ Quiet @ make[ data, plain ], newCell_Cell :> Internal`StuffBag[ bag, newCell ] ]
            ]
        ]
    ]
];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*$printCell*)

(* The Print cell of the arguments of Print, given as HoldComplete[args] *)
$printCell = Function[
    { held, plain },
    Cell[
        BoxData @ Replace[
            held,
            {
                HoldComplete[ ] :> MakeBoxes[ "", StandardForm ],
                HoldComplete[ printed_ ] :> MakeBoxes[ printed, StandardForm ],
                HoldComplete[ printed__ ] :> Replace[
                    MakeBoxes[ SequenceForm[ printed ], StandardForm ],
                    InterpretationBox[ printBox_, ___ ] /; plain :> printBox
                ]
            }
        ],
        "Print"
    ]
];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*$messageCell*)

(* The Message cell of a message, given as the handler of messages gets it: Hold[Message[name, args], printed].
   Its arguments are formatted by $MessagePrePrint if the code set it, as in the front end (the one of
   addMessagePrePrint is for the text). The name of the evaluator in the box is that of the front end, which a kernel
   without one doesn't have. It's made when it's first used, since $sandboxMessagePrePrint is defined further down. *)
$messageCell := $messageCell = With[ { sandbox = $sandboxMessagePrePrint, withFormat = $withBoxFormat },
    Function[
        { msg, plain },
        Replace[
            msg,
            HoldPattern @ Hold[ Message[ name: MessageName[ symbol_Symbol, tag_String, ___ ], arguments___ ], _ ] :>
                With[
                    {
                        template = Which[
                            StringQ @ name, name,
                            StringQ @ MessageName[ General, tag ], MessageName[ General, tag ],
                            True, StringJoin[
                                "-- Message text not found --",
                                Table[ " (`" <> ToString @ i <> "`)", { i, Length @ HoldComplete @ arguments } ]
                            ]
                        ],
                        format = If[ $MessagePrePrint === Automatic || $MessagePrePrint === $segmentMessagePrePrint,
                            Function[ argument, Short[ Shallow[ HoldForm @ argument, { 10, 50 } ], 5 ], HoldAllComplete ],
                            $MessagePrePrint
                        ]
                    },
                    If[ plain,
                        Cell[
                            BoxData @ RowBox @ {
                                StyleBox[ RowBox @ { ToString[ Unevaluated @ symbol, InputForm ], "::", tag }, "MessageName" ],
                                ": ",
                                ToString[
                                    ToString @ StringForm[ template, Sequence @@ (sandbox /@ Unevaluated @ { arguments }) ],
                                    InputForm
                                ]
                            },
                            "Message",
                            "MSG"
                        ],
                        Cell[
                            BoxData @ Replace[
                                withFormat @ Internal`MessageTemplate[
                                    symbol,
                                    tag,
                                    StringForm[ template, Sequence @@ (format /@ Unevaluated @ { arguments }) ],
                                    StandardForm
                                ],
                                TemplateBox[ { before: Repeated[ _, { 7 } ], Except[ _String ], after___ }, rest___ ] :>
                                    TemplateBox[ { before, "Local", after }, rest ]
                            ],
                            "Message"
                        ]
                    ]
                ]
        ]
    ]
];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*$outputCell*)

(* The Output cell of a result, given as HoldComplete[result], with the label of the line, if it has one. As in the
   front end, a form of $OutputForms is part of the label, a form that is text (InputForm, TeXForm, ...) gives a text
   cell, OutputForm and TextForm give OutputFormData, and StandardForm and TraditionalForm format the expression in
   that form. Without a line, nothing is stored as an output to show in full, so a size-limited output gets another
   session, which its buttons take for an output that is not available. *)
$outputCell = With[ { withFormat = $withBoxFormat },
    Function[
        { held, line },
        withFormat @ Module[ { form, label, width, cell },
            form = Replace[
                held,
                {
                    HoldComplete[ (head_Symbol)[ ___ ] ] /; MemberQ[ $OutputForms, Unevaluated @ head ] :>
                        "//" <> SymbolName @ Unevaluated @ head,
                    _ :> ""
                }
            ];
            label = If[ IntegerQ @ line, { CellLabel -> "Out[" <> ToString @ line <> "]" <> form <> "=" }, { } ];
            width = Replace[ PageWidth /. Options[ First @ $Output, PageWidth ], Except[ _Integer? Positive ] -> 78 ];
            cell  = Replace[
                held,
                {
                    HoldComplete[ (textForm: InputForm|CForm|FortranForm|MathMLForm|TeXForm)[ expr_, ___ ] ] :>
                        Cell[ ToString[ Unevaluated @ expr, textForm, PageWidth -> width ], "Output", Sequence @@ label ],
                    HoldComplete[ (OutputForm|TextForm)[ expr_, ___ ] ] :>
                        Cell[
                            OutputFormData[
                                ToString[ Unevaluated @ expr, InputForm , PageWidth -> width ],
                                ToString[ Unevaluated @ expr, OutputForm, PageWidth -> width ]
                            ],
                            "Output",
                            Sequence @@ label
                        ],
                    HoldComplete[ (boxForm: StandardForm|TraditionalForm)[ expr_ ] ] :>
                        Cell[ BoxData @ ToBoxes[ Unevaluated @ expr, boxForm ], "Output", Sequence @@ label ],
                    HoldComplete[ Verbatim[ Sequence ][ results___ ] ] :>
                        Cell[ BoxData @ MakeBoxes[ Sequence @ results, StandardForm ], "Output", Sequence @@ label ],
                    HoldComplete[ result_ ] :>
                        Cell[ BoxData @ ToBoxes @ OutputSizeLimit`PrePrint @ result, "Output", Sequence @@ label ],
                    HoldComplete[ results___ ] :>
                        Cell[ BoxData @ MakeBoxes[ Sequence @ results, StandardForm ], "Output", Sequence @@ label ]
                }
            ];
            If[ IntegerQ @ line,
                cell,
                cell /. TemplateBox[ data_Association, name: "OutputSizeLimitTemplate", rest___ ] :>
                    TemplateBox[ <| data, "sessionID" -> None |>, name, rest ]
            ]
        ]
    ]
];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Segment Programs*)

(* A segment program is a self-contained held expression that parses and evaluates one input in the evaluator kernel.
   The evaluator kernel might not have Chatbook loaded, so programs only use system functions and inlined values.

   Each program:
    - parses its input string using the evaluator's current $Context, $ContextPath, etc.
    - unwraps code that was folded with IconizedObject (for the evaluator tool)
    - replaces macro placeholders with their expanded expressions
    - finds undefined symbols (for the "UndefinedSymbols" hint)
    - evaluates the input with time and memory constraints
    - makes the cells of the "Cells" property, if it is requested (see the Cells section)
    - records In/Out history and increments $Line
    - returns an association describing the result *)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*makeSegmentProgram*)
makeSegmentProgram // beginDefinition;

makeSegmentProgram[ segment_Association, opts_Association ] := Enclose[
    Module[ { program },
        program = With[
            {
                input     = ConfirmMatch[ segment[ "Input" ], _String | HoldComplete[ _ ], "Input" ],
                string    = Lookup[ segment, "InputString", None ],
                keys      = ConfirmMatch[ Lookup[ segment, "MacroKeys", { } ], { ___String }, "MacroKeys" ],
                values    = ConfirmMatch[ Lookup[ segment, "MacroValues", HoldComplete[ ] ], _HoldComplete, "Values" ],
                messages  = ConfirmMatch[ Lookup[ segment, "MacroMessages", { } ], { ___String }, "MacroMessages" ],
                init      = ConfirmMatch[ Lookup[ opts, "Initialization", HoldComplete[ ] ], _HoldComplete, "Init" ],
                start     = Replace[ Lookup[ opts, "Line", Automatic ], Except[ _Integer|None ] :> Automatic ],
                history   = ConfirmMatch[ historyOption @ opts, "Full"|"Output"|None, "History" ],
                time      = Lookup[ opts, "TimeConstraint", Infinity ],
                fail      = ConfirmMatch[ timeConstraintFailure @ $sandboxEvaluationTimeout, _Failure, "Failure" ],
                memory    = ConfirmMatch[ $sandboxMemoryConstraint, Automatic|Infinity|_Integer, "Memory" ],
                memFail   = ConfirmMatch[ memoryConstraintFailure[ ], _Function, "MemoryFailure" ],
                evaluate  = ConfirmMatch[ segmentEvaluation[ ], _Function, "Evaluation" ],
                undefined = $undefinedSymbols,
                initQ     = $initializationTest,
                unwrap    = TrueQ @ $unwrapFoldedCode,
                cells     = TrueQ @ $evaluationCells,
                capture   = ConfirmMatch[
                    cellCapture[ TrueQ @ $evaluationCells, Lookup[ opts, "MessageCells", True ] ],
                    _Function,
                    "Capture"
                ],
                output    = If[ TrueQ @ $evaluationCells, $outputCell, None ]
            },
            HoldComplete @ Module[
                {
                    segmentLine, segmentHeld, segmentSuppressed, segmentStop, segmentMemory, segmentResult,
                    segmentCells, segmentUndefined, segmentNaturalLanguage
                },

                If[ IntegerQ @ start, $Line = start ];

                (* $segmentLine is used to label prints and escaped results in session evaluations: *)
                segmentLine            = $segmentLine = If[ start === None, None, $Line ];
                segmentSuppressed      = False;
                segmentStop            = None;
                segmentCells           = If[ cells, Internal`Bag[ ], None ];
                segmentUndefined       = { };
                segmentNaturalLanguage = None;

                WithCleanup[
                    ReleaseHold @ init;
                    If[ history === "Full",
                        Quiet[ Unprotect @ $MessageList; $MessageList = { }; Protect @ $MessageList ]
                    ];

                    (* The cells that the parsing and the evaluation make go to segmentCells: *)
                    capture[ segmentCells,

                        (* Parse the input in the evaluator's current context: *)
                        segmentHeld = If[ StringQ @ input, ToExpression[ input, InputForm, HoldComplete ], input ];

                        If[ MatchQ[ segmentHeld, _HoldComplete ],

                            (* Folded code (see $unwrapFoldedCode) is evaluated as if it were written normally. A string
                               as the last argument is its label. This applies to every IconizedObject in the input, so
                               code that's about IconizedObject itself (e.g. a pattern) is changed too. Macros are still
                               placeholder strings here, so one that's the last of several arguments is taken for the
                               label: *)
                            If[ unwrap,
                                segmentHeld = segmentHeld //. {
                                    HoldPattern @ IconizedObject[ folded__, _String ] :> folded,
                                    HoldPattern @ IconizedObject[ folded__ ] :> folded
                                }
                            ];

                            (* Replace macro placeholders with their expanded expressions without evaluating them. A value
                               that is boxes (the RawBoxes of an expression URI, e.g. a graphic that was read from a
                               notebook) is the expression that the boxes stand for in this kernel, so that code can
                               compute with it. Boxes without an interpretation stay RawBoxes: *)
                            If[ keys =!= { },
                                segmentHeld = ReplaceAll[
                                    segmentHeld,
                                    key: Alternatives @@ keys :>
                                        With[
                                            {
                                                e = Replace[
                                                    Extract[ values, FirstPosition[ keys, key ], $ConditionHold ],
                                                    $ConditionHold[ RawBoxes[ boxes_ ] ] :> Replace[
                                                        Quiet @ ToExpression[ boxes, StandardForm, $ConditionHold ],
                                                        Except[ $ConditionHold[ _ ] ] :> $ConditionHold @ RawBoxes @ boxes
                                                    ]
                                                ]
                                            },
                                            RuleCondition[ e, True ]
                                        ]
                                ]
                            ];

                            (* Multiple expressions are only possible here if the input could not be split: *)
                            segmentHeld = Replace[
                                DeleteCases[ segmentHeld, Null ],
                                {
                                    HoldComplete[ ] :> HoldComplete @ Null,
                                    HoldComplete[ xs__, CompoundExpression[ x_, Null ] ] :> Replace[
                                        HoldComplete @ CompoundExpression[ xs, x, Null ],
                                        HoldPattern[ CompoundExpression[ y_, Null ] ] :> y,
                                        { 2 }
                                    ],
                                    HoldComplete[ xs__, x_ ] :> Replace[
                                        HoldComplete @ CompoundExpression[ xs, x ],
                                        HoldPattern[ CompoundExpression[ y_, Null ] ] :> y,
                                        { 2 }
                                    ]
                                }
                            ];

                            segmentSuppressed = MatchQ[ segmentHeld, HoldComplete @ CompoundExpression[ ___, Null ] ];

                            If[ history === "Full",
                                Quiet[
                                    Unprotect[ In, InString ];
                                    If[ StringQ @ string, InString[ segmentLine ] = string ];
                                    Replace[ segmentHeld, HoldComplete[ e_ ] :> (In[ segmentLine ] := e) ];
                                    Protect[ In, InString ]
                                ]
                            ];

                            Block[ { $segmentCells = None }, Scan[ Print, messages ] ];
                            segmentUndefined = undefined @ segmentHeld;

                            (* Leave some of the currently available memory for the rest of the system: *)
                            segmentMemory = Replace[
                                If[ memory === Automatic, Quiet @ Ceiling[ 0.95 * MemoryAvailable[ ] ], memory ],
                                Except[ _Integer? Positive ] -> Infinity
                            ];

                            (* $segmentNaturalLanguage is set by the message handler of segmentEvaluation: *)
                            Block[ { $segmentNaturalLanguage = None },
                                segmentResult = Replace[
                                    HoldComplete @@ {
                                        CheckAbort[
                                            TimeConstrained[
                                                MemoryConstrained[
                                                    evaluate @ segmentHeld,
                                                    segmentMemory,
                                                    segmentStop = "MemoryExceeded"; memFail @ segmentMemory
                                                ],
                                                time,
                                                segmentStop = "TimedOut"; fail
                                            ],
                                            segmentStop = "Aborted"; $Aborted
                                        ]
                                    },
                                    HoldComplete[ ] :> HoldComplete @ Sequence[ ]
                                ];
                                segmentNaturalLanguage = $segmentNaturalLanguage
                            ];

                            (* The output cell is made as in the front end, also for a suppressed input that was
                               stopped, and with the limits of the input: *)
                            If[ cells && (StringQ @ segmentStop || ! segmentSuppressed && segmentResult =!= HoldComplete @ Null),
                                Replace[
                                    TimeConstrained[ MemoryConstrained[ output[ segmentResult, segmentLine ], segmentMemory ], time ],
                                    cell_Cell :> Internal`StuffBag[ segmentCells, cell ]
                                ]
                            ],

                            (* The input could not be parsed, and messages were already issued by ToExpression: *)
                            segmentResult = HoldComplete @ $Failed
                        ]
                    ];

                    If[ history =!= None,
                        Quiet[
                            Unprotect @ Out;
                            Replace[
                                segmentResult,
                                {
                                    HoldComplete[ r_ ] :> (Out[ segmentLine ] := r),
                                    HoldComplete[ r___ ] :> (Out[ segmentLine ] := Sequence @ r)
                                }
                            ];
                            Protect @ Out
                        ]
                    ];

                    <|
                        "Line"            -> segmentLine,
                        (* $Line is incremented after this, and might have been changed by the evaluation: *)
                        "NextLine"        -> If[ start === None, $Line, $Line + 1 ],
                        "Result"          -> segmentResult,
                        "Initialized"     -> Position[ segmentResult, _? initQ, Heads -> True ],
                        "Suppressed"      -> segmentSuppressed,
                        "Stop"            -> segmentStop,
                        "Undefined"       -> segmentUndefined,
                        "NaturalLanguage" -> segmentNaturalLanguage,
                        "Cells"           -> If[ cells, Internal`BagPart[ segmentCells, All ], None ]
                    |>
                    ,
                    If[ history === "Full",
                        Quiet[
                            Unprotect @ MessageList;
                            MessageList[ segmentLine ] = $MessageList;
                            Protect @ MessageList
                        ]
                    ];
                    If[ start =!= None, $Line++ ]
                ]
            ]
        ];

        ConfirmMatch[
            If[ TrueQ @ opts[ "MessagePrePrint" ], addMessagePrePrint @ program, program ],
            HoldComplete[ _ ],
            "Program"
        ]
    ],
    throwInternalFailure
];

makeSegmentProgram // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*historyOption*)
historyOption // beginDefinition;

(* Evaluations with "Line" -> None do not use a line number, so they also don't record In/Out history: *)
historyOption[ KeyValuePattern[ "Line" -> None ] ] := None;
historyOption[ opts_Association ] := Lookup[ opts, "History", None ];

historyOption // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*segmentEvaluation*)
segmentEvaluation // beginDefinition;

(* A function that evaluates a parsed input. It's constructed with Apply, since substituting the evaluation into a
   Function in the segment program would rename the Function's variable. What PrintTemporary prints is shown like
   what Print prints, but it makes no cell: the front end deletes those after the evaluation. *)
segmentEvaluation[ ] :=
    With[ { printTemporary = Function[ Null, Block[ { $segmentCells = None }, Print[ ## ] ] ] },
        Function @@ Join[
            HoldComplete @ heldInput,
            addMessageHandler @ HoldComplete @ Block[
                { PrintTemporary = printTemporary },
                StackBegin @ ReleaseHold @ heldInput
            ]
        ]
    ];

segmentEvaluation // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*addMessageHandler*)
addMessageHandler // beginDefinition;

(* Notes the kind of expression in the first printed message that has an Entity, Quantity or the like, for the
   "NaturalLanguage" hint (see addSandboxHints): *)
(* The symbols are not evaluated: evaluating Entity in a kernel that has not used it yet loads EntityFramework, which
   fails with messages if that happens in a message handler. *)
(* Only the first printed messages are searched, since searching a large message is slow. A General::stop and the
   messages that it stops are not searched or counted: the kernel says that they're printed, but they're not shown. *)
addMessageHandler[ HoldComplete[ eval_ ] ] :=
    With[ { nlSym = $$naturalLanguageSymbol, max = $maxSandboxMessages },
        HoldComplete @ Module[ { $issueNLMessage = False, $nlMessageType, $nlMessageCount = 0, $nlStopped = <| |> },
            WithCleanup[
                Internal`HandlerBlock[
                    {
                        "Message",
                        Function[
                            If[ #[[ 2 ]] && ! $issueNLMessage,
                                Replace[
                                    #,
                                    {
                                        HoldPattern @ Hold[
                                            Message[ General::stop, (HoldForm|HoldCompleteForm)[ name_ ] ],
                                            _
                                        ] :> ($nlStopped[ HoldComplete @ name ] = True),
                                        HoldPattern @ Hold[ Message[ name_, ___ ], _ ] /;
                                            TrueQ @ $nlStopped @ HoldComplete @ name :>
                                                Null,
                                        message_ /; $nlMessageCount++ < max && ! FreeQ[ message, nlSym ] :> (
                                            $issueNLMessage = True;
                                            $nlMessageType  = FirstCase[
                                                message,
                                                nlSymbol: nlSym :> SymbolName @ Unevaluated @ nlSymbol,
                                                None,
                                                Infinity,
                                                Heads -> True
                                            ]
                                        )
                                    }
                                ]
                            ]
                        ]
                    },
                    eval
                ],
                If[ $issueNLMessage, $segmentNaturalLanguage = $nlMessageType ]
            ]
        ]
    ];

addMessageHandler // endDefinition;

(* The kinds of expressions that natural language input can give, for the "NaturalLanguage" hint *)
$$naturalLanguageSymbol = HoldPattern[ Entity|EntityProperty|EntityClass|Quantity|DateObject|ExampleData ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*addMessagePrePrint*)
addMessagePrePrint // beginDefinition;

(* Format message arguments in InputForm, like messages from the session evaluator: *)
addMessagePrePrint[ HoldComplete[ program_ ] ] :=
    With[ { mpp = $sandboxMessagePrePrint },
        HoldComplete @ Block[ { $MessagePrePrint = mpp, $segmentMessagePrePrint = mpp }, program ]
    ];

addMessagePrePrint // endDefinition;


$sandboxMessagePrePrint = Function[
    arg,
    Module[ { string },
        string = Replace[
            Unevaluated @ arg,
            {
                (HoldForm|HoldCompleteForm)[ HoldPattern @ Power[ expr_, -1 ] ] :>
                    ToString[ Unevaluated[ 1 / expr ], InputForm ],
                (HoldForm|HoldCompleteForm)[ expr_ ] :> ToString[ Unevaluated @ expr, InputForm ],
                expr_ :> ToString[ Unevaluated @ expr, InputForm ]
            }
        ];
        If[ StringLength @ string > 105, StringTake[ string, 48 ] <> " ... " <> StringTake[ string, -47 ], string ]
    ],
    HoldAllComplete
];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*$undefinedSymbols*)

(* The names of the symbols that are new in the current context and look like they were meant to be functions, for
   the "UndefinedSymbols" hint (see addSandboxHints). Symbols that are being defined or localized in the input are not
   considered undefined. *)
$undefinedSymbols = Function[
    held,
    Module[ { bound, undefined },
        bound = Cases[
            Join[
                Cases[ held, (Set|SetDelayed|UpSet|UpSetDelayed)[ lhs_, _ ] :> HoldComplete @ lhs, Infinity ],
                Cases[ held, (TagSet|TagSetDelayed)[ tag_, lhs_, _ ] :> HoldComplete[ tag, lhs ], Infinity ],
                Cases[ held, HoldPattern @ MessageName[ sym_, ___ ] :> HoldComplete @ sym, Infinity ],
                Cases[ held, Verbatim[ Pattern ][ sym_, _ ] :> HoldComplete @ sym, Infinity ],
                Cases[ held, (Module|Block|With|DynamicModule)[ vars_, __ ] :> HoldComplete @ vars, Infinity ],
                Cases[ held, HoldPattern @ Function[ vars_, _, ___ ] :> HoldComplete @ vars, Infinity ]
            ],
            sym_Symbol :> HoldComplete @ sym,
            Infinity,
            Heads -> True
        ];

        undefined = DeleteDuplicates @ Cases[
            held,
            sym_Symbol /; And[
                Context @ Unevaluated @ sym === $Context,
                StringStartsQ[ SymbolName @ Unevaluated @ sym, _? UpperCaseQ ],
                ! System`Private`HasAnyEvaluationsQ @ sym,
                FreeQ[ bound, HoldComplete @ sym ]
            ] :> HoldComplete @ sym,
            Infinity,
            Heads -> True
        ];

        Replace[ undefined, HoldComplete[ sym_ ] :> SymbolName @ Unevaluated @ sym, { 1 } ]
    ]
];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*verifyResult*)
verifyResult // beginDefinition;

(* A result is not verified if it is a failure, it is empty, or the code printed a message or used undefined symbols
   (warnings, see sandboxResultData) *)
verifyResult[ as_Association, warnings: True|False ] := Enclose[
    Module[ { verified },
        verified = ConfirmMatch[ ! warnings && verifiedResultQ @ as, True|False, "Verified" ];
        If[ ! verified, ConfirmBy[ needsBasePrompt[ "WolframLanguageEvaluatorToolTrouble" ], StringQ, "RetryPrompt" ] ];
        <| as, "Verified" -> verified |>
    ],
    throwInternalFailure
];

verifyResult // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*verifiedResultQ*)
verifiedResultQ // beginDefinition;

verifiedResultQ[ as: KeyValuePattern[ "Result" -> result_HoldCompleteForm ] ] := And[
    $verifiedResult,
    verifiedExpressionResultQ @ result,
    verifiedStringResultQ @ as[ "String" ]
];

verifiedResultQ[ KeyValuePattern[ "Result" -> _Failure ] ] :=
    False;

verifiedResultQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*verifiedExpressionResultQ*)
verifiedExpressionResultQ // beginDefinition;
verifiedExpressionResultQ[ $$holdFormH[ _? probableFailureQ ] ] := False;
verifiedExpressionResultQ[ $$holdFormH[ ___ ] ] := True;
verifiedExpressionResultQ[ _ ] := False;
verifiedExpressionResultQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*probableFailureQ*)
probableFailureQ // beginDefinition;
probableFailureQ[ $$probableFailure ] := True;
probableFailureQ[ { exprs__ } ] := AllTrue[ HoldComplete @ exprs, probableFailureQ ];
probableFailureQ[ _ ] := False;
probableFailureQ // Attributes = { HoldAllComplete };
probableFailureQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*verifiedStringResultQ*)
verifiedStringResultQ // beginDefinition;
verifiedStringResultQ[ "" ] := False;
verifiedStringResultQ[ _String ] := True;
verifiedStringResultQ[ _ ] := False;
verifiedStringResultQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*sandboxResult*)
sandboxResult // beginDefinition;
sandboxResult[ HoldComplete @ Association @ OrderlessPatternSequence[ "Result" -> res_, ___ ] ] := sandboxResult @ res;
sandboxResult[ HoldComplete[ held_HoldComplete ] ] := sandboxResult @ held;
sandboxResult[ HoldComplete[ ___, kernelExit[ code_Integer ] ] ] := Failure[ "KernelQuit", <| "ExitCode" -> code |> ];
sandboxResult[ HoldComplete[ ___, expr_ ] ] := HoldCompleteForm @ expr;
sandboxResult[ res_ ] := HoldCompleteForm @ res;
sandboxResult // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*sandboxResultData*)
sandboxResultData // beginDefinition;

(* Combines the evaluation records for each input into the final result data. Like an interactive kernel session,
   outputs are only shown for inputs that are not suppressed with a semicolon and do not evaluate to Null. *)
sandboxResultData[ records: { __Association } ] := Enclose[
    Module[ { results, shown, logs, printed, warnings, strings, string, data },

        results  = ConfirmMatch[ Lookup[ records, "Result" ], { HoldComplete[ _Association ].. }, "Results" ];
        shown    = ConfirmMatch[ shownOutputs @ results, { ___Integer }, "Shown" ];
        logs     = ConfirmMatch[ Lookup[ records, "OutputLog" ], { { ___String }.. }, "Logs" ];
        printed  = ! TrueQ @ $kernelQuit && AnyTrue[ Flatten @ logs, messageTextQ ];
        (* Undefined symbols (the "UndefinedSymbols" hint) were messages before, and they still count as warnings: *)
        warnings = printed || ! TrueQ @ $kernelQuit && MemberQ[ results, HoldComplete[ KeyValuePattern[ "Undefined" -> { __String } ] ] ];

        strings = ConfirmMatch[
            MapThread[
                segmentResultString,
                { results, logs, MemberQ[ shown, # ] & /@ Range @ Length @ records }
            ],
            { ___String },
            "Strings"
        ];

        string = StringRiffle[ DeleteCases[ strings, "" ], "\n\n" ];

        addSandboxHints[ results, printed ];

        data = <|
            "String"  -> mergeComments @ appendRetryNotice[ string, warnings ],
            "Result"  -> sandboxResult @ Last @ results,
            "Packets" -> Flatten @ Lookup[ records, "Packets", { } ]
        |>;

        If[ TrueQ @ $evaluationCells,
            data[ "Cells" ] = ConfirmMatch[ sandboxCells @ results, _HoldCompleteForm, "Cells" ]
        ];

        ConfirmBy[ verifyResult[ data, warnings ], AssociationQ, "Verified" ]
    ],
    throwInternalFailure
];

sandboxResultData // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*messageTextQ*)
messageTextQ // beginDefinition;

(* True for a line of the output log that is a message: *)
messageTextQ[ text_String ] :=
    StringStartsQ[ text, Except[ WhitespaceCharacter ].. ~~ "::" ~~ Except[ WhitespaceCharacter ].. ];

messageTextQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*sandboxCells*)
sandboxCells // beginDefinition;

(* The cells of all segments, which are kept held (see the Cells section). Print and Message cells are labeled with the
   line of the first input, which the front end gives the input cell. *)
sandboxCells[ results: { HoldComplete[ _Association ].. } ] := Module[ { cells, line, positions },
    cells = Flatten[
        Flatten[
            HoldComplete @@ Cases[ results, HoldComplete[ KeyValuePattern[ "Cells" -> c_List ] ] :> HoldComplete @ c ],
            1,
            HoldComplete
        ],
        1,
        List
    ];
    line = Replace[ First @ results, { HoldComplete[ KeyValuePattern[ "Line" -> n_Integer ] ] :> n, _ :> None } ];
    positions = If[ IntegerQ @ line, Position[ cells, Cell[ _, "Print" | "Message", ___ ], { 1 }, Heads -> False ], { } ];
    Replace[
        Insert[ cells, CellLabel -> "During evaluation of In[" <> ToString @ line <> "]:=", Append[ #, -1 ] & /@ positions ],
        HoldComplete[ c___ ] :> HoldCompleteForm @ { c }
    ]
];

sandboxCells // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*addSandboxHints*)
addSandboxHints // beginDefinition;

(* The hints for the undefined symbols that the segments found, the kinds of expressions in their messages that
   natural language input can give, and, if the code printed a message, the documentation searcher (if the chat has
   it): *)
addSandboxHints[ results: { HoldComplete[ _Association ].. }, printed: True|False ] := Module[ { undefined, kinds, search },
    undefined = DeleteDuplicates @ Flatten @ Cases[
        results,
        HoldComplete[ KeyValuePattern[ "Undefined" -> names: { ___String } ] ] :> names
    ];
    kinds = DeleteDuplicates @ Cases[ results, HoldComplete[ KeyValuePattern[ "NaturalLanguage" -> kind_String ] ] :> kind ];
    search = If[ toolSelectedQ[ "DocumentationSearcher" ], " Use the documentation searcher tool to find alternatives.", "" ];
    If[ undefined =!= { },
        addEvaluatorHint[
            "UndefinedSymbols",
            <|
                "Symbols" -> If[ Length @ undefined === 1, "symbol " <> First @ undefined <> " is", "symbols " <> StringRiffle[ undefined, ", " ] <> " are" ],
                "Search"  -> search
            |>
        ]
    ];
    Scan[ addEvaluatorHint[ "NaturalLanguage", { # } ] &, kinds ];
    If[ printed && search =!= "", addEvaluatorHint[ "Messages" ] ]
];

addSandboxHints // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*shownOutputs*)
shownOutputs // beginDefinition;

(* Positions of the results that should be displayed as outputs. The last output is always shown if there would
   otherwise be nothing to show, so there's always some indication that the evaluation finished. *)
shownOutputs[ results_List ] :=
    With[ { shown = Flatten @ Position[ shownOutputQ /@ results, True, { 1 }, Heads -> False ] },
        If[ shown === { } && ! kernelQuitResultQ @ Last @ results,
            { Length @ results },
            shown
        ]
    ];

shownOutputs // endDefinition;


shownOutputQ // beginDefinition;

shownOutputQ[ HoldComplete[ as_Association ] ] := Which[
    kernelQuitResultQ @ HoldComplete @ as        , False,
    StringQ @ as[ "Stop" ]                       , True,
    TrueQ @ as[ "Suppressed" ]                   , False,
    MatchQ[ as[ "Result" ], HoldComplete[ Null ] ], False,
    True                                         , True
];

shownOutputQ // endDefinition;


kernelQuitResultQ // beginDefinition;
kernelQuitResultQ[ HoldComplete[ KeyValuePattern[ "Stop" -> "KernelQuit" ] ] ] := True;
kernelQuitResultQ[ HoldComplete[ KeyValuePattern[ "Result" -> HoldComplete[ _kernelExit ] ] ] ] := True;
kernelQuitResultQ[ _ ] := False;
kernelQuitResultQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*segmentResultString*)
segmentResultString // beginDefinition;

segmentResultString[ result_HoldComplete, messages: { ___String }, show: True|False ] :=
    StringTrim @ StringRiffle[
        Flatten @ { messages, If[ show, segmentOutputString @ preprocessForResultString @ result, Nothing ] },
        "\n"
    ];

segmentResultString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*segmentOutputString*)
segmentOutputString // beginDefinition;

segmentOutputString[ HoldComplete[ KeyValuePattern @ { "Line" -> line_, "Result" -> result_ } ] ] :=
    With[ { held = Flatten[ HoldComplete @ result, 1 ] },
        appendURIInstructions[ outputLabel @ line <> sandboxResultString0 @ held, held ]
    ];

segmentOutputString // endDefinition;


outputLabel // beginDefinition;
outputLabel[ line_Integer ] := "\nOut[" <> ToString @ line <> "]= ";
outputLabel[ _ ] := "\n";
outputLabel // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*sandboxResultString0*)
sandboxResultString0 // beginDefinition;

sandboxResultString0[ expr_HoldComplete ] :=
    With[ { string = sandboxResultString1 @ expr },
        If[ StringContainsQ[ string, "\n" ],
            "\n" <> string,
            string
        ]
    ];

sandboxResultString0 // endDefinition;


sandboxResultString1 // beginDefinition;

sandboxResultString1[ HoldComplete[ ___, expr_? outputFormQ ] ] :=
    sandboxResultString2 @ ToString[ Unevaluated @ expr, PageWidth -> $toolOutputPageWidth ];

sandboxResultString1[ HoldComplete[ ___, expr_? simpleResultQ ] ] :=
    sandboxResultString2 @ ToString[ Unevaluated @ expr, InputForm, PageWidth -> $toolOutputPageWidth ];

sandboxResultString1[ HoldComplete[ ___, expr_ ] ] :=
    makeExpressionURI @ Unevaluated @ expr;

sandboxResultString1[ HoldComplete[ ] ] :=
    "Null";

sandboxResultString1 // endDefinition;


sandboxResultString2 // beginDefinition;
sandboxResultString2[ str_String ] := stringTrimMiddle[ fixLineEndings @ str, $toolResultStringLength ];
sandboxResultString2 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*preprocessForResultString*)
preprocessForResultString // beginDefinition;
preprocessForResultString[ expr_ ] := expr /. e_? markdownExpressionQ :> RuleCondition @ makeInlineMDExpression @ e;
preprocessForResultString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeInlineMDExpression*)
makeInlineMDExpression // beginDefinition;
makeInlineMDExpression // Attributes = { HoldAllComplete };

makeInlineMDExpression[ e_ ] := Enclose[
    Module[ { md },
        md = ConfirmBy[
            MakeExpressionURI[ ToString @ Head @ Unevaluated @ e, Unevaluated @ e ],
            StringQ,
            "Markdown"
        ];

        ConfirmMatch[ addExpressionURIHint @ md, Null, "AddExpressionURIHint" ];

        markdownExpression @ md
    ],
    throwInternalFailure
];

makeInlineMDExpression // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*addExpressionURIHint*)
addExpressionURIHint // beginDefinition;

addExpressionURIHint[ md_String ] := Enclose[
    Module[ { uri },
        uri = ConfirmBy[
            StringDelete[ md, { StartOfString ~~ "![" ~~ __ ~~ "](", ")"~~EndOfString } ],
            StringFreeQ @ { "!", "[", "]", "(", ")" },
            "URI"
        ];
        addEvaluatorHint[ "ExpressionURI", uri ]
    ],
    throwInternalFailure
];

addExpressionURIHint // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*markdownExpressionQ*)
markdownExpressionQ // beginDefinition;
markdownExpressionQ // Attributes = { HoldAllComplete };
markdownExpressionQ[ e_Audio ] := AudioQ @ Unevaluated @ e;
markdownExpressionQ[ e_Video ] := VideoQ @ Unevaluated @ e;
markdownExpressionQ[ e_Manipulate ] := manipulateQ @ Unevaluated @ e;
markdownExpressionQ[ e_ ] := graphicsQ @ Unevaluated @ e;
markdownExpressionQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*manipulateQ*)
manipulateQ // beginDefinition;
manipulateQ[ m_Manipulate ] := MatchQ[ Quiet @ MakeBoxes @ m, TagBox[ _, _Manipulate`InterpretManipulate, ___ ] ];
manipulateQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*mergeComments*)
mergeComments // beginDefinition;

mergeComments[ string_String ] := StringReplace[
    string,
    {
        "*)" ~~ WhitespaceCharacter... ~~ "\n" ~~ WhitespaceCharacter... ~~ "(*" -> "\n\n",
        "*)" ~~ WhitespaceCharacter... ~~ "(*" -> "\n"
    }
];

mergeComments // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*appendRetryNotice*)
appendRetryNotice // beginDefinition;

(* The Retry hint is added if the code printed a message or used undefined symbols (warnings, see sandboxResultData).
   In a chat, it's left out with prompt cache optimization, since it asks for /retry (see PromptCache.wl). The running
   chat's settings are in $ChatHandlerData during a tool call (see currentChat in Tools/NotebookTools.wl). *)
appendRetryNotice[ string_String, warnings: True|False ] := (
    If[ $appendRetryNotice =!= False && warnings, addEvaluatorHint[ "Retry" ] ];
    string
);

appendRetryNotice // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*appendURIInstructions*)
appendURIInstructions // beginDefinition;

appendURIInstructions[ expr_, ___ ] /; $appendURIInstructions === False := expr;

appendURIInstructions[ as: KeyValuePattern @ { "String" -> s_, "Result" -> expr_ } ] :=
    <| as, "String" -> appendURIInstructions[ s, expr ] |>;

appendURIInstructions[ string_String, expr_ ] /; $appendURIPrompt :=
    appendURIInstructions0[ string, expr ];

appendURIInstructions[ string_String, HoldComplete[ e_? simpleFormattingQ ] ] :=
    string;

appendURIInstructions[ string_String, HoldComplete[ ___, expr_ ] ] := Enclose[
    Module[ { uri, key },
        uri = ConfirmBy[
            MakeExpressionURI[ "label", Unevaluated @ expr ],
            StringQ,
            "ExpressionURI"
        ];

        key = ConfirmBy[ expressionURIKey @ uri, StringQ, "ExpressionURIKey" ];

        If[ StringContainsQ[ string, key ],
            string,

            ConfirmMatch[ addExpressionURIHint @ uri, Null, "AddExpressionURIHint" ];
            string
        ]
    ],
    throwInternalFailure
];

appendURIInstructions[ string_String, HoldComplete[ ] ] :=
    appendURIInstructions[ string, HoldComplete @ Sequence[ ] ];

appendURIInstructions // endDefinition;


appendURIInstructions0 // beginDefinition;

appendURIInstructions0[ string_String, (HoldForm|HoldCompleteForm)[ expr_ ] ] :=
    appendURIInstructions0[ string, HoldComplete @ expr ];

(* The URI has the scheme of the result, so that a result that the output already shows as a link gets the same URI,
   and one hint line (e.g. a DynamicModule result, shown as ![Content](dynamic://...)): *)
appendURIInstructions0[ string_String, HoldComplete[ ___, expr_? appendURIQ ] ] := Enclose[
    Module[ { uri },
        uri = ConfirmBy[ MakeExpressionURI[ "label", Unevaluated @ expr ], StringQ, "ExpressionURI" ];
        ConfirmMatch[ addExpressionURIHint @ uri, Null, "AddExpressionURIHint" ];
        string
    ],
    throwInternalFailure
];

appendURIInstructions0[ string_String, _ ] := string;

appendURIInstructions0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*appendURIQ*)
appendURIQ // beginDefinition;
appendURIQ // Attributes = { HoldAllComplete };

appendURIQ[ expr_ ] := TrueQ @ Or[
    ByteCount @ Unevaluated @ expr > 500,
    graphicsQ @ Unevaluated @ expr,
    ! simpleFormattingQ @ expr
];

appendURIQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*outputFormQ*)
outputFormQ // beginDefinition;
outputFormQ[ $$outputForm[ ___ ] ] := True;
outputFormQ[ _ ] := False;
outputFormQ // Attributes = { HoldAllComplete };
outputFormQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*initializedQ*)
initializedQ // beginDefinition;
initializedQ // Attributes = { HoldAllComplete };
initializedQ[ expr_ ] := $initializationTest @ Unevaluated @ expr;
initializedQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*simpleResultQ*)
simpleResultQ // beginDefinition;
simpleResultQ // Attributes = { HoldAllComplete };
simpleResultQ[ expr_ ] := FreeQ[ Unevaluated @ expr, _? fancyResultQ ];
simpleResultQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*simpleFormattingQ*)
simpleFormattingQ // beginDefinition;
simpleFormattingQ // Attributes = { HoldAllComplete };

simpleFormattingQ[ _String ] := True;

(* The cache is keyed by a hash, so that it doesn't keep evaluation results alive: *)
simpleFormattingQ[ e_ ] :=
    With[ { h = Hash @ Unevaluated @ e },
        Lookup[
            $simpleFormattingCache,
            h,
            addToCache[
                $simpleFormattingCache,
                $maxSimpleFormattingCacheSize,
                h,
                simpleFormattingQ0[ Unevaluated @ Quiet @ MakeBoxes @ e /. markdownExpression[ str_String ] :> str ]
            ]
        ]
    ];

simpleFormattingQ // endDefinition;

$simpleFormattingCache        = <| |>;
$maxSimpleFormattingCacheSize = 500;

simpleFormattingQ0 // beginDefinition;
simpleFormattingQ0[ _String ] := True;
simpleFormattingQ0[ TemplateBox[ _, $$simpleTemplateBoxName, ___ ] ] := True;
simpleFormattingQ0[ RowBox[ boxes_List ] ] := AllTrue[ boxes, simpleFormattingQ0 ];
simpleFormattingQ0[ ___ ] := False;
simpleFormattingQ0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*fancyResultQ*)
fancyResultQ // beginDefinition;
fancyResultQ // Attributes = { HoldAllComplete };
fancyResultQ[ _Manipulate|_DynamicModule|_Video|_Audio|_Tree ] := True;
fancyResultQ[ gfx_ ] := graphicsQ @ Unevaluated @ gfx;
fancyResultQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*sandboxFormatter*)
sandboxFormatter // beginDefinition;

sandboxFormatter[ code_String, "Parameters", "code" ] :=
    RawBoxes @ makeInteractiveCodeCell[
        "Wolfram",
        inlineExpressionURIs @ sandboxStringNormalize @ code
    ];

sandboxFormatter[ KeyValuePattern[ "Result" -> result_ ], "Result" ] :=
    sandboxFormatter[ result, "Result" ];

(* FIXME: The result of the model's code is shown live: its boxes are made with MakeBoxes in this kernel and shown as they
   are in the chat. Results with dynamic content (Manipulate, DynamicModule: see fancyResultQ) are meant to work here, so
   the front end evaluates their Dynamic code in this kernel, outside the sandbox, as soon as the tool call's output is
   shown. Strings in the result can also hold the front end's linear syntax (e.g. ToString[ x^2, StandardForm ]), whose
   box constructor makes the front end evaluate any box expression in this kernel. So code that the model runs in the
   sandbox can, through its result, run code in the user's kernel. The result is not passed through
   neutralizeLinearSyntax, which would not stop the dynamic content and would break the display of genuine
   linear syntax. Fixing this needs a decision on how sandbox results are shown (e.g. inert boxes, or dynamic content
   that is evaluated in the sandbox). *)
sandboxFormatter[ result_, "Result" ] :=
    RawBoxes @ makeInteractiveCodeCell[ "Wolfram", Cell[ BoxData @ Quiet @ MakeBoxes @ result, "Input" ] ];

sandboxFormatter[ result_, ___ ] := result;

sandboxFormatter // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*inlineExpressionURIs*)
inlineExpressionURIs // beginDefinition;

inlineExpressionURIs[ boxes_ ] := boxes /. {
    RowBox @ { "InlinedExpression", "[", uri_String, "]" } :>
        With[ { e = Quiet @ ToExpression[ uri, StandardForm, inlineExpressionURI ] },
            e /; True
        ]
};

inlineExpressionURIs // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*inlineExpressionURI*)
inlineExpressionURI // beginDefinition;
inlineExpressionURI // Attributes = { HoldAllComplete };

inlineExpressionURI[ uri_String ] :=
    With[ { expr = Quiet @ catchAlways @ GetExpressionURI[ uri, HoldComplete ] },
        inlineExpressionURI[ uri, expr ]
    ];

inlineExpressionURI[ uri_, failed_? FailureQ ] :=
    makeCachedBoxes @ failed;

inlineExpressionURI[ uri_, HoldComplete[ expr_? makeCachedBoxesQ ] ] :=
    makeCachedBoxes @ expr;

(* The link of a long list of data in a code cell stands for the list's boxes (see codePieces in
   CellSyntax/ExactBodies.wl). Code gets the list: the boxes would be iconized as RawBoxes, which evaluate to
   themselves. Boxes of data can be read without running anything. *)
inlineExpressionURI[ uri_, HoldComplete[ RawBoxes[ boxes_? dataBoxQ ] ] ] :=
    With[ { list = ToExpression @ boxes }, inlineExpressionURI[ uri, HoldComplete @ list ] ];

inlineExpressionURI[ uri_, HoldComplete[ expr_ ] ] :=
    With[ { boxes = makeCachedBoxes @ expr },
        If[ smallBoxesQ @ boxes,
            boxes,
            makeCachedBoxes @ IconizedObject[ expr, Automatic, Method -> Compress ]
        ]
    ];

inlineExpressionURI // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeCachedBoxesQ*)
makeCachedBoxesQ // beginDefinition;
makeCachedBoxesQ // Attributes = { HoldAllComplete };
makeCachedBoxesQ[ audio_Audio ] := AudioQ @ Unevaluated @ audio;
makeCachedBoxesQ[ video_Video ] := VideoQ @ Unevaluated @ video;
makeCachedBoxesQ[ graph_Graph ] := GraphQ @ Unevaluated @ graph;
makeCachedBoxesQ[ expr_ ] := graphicsQ @ Unevaluated @ expr;
makeCachedBoxesQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeCachedBoxes*)
makeCachedBoxes // beginDefinition;
makeCachedBoxes // Attributes = { HoldAllComplete };

(* The cache is keyed by a hash, so that it doesn't keep the expressions alive. Its values can be the boxes of large
   expressions (inlineExpressionURI iconizes them after), so the cache is kept small: *)
makeCachedBoxes[ expr_ ] :=
    With[ { h = Hash @ Unevaluated @ expr },
        Lookup[
            $expressionURIBoxesCache,
            h,
            addToCache[ $expressionURIBoxesCache, $maxExpressionURIBoxesCacheSize, h, Quiet @ MakeBoxes @ expr ]
        ]
    ];

makeCachedBoxes // endDefinition;

$expressionURIBoxesCache        = <| |>;
$maxExpressionURIBoxesCacheSize = 50;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*smallBoxesQ*)
smallBoxesQ // beginDefinition;
smallBoxesQ[ TagBox[ box_, ___ ] ] := smallBoxesQ @ box;
smallBoxesQ[ TemplateBox[ boxes_List, "CopyTag", ___ ] ] := AnyTrue[ boxes, smallBoxesQ ];
smallBoxesQ[ RowBox @ { ___, StyleBox[ _, "NonInterpretableSummary", ___ ], ___ } ] := True;
smallBoxesQ[ _InterpretationBox ] := True;
smallBoxesQ[ _GraphicsBox | _Graphics3DBox ] := True;

smallBoxesQ[ boxes_RowBox ] :=
    Module[ { graphicsCount, withoutGraphics },
        graphicsCount   = 0;
        withoutGraphics = boxes /. _GraphicsBox|_Graphics3DBox :> RuleCondition[ graphicsCount++; "" ];
        graphicsCount  <= 3 && ByteCount @ withoutGraphics <= 10000
    ];

smallBoxesQ[ boxes_ ] := ByteCount @ boxes <= 10000;

smallBoxesQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*AppendURIInstructions*)
AppendURIInstructions // beginDefinition;
AppendURIInstructions[ arg__ ] := catchMine @ Block[ { $appendURIPrompt = True }, appendURIInstructions @ arg ];
AppendURIInstructions // endExportedDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Footer*)

(* Close previous sandbox kernel if package is being reloaded: *)
Scan[ LinkClose, Select[ Links[ ], sandboxKernelQ ] ];

addToMXInitialization[
    $initializationTest;
    $messageCell;
];

(* :!CodeAnalysis::EndBlock:: *)

End[ ];
EndPackage[ ];
