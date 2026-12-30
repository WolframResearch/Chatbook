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
(*Aborts*)
(* An abort while the package is loading takes effect after it has finished loading: *)
VerificationTest[
    Module[ { loaded = False },
        Block[ { Needs = (Abort[ ]; loaded = True) & },
            { CheckAbort[ Wolfram`Chatbook`Common`needsPackage[ "NotLoaded`" ], "Aborted" ], loaded }
        ]
    ],
    { "Aborted", True },
    SameTest -> MatchQ,
    TestID   -> "NeedsPackage-AbortLoading-GH#1171"
]

(* An abort during the check for a paclet update takes effect at once: *)
VerificationTest[
    Module[ { loaded = False },
        Block[ { FindFile = Abort[ ] &, Needs = (loaded = True) & },
            { CheckAbort[ Wolfram`Chatbook`Common`needsPackage[ "NotLoaded`" ], "Aborted" ], loaded }
        ]
    ],
    { "Aborted", False },
    SameTest -> MatchQ,
    TestID   -> "NeedsPackage-AbortUpdateCheck-GH#1171"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Loaded Packages*)
(* This is called for every chat and most other Chatbook functions, so it must not do anything for a loaded package: *)
VerificationTest[
    Module[ { calls = 0 },
        Block[ { FindFile = calls++ &, Needs = calls++ & },
            Wolfram`Chatbook`Common`needsPackage[ "Wolfram`Chatbook`Common`" ]
        ];
        calls
    ],
    0,
    SameTest -> MatchQ,
    TestID   -> "NeedsPackage-AlreadyLoaded"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Installing LLMFunctions*)
(* The installed version is used if an update can't be downloaded: *)
VerificationTest[
    Block[ { PacletInstall = (Message[ PacletInstall::offline, #1 ]; $Failed) & },
        Wolfram`Chatbook`Tools`Private`installLLMFunctions[ ]
    ],
    PacletObject[ "Wolfram/LLMFunctions" ],
    SameTest -> SameQ,
    TestID   -> "InstallLLMFunctions-InstallFailed-GH#1662"
]

(* It's still an error if there's no installed version: *)
VerificationTest[
    Block[
        {
            PacletInstall = $Failed &,
            PacletObject  = Failure[ "PacletNotFound", <| |> ] &,
            Wolfram`Chatbook`Common`throwInternalFailure = Function[ Null, "Failed", HoldAll ]
        },
        Wolfram`Chatbook`Tools`Private`installLLMFunctions[ ]
    ],
    "Failed",
    SameTest -> MatchQ,
    TestID   -> "InstallLLMFunctions-NotInstalled-GH#1662"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Callers*)
(* Loading these packages is slow enough to abort, and they don't work for the rest of the session if that leaves them
   half loaded. Some are already loaded in this kernel, so this acts as if `package` isn't, and aborts when it's loaded.
   The second value tells if it has finished loading anyway: *)
abortLoading // Attributes = { HoldRest };
abortLoading[ package_, eval_ ] := Module[ { loaded = False },
    Block[
        {
            $Packages = DeleteCases[ $Packages, package ],
            FindFile  = Null &,
            Needs     = If[ #1 === (package -> None), Abort[ ]; loaded = True ] &
        },
        { CheckAbort[ eval, "Aborted" ], loaded }
    ]
];

VerificationTest[
    abortLoading[ "CodeParser`", Wolfram`Chatbook`Sandbox`Private`parseSandboxCode[ "2+2" ] ],
    { "Aborted", True },
    SameTest -> MatchQ,
    TestID   -> "AbortLoading-Evaluator-GH#2168"
]

VerificationTest[
    {
        abortLoading[ "CodeParser`", Wolfram`Chatbook`Serialization`Private`joinedQ[ "a", "b", 1 ] ],
        abortLoading[ "CodeParser`", Wolfram`Chatbook`Serialization`Private`heldData[ "{1}", "a", "{1}" ] ],
        abortLoading[ "CodeParser`", Wolfram`Chatbook`Tools`NotebookTools`Private`assignedSymbols[ "x = 1" ] ]
    },
    { { "Aborted", True }, { "Aborted", True }, { "Aborted", True } },
    SameTest -> MatchQ,
    TestID   -> "AbortLoading-NotebookTools-GH#2168"
]

VerificationTest[
    abortLoading[ #, Wolfram`Chatbook`CodeCheck`CodeCheckFix[ "f[x" ] ] & /@ { "CodeInspector`", "CodeParser`" },
    { { "Aborted", True }, { "Aborted", True } },
    SameTest -> MatchQ,
    TestID   -> "AbortLoading-CodeCheckFix-GH#2168"
]

VerificationTest[
    abortLoading[ "PacletTools`", Wolfram`Chatbook`Personas`GetPersonas[ ] ],
    { "Aborted", True },
    SameTest -> MatchQ,
    TestID   -> "AbortLoading-GetPersonas-GH#2168"
]

VerificationTest[
    Block[ { Wolfram`Chatbook`Common`initTools = Null & },
        abortLoading[
            "Wolfram`LLMFunctions`Utilities`Tokenization`",
            Wolfram`Chatbook`ChatMessages`Private`findTokenizer0[ "gpt-4o" ]
        ]
    ],
    { "Aborted", True },
    SameTest -> MatchQ,
    TestID   -> "AbortLoading-Tokenizer-GH#2168"
]

VerificationTest[
    Internal`InheritedBlock[ { Wolfram`Chatbook`ResourceInstaller`Private`needsResourceType },
        (* This is set when the package has been loaded: *)
        Quiet[ Wolfram`Chatbook`ResourceInstaller`Private`needsResourceType[ "Prompt" ] =. ];
        Block[ { PacletInstall = PacletObject },
            abortLoading[ "PromptResource`", Wolfram`Chatbook`ResourceInstaller`Private`needsResourceType[ "Prompt" ] ]
        ]
    ],
    { "Aborted", True },
    SameTest -> MatchQ,
    TestID   -> "AbortLoading-ResourceType-GH#2168"
]

(* This also loads ResourceSystemClient`. If that's left half loaded, no ResourceFunction works: *)
VerificationTest[
    {
        abortLoading[ "FunctionResource`", Wolfram`Chatbook`Formatting`Private`formatResourceFunctionFast[ "AddTwo" ] ],
        abortLoading[ "FunctionResource`", Wolfram`Chatbook`Formatting`Private`formatResourceFunctionSlow[ "AddTwo" ] ]
    },
    { { "Aborted", True }, { "Aborted", True } },
    SameTest -> MatchQ,
    TestID   -> "AbortLoading-ResourceFunction-GH#2168"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Aborted Package Loading*)
(* These tests abort loading the real packages. That needs a new kernel, since they are usually already loaded in this
   one, and that isn't possible in every test environment: *)
VerificationTest[
    $kernels = Quiet @ LaunchKernels[ 1 ];
    $newKernelAvailable = MatchQ[ $kernels, { _KernelObject } ],
    True|False,
    SameTest -> MatchQ,
    TestID   -> "NewKernel-Available"
]

(* Evaluates `eval` twice in the new kernel. The first time, it's aborted when the package creates a symbol in `context`.
   For the contexts below, that's after the package is added to $Packages and its symbols are cleared, but before the
   functions that `eval` needs are defined: *)
evaluateTwice // Attributes = { HoldRest };
evaluateTwice[ context_, eval_ ] := ParallelEvaluate[
    {
        Block[ { $NewSymbol = If[ #2 === context, Abort[ ] ] & }, CheckAbort[ eval, "Aborted" ] ],
        eval
    },
    First @ $kernels,
    DistributedContexts -> None
];

If[ $newKernelAvailable,
    VerificationTest[
        With[ { dir = PacletObject[ "Wolfram/Chatbook" ][ "Location" ] },
            ParallelEvaluate[
                PacletDirectoryLoad @ dir;
                Get[ "Wolfram`Chatbook`" ];
                PacletObject[ "Wolfram/Chatbook" ][ "Location" ] === dir,
                First @ $kernels,
                DistributedContexts -> None
            ]
        ],
        True,
        SameTest       -> MatchQ,
        TimeConstraint -> 120,
        TestID         -> "NewKernel-LoadChatbook"
    ];

    VerificationTest[
        evaluateTwice[
            "ServiceFramework`PackageScope`",
            Wolfram`Chatbook`Common`setServiceCaller @ System`Private`HasAnyEvaluationsQ @ ServiceExecute
        ],
        { "Aborted", True },
        SameTest       -> MatchQ,
        TimeConstraint -> 120,
        TestID         -> "AbortedLoading-ServiceFramework"
    ];

    VerificationTest[
        evaluateTwice[
            "SemanticSearch`PackageScope`",
            ToString @ Wolfram`Chatbook`PromptGenerators`VectorDatabases`Private`getSentenceBERTEmbeddingFunction[ ]
        ],
        { "Aborted", "SemanticSearch`SentenceBERTEmbedding" },
        SameTest       -> MatchQ,
        TimeConstraint -> 120,
        TestID         -> "AbortedLoading-SemanticSearch-GH#1171"
    ];

    VerificationTest[
        evaluateTwice[ "PacletTools`PacletExtensions`Private`", Wolfram`Chatbook`Personas`GetPersonas[ ] ],
        { "Aborted", { __String } },
        SameTest       -> MatchQ,
        TimeConstraint -> 120,
        TestID         -> "AbortedLoading-PacletTools-GH#2168"
    ];

    CloseKernels @ $kernels
]

(* :!CodeAnalysis::EndBlock:: *)
